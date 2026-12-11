// Runs against the Firestore and Auth emulators: `npm run test:rules`.
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';

import { adjustBalanceFor, revealDriverIdentityFor, revealPhoneFor, setAccountStatusFor } from '../../accounts.js';
import { addCaseNoteFor, updateCaseFor } from '../../cases.js';
import { addExpenseFor, deleteExpenseFor } from '../../expenses.js';
import { checkCode, maxFailures, mfaStartFor, mfaVerifyFor, stepUp } from '../../mfa.js';
import { codeAt, fromBase32, stepAt } from '../../totp.js';
import { defaultPricing, updatePricingFor } from '../../pricing.js';
import { reviewDriverFor, reviewTopUpFor } from '../../review.js';
import { staffCaller, type Staff } from '../../staff.js';
import { bootstrapOwnerFor, createStaffFor, setStaffActiveFor } from '../../team.js';

const app = initializeApp({ projectId: 'demo-motoya' }, 'panel-test');
const db = getFirestore(app);
const auth = getAuth(app);

const agent: Staff = { uid: 'rosa', name: 'Rosa', role: 'agent' };
const admin: Staff = { uid: 'jorge', name: 'Jorge', role: 'admin' };
const owner: Staff = { uid: 'dueno', name: 'Dueño', role: 'owner' };

async function clear() {
  for (const name of ['alerts', 'staffSecrets', 'expenses', 'sosAlerts', 'users', 'drivers', 'topUps', 'walletMoves', 'audit', 'staff', 'sanctions', 'meta', 'config']) {
    const docs = await db.collection(name).listDocuments();
    await Promise.all(docs.map((d) => db.recursiveDelete(d)));
  }
}

beforeEach(async () => {
  await clear();
  await db.doc('drivers/luis').set({ name: 'Luis', status: 'in_review', balance: 0 });
  await db.doc('users/luis').set({ name: 'Luis', status: 'active' });
  await db.doc('users/ana').set({ name: 'Ana', status: 'active' });
  await db.doc('users/ana/private/contact').set({ phone: '+51900000001' });
  await db.doc('topUps/t1').set({ driverId: 'luis', amount: 20, status: 'pending' });
  for (const s of [agent, admin, owner]) {
    await db.doc(`staff/${s.uid}`).set({ name: s.name, role: s.role, active: true, mfaAuthTime: 1000 });
  }
});

const fails = (promise: Promise<unknown>, code: string) => assert.rejects(promise, { code });

test('the caller must be active staff with an allowed role', async () => {
  const rosa = { uid: 'rosa', role: 'agent', authTime: 1000 };
  assert.equal((await staffCaller(db, rosa, ['agent'])).name, 'Rosa');
  // A session that did not pass the authenticator code.
  await fails(staffCaller(db, { ...rosa, authTime: 2000 }, ['agent']), 'unauthenticated');
  await fails(staffCaller(db, { uid: 'rosa', role: 'agent' }, ['agent']), 'unauthenticated');
  assert.equal((await staffCaller(db, { ...rosa, authTime: 2000 }, ['agent'], { requireSecondFactor: false })).name, 'Rosa');
  await fails(staffCaller(db, undefined, ['agent']), 'unauthenticated');
  await fails(staffCaller(db, { uid: 'ana' }, ['agent']), 'permission-denied');
  await fails(staffCaller(db, rosa, ['owner']), 'permission-denied');
  // A role in the token without its staff record, or a deactivated one.
  await fails(staffCaller(db, { uid: 'ana', role: 'owner', authTime: 1000 }, ['owner']), 'permission-denied');
  await db.doc('staff/rosa').update({ active: false });
  await fails(staffCaller(db, rosa, ['agent']), 'permission-denied');
});

