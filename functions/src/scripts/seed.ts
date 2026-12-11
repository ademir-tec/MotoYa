// Sample data for the LOCAL EMULATORS only, to try the panel without
// touching real people's data (section 11.5). Never run it against the
// real project: it refuses to unless the emulator hosts are set.
//
//   firebase emulators:start --project demo-motoya --only auth,firestore,functions,storage
//   npm run seed   (from functions/)
//
// Panel accounts it creates (test values, emulators only):
//   dueno@motoya.pe  / prueba-dueno-2026   Dueño
//   admin@motoya.pe  / prueba-admin-2026   Administrador
//   rosa@motoya.pe   / prueba-rosa-2026    Agente de soporte
//   carla@motoya.pe  / prueba-carla-2026   Contador
import { deflateSync, crc32 } from 'node:zlib';

import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { FieldValue, GeoPoint, Timestamp, getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';

import { defaultPricing } from '../pricing.js';
import { maskPhone } from '../profile_store.js';

if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST) {
  console.error('Solo para los emuladores: falta FIRESTORE_EMULATOR_HOST.');
  process.exit(1);
}

const projectId = 'demo-motoya';
const app = initializeApp({ projectId, storageBucket: `${projectId}.appspot.com` });
const db = getFirestore(app);
const auth = getAuth(app);
const bucket = getStorage(app).bucket();

const now = Date.now();
const minutesAgo = (m: number) => Timestamp.fromMillis(now - m * 60_000);
const daysAgo = (d: number, hour = 10) => {
  const date = new Date(now - d * 86_400_000);
  date.setHours(hour, (d * 17) % 60, 0, 0);
  return Timestamp.fromDate(date);
};

