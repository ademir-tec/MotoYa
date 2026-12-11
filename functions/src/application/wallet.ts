import { minTopUp, maxTopUp, maxPendingTopUps, topUpScreenshotPath } from '../domain/wallet.js';
import { cents } from '../domain/review.js';
import { type FileStorage as Bucket, type DocumentStore as Firestore } from './ports.js';
import { Instant as Timestamp } from '../domain/values.js';
import { ApplicationError as HttpsError } from '../domain/errors.js';

export async function requestTopUpFor(
  db: Firestore,
  bucket: Bucket,
  uid: string,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ topUpId: string }> {
  const amount = data.amount;
  if (typeof amount !== 'number' || !Number.isFinite(amount) || cents(amount) !== amount) {
    throw new HttpsError('invalid-argument', 'Revisa el monto');
  }
  if (amount < minTopUp) throw new HttpsError('invalid-argument', 'La recarga mínima es S/ 10.00');
  if (amount > maxTopUp) throw new HttpsError('invalid-argument', 'La recarga máxima es S/ 500.00');
  const method = data.method;
  if (method !== 'yape' && method !== 'plin') throw new HttpsError('invalid-argument', 'Elige Yape o Plin');
  const code = typeof data.operationCode === 'string' ? data.operationCode.trim() : '';
  if (!/^\d{6,8}$/.test(code)) {
    throw new HttpsError('invalid-argument', 'El número de operación tiene de 6 a 8 dígitos');
  }
  const requestId = typeof data.requestId === 'string' && /^[A-Za-z0-9]{6,32}$/.test(data.requestId)
    ? data.requestId
    : null;
  if (!requestId) throw new HttpsError('invalid-argument', 'Vuelve a subir la captura del pago');
  const screenshotPath = topUpScreenshotPath(uid, requestId);
  const [exists] = await bucket.file(screenshotPath).exists();
  if (!exists) throw new HttpsError('failed-precondition', 'Falta la captura del pago. Vuelve a subirla');

  const driverRef = db.doc(`drivers/${uid}`);
  const codeRef = db.doc(`topUpCodes/${method}_${code}`);
  const topUpRef = db.collection('topUps').doc();
  await db.runTransaction(async (tx) => {
    const [driver, used, pending] = await Promise.all([
      tx.get(driverRef),
      tx.get(codeRef),
      tx.get(db.collection('topUps').where('driverId', '==', uid).where('status', '==', 'pending')),
    ]);
    if (driver.get('status') !== 'approved') {
      throw new HttpsError('permission-denied', 'Tu cuenta de conductor no está aprobada');
    }
    // RN-47: a repeated operation number is a fraud pattern.
    if (used.exists) {
      throw new HttpsError('already-exists', 'Ese número de operación ya se usó. Revisa tu comprobante');
    }
    if (pending.size >= maxPendingTopUps) {
      throw new HttpsError(
        'failed-precondition',
        `Ya tienes ${maxPendingTopUps} recargas en revisión. Espera a que soporte las revise`,
      );
    }
    tx.set(topUpRef, {
      driverId: uid,
      driverName: driver.get('name') ?? '',
      plate: driver.get('plate') ?? '',
      amount,
      method,
      operationCode: code,
      screenshotPath,
      status: 'pending',
      createdAt: Timestamp.fromMillis(now),
    });
    tx.set(codeRef, { topUpId: topUpRef.id, driverId: uid, at: Timestamp.fromMillis(now) });
  });
  return { topUpId: topUpRef.id };
}
