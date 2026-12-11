// Two or more people pressing the same button at the same moment (the
// owner, 30 Sep 2026): every step runs in a transaction that checks the
// state and changes it at once, so exactly one wins and nothing is done
// twice. Runs against the emulators: `npm run test:rules`.
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';

import { changePhotoPath, requestDriverChangeFor, reviewDriverChangeFor } from '../../driver_changes.js';
import { defaultPricing } from '../../pricing.js';
import { reviewTopUpFor } from '../../review.js';
import {
  acceptRideOfferFor,
  cancelTripFor,
  commissionFor,
  createRideRequestFor,
  finishTripFor,
  markArrivedFor,
  recommendedFare,
  reviewTripFor,
  sendRideOfferFor,
  startTripFor,
} from '../../trips.js';
import { requestTopUpFor, topUpScreenshotPath } from '../../wallet.js';

const app = initializeApp(
  { projectId: 'demo-motoya', storageBucket: 'demo-motoya.appspot.com' },
  'concurrency-test',
);
const db = getFirestore(app);
const bucket = getStorage(app).bucket();

const plaza = { lat: -13.1588, lng: -74.2243, name: 'Plaza Mayor', detail: '' };
const terminal = { lat: -13.1497, lng: -74.2135, name: 'Terminal', detail: '' };
const nearPlaza = { lat: -13.1589, lng: -74.2244 };
const morning = Date.UTC(2026, 9, 5, 15, 0, 0);
const km = 2.1;
const drivers = ['luis', 'carlos', 'maria', 'jose', 'rosa'];
const rosa = { uid: 'rosa', name: 'Rosa', role: 'agent' as const };
const beto = { uid: 'beto', name: 'Beto', role: 'admin' as const };

beforeEach(async () => {
  for (const name of [
    'users', 'drivers', 'requests', 'trips', 'walletMoves', 'sanctions', 'config', 'reviews', 'topUps', 'topUpCodes',
    'plates', 'audit',
  ]) {
    const docs = await db.collection(name).listDocuments();
    await Promise.all(docs.map((d) => db.recursiveDelete(d)));
  }
  await bucket.deleteFiles({ prefix: 'topUps/' }).catch(() => undefined);
  await bucket.deleteFiles({ prefix: 'drivers/' }).catch(() => undefined);
  for (const uid of ['ana', 'bea']) await db.doc(`users/${uid}`).set({ name: uid, status: 'active' });
  for (const [i, uid] of drivers.entries()) {
    await db.doc(`drivers/${uid}`).set({
      name: `${uid} Quispe`, status: 'approved', balance: 10, plate: `552${i}-4C`, brand: 'Honda', model: 'CB190R',
      color: 'Rojo', helmet: true, rating: 4.7, trips: 18, rank: 'Bronce',
    });
  }
});

/** Everyone presses at once; the answers in the same order. */
const together = <T>(...calls: (() => Promise<T>)[]) => Promise.allSettled(calls.map((call) => call()));

function wins<T>(results: PromiseSettledResult<T>[]) {
  return results.filter((r) => r.status === 'fulfilled') as PromiseFulfilledResult<T>[];
}

function losers<T>(results: PromiseSettledResult<T>[]) {
  return results.filter((r) => r.status === 'rejected') as PromiseRejectedResult[];
}

async function request(passenger = 'ana') {
  const offer = recommendedFare(km, morning, defaultPricing);
  return createRideRequestFor(db, passenger, { pickup: plaza, destination: terminal, km, offer, payment: 'cash' }, morning);
}

const offer = (driver: string, requestId: string) =>
  sendRideOfferFor(db, driver, { requestId, position: nearPlaza, etaMinutes: 4 }, morning);

test('five drivers answer the same request at once: every answer is kept', async () => {
  const { requestId } = await request();
  const results = await together(...drivers.map((d) => () => offer(d, requestId)));
  assert.equal(wins(results).length, 5);
  const offers = await db.collection(`requests/${requestId}/offers`).get();
  assert.deepEqual(offers.docs.map((d) => d.id).sort(), [...drivers].sort());
});

test('the passenger taps two drivers at once: one trip, one driver busy', async () => {
  const { requestId } = await request();
  await offer('luis', requestId);
  await offer('carlos', requestId);
  const results = await together(
    () => acceptRideOfferFor(db, 'ana', { requestId, driverId: 'luis' }, morning),
    () => acceptRideOfferFor(db, 'ana', { requestId, driverId: 'carlos' }, morning),
  );
  assert.equal(wins(results).length, 1);
  assert.equal(losers(results).length, 1);
  assert.equal((await db.collection('trips').get()).size, 1);
  const trip = (await db.collection('trips').get()).docs[0];
  const winner = trip.get('driverId') as string;
  const loser = winner === 'luis' ? 'carlos' : 'luis';
  assert.equal((await db.doc(`requests/${requestId}`).get()).get('driverId'), winner);
  assert.equal((await db.doc(`drivers/${winner}`).get()).get('activeTripId'), trip.id);
  // The other driver stays free for other passengers.
  assert.equal((await db.doc(`drivers/${loser}`).get()).get('activeTripId'), undefined);
  assert.equal((await db.doc('users/ana').get()).get('activeTripId'), trip.id);
});

