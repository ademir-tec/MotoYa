import { randomBytes, createHmac, timingSafeEqual } from 'node:crypto';

// Time-based one-time codes (RFC 6238), the 6 digits of Google
// Authenticator or Microsoft Authenticator. Section 10.1: second factor
// for everyone on the panel.

export const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

/** A fresh 160-bit secret, in the base32 the authenticator apps read. */
export function newSecret(): string {
  return base32(randomBytes(20));
}

export function base32(bytes: Buffer): string {
  let bits = 0;
  let value = 0;
  let out = '';
  for (const byte of bytes) {
    value = (value << 8) | byte;
    bits += 8;
    while (bits >= 5) {
      out += alphabet[(value >>> (bits - 5)) & 31];
      bits -= 5;
    }
  }
  if (bits > 0) out += alphabet[(value << (5 - bits)) & 31];
  return out;
}

export function fromBase32(text: string): Buffer {
  const clean = text.toUpperCase().replace(/[^A-Z2-7]/g, '');
  let bits = 0;
  let value = 0;
  const out: number[] = [];
  for (const char of clean) {
    value = (value << 5) | alphabet.indexOf(char);
    bits += 5;
    if (bits >= 8) {
      out.push((value >>> (bits - 8)) & 255);
      bits -= 8;
    }
  }
  return Buffer.from(out);
}

/** The 30-second step a moment falls in. */
export function stepAt(millis: number): number {
  return Math.floor(millis / 1000 / 30);
}

/** The code for one step (HOTP, RFC 4226). */
export function codeAt(secret: Buffer, step: number, digits = 6): string {
  const counter = Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(step));
  const hash = createHmac('sha1', secret).update(counter).digest();
  const offset = hash[hash.length - 1] & 15;
  const number = hash.readUInt32BE(offset) & 0x7fffffff;
  return String(number % 10 ** digits).padStart(digits, '0');
}

/**
 * The step whose code matches [code], allowing one step of clock drift
 * either way, or null. Returning the step lets the caller refuse a code
 * that was already used.
 */
export function matchingStep(secret: Buffer, code: string, millis: number): number | null {
  if (!/^\d{6}$/.test(code)) return null;
  const now = stepAt(millis);
  for (const step of [now, now - 1, now + 1]) {
    const expected = Buffer.from(codeAt(secret, step));
    if (timingSafeEqual(expected, Buffer.from(code))) return step;
  }
  return null;
}

/** What the authenticator app scans: issuer "MotoYa" and the person's email. */
export function otpauthUrl(secret: string, account: string): string {
  const label = encodeURIComponent(`MotoYa:${account}`);
  return `otpauth://totp/${label}?secret=${secret}&issuer=MotoYa&algorithm=SHA1&digits=6&period=30`;
}
