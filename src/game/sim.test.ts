/**
 * Headless gameplay simulation. WebGL is unavailable in this sandbox, so these
 * tests drive the real combat rules directly: backstabs, shove momentum,
 * wall slams, grab/throw physics, spectator drafting, weapon identity and upgrades.
 */
import assert from 'node:assert/strict';
import {
  computeThrowVelocity,
  findBestGrabTarget,
  isBackstab,
  promoteSpectatorToFighter,
  resolveArenaWallCollision,
  resolveFighterCollision,
  ARENA_RADIUS,
  RayLike,
} from './physics';
import fs from 'node:fs';
import path from 'node:path';
import { FighterState, PlayerProgression, SpectatorState } from './types';
import { EMPTY_INPUT } from './net';
import { resolveGrade, bloomForImpact, MAX_BLOOM_STRENGTH, MIN_BLOOM_THRESHOLD, GRADE_PRESETS } from './graphics';
import { isPerfectParry } from './physics';
import {
  applyUpgradeToProgression,
  buildUpgradeChoices,
  SPECTATOR_ROLES,
  WEAPONS,
} from './catalog';

function fighter(over: Partial<FighterState> = {}): FighterState {
  return {
    id: over.id ?? 'e1',
    isPlayer: false,
    faction: 'enemy',
    archetype: 'legionary',
    name: 'Test',
    x: 0, y: 0, z: 0,
    vx: 0, vy: 0, vz: 0,
    radius: 0.7, mass: 1, facing: 0,
    hp: 100, maxHp: 100, damage: 10, moveSpeed: 5, shielded: false,
    attackCooldown: 0, windupTimer: 0, windupTotal: 0, windupType: 'none',
    pendingAttackRange: 0, pendingAttackArc: 0,
    stunTimer: 0, slowTimer: 0, stunResist: 0, invulnTimer: 0,
    attackSpeedMult: 1, attackAnimTimer: 0, hitFlashTimer: 0,
    scale: 1,
    ...over,
  } as FighterState;
}

function spectator(over: Partial<SpectatorState> = {}): SpectatorState {
  return {
    id: 's1', x: 0, y: 2, z: 0,
    baseX: 0, baseY: 2, baseZ: 0,
    tierIndex: 0, angle: 0, seatRadius: 24,
    role: 'pleb', tunicColor: 0xffffff, accentColor: 0,
    bobPhase: 0, cheerBoost: 0, isGrabbed: false, isThrownToArena: false,
    vx: 0, vy: 0, vz: 0, radius: 0.6,
    ...over,
  };
}

function rayTo(x: number, y: number, z: number): RayLike {
  const origin = { x: 0, y: 40, z: 0 };
  const dir = { x, y: y - 40, z };
  const len = Math.hypot(dir.x, dir.y, dir.z);
  return { origin, direction: { x: dir.x / len, y: dir.y / len, z: dir.z / len } };
}

function freshProgression(): PlayerProgression {
  return {
    level: 1, xp: 0, xpToNext: 100, kills: 0, greenCounters: 0, wallSlams: 0,
    backstabs: 0, brazierSlams: 0, spectatorsTossed: 0, renown: 0, denarii: 0,
    unlockedWeapons: ['gladius'], equippedWeapon: 'gladius',
    weaponRanks: { gladius: 1, trident: 1, twin_blades: 1, war_hammer: 1, great_falx: 1 },
    shieldBashTier: 0, dashTier: 0, dashMaxCharges: 1, counterTier: 0,
    unlockedAbilities: [], abilitySlots: { e: null, r: null },
    passives: {
      bonusMaxHp: 0, killHealBonus: 0, damageMult: 1, shoveMult: 1, moveSpeedMult: 1,
      lifestealPct: 0, cooldownMult: 1, backstabBonus: 0,
      conscriptPowerMult: 0, summonCostMult: 1, conscriptKillHeal: 0,
      conscriptLifesteal: 0, bloodPact: false, conscriptDiscipline: false,
      rageGainMult: 1, berserkDurationBonus: 0, berserkBuffsAllies: false,
      unendingWrath: false, grabCooldownMult: 1, shoveDamageMult: 1,
      specialMult: 1,
    },
    appliedUpgradeIds: {},
  };
}

/* ---- backstab geometry ---- */
{
  assert.equal(isBackstab(0, -2, 0, 0, 0), true, 'behind a target facing +z');
  assert.equal(isBackstab(0, 2, 0, 0, 0), false, 'in front of target');
  assert.equal(isBackstab(1.4, -1.4, 0, 0, 0), true, 'flank inside rear arc');
  assert.equal(isBackstab(0, 0, 0, 0, 0), false, 'overlapping is not a backstab');
}

