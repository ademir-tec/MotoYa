// Firebase boundary; business implementation lives in clean layers.
import * as useCases from './application/registration.js';
import { bindFirebase } from './infrastructure/firebase_store.js';
export { requiredDocs } from './domain/registration.js';
export { optionalDocs } from './domain/registration.js';
export { photoPath } from './domain/registration.js';
export { requiredText } from './domain/registration.js';
export { expiryOf } from './domain/registration.js';
export { normalizePlate } from './domain/registration.js';
export { checkPlate } from './domain/registration.js';
export { checkYear } from './domain/registration.js';
export { type Application } from './domain/registration.js';
export { checkApplication } from './domain/registration.js';
export const submitDriverApplicationFor = bindFirebase(useCases.submitDriverApplicationFor);
export const resubmitDriverDocumentsFor = bindFirebase(useCases.resubmitDriverDocumentsFor);
