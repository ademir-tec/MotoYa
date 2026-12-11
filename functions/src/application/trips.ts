import { defaultPricing, type Pricing } from '../domain/pricing.js';
import { Instant as Timestamp, WriteTransform as FieldValue, Coordinates as GeoPoint } from '../domain/values.js';
import { type DocumentStore as Firestore, type StoredDocument as DocumentSnapshot, type UnitOfWork as Transaction, type DocumentHandle as DocumentReference } from './ports.js';
import { ApplicationError as HttpsError } from '../domain/errors.js';
import { maxTripKm, serviceAreaOf, requestMinutes, payments, distanceKm, tenth, isNight, recommendedFare, fareBounds, geohash, point, soles, id, maxSearchKm, maxEtaMinutes, maxCounterExtra, counterStep, commissionFor, inLaunch, position, firstNameOf, arriveWithinKm, meters, maxPinTries, waitSurcharge, type StartResult, warningDays, warningsToSuspend, reviewComment } from '../domain/trips.js';
import { randomInt, timingSafeEqual } from 'node:crypto';
import { cents } from '../domain/review.js';
import { audit } from './staff.js';
import { requiredReason, type Staff } from '../domain/staff.js';

/** The fares and times in force: the owner's, or the defaults. */
export async function currentPricing(
  db: Firestore,
): Promise<Pricing & { launchStart: Timestamp | null; launchEnd: Timestamp | null }> {
  const saved = (await db.doc('config/pricing').get()).data() ?? {};
  const pricing = { ...defaultPricing };
  for (const key of Object.keys(defaultPricing) as (keyof Pricing)[]) {
    if (typeof saved[key] === 'number') pricing[key] = saved[key];
  }
  return {
    ...pricing,
    launchStart: (saved.launchStart as Timestamp | undefined) ?? null,
    launchEnd: (saved.launchEnd as Timestamp | undefined) ?? null,
  };
}

/** An account that may ask for trips (RN-43: not while suspended). */
export function activePassenger(user: DocumentSnapshot): void {
  if (!user.exists) throw new HttpsError('failed-precondition', 'Completa tu perfil para pedir viajes');
  if (user.get('status') !== 'active') {
    throw new HttpsError('permission-denied', 'Tu cuenta está suspendida. Escribe a soporte');
  }
}

// ------------------------------------------------------------ Requests

/**
 * RF-P05 to RF-P09: the passenger asks for a motorbike. The server
 * recomputes the fare from the route length and checks the offer.
 */
