// Firebase boundary; business implementation lives in clean layers.
import * as useCases from './application/push.js';
import { bindFirebase } from './infrastructure/firebase_store.js';
export { type TripNotice } from './domain/push.js';
export { tripNotice } from './domain/push.js';
export { chatNotice } from './domain/push.js';
export const registerPushTokenFor = bindFirebase(useCases.registerPushTokenFor);
import type { Firestore } from 'firebase-admin/firestore';
import { firebaseNotifications } from './infrastructure/notifications.js';
import type { TripNotice } from './domain/push.js';
export const sendNotice = (db: Firestore, uid: string, notice: TripNotice, tripId: string): Promise<void> => bindFirebase(useCases.sendNotice)(db, uid, notice, tripId, firebaseNotifications);
