// Firebase boundary; business implementation lives in clean layers.
import * as useCases from './application/accounts.js';
import { bindFirebase } from './infrastructure/firebase_store.js';
export const setAccountStatusFor = bindFirebase(useCases.setAccountStatusFor);
export const adjustBalanceFor = bindFirebase(useCases.adjustBalanceFor);
export const revealPhoneFor = bindFirebase(useCases.revealPhoneFor);
export const revealDriverIdentityFor = bindFirebase(useCases.revealDriverIdentityFor);
