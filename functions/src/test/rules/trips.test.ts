// Runs against the Firestore emulator: `npm run test:rules`.
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import { initializeApp } from 'firebase-admin/app';
import { Timestamp, getFirestore } from 'firebase-admin/firestore';

import {
  acceptRideOfferFor,
  cancelRideRequestFor,
  cancelTripFor,
  commissionFor,
  createRideRequestFor,
  fareBounds,
  finishTripFor,
  geohash,
  isNight,
  markArrivedFor,
  markNoShowFor,
  recommendedFare,
  reviewComment,
  reviewTripFor,
  sendRideOfferFor,
  sendSosFor,
  setReviewHiddenFor,
  startTripFor,
  updateRideOfferFor,
  waitSurcharge,
} from '../../trips.js';
import { defaultPricing } from '../../pricing.js';

const app = initializeApp({ projectId: 'demo-motoya' }, 'trips-test');
const db = getFirestore(app);

// Plaza Mayor to the Terminal Terrestre, about 1.6 km in a straight line.
const plaza = { lat: -13.1588, lng: -74.2243, name: 'Plaza Mayor', detail: 'Huamanga' };
const terminal = { lat: -13.1497, lng: -74.2135, name: 'Terminal', detail: 'Emadi' };
const nearPlaza = { lat: -13.1589, lng: -74.2244 }; // ~15 m away
const farAway = { lat: -13.1650, lng: -74.2243 }; // ~700 m away

// 10:00 a. m. in Lima: no night surcharge.
const morning = Date.UTC(2026, 9, 5, 15, 0, 0);

async function clear() {
  for (const name of ['users', 'drivers', 'requests', 'trips', 'walletMoves', 'sanctions', 'complaints', 'config', 'sosAlerts', 'reviews']) {
    const docs = await db.collection(name).listDocuments();
    await Promise.all(docs.map((d) => db.recursiveDelete(d)));
  }
}

beforeEach(async () => {
  await clear();
  await db.doc('users/ana').set({ name: 'Ana', status: 'active' });
  await db.doc('users/bea').set({ name: 'Bea', status: 'active' });
  await db.doc('drivers/luis').set({
    name: 'Luis Gómez', status: 'approved', balance: 10, plate: '5520-4C', brand: 'Honda', model: 'CB190R', color: 'Rojo',
    rating: 4.7, trips: 18, rank: 'Nuevo',
  });
  await db.doc('drivers/raul').set({ name: 'Raúl', status: 'in_review', balance: 10 });
});

const fails = (promise: Promise<unknown>, code: string) => assert.rejects(promise, { code });

async function request(at = morning, offer?: number) {
  const km = 2.1;
  const recommended = recommendedFare(km, at, defaultPricing);
  return createRideRequestFor(db, 'ana', {
    pickup: plaza, destination: terminal, km, offer: offer ?? recommended, payment: 'cash', reference: 'puerta verde',
  }, at);
}

/** A request answered by Luis at the passenger's price and accepted. */
async function acceptedTrip(at = morning) {
  const { requestId } = await request(at);
  await sendRideOfferFor(db, 'luis', { requestId, position: nearPlaza, etaMinutes: 4 }, at);
  const { tripId } = await acceptRideOfferFor(db, 'ana', { requestId, driverId: 'luis' }, at);
  return { requestId, tripId };
}

const pinOf = async (tripId: string) => (await db.doc(`trips/${tripId}/private/pin`).get()).get('pin') as string;

test('fares follow section 4 of the requirements', () => {
  assert.equal(recommendedFare(2.1, morning, defaultPricing), 4.5);
  assert.equal(recommendedFare(0.5, morning, defaultPricing), 3); // RN-04 minimum
  const night = Date.UTC(2026, 9, 5, 5, 0, 0); // midnight in Lima
  assert.equal(isNight(night), true);
  assert.equal(recommendedFare(2.1, night, defaultPricing), 6.5); // RN-60
  // 70 % of S/ 4.50 is S/ 3.15: the lowest round price above it.
  assert.deepEqual(fareBounds(4.5, defaultPricing), { min: 3.5, max: 9 });
  // S/ 0.50 steps, easy to pay in coins (the owner, 30 Sep 2026).
  assert.equal(recommendedFare(1.8, morning, defaultPricing), 4);
  assert.equal(recommendedFare(2.6, morning, defaultPricing), 5.5);
  assert.equal(commissionFor(3.2, defaultPricing), 1.07); // RN-11
  assert.equal(waitSurcharge(4 * 60_000, defaultPricing), 0);
  assert.equal(waitSurcharge(7.5 * 60_000, defaultPricing), 1); // 2 full minutes past the 5 free
  assert.equal(geohash(-13.1588, -74.2243).length, 6);
});

