// Runs against the local emulators: `npm run test:rules`.
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, test } from 'node:test';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  type RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { collection, deleteDoc, doc, getDoc, getDocs, query, serverTimestamp, setDoc, updateDoc, where } from 'firebase/firestore';
import { ref as dbRef, get as dbGet, set as dbSet } from 'firebase/database';
import { getBytes, ref as fileRef, uploadString } from 'firebase/storage';

let env: RulesTestEnvironment;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-motoya',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8') },
    database: { rules: readFileSync('../database.rules.json', 'utf8') },
    storage: { rules: readFileSync('../storage.rules', 'utf8') },
  });
});

after(() => env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users/ana'), { name: 'Ana', username: 'ana_q', status: 'active' });
    await setDoc(doc(db, 'users/ana/private/contact'), { phone: '+51900000001' });
    await setDoc(doc(db, 'usernames/ana_q'), { uid: 'ana' });
    await setDoc(doc(db, 'drivers/luis'), { name: 'Luis', status: 'in_review', balance: 20 });
    await setDoc(doc(db, 'topUps/t1'), { driverId: 'luis', amount: 20, status: 'pending' });
    await setDoc(doc(db, 'walletMoves/m1'), { driverId: 'luis', type: 'topup', amount: 20 });
    await setDoc(doc(db, 'audit/a1'), { actorRole: 'agent', action: 'driver_approve' });
    await setDoc(doc(db, 'audit/a2'), { actorRole: 'admin', action: 'adjust_balance' });
    await setDoc(doc(db, 'config/pricing'), { pricePerKm: 2.14 });
    for (const [uid, role, active] of [
      ['rosa', 'agent', true],
      ['jorge', 'admin', true],
      ['dueno', 'owner', true],
      ['carla', 'accountant', true],
      ['ex', 'agent', false],
    ] as const) {
      // mfaAuthTime: the sign-in that passed the authenticator code.
      await setDoc(doc(db, `staff/${uid}`), { role, active, name: uid, mfaAuthTime: 1000 });
    }
  });
});

const ana = () => env.authenticatedContext('ana', { phone_number: '+51900000001' });
const luis = () => env.authenticatedContext('luis', { phone_number: '+51900000002' });
const staff = (uid: string, role: string, authTime = 1000) =>
  env.authenticatedContext(uid, { role, email: `${uid}@motoya.pe`, auth_time: authTime });
const agent = () => staff('rosa', 'agent').firestore();
const admin = () => staff('jorge', 'admin').firestore();
const owner = () => staff('dueno', 'owner').firestore();
const accountant = () => staff('carla', 'accountant').firestore();

test('a person reads only their own profile and phone', async () => {
  await assertSucceeds(getDoc(doc(ana().firestore(), 'users/ana')));
  await assertSucceeds(getDoc(doc(ana().firestore(), 'users/ana/private/contact')));
  await assertFails(getDoc(doc(luis().firestore(), 'users/ana')));
  await assertFails(getDoc(doc(luis().firestore(), 'users/ana/private/contact')));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'users/ana')));
  await assertFails(getDocs(collection(ana().firestore(), 'users')));
});

test('the phone never writes a profile, not even its own', async () => {
  const db = ana().firestore();
  await assertFails(updateDoc(doc(db, 'users/ana'), { status: 'active', name: 'Otra' }));
  await assertFails(setDoc(doc(db, 'users/luis'), { name: 'Luis' }));
});

test('nobody lists or claims aliases from the phone or the panel', async () => {
  await assertFails(getDoc(doc(luis().firestore(), 'usernames/ana_q')));
  await assertFails(setDoc(doc(luis().firestore(), 'usernames/luis_g'), { uid: 'luis' }));
  await assertFails(getDoc(doc(owner(), 'usernames/ana_q')));
});