export async function createRideRequestFor(
  db: Firestore,
  uid: string,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ requestId: string; recommended: number; min: number; max: number }> {
  // The transport boundary requires quoteId. Legacy internal tests can still
  // exercise request rules directly; no public endpoint accepts client km.
  const quoteRef = data.quoteId == null ? null : db.doc(`quotes/${id(data.quoteId, 'la cotización')}`);
  const quote = quoteRef ? await quoteRef.get() : null;
  if (quote) {
    validateQuote(quote, uid, now);
    data = { ...data, pickup: quote.get('pickup'), destination: quote.get('destination'), km: quote.get('km') };
  }
  const pickup = point(data.pickup, 'el punto de recojo');
  const destination = point(data.destination, 'el destino');
  // User-facing address labels may change; quote coordinates remain authoritative.
  if (quote && typeof data.pickupName === 'string') pickup.name = data.pickupName.trim().slice(0, 120);
  if (quote && typeof data.destinationName === 'string') destination.name = data.destinationName.trim().slice(0, 120);
  if (serviceAreaOf(pickup) !== serviceAreaOf(destination)) {
    throw new HttpsError('out-of-range', 'El recojo y el destino deben estar en la misma ciudad');
  }
  const straight = distanceKm(pickup, destination);
  if (straight < 0.1) throw new HttpsError('invalid-argument', 'El destino está en el mismo lugar del recojo');
  const km = data.km;
  // Public routes come from the server quote. The legacy internal entry
  // retains its additional geometric bound; a genuine street detour may exceed it.
  if (typeof km !== 'number' || !Number.isFinite(km) || km < straight * 0.9 || (!quote && km > straight * 3 + 1) || km > maxTripKm) {
    throw new HttpsError('invalid-argument', 'La ruta no coincide con el recojo y el destino');
  }
  const payment = data.payment;
  if (!payments.includes(payment as (typeof payments)[number])) {
    throw new HttpsError('invalid-argument', 'Elige cómo vas a pagar');
  }
  const reference = typeof data.reference === 'string' ? data.reference.trim().slice(0, 120) : '';
  const pricing = await currentPricing(db);
  const recommended = quote ? quote.get('recommended') as number : recommendedFare(km, now, pricing);
  const { min, max } = quote
    ? { min: quote.get('min') as number, max: quote.get('max') as number }
    : fareBounds(recommended, pricing);
  const offer = data.offer;
  if (typeof offer !== 'number' || !Number.isFinite(offer) || offer < min - 1e-9 || offer > max + 1e-9) {
    throw new HttpsError('invalid-argument', `Elige entre ${soles(min)} y ${soles(max)}`);
  }

  const userRef = db.doc(`users/${uid}`);
  const requestRef = db.collection('requests').doc();
  await db.runTransaction(async (tx) => {
    const user = await tx.get(userRef);
    activePassenger(user);
    await refuseIfBusy(tx, db, user, now);
    if (quoteRef) validateQuote(await tx.get(quoteRef), uid, now);
    tx.set(requestRef, {
      passengerId: uid,
      passengerName: user.get('name') ?? '',
      passengerRating: user.get('rating') ?? null,
      pickup,
      destination,
      reference,
      geohash: geohash(pickup.lat, pickup.lng),
      km: Math.round(km * 100) / 100,
      recommended,
      offerMin: min,
      offerMax: max,
      offer: tenth(offer),
      round: 1,
      payment,
      night: quote ? quote.get('night') : isNight(now),
      status: 'searching',
      createdAt: Timestamp.fromMillis(now),
      expiresAt: Timestamp.fromMillis(now + requestMinutes * 60_000),
      ...(quoteRef ? { quoteId: quoteRef.id, pricingPolicy: quote!.get('policyVersion') } : {}),
    });
    tx.update(userRef, { activeRequestId: requestRef.id });
    if (quoteRef) tx.update(quoteRef, { status: 'consumed', requestId: requestRef.id });
  });
  return { requestId: requestRef.id, recommended, min, max };
}

function validateQuote(quote: DocumentSnapshot, uid: string, now: number): void {
  if (!quote.exists || quote.get('passengerId') !== uid) throw new HttpsError('not-found', 'Esa cotización no existe');
  if (quote.get('status') !== 'available') throw new HttpsError('failed-precondition', 'La cotización ya fue utilizada');
  const expires = quote.get('expiresAt');
  if (!(expires instanceof Timestamp) || expires.toMillis() <= now) throw new HttpsError('deadline-exceeded', 'Cotiza nuevamente el viaje');
}

/** Public request entry: client distances and prices are never authoritative. */
export async function createQuotedRequestFor(db: Firestore, uid: string, data: Record<string, unknown>, now = Date.now()) {
  id(data.quoteId, 'la cotización');
  return createRideRequestFor(db, uid, data, now);
}

/** One request or trip at a time per person. */
export async function refuseIfBusy(tx: Transaction, db: Firestore, user: DocumentSnapshot, now: number) {
  const tripId = user.get('activeTripId');
  if (typeof tripId === 'string') throw new HttpsError('failed-precondition', 'Ya tienes un viaje en curso');
  const requestId = user.get('activeRequestId');
  if (typeof requestId === 'string') {
    const open = await tx.get(db.doc(`requests/${requestId}`));
    if (open.get('status') === 'searching' && (open.get('expiresAt') as Timestamp).toMillis() > now) {
      throw new HttpsError('failed-precondition', 'Ya estás buscando una moto');
    }
  }
}

/** The passenger's own request, still searching. */
export async function openRequest(tx: Transaction, ref: DocumentReference, uid: string, now: number) {
  const request = await tx.get(ref);
  if (!request.exists || request.get('passengerId') !== uid) {
    throw new HttpsError('not-found', 'Esa solicitud no existe');
  }
  if (request.get('status') !== 'searching') {
    throw new HttpsError('failed-precondition', 'Esa solicitud ya terminó');
  }
  if ((request.get('expiresAt') as Timestamp).toMillis() < now) {
    throw new HttpsError('deadline-exceeded', 'La búsqueda terminó. Pide de nuevo');
  }
  return request;
}

