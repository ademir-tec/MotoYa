import { checkPlate, checkYear, expiryOf, requiredText } from './registration.js';
import { ApplicationError as HttpsError } from './errors.js';

// RF-C25: an approved driver changes their motorbike, SOAT, licence, colour,
// helmet or payment QR. The change waits for support in
// drivers/{uid}.pendingChange; meanwhile the driver keeps working with the
// approved data, and passengers keep seeing it. Name and DNI only support
// changes.

export const changeKinds = ['motorbike', 'color', 'soat', 'license', 'helmet', 'paymentQr'] as const;

export type ChangeKind = (typeof changeKinds)[number];

/** The photos each change needs, taken again for it. */
export const changePhotos: Record<ChangeKind, readonly string[]> = {
  // A new motorbike brings its own plate, property card and SOAT.
  motorbike: ['motorbike', 'propertyCard', 'soat'],
  color: ['motorbike'],
  soat: ['soat'],
  license: ['license'],
  helmet: [],
  paymentQr: ['paymentQr'],
};

/** Each request has its own folder: what support reviews is never overwritten. */
export const changePhotoPath = (uid: string, requestId: string, doc: string) =>
  `drivers/${uid}/changes/${requestId}/${doc}.jpg`;

export function isChangeKind(value: unknown): value is ChangeKind {
  return typeof value === 'string' && (changeKinds as readonly string[]).includes(value);
}

/** What the change sets on the driver, checked like the registration. */
export function checkChange(
  kind: ChangeKind,
  data: Record<string, unknown>,
  current: { helmet?: unknown },
  now: number,
): Record<string, unknown> {
  switch (kind) {
    case 'motorbike':
      // RN-20: for now, only motorbikes in the driver's name.
      if (data.ownsMotorbike !== true) {
        throw new HttpsError('failed-precondition', 'Por ahora solo se aceptan motos a nombre del conductor');
      }
      return {
        brand: requiredText(data.brand, 'la marca'),
        model: requiredText(data.model, 'el modelo'),
        color: requiredText(data.color, 'el color'),
        year: checkYear(data.year, now),
        plate: checkPlate(data.plate),
        soatExpires: expiryOf(data.soatExpires, 'el SOAT', now),
      };
    case 'color':
      return { color: requiredText(data.color, 'el color') };
    case 'soat':
      return { soatExpires: expiryOf(data.soatExpires, 'el SOAT', now) };
    case 'license':
      if (data.licenseIsB2b !== true) {
        throw new HttpsError('failed-precondition', 'Para moto lineal con pasajero se necesita la licencia clase B-IIb');
      }
      return { licenseExpires: expiryOf(data.licenseExpires, 'la licencia', now) };
    case 'helmet': {
      const helmet = data.helmet === true;
      if (helmet === (current.helmet === true)) {
        throw new HttpsError('invalid-argument', 'Tus datos ya dicen eso');
      }
      return { helmet };
    }
    case 'paymentQr':
      return {};
  }
}
