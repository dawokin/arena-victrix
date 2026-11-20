import assert from 'node:assert/strict';
import {
  AFFIXES,
  computeRunLaurels,
  getBossStats,
  getWaveAffixPool,
  getWaveConfig,
  rollAffixes,
  toRoman,
} from './waves';
import {
  buyPowerUp,
  computeMetaStats,
  EMPTY_META,
  powerUpCost,
  POWER_UPS,
  POWER_UP_BY_ID,
  totalMaxCost,
} from './meta';

// 1. Endless escalation: the difficulty TREND never flattens (individual waves vary by design)
{
  const windowAvg = (from: number, to: number, pick: (w: number) => number) => {
    let sum = 0;
    for (let w = from; w <= to; w++) sum += pick(w);
    return sum / (to - from + 1);
  };
  const scaleOf = (w: number) => getWaveConfig(w).statScale;
  const budgetOf = (w: number) => getWaveConfig(w).budget;

  let prevScaleAvg = 0;
  for (let start = 1; start <= 36; start += 4) {
    const end = start + 3;
    const scaleAvg = windowAvg(start, end, scaleOf);
    assert.ok(scaleAvg > prevScaleAvg, `waves ${start}-${end} must be tougher than the previous band`);
    prevScaleAvg = scaleAvg;
  }

  // Baseline (skirmish) waves carry the true curve: density & cap must rise every time.
  const skirmish = Array.from({ length: 40 }, (_, i) => i + 1).filter(
    (w) => getWaveConfig(w).kind === 'skirmish'
  );
  assert.ok(skirmish.length >= 12, 'there must be plenty of baseline waves to judge the curve');
  let prevBudget = 0;
  let prevAlive = 0;
  let prevScale = 0;
  for (const w of skirmish) {
    const cfg = getWaveConfig(w);
    assert.ok(cfg.budget > prevBudget, `skirmish wave ${w} must field more enemies`);
    assert.ok(cfg.maxAlive >= prevAlive, `skirmish wave ${w} must raise the alive cap`);
    assert.ok(cfg.statScale > prevScale, `skirmish wave ${w} must hit harder`);
    prevBudget = cfg.budget;
    prevAlive = cfg.maxAlive;
    prevScale = cfg.statScale;
  }

  // Peak pressure per 10-wave block must also climb (hordes/bosses included).
  let prevPeak = 0;
  for (let start = 1; start <= 40; start += 10) {
    let peak = 0;
    for (let w = start; w < start + 10; w++) peak = Math.max(peak, budgetOf(w));
    assert.ok(peak > prevPeak, `waves ${start}-${start + 9} must peak higher than the previous block`);
    prevPeak = peak;
  }

  for (let w = 1; w <= 40; w++) {
    const cfg = getWaveConfig(w);
    assert.equal(cfg.wave, w);
    assert.ok(cfg.duration >= 20, 'waves must never become impossibly short');
    assert.ok(cfg.spawnInterval >= 0.6, 'spawn interval must stay playable');
    assert.ok(cfg.maxAlive <= 30, 'alive cap must stay inside the arena');
    assert.ok(cfg.budget >= 3, 'every wave must actually field enemies');
  }

  // Late waves must be dramatically harder than early ones (compare bands, not single waves:
  // boss waves deliberately field fewer but far deadlier bodies).
  const earlyBand = [1, 2, 3, 4];
  const lateBand = [28, 29, 30, 31];
  const peak = (band: number[], pick: (w: number) => number) =>
    Math.max(...band.map(pick));
  assert.ok(
    windowAvg(28, 31, scaleOf) > windowAvg(1, 4, scaleOf) * 6,
    'late waves must be far deadlier'
  );
  assert.ok(peak(lateBand, budgetOf) > peak(earlyBand, budgetOf) * 3, 'late waves must be far denser');
  // Elite density on baseline waves (elite waves are always 100% by design)
  const skirmishElite = (band: number[]) =>
    Math.max(
      ...band
        .filter((w) => getWaveConfig(w).kind === 'skirmish')
        .map((w) => getWaveConfig(w).eliteChance)
    );
  const earlyElite = skirmishElite([1, 3, 6, 7, 9]);
  const lateElite = skirmishElite([28, 31, 33, 34, 37, 39]);
  assert.ok(lateElite > earlyElite * 1.7, 'late baseline waves must field far more elites');
  assert.ok(lateElite >= 0.6, 'late waves should be mostly elites');
  assert.ok(earlyElite < 0.4, 'the opening waves must stay readable');
  assert.ok(
    peak(lateBand, (w) => getWaveConfig(w).affixCount) >= 3,
    'late elites must stack several affixes'
  );
}

