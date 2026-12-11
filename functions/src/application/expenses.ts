import { expenseCategories } from '../domain/expenses.js';
import { cents } from '../domain/review.js';
import { audit } from './staff.js';
import { type Staff, requiredId, requiredReason } from '../domain/staff.js';
import { WriteTransform as FieldValue, Instant as Timestamp } from '../domain/values.js';
import { type DocumentStore as Firestore } from './ports.js';
import { ApplicationError as HttpsError } from '../domain/errors.js';

/** Only the owner records expenses; the accountant sees them (3.4). */
export async function addExpenseFor(
  db: Firestore,
  staff: Staff,
  data: { category?: unknown; concept?: unknown; amount?: unknown; date?: unknown },
): Promise<{ id: string }> {
  const category = data.category;
  if (typeof category !== 'string' || !(category in expenseCategories)) {
    throw new HttpsError('invalid-argument', 'Elige una categoría');
  }
  const concept = typeof data.concept === 'string' ? data.concept.trim() : '';
  if (concept.length < 3 || concept.length > 120) {
    throw new HttpsError('invalid-argument', 'Escribe el concepto (3 a 120 caracteres)');
  }
  const amount = cents(Number(data.amount));
  if (!Number.isFinite(amount) || amount <= 0 || amount > 100_000) {
    throw new HttpsError('invalid-argument', 'Escribe un monto válido');
  }
  const millis = typeof data.date === 'string' ? Date.parse(data.date) : NaN;
  if (!Number.isFinite(millis) || millis > Date.now() + 86_400_000) {
    throw new HttpsError('invalid-argument', 'Elige la fecha del gasto');
  }
  const ref = db.collection('expenses').doc();
  await ref.set({
    category,
    concept,
    amount,
    date: Timestamp.fromMillis(millis),
    by: staff.uid,
    byName: staff.name,
    createdAt: FieldValue.serverTimestamp(),
  });
  await audit(db, staff, {
    action: 'add_expense',
    targetType: 'expense',
    targetId: ref.id,
    after: { category, concept, amount },
  });
  return { id: ref.id };
}

/** A wrong expense is removed with a reason; the history keeps it. */
export async function deleteExpenseFor(
  db: Firestore,
  staff: Staff,
  data: { id?: unknown; reason?: unknown },
): Promise<{ deleted: boolean }> {
  const id = requiredId(data.id, 'el gasto');
  const reason = requiredReason(data.reason);
  const ref = db.doc(`expenses/${id}`);
  const current = await ref.get();
  if (!current.exists) throw new HttpsError('not-found', 'Ese gasto no existe');
  await ref.delete();
  await audit(db, staff, {
    action: 'delete_expense',
    targetType: 'expense',
    targetId: id,
    before: {
      category: current.get('category'),
      concept: current.get('concept'),
      amount: current.get('amount'),
    },
    reason,
  });
  return { deleted: true };
}