/* ---- shove momentum, mass and wall slams ---- */
{
  const a = fighter({ vx: 16, mass: 1.4 });
  const b = fighter({ id: 'b', x: 1.1, mass: 1.0 });
  const impact = resolveFighterCollision(a, b);
  assert.ok(impact > 9);
  assert.ok(b.vx > 8, 'target shoved forward');
  assert.ok(Math.hypot(b.x - a.x, b.z - a.z) >= a.radius + b.radius - 1e-4, 'bodies separate');

  const heavy = fighter({ id: 'h', mass: 3, vx: 10 });
  const light = fighter({ id: 'l', x: 1.2, mass: 0.8 });
  resolveFighterCollision(heavy, light);
  assert.ok(light.vx > heavy.vx, 'lighter body receives more forward velocity');

  const fast = fighter({ x: ARENA_RADIUS - 0.2, vx: 19 });
  assert.equal(resolveArenaWallCollision(fast).slammed, true);
  assert.ok(fast.x <= ARENA_RADIUS - fast.radius + 1e-4, 'kept inside arena');
  assert.equal(
    resolveArenaWallCollision(fighter({ x: ARENA_RADIUS - 0.2, vx: 4 })).slammed,
    false,
    'slow contact is not a slam'
  );
}

/* ---- throw velocity ---- */
{
  const v = computeThrowVelocity(6, -4, 0.016);
  assert.ok(Math.hypot(v.vx, v.vz) <= 30.01, 'clamped');
  assert.ok(Math.hypot(computeThrowVelocity(0.02, 0.01, 0.05).vx, computeThrowVelocity(0.02, 0.01, 0.05).vz) < 1, 'gentle drags stay gentle');
  assert.equal(Math.hypot(computeThrowVelocity(0, 0, 0).vx, computeThrowVelocity(0, 0, 0).vz), 0, 'no drag no throw');
}

/* ---- grabbing: nearest target, range, spectators ---- */
{
  const player = fighter({ id: 'p', isPlayer: true, faction: 'player' });
  const near = fighter({ id: 'near', x: 2, z: 0 });
  const far = fighter({ id: 'far', x: 14, z: 0 });
  const opts = {
    allowEnemyFighters: true,
    allowSpectators: true,
    origin: { x: 0, z: 0 },
    fighterRange: 5,
    spectatorRange: 4,
  };
  const nearPick = findBestGrabTarget(rayTo(2, 1, 0), [player, near, far], [], opts);
  assert.equal(nearPick?.targetId, 'near');
  assert.equal(nearPick?.inRange, true);
  assert.equal(findBestGrabTarget(rayTo(14, 1, 0), [player, far], [], opts)?.inRange, false, 'too far to grab');
  assert.equal(findBestGrabTarget(rayTo(14, 1, 0), [player, far], [], { ...opts, allowEnemyFighters: false, allowSpectators: false }), null, 'nothing allowed');

  const spec = spectator({ id: 's1', x: 1, z: 0 });
  const pick = findBestGrabTarget(rayTo(1, 2.85, 0), [], [spec], opts);
  assert.equal(pick?.targetType, 'spectator');
  assert.equal(pick?.targetId, 's1');
  assert.equal(pick?.inRange, true);
}

/* ---- spectator drafting scales with role and upgrades ---- */
{
  for (const role of Object.keys(SPECTATOR_ROLES) as (keyof typeof SPECTATOR_ROLES)[]) {
    const f = promoteSpectatorToFighter(spectator({ role }), 'c1', 1);
    assert.ok(f.maxHp > 0 && f.damage > 0, `${role} converts into a real fighter`);
    const boosted = promoteSpectatorToFighter(spectator({ role }), 'c2', 2, 1.3, true);
    assert.ok(boosted.maxHp > f.maxHp, 'higher scale and power mult increase hp');
  }
  const sen = SPECTATOR_ROLES.senator;
  const pleb = SPECTATOR_ROLES.pleb;
  assert.ok(sen.cost > pleb.cost, 'stronger spectators cost more');
  assert.ok(sen.hp > pleb.hp, 'stronger spectators are tougher');
}

/* ---- weapons keep their identities ---- */
{
  const damages = Object.values(WEAPONS).map((w) => w.damage);
  assert.equal(new Set(damages).size, damages.length, 'each weapon has its own damage');
  assert.ok(WEAPONS.war_hammer.shoveForce > WEAPONS.gladius.shoveForce * 1.8, 'hammer shoves hardest');
  assert.ok(WEAPONS.trident.range > WEAPONS.gladius.range, 'trident has reach');
  assert.ok(WEAPONS.twin_blades.cooldown < WEAPONS.gladius.cooldown, 'twin blades are fastest');
  assert.ok(WEAPONS.great_falx.bleedDps > 0, 'falx bleeds');
  for (const w of Object.values(WEAPONS)) {
    assert.ok(w.cooldown > 0 && w.damage > 0 && w.range > 0);
    assert.ok(w.arcDeg > 0 && w.arcDeg <= 360);
  }
}

