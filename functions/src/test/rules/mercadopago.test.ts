// Runs against the Firestore emulator: `npm run test:rules`. Mercado Pago
// is simulated with its own test phones: 111111111 is approved, the others
// refused (developers docs, Yape in Checkout API).
import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { beforeEach, test } from 'node:test';

import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

import {
  handleMercadoPagoNotice,
  settleYapePayment,
  topUpWithYapeFor,
  validMercadoPagoSignature,
  yapeTriesPerHour,
  type MercadoPagoClient,
  type MpPayment,
} from '../../mercadopago.js';

const app = initializeApp({ projectId: 'demo-motoya' }, 'mercadopago-test');
const db = getFirestore(app);
const fails = (promise: Promise<unknown>, code: string) => assert.rejects(promise, { code });
const now = Date.UTC(2026, 9, 5, 15, 0, 0);

/** Mercado Pago as its sandbox answers: the token says who pays. */
class FakeMercadoPago implements MercadoPagoClient {
  payments = new Map<string, MpPayment>();
  byKey = new Map<string, MpPayment>();
  charged = 0;
  /** What the next payment answers, as the test phones do. */
  next: { status: string; detail?: string } = { status: 'approved', detail: 'accredited' };

  async createYapePayment(p: {
    token: string;
    amount: number;
    idempotencyKey: string;
    externalReference: string;
  }): Promise<MpPayment> {
    // The same idempotency key is the same payment, as in Mercado Pago.
    const known = this.byKey.get(p.idempotencyKey);
    if (known) return known;
    this.charged++;
    const payment: MpPayment = {
      id: 1000 + this.charged,
      status: this.next.status,
      status_detail: this.next.detail,
      transaction_amount: p.amount,
      currency_id: 'PEN',
      payment_method_id: 'yape',
      external_reference: p.externalReference,
    };
    this.payments.set(String(payment.id), payment);
    this.byKey.set(p.idempotencyKey, payment);
    return payment;
  }

  async getPayment(id: string): Promise<MpPayment> {
    const payment = this.payments.get(id);
    if (!payment) throw new Error('not found');
    return payment;
  }
}

beforeEach(async () => {
  for (const name of ['drivers', 'topUps', 'walletMoves']) {
    const docs = await db.collection(name).listDocuments();
    await Promise.all(docs.map((d) => db.recursiveDelete(d)));
  }
  await db.doc('drivers/luis').set({ name: 'Luis Gómez', status: 'approved', plate: '5520-4C', balance: 3 });
});

const pay = (mp: MercadoPagoClient | null, data: Record<string, unknown> = {}) =>
  topUpWithYapeFor(db, mp, 'luis', { amount: 20, token: 'tok_yape_123456789', requestId: 'req-00000001', ...data }, now);

test('an approved Yape payment credits the balance at once, and once', async () => {
  const mp = new FakeMercadoPago();
  assert.deepEqual(await pay(mp), { status: 'approved', amount: 20, balance: 23 });
  const topUp = await db.doc('topUps/mp_1001').get();
  assert.equal(topUp.get('status'), 'confirmed');
  assert.equal(topUp.get('via'), 'mercadopago');
  assert.equal(topUp.get('driverName'), 'Luis Gómez');
  // A double tap (same request) is the same payment: nothing twice.
  assert.deepEqual(await pay(mp), { status: 'approved', amount: 20, balance: 23 });
  assert.equal(mp.charged, 1);
  const moves = await db.collection('walletMoves').where('driverId', '==', 'luis').get();
  assert.equal(moves.size, 1);
  assert.equal(moves.docs[0].get('amount'), 20);
});

test('a refused payment says why and changes nothing', async () => {
  const mp = new FakeMercadoPago();
  mp.next = { status: 'rejected', detail: 'cc_rejected_bad_filled_security_code' };
  const result = await pay(mp);
  assert.equal(result.status, 'rejected');
  assert.match((result as { message: string }).message, /código de aprobación/);
  assert.equal((await db.doc('drivers/luis').get()).get('balance'), 3);
  assert.equal((await db.collection('topUps').get()).size, 0);
});

