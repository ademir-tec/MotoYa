import { type MercadoPagoClient, type MpPayment } from '../domain/mercadopago.js';
import { ApplicationError as HttpsError } from '../domain/errors.js';

/** Mercado Pago's REST API, with the access token kept in Secret Manager. */
export function mercadoPagoApi(accessToken: string): MercadoPagoClient {
  async function send(path: string, init: RequestInit): Promise<MpPayment> {
    const response = await fetch(`https://api.mercadopago.com${path}`, {
      ...init,
      headers: { Authorization: `Bearer ${accessToken}`, 'Content-Type': 'application/json', ...init.headers },
    });
    const body = (await response.json().catch(() => ({}))) as Record<string, unknown>;
    if (!response.ok) {
      // Mercado Pago's words stay in the log, never the token.
      console.warn('Mercado Pago refused', response.status, body.message ?? body.error);
      throw new HttpsError('unavailable', 'Mercado Pago no respondió. Inténtalo de nuevo en un momento');
    }
    return body as unknown as MpPayment;
  }
  return {
    createYapePayment: (p) =>
      send('/v1/payments', {
        method: 'POST',
        headers: { 'X-Idempotency-Key': p.idempotencyKey },
        body: JSON.stringify({
          token: p.token,
          transaction_amount: p.amount,
          installments: 1,
          payment_method_id: 'yape',
          description: p.description,
          external_reference: p.externalReference,
          statement_descriptor: 'MOTOYA',
          payer: { email: p.email },
        }),
      }),
    getPayment: (id) => send(`/v1/payments/${encodeURIComponent(id)}`, { method: 'GET' }),
  };
}
