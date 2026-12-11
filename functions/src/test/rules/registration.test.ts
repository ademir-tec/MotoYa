// Runs against the Firestore and Storage emulators: `npm run test:rules`.
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';

import { changePhotoPath, requestDriverChangeFor, reviewDriverChangeFor } from '../../driver_changes.js';
import { photoPath, requiredDocs, resubmitDriverDocumentsFor, submitDriverApplicationFor } from '../../registration.js';
import { reviewDriverFor } from '../../review.js';

const app = initializeApp({ projectId: 'demo-motoya', storageBucket: 'demo-motoya.appspot.com' }, 'registration-test');
const db = getFirestore(app);
const bucket = getStorage(app).bucket();

const now = Date.UTC(2026, 9, 5, 15, 0, 0);
const form = {
  fullName: 'Luis Alberto Gómez Quispe',
  dni: '45678912',
  brand: 'Honda',
  model: 'CB190R',
  color: 'Rojo',
  plate: '5520-4c',
  year: 2022,
  passengerHelmet: true,
  ownsMotorbike: true,
  licenseIsB2b: true,
  acceptedTerms: true,
  licenseExpires: '2028-06-30',
  soatExpires: '2027-01-15',
  termsVersion: '2026-09-29',
};

async function upload(uid: string, docs: readonly string[] = requiredDocs) {
  await Promise.all(
    docs.map((doc) => bucket.file(photoPath(uid, doc)).save(Buffer.from('foto'), { contentType: 'image/jpeg' })),
  );
}

async function clear() {
  for (const name of ['drivers', 'users', 'plates', 'dnis', 'blacklist', 'audit']) {
    const docs = await db.collection(name).listDocuments();
    await Promise.all(docs.map((d) => db.recursiveDelete(d)));
  }
  await bucket.deleteFiles({ prefix: 'drivers/' }).catch(() => undefined);
}

beforeEach(async () => {
  await clear();
  await db.doc('users/luis').set({ name: 'Luis', status: 'active', phoneMasked: '966 *** 340' });
});

const fails = (promise: Promise<unknown>, code: string) => assert.rejects(promise, { code });
const send = (uid: string, data: Record<string, unknown> = form, at = now) =>
  submitDriverApplicationFor(db, bucket, uid, '+51966221340', data, at);

test('a complete registration goes to review, with the DNI kept apart', async () => {
  await upload('luis', [...requiredDocs, 'paymentQr']);
  assert.deepEqual(await send('luis'), { status: 'in_review' });
  const driver = await db.doc('drivers/luis').get();
  assert.equal(driver.get('status'), 'in_review');
  assert.equal(driver.get('plate'), '5520-4C');
  assert.equal(driver.get('name'), 'Luis Alberto Gómez Quispe');
  assert.equal(driver.get('dniLast3'), '912');
  assert.equal(driver.get('phoneMasked'), '966 *** 340');
  assert.equal(driver.get('dni'), undefined);
  assert.equal(driver.get('docs').paymentQr, 'drivers/luis/paymentQr.jpg');
  assert.equal(driver.get('docs').background, undefined);
  assert.equal((await db.doc('drivers/luis/private/identity').get()).get('dni'), '45678912');
  assert.equal((await db.doc('plates/55204C').get()).get('uid'), 'luis');
  assert.equal(driver.get('driverTermsVersion'), '2026-09-29');
  // Once sent, it waits for support.
  await fails(send('luis'), 'failed-precondition');
});

test('the server checks the form again', async () => {
  await upload('luis');
  await fails(send('luis', { ...form, dni: '1234' }), 'invalid-argument');
  await fails(send('luis', { ...form, fullName: 'Luis' }), 'invalid-argument');
  await fails(send('luis', { ...form, plate: '12' }), 'invalid-argument');
  await fails(send('luis', { ...form, ownsMotorbike: false }), 'failed-precondition');
  await fails(send('luis', { ...form, licenseIsB2b: false }), 'failed-precondition');
  await fails(send('luis', { ...form, acceptedTerms: false }), 'failed-precondition');
  // RN-21: an expired SOAT.
  await fails(send('luis', { ...form, soatExpires: '2026-10-01' }), 'failed-precondition');
});

test('every required photo must be uploaded', async () => {
  await upload('luis', requiredDocs.filter((d) => d !== 'soat'));
  await assert.rejects(send('luis'), { code: 'failed-precondition', message: /soat/ });
});

