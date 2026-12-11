// Firebase boundary; business implementation lives in clean layers.
import * as useCases from './application/mfa.js';
import { bindFirebase } from './infrastructure/firebase_store.js';
export { maxFailures } from './domain/mfa.js';
export { lockMinutes } from './domain/mfa.js';
export { type AlertKind } from './domain/mfa.js';
export const raiseAlert = bindFirebase(useCases.raiseAlert);
export const mfaStartFor = bindFirebase(useCases.mfaStartFor);
export const checkCode = bindFirebase(useCases.checkCode);
export const mfaVerifyFor = bindFirebase(useCases.mfaVerifyFor);
export const stepUp = bindFirebase(useCases.stepUp);
export { revealActions } from './domain/mfa.js';
export const watchReveals = bindFirebase(useCases.watchReveals);
