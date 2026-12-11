

/** Section 10.1: 5 wrong codes lock the account for 15 minutes. */
export const maxFailures = 5;

export const lockMinutes = 15;

/** Lima is UTC-5 all year: sign-ins from 11 p. m. to 6 a. m. are flagged. */
export function limaHour(millis: number): number {
  return new Date(millis - 5 * 3_600_000).getUTCHours();
}

export type AlertKind =
  | 'new_device'
  | 'off_hours'
  | 'mfa_locked'
  | 'export'
  | 'pricing_change'
  | 'many_reveals';

/** Actions that show someone's personal data (10.2). */
export const revealActions = ['reveal_identity', 'reveal_phone', 'view_document'];