test('a payment still in process is credited by the notice later', async () => {
  const mp = new FakeMercadoPago();
  mp.next = { status: 'in_process', detail: 'pending_contingency' };
  assert.deepEqual(await pay(mp), { status: 'pending' });
  assert.equal((await db.doc('drivers/luis').get()).get('balance'), 3);
  // Mercado Pago approves it and sends its signed notice.
  mp.payments.get('1001')!.status = 'approved';
  const secret = 'webhook-secret';
  const ts = '1742505638683';
  const signature = `ts=${ts},v1=${createHmac('sha256', secret).update(`id:1001;request-id:abc;ts:${ts};`).digest('hex')}`;
  const notice = { signature, requestId: 'abc', dataId: '1001', type: 'payment' };
  assert.equal(await handleMercadoPagoNotice(db, mp, secret, notice, now), 200);
  assert.equal((await db.doc('drivers/luis').get()).get('balance'), 23);
  // The same notice again (Mercado Pago retries): once.
  assert.equal(await handleMercadoPagoNotice(db, mp, secret, notice, now), 200);
  assert.equal((await db.doc('drivers/luis').get()).get('balance'), 23);
  // A forged notice is refused.
  assert.equal(await handleMercadoPagoNotice(db, mp, secret, { ...notice, signature: `ts=${ts},v1=00` }, now), 401);
});

test('the answer to the app and the notice at the same moment credit once', async () => {
  const payment: MpPayment = {
    id: 777, status: 'approved', transaction_amount: 50, currency_id: 'PEN', payment_method_id: 'yape',
    external_reference: 'topup:luis',
  };
  const results = await Promise.all([settleYapePayment(db, payment, now), settleYapePayment(db, payment, now)]);
  assert.equal(results.filter((r) => r?.alreadyCredited === false).length, 1);
  assert.equal((await db.doc('drivers/luis').get()).get('balance'), 53);
});

test('only MotoYa top-ups by Yape, in soles and approved, are credited', async () => {
  const base: MpPayment = {
    id: 5, status: 'approved', transaction_amount: 20, currency_id: 'PEN', payment_method_id: 'yape',
    external_reference: 'topup:luis',
  };
  assert.equal(await settleYapePayment(db, { ...base, external_reference: 'otra-cosa' }, now), null);
  assert.equal(await settleYapePayment(db, { ...base, payment_method_id: 'visa' }, now), null);
  assert.equal(await settleYapePayment(db, { ...base, currency_id: 'USD' }, now), null);
  assert.equal(await settleYapePayment(db, { ...base, status: 'rejected' }, now), null);
  assert.equal(await settleYapePayment(db, { ...base, external_reference: 'topup:nadie' }, now), null);
  assert.equal((await db.doc('drivers/luis').get()).get('balance'), 3);
});

test('the server checks the amount, the token and the driver', async () => {
  const mp = new FakeMercadoPago();
  await fails(pay(null), 'failed-precondition');
  await fails(pay(mp, { amount: 5 }), 'invalid-argument');
  await fails(pay(mp, { amount: 600 }), 'invalid-argument');
  await fails(pay(mp, { amount: 10.001 }), 'invalid-argument');
  await fails(pay(mp, { token: 'x' }), 'invalid-argument');
  await fails(pay(mp, { requestId: '../x' }), 'invalid-argument');
  await db.doc('drivers/luis').update({ status: 'suspended' });
  await fails(pay(mp), 'permission-denied');
  assert.equal(mp.charged, 0);
});

test('a few tries per hour, then wait', async () => {
  const mp = new FakeMercadoPago();
  mp.next = { status: 'rejected', detail: 'cc_rejected_other_reason' };
  for (let i = 0; i < yapeTriesPerHour; i++) await pay(mp, { requestId: `req-0000000${i}` });
  await fails(pay(mp, { requestId: 'req-99999999' }), 'resource-exhausted');
  // An hour later it works again.
  await topUpWithYapeFor(db, mp, 'luis', { amount: 20, token: 'tok_yape_123456789', requestId: 'req-88888888' }, now + 3_700_000);
});

test('Mercado Pago signatures: HMAC-SHA256 of the manifest', () => {
  const secret = 's3cret';
  const v1 = createHmac('sha256', secret).update('id:abc123;request-id:r1;ts:10;').digest('hex');
  // An alphanumeric id is signed in lowercase.
  assert.equal(validMercadoPagoSignature(secret, `ts=10,v1=${v1}`, 'r1', 'ABC123'), true);
  assert.equal(validMercadoPagoSignature(secret, `ts=11,v1=${v1}`, 'r1', 'abc123'), false);
  assert.equal(validMercadoPagoSignature('otro', `ts=10,v1=${v1}`, 'r1', 'abc123'), false);
  assert.equal(validMercadoPagoSignature(secret, undefined, 'r1', 'abc123'), false);
  assert.equal(validMercadoPagoSignature('', `ts=10,v1=${v1}`, 'r1', 'abc123'), false);
});
