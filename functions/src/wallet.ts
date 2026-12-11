// Firebase boundary; business implementation lives in clean layers.
import * as useCases from './application/wallet.js';
import { bindFirebase } from './infrastructure/firebase_store.js';
export { minTopUp } from './domain/wallet.js';
export { maxTopUp } from './domain/wallet.js';
export { maxPendingTopUps } from './domain/wallet.js';
export { topUpScreenshotPath } from './domain/wallet.js';
export const requestTopUpFor = bindFirebase(useCases.requestTopUpFor);
