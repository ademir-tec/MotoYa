import { createHash } from 'node:crypto';

// What a person does with their own account from the app: delete it
// (RF-P32, required by the Play Store) and write to support (RN-66,
// RF-P20).

/** A phone as a one-way code: enough to recognise it, not to read it. */
export function phoneKey(phone: string): string {
  return createHash('sha256').update(`motoya:${phone}`).digest('hex').slice(0, 32);
}

export const suggestionTopics = ['App', 'Precios', 'Conductores', 'Seguridad', 'Otra'];

export const problemTopics = ['Un viaje', 'Objeto olvidado', 'Cobro', 'Seguridad', 'Otro'];

/** Enough to hear everyone, not enough to flood the inbox. */
export const feedbackPerDay = 5;
