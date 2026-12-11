import { type DriverDocument, isDriverDocument, cents } from '../domain/review.js';
import { audit } from './staff.js';
import { requiredId, requiredReason, type Staff } from '../domain/staff.js';
import { WriteTransform as FieldValue } from '../domain/values.js';
import { type DocumentStore as Firestore, type FileStorage as Bucket } from './ports.js';
import { ApplicationError as HttpsError } from '../domain/errors.js';
import { watchReveals } from './mfa.js';

/**
 * RF-S03: approve, observe (naming the photos to send again) or reject a
 * driver's registration. Only one person can decide on it.
 */
export async function reviewDriverFor(
  db: Firestore,
  staff: Staff,
  data: { driverId?: unknown; decision?: unknown; observedDocs?: unknown; reason?: unknown },
): Promise<{ status: string }> {
  const driverId = requiredId(data.driverId, 'el conductor');
  const decision = data.decision;
  if (decision !== 'approve' && decision !== 'observe' && decision !== 'reject') {
    throw new HttpsError('invalid-argument', 'Elige aprobar, observar o rechazar');
  }
  const reason = decision === 'approve' ? null : requiredReason(data.reason);
  let observedDocs: DriverDocument[] = [];
  if (decision === 'observe') {
    const docs = Array.isArray(data.observedDocs) ? data.observedDocs : [];
    if (docs.length === 0 || !docs.every(isDriverDocument)) {
      throw new HttpsError('invalid-argument', 'Marca qué documentos debe corregir');
    }
    observedDocs = [...new Set(docs)];
  }
  const status = { approve: 'approved', observe: 'observed', reject: 'rejected' }[decision];

  const driverRef = db.doc(`drivers/${driverId}`);
  await db.runTransaction(async (tx) => {
    const driver = await tx.get(driverRef);
    if (!driver.exists) throw new HttpsError('not-found', 'Ese conductor no existe');
    if (driver.get('status') !== 'in_review') {
      throw new HttpsError('failed-precondition', 'Este registro ya fue revisado');
    }
    tx.update(driverRef, {
      status,
      observedDocs,
      reviewNote: reason,
      reviewedBy: staff.uid,
      reviewedAt: FieldValue.serverTimestamp(),
      ...(decision === 'approve' ? { approvedAt: FieldValue.serverTimestamp() } : {}),
    });
    if (decision === 'approve') {
      // RN-70: the account can now switch to driver mode.
      tx.set(db.doc(`users/${driverId}`), { driverApproved: true }, { merge: true });
    }
    audit(
      db,
      staff,
      {
        action: `driver_${decision}`,
        targetType: 'driver',
        targetId: driverId,
        before: { status: 'in_review' },
        after: { status, observedDocs },
        reason: reason ?? undefined,
      },
      tx,
    );
  });
  return { status };
}

/**
 * A document photo, sent inside the answer so it never gets a link that
 * could be shared (section 11.2). An agent sees only the registration
 * under review (10.2); every view is recorded.
 */
export async function driverDocumentFor(
  db: Firestore,
  bucket: Bucket,
  staff: Staff,
  data: { driverId?: unknown; doc?: unknown; change?: unknown },
): Promise<{ contentType: string; base64: string }> {
  const driverId = requiredId(data.driverId, 'el conductor');
  if (!isDriverDocument(data.doc)) throw new HttpsError('invalid-argument', 'Elige un documento');
  // RF-C25: the new photo of a change under review, not the approved one.
  const fromChange = data.change === true;
  const driver = await db.doc(`drivers/${driverId}`).get();
  if (!driver.exists) throw new HttpsError('not-found', 'Ese conductor no existe');
  const underReview = fromChange
    ? driver.get('pendingChange.status') === 'in_review'
    : driver.get('status') === 'in_review';
  if (staff.role === 'agent' && !underReview) {
    throw new HttpsError('permission-denied', 'Solo puedes ver documentos de un registro o un cambio en revisión');
  }
  const path = driver.get(fromChange ? `pendingChange.docs.${data.doc}` : `docs.${data.doc}`);
  if (typeof path !== 'string') throw new HttpsError('not-found', 'Ese documento no se subió');
  const photo = await readPhoto(bucket, path);
  await audit(db, staff, {
    action: 'view_document',
    targetType: 'driver',
    targetId: driverId,
    after: fromChange ? { doc: data.doc, change: true } : { doc: data.doc },
  });
  await watchReveals(db, staff);
  return photo;
}

