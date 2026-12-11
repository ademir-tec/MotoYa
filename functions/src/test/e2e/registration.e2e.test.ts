// A driver's registration the way the app sends it: photos through the
// Storage rules with the client SDK, then the callable function; support
// approves it and the driver sees it. `npm run test:e2e`.
import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

import { initializeApp as adminApp } from 'firebase-admin/app';
import { getAuth as adminAuth } from 'firebase-admin/auth';
import { getFirestore as adminDb } from 'firebase-admin/firestore';
import { getStorage as adminStorage } from 'firebase-admin/storage';
import { deleteApp, initializeApp, type FirebaseApp } from 'firebase/app';
import { connectAuthEmulator, getAuth, signInWithCustomToken } from 'firebase/auth';
import { connectFirestoreEmulator, doc, getDoc, getFirestore } from 'firebase/firestore';
import { connectFunctionsEmulator, getFunctions, httpsCallable } from 'firebase/functions';
import { connectStorageEmulator, getBytes, getStorage, ref, uploadBytes } from 'firebase/storage';

import { requiredDocs } from '../../registration.js';
import { reviewDriverFor } from '../../review.js';

const projectId = 'demo-motoya';
if (process.env.GCLOUD_PROJECT !== projectId || !process.env.FIRESTORE_EMULATOR_HOST
  || !process.env.FIREBASE_AUTH_EMULATOR_HOST || !process.env.FIREBASE_STORAGE_EMULATOR_HOST) {
  throw new Error('Registration E2E requires isolated demo-motoya emulators');
}
const storageBucket = 'demo-motoya.appspot.com';
const admin = adminApp({ projectId, storageBucket }, 'e2e-registration-admin');
const db = adminDb(admin);
let phone: FirebaseApp;

before(async () => {
  for (const name of ['drivers', 'plates', 'dnis']) {
    const docs = await db.collection(name).listDocuments();
    await Promise.all(docs.map((d) => db.recursiveDelete(d)));
  }
  await adminStorage(admin).bucket().deleteFiles({ prefix: 'drivers/' }).catch(() => undefined);
  await adminAuth(admin).deleteUser('e2e_raul').catch(() => undefined);
  await adminAuth(admin).createUser({ uid: 'e2e_raul', phoneNumber: '+51900000103' });
  await db.doc('users/e2e_raul').set({ name: 'Raúl', status: 'active', phoneMasked: '900 *** 103' });
  phone = initializeApp({ projectId, apiKey: 'fake-api-key', storageBucket }, 'phone-raul');
  const auth = getAuth(phone);
  connectAuthEmulator(auth, `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST ?? '127.0.0.1:9099'}`, { disableWarnings: true });
  connectFirestoreEmulator(getFirestore(phone), '127.0.0.1', Number((process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080').split(':').pop()));
  connectFunctionsEmulator(getFunctions(phone, 'southamerica-west1'), '127.0.0.1', Number(process.env.MOTOYA_FUNCTIONS_EMULATOR_PORT ?? 5001));
  connectStorageEmulator(getStorage(phone), '127.0.0.1', Number((process.env.FIREBASE_STORAGE_EMULATOR_HOST ?? '127.0.0.1:9199').split(':').pop()));
  await signInWithCustomToken(auth, await adminAuth(admin).createCustomToken('e2e_raul'));
});

after(() => deleteApp(phone));

test('a driver registers from the phone and support approves it', async () => {
  const storage = getStorage(phone);
  const jpeg = new Uint8Array([0xff, 0xd8, 0xff, 0xd9]);
  // FirebaseDriverRegistrationService: the photos first, into its folder.
  for (const docName of requiredDocs) {
    await uploadBytes(ref(storage, `drivers/e2e_raul/${docName}.jpg`), jpeg, { contentType: 'image/jpeg' });
  }
  // Not into someone else's folder, not a non-image, and nobody reads them.
  await assert.rejects(uploadBytes(ref(storage, 'drivers/otro/selfie.jpg'), jpeg, { contentType: 'image/jpeg' }));
  await assert.rejects(uploadBytes(ref(storage, 'drivers/e2e_raul/x.pdf'), jpeg, { contentType: 'application/pdf' }));
  await assert.rejects(getBytes(ref(storage, 'drivers/e2e_raul/selfie.jpg')));

  const send = httpsCallable(getFunctions(phone, 'southamerica-west1'), 'submitDriverApplication');
  const future = new Date(Date.now() + 400 * 86_400_000).toISOString().slice(0, 10);
  const result = await send({
    fullName: 'Raúl Condori Ayala', dni: '41234567', brand: 'Bajaj', model: 'Boxer 150', color: 'Verde',
    plate: '3309-8f', year: 2021, passengerHelmet: true, ownsMotorbike: true, licenseIsB2b: true,
    acceptedTerms: true, licenseExpires: future, soatExpires: future,
  });
  assert.deepEqual(result.data, { status: 'in_review' });

  // The driver follows the review in drivers/{uid}; the DNI stays apart.
  const store = getFirestore(phone);
  const mine = (await getDoc(doc(store, 'drivers/e2e_raul'))).data();
  assert.equal(mine?.status, 'in_review');
  assert.equal(mine?.plate, '3309-8F');
  await assert.rejects(getDoc(doc(store, 'drivers/e2e_raul/private/identity')));

  await reviewDriverFor(db, { uid: 'rosa', name: 'Rosa', role: 'agent' }, { driverId: 'e2e_raul', decision: 'approve' });
  assert.equal((await getDoc(doc(store, 'drivers/e2e_raul'))).data()?.status, 'approved');
  assert.equal((await getDoc(doc(store, 'users/e2e_raul'))).data()?.driverApproved, true);
});
