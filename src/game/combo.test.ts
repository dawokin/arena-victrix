import assert from 'node:assert/strict';
import { COMBO_TIERS, COMBO_WINDOW, comboMultiplier, comboState, crossedTier } from './combo';

// Tiers are strictly ascending and reachable.
{
  for (let i = 1; i < COMBO_TIERS.length; i++) {
    assert.ok(COMBO_TIERS[i].min > COMBO_TIERS[i - 1].min, 'thresholds ascend');
  }
  assert.ok(COMBO_WINDOW >= 3, 'window gives time to chain');
}

// comboState resolves the right tier and progress.
{
  assert.equal(comboState(0).index, -1);
  assert.equal(comboState(2).index, -1);
  assert.equal(comboState(3).tier?.id, 'bloodthirsty');
  assert.equal(comboState(6).tier?.id, 'rampage');
  assert.equal(comboState(11).tier?.id, 'savage');
  assert.equal(comboState(18).tier?.id, 'unstoppable');
  assert.equal(comboState(28).tier?.id, 'godlike');
  assert.equal(comboState(999).tier?.id, 'godlike');
  assert.equal(comboState(999).next, null);
  assert.equal(comboState(999).toNext, 1);
  const mid = comboState(4); // between 3 and 6
  assert.ok(mid.toNext > 0 && mid.toNext < 1, 'progress interpolates toward next tier');
}

// Multiplier curve matches the documented reward formula and caps at 5.
{
  assert.equal(comboMultiplier(1), 1);
  assert.equal(comboMultiplier(3), 1.5);
  assert.equal(comboMultiplier(5), 2);
  assert.equal(comboMultiplier(7), 2.5);
  assert.equal(comboMultiplier(100), 5);
}

// crossedTier fires exactly on the kill that reaches a threshold.
{
  assert.equal(crossedTier(2, 3)?.id, 'bloodthirsty');
  assert.equal(crossedTier(5, 6)?.id, 'rampage');
  assert.equal(crossedTier(6, 7), null, 'no beat for kills inside a tier');
  assert.equal(crossedTier(0, 1), null);
  assert.equal(crossedTier(27, 28)?.id, 'godlike');
}

console.log('ALL RAMPAGE COMBO TESTS PASSED!');
