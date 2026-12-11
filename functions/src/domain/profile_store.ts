

export interface ProfileInput {
  name: string;
  username: string;
  avatarId: unknown;
  /** The version of the terms and privacy policy the person accepted. */
  termsVersion?: unknown;
}

/** "2026-09-29": the date that names each version of the legal texts. */
export function termsVersionOf(value: unknown): string | null {
  return typeof value === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(value) ? value : null;
}

/** "+51965479649" becomes "965 *** 649" (section 10.2). */
export function maskPhone(phone: string): string {
  const digits = phone.replace(/\D/g, '').slice(-9);
  return digits.length === 9 ? `${digits.slice(0, 3)} *** ${digits.slice(6)}` : '***';
}
