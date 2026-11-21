import assert from 'node:assert/strict';
import { stripKeyHints } from './keyHints';

assert.equal(stripKeyHints('SHIELD BASH [Q] UPGRADE'), 'SHIELD BASH UPGRADE');
assert.equal(stripKeyHints('RAGE [F]'), 'RAGE');
assert.equal(stripKeyHints('BERSERK [F] UPGRADE'), 'BERSERK UPGRADE');
assert.equal(stripKeyHints('SHOVE & GRAB [G] UPGRADE'), 'SHOVE & GRAB UPGRADE');
assert.equal(stripKeyHints('Ability [E] slot'), 'Ability slot');
assert.equal(stripKeyHints('Dash [Shift] and block [RMB]'), 'Dash and block');
assert.equal(stripKeyHints('[T] summon'), 'summon');
// Text without keys is untouched; brackets that are not keys are kept.
assert.equal(stripKeyHints('Plain text'), 'Plain text');
assert.equal(stripKeyHints('Damage [x2] boost'), 'Damage [x2] boost');
assert.equal(stripKeyHints(''), '');
console.log('ALL KEY HINT TESTS PASSED!');
