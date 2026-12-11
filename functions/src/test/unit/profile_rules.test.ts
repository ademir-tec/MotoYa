import assert from 'node:assert/strict';
import { test } from 'node:test';

import { isAvatarId, nameProblem, usernameKey, usernameProblem } from '../../profile_rules.js';

test('names drivers see (RN-75)', () => {
  assert.equal(nameProblem('Juan de Huamanga'), null);
  assert.equal(nameProblem('María José'), null);
  assert.notEqual(nameProblem('Jo'), null);
  assert.notEqual(nameProblem('a'.repeat(21)), null);
  assert.equal(nameProblem('Ana 965 479 649'), 'No incluyas números de teléfono');
  assert.equal(nameProblem('ana.com'), 'No incluyas enlaces');
  assert.equal(nameProblem('Mierda'), 'Ese nombre no está permitido');
  assert.equal(nameProblem('Huevón'), 'Ese nombre no está permitido');
  // Whole words only: "Computadora" contains "puta" but is fine.
  assert.equal(nameProblem('Computadora'), null);
});

test('unique aliases (RN-75)', () => {
  assert.equal(usernameProblem('rosa_quispe'), null);
  assert.equal(usernameProblem('Mateo.Hga'), null);
  assert.notEqual(usernameProblem('ro'), null);
  assert.notEqual(usernameProblem('rosa quispe'), null);
  assert.notEqual(usernameProblem('9rosa'), null);
  assert.notEqual(usernameProblem('rosa-q'), null);
  assert.notEqual(usernameProblem('ñandú'), null);
  assert.notEqual(usernameProblem('rosa965479649'), null);
  assert.equal(usernameProblem('Soporte'), 'Ese alias no está permitido');
  assert.equal(usernameProblem('motoya'), 'Ese alias no está permitido');
  assert.equal(usernameKey('  Mateo_Hga '), 'mateo_hga');
});

test('avatars come from the MotoYa catalog (RN-73)', () => {
  assert.ok(isAvatarId('llama'));
  assert.ok(isAvatarId('hummingbird'));
  assert.ok(!isAvatarId('https://foto.com/yo.jpg'));
  assert.ok(!isAvatarId(''));
  assert.ok(!isAvatarId(42));
});
