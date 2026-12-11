import { maxSuspensionDays } from '../domain/accounts.js';
import { audit } from './staff.js';
import { requiredId, requiredReason, type Staff } from '../domain/staff.js';
import { WriteTransform as FieldValue, Instant as Timestamp } from '../domain/values.js';
import { type DocumentStore as Firestore } from './ports.js';
import { ApplicationError as HttpsError } from '../domain/errors.js';
import { cents } from '../domain/review.js';
import { watchReveals } from './mfa.js';

/**
 * RF-S07, RF-S21: suspend or reactivate a passenger or a driver. A
 * suspension covers the whole account (RN-72) and ends by itself after
 * [days]; without days it is permanent, which only the owner applies
 * or lifts (RN-46).
 */
export async function setAccountStatusFor(
  db: Firestore,
  staff: Staff,
  data: { uid?: unknown; status?: unknown; days?: unknown; reason?: unknown },
): Promise<{ status: string }> {
  const uid = requiredId(data.uid, 'la cuenta');
  const reason = requiredReason(data.reason);
  if (data.status !== 'active' && data.status !== 'suspended') {
    throw new HttpsError('invalid-argument', 'Elige suspender o reactivar');
  }
  const status = data.status;
  const days = data.days == null ? null : Number(data.days);
  if (days !== null && (!Number.isInteger(days) || days < 1 || days > 365)) {
    throw new HttpsError('invalid-argument', 'Los días van de 1 a 365');
  }
  const limit = maxSuspensionDays[staff.role];
  if (status === 'suspended' && limit !== null && (days === null || days > limit)) {
    throw new HttpsError(
      'permission-denied',
      limit === 0 ? 'Tu rol no aplica suspensiones' : `Tu rol suspende hasta ${limit} días`,
    );
  }

  const userRef = db.doc(`users/${uid}`);
  const driverRef = db.doc(`drivers/${uid}`);
  await db.runTransaction(async (tx) => {
    const [user, driver] = await Promise.all([tx.get(userRef), tx.get(driverRef)]);
    if (!user.exists && !driver.exists) throw new HttpsError('not-found', 'Esa cuenta no existe');
    const wasPermanent = user.get('status') === 'suspended' && user.get('suspendedUntil') == null;
    if (status === 'active' && wasPermanent && staff.role !== 'owner') {
      throw new HttpsError('permission-denied', 'Solo el dueño levanta una suspensión permanente');
    }
    const until =
      status === 'suspended' && days !== null
        ? Timestamp.fromMillis(Date.now() + days * 86_400_000)
        : null;
    const change = {
      status,
      // A suspension without an end date is a ban (RN-46).
      permanent: status === 'suspended' && days === null,
      suspendedUntil: until,
      suspensionReason: status === 'suspended' ? reason : null,
      updatedAt: FieldValue.serverTimestamp(),
    };
    if (user.exists) tx.update(userRef, change);
    if (driver.exists) {
      // Reactivating puts back the status the driver had: an approved
      // driver works again, one under review stays under review.
      const current = driver.get('status');
      const previous = current === 'suspended' ? driver.get('statusBeforeSuspension') : current;
      tx.update(driverRef, {
        ...change,
        status: status === 'suspended' ? 'suspended' : previous ?? 'approved',
        statusBeforeSuspension: status === 'suspended' ? previous ?? null : null,
      });
    }
    tx.set(db.collection('sanctions').doc(), {
      uid,
      kind: status === 'suspended' ? 'suspension' : 'reactivation',
      days,
      reason,
      by: staff.uid,
      byRole: staff.role,
      at: FieldValue.serverTimestamp(),
    });
    audit(
      db,
      staff,
      {
        action: status === 'suspended' ? 'suspend_account' : 'reactivate_account',
        targetType: 'account',
        targetId: uid,
        before: { status: user.get('status') ?? driver.get('status') },
        after: { status, days },
        reason,
      },
      tx,
    );
  });
  return { status };
}

/**
 * RF-S25: a manual change to a driver's balance, always with a reason.
 * An administrator moves up to S/ 50; more needs the owner.
 */
export async function adjustBalanceFor(
  db: Firestore,
  staff: Staff,
  data: { driverId?: unknown; amount?: unknown; reason?: unknown },
): Promise<{ balance: number }> {
  const driverId = requiredId(data.driverId, 'el conductor');
  const reason = requiredReason(data.reason);
  const amount = cents(Number(data.amount));
  if (!Number.isFinite(amount) || amount === 0 || Math.abs(amount) > 10_000) {
    throw new HttpsError('invalid-argument', 'Escribe un monto válido');
  }
  if (staff.role === 'admin' && Math.abs(amount) > 50) {
    throw new HttpsError('permission-denied', 'Más de S/ 50 lo aprueba el dueño');
  }
  const driverRef = db.doc(`drivers/${driverId}`);
  return db.runTransaction(async (tx) => {
    const driver = await tx.get(driverRef);
    if (!driver.exists) throw new HttpsError('not-found', 'Ese conductor no existe');
    const before = driver.get('balance') ?? 0;
    const balance = cents(before + amount);
    tx.update(driverRef, { balance });
    tx.set(db.collection('walletMoves').doc(), {
      driverId,
      type: 'adjustment',
      amount,
      balanceAfter: balance,
      reason,
      by: staff.uid,
      at: FieldValue.serverTimestamp(),
    });
    audit(
      db,
      staff,
      {
        action: 'adjust_balance',
        targetType: 'driver',
        targetId: driverId,
        before: { balance: before },
        after: { balance },
        reason,
      },
      tx,
    );
    return { balance };
  });
}

/**
 * Section 10.2: phone numbers show hidden (965 *** 649). Showing the
 * full number needs a reason and stays in the history.
 */
export async function revealPhoneFor(
  db: Firestore,
  staff: Staff,
  data: { uid?: unknown; reason?: unknown },
): Promise<{ phone: string }> {
  const uid = requiredId(data.uid, 'la cuenta');
  const reason = requiredReason(data.reason);
  const contact = await db.doc(`users/${uid}/private/contact`).get();
  const phone = contact.get('phone');
  if (typeof phone !== 'string') throw new HttpsError('not-found', 'No hay celular guardado');
  await audit(db, staff, { action: 'reveal_phone', targetType: 'account', targetId: uid, reason });
  await watchReveals(db, staff);
  return { phone };
}

/**
 * Section 10.2: a driver's full DNI and phone. An agent sees them only
 * while reviewing the registration; administrators and the owner with a
 * reason. Who looked, when and why stays in the history.
 */
export async function revealDriverIdentityFor(
  db: Firestore,
  staff: Staff,
  data: { driverId?: unknown; reason?: unknown },
): Promise<{ dni: string | null; phone: string | null }> {
  const driverId = requiredId(data.driverId, 'el conductor');
  const reason = requiredReason(data.reason);
  const driver = await db.doc(`drivers/${driverId}`).get();
  if (!driver.exists) throw new HttpsError('not-found', 'Ese conductor no existe');
  if (staff.role === 'agent' && driver.get('status') !== 'in_review') {
    throw new HttpsError('permission-denied', 'Solo durante la revisión del registro');
  }
  const [identity, contact] = await Promise.all([
    db.doc(`drivers/${driverId}/private/identity`).get(),
    db.doc(`users/${driverId}/private/contact`).get(),
  ]);
  await audit(db, staff, {
    action: 'reveal_identity',
    targetType: 'driver',
    targetId: driverId,
    reason,
  });
  await watchReveals(db, staff);
  return { dni: identity.get('dni') ?? null, phone: contact.get('phone') ?? null };
}
