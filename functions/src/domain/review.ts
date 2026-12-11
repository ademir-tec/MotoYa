

/** The photos a driver sends (RF-C01 to RF-C03). */
export const driverDocuments = [
  'selfie',
  'dniFront',
  'dniBack',
  'license',
  'soat',
  'propertyCard',
  'motorbike',
  'background',
  'paymentQr',
] as const;

export type DriverDocument = (typeof driverDocuments)[number];

export function isDriverDocument(value: unknown): value is DriverDocument {
  return typeof value === 'string' && (driverDocuments as readonly string[]).includes(value);
}

/** Soles rounded to the cent, so sums of decimals stay exact. */
export function cents(value: number): number {
  return Math.round(value * 100) / 100;
}
