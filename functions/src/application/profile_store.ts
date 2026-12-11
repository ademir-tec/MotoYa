import { usernameKey, usernameProblem, isAvatarId, nameProblem } from '../domain/profile_rules.js';
import { type DocumentStore as Firestore } from './ports.js';
import { type ProfileInput, termsVersionOf, maskPhone } from '../domain/profile_store.js';
import { phoneKey } from '../domain/self_service.js';
import { WriteTransform as FieldValue } from '../domain/values.js';
import { ApplicationError as HttpsError } from '../domain/errors.js';

/** RN-75: whether [username] is free for [uid]. */
export async function checkUsernameFor(db: Firestore, uid: string, username: string) {
  const problem = usernameProblem(username);
  if (problem) return { available: false, problem };
  const owner = await db.doc(`usernames/${usernameKey(username)}`).get();
  return { available: !owner.exists || owner.get('uid') === uid };
}

/**
 * Saves the passenger's name, alias and avatar (RN-73, RN-75). The alias
 * is reserved in the same transaction, so two people typing it at once
 * cannot both get it; the previous alias is released.
 */
export async function saveProfileFor(
  db: Firestore,
  uid: string,
  phone: string,
  input: ProfileInput,
): Promise<{ saved: boolean }> {
  const name = input.name.trim();
  const username = input.username.trim();
  const problem = nameProblem(name) ?? usernameProblem(username);
  if (problem) throw new HttpsError('invalid-argument', problem);
  if (!isAvatarId(input.avatarId)) {
    throw new HttpsError('invalid-argument', 'Elige uno de los avatares de MotoYa');
  }
  const avatarId = input.avatarId;
  const termsVersion = termsVersionOf(input.termsVersion);

  const key = usernameKey(username);
  const userRef = db.doc(`users/${uid}`);
  const nameRef = db.doc(`usernames/${key}`);

  return db.runTransaction(async (tx) => {
    const [user, owner, suspendedPhone] = await Promise.all([
      tx.get(userRef),
      tx.get(nameRef),
      tx.get(db.doc(`suspendedPhones/${phoneKey(phone)}`)),
    ]);
    // RN-72: a suspension covers the whole account.
    if (user.get('status') === 'suspended') {
      throw new HttpsError('permission-denied', 'Tu cuenta está suspendida. Escribe a soporte');
    }
    if (owner.exists && owner.get('uid') !== uid) return { saved: false };

    const previousKey = user.get('usernameKey') as string | undefined;
    if (previousKey && previousKey !== key) {
      tx.delete(db.doc(`usernames/${previousKey}`));
    }
    if (!owner.exists) tx.set(nameRef, { uid, createdAt: FieldValue.serverTimestamp() });

    tx.set(
      userRef,
      {
        phoneMasked: maskPhone(phone),
        // Profiles saved before 29 Sep 2026 kept the full number here.
        phone: FieldValue.delete(),
        name,
        username,
        usernameKey: key,
        avatarId,
        // Proof of which terms the person accepted, and when.
        ...(termsVersion && user.get('termsVersion') !== termsVersion
          ? { termsVersion, termsAcceptedAt: FieldValue.serverTimestamp() }
          : {}),
        updatedAt: FieldValue.serverTimestamp(),
        ...(user.exists
          ? {}
          : {
              createdAt: FieldValue.serverTimestamp(),
              // RN-72: deleting a suspended account does not lift it.
              ...(suspendedPhone.exists
                ? {
                    status: 'suspended',
                    permanent: suspendedPhone.get('permanent') === true,
                    suspendedUntil: null,
                    suspensionReason: 'Esta cuenta estaba suspendida antes de eliminarse (RN-72)',
                  }
                : { status: 'active' }),
            }),
      },
      { merge: true },
    );
    // The full number lives apart: support sees it hidden (10.2).
    tx.set(db.doc(`users/${uid}/private/contact`), { phone }, { merge: true });
    return { saved: true };
  });
}
