// Firebase boundary; business implementation lives in clean layers.
import * as useCases from './application/cases.js';
import { bindFirebase } from './infrastructure/firebase_store.js';
export const updateCaseFor = bindFirebase(useCases.updateCaseFor);
export const addCaseNoteFor = bindFirebase(useCases.addCaseNoteFor);
