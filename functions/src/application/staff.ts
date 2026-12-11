import { type Role, isRole, type Staff, type CallerToken, type AuditEntry } from '../domain/staff.js';
import { type DocumentStore as Firestore, type UnitOfWork as Transaction } from './ports.js';
import { ApplicationError as HttpsError } from '../domain/errors.js';
import { WriteTransform as FieldValue } from '../domain/values.js';

/**
 * The staff member behind a request, checked against their record: the
 * role in the token is signed by Google, the record says whether the
 * account is still active (a deactivated person loses access at once),
 * and whether THIS session passed the second factor (10.1).
 */
export async function staffCaller(
  db: Firestore,
  token: CallerToken | undefined,
  allowed: readonly Role[],
  { requireSecondFactor = true } = {},
): Promise<Staff> {
  if (!token) throw new HttpsError('unauthenticated', 'Inicia sesión en el panel');
  if (!isRole(token.role)) {
    throw new HttpsError('permission-denied', 'Tu cuenta no es del equipo de MotoYa');
  }
  if (!allowed.includes(token.role)) {
    throw new HttpsError('permission-denied', 'Tu rol no permite esta acción');
  }
  const record = await db.doc(`staff/${token.uid}`).get();
  if (record.get('active') !== true || record.get('role') !== token.role) {
    throw new HttpsError('permission-denied', 'Tu cuenta del panel está desactivada');
  }
  if (
    requireSecondFactor &&
    (token.authTime === undefined || record.get('mfaAuthTime') !== token.authTime)
  ) {
    throw new HttpsError('unauthenticated', 'Escribe el código de tu app autenticadora');
  }
  return { uid: token.uid, name: record.get('name') ?? '', role: token.role };
}

/**
 * Section 10.4: who did what and when, with the value before and after.
 * Nobody can edit or delete it: the rules close the collection to writes.
 */
export function audit(
  db: Firestore,
  staff: Staff,
  entry: AuditEntry,
  tx?: Transaction,
): Promise<unknown> | void {
  const ref = db.collection('audit').doc();
  const data = {
    actorUid: staff.uid,
    actorName: staff.name,
    actorRole: staff.role,
    action: entry.action,
    targetType: entry.targetType,
    targetId: entry.targetId,
    before: entry.before ?? null,
    after: entry.after ?? null,
    reason: entry.reason ?? null,
    at: FieldValue.serverTimestamp(),
  };
  if (tx) {
    tx.set(ref, data);
    return;
  }
  return ref.set(data);
}
