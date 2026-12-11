import { type MpPayment, minYapeTopUp, maxYapeTopUp, yapeTriesPerHour, type MercadoPagoClient, yapeRefusal, reference, type YapeTopUpResult, validMercadoPagoSignature } from '../domain/mercadopago.js';
import { cents } from '../domain/review.js';
import { WriteTransform as FieldValue, Instant as Timestamp } from '../domain/values.js';
import { type DocumentStore as Firestore } from './ports.js';
import { ApplicationError as HttpsError } from '../domain/errors.js';

/**
 * Credits an approved Yape payment to its driver, once: the top-up is
 * filed under the payment's own id, so the answer to the app and Mercado
 * Pago's notice can arrive in any order. Null when it is not a MotoYa
 * top-up or not approved yet.
 */
export async function settleYapePayment(
  db: Firestore,
  payment: MpPayment,
  now = Date.now(),
): Promise<{ balance: number; amount: number; alreadyCredited: boolean } | null> {
  const ref = payment.external_reference ?? '';
  if (!ref.startsWith('topup:') || payment.payment_method_id !== 'yape') return null;
  if (payment.currency_id && payment.currency_id !== 'PEN') return null;
  if (payment.status !== 'approved') return null;
  const uid = ref.slice('topup:'.length);
  if (!/^[A-Za-z0-9_-]{1,128}$/.test(uid)) return null;
  const amount = cents(Number(payment.transaction_amount));
  if (!(amount > 0)) return null;
  const topUpRef = db.doc(`topUps/mp_${payment.id}`);
  const driverRef = db.doc(`drivers/${uid}`);
  return db.runTransaction(async (tx) => {
    const [topUp, driver] = await Promise.all([tx.get(topUpRef), tx.get(driverRef)]);
    if (!driver.exists) return null;
    const current = (driver.get('balance') as number | undefined) ?? 0;
    if (topUp.get('status') === 'confirmed') return { balance: current, amount, alreadyCredited: true };
    const balance = cents(current + amount);
    tx.set(topUpRef, {
      driverId: uid,
      driverName: driver.get('name') ?? '',
      plate: driver.get('plate') ?? '',
      amount,
      method: 'yape',
      via: 'mercadopago',
      paymentId: String(payment.id),
      operationCode: String(payment.id),
      status: 'confirmed',
      createdAt: topUp.get('createdAt') ?? Timestamp.fromMillis(now),
      reviewedAt: Timestamp.fromMillis(now),
      reviewedBy: 'mercadopago',
    });
    tx.set(driverRef, { balance }, { merge: true });
    tx.set(db.collection('walletMoves').doc(), {
      driverId: uid,
      driverName: driver.get('name') ?? '',
      type: 'topup',
      amount,
      balanceAfter: balance,
      topUpId: topUpRef.id,
      by: 'mercadopago',
      at: FieldValue.serverTimestamp(),
    });
    return { balance, amount, alreadyCredited: false };
  });
}

/**
 * RF-C10 with Mercado Pago: charges the Yape token the app got and, if
 * approved, credits the balance right away.
 */
export async function topUpWithYapeFor(
  db: Firestore,
  mp: MercadoPagoClient | null,
  uid: string,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<YapeTopUpResult> {
  if (!mp) throw new HttpsError('failed-precondition', 'La recarga con Yape todavía no está activa. Escribe a soporte');
  const amount = data.amount;
  if (typeof amount !== 'number' || !Number.isFinite(amount) || cents(amount) !== amount) {
    throw new HttpsError('invalid-argument', 'Revisa el monto');
  }
  if (amount < minYapeTopUp) throw new HttpsError('invalid-argument', 'La recarga mínima es S/ 10.00');
  if (amount > maxYapeTopUp) throw new HttpsError('invalid-argument', 'La recarga máxima con Yape es S/ 500.00');
  const token = typeof data.token === 'string' && /^[A-Za-z0-9_-]{8,256}$/.test(data.token) ? data.token : null;
  if (!token) throw new HttpsError('invalid-argument', 'Vuelve a escribir tu código de aprobación');
  const requestId = typeof data.requestId === 'string' && /^[A-Za-z0-9-]{8,64}$/.test(data.requestId)
    ? data.requestId
    : null;
  if (!requestId) throw new HttpsError('invalid-argument', 'Vuelve a intentarlo');

  // Only approved drivers, and a few tries per hour.
  const driverRef = db.doc(`drivers/${uid}`);
  await db.runTransaction(async (tx) => {
    const driver = await tx.get(driverRef);
    if (driver.get('status') !== 'approved') {
      throw new HttpsError('permission-denied', 'Tu cuenta de conductor no está aprobada');
    }
    const since = (driver.get('yapeTriesSince') as Timestamp | undefined)?.toMillis() ?? 0;
    const fresh = now - since > 3_600_000;
    const tries = fresh ? 0 : ((driver.get('yapeTries') as number | undefined) ?? 0);
    if (tries >= yapeTriesPerHour) {
      throw new HttpsError('resource-exhausted', 'Hiciste muchos intentos. Espera una hora y vuelve a probar');
    }
    tx.update(driverRef, {
      yapeTries: tries + 1,
      ...(fresh ? { yapeTriesSince: Timestamp.fromMillis(now) } : {}),
    });
  });

  const payment = await mp.createYapePayment({
    token,
    amount,
    // The same request twice (a double tap, a retry) is one payment.
    idempotencyKey: `motoya-${uid}-${requestId}`,
    email: `conductor.${uid.toLowerCase()}@motoya.pe`,
    description: 'Recarga de saldo MotoYa',
    externalReference: reference(uid),
  });
  if (payment.status === 'approved') {
    const settled = await settleYapePayment(db, payment, now);
    if (!settled) throw new HttpsError('internal', 'No pudimos acreditar tu recarga. Escribe a soporte');
    return { status: 'approved', amount: settled.amount, balance: settled.balance };
  }
  if (payment.status === 'in_process' || payment.status === 'pending') {
    // Mercado Pago's notice credits it when it is approved.
    return { status: 'pending' };
  }
  return { status: 'rejected', message: yapeRefusal(payment.status_detail) };
}

/**
 * A notice from Mercado Pago: checked, then the payment is read back from
 * Mercado Pago itself (never trusted from the notice) and credited once.
 */
export async function handleMercadoPagoNotice(
  db: Firestore,
  mp: MercadoPagoClient,
  secret: string,
  notice: { signature?: string; requestId?: string; dataId?: string; type?: string },
  now = Date.now(),
): Promise<number> {
  if (!validMercadoPagoSignature(secret, notice.signature, notice.requestId, notice.dataId)) return 401;
  if (notice.type !== 'payment' || !notice.dataId || !/^\d{1,30}$/.test(notice.dataId)) return 200;
  const payment = await mp.getPayment(notice.dataId);
  await settleYapePayment(db, payment, now);
  return 200;
}