test('a plate and a DNI belong to one driver; the blacklist stops them', async () => {
  await upload('luis');
  await send('luis');
  await upload('otro');
  await fails(send('otro', { ...form, dni: '11112222' }), 'already-exists');
  await fails(send('otro', { ...form, plate: '9999-1A' }), 'already-exists');
  await db.doc('blacklist/dni_33334444').set({ reason: 'Robo', by: 'dueno' });
  await fails(send('otro', { ...form, dni: '33334444', plate: '9999-1A' }), 'permission-denied');
});

test('after an observation, only the observed photos go again', async () => {
  const agent = { uid: 'rosa', name: 'Rosa', role: 'agent' as const };
  await upload('luis');
  await send('luis');
  await fails(resubmitDriverDocumentsFor(db, bucket, 'luis'), 'failed-precondition');
  await reviewDriverFor(db, agent, { driverId: 'luis', decision: 'observe', observedDocs: ['soat'], reason: 'SOAT borroso' });
  // Not taken again yet: the old photo is older than the review.
  await assert.rejects(resubmitDriverDocumentsFor(db, bucket, 'luis'), { code: 'failed-precondition', message: /soat/ });
  await new Promise((r) => setTimeout(r, 1100));
  await upload('luis', ['soat']);
  assert.deepEqual(await resubmitDriverDocumentsFor(db, bucket, 'luis'), { status: 'in_review' });
  const driver = await db.doc('drivers/luis').get();
  assert.equal(driver.get('status'), 'in_review');
  assert.deepEqual(driver.get('observedDocs'), []);
});

test('observed documents go again; an approved driver cannot re-register', async () => {
  const agent = { uid: 'rosa', name: 'Rosa', role: 'agent' as const };
  await upload('luis');
  await send('luis');
  await reviewDriverFor(db, agent, { driverId: 'luis', decision: 'observe', observedDocs: ['soat'], reason: 'SOAT borroso' });
  // Corrected and sent again: back to review, the observations cleared.
  await send('luis', { ...form, soatExpires: '2027-02-01' }, now + 3_600_000);
  const again = await db.doc('drivers/luis').get();
  assert.equal(again.get('status'), 'in_review');
  assert.deepEqual(again.get('observedDocs'), []);
  assert.ok(again.get('resubmittedAt'));
  await reviewDriverFor(db, agent, { driverId: 'luis', decision: 'approve' });
  assert.equal((await db.doc('users/luis').get()).get('driverApproved'), true);
  await fails(send('luis'), 'already-exists');
});

async function uploadChange(uid: string, requestId: string, docs: readonly string[]) {
  await Promise.all(
    docs.map((doc) =>
      bucket.file(changePhotoPath(uid, requestId, doc)).save(Buffer.from('foto'), { contentType: 'image/jpeg' }),
    ),
  );
}

async function approvedDriver(uid = 'luis') {
  await upload(uid);
  await send(uid);
  await reviewDriverFor(db, { uid: 'rosa', name: 'Rosa', role: 'agent' }, { driverId: uid, decision: 'approve' });
}

const newMotorbike = {
  kind: 'motorbike',
  requestId: 'req0001',
  brand: 'Yamaha',
  model: 'FZ 2.0',
  color: 'Azul',
  year: 2024,
  plate: '7788-9b',
  ownsMotorbike: true,
  soatExpires: '2027-08-01',
};

test('a new motorbike waits for support; the approved one stays in use (RF-C25)', async () => {
  const agent = { uid: 'rosa', name: 'Rosa', role: 'agent' as const };
  await upload('luis');
  await send('luis');
  // Not approved yet: nothing to change.
  await fails(requestDriverChangeFor(db, bucket, 'luis', newMotorbike, now), 'failed-precondition');
  await reviewDriverFor(db, agent, { driverId: 'luis', decision: 'approve' });

  // The photos go first.
  await fails(requestDriverChangeFor(db, bucket, 'luis', newMotorbike, now), 'failed-precondition');
  await uploadChange('luis', 'req0001', ['motorbike', 'propertyCard', 'soat']);
  assert.deepEqual(await requestDriverChangeFor(db, bucket, 'luis', newMotorbike, now), { status: 'in_review' });
  let driver = await db.doc('drivers/luis').get();
  assert.equal(driver.get('plate'), '5520-4C');
  assert.equal(driver.get('pendingChange.status'), 'in_review');
  assert.equal(driver.get('pendingChange.fields.plate'), '7788-9B');
  assert.equal(driver.get('pendingChange.docs.soat'), 'drivers/luis/changes/req0001/soat.jpg');
  // One change at a time.
  await uploadChange('luis', 'req0002', ['soat']);
  await fails(
    requestDriverChangeFor(db, bucket, 'luis', { kind: 'soat', requestId: 'req0002', soatExpires: '2027-09-01' }, now),
    'failed-precondition',
  );

  await fails(reviewDriverChangeFor(db, agent, { driverId: 'luis', decision: 'reject' }), 'invalid-argument');
  assert.deepEqual(await reviewDriverChangeFor(db, agent, { driverId: 'luis', decision: 'approve' }, now), {
    status: 'approved',
  });
  driver = await db.doc('drivers/luis').get();
  assert.equal(driver.get('plate'), '7788-9B');
  assert.equal(driver.get('brand'), 'Yamaha');
  assert.equal(driver.get('year'), 2024);
  assert.equal(driver.get('docs').motorbike, 'drivers/luis/changes/req0001/motorbike.jpg');
  assert.equal(driver.get('docs').selfie, 'drivers/luis/selfie.jpg');
  assert.equal(driver.get('pendingChange.status'), 'approved');
  // The plate moves with the motorbike.
  assert.equal((await db.doc('plates/77889B').get()).get('uid'), 'luis');
  assert.equal((await db.doc('plates/55204C').get()).exists, false);
  await fails(reviewDriverChangeFor(db, agent, { driverId: 'luis', decision: 'approve' }, now), 'failed-precondition');
  const history = await db.collection('audit').where('action', '==', 'driver_change_approve').get();
  assert.equal(history.size, 1);
  assert.equal(history.docs[0].get('before').plate, '5520-4C');
});

