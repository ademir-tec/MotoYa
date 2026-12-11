// Runs against the Firestore and Storage emulators: `npm run test:rules`.
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';

import { reviewTopUpFor } from '../../review.js';
import { requestTopUpFor, topUpScreenshotPath } from '../../wallet.js';

const app = initializeApp({ projectId: 'demo-motoya', storageBucket: 'demo-motoya.appspot.com' }, 'wallet-test');
const db = getFirestore(app);
const bucket = getStorage(app).bucket();

const rosa = { uid: 'rosa', name: 'Rosa', role: 'agent' as const };
const fails = (promise: Promise<unknown>, code: string) => assert.rejects(promise, { code });

async function screenshot(uid: string, requestId: string) {
  await bucket.file(topUpScreenshotPath(uid, requestId)).save(Buffer.from('foto'), { contentType: 'image/jpeg' });
}

beforeEach(async () => {
  for (const name of ['drivers', 'topUps', 'topUpCodes', 'walletMoves', 'audit']) {
    const docs = await db.collection(name).listDocuments();
    await Promise.all(docs.map((d) => db.recursiveDelete(d)));
  }
  await bucket.deleteFiles({ prefix: 'topUps/' }).catch(() => undefined);
  await db.doc('drivers/luis').set({ name: 'Luis Gómez', status: 'approved', plate: '5520-4C', balance: 3 });
});

const topUp = { amount: 20, method: 'yape', operationCode: '84920135', requestId: 'pay00001' };

test('a top-up waits for support; confirmed, it adds to the balance (RF-C10)', async () => {
  // The screenshot first.
  await fails(requestTopUpFor(db, bucket, 'luis', topUp), 'failed-precondition');
  await screenshot('luis', 'pay00001');
  const { topUpId } = await requestTopUpFor(db, bucket, 'luis', topUp);
  const saved = await db.doc(`topUps/${topUpId}`).get();
  assert.equal(saved.get('status'), 'pending');
  assert.equal(saved.get('driverName'), 'Luis Gómez');
  assert.equal(saved.get('plate'), '5520-4C');
  assert.equal(saved.get('screenshotPath'), 'topUps/luis/pay00001.jpg');
  // Nothing moves until support confirms.
  assert.equal((await db.doc('drivers/luis').get()).get('balance'), 3);
  await reviewTopUpFor(db, rosa, { topUpId, decision: 'confirm' });
  assert.equal((await db.doc('drivers/luis').get()).get('balance'), 23);
});

test('the server checks the amount, the method and the operation number', async () => {
  await screenshot('luis', 'pay00001');
  await fails(requestTopUpFor(db, bucket, 'luis', { ...topUp, amount: 5 }), 'invalid-argument');
  await fails(requestTopUpFor(db, bucket, 'luis', { ...topUp, amount: 900 }), 'invalid-argument');
  await fails(requestTopUpFor(db, bucket, 'luis', { ...topUp, amount: 10.005 }), 'invalid-argument');
  await fails(requestTopUpFor(db, bucket, 'luis', { ...topUp, method: 'tarjeta' }), 'invalid-argument');
  await fails(requestTopUpFor(db, bucket, 'luis', { ...topUp, operationCode: '12' }), 'invalid-argument');
  await fails(requestTopUpFor(db, bucket, 'luis', { ...topUp, requestId: '../x' }), 'invalid-argument');
  await db.doc('drivers/luis').update({ status: 'suspended' });
  await fails(requestTopUpFor(db, bucket, 'luis', topUp), 'permission-denied');
});

test('an operation number is used once; a rejected one can go again (RN-47)', async () => {
  await screenshot('luis', 'pay00001');
  const { topUpId } = await requestTopUpFor(db, bucket, 'luis', topUp);
  await screenshot('luis', 'pay00002');
  await fails(requestTopUpFor(db, bucket, 'luis', { ...topUp, requestId: 'pay00002' }), 'already-exists');
  // The same number by Plin is another payment.
  await requestTopUpFor(db, bucket, 'luis', { ...topUp, method: 'plin', requestId: 'pay00002' });
  // Rejected (wrong amount): the number is free again.
  await reviewTopUpFor(db, rosa, { topUpId, decision: 'reject', reason: 'El monto no coincide' });
  await screenshot('luis', 'pay00003');
  await requestTopUpFor(db, bucket, 'luis', { ...topUp, amount: 15, requestId: 'pay00003' });
});

test('at most three top-ups wait at once', async () => {
  for (const [i, code] of ['111111', '222222', '333333', '444444'].entries()) {
    await screenshot('luis', `pay0000${i}`);
    const send = requestTopUpFor(db, bucket, 'luis', { ...topUp, operationCode: code, requestId: `pay0000${i}` });
    if (i < 3) await send;
    else await fails(send, 'failed-precondition');
  }
});
