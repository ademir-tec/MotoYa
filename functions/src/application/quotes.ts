import type { DocumentStore } from './ports.js';
import type { RoutingGateway } from './routing_port.js';
import { ApplicationError } from '../domain/errors.js';
import { Instant } from '../domain/values.js';
import { distanceKm, fareBounds, isNight, maxTripKm, point, recommendedFare, serviceAreaOf } from '../domain/trips.js';
import { activePassenger, currentPricing } from './trips.js';

export const quoteTtlMs = 5 * 60_000;
export const quotesPerMinute = 10;

export async function createQuoteFor(db: DocumentStore, routing: RoutingGateway, uid: string,
  data: Record<string, unknown>, now = Date.now()) {
  activePassenger(await db.doc(`users/${uid}`).get());
  const pickup = point(data.pickup, 'el punto de recojo');
  const destination = point(data.destination, 'el destino');
  const straight = distanceKm(pickup, destination);
  if (serviceAreaOf(pickup) !== serviceAreaOf(destination) || straight < 0.1 || straight > maxTripKm) {
    throw new ApplicationError('invalid-argument', 'Los puntos no forman un viaje válido');
  }
  // Per-user, shared across instances. Failed provider calls also consume quota.
  const quotaRef = db.doc(`quoteLimits/${uid}`);
  await db.runTransaction(async tx => {
    const quota = await tx.get(quotaRef);
    const window = Math.floor(now / 60_000);
    const count = quota.get('window') === window ? (quota.get('count') as number) : 0;
    if (count >= quotesPerMinute) throw new ApplicationError('resource-exhausted', 'Espera un minuto antes de volver a cotizar');
    tx.set(quotaRef, { window, count: count + 1 });
  });
  const route = await routing.route(pickup, destination);
  if (!Number.isFinite(route.distanceKm) || route.distanceKm < straight * 0.9 || route.distanceKm > maxTripKm
    || !Number.isFinite(route.durationSeconds) || route.durationSeconds <= 0) {
    throw new ApplicationError('unavailable', 'El proveedor devolvió una ruta inválida');
  }
  const pricing = await currentPricing(db);
  const recommended = recommendedFare(route.distanceKm, now, pricing);
  const bounds = fareBounds(recommended, pricing);
  const ref = db.collection('quotes').doc();
  const createdAt = now;
  const quote = {
    passengerId: uid, pickup, destination, km: route.distanceKm,
    durationSeconds: route.durationSeconds, geometry: route.geometry,
    provider: route.provider, recommended, ...bounds,
    night: isNight(now),
    policyVersion: JSON.stringify(pricing), status: 'available',
    createdAt: Instant.fromMillis(createdAt), expiresAt: Instant.fromMillis(createdAt + quoteTtlMs),
  };
  await ref.set(quote);
  return { quoteId: ref.id, distanceKm: quote.km, durationSeconds: quote.durationSeconds,
    geometry: quote.geometry, recommended, ...bounds, expiresAt: createdAt + quoteTtlMs };
}