/** RN-07: the passenger raises or lowers the offer and sends it again. */
export async function updateRideOfferFor(
  db: Firestore,
  uid: string,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ offer: number }> {
  const ref = db.doc(`requests/${id(data.requestId, 'la solicitud')}`);
  const pricing = await currentPricing(db);
  return db.runTransaction(async (tx) => {
    const request = await openRequest(tx, ref, uid, now);
    const fallback = fareBounds(request.get('recommended'), pricing);
    const min = request.get('offerMin') ?? fallback.min;
    const max = request.get('offerMax') ?? fallback.max;
    const offer = data.offer;
    if (typeof offer !== 'number' || !Number.isFinite(offer) || offer < min - 1e-9 || offer > max + 1e-9) {
      throw new HttpsError('invalid-argument', `Elige entre ${soles(min)} y ${soles(max)}`);
    }
    // Drivers who accepted the old price have to answer again.
    tx.update(ref, { offer: tenth(offer), round: FieldValue.increment(1) });
    return { offer: tenth(offer) };
  });
}

/** RF-P12: the passenger stops searching. */
export async function cancelRideRequestFor(
  db: Firestore,
  uid: string,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ status: string }> {
  const ref = db.doc(`requests/${id(data.requestId, 'la solicitud')}`);
  await db.runTransaction(async (tx) => {
    await openRequest(tx, ref, uid, now);
    tx.update(ref, { status: 'cancelled', cancelledAt: Timestamp.fromMillis(now) });
    tx.update(db.doc(`users/${uid}`), { activeRequestId: FieldValue.delete() });
  });
  return { status: 'cancelled' };
}

// -------------------------------------------------------------- Offers

/**
 * RN-05, RN-06, RN-58: a driver accepts the passenger's price or
 * counter-offers. Only approved drivers with balance for the commission.
 */
export async function sendRideOfferFor(
  db: Firestore,
  uid: string,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ price: number }> {
  const requestRef = db.doc(`requests/${id(data.requestId, 'la solicitud')}`);
  const at = position(data.position);
  const eta = data.etaMinutes;
  if (typeof eta !== 'number' || !Number.isInteger(eta) || eta < 1) {
    throw new HttpsError('invalid-argument', 'Falta el tiempo de llegada');
  }
  if (eta > maxEtaMinutes) {
    throw new HttpsError('failed-precondition', `Estás a más de ${maxEtaMinutes} minutos del recojo`);
  }
  const pricing = await currentPricing(db);
  return db.runTransaction(async (tx) => {
    const [driver, request] = await Promise.all([tx.get(db.doc(`drivers/${uid}`)), tx.get(requestRef)]);
    if (!driver.exists || driver.get('status') !== 'approved') {
      throw new HttpsError('permission-denied', 'Tu cuenta de conductor no está aprobada');
    }
    if (typeof driver.get('activeTripId') === 'string') {
      throw new HttpsError('failed-precondition', 'Termina tu viaje actual primero');
    }
    // RN-21: an expired SOAT or licence stops the trips until the new one
    // is approved (RF-C25).
    const expired = (field: string) => (driver.get(field) as Timestamp | undefined)?.toMillis() ?? Infinity;
    if (expired('soatExpires') < now) {
      throw new HttpsError('failed-precondition', 'Tu SOAT venció. Envía el nuevo en tu perfil: Modificar y enviar a revisión');
    }
    if (expired('licenseExpires') < now) {
      throw new HttpsError('failed-precondition', 'Tu licencia venció. Envía la nueva en tu perfil: Modificar y enviar a revisión');
    }
    if (!request.exists || request.get('status') !== 'searching'
        || (request.get('expiresAt') as Timestamp).toMillis() < now) {
      throw new HttpsError('failed-precondition', 'Esa solicitud ya no está disponible');
    }
    if (request.get('passengerId') === uid) {
      throw new HttpsError('failed-precondition', 'No puedes llevarte a ti mismo');
    }
    if (distanceKm(at, request.get('pickup')) > maxSearchKm) {
      throw new HttpsError('failed-precondition', 'Estás muy lejos de este recojo');
    }
    const km = request.get('km') as number;
    const commission = inLaunch(pricing, now) ? 0 : commissionFor(km, pricing);
    if (((driver.get('balance') as number | undefined) ?? 0) < commission) {
      throw new HttpsError('failed-precondition', `Necesitas ${soles(commission)} de saldo. Recarga para aceptar viajes`);
    }
    const passengerOffer = request.get('offer') as number;
    let price = passengerOffer;
    let kind: 'accept' | 'counter' = 'accept';
    if (data.kind === 'counter') {
      const asked = data.price;
      const extra = typeof asked === 'number' ? Math.round((asked - passengerOffer) * 100) / 100 : NaN;
      const steps = extra / counterStep;
      if (!(extra > 0 && extra <= maxCounterExtra + 1e-9 && Math.abs(steps - Math.round(steps)) < 1e-6)) {
        throw new HttpsError('invalid-argument', `Sube de S/ 0.50 en S/ 0.50, hasta ${soles(maxCounterExtra)} más`);
      }
      price = tenth(passengerOffer + extra);
      kind = 'counter';
    }
    tx.set(requestRef.collection('offers').doc(uid), {
      driverId: uid,
      // Passengers see only the first name (the owner, 30 Sep 2026).
      driverName: firstNameOf(driver.get('name')),
      plate: driver.get('plate') ?? '',
      moto: [driver.get('brand'), driver.get('model'), driver.get('color')].filter(Boolean).join(' '),
      rating: driver.get('rating') ?? null,
      trips: driver.get('trips') ?? 0,
      rank: driver.get('rank') ?? 'Nuevo',
      price,
      kind,
      round: request.get('round'),
      etaMinutes: eta,
      at,
      createdAt: Timestamp.fromMillis(now),
    });
    return { price };
  });
}

