// Runs against the Firestore, Auth and Storage emulators: `npm run test:rules`.
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';

import { saveProfileFor } from '../../profile_store.js';
import {
  deleteAccountFor,
  feedbackPerDay,
  markSuggestionReadFor,
  phoneKey,
  sendFeedbackFor,
} from '../../self_service.js';

const app = initializeApp({ projectId: 'demo-motoya', storageBucket: 'demo-motoya.appspot.com' }, 'self-service-test');
const db = getFirestore(app);
const auth = getAuth(app);
const bucket = getStorage(app).bucket();
const phone = '+51900000201';

async function clear() {
  for (const name of ['users', 'usernames', 'drivers', 'plates', 'dnis', 'presence', 'trips', 'requests',
    'deletedAccounts', 'suspendedPhones', 'suggestions', 'complaints', 'audit']) {
    const docs = await db.collection(name).listDocuments();
    await Promise.all(docs.map((d) => db.recursiveDelete(d)));
  }
  await bucket.deleteFiles({ prefix: 'drivers/' }).catch(() => undefined);
  await auth.deleteUser('sara').catch(() => undefined);
}

beforeEach(async () => {
  await clear();
  await auth.createUser({ uid: 'sara', phoneNumber: phone });
  await saveProfileFor(db, 'sara', phone, { name: 'Sara', username: 'sara_q', avatarId: 'llama' });
});

const fails = (promise: Promise<unknown>, code: string) => assert.rejects(promise, { code });
const remove = () => deleteAccountFor(db, auth, bucket, 'sara', phone);

test('deleting the account erases the profile, the alias and the sign-in', async () => {
  await db.doc('trips/t1').set({ passengerId: 'sara', status: 'finished' });
  assert.deepEqual(await remove(), { deleted: true });
  assert.equal((await db.doc('users/sara').get()).exists, false);
  assert.equal((await db.doc('users/sara/private/contact').get()).exists, false);
  assert.equal((await db.doc('usernames/sara_q').get()).exists, false);
  await assert.rejects(auth.getUser('sara'));
  // Trips stay for safety, as the privacy policy says.
  assert.equal((await db.doc('trips/t1').get()).exists, true);
  const tombstone = await db.doc('deletedAccounts/sara').get();
  assert.equal(tombstone.get('suspended'), false);
  assert.equal(tombstone.get('name'), undefined);
});

test('a driver loses the registration, the photos and the plate claim', async () => {
  await db.doc('drivers/sara').set({ name: 'Sara', status: 'approved', plate: '1234-5A', balance: 3 });
  await db.doc('drivers/sara/private/identity').set({ dni: '44445555' });
  await db.doc('plates/12345A').set({ uid: 'sara' });
  await db.doc('dnis/44445555').set({ uid: 'sara' });
  await db.doc('presence/sara').set({ lat: 1, lng: 2 });
  await bucket.file('drivers/sara/selfie.jpg').save(Buffer.from('x'), { contentType: 'image/jpeg' });
  await remove();
  for (const path of ['drivers/sara', 'drivers/sara/private/identity', 'plates/12345A', 'dnis/44445555', 'presence/sara']) {
    assert.equal((await db.doc(path).get()).exists, false, path);
  }
  assert.equal((await bucket.file('drivers/sara/selfie.jpg').exists())[0], false);
});

test('not in the middle of a trip', async () => {
  await db.doc('users/sara').update({ activeTripId: 't9' });
  await fails(remove(), 'failed-precondition');
  assert.equal((await db.doc('users/sara').get()).exists, true);
});

test('a suspended account stays suspended if it comes back (RN-72)', async () => {
  await db.doc('users/sara').update({ status: 'suspended', permanent: false, suspensionReason: '3 advertencias' });
  await remove();
  assert.equal((await db.doc(`suspendedPhones/${phoneKey(phone)}`).get()).exists, true);
  // Same phone, new account.
  await auth.createUser({ uid: 'sara', phoneNumber: phone });
  await saveProfileFor(db, 'sara', phone, { name: 'Sara', username: 'sara_nueva', avatarId: 'llama' });
  assert.equal((await db.doc('users/sara').get()).get('status'), 'suspended');
  // Someone else's phone starts active.
  await saveProfileFor(db, 'otro', '+51900000299', { name: 'Otro', username: 'otro_x', avatarId: 'llama' });
  assert.equal((await db.doc('users/otro').get()).get('status'), 'active');
});

test('suggestions reach the inbox and problems open a case, within a daily limit', async () => {
  await sendFeedbackFor(db, 'sara', { kind: 'suggestion', topic: 'Precios', text: 'Podrían bajar la tarifa de noche', app: 'passenger' });
  await sendFeedbackFor(db, 'sara', { kind: 'problem', topic: 'Objeto olvidado', text: 'Dejé mi mochila en la moto' });
  const suggestion = (await db.collection('suggestions').get()).docs[0];
  assert.equal(suggestion.get('status'), 'new');
  assert.equal(suggestion.get('authorName'), 'Sara');
  assert.equal(suggestion.get('category'), 'Precios');
  const problem = (await db.collection('complaints').get()).docs[0];
  assert.equal(problem.get('status'), 'open');
  assert.equal(problem.get('category'), 'Objeto olvidado');

  await fails(sendFeedbackFor(db, 'sara', { kind: 'suggestion', topic: 'Precios', text: 'corto' }), 'invalid-argument');
  await fails(sendFeedbackFor(db, 'sara', { kind: 'suggestion', topic: 'Política', text: 'Un tema que no existe' }), 'invalid-argument');
  for (let i = 1; i < feedbackPerDay; i++) {
    await sendFeedbackFor(db, 'sara', { kind: 'suggestion', topic: 'App', text: `Sugerencia número ${i}` });
  }
  await fails(sendFeedbackFor(db, 'sara', { kind: 'suggestion', topic: 'App', text: 'Una más de la cuenta' }), 'resource-exhausted');
});

test('an administrator marks a suggestion read, and it stays in the history', async () => {
  const jorge = { uid: 'jorge', name: 'Jorge', role: 'admin' as const };
  await sendFeedbackFor(db, 'sara', { kind: 'suggestion', topic: 'App', text: 'Un modo oscuro para la noche' });
  const id = (await db.collection('suggestions').get()).docs[0].id;
  assert.deepEqual(await markSuggestionReadFor(db, jorge, { id }), { status: 'read' });
  const read = await db.doc(`suggestions/${id}`).get();
  assert.equal(read.get('status'), 'read');
  assert.equal(read.get('readByName'), 'Jorge');
  assert.equal(read.get('reply'), undefined);
  const history = await db.collection('audit').where('targetId', '==', id).get();
  assert.equal(history.docs[0].get('action'), 'suggestion_read');
  await fails(markSuggestionReadFor(db, jorge, { id: 'no-existe' }), 'not-found');
});