test('two passengers take the same driver at once: one gets him, the other keeps searching', async () => {
  const first = await request('ana');
  const second = await request('bea');
  await offer('luis', first.requestId);
  await offer('luis', second.requestId);
  const results = await together(
    () => acceptRideOfferFor(db, 'ana', { requestId: first.requestId, driverId: 'luis' }, morning),
    () => acceptRideOfferFor(db, 'bea', { requestId: second.requestId, driverId: 'luis' }, morning),
  );
  assert.equal(wins(results).length, 1);
  const [lost] = losers(results);
  assert.equal(lost.reason.message, 'Ese conductor ya tomó otro viaje');
  assert.equal((await db.collection('trips').get()).size, 1);
  // The one who lost can still choose another driver.
  const loserRequest = results[0].status === 'rejected' ? first.requestId : second.requestId;
  const loserPassenger = results[0].status === 'rejected' ? 'ana' : 'bea';
  assert.equal((await db.doc(`requests/${loserRequest}`).get()).get('status'), 'searching');
  await offer('carlos', loserRequest);
  await acceptRideOfferFor(db, loserPassenger, { requestId: loserRequest, driverId: 'carlos' }, morning);
  assert.equal((await db.collection('trips').get()).size, 2);
});

test('a double tap on "Buscar moto" opens one request', async () => {
  const results = await together(() => request(), () => request(), () => request());
  assert.equal(wins(results).length, 1);
  assert.equal((await db.collection('requests').get()).size, 1);
  for (const r of losers(results)) assert.equal(r.reason.message, 'Ya estás buscando una moto');
});

test('a double tap on "Aceptar" opens one trip', async () => {
  const { requestId } = await request();
  await offer('luis', requestId);
  const accept = () => acceptRideOfferFor(db, 'ana', { requestId, driverId: 'luis' }, morning);
  const results = await together(accept, accept);
  assert.equal(wins(results).length, 1);
  assert.equal((await db.collection('trips').get()).size, 1);
});

/** A trip with Luis at the pickup, started with the PIN. */
async function startedTrip() {
  const { requestId } = await request();
  await offer('luis', requestId);
  const { tripId } = await acceptRideOfferFor(db, 'ana', { requestId, driverId: 'luis' }, morning);
  await markArrivedFor(db, 'luis', { tripId, position: nearPlaza }, morning);
  const pin = (await db.doc(`trips/${tripId}/private/pin`).get()).get('pin') as string;
  await startTripFor(db, 'luis', { tripId, pin, position: nearPlaza }, morning);
  return tripId;
}

test('"Terminar viaje" pressed twice at once charges the commission once', async () => {
  const tripId = await startedTrip();
  const finish = () => finishTripFor(db, 'luis', { tripId, position: terminal }, morning + 600_000);
  const results = await together(finish, finish, finish);
  assert.equal(wins(results).length, 1);
  const luis = await db.doc('drivers/luis').get();
  assert.equal(luis.get('balance'), Math.round((10 - commissionFor(km, defaultPricing)) * 100) / 100);
  assert.equal(luis.get('trips'), 19);
  const moves = await db.collection('walletMoves').where('driverId', '==', 'luis').get();
  assert.equal(moves.size, 1);
});

test('both rate twice at once: each rating counts once', async () => {
  const tripId = await startedTrip();
  await finishTripFor(db, 'luis', { tripId, position: terminal }, morning + 600_000);
  const results = await together(
    () => reviewTripFor(db, 'ana', { tripId, stars: 5 }, morning),
    () => reviewTripFor(db, 'ana', { tripId, stars: 5 }, morning),
    () => reviewTripFor(db, 'luis', { tripId, stars: 4 }, morning),
    () => reviewTripFor(db, 'luis', { tripId, stars: 4 }, morning),
  );
  assert.equal(wins(results).length, 2);
  assert.equal((await db.doc('drivers/luis').get()).get('ratingCount'), 1);
  assert.equal((await db.doc('users/ana').get()).get('ratingCount'), 1);
});