test('approving a driver lets the account switch to driver mode, once', async () => {
  assert.deepEqual(await reviewDriverFor(db, agent, { driverId: 'luis', decision: 'approve' }), {
    status: 'approved',
  });
  assert.equal((await db.doc('users/luis').get()).get('driverApproved'), true);
  await fails(reviewDriverFor(db, admin, { driverId: 'luis', decision: 'reject', reason: 'otra vez' }), 'failed-precondition');
  const history = await db.collection('audit').where('action', '==', 'driver_approve').get();
  assert.equal(history.size, 1);
  assert.equal(history.docs[0].get('actorName'), 'Rosa');
});

test('observing needs the documents to fix and a reason', async () => {
  await fails(reviewDriverFor(db, agent, { driverId: 'luis', decision: 'observe', reason: 'borroso' }), 'invalid-argument');
  await fails(reviewDriverFor(db, agent, { driverId: 'luis', decision: 'observe', observedDocs: ['soat'] }), 'invalid-argument');
  await reviewDriverFor(db, agent, {
    driverId: 'luis',
    decision: 'observe',
    observedDocs: ['soat', 'soat'],
    reason: 'El SOAT se ve borroso',
  });
  const driver = await db.doc('drivers/luis').get();
  assert.equal(driver.get('status'), 'observed');
  assert.deepEqual(driver.get('observedDocs'), ['soat']);
});

test('a confirmed top-up credits the balance once, even if two agents click', async () => {
  const results = await Promise.allSettled([
    reviewTopUpFor(db, agent, { topUpId: 't1', decision: 'confirm' }),
    reviewTopUpFor(db, admin, { topUpId: 't1', decision: 'confirm' }),
  ]);
  assert.equal(results.filter((r) => r.status === 'fulfilled').length, 1);
  assert.equal((await db.doc('drivers/luis').get()).get('balance'), 20);
  const moves = await db.collection('walletMoves').where('driverId', '==', 'luis').get();
  assert.equal(moves.size, 1);
  assert.equal(moves.docs[0].get('type'), 'topup');
});

test('rejecting a top-up needs a reason and credits nothing', async () => {
  await fails(reviewTopUpFor(db, agent, { topUpId: 't1', decision: 'reject' }), 'invalid-argument');
  await reviewTopUpFor(db, agent, { topUpId: 't1', decision: 'reject', reason: 'No llegó el Yape' });
  assert.equal((await db.doc('drivers/luis').get()).get('balance'), 0);
});

test('suspensions follow each role limit (3.4)', async () => {
  const suspend = (staff: Staff, days: number | null) =>
    setAccountStatusFor(db, staff, { uid: 'ana', status: 'suspended', days, reason: 'Maltrato al conductor' });
  await fails(suspend(agent, 7), 'permission-denied');
  await fails(suspend(agent, null), 'permission-denied');
  await suspend(agent, 3);
  await fails(suspend(admin, 60), 'permission-denied');
  await suspend(admin, 30);
  await suspend(owner, null);
  assert.equal((await db.doc('users/ana').get()).get('permanent'), true);
  // A permanent suspension is lifted only by the owner (RN-46).
  const lift = (staff: Staff) =>
    setAccountStatusFor(db, staff, { uid: 'ana', status: 'active', reason: 'Apelación aceptada' });
  await fails(lift(admin), 'permission-denied');
  await lift(owner);
  assert.equal((await db.doc('users/ana').get()).get('status'), 'active');
  assert.equal((await db.collection('sanctions').where('uid', '==', 'ana').get()).size, 4);
});

test('suspending a driver under review and reactivating keeps the review', async () => {
  await setAccountStatusFor(db, admin, { uid: 'luis', status: 'suspended', days: 5, reason: 'Revisión de fraude' });
  assert.equal((await db.doc('drivers/luis').get()).get('status'), 'suspended');
  await setAccountStatusFor(db, admin, { uid: 'luis', status: 'active', reason: 'Todo en orden' });
  assert.equal((await db.doc('drivers/luis').get()).get('status'), 'in_review');
});

