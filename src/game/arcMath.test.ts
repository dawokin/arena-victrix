import assert from 'node:assert/strict';
import { ARC_SEGMENTS, arcDrawCount, arcSegmentsLit, hpArcColor, staminaFraction } from './arcMath';

// Segments lit
assert.equal(arcSegmentsLit(1), ARC_SEGMENTS, 'full health lights the whole arc');
assert.equal(arcSegmentsLit(0.5), ARC_SEGMENTS / 2);
assert.equal(arcSegmentsLit(0), 0);
assert.equal(arcSegmentsLit(-3), 0);
assert.equal(arcSegmentsLit(7), ARC_SEGMENTS, 'over-heal is clamped');
assert.equal(arcSegmentsLit(Number.NaN), 0);
assert.equal(arcSegmentsLit(0.001), 1, 'a sliver of health is still visible');
assert.equal(arcSegmentsLit(0.001, ARC_SEGMENTS, false), 0, 'a dead fighter shows nothing');

// Monotonic
let prev = -1;
for (let f = 0; f <= 1.0001; f += 0.01) {
  const n = arcSegmentsLit(f);
  assert.ok(n >= prev, 'monotonic');
  prev = n;
}

// Index count = 6 per segment
assert.equal(arcDrawCount(1), ARC_SEGMENTS * 6);
assert.equal(arcDrawCount(0.25), (ARC_SEGMENTS / 4) * 6);

// Colours
assert.equal(hpArcColor(1), 0x22c55e);
assert.equal(hpArcColor(0.45), 0xf59e0b);
assert.equal(hpArcColor(0.1), 0xef4444);
assert.notEqual(hpArcColor(0.9), hpArcColor(0.2));

// Stamina
assert.equal(staminaFraction(1, 1, 0, 2), 1, 'a ready dash = full arc');
assert.equal(staminaFraction(0, 1, 2, 2), 0, 'just spent = empty');
assert.ok(Math.abs(staminaFraction(0, 1, 1, 2) - 0.5) < 1e-9, 'halfway through the recharge');
assert.ok(Math.abs(staminaFraction(1, 3, 1, 2) - (1.5 / 3)) < 1e-9, 'one charge plus half of the next, out of three');
assert.equal(staminaFraction(0, 0, 0, 2), 0, 'no dash at all');
assert.equal(staminaFraction(0, 1, 5, 2), 0, 'never negative');

console.log('ALL ARC MATH TESTS PASSED!');