// --------------------------------------------------------------- Trips

/**
 * RF-P10: the passenger picks an offer. In one transaction the request
 * closes, the trip opens with its PIN (RN-62) and both people are busy.
 */
export async function acceptRideOfferFor(
  db: Firestore,
  uid: string,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ tripId: string }> {
  const requestRef = db.doc(`requests/${id(data.requestId, 'la solicitud')}`);
  const driverId = id(data.driverId, 'el conductor');
  const tripRef = db.collection('trips').doc();
  await db.runTransaction(async (tx) => {
    const request = await openRequest(tx, requestRef, uid, now);
    const [offer, driver] = await Promise.all([
      tx.get(requestRef.collection('offers').doc(driverId)),
      tx.get(db.doc(`drivers/${driverId}`)),
    ]);
    if (!offer.exists) throw new HttpsError('not-found', 'Esa oferta ya no está');
    if (offer.get('kind') === 'accept' && offer.get('round') !== request.get('round')) {
      throw new HttpsError('failed-precondition', 'Cambiaste tu oferta: espera la nueva respuesta del conductor');
    }
    if (driver.get('status') !== 'approved' || typeof driver.get('activeTripId') === 'string') {
      throw new HttpsError('failed-precondition', 'Ese conductor ya tomó otro viaje');
    }
    tx.set(tripRef, {
      requestId: requestRef.id,
      passengerId: uid,
      passengerName: request.get('passengerName'),
      driverId,
      // The full name, for support; the passenger's app shows the first.
      driverName: driver.get('name') ?? offer.get('driverName'),
      plate: offer.get('plate'),
      moto: offer.get('moto'),
      price: offer.get('price'),
      km: request.get('km'),
      pickup: request.get('pickup'),
      destination: request.get('destination'),
      reference: request.get('reference'),
      payment: request.get('payment'),
      night: request.get('night'),
      status: 'to_pickup',
      pinTries: 0,
      pinLocked: false,
      createdAt: Timestamp.fromMillis(now),
    });
    // RN-62: only the passenger can read it; the driver's phone never
    // gets it. Leading zeros count: "0472" is a PIN.
    tx.set(tripRef.collection('private').doc('pin'), {
      pin: String(randomInt(0, 10_000)).padStart(4, '0'),
    });
    tx.update(requestRef, { status: 'matched', tripId: tripRef.id, driverId, matchedAt: Timestamp.fromMillis(now) });
    tx.update(db.doc(`users/${uid}`), { activeRequestId: FieldValue.delete(), activeTripId: tripRef.id });
    tx.update(db.doc(`drivers/${driverId}`), { activeTripId: tripRef.id });
  });
  return { tripId: tripRef.id };
}

