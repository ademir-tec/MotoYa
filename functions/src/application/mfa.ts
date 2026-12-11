import { type AlertKind, maxFailures, lockMinutes, limaHour, revealActions } from '../domain/mfa.js';
import { WriteTransform as FieldValue, Instant as Timestamp } from '../domain/values.js';
import { type DocumentStore as Firestore } from './ports.js';
import { type Staff } from '../domain/staff.js';
import { newSecret, otpauthUrl, fromBase32, matchingStep } from '../domain/totp.js';
import { ApplicationError as HttpsError } from '../domain/errors.js';
import { audit } from './staff.js';
import { createHash } from 'node:crypto';

/** Section 10.4: automatic alerts for the owner. */
export async function raiseAlert(
  db: Firestore,
  kind: AlertKind,
  staff: { uid: string; name: string; role?: string },
  detail: string,
): Promise<void> {
  await db.collection('alerts').add({
    kind,
    staffUid: staff.uid,
    staffName: staff.name,
    staffRole: staff.role ?? null,
    detail,
    seen: false,
    at: FieldValue.serverTimestamp(),
  });
}

/**
 * Where the person stands with the second factor. The first time, a new
 * secret to scan; it only counts after the first right code.
 */
export async function mfaStartFor(
  db: Firestore,
  staff: Staff,
  email: string,
): Promise<{ enrolled: true } | { enrolled: false; secret: string; url: string }> {
  const ref = db.doc(`staffSecrets/${staff.uid}`);
  const current = await ref.get();
  if (current.get('secret')) return { enrolled: true };
  // The same QR until it is activated: a second request (another tab, a
  // reload) must not invalidate what the person already scanned.
  const pending = current.get('pendingSecret') as string | undefined;
  const secret = pending ?? newSecret();
  if (!pending) await ref.set({ pendingSecret: secret }, { merge: true });
  return { enrolled: false, secret, url: otpauthUrl(secret, email) };
}

/**
 * Checks a code from the authenticator. Each code works once; wrong ones
 * count towards the lock. Returns nothing: it throws when refused.
 */
export async function checkCode(
  db: Firestore,
  staff: { uid: string; name: string; role?: string },
  code: unknown,
  now = Date.now(),
): Promise<{ firstTime: boolean }> {
  const ref = db.doc(`staffSecrets/${staff.uid}`);
  const outcome = await db.runTransaction(async (tx) => {
    const current = await tx.get(ref);
    const lockedUntil = current.get('lockedUntil') as Timestamp | undefined;
    if (lockedUntil && lockedUntil.toMillis() > now) {
      const minutes = Math.ceil((lockedUntil.toMillis() - now) / 60_000);
      return { refused: `Cuenta bloqueada por intentos fallidos. Espera ${minutes} min` };
    }
    const saved = current.get('secret') as string | undefined;
    const pending = current.get('pendingSecret') as string | undefined;
    const secret = saved ?? pending;
    if (!secret) return { refused: 'Primero configura la app autenticadora' };

    const step = typeof code === 'string' ? matchingStep(fromBase32(secret), code, now) : null;
    const lastStep = (current.get('lastStep') as number | undefined) ?? -1;
    if (step !== null && step <= lastStep) {
      // A right code, already spent: not an attack, just too soon.
      return { refused: 'Ese código ya se usó. Espera el siguiente (cambia cada 30 s)' };
    }
    if (step === null) {
      const failures = ((current.get('failures') as number | undefined) ?? 0) + 1;
      if (failures >= maxFailures) {
        tx.set(
          ref,
          { failures: 0, lockedUntil: Timestamp.fromMillis(now + lockMinutes * 60_000) },
          { merge: true },
        );
        return { refused: `Código incorrecto. Cuenta bloqueada ${lockMinutes} min`, locked: true };
      }
      tx.set(ref, { failures }, { merge: true });
      return {
        refused: `Código incorrecto. Te quedan ${maxFailures - failures} intentos`,
      };
    }
    tx.set(
      ref,
      saved
        ? { lastStep: step, failures: 0 }
        : { secret: pending, pendingSecret: FieldValue.delete(), lastStep: step, failures: 0 },
      { merge: true },
    );
    return { firstTime: !saved };
  });
  if ('refused' in outcome) {
    if ('locked' in outcome) {
      await raiseAlert(db, 'mfa_locked', staff, `${maxFailures} códigos incorrectos seguidos`);
    }
    throw new HttpsError('permission-denied', outcome.refused!);
  }
  return { firstTime: outcome.firstTime };
}

/**
 * The second step of signing in: a right code marks THIS session (its
 * auth_time) as verified. Another sign-in with the same password, even
 * at the same moment, stays locked out without the phone.
 */
export async function mfaVerifyFor(
  db: Firestore,
  staff: Staff,
  authTime: number,
  data: { code?: unknown; device?: unknown },
  now = Date.now(),
): Promise<{ verified: true }> {
  const { firstTime } = await checkCode(db, staff, data.code, now);
  await db.doc(`staff/${staff.uid}`).update({
    mfaEnrolled: true,
    mfaAuthTime: authTime,
    lastSignInAt: FieldValue.serverTimestamp(),
  });
  await audit(db, staff, {
    action: firstTime ? 'mfa_enrolled' : 'sign_in',
    targetType: 'staff',
    targetId: staff.uid,
  });

  // Section 10.1: a sign-in from a new computer, and odd hours, reach the owner.
  const device = typeof data.device === 'string' ? data.device.slice(0, 64) : '';
  if (device) {
    const hash = createHash('sha256').update(device).digest('hex').slice(0, 24);
    const secrets = db.doc(`staffSecrets/${staff.uid}`);
    const known = ((await secrets.get()).get('devices') as string[] | undefined) ?? [];
    if (!known.includes(hash)) {
      await secrets.set({ devices: FieldValue.arrayUnion(hash) }, { merge: true });
      if (known.length > 0) {
        await raiseAlert(db, 'new_device', staff, 'Ingresó desde un equipo nuevo');
      }
    }
  }
  const hour = limaHour(now);
  if (hour >= 23 || hour < 6) {
    await raiseAlert(db, 'off_hours', staff, `Ingresó a las ${hour}:00 (hora de Lima)`);
  }
  return { verified: true };
}

/**
 * Section 10.1: sensitive actions ask for the code again (fares, bans,
 * balance adjustments, exports, team accounts).
 */
export async function stepUp(db: Firestore, staff: Staff, code: unknown): Promise<void> {
  if (typeof code !== 'string' || code.length === 0) {
    throw new HttpsError('failed-precondition', 'Escribe el código de tu app autenticadora');
  }
  await checkCode(db, staff, code);
}

/**
 * Section 10.4: someone looking at the data of many people in a short
 * time reaches the owner, once when they reach the limit.
 */
export async function watchReveals(db: Firestore, staff: Staff, limit = 20): Promise<void> {
  const hourAgo = Timestamp.fromMillis(Date.now() - 3_600_000);
  const looked = await db
    .collection('audit')
    .where('actorUid', '==', staff.uid)
    .where('action', 'in', revealActions)
    .where('at', '>=', hourAgo)
    .count()
    .get();
  if (looked.data().count === limit) {
    await raiseAlert(db, 'many_reveals', staff, `Vio datos personales ${limit} veces en una hora`);
  }
}
