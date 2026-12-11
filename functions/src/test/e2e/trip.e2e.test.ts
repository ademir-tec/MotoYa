// A whole trip the way the phones make it: the client SDK, the callable
// functions by name and the security rules, all on the local emulators.
// `npm run test:e2e`. It checks the contract the app's Firebase services
// rely on (function names, data shapes, what each side may read).
import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

import { initializeApp as adminApp } from 'firebase-admin/app';
import { getAuth as adminAuth } from 'firebase-admin/auth';
import { getFirestore as adminDb } from 'firebase-admin/firestore';
import { deleteApp, initializeApp, type FirebaseApp } from 'firebase/app';
import { connectAuthEmulator, getAuth, signInWithCustomToken } from 'firebase/auth';
import {
  addDoc,
  collection,
  connectFirestoreEmulator,
  doc,
  getDoc,
  getDocs,
  getFirestore,
  query,
  serverTimestamp,
  setDoc,
  where,
} from 'firebase/firestore';
import { connectFunctionsEmulator, getFunctions, httpsCallable } from 'firebase/functions';

import { defaultPricing } from '../../pricing.js';
import { commissionFor } from '../../trips.js';

const projectId = 'demo-motoya';
if (process.env.GCLOUD_PROJECT !== projectId || !process.env.FIRESTORE_EMULATOR_HOST
  || !process.env.FIREBASE_AUTH_EMULATOR_HOST) {
  throw new Error('E2E requires isolated demo-motoya emulators');
}
const admin = adminApp({ projectId }, 'e2e-admin');
const db = adminDb(admin);

const plaza = { lat: -13.1588, lng: -74.2243, name: 'Plaza Mayor', detail: '' };
const terminal = { lat: -13.1497, lng: -74.2135, name: 'Terminal', detail: '' };
const nearPlaza = { lat: -13.1589, lng: -74.2244 };

const phones: FirebaseApp[] = [];