test('a request is priced by the server and checked', async () => {
  const done = await request();
  assert.equal(done.recommended, 4.5);
  const saved = await db.doc(`requests/${done.requestId}`).get();
  assert.equal(saved.get('status'), 'searching');
  assert.equal(saved.get('reference'), 'puerta verde');
  assert.equal((await db.doc('users/ana').get()).get('activeRequestId'), done.requestId);
  // One at a time.
  await fails(request(), 'failed-precondition');
  await cancelRideRequestFor(db, 'ana', { requestId: done.requestId }, morning);

  const base = { pickup: plaza, destination: terminal, payment: 'cash' };
  // An offer outside 70 %–200 % (RN-03).
  await fails(createRideRequestFor(db, 'ana', { ...base, km: 2.1, offer: 1 }, morning), 'invalid-argument');
  await fails(createRideRequestFor(db, 'ana', { ...base, km: 2.1, offer: 20 }, morning), 'invalid-argument');
  // A route shorter than the straight line (to lower the fare).
  await fails(createRideRequestFor(db, 'ana', { ...base, km: 0.4, offer: 3 }, morning), 'invalid-argument');
  // Outside Huamanga (the owner, 29 Sep 2026): Quinua, Huanta, Cangallo, Lima.
  for (const [name, lat, lng] of [
    ['Quinua', -13.05, -74.14], ['Huanta', -12.9355, -74.2479], ['Cangallo', -13.629, -74.144], ['Lima', -12.0464, -77.0428],
  ] as const) {
    const far = { lat, lng, name, detail: '' };
    await assert.rejects(
      createRideRequestFor(db, 'ana', { ...base, destination: far, km: 30, offer: 4.5 }, morning),
      { code: 'out-of-range', message: /solo funciona dentro de la ciudad de Huamanga/ },
    );
    await fails(createRideRequestFor(db, 'ana', { ...base, pickup: far, km: 30, offer: 4.5 }, morning), 'out-of-range');
  }
  // A suspended passenger cannot ask (RN-43).
  await db.doc('users/ana').update({ status: 'suspended' });
  await fails(request(), 'permission-denied');
});

test('drivers answer within the rules, and the passenger can change the offer', async () => {
  const { requestId } = await request();
  // Not approved, too far, too late.
  await fails(sendRideOfferFor(db, 'raul', { requestId, position: nearPlaza, etaMinutes: 3 }, morning), 'permission-denied');
  await fails(sendRideOfferFor(db, 'luis', { requestId, position: { lat: -13.20, lng: -74.2243 }, etaMinutes: 3 }, morning), 'failed-precondition');
  await fails(sendRideOfferFor(db, 'luis', { requestId, position: nearPlaza, etaMinutes: 12 }, morning), 'failed-precondition');
  // Counter-offers go up in S/ 0.50 steps, up to S/ 3.00 (RN-06).
  await fails(sendRideOfferFor(db, 'luis', { requestId, position: nearPlaza, etaMinutes: 3, kind: 'counter', price: 4.8 }, morning), 'invalid-argument');
  await fails(sendRideOfferFor(db, 'luis', { requestId, position: nearPlaza, etaMinutes: 3, kind: 'counter', price: 8 }, morning), 'invalid-argument');
  assert.deepEqual(
    await sendRideOfferFor(db, 'luis', { requestId, position: nearPlaza, etaMinutes: 3, kind: 'counter', price: 5.5 }, morning),
    { price: 5.5 },
  );
  // Without balance for the commission (RN-12).
  await db.doc('drivers/luis').update({ balance: 0.2 });
  await fails(sendRideOfferFor(db, 'luis', { requestId, position: nearPlaza, etaMinutes: 3 }, morning), 'failed-precondition');
  await db.doc('drivers/luis').update({ balance: 10 });

  // An accept at the old price stops counting once the passenger changes it.
  await sendRideOfferFor(db, 'luis', { requestId, position: nearPlaza, etaMinutes: 3 }, morning);
  assert.deepEqual(await updateRideOfferFor(db, 'ana', { requestId, offer: 5 }, morning), { offer: 5 });
  await fails(acceptRideOfferFor(db, 'ana', { requestId, driverId: 'luis' }, morning), 'failed-precondition');
  // Someone else's request.
  await fails(updateRideOfferFor(db, 'bea', { requestId, offer: 5 }, morning), 'not-found');
});

