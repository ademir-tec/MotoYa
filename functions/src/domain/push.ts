

/**
 * Trip notices on the passenger's phone even when MotoYa is in the
 * background or closed (the owner, 29 Sep 2026): the motorbike arrived,
 * the driver wrote, cancelled or left, the trip ended. Sent through
 * Firebase Cloud Messaging. The app shows the same notices itself while
 * it runs (core/trip_notices.dart), with the same tags, so the phone
 * shows each only once.
 */

/** A notice to show, or nothing for this change of the trip. */
export type TripNotice = { title: string; body: string; tag: string };

export type TripData = Record<string, unknown>;

export const soles = (n: number) => `S/ ${n.toFixed(2)}`;

export const paymentLabel: Record<string, string> = { cash: 'en efectivo', yape: 'por Yape', plin: 'por Plin' };

export function firstName(value: unknown): string {
  return typeof value === 'string' && value.trim() ? value.trim().split(/\s+/)[0] : 'Tu conductor';
}

export function placeName(value: unknown): string {
  const name = (value as { name?: unknown } | undefined)?.name;
  return typeof name === 'string' && name.trim() ? name.trim() : 'el punto de recojo';
}

/** What the passenger reads when the trip goes from [before] to [after]. */
export function tripNotice(tripId: string, before: TripData, after: TripData): TripNotice | null {
  if (before.status === after.status) return null;
  const driver = firstName(after.driverName);
  // The same tags as the app's own notices, so the phone shows only one.
  const tag = (event: string) => `trip-${tripId}-${event}`;
  if (after.status === 'arrived') {
    const plate = typeof after.plate === 'string' ? ` · Placa ${after.plate}` : '';
    return {
      title: `${driver} llegó`,
      // RN-35: after 3 minutes the driver may leave (the owner, 26 Sep 2026).
      body: `Te espera en ${placeName(after.pickup)}${plate}. Sal ahora: en 3 minutos puede irse.`,
      tag: tag('arrived'),
    };
  }
  if (after.status === 'finished') {
    const total = typeof after.total === 'number' ? after.total : Number(after.price ?? 0);
    const how = paymentLabel[String(after.payment)];
    return {
      title: '¡Llegaste!',
      body: `Paga ${[soles(total), how].filter(Boolean).join(' ')} a ${driver}. Califica tu viaje en MotoYa.`,
      tag: tag('finished'),
    };
  }
  if (after.status === 'cancelled' && after.cancelledBy === 'no_show') {
    return {
      title: `${driver} canceló el viaje`,
      body: 'Te esperó 3 minutos y no saliste. Es una advertencia; no se te cobra nada.',
      tag: tag('noshow'),
    };
  }
  if (after.status === 'cancelled' && after.cancelledBy === 'driver') {
    const reason = typeof after.cancelReason === 'string' ? after.cancelReason.trim() : '';
    return {
      title: `${driver} canceló el viaje`,
      body: reason ? `Motivo: ${reason}. Pide otra moto en MotoYa.` : 'Pide otra moto en MotoYa.',
      tag: tag('cancelled'),
    };
  }
  // The passenger cancelled: they already know.
  return null;
}

/**
 * What the driver wrote in the chat, for the passenger. "Ya llegué" is
 * automatic: the arrival notice already says it.
 */
export function chatNotice(tripId: string, trip: TripData, message: TripData): TripNotice | null {
  if (message.role !== 'driver' || message.automatic === true) return null;
  const text = typeof message.text === 'string' ? message.text.trim().slice(0, 200) : '';
  if (!text) return null;
  return { title: firstName(trip.driverName), body: text, tag: `trip-${tripId}-chat` };
}