/** The trip, read by one of its two people. */
export async function tripOf(tx: Transaction, ref: DocumentReference, uid: string, as: 'driver' | 'either') {
  const trip = await tx.get(ref);
  const mine = trip.exists && (trip.get('driverId') === uid || (as === 'either' && trip.get('passengerId') === uid));
  if (!mine) throw new HttpsError('not-found', 'Ese viaje no existe');
  return trip;
}

/** RN-31: "Llegué", only 100 m or closer to the pickup. */
export async function markArrivedFor(
  db: Firestore,
  uid: string,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ status: string }> {
  const ref = db.doc(`trips/${id(data.tripId, 'el viaje')}`);
  const at = position(data.position);
  await db.runTransaction(async (tx) => {
    const trip = await tripOf(tx, ref, uid, 'driver');
    if (trip.get('status') !== 'to_pickup') throw new HttpsError('failed-precondition', 'Ya marcaste que llegaste');
    const away = distanceKm(at, trip.get('pickup'));
    if (away > arriveWithinKm) {
      throw new HttpsError('failed-precondition', `Todavía estás a ${meters(away)} del punto de recojo`);
    }
    tx.update(ref, { status: 'arrived', arrivedAt: Timestamp.fromMillis(now), arrivedPoint: at });
    // RN-31: the chat says it for the driver.
    tx.set(ref.collection('messages').doc(), {
      authorId: uid, role: 'driver', text: 'Ya llegué', automatic: true, at: Timestamp.fromMillis(now),
    });
  });
  return { status: 'arrived' };
}

/**
 * RN-62: "Inicié viaje" only with the PIN the passenger says. The check
 * happens here; after 3 wrong tries the trip locks and support gets a case.
 */
