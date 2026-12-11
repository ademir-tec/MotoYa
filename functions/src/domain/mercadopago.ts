import { createHmac, timingSafeEqual } from 'node:crypto';

// A driver tops up by Yape through Mercado Pago, without leaving the app
// (the owner, 30 Sep 2026). The phone number and the approval code go
// from the app straight to Mercado Pago, which returns a one-use token;
// this server charges that token and, when Mercado Pago approves, credits
// the balance at once. Nobody sees MotoYa's own Yape number, and a
// modified app cannot credit itself: the amount is the one Mercado Pago
// charged, and each payment counts once.

/** RN-15: the smallest top-up. */
export const minYapeTopUp = 10;

/** Yape's own limit per payment starts at S/ 500. */
export const maxYapeTopUp = 500;

/** Attempts per driver and hour, so nobody floods Mercado Pago. */
export const yapeTriesPerHour = 6;

/** What this server needs from Mercado Pago; tests replace it. */
export interface MercadoPagoClient {
  createYapePayment(input: {
    token: string;
    amount: number;
    idempotencyKey: string;
    email: string;
    description: string;
    externalReference: string;
  }): Promise<MpPayment>;
  getPayment(id: string): Promise<MpPayment>;
}

export interface MpPayment {
  id: number | string;
  status: string;
  status_detail?: string;
  transaction_amount: number;
  currency_id?: string;
  payment_method_id?: string;
  external_reference?: string | null;
}

/** Why Mercado Pago said no, in words for the driver. */
export function yapeRefusal(detail: string | undefined): string {
  switch (detail) {
    case 'cc_amount_rate_limit_exceeded':
      return 'Superaste el límite de Yape para este pago. Prueba con un monto menor';
    case 'cc_rejected_bad_filled_security_code':
    case 'cc_rejected_form_error':
      return 'El código de aprobación no es válido o ya venció. Pide uno nuevo en Yape';
    case 'cc_rejected_max_attempts':
      return 'Hiciste muchos intentos. Espera unos minutos y vuelve a probar';
    case 'cc_rejected_call_for_authorize':
      return 'Yape pidió autorizar el pago. Revisa tu app de Yape';
    case 'cc_rejected_insufficient_amount':
      return 'No tienes saldo suficiente en Yape';
    default:
      return 'Yape no aprobó el pago. Revisa tus datos y vuelve a intentarlo';
  }
}

export const reference = (uid: string) => `topup:${uid}`;

export type YapeTopUpResult =
  | { status: 'approved'; amount: number; balance: number }
  | { status: 'pending' }
  | { status: 'rejected'; message: string };

/**
 * Mercado Pago's signature on a notice: HMAC-SHA256 of
 * "id:<data.id>;request-id:<x-request-id>;ts:<ts>;" with the webhook
 * secret. Parts that are missing are left out.
 */
export function validMercadoPagoSignature(
  secret: string,
  signature: string | undefined,
  requestId: string | undefined,
  dataId: string | undefined,
): boolean {
  if (!secret || !signature) return false;
  const parts = Object.fromEntries(
    signature.split(',').map((part) => {
      const [key, ...value] = part.trim().split('=');
      return [key, value.join('=')];
    }),
  );
  const ts = parts.ts;
  const v1 = parts.v1;
  if (!ts || !v1) return false;
  const id = dataId && /^[A-Za-z0-9]+$/.test(dataId) ? dataId.toLowerCase() : dataId;
  const manifest = `${id ? `id:${id};` : ''}${requestId ? `request-id:${requestId};` : ''}ts:${ts};`;
  const expected = createHmac('sha256', secret).update(manifest).digest('hex');
  const a = Buffer.from(expected);
  const b = Buffer.from(v1);
  return a.length === b.length && timingSafeEqual(a, b);
}
