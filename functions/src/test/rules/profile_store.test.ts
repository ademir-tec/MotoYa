// Runs against the Firestore emulator: `npm run test:rules`.
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

import { checkUsernameFor, saveProfileFor } from '../../profile_store.js';

const db = getFirestore(initializeApp({ projectId: 'demo-motoya' }, 'profile-store-test'));

beforeEach(async () => {
  const docs = await Promise.all([
    db.collection('users').listDocuments(),
    db.collection('usernames').listDocuments(),
  ]);
  await Promise.all(docs.flat().map((d) => d.delete()));
});

const ana = { name: 'Ana', username: 'Ana_Q', avatarId: 'llama' };

test('saving reserves the alias and creates an active profile', async () => {
  assert.deepEqual(await saveProfileFor(db, 'ana', '+51900000001', ana), { saved: true });
  const user = (await db.doc('users/ana').get()).data();
  assert.equal(user?.username, 'Ana_Q');
  assert.equal(user?.usernameKey, 'ana_q');
  assert.equal(user?.status, 'active');
  assert.equal(user?.phone, undefined);
  assert.equal(user?.phoneMasked, '900 *** 001');
  assert.equal((await db.doc('users/ana/private/contact').get()).get('phone'), '+51900000001');
  assert.equal((await db.doc('usernames/ana_q').get()).get('uid'), 'ana');
});

test('an alias taken by someone else is refused, whatever the capitals', async () => {
  await saveProfileFor(db, 'ana', '+51900000001', ana);
  const luis = { name: 'Luis', username: 'ANA_q', avatarId: 'condor' };
  assert.deepEqual(await saveProfileFor(db, 'luis', '+51900000002', luis), { saved: false });
  assert.equal((await db.doc('users/luis').get()).exists, false);
  assert.deepEqual(await checkUsernameFor(db, 'luis', 'ana_q'), { available: false });
  assert.deepEqual(await checkUsernameFor(db, 'ana', 'ana_q'), { available: true });
});

test('two people asking for the same alias at once: only one gets it', async () => {
  const results = await Promise.all([
    saveProfileFor(db, 'ana', '+51900000001', { ...ana, username: 'rosa' }),
    saveProfileFor(db, 'luis', '+51900000002', { ...ana, name: 'Luis', username: 'Rosa' }),
  ]);
  assert.equal(results.filter((r) => r.saved).length, 1);
});

test('changing the alias frees the old one', async () => {
  await saveProfileFor(db, 'ana', '+51900000001', ana);
  await saveProfileFor(db, 'ana', '+51900000001', { ...ana, username: 'ana_quispe' });
  assert.equal((await db.doc('usernames/ana_q').get()).exists, false);
  assert.equal((await db.doc('usernames/ana_quispe').get()).get('uid'), 'ana');
  assert.deepEqual(await checkUsernameFor(db, 'luis', 'ana_q'), { available: true });
});

test('bad names, reserved aliases and photos instead of avatars are refused', async () => {
  const refused = (input: typeof ana) =>
    assert.rejects(saveProfileFor(db, 'ana', '+51900000001', input), { code: 'invalid-argument' });
  await refused({ ...ana, name: 'Ana 965479649' });
  await refused({ ...ana, username: 'soporte' });
  await refused({ ...ana, avatarId: 'https://foto.com/yo.jpg' });
});

test('a suspended account cannot change its profile (RN-72)', async () => {
  await saveProfileFor(db, 'ana', '+51900000001', ana);
  await db.doc('users/ana').update({ status: 'suspended' });
  await assert.rejects(
    saveProfileFor(db, 'ana', '+51900000001', { ...ana, username: 'nueva' }),
    { code: 'permission-denied' },
  );
});

test('the version of the terms accepted is kept, with the date', async () => {
  await saveProfileFor(db, 'ana', '+51900000001', { ...ana, termsVersion: '2026-09-29' });
  const user = await db.doc('users/ana').get();
  assert.equal(user.get('termsVersion'), '2026-09-29');
  assert.ok(user.get('termsAcceptedAt'));
  // Anything that is not a version date is ignored.
  await saveProfileFor(db, 'ana', '+51900000001', { ...ana, termsVersion: 'lo que sea' });
  assert.equal((await db.doc('users/ana').get()).get('termsVersion'), '2026-09-29');
});
