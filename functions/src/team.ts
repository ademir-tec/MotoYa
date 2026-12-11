// Firebase boundary; business implementation lives in clean layers.
import * as useCases from './application/team.js';
import { bindFirebase } from './infrastructure/firebase_store.js';
export const bootstrapOwnerFor = bindFirebase(useCases.bootstrapOwnerFor);
export const createStaffFor = bindFirebase(useCases.createStaffFor);
export const setStaffActiveFor = bindFirebase(useCases.setStaffActiveFor);
