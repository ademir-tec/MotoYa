import { Instant as Timestamp } from './values.js';
import { ApplicationError as HttpsError } from './errors.js';

/** RF-S09, RF-S12: the amounts and times the owner can change. */
export interface Pricing {
  pricePerKm: number;
  minFare: number;
  nightSurcharge: number;
  commissionPerKm: number;
  freeWaitMinutes: number;
  waitPerMinute: number;
  noShowAfterMinutes: number;
  noShowMeters: number;
  minTopUp: number;
}

/** What the app uses today (section 4 of the requirements). */
export const defaultPricing: Pricing = {
  pricePerKm: 2.14,
  minFare: 3,
  nightSurcharge: 2,
  commissionPerKm: 0.333,
  freeWaitMinutes: 5,
  waitPerMinute: 0.5,
  noShowAfterMinutes: 3,
  noShowMeters: 30,
  minTopUp: 10,
};

/** Accepted range for each value: a typo cannot set S/ 214 per km. */
export const limits: Record<keyof Pricing, [number, number]> = {
  pricePerKm: [0.5, 10],
  minFare: [1, 30],
  nightSurcharge: [0, 20],
  commissionPerKm: [0, 3],
  freeWaitMinutes: [0, 30],
  waitPerMinute: [0, 5],
  noShowAfterMinutes: [1, 30],
  noShowMeters: [10, 200],
  minTopUp: [1, 200],
};

export function pricingProblem(values: Pricing): string | null {
  for (const [key, [min, max]] of Object.entries(limits) as [keyof Pricing, [number, number]][]) {
    const value = values[key];
    if (typeof value !== 'number' || !Number.isFinite(value) || value < min || value > max) {
      return `${key} debe estar entre ${min} y ${max}`;
    }
  }
  return null;
}

/**
 * RN-28: the launch month, when drivers pay no commission. Dates as
 * "2026-10-01"; the end day counts whole. Null turns it off.
 */
export function launchWindow(value: unknown): { start: Timestamp; end: Timestamp } | null {
  if (value == null) return null;
  const { start, end } = value as { start?: unknown; end?: unknown };
  const from = typeof start === 'string' ? Date.parse(`${start}T00:00:00-05:00`) : NaN;
  const to = typeof end === 'string' ? Date.parse(`${end}T23:59:59-05:00`) : NaN;
  if (!Number.isFinite(from) || !Number.isFinite(to)) {
    throw new HttpsError('invalid-argument', 'Elige las fechas del mes de lanzamiento');
  }
  if (to <= from) throw new HttpsError('invalid-argument', 'El fin debe ser después del inicio');
  if (to - from > 92 * 86_400_000) {
    throw new HttpsError('invalid-argument', 'El lanzamiento dura como máximo 3 meses');
  }
  return { start: Timestamp.fromMillis(from), end: Timestamp.fromMillis(to) };
}
