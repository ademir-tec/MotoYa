import { type Pricing } from './pricing.js';
import { cents } from './review.js';
import { Instant as Timestamp } from './values.js';
import { ApplicationError as HttpsError } from './errors.js';

// Section 4 of the requirements, on the server: the app only shows these
// numbers; a modified app cannot change a fare, skip the PIN or avoid the
// commission, because every step of a trip goes through here.

/** A place of the trip as the app sends it. */
export interface TripPoint {
  lat: number;
  lng: number;
  name: string;
  detail: string;
}

/**
 * Where MotoYa works: Huamanga only for now (the owner, 29 Sep 2026), the
 * same circles as `serviceAreas` in the app. 7 km around the Plaza Mayor
 * take in the whole city but not Quinua, Huanta or Cangallo. Another city
 * is one more entry, and a trip never goes from one to another.
 */
export const serviceAreas = [
  { name: 'Huamanga', center: { lat: -13.16055, lng: -74.22567 }, radiusKm: 7 },
];

/** Longest trip along the streets inside a city. */
export const maxTripKm = 20;

export const outsideServiceArea = 'MotoYa por ahora solo funciona dentro de la ciudad de Huamanga';

export function serviceAreaOf(p: { lat: number; lng: number }): string | null {
  return serviceAreas.find((a) => distanceKm(p, a.center) <= a.radiusKm)?.name ?? null;
}

/** RN-05: the widest search radius. */
export const maxSearchKm = 3;

/** RN-58: no offer from farther than 10 minutes. */
export const maxEtaMinutes = 10;

/** RN-31: "Llegué" and "Inicié viaje" only this close to the pickup. */
export const arriveWithinKm = 0.1;

/** RN-62: wrong PINs before support is told. */
export const maxPinTries = 3;

/** RN-06: a counter-offer adds up to S/ 3.00 in S/ 0.50 steps. */
export const maxCounterExtra = 3;

export const counterStep = 0.5;

/** RN-35: a warning counts for 90 days; the third suspends. */
export const warningDays = 90;

export const warningsToSuspend = 3;

/** A request nobody takes stops by itself. */
export const requestMinutes = 10;

export const payments = ['cash', 'yape', 'plin'] as const;

export function distanceKm(a: { lat: number; lng: number }, b: { lat: number; lng: number }): number {
  const rad = (d: number) => (d * Math.PI) / 180;
  const dLat = rad(b.lat - a.lat);
  const dLng = rad(b.lng - a.lng);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return 6371 * 2 * Math.atan2(Math.sqrt(h), Math.sqrt(1 - h));
}

export const tenth = (value: number) => Math.round(value * 10) / 10;

/** RN-60: 11:00 p. m. to 4:30 a. m. in Lima (UTC-5 all year). */
export function isNight(millis: number): boolean {
  const lima = new Date(millis - 5 * 3_600_000);
  const minutes = lima.getUTCHours() * 60 + lima.getUTCMinutes();
  return minutes >= 23 * 60 || minutes < 4 * 60 + 30;
}

/** S/ 0.50 steps: S/ 7.00 or S/ 7.50, easy to pay in coins (the owner, 30 Sep 2026). */
export const half = (value: number) => Math.round(value * 2) / 2;

/** RN-01, RN-04, RN-60: what the app recommends for [km], on S/ 0.50 steps. */
export function recommendedFare(km: number, millis: number, pricing: Pricing): number {
  let fare = km * pricing.pricePerKm;
  if (isNight(millis)) fare += pricing.nightSurcharge;
  return half(Math.max(fare, pricing.minFare));
}

/** RN-03: the passenger's offer stays between 70 % (up to the next S/ 0.50) and 200 %. */
export function fareBounds(recommended: number, pricing: Pricing): { min: number; max: number } {
  const low = Math.ceil(recommended * 0.7 * 2 - 1e-9) / 2;
  return { min: Math.max(pricing.minFare, low), max: half(recommended * 2) };
}

/** RN-11: S/ 0.333 per km of the planned route, to the cent. */
export function commissionFor(km: number, pricing: Pricing): number {
  return cents(km * pricing.commissionPerKm);
}

/** RN-33: nothing for the free minutes, then each full minute. */
export function waitSurcharge(waitedMillis: number, pricing: Pricing): number {
  const extra = waitedMillis - pricing.freeWaitMinutes * 60_000;
  return extra <= 0 ? 0 : cents(Math.floor(extra / 60_000) * pricing.waitPerMinute);
}

