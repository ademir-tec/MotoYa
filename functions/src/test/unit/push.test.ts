import assert from 'node:assert/strict';
import { test } from 'node:test';

import { chatNotice, tripNotice } from '../../push.js';

const trip = {
  driverName: 'Edwin Huamaní',
  plate: '1395-8B',
  pickup: { name: 'Avenida Mariscal Cáceres 869', lat: -13.158, lng: -74.223 },
  price: 7.2,
  payment: 'yape',
};

test('the passenger hears when the motorbike arrives and when the trip ends', () => {
  const arrived = tripNotice('t1', { ...trip, status: 'to_pickup' }, { ...trip, status: 'arrived' });
  assert.equal(arrived?.title, 'Edwin llegó');
  assert.match(arrived!.body, /Avenida Mariscal Cáceres 869 · Placa 1395-8B/);
  assert.equal(arrived?.tag, 'trip-t1-arrived');

  const finished = tripNotice('t1', { ...trip, status: 'in_progress' }, { ...trip, status: 'finished', total: 7.7 });
  assert.equal(finished?.title, '¡Llegaste!');
  assert.equal(finished?.body, 'Paga S/ 7.70 por Yape a Edwin. Califica tu viaje en MotoYa.');
});

test('the passenger hears when the driver cancels or leaves', () => {
  const left = tripNotice('t1', { ...trip, status: 'arrived' }, { ...trip, status: 'cancelled', cancelledBy: 'no_show' });
  assert.equal(left?.title, 'Edwin canceló el viaje');
  assert.match(left!.body, /Te esperó 3 minutos y no saliste/);
  assert.equal(left?.tag, 'trip-t1-noshow');
  const cancelled = tripNotice(
    't1',
    { ...trip, status: 'to_pickup' },
    { ...trip, status: 'cancelled', cancelledBy: 'driver', cancelReason: 'Se me bajó la llanta' },
  );
  assert.equal(cancelled?.body, 'Motivo: Se me bajó la llanta. Pide otra moto en MotoYa.');
  assert.equal(cancelled?.tag, 'trip-t1-cancelled');
});

test('what the driver writes reaches the passenger', () => {
  assert.deepEqual(chatNotice('t1', trip, { role: 'driver', text: ' Estoy en la esquina ', automatic: false }), {
    title: 'Edwin',
    body: 'Estoy en la esquina',
    tag: 'trip-t1-chat',
  });
  // "Ya llegué" goes with the arrival notice; the passenger's own words stay silent.
  assert.equal(chatNotice('t1', trip, { role: 'driver', text: 'Ya llegué', automatic: true }), null);
  assert.equal(chatNotice('t1', trip, { role: 'passenger', text: 'Ya salgo' }), null);
});

test('other changes stay silent', () => {
  assert.equal(tripNotice('t1', { ...trip, status: 'arrived' }, { ...trip, status: 'arrived', pinTries: 1 }), null);
  assert.equal(tripNotice('t1', { ...trip, status: 'arrived' }, { ...trip, status: 'in_progress' }), null);
  // The passenger cancelled: they already know.
  assert.equal(
    tripNotice('t1', { ...trip, status: 'to_pickup' }, { ...trip, status: 'cancelled', cancelledBy: 'passenger' }),
    null,
  );
});