test('balance adjustments: an administrator up to S/ 50, the owner more', async () => {
  await fails(adjustBalanceFor(db, admin, { driverId: 'luis', amount: 80, reason: 'Devolución' }), 'permission-denied');
  await adjustBalanceFor(db, admin, { driverId: 'luis', amount: 12.5, reason: 'Comisión cobrada dos veces' });
  const { balance } = await adjustBalanceFor(db, owner, { driverId: 'luis', amount: 80, reason: 'Promoción' });
  assert.equal(balance, 92.5);
  await fails(adjustBalanceFor(db, owner, { driverId: 'luis', amount: 5, reason: '' }), 'invalid-argument');
});

test('revealing a phone needs a reason and is recorded', async () => {
  await fails(revealPhoneFor(db, agent, { uid: 'ana' }), 'invalid-argument');
  assert.deepEqual(await revealPhoneFor(db, agent, { uid: 'ana', reason: 'Reclamo abierto' }), {
    phone: '+51900000001',
  });
  const history = await db.collection('audit').where('action', '==', 'reveal_phone').get();
  assert.equal(history.docs[0].get('reason'), 'Reclamo abierto');
});

test('fares change within limits and the history keeps both values', async () => {
  await fails(
    updatePricingFor(db, owner, { pricing: { ...defaultPricing, pricePerKm: 214 }, reason: 'Nueva tarifa' }),
    'invalid-argument',
  );
  await updatePricingFor(db, owner, { pricing: { ...defaultPricing, pricePerKm: 2.3 }, reason: 'Subió la gasolina' });
  assert.equal((await db.doc('config/pricing').get()).get('pricePerKm'), 2.3);
  const change = (await db.collection('audit').where('action', '==', 'update_pricing').get()).docs[0];
  assert.equal(change.get('before').pricePerKm, 2.14);
  assert.equal(change.get('after').pricePerKm, 2.3);
});