/** A short geohash of the pickup, so drivers can ask for nearby requests. */
export function geohash(lat: number, lng: number, precision = 6): string {
  const chars = '0123456789bcdefghjkmnpqrstuvwxyz';
  let [latMin, latMax, lngMin, lngMax] = [-90, 90, -180, 180];
  let hash = '';
  let bits = 0;
  let value = 0;
  let even = true;
  while (hash.length < precision) {
    if (even) {
      const mid = (lngMin + lngMax) / 2;
      if (lng >= mid) { value = value * 2 + 1; lngMin = mid; } else { value *= 2; lngMax = mid; }
    } else {
      const mid = (latMin + latMax) / 2;
      if (lat >= mid) { value = value * 2 + 1; latMin = mid; } else { value *= 2; latMax = mid; }
    }
    even = !even;
    if (++bits === 5) {
      hash += chars[value];
      bits = 0;
      value = 0;
    }
  }
  return hash;
}

/** RN-28: inside the launch window drivers pay no commission. */
export function inLaunch(
  pricing: { launchStart: Timestamp | null; launchEnd: Timestamp | null },
  millis: number,
): boolean {
  const { launchStart, launchEnd } = pricing;
  return launchStart != null && launchEnd != null
    && launchStart.toMillis() <= millis && millis <= launchEnd.toMillis();
}

export function point(value: unknown, label: string): TripPoint {
  const p = value as Partial<TripPoint> | null;
  const ok = p != null
    && typeof p.lat === 'number' && Number.isFinite(p.lat) && Math.abs(p.lat) <= 90
    && typeof p.lng === 'number' && Number.isFinite(p.lng) && Math.abs(p.lng) <= 180;
  if (!ok) throw new HttpsError('invalid-argument', `Falta ${label}`);
  if (serviceAreaOf(p as TripPoint) == null) {
    throw new HttpsError('out-of-range', `${label[0].toUpperCase()}${label.slice(1)} está fuera de Huamanga. ${outsideServiceArea}`);
  }
  const text = (v: unknown) => (typeof v === 'string' ? v.trim().slice(0, 120) : '');
  return { lat: p.lat!, lng: p.lng!, name: text(p.name) || 'Punto en el mapa', detail: text(p.detail) };
}

export function position(value: unknown): { lat: number; lng: number } {
  const p = value as { lat?: unknown; lng?: unknown } | null;
  if (p == null || typeof p.lat !== 'number' || typeof p.lng !== 'number'
      || !Number.isFinite(p.lat) || !Number.isFinite(p.lng)) {
    throw new HttpsError('invalid-argument', 'No llegó tu ubicación. Revisa el GPS');
  }
  return { lat: p.lat, lng: p.lng };
}

export function id(value: unknown, what: string): string {
  if (typeof value !== 'string' || !/^[A-Za-z0-9_-]{1,64}$/.test(value)) {
    throw new HttpsError('invalid-argument', `Falta ${what}`);
  }
  return value;
}

export const soles = (n: number) => `S/ ${n.toFixed(2)}`;

export function meters(km: number): string {
  return `${Math.round(km * 1000)} m`;
}

export type StartResult =
  | { result: 'started'; waitSurcharge: number }
  | { result: 'wrong'; triesLeft: number }
  | { result: 'locked' };

/**
 * RF-P17, RF-C21: each person rates the other once, after a finished
 * trip. The average is kept on the profile (section 4.11 reads it).
 */
/** "Luis Alberto Gómez" → "Luis": what the other person sees of a name. */
export function firstNameOf(name: unknown): string {
  return typeof name === 'string' ? (name.trim().split(/\s+/)[0] ?? '') : '';
}

/**
 * Ready-made review messages: the passenger picks, never types (the owner,
 * 29 Sep 2026). The same lists live in the app (trip_end_views.dart).
 */
export const goodReviewMessages = [
  'Manejó con cuidado',
  'Llegó puntual',
  'Muy amable',
  'Me dio casco',
  'Moto limpia y en buen estado',
  'Conoce bien la ciudad',
];

export const badReviewMessages = [
  'Manejó muy rápido',
  'Llegó tarde',
  'No me dio casco',
  'Moto en mal estado',
  'Fue descortés',
  'Tomó una ruta más larga',
];

/**
 * Only the ready-made messages that fit the stars, in the list's order:
 * anything typed by a modified app is dropped.
 */
export function reviewComment(value: unknown, stars: number): string {
  if (typeof value !== 'string') return '';
  const picked = new Set(value.split('.').map((part) => part.trim()));
  const fitting = stars >= 4 ? goodReviewMessages : badReviewMessages;
  return fitting.filter((m) => picked.has(m)).join('. ');
}