/* ---- upgrades apply real, bounded effects ---- */
{
  const prog = freshProgression();
  const choices = buildUpgradeChoices(prog);
  assert.ok(choices.length >= 1);
  assert.ok(choices.some((c) => c.weaponId), 'weapon options offered');

  const bash = choices.find((c) => c.id.startsWith('bash_tier'));
  if (bash) {
    applyUpgradeToProgression(prog, bash);
    assert.ok(prog.shieldBashTier >= 1, 'bash upgrade grants stun tier');
  }
  const counter = choices.find((c) => c.id.startsWith('counter_tier'));
  if (counter) {
    const before = prog.counterTier;
    applyUpgradeToProgression(prog, counter);
    assert.equal(prog.counterTier, before + 1);
  }
}

console.log('ALL HEADLESS COMBAT SIMULATION TESTS PASSED!');

/* ---- multiplayer input parity: every host action has a guest channel ---- */
{
  const input = { ...EMPTY_INPUT };
  for (const key of [
    'attack', 'block', 'bash', 'dash', 'shove', 'grab',
    'berserk', 'abilityE', 'abilityR', 'summon',
  ]) {
    assert.equal(typeof (input as Record<string, unknown>)[key], 'boolean', `guest channel ${key} must exist`);
    assert.equal((input as Record<string, unknown>)[key], false, `${key} defaults to released`);
  }
  assert.equal(input.weapon, null, 'no weapon swap by default');
  assert.equal(input.aimZ, 1, 'default aim points forward');
}

/* ---- REGRESSION: bloom must never blow out, VFX must decay ---- */
{

  for (const key of Object.keys(GRADE_PRESETS)) {
    const g = resolveGrade(GRADE_PRESETS[key]);
    assert.ok(g.bloomStrength <= MAX_BLOOM_STRENGTH, `${key}: bloom capped`);
    assert.ok(g.bloomThreshold >= MIN_BLOOM_THRESHOLD, `${key}: threshold must exclude sunlit sand`);
    assert.ok(g.tintStrength <= 0.08);
  }
  // Absurd user presets are clamped too
  const wild = resolveGrade({ bloomStrength: 99, bloomThreshold: -3, tintStrength: 5, grain: 2 });
  assert.equal(wild.bloomStrength, MAX_BLOOM_STRENGTH);
  assert.equal(wild.bloomThreshold, MIN_BLOOM_THRESHOLD);
  assert.ok(wild.tintStrength <= 0.08 && wild.grain <= 0.08);

  // Impact flares are bounded no matter how many hits land in one frame
  for (let punch = 0; punch <= 20; punch++) {
    assert.ok(bloomForImpact(0.22, punch) <= MAX_BLOOM_STRENGTH);
  }
  assert.ok(bloomForImpact(0.22, 1) > bloomForImpact(0.22, 0));
  assert.equal(bloomForImpact(0.22, -1), 0.22);

  // The exact bug from the screenshot: pooled VFX were never ticked on the host.
  // The loop must call fx.update every frame (now slow-mo aware) before rendering.
  const engine = fs.readFileSync(path.join(process.cwd(), 'src/game/engine.ts'), 'utf8');
  const fxCall = engine.indexOf('this.fx.update(');
  assert.ok(fxCall >= 0, 'host render loop MUST age pooled particles/ribbons/decals every frame');
  assert.ok(
    fxCall < engine.indexOf('this.pipeline.render(rawDt)'),
    'effects must update before rendering'
  );
  // Slow-motion finisher must scale the simulation, not freeze it.
  assert.ok(engine.includes('this.stepSimulation(rawDt * simScale)'), 'slow-mo scales sim dt');
}

/* ---- perfect parry timing window ---- */
{
  assert.equal(isPerfectParry(0.3, 0), true, 'shield raised 0.06s ago, frontal hit');
  assert.equal(isPerfectParry(0.1, 0), false, 'held too long, no perfect parry');
  assert.equal(isPerfectParry(0, 0), false, 'no fresh block press');
  assert.equal(isPerfectParry(0.3, Math.PI), false, 'hit from behind is not parried');
  assert.equal(isPerfectParry(0.3, 1.2), true, 'wide frontal arc still counts');
}

console.log('ALL VISUAL SAFETY & GAMEPLAY REGRESSION TESTS PASSED!');