export async function startTripFor(
  db: Firestore,
  uid: string,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<StartResult> {
  const ref = db.doc(`trips/${id(data.tripId, 'el viaje')}`);
  const at = position(data.position);
  const typed = typeof data.pin === 'string' ? data.pin : '';
  const pricing = await currentPricing(db);
  const outcome = await db.runTransaction(async (tx): Promise<StartResult> => {
    const trip = await tripOf(tx, ref, uid, 'driver');
    const pinDoc = await tx.get(ref.collection('private').doc('pin'));
    if (trip.get('pinLocked') === true) return { result: 'locked' };
    if (trip.get('status') !== 'arrived') {
      throw new HttpsError('failed-precondition', 'Primero marca que llegaste');
    }
    const away = distanceKm(at, trip.get('pickup'));
    if (away > arriveWithinKm) {
      throw new HttpsError('failed-precondition', `Estás a ${meters(away)} del punto de recojo`);
    }
    const pin = String(pinDoc.get('pin') ?? '');
    const right = /^\d{4}$/.test(typed) && timingSafeEqual(Buffer.from(typed), Buffer.from(pin));
    if (!right) {
      const tries = ((trip.get('pinTries') as number | undefined) ?? 0) + 1;
      const locked = tries >= maxPinTries;
      tx.update(ref, { pinTries: tries, pinLocked: locked });
      if (locked) {
        tx.set(db.collection('complaints').doc(), {
          status: 'open',
          category: 'PIN bloqueado',
          system: true,
          tripId: ref.id,
          uid: trip.get('passengerId'),
          authorName: trip.get('passengerName'),
          driverId: uid,
          driverName: trip.get('driverName'),
          plate: trip.get('plate'),
          text: `El conductor ingresó un PIN incorrecto ${maxPinTries} veces. Confirmar con el pasajero que subió a la moto correcta.`,
          createdAt: Timestamp.fromMillis(now),
        });
        return { result: 'locked' };
      }
      return { result: 'wrong', triesLeft: maxPinTries - tries };
    }
    const arrivedAt = (trip.get('arrivedAt') as Timestamp).toMillis();
    const surcharge = waitSurcharge(now - arrivedAt, pricing);
    tx.update(ref, {
      status: 'in_progress',
      startedAt: Timestamp.fromMillis(now),
      startPoint: at,
      waitSurcharge: surcharge,
    });
    return { result: 'started', waitSurcharge: surcharge };
  });
  return outcome;
}

/**
 * RF-C14: the trip ends. The commission leaves the driver's balance in the
 * same transaction (RN-11), except in the launch month (RN-28), and the
 * PIN is erased: it is no use any more.
 */
export async function finishTripFor(
  db: Firestore,
  uid: string,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ total: number; surcharge: number; commission: number; commissionWaived: number; balance: number }> {
  const ref = db.doc(`trips/${id(data.tripId, 'el viaje')}`);
  const at = position(data.position);
  const pricing = await currentPricing(db);
  return db.runTransaction(async (tx) => {
    const trip = await tripOf(tx, ref, uid, 'driver');
    const driverRef = db.doc(`drivers/${uid}`);
    const driver = await tx.get(driverRef);
    if (trip.get('status') !== 'in_progress') {
      throw new HttpsError('failed-precondition', 'El viaje no está en curso');
    }
    const waived = inLaunch(pricing, now);
    const due = commissionFor(trip.get('km'), pricing);
    const commission = waived ? 0 : due;
    const surcharge = (trip.get('waitSurcharge') as number | undefined) ?? 0;
    const balance = cents(((driver.get('balance') as number | undefined) ?? 0) - commission);
    const total = cents((trip.get('price') as number) + surcharge);
    tx.update(ref, {
      status: 'finished',
      finishedAt: Timestamp.fromMillis(now),
      endPoint: at,
      total,
      commission,
      commissionWaived: waived,
    });
    tx.update(driverRef, { balance, activeTripId: FieldValue.delete(), trips: FieldValue.increment(1) });
    if (commission > 0) {
      tx.set(db.collection('walletMoves').doc(), {
        driverId: uid,
        type: 'commission',
        amount: -commission,
        balanceAfter: balance,
        tripId: ref.id,
        at: Timestamp.fromMillis(now),
      });
    }
    tx.update(db.doc(`users/${trip.get('passengerId')}`), {
      activeTripId: FieldValue.delete(),
      tripsCount: FieldValue.increment(1),
    });
    tx.delete(ref.collection('private').doc('pin'));
    // RN-30: in the launch month the driver sees what it would have cost.
    return { total, surcharge, commission, commissionWaived: waived ? due : 0, balance };
  });
}

/**
 * RN-35: a warning for the passenger (no money). It counts 90 days; the
 * third one suspends the account until support lifts it.
 */
export async function warnPassenger(
  tx: Transaction,
  db: Firestore,
  passengerId: string,
  tripId: string,
  reason: string,
  now: number,
): Promise<() => void> {
  const since = Timestamp.fromMillis(now - warningDays * 86_400_000);
  const active = await tx.get(
    db.collection('sanctions').where('uid', '==', passengerId).where('kind', '==', 'warning').where('at', '>=', since),
  );
  // Reads first, writes after: the caller runs this once its reads are done.
  return () => {
    tx.set(db.collection('sanctions').doc(), {
      uid: passengerId,
      kind: 'warning',
      reason,
      tripId,
      by: 'system',
      at: Timestamp.fromMillis(now),
      expiresAt: Timestamp.fromMillis(now + warningDays * 86_400_000),
    });
    const count = active.size + 1;
    tx.update(db.doc(`users/${passengerId}`), {
      warnings: count,
      activeTripId: FieldValue.delete(),
      ...(count >= warningsToSuspend
        ? {
            status: 'suspended',
            permanent: false,
            suspendedUntil: null,
            suspensionReason: `${warningsToSuspend} advertencias en ${warningDays} días (RN-35)`,
          }
        : {}),
    });
  };
}

/**
 * RF-P12, RF-C13: either person cancels before the trip starts. The
 * passenger cancelling with the driver already waiting gets a warning.
 */
export async function cancelTripFor(
  db: Firestore,
  uid: string,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ status: string; warned: boolean }> {
  const ref = db.doc(`trips/${id(data.tripId, 'el viaje')}`);
  const reason = typeof data.reason === 'string' ? data.reason.trim().slice(0, 200) : '';
  return db.runTransaction(async (tx) => {
    const trip = await tripOf(tx, ref, uid, 'either');
    const status = trip.get('status');
    if (status !== 'to_pickup' && status !== 'arrived') {
      throw new HttpsError('failed-precondition', 'Este viaje ya no se puede cancelar');
    }
    const byPassenger = trip.get('passengerId') === uid;
    const passengerId = trip.get('passengerId') as string;
    const warn = byPassenger && status === 'arrived'
      ? await warnPassenger(tx, db, passengerId, ref.id, 'Canceló con el conductor esperando', now)
      : null;
    tx.update(ref, {
      status: 'cancelled',
      cancelledBy: byPassenger ? 'passenger' : 'driver',
      cancelReason: reason,
      cancelledAt: Timestamp.fromMillis(now),
    });
    tx.update(db.doc(`drivers/${trip.get('driverId')}`), {
      activeTripId: FieldValue.delete(),
      // Section 4.11: cancelling after accepting counts against the rank.
      ...(byPassenger ? {} : { cancels: FieldValue.increment(1) }),
    });
    if (warn) {
      warn();
    } else {
      tx.update(db.doc(`users/${passengerId}`), { activeTripId: FieldValue.delete() });
    }
    tx.delete(ref.collection('private').doc('pin'));
    return { status: 'cancelled', warned: warn != null };
  });
}

/**
 * RN-35: "No se presentó", after the minutes the owner set and only
 * still at the agreed point, so a driver cannot mark it from elsewhere.
 */
export async function markNoShowFor(
  db: Firestore,
  uid: string,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ status: string }> {
  const ref = db.doc(`trips/${id(data.tripId, 'el viaje')}`);
  const at = position(data.position);
  const pricing = await currentPricing(db);
  await db.runTransaction(async (tx) => {
    const trip = await tripOf(tx, ref, uid, 'driver');
    if (trip.get('status') !== 'arrived') throw new HttpsError('failed-precondition', 'Primero marca que llegaste');
    const waited = now - (trip.get('arrivedAt') as Timestamp).toMillis();
    if (waited < pricing.noShowAfterMinutes * 60_000) {
      throw new HttpsError('failed-precondition', `Espera ${pricing.noShowAfterMinutes} minutos desde que llegaste`);
    }
    const away = distanceKm(at, trip.get('pickup')) * 1000;
    if (away > pricing.noShowMeters) {
      throw new HttpsError('failed-precondition', `Tienes que estar a ${pricing.noShowMeters} m o menos del punto de recojo`);
    }
    const warn = await warnPassenger(tx, db, trip.get('passengerId'), ref.id, 'No se presentó', now);
    tx.update(ref, { status: 'cancelled', cancelledBy: 'no_show', cancelledAt: Timestamp.fromMillis(now), noShowPoint: at });
    tx.update(db.doc(`drivers/${uid}`), { activeTripId: FieldValue.delete() });
    warn();
    tx.delete(ref.collection('private').doc('pin'));
  });
  return { status: 'cancelled' };
}

// ------------------------------------------------------ SOS and reviews

/**
 * RF-P15, RF-C19: the SOS button. Support sees it at once in the panel,
 * with the trip, both people and where it was pressed (RN-23: it cannot
 * be deleted).
 */
export async function sendSosFor(
  db: Firestore,
  uid: string,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ alertId: string }> {
  const ref = db.doc(`trips/${id(data.tripId, 'el viaje')}`);
  const trip = await ref.get();
  const byPassenger = trip.exists && trip.get('passengerId') === uid;
  if (!trip.exists || (!byPassenger && trip.get('driverId') !== uid)) {
    throw new HttpsError('not-found', 'Ese viaje no existe');
  }
  let location: GeoPoint | null = null;
  try {
    const at = position(data.position);
    location = new GeoPoint(at.lat, at.lng);
  } catch {
    // Without GPS the alert still goes out, with the trip's places.
  }
  const alert = await db.collection('sosAlerts').add({
    status: 'open',
    by: byPassenger ? 'passenger' : 'driver',
    byName: byPassenger ? trip.get('passengerName') : trip.get('driverName'),
    uid,
    tripId: ref.id,
    passengerId: trip.get('passengerId'),
    passengerName: trip.get('passengerName'),
    driverId: trip.get('driverId'),
    driverName: trip.get('driverName'),
    plate: trip.get('plate'),
    location,
    automatic: data.automatic === true,
    createdAt: Timestamp.fromMillis(now),
  });
  return { alertId: alert.id };
}

export async function reviewTripFor(
  db: Firestore,
  uid: string,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ saved: true }> {
  const ref = db.doc(`trips/${id(data.tripId, 'el viaje')}`);
  const stars = data.stars;
  if (typeof stars !== 'number' || !Number.isInteger(stars) || stars < 1 || stars > 5) {
    throw new HttpsError('invalid-argument', 'Elige de 1 a 5 estrellas');
  }
  await db.runTransaction(async (tx) => {
    const trip = await tripOf(tx, ref, uid, 'either');
    if (trip.get('status') !== 'finished') {
      throw new HttpsError('failed-precondition', 'Solo se califica un viaje terminado');
    }
    const byPassenger = trip.get('passengerId') === uid;
    // Drivers rate with stars only; passengers add ready-made messages.
    const comment = byPassenger ? reviewComment(data.comment, stars) : '';
    const reviewRef = db.doc(`reviews/${ref.id}_${byPassenger ? 'passenger' : 'driver'}`);
    const rated = byPassenger
      ? db.doc(`drivers/${trip.get('driverId')}`)
      : db.doc(`users/${trip.get('passengerId')}`);
    const [previous, person] = await Promise.all([tx.get(reviewRef), tx.get(rated)]);
    if (previous.exists) throw new HttpsError('already-exists', 'Ya calificaste este viaje');
    const sum = ((person.get('ratingSum') as number | undefined) ?? 0) + stars;
    const count = ((person.get('ratingCount') as number | undefined) ?? 0) + 1;
    tx.set(reviewRef, {
      tripId: ref.id,
      byRole: byPassenger ? 'passenger' : 'driver',
      authorId: uid,
      authorName: (byPassenger ? trip.get('passengerName') : trip.get('driverName')) ?? '',
      targetId: byPassenger ? trip.get('driverId') : trip.get('passengerId'),
      targetName: (byPassenger ? trip.get('driverName') : trip.get('passengerName')) ?? '',
      plate: trip.get('plate') ?? '',
      stars,
      comment,
      hidden: false,
      at: Timestamp.fromMillis(now),
    });
    tx.set(rated, { ratingSum: sum, ratingCount: count, rating: Math.round((sum / count) * 10) / 10 }, { merge: true });
    // Each one sees the stars they gave in their trip history.
    tx.update(ref, { [byPassenger ? 'passengerStars' : 'driverStars']: stars });
  });
  return { saved: true };
}

/**
 * RN-50: support hides a fake review (a friend's five stars, a revenge
 * one-star); it stops counting in the rating. Showing it again counts it
 * again. Every change stays in the history with the reason.
 */
export async function setReviewHiddenFor(
  db: Firestore,
  staff: Staff,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ hidden: boolean; rating: number | null }> {
  const reviewId = typeof data.id === 'string' && /^[A-Za-z0-9]{1,64}_(passenger|driver)$/.test(data.id) ? data.id : null;
  if (!reviewId) throw new HttpsError('invalid-argument', 'Falta la reseña');
  const hidden = data.hidden === true;
  const reason = requiredReason(data.reason);
  const ref = db.doc(`reviews/${reviewId}`);
  return db.runTransaction(async (tx) => {
    const review = await tx.get(ref);
    if (!review.exists) throw new HttpsError('not-found', 'Esa reseña no existe');
    // A passenger's review rates the driver; a driver's, the passenger.
    const byPassenger = reviewId.endsWith('_passenger');
    const target = db.doc(`${byPassenger ? 'drivers' : 'users'}/${review.get('targetId')}`);
    const person = await tx.get(target);
    const current = (person.get('rating') as number | undefined) ?? null;
    if (review.get('hidden') === hidden) return { hidden, rating: current };
    const stars = review.get('stars') as number;
    const sum = ((person.get('ratingSum') as number | undefined) ?? 0) + (hidden ? -stars : stars);
    const count = ((person.get('ratingCount') as number | undefined) ?? 0) + (hidden ? -1 : 1);
    const rating = count > 0 ? Math.round((sum / count) * 10) / 10 : null;
    tx.set(
      target,
      { ratingSum: Math.max(0, sum), ratingCount: Math.max(0, count), rating: rating ?? FieldValue.delete() },
      { merge: true },
    );
    tx.update(ref, hidden
      ? { hidden, hiddenReason: reason, hiddenBy: staff.uid, hiddenByName: staff.name, hiddenAt: Timestamp.fromMillis(now) }
      : { hidden, hiddenReason: FieldValue.delete(), hiddenBy: FieldValue.delete(), hiddenByName: FieldValue.delete(), hiddenAt: FieldValue.delete() });
    audit(db, staff, {
      action: hidden ? 'review_hidden' : 'review_shown',
      targetType: 'review',
      targetId: reviewId,
      before: { hidden: !hidden, rating: current },
      after: { hidden, rating },
      reason,
    }, tx);
    return { hidden, rating };
  });
}
