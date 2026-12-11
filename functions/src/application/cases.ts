import { collections } from '../domain/cases.js';
import { audit } from './staff.js';
import { requiredId, requiredReason, type Staff } from '../domain/staff.js';
import { WriteTransform as FieldValue } from '../domain/values.js';
import { type DocumentStore as Firestore } from './ports.js';
import { ApplicationError as HttpsError } from '../domain/errors.js';

/**
 * RF-S05, RF-S20: someone takes an SOS alert or a complaint, so two
 * agents do not attend the same one, and closes it with what was done.
 * An SOS nobody takes in 2 minutes goes to the administrator (RF-S27).
 */
export async function updateCaseFor(
  db: Firestore,
  staff: Staff,
  data: { kind?: unknown; id?: unknown; action?: unknown; note?: unknown },
): Promise<{ status: string }> {
  const kind = data.kind;
  if (kind !== 'sos' && kind !== 'complaint') {
    throw new HttpsError('invalid-argument', 'Elige una alerta o un reclamo');
  }
  const id = requiredId(data.id, 'el caso');
  const action = data.action;
  if (action !== 'take' && action !== 'close') {
    throw new HttpsError('invalid-argument', 'Elige tomar o cerrar');
  }
  const note = action === 'close' ? requiredReason(data.note) : null;
  const ref = db.doc(`${collections[kind]}/${id}`);

  return db.runTransaction(async (tx) => {
    const current = await tx.get(ref);
    if (!current.exists) throw new HttpsError('not-found', 'Ese caso no existe');
    const status = current.get('status');
    if (status === 'closed') throw new HttpsError('failed-precondition', 'Este caso ya está cerrado');
    if (action === 'take') {
      const owner = current.get('takenBy');
      if (owner && owner !== staff.uid) {
        throw new HttpsError('failed-precondition', `Ya lo atiende ${current.get('takenByName') ?? 'otra persona'}`);
      }
      tx.update(ref, {
        status: 'taken',
        takenBy: staff.uid,
        takenByName: staff.name,
        takenAt: FieldValue.serverTimestamp(),
      });
    } else {
      // Whoever attends it closes it; an administrator can close any.
      const attending = current.get('takenBy');
      if (attending !== staff.uid && staff.role === 'agent') {
        throw new HttpsError('failed-precondition', 'Primero toma el caso');
      }
      tx.update(ref, {
        status: 'closed',
        resolution: note,
        closedBy: staff.uid,
        closedAt: FieldValue.serverTimestamp(),
      });
    }
    const next = action === 'take' ? 'taken' : 'closed';
    audit(
      db,
      staff,
      {
        action: `${kind}_${action}`,
        targetType: kind,
        targetId: id,
        before: { status },
        after: { status: next },
        reason: note ?? undefined,
      },
      tx,
    );
    return { status: next };
  });
}

/** What support did while attending a case, one note at a time. */
export async function addCaseNoteFor(
  db: Firestore,
  staff: Staff,
  data: { kind?: unknown; id?: unknown; text?: unknown },
): Promise<{ added: boolean }> {
  const kind = data.kind;
  if (kind !== 'sos' && kind !== 'complaint') {
    throw new HttpsError('invalid-argument', 'Elige una alerta o un reclamo');
  }
  const id = requiredId(data.id, 'el caso');
  const text = requiredReason(data.text);
  const ref = db.doc(`${collections[kind]}/${id}`);
  const current = await ref.get();
  if (!current.exists) throw new HttpsError('not-found', 'Ese caso no existe');
  if (current.get('status') === 'closed') {
    throw new HttpsError('failed-precondition', 'Este caso ya está cerrado');
  }
  await ref.collection('notes').add({
    text,
    by: staff.uid,
    byName: staff.name,
    at: FieldValue.serverTimestamp(),
  });
  return { added: true };
}