test('a driver reads their own registration, top-ups and moves only', async () => {
  const db = luis().firestore();
  await assertSucceeds(getDoc(doc(db, 'drivers/luis')));
  await assertSucceeds(getDoc(doc(db, 'topUps/t1')));
  await assertSucceeds(getDocs(query(collection(db, 'walletMoves'), where('driverId', '==', 'luis'))));
  // Their own top-ups as a list (the balance history); nobody else's.
  await assertSucceeds(getDocs(query(collection(db, 'topUps'), where('driverId', '==', 'luis'))));
  await assertFails(getDocs(query(collection(db, 'topUps'), where('driverId', '==', 'ana'))));
  await assertFails(setDoc(doc(db, 'topUps/t9'), { driverId: 'luis', amount: 500, status: 'confirmed' }));
  await assertFails(getDoc(doc(db, 'topUpCodes/yape_84920135')));
  await assertFails(updateDoc(doc(db, 'drivers/luis'), { balance: 999 }));
  await assertFails(setDoc(doc(db, 'walletMoves/m2'), { driverId: 'luis', amount: 999 }));
  await assertFails(getDoc(doc(ana().firestore(), 'drivers/luis')));
  await assertFails(getDocs(collection(ana().firestore(), 'topUps')));
});

test('an agent reads cases but not full phones, the team or the history', async () => {
  const db = agent();
  await assertSucceeds(getDocs(collection(db, 'users')));
  await assertSucceeds(getDocs(collection(db, 'drivers')));
  await assertSucceeds(getDocs(collection(db, 'topUps')));
  await assertSucceeds(getDocs(collection(db, 'sosAlerts')));
  await assertFails(getDoc(doc(db, 'users/ana/private/contact')));
  await assertFails(getDocs(collection(db, 'staff')));
  await assertFails(getDocs(collection(db, 'audit')));
  await assertSucceeds(getDoc(doc(db, 'staff/rosa')));
});

test('an administrator sees the team and only the agents history, never a phone directly', async () => {
  const db = admin();
  // Phones and DNIs only through revealPhone / revealDriverIdentity,
  // which record who looked (10.2).
  await assertFails(getDoc(doc(db, 'users/ana/private/contact')));
  await assertFails(getDoc(doc(owner(), 'users/ana/private/contact')));
  await assertFails(getDoc(doc(owner(), 'drivers/luis/private/identity')));
  await assertSucceeds(getDocs(collection(db, 'staff')));
  await assertSucceeds(getDocs(query(collection(db, 'audit'), where('actorRole', '==', 'agent'))));
  await assertFails(getDocs(collection(db, 'audit')));
});

test('the owner reads the whole history but nobody edits it', async () => {
  await assertSucceeds(getDocs(collection(owner(), 'audit')));
  await assertFails(updateDoc(doc(owner(), 'audit/a1'), { action: 'nada' }));
  await assertFails(setDoc(doc(owner(), 'audit/a3'), { action: 'falso' }));
});

test('the accountant sees money and expenses, not people', async () => {
  const db = accountant();
  await assertSucceeds(getDocs(collection(db, 'walletMoves')));
  await assertSucceeds(getDocs(collection(db, 'expenses')));
  await assertFails(getDocs(collection(agent(), 'expenses')));
  await assertFails(setDoc(doc(owner(), 'expenses/e1'), { amount: 1 }));
  await assertSucceeds(getDocs(collection(db, 'topUps')));
  await assertFails(getDocs(collection(db, 'users')));
  await assertFails(getDocs(collection(db, 'sosAlerts')));
});

test('another sign-in with the same password, without the code, reads nothing', async () => {
  // Same person, same role, but a session that did not pass the code.
  const intruder = staff('dueno', 'owner', 2000).firestore();
  await assertFails(getDocs(collection(intruder, 'audit')));
  await assertFails(getDocs(collection(intruder, 'users')));
  // It can still read its own record, to know it must type the code.
  await assertSucceeds(getDoc(doc(intruder, 'staff/dueno')));
  await assertFails(getDoc(doc(owner(), 'staffSecrets/dueno')));
});

test('a deactivated account loses access even with its token', async () => {
  const db = staff('ex', 'agent').firestore();
  await assertFails(getDocs(collection(db, 'users')));
  // A role typed into a phone account without a staff record does nothing.
  const fake = env.authenticatedContext('ana', { role: 'owner' }).firestore();
  await assertFails(getDocs(collection(fake, 'audit')));
});

