import { ApplicationError as HttpsError } from './errors.js';
import { Instant as Timestamp } from './values.js';

// RF-C01 to RF-C05: a driver's registration. The app uploads the photos to
// Storage (drivers/{uid}/{doc}.jpg, only into their own folder) and sends
// the data here; the server checks it all again and leaves it for support
// to review in the panel. Nothing of it is ever written from a phone.

/** The photos support needs; the last two are optional. */
export const requiredDocs = ['selfie', 'dniFront', 'dniBack', 'license', 'soat', 'propertyCard', 'motorbike'] as const;

export const optionalDocs = ['background', 'paymentQr'] as const;

export const allDocs: readonly string[] = [...requiredDocs, ...optionalDocs];

export const photoPath = (uid: string, doc: string) => `drivers/${uid}/${doc}.jpg`;

export function requiredText(value: unknown, what: string, max = 40): string {
  const clean = typeof value === 'string' ? value.trim().replace(/\s+/g, ' ') : '';
  if (!clean) throw new HttpsError('invalid-argument', `Escribe ${what}`);
  if (clean.length > max) throw new HttpsError('invalid-argument', `Revisa ${what}`);
  return clean;
}

/** "2027-03-31" → the end of that day in Lima; refused if already past. */
export function expiryOf(value: unknown, what: string, now: number): Timestamp {
  const match = typeof value === 'string' ? /^(\d{4})-(\d{2})-(\d{2})$/.exec(value) : null;
  if (!match) throw new HttpsError('invalid-argument', `Elige la fecha de vencimiento de ${what}`);
  const endOfDay = Date.UTC(+match[1], +match[2] - 1, +match[3], 23, 59, 59) + 5 * 3_600_000;
  if (!Number.isFinite(endOfDay)) throw new HttpsError('invalid-argument', `Revisa la fecha de ${what}`);
  // RN-21: the document must still be valid.
  if (endOfDay < now) throw new HttpsError('failed-precondition', `${what[0].toUpperCase()}${what.slice(1)} está vencido`);
  return Timestamp.fromMillis(endOfDay);
}

/** Peruvian motorbike plates: "1234-5A" today, "AB-1234" on older ones. */
export function normalizePlate(raw: string): string {
  return raw.trim().toUpperCase().replace(/\s/g, '');
}

export function checkPlate(value: unknown): string {
  const plate = normalizePlate(typeof value === 'string' ? value : '');
  if (!/^[A-Z0-9]{1,4}-?[A-Z0-9]{2,4}$/.test(plate) || plate.replace('-', '').length < 5) {
    throw new HttpsError('invalid-argument', 'Escribe la placa como figura en la moto, por ejemplo 1234-5A');
  }
  return plate;
}

export function checkYear(value: unknown, now: number): number {
  const thisYear = new Date(now).getUTCFullYear();
  if (typeof value !== 'number' || !Number.isInteger(value) || value < 1990 || value > thisYear + 1) {
    throw new HttpsError('invalid-argument', 'Revisa el año de la moto');
  }
  return value;
}

export interface Application {
  fullName: string;
  dni: string;
  brand: string;
  model: string;
  color: string;
  plate: string;
  year: number;
  helmet: boolean;
  licenseExpires: Timestamp;
  soatExpires: Timestamp;
}

/** The same checks as the app's form, because a phone can be modified. */
export function checkApplication(data: Record<string, unknown>, now: number): Application {
  const fullName = requiredText(data.fullName, 'tu nombre completo', 80);
  if (fullName.split(' ').length < 2 || !/^[\p{L} '-]+$/u.test(fullName)) {
    throw new HttpsError('invalid-argument', 'Escribe tu nombre y apellidos como en tu DNI');
  }
  const dni = typeof data.dni === 'string' ? data.dni.trim() : '';
  if (!/^\d{8}$/.test(dni)) throw new HttpsError('invalid-argument', 'El DNI tiene 8 dígitos');
  const plate = checkPlate(data.plate);
  const year = checkYear(data.year, now);
  // RN-20: for now, only motorbikes in the driver's name.
  if (data.ownsMotorbike !== true) {
    throw new HttpsError('failed-precondition', 'Por ahora solo se aceptan motos a nombre del conductor');
  }
  if (data.licenseIsB2b !== true) {
    throw new HttpsError('failed-precondition', 'Para moto lineal con pasajero se necesita la licencia clase B-IIb');
  }
  if (data.acceptedTerms !== true) {
    throw new HttpsError('failed-precondition', 'Acepta los términos para enviar');
  }
  return {
    fullName,
    dni,
    plate,
    year,
    brand: requiredText(data.brand, 'la marca'),
    model: requiredText(data.model, 'el modelo'),
    color: requiredText(data.color, 'el color'),
    helmet: data.passengerHelmet !== false,
    licenseExpires: expiryOf(data.licenseExpires, 'la licencia', now),
    soatExpires: expiryOf(data.soatExpires, 'el SOAT', now),
  };
}
