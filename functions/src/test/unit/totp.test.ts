import assert from 'node:assert/strict';
import { test } from 'node:test';

import { base32, codeAt, fromBase32, matchingStep, newSecret, otpauthUrl, stepAt } from '../../totp.js';

// RFC 6238, appendix B: the SHA-1 secret "12345678901234567890".
const rfcSecret = Buffer.from('12345678901234567890');

test('codes match the RFC 6238 test values', () => {
  const cases: [number, string][] = [
    [59, '94287082'],
    [1111111109, '07081804'],
    [1111111111, '14050471'],
    [1234567890, '89005924'],
    [2000000000, '69279037'],
    [20000000000, '65353130'],
  ];
  for (const [seconds, expected] of cases) {
    assert.equal(codeAt(rfcSecret, stepAt(seconds * 1000), 8), expected);
  }
});

test('base32 round trip, as authenticator apps read it', () => {
  assert.equal(base32(Buffer.from('12345678901234567890')), 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ');
  const secret = newSecret();
  assert.equal(secret.length, 32);
  assert.equal(base32(fromBase32(secret)), secret);
});

test('a code is accepted one step before or after, never further', () => {
  const secret = fromBase32(newSecret());
  const now = Date.UTC(2026, 8, 29, 15, 0, 10);
  const step = stepAt(now);
  assert.equal(matchingStep(secret, codeAt(secret, step), now), step);
  assert.equal(matchingStep(secret, codeAt(secret, step - 1), now), step - 1);
  assert.equal(matchingStep(secret, codeAt(secret, step + 1), now), step + 1);
  assert.equal(matchingStep(secret, codeAt(secret, step - 3), now), null);
  assert.equal(matchingStep(secret, '12345', now), null);
  assert.equal(matchingStep(secret, 'abcdef', now), null);
});

test('the QR link names MotoYa and the account', () => {
  const url = otpauthUrl('ABC234', 'rosa@motoya.pe');
  assert.match(url, /^otpauth:\/\/totp\/MotoYa%3Arosa%40motoya\.pe\?secret=ABC234&issuer=MotoYa/);
});
