import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  GREEN_WINDUP_SECONDS,
  GUARANTEED_GREEN_TWO_WAVE,
  GUARANTEED_GREEN_WAVE,
  NORMAL_WINDUP_SECONDS,
  SAGITTARIUS_GREEN_CHANCE,
  pickRicochetTargets,
  planVolley,
  volleyAngles,
  volleySize,
  planArcherAttack,
  archerRecovery,
  multiShotChance,
  multiShotCount,
  SINGLE_GREEN_CHANCE,
  SINGLE_WINDUP_SECONDS,
  MULTI_WINDUP_SECONDS,
  MULTI_UNLOCK_WAVE,
} from './ranged';
import { DEMO_ALL_LOCATIONS, isLocationUnlocked, LOCATIONS } from './locations';
import { getWaveConfig } from './waves';
import { sampleCast, sampleSwing, SWING_PROFILES, CAST_PROFILES } from './weaponAnim';
import { WeaponId } from './types';

// 1. DEMO: every arena is selectable even with an empty save
{
  assert.equal(DEMO_ALL_LOCATIONS, true);
  const empty = { conquered: [] };
  for (const loc of LOCATIONS) {
    assert.equal(isLocationUnlocked(loc.id, empty), true, `${loc.id} must be open in the demo`);
  }
}

// 2. GREEN telegraph is long enough to react
{
  assert.equal(SAGITTARIUS_GREEN_CHANCE, 0.35);
  assert.ok(GREEN_WINDUP_SECONDS >= 1.0, 'green telegraph must last at least a second');
  assert.ok(GREEN_WINDUP_SECONDS > NORMAL_WINDUP_SECONDS * 2, 'green must be much slower than a normal strike');
}

// 3. Volley: 35% base, guaranteed green on later waves, guaranteed 2 on very late
{
  let greenCount = 0;
  for (let i = 0; i < 4000; i++) {
    if (planVolley(1, 1, 0.35, () => (i % 1000) / 1000).green[0]) greenCount++;
  }
  assert.ok(Math.abs(greenCount / 4000 - 0.35) < 0.02, 'single arrow respects 35%');

  // With a hostile RNG (never green) the guarantee must still kick in
  const never = () => 0.999;
  const early = planVolley(3, 1, 0.35, never);
  assert.equal(early.green.includes(true), false, 'no guarantee on early waves');
  const mid = planVolley(3, GUARANTEED_GREEN_WAVE, 0.35, never);
  assert.equal(mid.green.filter(Boolean).length, 1, 'exactly one guaranteed green at wave 5');
  assert.equal(mid.guaranteed, true);
  const late = planVolley(5, GUARANTEED_GREEN_TWO_WAVE, 0.35, never);
  assert.ok(late.green.filter(Boolean).length >= 2, 'two guaranteed greens on very late waves');

  // Guarantee never applies to a single arrow
  assert.equal(planVolley(1, 30, 0.35, never).green.filter(Boolean).length, 0);
}

// 4. Volley size and fan angles
{
  assert.equal(volleySize(1), 1);
  assert.equal(volleySize(4), 3);
  assert.equal(volleySize(14), 5);
  assert.ok(volleySize(20) >= volleySize(10));
  const angles = volleyAngles(0.5, 5, 0.16);
  assert.equal(angles.length, 5);
  assert.ok(angles[0] < angles[2] && angles[2] < angles[4], 'fan is ordered');
  assert.ok(Math.abs((angles[0] + angles[4]) / 2 - 0.5) < 1e-6, 'fan is centred on aim');
}

// 5. Reflected green arrows fly to the NEAREST enemies
{
  const fighters = [
    { id: 'far', x: 12, z: 0, faction: 'enemy', hp: 50, isPlayer: false },
    { id: 'near', x: 2, z: 1, faction: 'enemy', hp: 50, isPlayer: false },
    { id: 'mid', x: 5, z: 0, faction: 'enemy', hp: 50, isPlayer: false },
    { id: 'dead', x: 1, z: 0, faction: 'enemy', hp: 0, isPlayer: false },
    { id: 'ally', x: 0.5, z: 0, faction: 'conscript', hp: 50, isPlayer: false },
    { id: 'player', x: 0, z: 0, faction: 'player', hp: 100, isPlayer: true },
  ];
  const targets = pickRicochetTargets(0, 0, fighters, null, 3);
  assert.deepEqual(targets.map((t) => t.id), ['near', 'mid', 'far']);
  const excluded = pickRicochetTargets(0, 0, fighters, 'near', 2);
  assert.deepEqual(excluded.map((t) => t.id), ['mid', 'far']);
}

// 6. Weapon-specific swing timelines & ability cast animations
{
  const ids: WeaponId[] = ['gladius', 'trident', 'twin_blades', 'war_hammer', 'great_falx'];
  const signatures = new Set<string>();
  for (const id of ids) {
    const p = SWING_PROFILES[id];
    assert.ok(p.duration > 0 && p.anticipation > 0 && p.anticipation < 1);
    const idle = sampleSwing(id, -1);
    assert.equal(idle.pitch, 0);
    const windup = sampleSwing(id, p.duration * p.anticipation * 0.95);
    const strike = sampleSwing(id, p.duration * (p.anticipation + (1 - p.anticipation) * 0.4));
    assert.ok(windup.pitch !== strike.pitch, `${id}: strike must differ from windup`);
    assert.ok(strike.trail > windup.trail, `${id}: trail appears on the strike`);
    assert.equal(sampleSwing(id, p.duration + 1).pitch, 0, `${id}: returns to idle`);
    signatures.add(`${strike.pitch.toFixed(2)}|${strike.yaw.toFixed(2)}|${strike.lunge.toFixed(2)}`);
  }
  assert.equal(signatures.size, ids.length, 'every weapon must have a distinct strike pose');
  assert.ok(SWING_PROFILES.trident.strike.lunge > SWING_PROFILES.gladius.strike.lunge, 'trident thrusts');
  assert.ok(SWING_PROFILES.war_hammer.duration > SWING_PROFILES.twin_blades.duration * 2, 'hammer is slow');

  for (const [id, profile] of Object.entries(CAST_PROFILES)) {
    const mid = sampleCast(id as keyof typeof CAST_PROFILES, profile.duration / 2);
    assert.ok(mid.raise > 0, `${id}: arms raise during cast`);
    assert.equal(sampleCast(id as keyof typeof CAST_PROFILES, profile.duration + 1).spin, 0);
  }
  assert.ok(Math.abs(sampleCast('whirlwind', CAST_PROFILES.whirlwind.duration).spin - Math.PI * 2) < 1e-6,
    'whirlwind completes a full spin');
  assert.ok(sampleCast('war_cry', CAST_PROFILES.war_cry.duration / 2).hop > 0);
}