test('accepting an offer opens the trip with a PIN only the passenger has', async () => {
  const { requestId, tripId } = await acceptedTrip();
  const trip = await db.doc(`trips/${tripId}`).get();
  assert.equal(trip.get('status'), 'to_pickup');
  assert.equal(trip.get('price'), 4.5);
  assert.equal(trip.get('pin'), undefined);
  assert.match(await pinOf(tripId), /^\d{4}$/);
  assert.equal((await db.doc(`requests/${requestId}`).get()).get('status'), 'matched');
  assert.equal((await db.doc('users/ana').get()).get('activeTripId'), tripId);
  assert.equal((await db.doc('drivers/luis').get()).get('activeTripId'), tripId);
  // The driver is busy: no offers to others.
  await db.doc('users/bea').update({ status: 'active' });
  const other = await createRideRequestFor(db, 'bea', { pickup: plaza, destination: terminal, km: 2.1, offer: 4.5, payment: 'yape' }, morning);
  await fails(sendRideOfferFor(db, 'luis', { requestId: other.requestId, position: nearPlaza, etaMinutes: 3 }, morning), 'failed-precondition');
});

test('a whole trip: Llegué at 100 m, the PIN, the wait and the commission', async () => {
  const { tripId } = await acceptedTrip();
  // RN-31: not from 700 m away.
  await fails(markArrivedFor(db, 'luis', { tripId, position: farAway }, morning), 'failed-precondition');
  await markArrivedFor(db, 'luis', { tripId, position: nearPlaza }, morning);
  // The passenger cannot mark it for the driver.
  await fails(markArrivedFor(db, 'ana', { tripId, position: nearPlaza }, morning), 'not-found');

  const pin = await pinOf(tripId);
  const wrong = pin === '0000' ? '1111' : '0000';
  assert.deepEqual(await startTripFor(db, 'luis', { tripId, pin: wrong, position: nearPlaza }, morning), { result: 'wrong', triesLeft: 2 });
  // Started 7 minutes after arriving: 2 paid minutes (RN-33).
  const started = morning + 7 * 60_000;
  assert.deepEqual(await startTripFor(db, 'luis', { tripId, pin, position: nearPlaza }, started), { result: 'started', waitSurcharge: 1 });

  const done = await finishTripFor(db, 'luis', { tripId, position: terminal }, started + 10 * 60_000);
  assert.deepEqual(done, { total: 5.5, surcharge: 1, commission: 0.7, commissionWaived: 0, balance: 9.3 });
  // "Ya llegué" went to the chat by itself (RN-31).
  const chat = await db.collection(`trips/${tripId}/messages`).get();
  assert.equal(chat.docs[0].get('text'), 'Ya llegué');
  assert.equal(chat.docs[0].get('automatic'), true);
  const trip = await db.doc(`trips/${tripId}`).get();
  assert.equal(trip.get('status'), 'finished');
  assert.equal((await db.doc(`trips/${tripId}/private/pin`).get()).exists, false);
  const moves = await db.collection('walletMoves').where('tripId', '==', tripId).get();
  assert.equal(moves.size, 1);
  assert.equal(moves.docs[0].get('amount'), -0.7);
  assert.equal((await db.doc('drivers/luis').get()).get('activeTripId'), undefined);
  assert.equal((await db.doc('users/ana').get()).get('tripsCount'), 1);
});

test('three wrong PINs lock the start and open a case for support', async () => {
  const { tripId } = await acceptedTrip();
  await markArrivedFor(db, 'luis', { tripId, position: nearPlaza }, morning);
  const pin = await pinOf(tripId);
  const wrong = pin === '0000' ? '1111' : '0000';
  await startTripFor(db, 'luis', { tripId, pin: wrong, position: nearPlaza }, morning);
  await startTripFor(db, 'luis', { tripId, pin: wrong, position: nearPlaza }, morning);
  assert.deepEqual(await startTripFor(db, 'luis', { tripId, pin: wrong, position: nearPlaza }, morning), { result: 'locked' });
  // Not even the right one now.
  assert.deepEqual(await startTripFor(db, 'luis', { tripId, pin, position: nearPlaza }, morning), { result: 'locked' });
  const cases = await db.collection('complaints').where('tripId', '==', tripId).get();
  assert.equal(cases.size, 1);
  assert.equal(cases.docs[0].get('category'), 'PIN bloqueado');
});

