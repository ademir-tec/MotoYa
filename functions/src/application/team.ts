import { audit } from './staff.js';
import { type Role, isRole, type Staff, requiredId, requiredReason } from '../domain/staff.js';
import { type IdentityDirectory as Auth, type DocumentStore as Firestore } from './ports.js';
import { WriteTransform as FieldValue } from '../domain/values.js';
import { ApplicationError as HttpsError } from '../domain/errors.js';
import { emailPattern, manages } from '../domain/team.js';
import { randomBytes } from 'node:crypto';

/**
 * The first owner: the person whose email is set as OWNER_EMAIL when the
 * functions are deployed. The account itself is created by hand in the
 * Firebase console; this gives it the role, once.
 */
export async function bootstrapOwnerFor(
  db: Firestore,
  auth: Auth,
  caller: { uid: string; email?: string },
  ownerEmail: string,
): Promise<{ role: Role }> {
  const email = caller.email?.toLowerCase();
  if (!ownerEmail || !email || email !== ownerEmail.toLowerCase()) {
    throw new HttpsError('permission-denied', 'Tu cuenta no es del equipo de MotoYa');
  }
  await db.runTransaction(async (tx) => {
    const flag = db.doc('meta/owner');
    const existing = await tx.get(flag);
    if (existing.exists && existing.get('uid') !== caller.uid) {
      throw new HttpsError('permission-denied', 'El dueño ya está registrado');
    }
    tx.set(flag, { uid: caller.uid, at: FieldValue.serverTimestamp() });
    tx.set(
      db.doc(`staff/${caller.uid}`),
      {
        email,
        name: 'Dueño',
        role: 'owner',
        active: true,
        createdBy: caller.uid,
        createdAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
    audit(
      db,
      { uid: caller.uid, name: 'Dueño', role: 'owner' },
      { action: 'bootstrap_owner', targetType: 'staff', targetId: caller.uid },
      tx,
    );
  });
  await auth.setCustomUserClaims(caller.uid, { role: 'owner' });
  return { role: 'owner' };
}

/**
 * A new person on the team. Returns a link to set the password, which
 * the creator sends privately (WhatsApp, in person): the panel has no
 * "Crear cuenta" and nobody ever sees someone else's password.
 */
export async function createStaffFor(
  db: Firestore,
  auth: Auth,
  staff: Staff,
  data: { email?: unknown; name?: unknown; role?: unknown },
): Promise<{ uid: string; passwordLink: string }> {
  const email = typeof data.email === 'string' ? data.email.trim().toLowerCase() : '';
  const name = typeof data.name === 'string' ? data.name.trim() : '';
  if (!emailPattern.test(email)) throw new HttpsError('invalid-argument', 'Escribe un correo válido');
  if (name.length < 3 || name.length > 40) {
    throw new HttpsError('invalid-argument', 'Escribe el nombre (3 a 40 caracteres)');
  }
  if (!isRole(data.role) || data.role === 'owner') {
    throw new HttpsError('invalid-argument', 'Elige un rol');
  }
  const role = data.role;
  if (!manages[staff.role].includes(role)) {
    throw new HttpsError('permission-denied', 'Tu rol no puede crear esa cuenta');
  }

  let uid: string;
  try {
    // A long random password nobody knows; the person sets their own.
    // The owner or an administrator typed the email and sends the link
    // privately; the second factor needs a verified email (10.1).
    const user = await auth.createUser({
      email,
      emailVerified: true,
      displayName: name,
      password: randomBytes(24).toString('base64url'),
    });
    uid = user.uid;
  } catch (e) {
    if ((e as { code?: string }).code === 'auth/email-already-exists') {
      throw new HttpsError('already-exists', 'Ese correo ya tiene una cuenta');
    }
    throw e;
  }
  await auth.setCustomUserClaims(uid, { role });
  await db.doc(`staff/${uid}`).set({
    email,
    name,
    role,
    active: true,
    createdBy: staff.uid,
    createdAt: FieldValue.serverTimestamp(),
  });
  await audit(db, staff, {
    action: 'create_staff',
    targetType: 'staff',
    targetId: uid,
    after: { email, name, role },
  });
  const passwordLink = await auth.generatePasswordResetLink(email);
  return { uid, passwordLink };
}

/** Deactivating closes every session of that person at once (10.1). */
export async function setStaffActiveFor(
  db: Firestore,
  auth: Auth,
  staff: Staff,
  data: { uid?: unknown; active?: unknown; reason?: unknown },
): Promise<{ active: boolean }> {
  const uid = requiredId(data.uid, 'la cuenta');
  const active = data.active === true;
  const reason = requiredReason(data.reason);
  if (uid === staff.uid) {
    throw new HttpsError('failed-precondition', 'No puedes cambiar tu propia cuenta');
  }
  const ref = db.doc(`staff/${uid}`);
  const record = await ref.get();
  const role = record.get('role');
  if (!record.exists || !isRole(role)) throw new HttpsError('not-found', 'Esa cuenta no existe');
  if (!manages[staff.role].includes(role)) {
    throw new HttpsError('permission-denied', 'Tu rol no puede cambiar esa cuenta');
  }
  await auth.updateUser(uid, { disabled: !active });
  if (!active) await auth.revokeRefreshTokens(uid);
  await ref.update({ active, updatedAt: FieldValue.serverTimestamp() });
  await audit(db, staff, {
    action: active ? 'activate_staff' : 'deactivate_staff',
    targetType: 'staff',
    targetId: uid,
    before: { active: record.get('active') },
    after: { active },
    reason,
  });
  return { active };
}