test('fares are readable when signed in and written by nobody', async () => {
  await assertSucceeds(getDoc(doc(ana().firestore(), 'config/pricing')));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'config/pricing')));
  await assertFails(setDoc(doc(owner(), 'config/pricing'), { pricePerKm: 1 }));
});

test('Realtime Database stays closed until used', async () => {
  const rtdb = ana().database();
  await assertFails(dbSet(dbRef(rtdb, 'presence/ana'), { lat: -13.16 }));
  await assertFails(dbGet(dbRef(rtdb, 'presence')));
});

test('drivers upload photos only into their own folder, and read none', async () => {
  const mine = fileRef(luis().storage(), 'drivers/luis/selfie.jpg');
  await assertSucceeds(uploadString(mine, 'x', 'raw', { contentType: 'image/jpeg' }));
  await assertFails(getBytes(mine));
  await assertFails(
    uploadString(fileRef(luis().storage(), 'drivers/ana/selfie.jpg'), 'x', 'raw', { contentType: 'image/jpeg' }),
  );
  await assertFails(
    uploadString(fileRef(luis().storage(), 'drivers/luis/virus.exe'), 'x', 'raw', {
      contentType: 'application/octet-stream',
    }),
  );
  // RF-C10: the payment screenshot of a top-up, in the driver's folder.
  await assertSucceeds(
    uploadString(fileRef(luis().storage(), 'topUps/luis/pay00001.jpg'), 'x', 'raw', { contentType: 'image/jpeg' }),
  );
  await assertFails(
    uploadString(fileRef(luis().storage(), 'topUps/ana/pay00001.jpg'), 'x', 'raw', { contentType: 'image/jpeg' }),
  );
  // RF-C25: a change's photos go into a folder of their own.
  const change = fileRef(luis().storage(), 'drivers/luis/changes/req0001/soat.jpg');
  await assertSucceeds(uploadString(change, 'x', 'raw', { contentType: 'image/jpeg' }));
  await assertFails(getBytes(change));
  await assertFails(
    uploadString(fileRef(luis().storage(), 'drivers/ana/changes/req0001/soat.jpg'), 'x', 'raw', {
      contentType: 'image/jpeg',
    }),
  );
});