/**
 * RF-S04: confirm a top-up once the money shows in the Yape account, or
 * reject it with the reason. Confirming credits the balance in the same
 * transaction, so it can never be credited twice.
 */
export async function reviewTopUpFor(
  db: Firestore,
  staff: Staff,
  data: { topUpId?: unknown; decision?: unknown; reason?: unknown },
): Promise<{ status: string; balance?: number }> {
  const topUpId = requiredId(data.topUpId, 'la recarga');
  const decision = data.decision;
  if (decision !== 'confirm' && decision !== 'reject') {
    throw new HttpsError('invalid-argument', 'Elige confirmar o rechazar');
  }
  const reason = decision === 'reject' ? requiredReason(data.reason) : null;
  const topUpRef = db.doc(`topUps/${topUpId}`);

  return db.runTransaction(async (tx) => {
    const topUp = await tx.get(topUpRef);
    if (!topUp.exists) throw new HttpsError('not-found', 'Esa recarga no existe');
    if (topUp.get('status') !== 'pending') {
      throw new HttpsError('failed-precondition', 'Esta recarga ya fue revisada');
    }
    const driverId = topUp.get('driverId') as string;
    const amount = topUp.get('amount') as number;
    const driverRef = db.doc(`drivers/${driverId}`);
    const driver = await tx.get(driverRef);

    const status = decision === 'confirm' ? 'confirmed' : 'rejected';
    if (decision === 'reject') {
      const method = topUp.get('method');
      const code = topUp.get('operationCode');
      if (typeof method === 'string' && typeof code === 'string') {
        tx.delete(db.doc(`topUpCodes/${method}_${code}`));
      }
    }
    tx.update(topUpRef, {
      status,
      reason,
      reviewedBy: staff.uid,
      reviewedAt: FieldValue.serverTimestamp(),
    });
    let balance: number | undefined;
    if (decision === 'confirm') {
      balance = cents((driver.get('balance') ?? 0) + amount);
      tx.set(driverRef, { balance }, { merge: true });
      tx.set(db.collection('walletMoves').doc(), {
        driverId,
        type: 'topup',
        amount,
        balanceAfter: balance,
        topUpId,
        by: staff.uid,
        at: FieldValue.serverTimestamp(),
      });
    }
    audit(
      db,
      staff,
      {
        action: `topup_${decision}`,
        targetType: 'topUp',
        targetId: topUpId,
        before: { status: 'pending' },
        after: { status, amount, driverId },
        reason: reason ?? undefined,
      },
      tx,
    );
    return { status, balance };
  });
}

/** The payment screenshot of a top-up, like the driver documents. */
export async function topUpScreenshotFor(
  db: Firestore,
  bucket: Bucket,
  staff: Staff,
  data: { topUpId?: unknown },
): Promise<{ contentType: string; base64: string }> {
  const topUpId = requiredId(data.topUpId, 'la recarga');
  const topUp = await db.doc(`topUps/${topUpId}`).get();
  const path = topUp.get('screenshotPath');
  if (typeof path !== 'string') throw new HttpsError('not-found', 'Esa recarga no tiene captura');
  return readPhoto(bucket, path);
}

export async function readPhoto(bucket: Bucket, path: string) {
  const file = bucket.file(path);
  const [exists] = await file.exists();
  if (!exists) throw new HttpsError('not-found', 'No encontramos la foto');
  const [[bytes], [meta]] = await Promise.all([file.download(), file.getMetadata()]);
  return { contentType: meta.contentType ?? 'image/jpeg', base64: bytes.toString('base64') };
}