/** A plain PNG: a colored card with a darker band, standing in for a photo. */
function samplePhoto(r: number, g: number, b: number, width = 480, height = 300): Buffer {
  const raw = Buffer.alloc((width * 4 + 1) * height);
  for (let y = 0; y < height; y++) {
    const row = y * (width * 4 + 1);
    raw[row] = 0;
    for (let x = 0; x < width; x++) {
      const band = y < height * 0.22 || (x > width * 0.06 && x < width * 0.3 && y > height * 0.35 && y < height * 0.85);
      const shade = band ? 0.7 : 1;
      const i = row + 1 + x * 4;
      raw[i] = Math.round(r * shade);
      raw[i + 1] = Math.round(g * shade);
      raw[i + 2] = Math.round(b * shade);
      raw[i + 3] = 255;
    }
  }
  const chunk = (type: string, data: Buffer) => {
    const length = Buffer.alloc(4);
    length.writeUInt32BE(data.length);
    const body = Buffer.concat([Buffer.from(type), data]);
    const crc = Buffer.alloc(4);
    crc.writeUInt32BE(crc32(body) >>> 0);
    return Buffer.concat([length, body, crc]);
  };
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header[8] = 8;
  header[9] = 6;
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', header),
    chunk('IDAT', deflateSync(raw)),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

const docColors: Record<string, [number, number, number]> = {
  selfie: [214, 196, 176],
  dniFront: [176, 206, 228],
  dniBack: [196, 214, 232],
  license: [232, 214, 170],
  soat: [186, 226, 196],
  propertyCard: [226, 196, 214],
  motorbike: [200, 200, 206],
  background: [236, 236, 236],
};

async function upload(path: string, color: [number, number, number], portrait = false) {
  await bucket.file(path).save(samplePhoto(...color, portrait ? 300 : 480, portrait ? 520 : 300), {
    contentType: 'image/png',
  });
}

async function clearAll() {
  for (const name of [
    'users', 'usernames', 'drivers', 'topUps', 'walletMoves', 'sosAlerts', 'expenses',
    'complaints', 'sanctions', 'staff', 'audit', 'config', 'meta', 'reviews', 'plates', 'topUpCodes',
  ]) {
    for (const d of await db.collection(name).listDocuments()) await db.recursiveDelete(d);
  }
  const { users } = await auth.listUsers();
  await Promise.all(users.map((u) => auth.deleteUser(u.uid)));
}

async function staff() {
  const team = [
    { email: 'dueno@motoya.pe', password: 'prueba-dueno-2026', name: 'Alvaro Ayala', role: 'owner' },
    { email: 'admin@motoya.pe', password: 'prueba-admin-2026', name: 'Jorge Huamán', role: 'admin' },
    { email: 'rosa@motoya.pe', password: 'prueba-rosa-2026', name: 'Rosa Quispe', role: 'agent' },
    { email: 'carla@motoya.pe', password: 'prueba-carla-2026', name: 'Carla Pérez', role: 'accountant' },
  ];
  const ids: Record<string, { uid: string; name: string; role: string }> = {};
  for (const s of team) {
    const user = await auth.createUser({ email: s.email, password: s.password, displayName: s.name, emailVerified: true });
    await auth.setCustomUserClaims(user.uid, { role: s.role });
    await db.doc(`staff/${user.uid}`).set({
      email: s.email, name: s.name, role: s.role, active: true, createdAt: daysAgo(40),
    });
    ids[s.role] = { uid: user.uid, name: s.name, role: s.role };
  }
  await db.doc('meta/owner').set({ uid: ids.owner.uid, at: daysAgo(40) });
  return ids;
}

const passengers = [
  ['p_ana', 'Ana Gutiérrez', 'ana_hga', 'llama', '987654415', 0],
  ['p_mateo', 'Mateo Quispe', 'mateo_q', 'condor', '945221308', 1],
  ['p_lucia', 'Lucía Ramos', 'lucia.r', 'hummingbird', '912348870', 0],
  ['p_diego', 'Diego Palomino', 'diegop', 'fox', '955100432', 2],
  ['p_sofia', 'Sofía Cárdenas', 'sofi_c', 'sun', '978332019', 0],
  ['p_jose', 'José Tineo', 'jose_t', 'cap', '931774562', 0],
  ['p_valeria', 'Valeria Huamaní', 'vale_h', 'rainbow', '964120887', 0],
  ['p_bruno', 'Bruno Salas', 'bruno_s', 'guitar', '936550118', 3],
] as const;

const drivers = [
  // id, name, plate, brand, model, color, status, balance, phone, submitted (min ago)
  ['d_luis', 'Luis Gómez', '5520-4C', 'Honda', 'CB190R', 'Rojo', 'approved', 21.5, '966221340', 60 * 24 * 38],
  ['d_carlos', 'Carlos Mendoza', '7731-2A', 'Bajaj', 'Pulsar NS200', 'Negro', 'approved', 42.3, '954003211', 60 * 24 * 33],
  ['d_edwin', 'Edwin Paucar', '4410-9B', 'Yamaha', 'FZ 2.0', 'Azul', 'approved', 3.1, '911450098', 60 * 24 * 30],
  ['d_marco', 'Marco Rojas', '6682-1D', 'Honda', 'XR150L', 'Blanco', 'approved', 15.0, '932117760', 60 * 24 * 21],
  ['d_raul', 'Raúl Condori', '3309-8F', 'Bajaj', 'Boxer 150', 'Verde', 'in_review', 0, '957660124', 190],
  ['d_kevin', 'Kevin Arango', '9150-3E', 'Honda', 'CGL 125', 'Rojo', 'in_review', 0, '923884517', 75],
  ['d_jhon', 'Jhon Huarcaya', '2218-7G', 'TVS', 'Apache 160', 'Negro', 'in_review', 0, '940552376', 22],
  ['d_pedro', 'Pedro Vilca', '8804-5H', 'Honda', 'CB125F', 'Gris', 'observed', 0, '968301442', 60 * 24 * 2],
  ['d_ivan', 'Iván Soto', '1175-6J', 'Italika', 'FT150', 'Rojo', 'rejected', 0, '915779023', 60 * 24 * 6],
] as const;

async function people() {
  for (const [id, name, username, avatarId, phone, warnings] of passengers) {
    await db.doc(`users/${id}`).set({
      name, username, usernameKey: username.toLowerCase(), avatarId,
      phoneMasked: maskPhone(`+51${phone}`), status: 'active', permanent: false, warnings,
      // Spread over the year, so the "Año" view has new passengers per month.
      createdAt: daysAgo(4 + passengers.findIndex((p) => p[0] === id) * 37),
    });
    await db.doc(`users/${id}/private/contact`).set({ phone: `+51${phone}` });
    await db.doc(`usernames/${username.toLowerCase()}`).set({ uid: id });
  }
  await db.doc('users/p_diego').update({
    status: 'suspended', permanent: false, suspendedUntil: Timestamp.fromMillis(now + 2 * 86_400_000),
    suspensionReason: 'Tercera advertencia por no presentarse (RN-37)',
  });
  await db.doc('users/p_bruno').update({
    status: 'suspended', permanent: true, suspendedUntil: null,
    suspensionReason: 'Robo del celular de un conductor, con denuncia policial',
  });

  for (const [id, name, plate, brand, model, color, status, balance, phone, submitted] of drivers) {
    const docs: Record<string, string> = {};
    for (const [doc, colorOf] of Object.entries(docColors)) {
      if (doc === 'background' && id !== 'd_luis' && id !== 'd_kevin') continue;
      const path = `drivers/${id}/${doc}.png`;
      await upload(path, colorOf, doc === 'selfie');
      docs[doc] = path;
    }
    const approved = status === 'approved';
    await db.doc(`drivers/${id}`).set({
      name, plate, brand, model, color, year: 2021 + (plate.charCodeAt(0) % 4),
      status, balance, helmet: true, dniLast3: phone.slice(-3),
      phoneMasked: maskPhone(`+51${phone}`), docs,
      submittedAt: minutesAgo(submitted),
      soatExpires: Timestamp.fromMillis(now + (id === 'd_edwin' ? 9 : 160) * 86_400_000),
      licenseExpires: Timestamp.fromMillis(now + 700 * 86_400_000),
      ...(approved
        ? { approvedAt: minutesAgo(submitted - 600), rank: id === 'd_carlos' ? 'Bronce' : 'Nuevo',
            rating: id === 'd_carlos' ? 4.8 : 4.6, trips: id === 'd_carlos' ? 64 : 18 }
        : {}),
      ...(status === 'observed'
        ? { observedDocs: ['soat'], reviewNote: 'El SOAT está vencido: sube el vigente' }
        : {}),
      ...(status === 'rejected'
        ? { reviewNote: 'La tarjeta de propiedad está a nombre de otra persona (RN-20)' }
        : {}),
    });
    await db.doc(`drivers/${id}/private/identity`).set({ dni: `4${phone.slice(1)}`.slice(0, 8) });
    await db.doc(`users/${id}`).set({
      name, username: name.split(' ')[0].toLowerCase() + '_moto', usernameKey: name.split(' ')[0].toLowerCase() + '_moto',
      avatarId: 'helmet', phoneMasked: maskPhone(`+51${phone}`), status: 'active', permanent: false,
      driverApproved: approved, createdAt: minutesAgo(submitted + 30),
    });
    await db.doc(`users/${id}/private/contact`).set({ phone: `+51${phone}` });
  }
}

async function money(team: Record<string, { uid: string; name: string; role: string }>) {
  // Confirmed top-ups over the last two weeks, and their commissions.
  const approved = drivers.filter((d) => d[6] === 'approved');
  let op = 81204;
  for (let day = 13; day >= 0; day--) {
    for (const [i, d] of approved.entries()) {
      if ((day + i) % 3 !== 0) continue;
      const amount = [10, 20, 20, 50][(day + i) % 4];
      const ref = db.collection('topUps').doc();
      await ref.set({
        driverId: d[0], driverName: d[1], plate: d[2], amount, method: i % 2 ? 'plin' : 'yape',
        operationCode: String(op++), status: 'confirmed', createdAt: daysAgo(day, 9),
        reviewedAt: daysAgo(day, 9 + (i % 3)), reviewedBy: team.agent.uid,
      });
      await db.collection('walletMoves').add({
        driverId: d[0], driverName: d[1], type: 'topup', amount, topUpId: ref.id,
        at: daysAgo(day, 9 + (i % 3)), by: team.agent.uid,
      });
    }
    for (const [i, d] of approved.entries()) {
      for (let trip = 0; trip < 2 + ((day + i) % 3); trip++) {
        const km = 1.5 + ((day * 7 + i * 3 + trip) % 30) / 10;
        await db.collection('walletMoves').add({
          driverId: d[0], driverName: d[1], type: 'commission',
          amount: -Math.round(km * 0.333 * 100) / 100, tripId: `v${day}${i}${trip}`,
          at: daysAgo(day, 12 + trip * 2),
        });
      }
    }
  }
  // Earlier months, fewer and summed up, so the "Año" view has a shape.
  for (let month = 1; month <= 8; month++) {
    for (const [i, d] of approved.entries()) {
      for (let trip = 0; trip < 3 + ((month + i) % 4); trip++) {
        await db.collection('walletMoves').add({
          driverId: d[0], driverName: d[1], type: 'commission',
          amount: -Math.round((1.8 + ((month * 5 + trip) % 20) / 10) * 0.333 * 100) / 100,
          tripId: `m${month}${i}${trip}`, at: daysAgo(month * 30 + trip * 3, 11 + trip),
        });
      }
    }
  }
  // Pending top-ups with their screenshot, oldest first in the queue.
  for (const [i, [driver, amount, minutes]] of ([
    ['d_edwin', 20, 42], ['d_marco', 50, 18], ['d_luis', 10, 6],
  ] as const).entries()) {
    const d = drivers.find((x) => x[0] === driver)!;
    const ref = db.collection('topUps').doc();
    const path = `topUps/${driver}/${ref.id}.png`;
    await upload(path, [118, 60, 170 + i * 20], true);
    await ref.set({
      driverId: driver, driverName: d[1], plate: d[2], amount, method: i === 1 ? 'plin' : 'yape',
      operationCode: String(90310 + i * 7), status: 'pending', createdAt: minutesAgo(minutes),
      screenshotPath: path,
    });
  }
  await db.collection('topUps').add({
    driverId: 'd_carlos', driverName: 'Carlos Mendoza', plate: '7731-2A', amount: 20, method: 'yape',
    operationCode: '81204', status: 'rejected', reason: 'El número de operación ya se usó (RN-18)',
    createdAt: daysAgo(1, 16), reviewedAt: daysAgo(1, 17), reviewedBy: team.agent.uid,
  });
}

async function cases(team: Record<string, { uid: string; name: string; role: string }>) {
  await db.collection('sosAlerts').add({
    status: 'open', by: 'passenger', byName: 'Lucía Ramos', uid: 'p_lucia', tripId: 'v2291',
    passengerId: 'p_lucia', passengerName: 'Lucía Ramos', driverId: 'd_marco',
    driverName: 'Marco Rojas', plate: '6682-1D', location: new GeoPoint(-13.1608, -74.2256),
    createdAt: minutesAgo(3),
  });
  await db.collection('sosAlerts').add({
    status: 'closed', by: 'driver', byName: 'Carlos Mendoza', uid: 'd_carlos', tripId: 'v2210',
    passengerId: 'p_sofia', passengerName: 'Sofía Cárdenas', driverId: 'd_carlos',
    driverName: 'Carlos Mendoza', plate: '7731-2A', location: new GeoPoint(-13.1552, -74.2167),
    createdAt: daysAgo(2, 22), takenBy: team.agent.uid, takenByName: team.agent.name,
    closedAt: daysAgo(2, 23), resolution: 'Falsa alarma: el conductor tocó el botón sin querer',
  });
  await db.collection('complaints').add({
    status: 'open', category: 'Cobro', authorName: 'Ana Gutiérrez', uid: 'p_ana', driverId: 'd_edwin', driverName: 'Edwin Paucar',
    text: 'El conductor me cobró S/ 2 más de lo acordado en el viaje del martes.', createdAt: minutesAgo(95),
  });
  await db.collection('complaints').add({
    status: 'open', category: 'Objeto olvidado', authorName: 'José Tineo', uid: 'p_jose',
    text: 'Dejé mi mochila azul en la moto de placa 4410-9B.', createdAt: minutesAgo(30),
  });
  await db.collection('sanctions').add({
    uid: 'p_diego', kind: 'suspension', days: 3, reason: 'Tercera advertencia por no presentarse (RN-37)',
    by: team.agent.uid, byRole: 'agent', at: daysAgo(1, 11),
  });
  const history = [
    [team.agent, 'driver_approve', 'driver', 'd_marco', null, 21],
    [team.agent, 'topup_confirm', 'topUp', 'x1', null, 2],
    [team.agent, 'suspend_account', 'account', 'p_diego', 'Tercera advertencia por no presentarse (RN-37)', 1],
    [team.admin, 'adjust_balance', 'driver', 'd_luis', 'Comisión cobrada dos veces en el viaje v1994', 3],
    [team.agent, 'driver_observe', 'driver', 'd_pedro', 'El SOAT está vencido: sube el vigente', 2],
    [team.owner, 'create_staff', 'staff', team.agent.uid, null, 40],
  ] as const;
  for (const [actor, action, targetType, targetId, reason, d] of history) {
    await db.collection('audit').add({
      actorUid: actor.uid, actorName: actor.name, actorRole: actor.role, action, targetType,
      targetId, reason, before: null, after: null, at: daysAgo(d, 11),
    });
  }
  await db.doc('config/pricing').set({
    ...defaultPricing,
    launchStart: null,
    launchEnd: null,
    updatedAt: FieldValue.serverTimestamp(),
  });
  // RF-S32: what the business spent.
  const expenses = [
    ['cloud', 'Firebase y Google Cloud', 18.4, 2],
    ['maps', 'Google Maps Platform', 42.9, 3],
    ['sms', 'SMS de verificación', 11.6, 5],
    ['ads', 'Publicidad en Facebook', 60, 9],
    ['office', 'Internet de la oficina', 79, 12],
    ['cloud', 'Firebase y Google Cloud', 16.2, 33],
    ['maps', 'Google Maps Platform', 38.5, 34],
    ['legal', 'Contador (honorarios)', 150, 40],
  ] as const;
  for (const [category, concept, amount, d] of expenses) {
    await db.collection('expenses').add({
      category, concept, amount, date: daysAgo(d, 9), by: team.owner.uid,
      byName: team.owner.name, createdAt: daysAgo(d, 9),
    });
  }
}

/** Reviews after trips (RN-50) and a change of motorbike waiting (RF-C25). */
async function reviewsAndChanges(team: Record<string, { uid: string; name: string; role: string }>) {
  const reviews = [
    // trip, by passenger?, author, target, plate, stars, comment, hours ago, hidden reason
    ['v3101', true, 'Ana Gutiérrez', 'd_carlos', 'Carlos Mendoza', '7731-2A', 5, 'Manejó con cuidado. Me dio casco', 3, null],
    ['v3102', true, 'Mateo Quispe', 'd_edwin', 'Edwin Paucar', '4410-9B', 2, 'Manejó muy rápido. No me dio casco', 20, null],
    ['v3103', true, 'Lucía Ramos', 'd_marco', 'Marco Rojas', '6682-1D', 4, 'Llegó puntual', 30, null],
    ['v3104', false, 'Carlos Mendoza', 'p_ana', 'Ana Gutiérrez', '7731-2A', 5, '', 3, null],
    ['v3105', true, 'Sofía Cárdenas', 'd_luis', 'Luis Gómez', '5520-4C', 1, 'Fue descortés', 50,
      'La pasajera tuvo un problema con otro conductor, no con Luis'],
  ] as const;
  for (const [trip, byPassenger, author, targetId, target, plate, stars, comment, hours, hiddenReason] of reviews) {
    await db.doc(`reviews/${trip}_${byPassenger ? 'passenger' : 'driver'}`).set({
      tripId: trip, byRole: byPassenger ? 'passenger' : 'driver', authorName: author, targetId,
      targetName: target, plate, stars, comment, hidden: hiddenReason != null,
      ...(hiddenReason ? { hiddenReason, hiddenBy: team.agent.uid, hiddenByName: team.agent.name } : {}),
      at: minutesAgo(hours * 60),
    });
  }
  for (const [id, , plate] of drivers) await db.doc(`plates/${plate.replace('-', '')}`).set({ uid: id });
  // Luis bought another motorbike: the new photos wait for support.
  const docs: Record<string, string> = {};
  for (const doc of ['motorbike', 'propertyCard', 'soat']) {
    const path = `drivers/d_luis/changes/c0001/${doc}.png`;
    await upload(path, docColors[doc]);
    docs[doc] = path;
  }
  await db.doc('drivers/d_luis').update({
    pendingChange: {
      kind: 'motorbike', status: 'in_review', submittedAt: minutesAgo(12), reviewNote: null, docs,
      fields: {
        brand: 'Yamaha', model: 'FZ25', color: 'Azul', year: 2024, plate: '7788-9B',
        soatExpires: Timestamp.fromMillis(now + 365 * 86_400_000),
      },
    },
  });
}

async function main() {
  await clearAll();
  const team = await staff();
  await people();
  await money(team);
  await cases(team);
  await reviewsAndChanges(team);
  console.log('Datos de ejemplo listos en los emuladores.');
}

main().then(
  () => process.exit(0),
  (e) => {
    console.error(e);
    process.exit(1);
  },
);