test('requests, offers, trips and the PIN: each person sees only their part', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'drivers/carlos'), { name: 'Carlos', status: 'approved', balance: 20 });
    await setDoc(doc(db, 'requests/r1'), { passengerId: 'ana', status: 'searching', offer: 5 });
    await setDoc(doc(db, 'requests/r2'), { passengerId: 'ana', status: 'matched', offer: 5 });
    await setDoc(doc(db, 'requests/r1/offers/carlos'), { driverId: 'carlos', price: 5 });
    await setDoc(doc(db, 'trips/t1'), { passengerId: 'ana', driverId: 'carlos', status: 'to_pickup' });
    await setDoc(doc(db, 'trips/t1/private/pin'), { pin: '0472' });
    await setDoc(doc(db, 'sanctions/s1'), { uid: 'ana', kind: 'warning' });
  });
  const carlos = env.authenticatedContext('carlos', { phone_number: '+51900000003' }).firestore();
  const bea = env.authenticatedContext('bea', { phone_number: '+51900000004' }).firestore();

  // The passenger follows their request; approved drivers see it only
  // while it is searching; a driver in review does not.
  await assertSucceeds(getDoc(doc(ana().firestore(), 'requests/r1')));
  await assertSucceeds(getDoc(doc(carlos, 'requests/r1')));
  await assertFails(getDoc(doc(carlos, 'requests/r2')));
  await assertFails(getDoc(doc(luis().firestore(), 'requests/r1')));
  await assertFails(getDoc(doc(bea, 'requests/r2')));

  await assertSucceeds(getDoc(doc(ana().firestore(), 'requests/r1/offers/carlos')));
  await assertSucceeds(getDoc(doc(carlos, 'requests/r1/offers/carlos')));
  await assertFails(getDoc(doc(bea, 'requests/r1/offers/carlos')));

  await assertSucceeds(getDoc(doc(ana().firestore(), 'trips/t1')));
  await assertSucceeds(getDoc(doc(carlos, 'trips/t1')));
  await assertSucceeds(getDoc(doc(agent(), 'trips/t1')));
  await assertFails(getDoc(doc(bea, 'trips/t1')));

  // RN-62: the PIN, only for the passenger. Not the driver, not the team.
  await assertSucceeds(getDoc(doc(ana().firestore(), 'trips/t1/private/pin')));
  await assertFails(getDoc(doc(carlos, 'trips/t1/private/pin')));
  await assertFails(getDoc(doc(owner(), 'trips/t1/private/pin')));

  // Each person sees their own warnings.
  await assertSucceeds(getDoc(doc(ana().firestore(), 'sanctions/s1')));
  await assertFails(getDoc(doc(bea, 'sanctions/s1')));

  // Nothing of a trip is written from a phone.
  await assertFails(setDoc(doc(ana().firestore(), 'requests/r9'), { passengerId: 'ana', status: 'searching', offer: 1 }));
  await assertFails(updateDoc(doc(carlos, 'trips/t1'), { status: 'finished' }));
  await assertFails(setDoc(doc(carlos, 'requests/r1/offers/carlos'), { price: 1 }));

  // The chosen driver reads the request it won; another driver does not.
  await env.withSecurityRulesDisabled(async (ctx) => {
    await updateDoc(doc(ctx.firestore(), 'requests/r2'), { driverId: 'carlos' });
  });
  await assertSucceeds(getDoc(doc(carlos, 'requests/r2')));
});

test("the chat and the live position: short, in one's own name, only in the trip", async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'trips/t1'), { passengerId: 'ana', driverId: 'carlos', status: 'to_pickup' });
    await setDoc(doc(db, 'trips/t2'), { passengerId: 'ana', driverId: 'carlos', status: 'finished' });
  });
  const carlos = env.authenticatedContext('carlos', { phone_number: '+51900000003' }).firestore();
  const bea = env.authenticatedContext('bea', { phone_number: '+51900000004' }).firestore();
  const message = (authorId: string, role: string, text = 'Ya salgo') =>
    ({ authorId, role, text, automatic: false, at: serverTimestamp() });

  await assertSucceeds(setDoc(doc(ana().firestore(), 'trips/t1/messages/m1'), message('ana', 'passenger')));
  await assertSucceeds(setDoc(doc(carlos, 'trips/t1/messages/m2'), message('carlos', 'driver')));
  await assertSucceeds(getDocs(collection(ana().firestore(), 'trips/t1/messages')));
  // Not in someone else's name, not another role, not too long, not outside.
  await assertFails(setDoc(doc(ana().firestore(), 'trips/t1/messages/m3'), message('carlos', 'driver')));
  await assertFails(setDoc(doc(ana().firestore(), 'trips/t1/messages/m4'), message('ana', 'driver')));
  await assertFails(setDoc(doc(ana().firestore(), 'trips/t1/messages/m5'), message('ana', 'passenger', 'x'.repeat(201))));
  await assertFails(setDoc(doc(bea, 'trips/t1/messages/m6'), message('bea', 'passenger')));
  await assertFails(getDocs(collection(bea, 'trips/t1/messages')));
  // A finished trip's chat is closed; nobody rewrites the past.
  await assertFails(setDoc(doc(ana().firestore(), 'trips/t2/messages/m7'), message('ana', 'passenger')));
  await assertFails(updateDoc(doc(ana().firestore(), 'trips/t1/messages/m1'), { text: 'otra cosa' }));

  const live = { lat: -13.1589, lng: -74.2244, heading: 90, at: serverTimestamp() };
  await assertSucceeds(setDoc(doc(carlos, 'trips/t1/live/driver'), live));
  await assertSucceeds(getDoc(doc(ana().firestore(), 'trips/t1/live/driver')));
  await assertFails(setDoc(doc(ana().firestore(), 'trips/t1/live/driver'), live));
  await assertFails(setDoc(doc(carlos, 'trips/t1/live/driver'), { ...live, price: 1 }));
  await assertFails(setDoc(doc(carlos, 'trips/t2/live/driver'), live));
  await assertFails(getDoc(doc(bea, 'trips/t1/live/driver')));

  // The streets of the leg: a flat list of numbers, not huge, not a price.
  const route = { points: [-13.1589, -74.2244, -13.1588, -74.2243], leg: 'to_pickup', at: serverTimestamp() };
  await assertSucceeds(setDoc(doc(carlos, 'trips/t1/live/route'), route));
  await assertSucceeds(getDoc(doc(ana().firestore(), 'trips/t1/live/route')));
  await assertFails(setDoc(doc(ana().firestore(), 'trips/t1/live/route'), route));
  await assertFails(setDoc(doc(carlos, 'trips/t1/live/route'), { ...route, leg: 'otra' }));
  await assertFails(setDoc(doc(carlos, 'trips/t1/live/route'), { ...route, points: new Array(802).fill(0) }));
  await assertFails(setDoc(doc(carlos, 'trips/t1/live/other'), route));
});