test('the team: the owner is set once; who creates and deactivates whom', async () => {
  const user = await auth.createUser({ email: 'alvaro@motoya.pe', password: 'una-clave-larga-123' });
  await fails(bootstrapOwnerFor(db, auth, { uid: user.uid, email: 'otro@motoya.pe' }, 'alvaro@motoya.pe'), 'permission-denied');
  await bootstrapOwnerFor(db, auth, { uid: user.uid, email: 'Alvaro@motoya.pe' }, 'alvaro@motoya.pe');
  assert.equal((await auth.getUser(user.uid)).customClaims?.role, 'owner');
  await fails(bootstrapOwnerFor(db, auth, { uid: 'otro', email: 'alvaro@motoya.pe' }, 'alvaro@motoya.pe'), 'permission-denied');

  const me: Staff = { uid: user.uid, name: 'Dueño', role: 'owner' };
  const email = `agente${Date.now()}@motoya.pe`;
  const created = await createStaffFor(db, auth, me, { email, name: 'Rosa Quispe', role: 'agent' });
  assert.match(created.passwordLink, /^https?:\/\//);
  assert.equal((await auth.getUser(created.uid)).customClaims?.role, 'agent');
  await fails(createStaffFor(db, auth, me, { email, name: 'Rosa', role: 'agent' }), 'already-exists');
  await fails(createStaffFor(db, auth, admin, { email: 'x@motoya.pe', name: 'Admin 2', role: 'admin' }), 'permission-denied');
  await fails(createStaffFor(db, auth, me, { email: 'y@motoya.pe', name: 'Otro dueño', role: 'owner' }), 'invalid-argument');

  await setStaffActiveFor(db, auth, admin, { uid: created.uid, active: false, reason: 'Ya no trabaja aquí' });
  assert.equal((await auth.getUser(created.uid)).disabled, true);
  assert.equal((await db.doc(`staff/${created.uid}`).get()).get('active'), false);
  await fails(setStaffActiveFor(db, auth, admin, { uid: 'jorge', active: false, reason: 'Probando' }), 'failed-precondition');
});

test('an SOS is attended by one person and closed with what was done', async () => {
  await db.doc('sosAlerts/s1').set({ status: 'open', tripId: 'v1' });
  await updateCaseFor(db, agent, { kind: 'sos', id: 's1', action: 'take' });
  await fails(updateCaseFor(db, admin, { kind: 'sos', id: 's1', action: 'take' }), 'failed-precondition');
  await fails(updateCaseFor(db, agent, { kind: 'sos', id: 's1', action: 'close' }), 'invalid-argument');
  await updateCaseFor(db, agent, { kind: 'sos', id: 's1', action: 'close', note: 'Pasajera a salvo, llamó al 105' });
  const alert = await db.doc('sosAlerts/s1').get();
  assert.equal(alert.get('status'), 'closed');
  assert.equal(alert.get('takenByName'), 'Rosa');
});

test("a driver's full DNI and phone: agents only during review, always recorded", async () => {
  await db.doc('drivers/luis/private/identity').set({ dni: '45871230' });
  await db.doc('users/luis/private/contact').set({ phone: '+51966221340' });
  await fails(revealDriverIdentityFor(db, agent, { driverId: 'luis' }), 'invalid-argument');
  assert.deepEqual(
    await revealDriverIdentityFor(db, agent, { driverId: 'luis', reason: 'Reviso el registro' }),
    { dni: '45871230', phone: '+51966221340' },
  );
  await db.doc('drivers/luis').update({ status: 'approved' });
  await fails(revealDriverIdentityFor(db, agent, { driverId: 'luis', reason: 'Curiosidad' }), 'permission-denied');
  await revealDriverIdentityFor(db, admin, { driverId: 'luis', reason: 'Reclamo de cobro' });
  const looks = await db.collection('audit').where('action', '==', 'reveal_identity').get();
  assert.deepEqual(looks.docs.map((d) => d.get('actorName')).sort(), ['Jorge', 'Rosa']);
  assert.ok(looks.docs.every((d) => d.get('at') != null));
});

test('case notes are kept while the case is open', async () => {
  await db.doc('sosAlerts/s2').set({ status: 'taken', takenBy: 'rosa' });
  await addCaseNoteFor(db, agent, { kind: 'sos', id: 's2', text: 'Llamé a la pasajera, está bien' });
  const notes = await db.collection('sosAlerts/s2/notes').get();
  assert.equal(notes.docs[0].get('byName'), 'Rosa');
  await db.doc('sosAlerts/s2').update({ status: 'closed' });
  await fails(addCaseNoteFor(db, agent, { kind: 'sos', id: 's2', text: 'Otra nota tarde' }), 'failed-precondition');
});

test('expenses: valid ones are saved, removed only with a reason', async () => {
  const ok = { category: 'cloud', concept: 'Firebase de septiembre', amount: 18.4, date: '2026-09-15' };
  await fails(addExpenseFor(db, owner, { ...ok, category: 'casino' }), 'invalid-argument');
  await fails(addExpenseFor(db, owner, { ...ok, amount: -5 }), 'invalid-argument');
  await fails(addExpenseFor(db, owner, { ...ok, date: '2099-01-01' }), 'invalid-argument');
  const { id } = await addExpenseFor(db, owner, ok);
  assert.equal((await db.doc(`expenses/${id}`).get()).get('amount'), 18.4);
  await fails(deleteExpenseFor(db, owner, { id }), 'invalid-argument');
  await deleteExpenseFor(db, owner, { id, reason: 'Lo registré dos veces' });
  assert.equal((await db.doc(`expenses/${id}`).get()).exists, false);
  const history = await db.collection('audit').where('action', '==', 'delete_expense').get();
  assert.equal(history.docs[0].get('before').concept, 'Firebase de septiembre');
});

test('the launch month: dates in order, at most 3 months, can be turned off (RN-28)', async () => {
  const update = (launch: unknown) =>
    updatePricingFor(db, owner, { pricing: defaultPricing, launch, reason: 'Lanzamiento en Huamanga' });
  await fails(update({ start: '2026-10-31', end: '2026-10-01' }), 'invalid-argument');
  await fails(update({ start: '2026-10-01', end: '2027-03-01' }), 'invalid-argument');
  await update({ start: '2026-10-01', end: '2026-10-31' });
  const config = await db.doc('config/pricing').get();
  // The end day counts whole, in Peru time.
  assert.equal(config.get('launchEnd').toDate().toISOString(), '2026-11-01T04:59:59.000Z');
  await update(null);
  assert.equal((await db.doc('config/pricing').get()).get('launchStart'), null);
});

test('second factor: scan once, then each code marks only its own session', async () => {
  const start = await mfaStartFor(db, agent, 'rosa@motoya.pe');
  assert.equal(start.enrolled, false);
  // Asking again (a reload) keeps the QR that was already scanned.
  const again = await mfaStartFor(db, agent, 'rosa@motoya.pe');
  assert.equal((again as { secret: string }).secret, (start as { secret: string }).secret);
  const secret = fromBase32((start as { secret: string }).secret);
  const t = Date.UTC(2026, 8, 29, 15, 0, 0);
  // A wrong code does not enroll.
  await fails(mfaVerifyFor(db, agent, 5000, { code: '000000' }, t), 'permission-denied');
  await mfaVerifyFor(db, agent, 5000, { code: codeAt(secret, stepAt(t)) }, t);
  assert.equal((await mfaStartFor(db, agent, 'rosa@motoya.pe')).enrolled, true);
  const rosa = await db.doc('staff/rosa').get();
  assert.equal(rosa.get('mfaEnrolled'), true);
  assert.equal(rosa.get('mfaAuthTime'), 5000);
  // The same code cannot be used twice, and saying so is not a failure.
  await assert.rejects(checkCode(db, agent, codeAt(secret, stepAt(t)), t), /ya se usó/);
  // The next one works: sensitive actions ask for it again.
  await checkCode(db, agent, codeAt(secret, stepAt(t) + 1), t + 30_000);
  await fails(stepUp(db, agent, ''), 'failed-precondition');
});

test('5 wrong codes lock the account 15 minutes and alert the owner', async () => {
  const start = await mfaStartFor(db, admin, 'admin@motoya.pe');
  const secret = fromBase32((start as { secret: string }).secret);
  const t = Date.UTC(2026, 8, 29, 16, 0, 0);
  for (let i = 1; i < maxFailures; i++) {
    await assert.rejects(checkCode(db, admin, '000000', t), /Te quedan/);
  }
  await assert.rejects(checkCode(db, admin, '000000', t), /bloqueada 15 min/);
  // Even the right code waits for the lock to end.
  await assert.rejects(checkCode(db, admin, codeAt(secret, stepAt(t)), t + 60_000), /bloqueada/);
  await checkCode(db, admin, codeAt(secret, stepAt(t + 16 * 60_000)), t + 16 * 60_000);
  const alerts = await db.collection('alerts').where('kind', '==', 'mfa_locked').get();
  assert.equal(alerts.docs[0].get('staffName'), 'Jorge');
});

test('a new computer and a sign-in at 2 a. m. reach the owner', async () => {
  const start = await mfaStartFor(db, owner, 'dueno@motoya.pe');
  const secret = fromBase32((start as { secret: string }).secret);
  const day = Date.UTC(2026, 8, 29, 15, 0, 0); // 10 a. m. in Lima
  await mfaVerifyFor(db, owner, 1, { code: codeAt(secret, stepAt(day)), device: 'laptop' }, day);
  const night = Date.UTC(2026, 8, 30, 7, 0, 0); // 2 a. m. in Lima
  await mfaVerifyFor(db, owner, 2, { code: codeAt(secret, stepAt(night)), device: 'otra-pc' }, night);
  const kinds = (await db.collection('alerts').get()).docs.map((d) => d.get('kind')).sort();
  assert.deepEqual(kinds, ['new_device', 'off_hours']);
});