console.log('ALL RANGED / GREEN / ANIMATION TESTS PASSED!');

// 7. The new ranged archetype actually enters the wave roster, and the engine
//    uses the long telegraph for both melee GREEN and volley windups.
{

  assert.equal(getWaveConfig(1).composition.includes('sagittarius'), false, 'wave 1 is melee-only');
  assert.ok(getWaveConfig(3).composition.includes('sagittarius'), 'archers appear on wave 3');
  assert.ok(getWaveConfig(12).composition.filter((a) => a === 'sagittarius').length >= 2,
    'late waves field multiple archers');

  const engine = fs.readFileSync(path.join(process.cwd(), 'src/game/engine.ts'), 'utf8');
  assert.ok(engine.includes('GREEN_WINDUP_SECONDS'), 'engine uses the long green telegraph');
  assert.ok(engine.includes("f.windupType = 'volley'"), 'ranged enemies have a volley windup');
  assert.ok(engine.includes('reflectGreenArrow'), 'green arrows can be reflected');
  assert.ok(engine.includes('ricochetLeft'), 'reflected arrows chain to nearby enemies');
}
console.log('ALL ROSTER & ENGINE INTEGRATION TESTS PASSED!');

// 8. Archer firing modes: quick single shots (rarely green) vs. slow multishots (always one green).
{
  const seeded = (seed: number) => {
    let s = seed;
    return () => {
      s = (s * 1664525 + 1013904223) % 4294967296;
      return s / 4294967296;
    };
  };

  // Multishot: at least one green arrow in EVERY roll, on every wave, with every seed.
  for (let wave = 1; wave <= 30; wave++) {
    for (let seed = 1; seed <= 200; seed++) {
      const plan = planArcherAttack(wave, seeded(seed), 'multi');
      assert.equal(plan.mode, 'multi');
      assert.equal(plan.count, multiShotCount(wave));
      assert.equal(plan.green.length, plan.count);
      assert.ok(plan.count >= 3, 'a multishot is a real volley');
      assert.ok(plan.green.includes(true), `multishot w${wave}/s${seed} must contain a green arrow`);
      assert.equal(plan.windup, MULTI_WINDUP_SECONDS);
    }
  }
  assert.ok(planArcherAttack(14, seeded(7), 'multi').green.filter(Boolean).length >= 2, 'two greens very late');

  // Single shot: one arrow, mostly red, green only occasionally.
  let greens = 0;
  const N = 4000;
  const rng = seeded(42);
  for (let i = 0; i < N; i++) {
    const plan = planArcherAttack(6, rng, 'single');
    assert.equal(plan.mode, 'single');
    assert.equal(plan.count, 1);
    assert.equal(plan.green.length, 1);
    if (plan.green[0]) {
      greens++;
      assert.ok(plan.windup > SINGLE_WINDUP_SECONDS, 'a green single shot is telegraphed longer');
    } else {
      assert.equal(plan.windup, SINGLE_WINDUP_SECONDS);
    }
  }
  const share = greens / N;
  assert.ok(Math.abs(share - SINGLE_GREEN_CHANCE) < 0.03, `single shots are green about ${SINGLE_GREEN_CHANCE * 100}% of the time (got ${share})`);
  assert.ok(SINGLE_GREEN_CHANCE <= 0.25, 'green single shots stay the exception');

  // The multishot charges clearly longer than any single shot, and costs a longer recovery.
  assert.ok(MULTI_WINDUP_SECONDS > SINGLE_WINDUP_SECONDS * 2);
  assert.ok(archerRecovery('multi') > archerRecovery('single'));

  // Mode selection: no multishots before the unlock wave, then a healthy mix.
  assert.equal(multiShotChance(MULTI_UNLOCK_WAVE - 1), 0);
  for (let seed = 1; seed <= 100; seed++) {
    assert.equal(planArcherAttack(MULTI_UNLOCK_WAVE - 1, seeded(seed)).mode, 'single');
  }
  let multis = 0;
  const mix = seeded(9);
  for (let i = 0; i < 2000; i++) if (planArcherAttack(10, mix).mode === 'multi') multis++;
  assert.ok(multis > 400 && multis < 1400, 'both modes are used in mid-game');

  // The engine wires the modes in.
  const engine = fs.readFileSync(path.join(process.cwd(), 'src/game/engine.ts'), 'utf8');
  assert.ok(engine.includes('planArcherAttack(this.wave)'), 'archers roll a firing mode per attack');
  assert.ok(engine.includes('archerRecovery(mode)'), 'recovery depends on the mode');
}
console.log('ARCHER FIRING MODE TESTS PASSED!');
