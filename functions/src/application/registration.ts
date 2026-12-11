import { requiredDocs, allDocs, photoPath, checkApplication } from '../domain/registration.js';
import { maskPhone, termsVersionOf } from '../domain/profile_store.js';
import { type FileStorage as Bucket, type DocumentStore as Firestore } from './ports.js';
import { WriteTransform as FieldValue, Instant as Timestamp } from '../domain/values.js';
import { ApplicationError as HttpsError } from '../domain/errors.js';

/**
 * RF-C04: sends the registration to review. A plate or a DNI belongs to
 * one driver only; the blacklist (section 4.8) stops them for good.
 */
export async function submitDriverApplicationFor(
  db: Firestore,
  bucket: Bucket,
  uid: string,
  phone: string,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ status: 'in_review' }> {
  const a = checkApplication(data, now);

  // The photos must really be there: the app uploaded them first.
  const present = await Promise.all(
    allDocs.map(async (doc) => [doc, (await bucket.file(photoPath(uid, doc)).exists())[0]] as const),
  );
  const docs = Object.fromEntries(present.filter(([, ok]) => ok).map(([doc]) => [doc, photoPath(uid, doc)]));
  const missing = requiredDocs.filter((doc) => !(doc in docs));
  if (missing.length > 0) {
    throw new HttpsError('failed-precondition', `Faltan fotos: ${missing.join(', ')}. Vuelve a enviarlas`);
  }

  const driverRef = db.doc(`drivers/${uid}`);
  const plateRef = db.doc(`plates/${a.plate.replace('-', '')}`);
  const dniRef = db.doc(`dnis/${a.dni}`);
  await db.runTransaction(async (tx) => {
    const [driver, plate, dni, blockedDni, blockedPlate, blockedPhone, user] = await Promise.all([
      tx.get(driverRef),
      tx.get(plateRef),
      tx.get(dniRef),
      tx.get(db.doc(`blacklist/dni_${a.dni}`)),
      tx.get(db.doc(`blacklist/plate_${a.plate.replace('-', '')}`)),
      tx.get(db.doc(`blacklist/phone_${phone.replace('+', '')}`)),
      tx.get(db.doc(`users/${uid}`)),
    ]);
    if (blockedDni.exists || blockedPlate.exists || blockedPhone.exists) {
      throw new HttpsError('permission-denied', 'No podemos aceptar este registro. Escribe a soporte');
    }
    const status = driver.get('status');
    if (status === 'approved') throw new HttpsError('already-exists', 'Ya eres conductor aprobado');
    if (status === 'in_review') throw new HttpsError('failed-precondition', 'Tu registro ya está en revisión');
    if (status === 'suspended') throw new HttpsError('permission-denied', 'Tu cuenta de conductor está suspendida');
    if (plate.exists && plate.get('uid') !== uid) {
      throw new HttpsError('already-exists', 'Esa placa ya está registrada por otro conductor');
    }
    if (dni.exists && dni.get('uid') !== uid) {
      throw new HttpsError('already-exists', 'Ese DNI ya está registrado. Escribe a soporte');
    }
    // A new plate or DNI frees the old claim (a corrected typo).
    const oldPlate = driver.get('plate') as string | undefined;
    if (oldPlate && oldPlate.replace('-', '') !== a.plate.replace('-', '')) {
      tx.delete(db.doc(`plates/${oldPlate.replace('-', '')}`));
    }
    tx.set(plateRef, { uid });
    tx.set(dniRef, { uid });
    tx.set(driverRef, {
      name: a.fullName,
      plate: a.plate,
      brand: a.brand,
      model: a.model,
      color: a.color,
      year: a.year,
      helmet: a.helmet,
      dniLast3: a.dni.slice(-3),
      phoneMasked: (user.get('phoneMasked') as string | undefined) ?? maskPhone(phone),
      docs,
      status: 'in_review',
      observedDocs: [],
      reviewNote: null,
      licenseExpires: a.licenseExpires,
      soatExpires: a.soatExpires,
      balance: (driver.get('balance') as number | undefined) ?? 0,
      submittedAt: Timestamp.fromMillis(now),
      ...(status ? { resubmittedAt: Timestamp.fromMillis(now) } : {}),
      // Proof of the terms the driver accepted with the registration.
      driverTermsVersion: termsVersionOf(data.termsVersion),
      driverTermsAcceptedAt: Timestamp.fromMillis(now),
    }, { merge: true });
    // The full DNI apart: only revealDriverIdentity shows it, and records
    // who looked (10.2).
    tx.set(db.doc(`drivers/${uid}/private/identity`), { dni: a.dni, fullName: a.fullName, at: FieldValue.serverTimestamp() });
  });
  return { status: 'in_review' };
}

/**
 * RF-C05: after support observes some photos, the driver uploads only
 * those again. Each must be newer than the review; then it goes back to
 * the queue.
 */
export async function resubmitDriverDocumentsFor(
  db: Firestore,
  bucket: Bucket,
  uid: string,
  now = Date.now(),
): Promise<{ status: 'in_review' }> {
  const ref = db.doc(`drivers/${uid}`);
  const driver = await ref.get();
  if (driver.get('status') !== 'observed') {
    throw new HttpsError('failed-precondition', 'Tu registro no tiene documentos observados');
  }
  const observed = (driver.get('observedDocs') as string[] | undefined) ?? [];
  const reviewedAt = (driver.get('reviewedAt') as Timestamp | undefined)?.toMillis() ?? 0;
  const stale: string[] = [];
  for (const doc of observed) {
    const file = bucket.file(photoPath(uid, doc));
    const [exists] = await file.exists();
    const updated = exists ? Date.parse(((await file.getMetadata())[0].updated as string | undefined) ?? '') : 0;
    if (!exists || !(updated > reviewedAt)) stale.push(doc);
  }
  if (stale.length > 0) {
    throw new HttpsError('failed-precondition', `Vuelve a tomar: ${stale.join(', ')}`);
  }
  await db.runTransaction(async (tx) => {
    const again = await tx.get(ref);
    if (again.get('status') !== 'observed') {
      throw new HttpsError('failed-precondition', 'Tu registro no tiene documentos observados');
    }
    tx.update(ref, {
      status: 'in_review',
      observedDocs: [],
      resubmittedAt: Timestamp.fromMillis(now),
      docs: { ...(again.get('docs') as Record<string, string>), ...Object.fromEntries(observed.map((d) => [d, photoPath(uid, d)])) },
    });
  });
  return { status: 'in_review' };
}