test('presence: approved drivers publish a rounded point; everyone signed in sees it', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'drivers/carlos'), { name: 'Carlos', status: 'approved', balance: 20 });
  });
  const carlos = env.authenticatedContext('carlos', { phone_number: '+51900000003' }).firestore();
  const point = { lat: -13.1590, lng: -74.2245, heading: 90, at: serverTimestamp() };
  await assertSucceeds(setDoc(doc(carlos, 'presence/carlos'), point));
  await assertSucceeds(getDocs(collection(ana().firestore(), 'presence')));
  await assertFails(getDocs(collection(env.unauthenticatedContext().firestore(), 'presence')));
  // Not for someone else, not with extra data, not while in review.
  await assertFails(setDoc(doc(carlos, 'presence/luis'), point));
  await assertFails(setDoc(doc(carlos, 'presence/carlos'), { ...point, name: 'Carlos' }));
  await assertFails(setDoc(doc(luis().firestore(), 'presence/luis'), point));
  await assertFails(deleteDoc(doc(ana().firestore(), 'presence/carlos')));
  await assertSucceeds(deleteDoc(doc(carlos, 'presence/carlos')));
});

test('reviews: support reads them; nobody writes them from outside', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'reviews/t1_passenger'), { authorId: 'ana', targetId: 'luis', stars: 5, hidden: false });
    await setDoc(doc(ctx.firestore(), 'pushTokens/ana'), { token: 'abc' });
  });
  await assertSucceeds(getDoc(doc(agent(), 'reviews/t1_passenger')));
  await assertFails(getDoc(doc(ana().firestore(), 'reviews/t1_passenger')));
  await assertFails(updateDoc(doc(agent(), 'reviews/t1_passenger'), { hidden: true }));
  await assertFails(setDoc(doc(ana().firestore(), 'reviews/t2_passenger'), { stars: 5 }));
  // The notice token: only the functions.
  await assertFails(getDoc(doc(ana().firestore(), 'pushTokens/ana')));
  await assertFails(setDoc(doc(ana().firestore(), 'pushTokens/ana'), { token: 'x' }));
  await assertFails(getDoc(doc(owner(), 'pushTokens/ana')));
});

test('suggestions: only administrators and the owner read them', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'suggestions/s1'), { uid: 'ana', text: 'Modo oscuro', status: 'new' });
  });
  await assertSucceeds(getDoc(doc(admin(), 'suggestions/s1')));
  await assertSucceeds(getDoc(doc(owner(), 'suggestions/s1')));
  await assertFails(getDoc(doc(agent(), 'suggestions/s1')));
  await assertFails(getDoc(doc(ana().firestore(), 'suggestions/s1')));
  await assertFails(updateDoc(doc(ana().firestore(), 'suggestions/s1'), { status: 'read' }));
});
