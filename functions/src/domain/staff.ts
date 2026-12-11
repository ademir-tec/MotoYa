import { ApplicationError as HttpsError } from './errors.js';

/** Section 3.4 of the requirements: one role per person on the team. */
export const roles = ['agent', 'admin', 'owner', 'accountant'] as const;

export type Role = (typeof roles)[number];

export function isRole(value: unknown): value is Role {
  return typeof value === 'string' && (roles as readonly string[]).includes(value);
}

/** Who is acting in the panel. */
export interface Staff {
  uid: string;
  name: string;
  role: Role;
}

/** What the callable request brings about the caller. */
export interface CallerToken {
  uid: string;
  role?: unknown;
  /** When this session signed in, in seconds (the token's auth_time). */
  authTime?: number;
}

export interface AuditEntry {
  action: string;
  targetType: string;
  targetId: string;
  before?: unknown;
  after?: unknown;
  reason?: string;
}

/** A reason typed by the staff member, required for sensitive actions. */
export function requiredReason(value: unknown): string {
  const reason = typeof value === 'string' ? value.trim() : '';
  if (reason.length < 5) throw new HttpsError('invalid-argument', 'Escribe el motivo');
  if (reason.length > 500) throw new HttpsError('invalid-argument', 'El motivo es muy largo');
  return reason;
}

export function requiredId(value: unknown, what: string): string {
  if (typeof value !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(value)) {
    throw new HttpsError('invalid-argument', `Falta ${what}`);
  }
  return value;
}
