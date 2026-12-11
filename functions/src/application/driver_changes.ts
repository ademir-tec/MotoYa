import { changePhotos, changePhotoPath, isChangeKind, checkChange, type ChangeKind } from '../domain/driver_changes.js';
import { type FileStorage as Bucket, type DocumentStore as Firestore } from './ports.js';
import { Instant as Timestamp } from '../domain/values.js';
import { ApplicationError as HttpsError } from '../domain/errors.js';
import { audit } from './staff.js';
import { requiredId, requiredReason, type Staff } from '../domain/staff.js';

/** RF-C25: sends a change to support; the approved data stays in use. */
export async function requestDriverChangeFor(
  db: Firestore,
  bucket: Bucket,
  uid: string,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ status: 'in_review' }> {
  const kind = data.kind;
  if (!isChangeKind(kind)) throw new HttpsError('invalid-argument', 'Elige qué quieres cambiar');
  const requestId = typeof data.requestId === 'string' && /^[A-Za-z0-9]{6,32}$/.test(data.requestId)
    ? data.requestId
    : null;
  if (!requestId) throw new HttpsError('invalid-argument', 'Vuelve a tomar las fotos');

  const driverRef = db.doc(`drivers/${uid}`);
  const before = await driverRef.get();
  const fields = checkChange(kind, data, { helmet: before.get('helmet') }, now);

  // The photos must really be there: the app uploaded them first.
  const docs: Record<string, string> = {};
  for (const doc of changePhotos[kind]) {
    const path = changePhotoPath(uid, requestId, doc);
    const [exists] = await bucket.file(path).exists();
    if (!exists) throw new HttpsError('failed-precondition', 'Falta una foto. Vuelve a enviarla');
    docs[doc] = path;
  }

  const plate = typeof fields.plate === 'string' ? fields.plate.replace('-', '') : null;
  await db.runTransaction(async (tx) => {
    const [driver, claim, blocked] = await Promise.all([
      tx.get(driverRef),
      plate ? tx.get(db.doc(`plates/${plate}`)) : Promise.resolve(null),
      plate ? tx.get(db.doc(`blacklist/plate_${plate}`)) : Promise.resolve(null),
    ]);
    if (driver.get('status') !== 'approved') {
      throw new HttpsError('failed-precondition', 'Tu registro de conductor todavía no está aprobado');
    }
    if (driver.get('pendingChange.status') === 'in_review') {
      throw new HttpsError('failed-precondition', 'Ya tienes un cambio en revisión. Espera la respuesta de soporte');
    }
    if (blocked?.exists) throw new HttpsError('permission-denied', 'No podemos aceptar esa placa. Escribe a soporte');
    if (claim?.exists && claim.get('uid') !== uid) {
      throw new HttpsError('already-exists', 'Esa placa ya está registrada por otro conductor');
    }
    tx.update(driverRef, {
      pendingChange: { kind, fields, docs, status: 'in_review', submittedAt: Timestamp.fromMillis(now), reviewNote: null },
    });
  });
  return { status: 'in_review' };
}

/**
 * RF-S03 for changes: support approves (the new data replaces the approved
 * data, the plate moves with it) or rejects with the reason the driver
 * reads. Only one person decides on each change.
 */
export async function reviewDriverChangeFor(
  db: Firestore,
  staff: Staff,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ status: 'approved' | 'rejected' }> {
  const driverId = requiredId(data.driverId, 'el conductor');
  const decision = data.decision;
  if (decision !== 'approve' && decision !== 'reject') {
    throw new HttpsError('invalid-argument', 'Elige aprobar o rechazar');
  }
  const reason = decision === 'approve' ? null : requiredReason(data.reason);
  const driverRef = db.doc(`drivers/${driverId}`);
  return db.runTransaction(async (tx) => {
    const driver = await tx.get(driverRef);
    if (!driver.exists) throw new HttpsError('not-found', 'Ese conductor no existe');
    const change = driver.get('pendingChange') as
      | { kind: ChangeKind; fields?: Record<string, unknown>; docs?: Record<string, string>; status?: string }
      | undefined;
    if (change?.status !== 'in_review') throw new HttpsError('failed-precondition', 'Este cambio ya fue revisado');
    const fields = change.fields ?? {};

    // All reads before any write.
    const newPlate = decision === 'approve' && typeof fields.plate === 'string' ? fields.plate : null;
    const oldPlate = driver.get('plate') as string | undefined;
    const moves = newPlate != null && oldPlate?.replace('-', '') !== newPlate.replace('-', '');
    const claim = moves ? await tx.get(db.doc(`plates/${newPlate.replace('-', '')}`)) : null;
    if (claim?.exists && claim.get('uid') !== driverId) {
      throw new HttpsError('already-exists', 'Esa placa ya la registró otro conductor');
    }

    const status = decision === 'approve' ? 'approved' : 'rejected';
    const updates: Record<string, unknown> = {
      pendingChange: {
        ...change,
        status,
        reviewNote: reason,
        reviewedBy: staff.uid,
        reviewedAt: Timestamp.fromMillis(now),
      },
    };
    if (decision === 'approve') {
      Object.assign(updates, fields);
      for (const [doc, path] of Object.entries(change.docs ?? {})) updates[`docs.${doc}`] = path;
      if (moves) {
        tx.set(db.doc(`plates/${newPlate.replace('-', '')}`), { uid: driverId });
        if (oldPlate) tx.delete(db.doc(`plates/${oldPlate.replace('-', '')}`));
      }
    }
    tx.update(driverRef, updates);
    audit(
      db,
      staff,
      {
        action: `driver_change_${decision}`,
        targetType: 'driver',
        targetId: driverId,
        before: { kind: change.kind, ...Object.fromEntries(Object.keys(fields).map((k) => [k, driver.get(k) ?? null])) },
        after: { kind: change.kind, ...fields },
        reason: reason ?? undefined,
      },
      tx,
    );
    return { status };
  });
}
