import { getMessaging, type Message } from 'firebase-admin/messaging';
import type { NotificationSender } from '../application/ports.js';
export const firebaseNotifications: NotificationSender = {
  // FCM has no local emulator. Never send a local test's token to production.
  send: message => process.env.FUNCTIONS_EMULATOR === 'true'
    ? Promise.resolve('emulator-notification-not-sent')
    : getMessaging().send(message as Message),
};
