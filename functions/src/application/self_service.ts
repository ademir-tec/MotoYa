import { phoneKey, suggestionTopics, problemTopics, feedbackPerDay } from '../domain/self_service.js';
import { type FileStorage as Bucket, type IdentityDirectory as Auth, type DocumentStore as Firestore } from './ports.js';
import { Instant as Timestamp } from '../domain/values.js';
import { ApplicationError as HttpsError } from '../domain/errors.js';
import { audit } from './staff.js';
import { type Staff } from '../domain/staff.js';

/**
 * Deletes the account and its personal data, as the privacy policy says:
 * trips, top-ups and alerts stay 2 years for safety; a suspension survives
 * the deletion, so deleting cannot erase it (RN-72).
 */
export async function deleteAccountFor(
  db: Firestore,
  auth: Auth,
  bucket: Bucket,
  uid: string,
  phone: string,
  now = Date.now(),
): Promise<{ deleted: true }> {
  const userRef = db.doc(`users/${uid}`);
  const driverRef = db.doc(`drivers/${uid}`);
  const [user, driver] = await Promise.all([userRef.get(), driverRef.get()]);
  if (typeof user.get('activeTripId') === 'string' || typeof driver.get('activeTripId') === 'string') {
    throw new HttpsError('failed-precondition', 'Termina o cancela tu viaje antes de eliminar tu cuenta');
  }

  const requestId = user.get('activeRequestId');
  if (typeof requestId === 'string') {
    const request = db.doc(`requests/${requestId}`);
    if ((await request.get()).get('status') === 'searching') {
      await request.update({ status: 'cancelled', cancelledAt: Timestamp.fromMillis(now) });
    }
  }

  const suspended = user.get('status') === 'suspended' || driver.get('status') === 'suspended';
  if (suspended) {
    await db.doc(`suspendedPhones/${phoneKey(phone)}`).set({
      permanent: user.get('permanent') === true,
      reason: user.get('suspensionReason') ?? driver.get('reviewNote') ?? null,
      at: Timestamp.fromMillis(now),
    });
  }
  // Only what safety needs: no name, no number.
  await db.doc(`deletedAccounts/${uid}`).set({
    deletedAt: Timestamp.fromMillis(now),
    wasDriver: driver.exists,
    suspended,
  });

  const key = user.get('usernameKey');
  if (typeof key === 'string') {
    const alias = db.doc(`usernames/${key}`);
    if ((await alias.get()).get('uid') === uid) await alias.delete();
  }
  // The plate and the DNI become free for whoever registers them next.
  const plate = (driver.get('plate') as string | undefined)?.replace('-', '');
  if (plate) {
    const claim = db.doc(`plates/${plate}`);
    if ((await claim.get()).get('uid') === uid) await claim.delete();
  }
  const identity = await db.doc(`drivers/${uid}/private/identity`).get();
  const dni = identity.get('dni');
  if (typeof dni === 'string') {
    const claim = db.doc(`dnis/${dni}`);
    if ((await claim.get()).get('uid') === uid) await claim.delete();
  }

  await Promise.all([
    db.recursiveDelete(userRef),
    db.recursiveDelete(driverRef),
    db.doc(`presence/${uid}`).delete(),
    // The document photos: identity data, not needed any more.
    bucket.deleteFiles({ prefix: `drivers/${uid}/` }).catch(() => undefined),
  ]);
  await auth.deleteUser(uid).catch((e: { code?: string }) => {
    if (e.code !== 'auth/user-not-found') throw e;
  });
  return { deleted: true };
}

/**
 * RN-66: an administrator or the owner reads a suggestion and marks it
 * read. Nobody answers the author: the app only thanks them. Who read it
 * stays with it and in the history.
 */
export async function markSuggestionReadFor(
  db: Firestore,
  staff: Staff,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ status: 'read' }> {
  const id = typeof data.id === 'string' && /^[A-Za-z0-9_-]{1,64}$/.test(data.id) ? data.id : null;
  if (!id) throw new HttpsError('invalid-argument', 'Falta la sugerencia');
  const ref = db.doc(`suggestions/${id}`);
  await db.runTransaction(async (tx) => {
    const suggestion = await tx.get(ref);
    if (!suggestion.exists) throw new HttpsError('not-found', 'Esa sugerencia no existe');
    tx.update(ref, { status: 'read', readBy: staff.uid, readByName: staff.name, readAt: Timestamp.fromMillis(now) });
    audit(db, staff, { action: 'suggestion_read', targetType: 'suggestion', targetId: id, after: { status: 'read' } }, tx);
  });
  return { status: 'read' };
}

/**
 * RN-66: a suggestion goes to support's inbox; RF-P20: a problem opens a
 * case in "SOS y reclamos".
 */
export async function sendFeedbackFor(
  db: Firestore,
  uid: string,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ saved: true }> {
  const kind = data.kind;
  if (kind !== 'suggestion' && kind !== 'problem') {
    throw new HttpsError('invalid-argument', 'Elige sugerencia o problema');
  }
  const topics = kind === 'suggestion' ? suggestionTopics : problemTopics;
  const topic = data.topic;
  if (typeof topic !== 'string' || !topics.includes(topic)) {
    throw new HttpsError('invalid-argument', 'Elige un tema');
  }
  const text = typeof data.text === 'string' ? data.text.trim() : '';
  if (text.length < 10) throw new HttpsError('invalid-argument', 'Cuéntanos un poco más (10 letras o más)');
  if (text.length > 1000) throw new HttpsError('invalid-argument', 'Escribe hasta 1000 letras');
  const app = data.app === 'driver' ? 'driver' : 'passenger';

  const since = Timestamp.fromMillis(now - 86_400_000);
  const collection = kind === 'suggestion' ? 'suggestions' : 'complaints';
  const today = await db.collection(collection).where('uid', '==', uid).where('createdAt', '>=', since).count().get();
  if (today.data().count >= feedbackPerDay) {
    throw new HttpsError('resource-exhausted', 'Ya enviaste varios hoy. Vuelve a escribir mañana');
  }
  const user = await db.doc(`users/${uid}`).get();
  const authorName = (user.get('name') as string | undefined) ?? 'Usuario';
  await db.collection(collection).add(
    kind === 'suggestion'
      ? { uid, authorName, app, category: topic, text, status: 'new', createdAt: Timestamp.fromMillis(now) }
      : { uid, authorName, app, category: topic, text, status: 'open', createdAt: Timestamp.fromMillis(now) },
  );
  return { saved: true };
}
