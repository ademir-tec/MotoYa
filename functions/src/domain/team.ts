import { type Role } from './staff.js';

export const emailPattern = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

/** Who may create or deactivate whom (section 10.1). */
export const manages: Record<Role, readonly Role[]> = {
  owner: ['admin', 'agent', 'accountant'],
  admin: ['agent'],
  agent: [],
  accountant: [],
};
