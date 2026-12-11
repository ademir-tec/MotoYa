import { type Role } from './staff.js';

/** Longest suspension each role may apply, in days (3.4). Null: permanent. */
export const maxSuspensionDays: Record<Role, number | null> = {
  agent: 3,
  admin: 30,
  owner: null,
  accountant: 0,
};