test('a rejected change keeps the approved data and says why', async () => {
  const agent = { uid: 'rosa', name: 'Rosa', role: 'agent' as const };
  await approvedDriver();
  const before = (await db.doc('drivers/luis').get()).get('soatExpires');
  await uploadChange('luis', 'soat0001', ['soat']);
  await requestDriverChangeFor(db, bucket, 'luis', { kind: 'soat', requestId: 'soat0001', soatExpires: '2027-09-01' }, now);
  await reviewDriverChangeFor(db, agent, { driverId: 'luis', decision: 'reject', reason: 'La foto no es del SOAT' });
  const driver = await db.doc('drivers/luis').get();
  assert.equal(driver.get('pendingChange.status'), 'rejected');
  assert.equal(driver.get('pendingChange.reviewNote'), 'La foto no es del SOAT');
  assert.ok(driver.get('soatExpires').isEqual(before));
  // Sent again after a rejection.
  await uploadChange('luis', 'soat0002', ['soat']);
  assert.deepEqual(
    await requestDriverChangeFor(db, bucket, 'luis', { kind: 'soat', requestId: 'soat0002', soatExpires: '2027-09-01' }, now),
    { status: 'in_review' },
  );
});

test('changes are checked like the registration', async () => {
  await approvedDriver();
  // Saying what the data already says is refused; no photo for the helmet.
  await fails(
    requestDriverChangeFor(db, bucket, 'luis', { kind: 'helmet', requestId: 'helm0001', helmet: true }, now),
    'invalid-argument',
  );
  assert.deepEqual(
    await requestDriverChangeFor(db, bucket, 'luis', { kind: 'helmet', requestId: 'helm0001', helmet: false }, now),
    { status: 'in_review' },
  );
  await db.doc('drivers/luis').update({ pendingChange: null });
  await uploadChange('luis', 'lic00001', ['license']);
  await fails(
    requestDriverChangeFor(db, bucket, 'luis', { kind: 'license', requestId: 'lic00001', licenseExpires: '2029-01-01' }, now),
    'failed-precondition',
  );
  await fails(
    requestDriverChangeFor(
      db,
      bucket,
      'luis',
      { kind: 'license', requestId: 'lic00001', licenseIsB2b: true, licenseExpires: '2020-01-01' },
      now,
    ),
    'failed-precondition',
  );
  await fails(requestDriverChangeFor(db, bucket, 'luis', { kind: 'name', requestId: 'lic00001' }, now), 'invalid-argument');
  await fails(requestDriverChangeFor(db, bucket, 'luis', { ...newMotorbike, plate: '12' }, now), 'invalid-argument');
  await fails(requestDriverChangeFor(db, bucket, 'luis', { ...newMotorbike, requestId: '../x' }, now), 'invalid-argument');
});

test('the plate of another driver, or a blacklisted one, is refused', async () => {
  await approvedDriver();
  await db.doc('plates/77889B').set({ uid: 'otro' });
  await uploadChange('luis', 'req0001', ['motorbike', 'propertyCard', 'soat']);
  await fails(requestDriverChangeFor(db, bucket, 'luis', newMotorbike, now), 'already-exists');
  await db.doc('plates/77889B').delete();
  await db.doc('blacklist/plate_77889B').set({ reason: 'Robada', by: 'dueno' });
  await fails(requestDriverChangeFor(db, bucket, 'luis', newMotorbike, now), 'permission-denied');
});
