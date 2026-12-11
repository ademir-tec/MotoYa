// Firebase boundary; business implementation lives in clean layers.
import * as useCases from './application/profile_store.js';
import { bindFirebase } from './infrastructure/firebase_store.js';
export { type ProfileInput } from './domain/profile_store.js';
export { termsVersionOf } from './domain/profile_store.js';
export const checkUsernameFor = bindFirebase(useCases.checkUsernameFor);
export const saveProfileFor = bindFirebase(useCases.saveProfileFor);
export { maskPhone } from './domain/profile_store.js';