/** A phone signed in as [uid], with the emulators wired. */
async function phone(uid: string, phoneNumber: string) {
  await adminAuth(admin).deleteUser(uid).catch(() => undefined);
  await adminAuth(admin).createUser({ uid, phoneNumber });
  const app = initializeApp({ projectId, apiKey: 'fake-api-key' }, `phone-${uid}`);
  phones.push(app);
  const auth = getAuth(app);
  connectAuthEmulator(auth, `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST ?? '127.0.0.1:9099'}`, { disableWarnings: true });
  const store = getFirestore(app);
  connectFirestoreEmulator(store, '127.0.0.1', Number((process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080').split(':').pop()));
  const functions = getFunctions(app, 'southamerica-west1');
  connectFunctionsEmulator(functions, '127.0.0.1', Number(process.env.MOTOYA_FUNCTIONS_EMULATOR_PORT ?? 5001));
  await signInWithCustomToken(auth, await adminAuth(admin).createCustomToken(uid));
  const call = async <T = Record<string, unknown>>(name: string, data: unknown) =>
    (await httpsCallable(functions, name)(data)).data as T;
  return { store, call };
}

let ana: Awaited<ReturnType<typeof phone>>;
let luis: Awaited<ReturnType<typeof phone>>;

before(async () => {
  for (const name of ['users', 'drivers', 'requests', 'trips', 'walletMoves', 'config', 'sosAlerts', 'reviews', 'pushTokens']) {
    const docs = await db.collection(name).listDocuments();
    await Promise.all(docs.map((d) => db.recursiveDelete(d)));
  }
  await db.doc('users/e2e_ana').set({ name: 'Ana Quispe', status: 'active' });
  await db.doc('drivers/e2e_luis').set({
    name: 'Luis Gómez', status: 'approved', balance: 10, plate: '5520-4C', brand: 'Honda', model: 'CB190R',
    color: 'Rojo', rating: 4.7, trips: 18, rank: 'Bronce',
  });
  ana = await phone('e2e_ana', '+51900000101');
  luis = await phone('e2e_luis', '+51900000102');
});

after(async () => {
  await Promise.all(phones.map((p) => deleteApp(p)));
});

test('a trip from request to rating, as the two apps make it', async () => {
  // Passenger: registerForPush, so "Luis llegó" and "¡Llegaste!" reach the
  // phone with the app closed. Nobody reads the token from outside.
  await ana.call('registerPushToken', { token: 'e2e-token-0123456789-abcdef' });
  assert.equal((await db.doc('pushTokens/e2e_ana').get()).get('token'), 'e2e-token-0123456789-abcdef');
  await assert.rejects(getDoc(doc(ana.store, 'pushTokens/e2e_ana')));
  await assert.rejects(ana.call('registerPushToken', { token: 'short' }));

  // Use the current public contract: quote first, then consume its ID.
  const quote = await ana.call<{ quoteId: string; recommended: number }>('createRideQuote', {
    pickup: plaza, destination: terminal,
  });
  const offer = quote.recommended;
  const { requestId } = await ana.call<{ requestId: string }>('createRideRequest', {
    quoteId: quote.quoteId, offer, payment: 'yape',
    pickupName: plaza.name, destinationName: terminal.name,
  });

  // Driver: FirebaseDriverRequestService.goOnline reads what is searching.
  const open = await getDocs(query(collection(luis.store, 'requests'), where('status', '==', 'searching')));
  assert.deepEqual(open.docs.map((d) => d.id), [requestId]);
  const seen = open.docs[0].data();
  assert.equal(seen.pickup.name, 'Plaza Mayor');
  assert.equal(seen.payment, 'yape');

  // Driver answers with a counter-offer; passenger reads the offers.
  await luis.call('sendRideOffer', { requestId, position: nearPlaza, etaMinutes: 3, kind: 'counter', price: offer + 0.5 });
  const offers = await getDocs(collection(ana.store, `requests/${requestId}/offers`));
  assert.equal(offers.size, 1);
  const answer = offers.docs[0].data();
  assert.equal(answer.price, offer + 0.5);
  assert.equal(answer.rank, 'Bronce');
  assert.equal(answer.moto, 'Honda CB190R Rojo');
  // The passenger sees only the driver's first name (the owner, 30 Sep 2026).
  assert.equal(answer.driverName, 'Luis');

  // Passenger accepts and reads the PIN; the driver cannot.
  const { tripId } = await ana.call<{ tripId: string }>('acceptRideOffer', { requestId, driverId: 'e2e_luis' });
  const pin = (await getDoc(doc(ana.store, `trips/${tripId}/private/pin`))).data()?.pin as string;
  assert.match(pin, /^\d{4}$/);
  await assert.rejects(getDoc(doc(luis.store, `trips/${tripId}/private/pin`)));

  // Driver learns it won, and which trip (FirebaseDriverRequestService.answer).
  const won = (await getDoc(doc(luis.store, `requests/${requestId}`))).data();
  assert.equal(won?.status, 'matched');
  assert.equal(won?.tripId, tripId);

  // Live position and chat, the only things the phones write.
  await setDoc(doc(luis.store, `trips/${tripId}/live/driver`), { ...nearPlaza, heading: 90, at: serverTimestamp() });
  assert.equal((await getDoc(doc(ana.store, `trips/${tripId}/live/driver`))).data()?.heading, 90);
  await addDoc(collection(ana.store, `trips/${tripId}/messages`), {
    authorId: 'e2e_ana', role: 'passenger', text: 'Ya salgo', automatic: false, at: serverTimestamp(),
  });

  // Driver: Llegué, a wrong PIN, the right one, the end.
  await luis.call('markArrived', { tripId, position: nearPlaza });
  const wrong = pin === '0000' ? '1111' : '0000';
  assert.deepEqual(await luis.call('startTrip', { tripId, pin: wrong, position: nearPlaza }), { result: 'wrong', triesLeft: 2 });
  const started = await luis.call<{ result: string }>('startTrip', { tripId, pin, position: nearPlaza });
  assert.equal(started.result, 'started');
  const closing = await luis.call<Record<string, number>>('finishTrip', { tripId, position: terminal });
  assert.equal(closing.total, offer + 0.5);
  assert.equal(closing.commission, commissionFor(2.1, defaultPricing));

  // Both read the trip; the chat has the passenger's message and "Ya llegué".
  const trip = (await getDoc(doc(ana.store, `trips/${tripId}`))).data();
  assert.equal(trip?.status, 'finished');
  // The trip keeps the full name, for support.
  assert.equal(trip?.driverName, 'Luis Gómez');
  const chat = await getDocs(collection(luis.store, `trips/${tripId}/messages`));
  assert.deepEqual(chat.docs.map((d) => d.data().text).sort(), ['Ya llegué', 'Ya salgo']);

  // Ratings (RF-P17, RF-C21): the passenger's ready-made messages only.
  await ana.call('reviewTrip', { tripId, stars: 5, comment: 'Muy amable. Escrito a mano' });
  await luis.call('reviewTrip', { tripId, stars: 4 });
  assert.equal((await db.doc(`reviews/${tripId}_passenger`).get()).get('comment'), 'Muy amable');
  assert.equal((await db.doc('drivers/e2e_luis').get()).get('rating'), 5);
  assert.equal((await db.doc('drivers/e2e_luis').get()).get('balance'), 10 - commissionFor(2.1, defaultPricing));
});

test('Yape by Mercado Pago says so while it is not set up', async () => {
  await assert.rejects(
    luis.call('topUpWithYape', { amount: 20, token: 'tok_yape_123456789', requestId: 'req-00000001' }),
    (e: { code: string; message: string }) =>
      e.code === 'functions/failed-precondition' && e.message.includes('todavía no está activa'),
  );
});

test('the server refuses in words the apps can show', async () => {
  const quote = await ana.call<{ quoteId: string }>('createRideQuote', {
    pickup: plaza, destination: terminal,
  });
  await assert.rejects(
    ana.call('createRideRequest', { quoteId: quote.quoteId, offer: 1, payment: 'cash' }),
    (e: { code: string; message: string }) => e.code === 'functions/invalid-argument' && e.message.startsWith('Elige entre'),
  );
});
