import { type Pricing, defaultPricing, pricingProblem, launchWindow } from '../domain/pricing.js';
import { audit } from './staff.js';
import { requiredReason, type Staff } from '../domain/staff.js';
import { WriteTransform as FieldValue } from '../domain/values.js';
import { type DocumentStore as Firestore } from './ports.js';
import { ApplicationError as HttpsError } from '../domain/errors.js';

/** Only the owner changes fares and commission; the history keeps both values. */
export async function updatePricingFor(
  db: Firestore,
  staff: Staff,
  data: { pricing?: unknown; launch?: unknown; reason?: unknown },
): Promise<Pricing> {
  const reason = requiredReason(data.reason);
  const input = (data.pricing ?? {}) as Record<string, unknown>;
  const next = { ...defaultPricing };
  for (const key of Object.keys(defaultPricing) as (keyof Pricing)[]) {
    next[key] = Number(input[key]);
  }
  const problem = pricingProblem(next);
  if (problem) throw new HttpsError('invalid-argument', problem);
  const launch = launchWindow(data.launch);

  const ref = db.doc('config/pricing');
  await db.runTransaction(async (tx) => {
    const current = await tx.get(ref);
    const before = { ...defaultPricing, ...(current.data() ?? {}) };
    const after = {
      ...next,
      launchStart: launch?.start ?? null,
      launchEnd: launch?.end ?? null,
    };
    tx.set(ref, { ...after, updatedBy: staff.uid, updatedAt: FieldValue.serverTimestamp() });
    audit(
      db,
      staff,
      { action: 'update_pricing', targetType: 'config', targetId: 'pricing', before, after, reason },
      tx,
    );
  });
  return next;
}
