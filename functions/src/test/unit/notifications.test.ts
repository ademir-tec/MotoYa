import assert from 'node:assert/strict';
import { test } from 'node:test';
import { firebaseNotifications } from '../../infrastructure/notifications.js';

test('emulator notifications never call production FCM', async () => {
  const previous = process.env.FUNCTIONS_EMULATOR;
  process.env.FUNCTIONS_EMULATOR = 'true';
  try {
    assert.equal(await firebaseNotifications.send({ token: 'local-only' }),
      'emulator-notification-not-sent');
  } finally {
    if (previous === undefined) delete process.env.FUNCTIONS_EMULATOR;
    else process.env.FUNCTIONS_EMULATOR = previous;
  }
});