// 2. Wave variety: boss every 5th, and horde/elite/assault rhythms exist
{
  for (let w = 5; w <= 40; w += 5) {
    assert.equal(getWaveConfig(w).kind, 'boss', `wave ${w} must be a boss wave`);
    assert.equal(getWaveConfig(w).bossWave, true);
  }
  const kinds = new Set(Array.from({ length: 30 }, (_, i) => getWaveConfig(i + 1).kind));
  assert.ok(kinds.has('horde') && kinds.has('elite') && kinds.has('assault') && kinds.has('skirmish'));
  assert.equal(toRoman(4), 'IV');
  assert.equal(toRoman(15), 'XV');
}

// 3. Affix unlocks widen over time and rolls stay inside the pool
{
  assert.deepEqual(getWaveAffixPool(1), []);
  assert.ok(getWaveAffixPool(20).length >= 7);
  const cfg = getWaveConfig(24);
  const rolled = rollAffixes(cfg);
  assert.ok(rolled.length >= 1 && rolled.length <= cfg.affixCount);
  for (const id of rolled) {
    assert.ok(cfg.affixPool.includes(id));
    assert.ok(Boolean(AFFIXES[id]), 'every affix must have a definition');
  }
  const unique = new Set(rolled);
  assert.equal(unique.size, rolled.length, 'affixes must not duplicate on one elite');
}

// 4. Bosses scale with the wave and pay accordingly
{
  const b5 = getBossStats(5);
  const b25 = getBossStats(25);
  assert.ok(b25.hp > b5.hp * 5);
  assert.ok(b25.damage > b5.damage);
  assert.ok(b25.denarii > b5.denarii);
  assert.ok(b5.name.length > 0);
}

// 5. Laurels reward deep runs, and never pay zero
{
  const small = computeRunLaurels({
    wave: 1,
    kills: 2,
    level: 1,
    renown: 20,
    contracts: 0,
    bossKills: 0,
    spectatorsTossed: 0,
    backstabs: 0,
    survivedSeconds: 30,
  });
  const big = computeRunLaurels({
    wave: 22,
    kills: 260,
    level: 14,
    renown: 6200,
    contracts: 9,
    bossKills: 4,
    spectatorsTossed: 7,
    backstabs: 48,
    survivedSeconds: 780,
  });
  assert.ok(small >= 10);
  assert.ok(big > small * 12, 'deep runs must be worth far more laurels');
}

// 6. Barracks economy: costs climb, purchases gate on laurels, stats apply
{
  const might = POWER_UP_BY_ID.might;
  assert.equal(powerUpCost(might, 0), might.baseCost);
  assert.ok(powerUpCost(might, 1) > powerUpCost(might, 0));
  assert.equal(powerUpCost(might, might.maxLevel), Infinity);

  const broke: typeof EMPTY_META = { ...EMPTY_META, levels: {} };
  const denied = buyPowerUp(broke, 'might');
  assert.equal(denied.ok, false, 'cannot buy without laurels');

  const rich = { ...broke, laurels: 5000 };
  let save = rich;
  for (let i = 0; i < might.maxLevel; i++) {
    const res = buyPowerUp(save, 'might');
    assert.equal(res.ok, true);
    save = res.save;
  }
  assert.equal(save.levels.might, might.maxLevel);
  const after = buyPowerUp(save, 'might');
  assert.equal(after.ok, false, 'cannot exceed max level');

  const stats = computeMetaStats(save);
  assert.ok(Math.abs(stats.damageMult - (1 + might.maxLevel * 0.06)) < 1e-9);
  assert.ok(save.laurels < rich.laurels, 'laurels must be spent');

  // Phoenix & Veteran's Arms are unique one-level legendaries
  const phoenix = POWER_UP_BY_ID.phoenix;
  assert.equal(phoenix.maxLevel, 1);
  const withPhoenix = buyPowerUp({ ...EMPTY_META, levels: {}, laurels: 999 }, 'phoenix');
  assert.equal(withPhoenix.ok, true);
  assert.equal(computeMetaStats(withPhoenix.save).reviveCharges, 1);
  const arms = buyPowerUp({ ...EMPTY_META, levels: {}, laurels: 999 }, 'arms');
  assert.equal(computeMetaStats(arms.save).extraStartWeapon, 'great_falx');

  assert.ok(totalMaxCost() > 5000, 'maxing everything should be a long chase');
  assert.ok(POWER_UPS.length >= 15, 'a full barracks roster');
}

console.log('ALL WAVE & META PROGRESSION TESTS PASSED!');