test('no commission in the launch month', async () => {
  await db.doc('config/pricing').set({
    launchStart: Timestamp.fromMillis(morning - 86_400_000),
    launchEnd: Timestamp.fromMillis(morning + 86_400_000),
  });
  await db.doc('drivers/luis').update({ balance: 0 });
  const { tripId } = await acceptedTrip();
  await markArrivedFor(db, 'luis', { tripId, position: nearPlaza }, morning);
  await startTripFor(db, 'luis', { tripId, pin: await pinOf(tripId), position: nearPlaza }, morning);
  const done = await finishTripFor(db, 'luis', { tripId, position: terminal }, morning + 600_000);
  assert.equal(done.commission, 0);
  assert.equal(done.commissionWaived, 0.7); // RN-30: what it would have been
  assert.equal((await db.collection('walletMoves').get()).size, 0);
});

test('no-show and late cancels are warnings; the third suspends', async () => {
  // A driver cancelling costs the passenger nothing.
  let { tripId } = await acceptedTrip();
  assert.deepEqual(await cancelTripFor(db, 'luis', { tripId, reason: 'Se me pinchó la llanta' }, morning), { status: 'cancelled', warned: false });
  assert.equal((await db.doc('drivers/luis').get()).get('cancels'), 1);

  for (let i = 0; i < 3; i++) {
    const at = morning + (i + 1) * 3_600_000;
    ({ tripId } = await acceptedTrip(at));
    await markArrivedFor(db, 'luis', { tripId, position: nearPlaza }, at);
    if (i === 0) {
      // "No se presentó": not before the minutes, not from afar.
      await fails(markNoShowFor(db, 'luis', { tripId, position: nearPlaza }, at + 60_000), 'failed-precondition');
      await fails(markNoShowFor(db, 'luis', { tripId, position: farAway }, at + 4 * 60_000), 'failed-precondition');
      await markNoShowFor(db, 'luis', { tripId, position: nearPlaza }, at + 4 * 60_000);
    } else {
      const done = await cancelTripFor(db, 'ana', { tripId }, at + 60_000);
      assert.equal(done.warned, true);
    }
  }
  const user = await db.doc('users/ana').get();
  assert.equal(user.get('warnings'), 3);
  assert.equal(user.get('status'), 'suspended');
  assert.equal(user.get('activeTripId'), undefined);
  assert.equal((await db.collection('sanctions').where('uid', '==', 'ana').get()).size, 3);
  await fails(request(morning + 5 * 3_600_000), 'permission-denied');
});

test('an expired SOAT or licence stops the offers (RN-21)', async () => {
  const { requestId } = await request();
  const yesterday = Timestamp.fromMillis(morning - 86_400_000);
  await db.doc('drivers/luis').update({ soatExpires: yesterday });
  await assert.rejects(
    sendRideOfferFor(db, 'luis', { requestId, position: nearPlaza, etaMinutes: 4 }, morning),
    { code: 'failed-precondition', message: /SOAT venció/ },
  );
  await db.doc('drivers/luis').update({
    soatExpires: Timestamp.fromMillis(morning + 86_400_000),
    licenseExpires: yesterday,
  });
  await assert.rejects(
    sendRideOfferFor(db, 'luis', { requestId, position: nearPlaza, etaMinutes: 4 }, morning),
    { code: 'failed-precondition', message: /licencia venció/ },
  );
});

test('SOS reaches support with the trip and the place', async () => {
  const { tripId } = await acceptedTrip();
  await fails(sendSosFor(db, 'bea', { tripId, position: nearPlaza }, morning), 'not-found');
  await sendSosFor(db, 'ana', { tripId, position: nearPlaza, automatic: false }, morning);
  const alerts = await db.collection('sosAlerts').get();
  assert.equal(alerts.size, 1);
  const alert = alerts.docs[0];
  assert.equal(alert.get('status'), 'open');
  assert.equal(alert.get('by'), 'passenger');
  assert.equal(alert.get('driverName'), 'Luis Gómez');
  assert.equal(alert.get('location').latitude, nearPlaza.lat);
});

