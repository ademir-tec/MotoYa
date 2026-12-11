// Firebase boundary; business implementation lives in clean layers.
import * as useCases from './application/staff.js';
import { bindFirebase } from './infrastructure/firebase_store.js';
export { roles } from './domain/staff.js';
export { type Role } from './domain/staff.js';
export { isRole } from './domain/staff.js';
export { type Staff } from './domain/staff.js';
export { type CallerToken } from './domain/staff.js';
export const staffCaller = bindFirebase(useCases.staffCaller);
export { type AuditEntry } from './domain/staff.js';
export const audit = bindFirebase(useCases.audit);
export { requiredReason } from './domain/staff.js';
export { requiredId } from './domain/staff.js';