test('passenger and driver cancel at once: one cancellation, both free again', async () => {
  const { requestId } = await request();
  await offer('luis', requestId);
  const { tripId } = await acceptRideOfferFor(db, 'ana', { requestId, driverId: 'luis' }, morning);
  const results = await together(
    () => cancelTripFor(db, 'ana', { tripId }, morning),
    () => cancelTripFor(db, 'luis', { tripId, reason: 'Se me bajó la llanta' }, morning),
  );
  assert.equal(wins(results).length, 1);
  const trip = await db.doc(`trips/${tripId}`).get();
  assert.equal(trip.get('status'), 'cancelled');
  assert.equal((await db.doc('drivers/luis').get()).get('activeTripId'), undefined);
  assert.equal((await db.doc('users/ana').get()).get('activeTripId'), undefined);
  // Before "Llegué" nobody gets a warning.
  assert.equal((await db.collection('sanctions').get()).size, 0);
});

test('"Llegué" and the passenger cancelling at the same moment end in one clear state', async () => {
  const { requestId } = await request();
  await offer('luis', requestId);
  const { tripId } = await acceptRideOfferFor(db, 'ana', { requestId, driverId: 'luis' }, morning);
  const [arrived, cancelled] = await together<unknown>(
    () => markArrivedFor(db, 'luis', { tripId, position: nearPlaza }, morning),
    () => cancelTripFor(db, 'ana', { tripId }, morning),
  );
  assert.equal(cancelled.status, 'fulfilled');
  const trip = await db.doc(`trips/${tripId}`).get();
  assert.equal(trip.get('status'), 'cancelled');
  assert.equal((await db.doc('drivers/luis').get()).get('activeTripId'), undefined);
  // A warning only if the driver had really arrived first (RN-34).
  const warnings = (await db.collection('sanctions').get()).size;
  assert.equal(warnings, arrived.status === 'fulfilled' ? 1 : 0);
});

test('two agents confirm the same top-up at once: the money goes in once', async () => {
  await bucket.file(topUpScreenshotPath('luis', 'pay00001')).save(Buffer.from('foto'), { contentType: 'image/jpeg' });
  const { topUpId } = await requestTopUpFor(db, bucket, 'luis', {
    amount: 20, method: 'yape', operationCode: '84920135', requestId: 'pay00001',
  });
  const results = await together(
    () => reviewTopUpFor(db, rosa, { topUpId, decision: 'confirm' }),
    () => reviewTopUpFor(db, beto, { topUpId, decision: 'confirm' }),
    () => reviewTopUpFor(db, beto, { topUpId, decision: 'reject', reason: 'No llegó el dinero' }),
  );
  assert.equal(wins(results).length, 1);
  const status = (await db.doc(`topUps/${topUpId}`).get()).get('status');
  const balance = (await db.doc('drivers/luis').get()).get('balance');
  assert.equal(balance, status === 'confirmed' ? 30 : 10);
  const moves = await db.collection('walletMoves').where('driverId', '==', 'luis').get();
  assert.equal(moves.size, status === 'confirmed' ? 1 : 0);
});

test('the same operation number sent twice at once is taken once (RN-47)', async () => {
  for (const id of ['pay00001', 'pay00002']) {
    await bucket.file(topUpScreenshotPath('luis', id)).save(Buffer.from('foto'), { contentType: 'image/jpeg' });
  }
  const results = await together(
    () => requestTopUpFor(db, bucket, 'luis', { amount: 20, method: 'yape', operationCode: '84920135', requestId: 'pay00001' }),
    () => requestTopUpFor(db, bucket, 'luis', { amount: 20, method: 'yape', operationCode: '84920135', requestId: 'pay00002' }),
  );
  assert.equal(wins(results).length, 1);
  assert.equal((await db.collection('topUps').get()).size, 1);
});

test('a change of data sent twice, and decided by two agents at once, happens once', async () => {
  for (const id of ['soat0001', 'soat0002']) {
    await bucket.file(changePhotoPath('luis', id, 'soat')).save(Buffer.from('foto'), { contentType: 'image/jpeg' });
  }
  const send = (requestId: string) =>
    requestDriverChangeFor(db, bucket, 'luis', { kind: 'soat', requestId, soatExpires: '2027-09-01' }, morning);
  const sent = await together(() => send('soat0001'), () => send('soat0002'));
  assert.equal(wins(sent).length, 1);
  const decided = await together(
    () => reviewDriverChangeFor(db, rosa, { driverId: 'luis', decision: 'approve' }, morning),
    () => reviewDriverChangeFor(db, beto, { driverId: 'luis', decision: 'reject', reason: 'La foto está borrosa' }, morning),
  );
  assert.equal(wins(decided).length, 1);
  const history = await db.collection('audit').where('targetId', '==', 'luis').get();
  assert.equal(history.size, 1);
});