test('each person rates the other once, after the trip', async () => {
  const { tripId } = await acceptedTrip();
  await fails(reviewTripFor(db, 'ana', { tripId, stars: 5 }, morning), 'failed-precondition');
  await markArrivedFor(db, 'luis', { tripId, position: nearPlaza }, morning);
  await startTripFor(db, 'luis', { tripId, pin: await pinOf(tripId), position: nearPlaza }, morning);
  await finishTripFor(db, 'luis', { tripId, position: terminal }, morning + 600_000);
  await fails(reviewTripFor(db, 'ana', { tripId, stars: 6 }, morning), 'invalid-argument');
  // Only ready-made messages that fit the stars survive; typed text and
  // complaints on a good review are dropped (the owner, 29 Sep 2026).
  await reviewTripFor(
    db,
    'ana',
    { tripId, stars: 4, comment: 'Me dio casco. Eres un idiota. Manejó con cuidado. Llegó tarde' },
    morning,
  );
  await fails(reviewTripFor(db, 'ana', { tripId, stars: 5 }, morning), 'already-exists');
  await reviewTripFor(db, 'luis', { tripId, stars: 5, comment: 'Muy amable' }, morning);
  const luis = await db.doc('drivers/luis').get();
  assert.equal(luis.get('ratingCount'), 1);
  assert.equal(luis.get('rating'), 4);
  assert.equal((await db.doc('users/ana').get()).get('rating'), 5);
  const rated = await db.doc(`trips/${tripId}`).get();
  assert.equal(rated.get('passengerStars'), 4);
  assert.equal(rated.get('driverStars'), 5);
  const byAna = await db.doc(`reviews/${tripId}_passenger`).get();
  assert.equal(byAna.get('comment'), 'Manejó con cuidado. Me dio casco');
  // Drivers rate with stars only.
  assert.equal((await db.doc(`reviews/${tripId}_driver`).get()).get('comment'), '');
});

test('support hides a fake review and it stops counting (RN-50)', async () => {
  const { tripId } = await acceptedTrip();
  await markArrivedFor(db, 'luis', { tripId, position: nearPlaza }, morning);
  await startTripFor(db, 'luis', { tripId, pin: await pinOf(tripId), position: nearPlaza }, morning);
  await finishTripFor(db, 'luis', { tripId, position: terminal }, morning + 600_000);
  await db.doc('drivers/luis').set({ ratingSum: 10, ratingCount: 2, rating: 5 }, { merge: true });
  await reviewTripFor(db, 'ana', { tripId, stars: 1, comment: 'Fue descortés' }, morning);
  assert.equal((await db.doc('drivers/luis').get()).get('rating'), 3.7);

  const rosa = { uid: 'rosa', name: 'Rosa', role: 'agent' as const };
  const id = `${tripId}_passenger`;
  await fails(setReviewHiddenFor(db, rosa, { id, hidden: true }), 'invalid-argument');
  await fails(setReviewHiddenFor(db, rosa, { id: 'x/../y', hidden: true, reason: 'Venganza' }), 'invalid-argument');
  const hidden = await setReviewHiddenFor(db, rosa, { id, hidden: true, reason: 'Venganza por otro viaje' });
  assert.deepEqual(hidden, { hidden: true, rating: 5 });
  const review = await db.doc(`reviews/${id}`).get();
  assert.equal(review.get('hidden'), true);
  assert.equal(review.get('hiddenByName'), 'Rosa');
  assert.equal(review.get('authorName'), 'Ana');
  assert.equal(review.get('targetName'), 'Luis Gómez');
  // Hiding twice changes nothing.
  assert.deepEqual(await setReviewHiddenFor(db, rosa, { id, hidden: true, reason: 'Otra vez' }), { hidden: true, rating: 5 });
  assert.equal((await db.doc('drivers/luis').get()).get('ratingCount'), 2);
  // Shown again, it counts again.
  await setReviewHiddenFor(db, rosa, { id, hidden: false, reason: 'Era real, lo confirmó' });
  const luis = await db.doc('drivers/luis').get();
  assert.equal(luis.get('ratingCount'), 3);
  assert.equal(luis.get('rating'), 3.7);
  const history = await db.collection('audit').where('targetId', '==', id).get();
  assert.deepEqual(history.docs.map((d) => d.get('action')).sort(), ['review_hidden', 'review_shown']);
});

test('review messages: the ones that fit the stars, in order', () => {
  assert.equal(reviewComment('Llegó tarde. Manejó muy rápido', 2), 'Manejó muy rápido. Llegó tarde');
  assert.equal(reviewComment('Llegó tarde', 5), '');
  assert.equal(reviewComment('Muy amable.', 5), 'Muy amable');
  assert.equal(reviewComment(42, 5), '');
  assert.equal(reviewComment('', 1), '');
});
