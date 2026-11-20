import assert from 'node:assert/strict';
import {
  ARENA_RADIUS,
  BACKSTAB_DAMAGE_MULT,
  computeThrowVelocity,
  findBestGrabTarget,
  findNearestFighter,
  findNearestSpectator,
  intersectRayWithYPlane,
  isBackstab,
  pointToSegmentDistance,
  promoteSpectatorToFighter,
  resolveArenaWallCollision,
  resolveFighterCollision,
} from './physics';
import { FighterState, SpectatorState } from './types';

function makeDummyFighter(overrides: Partial<FighterState>): FighterState {
  return {
    id: 'f1',
    isPlayer: false,
    faction: 'enemy',
    archetype: 'pit_fighter',
    name: 'Pit Fighter',
    x: 0,
    y: 0,
    z: 0,
    vx: 0,
    vy: 0,
    vz: 0,
    radius: 0.85,
    mass: 1.0,
    facing: 0,
    hp: 100,
    maxHp: 100,
    damage: 12,
    moveSpeed: 5,
    shielded: false,
    attackCooldown: 0,
    windupTimer: 0,
    windupTotal: 0.5,
    windupType: 'none',
    pendingAttackRange: 2.5,
    pendingAttackArc: 90,
    pendingDashTargetX: 0,
    pendingDashTargetZ: 0,
    stunTimer: 0,
    slowTimer: 0,
    bleedTimer: 0,
    bleedDps: 0,
    invulnTimer: 0,
    blocking: false,
    blockStartTimer: 0,
    bashCooldown: 0,
    dashCooldown: 0,
    dashCharges: 0,
    dashActiveTimer: 0,
    dashHitIds: new Set(),
    abilityECooldown: 0,
    abilityRCooldown: 0,
    warCryTimer: 0,
    comboStep: 0,
    aiOrbitDir: 1,
    aiStrafeTimer: 1,
    aiDodgeCooldown: 1,
    aiAbilityCooldown: 2,
    isGrabbed: false,
    grabThrowArmed: false,
    lastShovedByPlayerTimer: 0,
    hitFlashTimer: 0,
    counterGlowTimer: 0,
    rallyTimer: 0,
    berserkTimer: 0,
    exhaustTimer: 0,
    shoveImpactArmed: false,
    taunt: false,
    affixes: [],
    isBoss: false,
    stunResist: false,
    burning: false,
    denariiValue: 10,
    lastDamagedBy: 'player',
    xpValue: 25,
    healValue: 14,
    colorPrimary: 0xffffff,
    colorPlume: 0xff0000,
    scale: 1,
    ...overrides,
  };
}

// 1. Test grabbing a gladiator in the arena via overhead mouse ray
{
  const player = makeDummyFighter({ id: 'player', isPlayer: true, faction: 'player', x: -5, z: 0 });
  const enemy = makeDummyFighter({ id: 'enemy_1', name: 'Murmillo', x: 3.0, y: 0, z: -2.0 });

  // Overhead camera at (0, 26, 12) pointing at enemy torso (3.0, 1.05, -2.0)
  const origin = { x: 0, y: 26, z: 12 };
  const dirRaw = { x: 3.0 - origin.x, y: 1.05 - origin.y, z: -2.0 - origin.z };
  const len = Math.hypot(dirRaw.x, dirRaw.y, dirRaw.z);
  const ray = {
    origin,
    direction: { x: dirRaw.x / len, y: dirRaw.y / len, z: dirRaw.z / len },
  };

  const hit = findBestGrabTarget(ray, [player, enemy], [], {
    allowEnemyFighters: true,
    allowSpectators: true,
  });

  assert.ok(hit, 'Expected to hit enemy gladiator');
  assert.equal(hit.targetType, 'fighter');
  assert.equal(hit.targetId, 'enemy_1');
  assert.ok(hit.perpDistance < 0.05);
}

// 2. Test grabbing a spectator seated in the elevated Colosseum stands
{
  const spec: SpectatorState = {
    id: 'spec_42',
    x: 24.5,
    y: 6.2,
    z: -4.0,
    baseX: 24.5,
    baseY: 6.2,
    baseZ: -4.0,
    tierIndex: 1,
    angle: -0.16,
    seatRadius: 24.8,
    role: 'senator',
    tunicColor: 0xfef3c7,
    accentColor: 0x9333ea,
    bobPhase: 0,
    cheerBoost: 0,
    isGrabbed: false,
    isThrownToArena: false,
    vx: 0,
    vy: 0,
    vz: 0,
    radius: 0.65,
  };

  const origin = { x: 0, y: 28, z: 14 };
  const targetCenter = { x: spec.x, y: spec.y + 0.85, z: spec.z };
  const dirRaw = {
    x: targetCenter.x - origin.x,
    y: targetCenter.y - origin.y,
    z: targetCenter.z - origin.z,
  };
  const len = Math.hypot(dirRaw.x, dirRaw.y, dirRaw.z);
  const ray = {
    origin,
    direction: { x: dirRaw.x / len, y: dirRaw.y / len, z: dirRaw.z / len },
  };

  const hit = findBestGrabTarget(ray, [], [spec], {
    allowEnemyFighters: false,
    allowSpectators: true,
  });

  assert.ok(hit, 'Expected to hit spectator in the stands');
  assert.equal(hit.targetType, 'spectator');
  assert.equal(hit.targetId, 'spec_42');
  assert.equal(hit.label, 'Senator');
  assert.equal(hit.inRange, true, 'No range origin supplied → always in range');
}

// 3. Test ray-plane intersection while dragging at y = 3.8 & throw velocity clamping
{
  const ray = { origin: { x: 0, y: 26, z: 12 }, direction: { x: 0.2, y: -0.9, z: -0.35 } };
  const hitPoint = intersectRayWithYPlane(ray, 3.8);
  assert.ok(hitPoint, 'Ray should intersect drag plane y=3.8');
  assert.equal(Math.round(hitPoint.y * 100) / 100, 3.8);

  const vel = computeThrowVelocity(4.0, -3.0, 0.016, 30);
  const speed = Math.hypot(vel.vx, vel.vz);
  assert.ok(speed > 10 && speed <= 30.001, 'Throw velocity should be substantial and clamped <= 30');
}

// 4. Test spectator dropped inside arena converts into active FighterState
{
  const spec: SpectatorState = {
    id: 'spec_7',
    x: 4.5,
    y: 0,
    z: 2.0,
    baseX: 25,
    baseY: 5,
    baseZ: 0,
    tierIndex: 0,
    angle: 0,
    seatRadius: 25,
    role: 'veteran',
    tunicColor: 0x991b1b,
    accentColor: 0xf59e0b,
    bobPhase: 0,
    cheerBoost: 0,
    isGrabbed: false,
    isThrownToArena: true,
    vx: 10,
    vy: 0,
    vz: -5,
    radius: 0.65,
  };
  const fighter = promoteSpectatorToFighter(spec, 'conscript_1', 1.2);
  assert.equal(fighter.faction, 'conscript');
  assert.equal(fighter.archetype, 'conscript_veteran');
  assert.ok(fighter.hp >= 100);
  assert.equal(fighter.shielded, true);
  assert.ok(Math.hypot(fighter.x, fighter.z) < ARENA_RADIUS);

  // Paid recruits scale with ally upgrades & discipline
  const drilled = promoteSpectatorToFighter(spec, 'conscript_2', 1.2, 1.35, true);
  assert.ok(drilled.hp > fighter.hp * 1.3, 'Drilled + disciplined recruit should be far tougher');
  assert.ok(drilled.damage > fighter.damage, 'Drilled recruit should hit harder');
}

// 4b. Close-range grab gating: the same ray hit is flagged out of range when the player is far
{
  const enemy = makeDummyFighter({ id: 'far_enemy', x: 6, z: 0 });
  const origin = { x: 6, y: 20, z: 10 };
  const dirRaw = { x: 0, y: 1.05 - 20, z: -10 };
  const len = Math.hypot(dirRaw.x, dirRaw.y, dirRaw.z);
  const ray = { origin, direction: { x: dirRaw.x / len, y: dirRaw.y / len, z: dirRaw.z / len } };

  const nearHit = findBestGrabTarget(ray, [enemy], [], {
    allowEnemyFighters: true,
    allowSpectators: false,
    origin: { x: 4.5, z: 0 },
    fighterRange: 3.8,
  });
  assert.ok(nearHit && nearHit.inRange, 'Enemy 1.5m from the player should be grabbable');

  const farHit = findBestGrabTarget(ray, [enemy], [], {
    allowEnemyFighters: true,
    allowSpectators: false,
    origin: { x: -8, z: 0 },
    fighterRange: 3.8,
  });
  assert.ok(farHit && !farHit.inRange, 'Enemy 14m away must be reported but flagged out of range');
  assert.ok(farHit.distance > 13);

  // Nearest-body helpers power the G tap/hold and T summon
  const ally = makeDummyFighter({ id: 'ally', faction: 'conscript', x: 1.2, z: 0.5 });
  const nearest = findNearestFighter(0, 0, [enemy, ally], 3.4, (f) => !f.isPlayer && f.hp > 0);
  assert.equal(nearest?.id, 'ally', 'Shove should pick the closest body regardless of faction');

  const seated: SpectatorState = {
    id: 'spec_near',
    x: 22,
    y: 3.5,
    z: 0,
    baseX: 22,
    baseY: 3.5,
    baseZ: 0,
    tierIndex: 0,
    angle: 0,
    seatRadius: 22,
    role: 'pleb',
    tunicColor: 0,
    accentColor: 0,
    bobPhase: 0,
    cheerBoost: 0,
    isGrabbed: false,
    isThrownToArena: false,
    vx: 0,
    vy: 0,
    vz: 0,
    radius: 0.65,
  };
  assert.ok(findNearestSpectator(18.5, 0, [seated], 9.0), 'Hugging the wall puts the stands in reach');
  assert.equal(findNearestSpectator(0, 0, [seated], 9.0), null, 'Center of the arena is too far to recruit');
}

// 5. Test shoving collision and Colosseum wall slam detection
{
  const a = makeDummyFighter({ id: 'a', x: 0, z: 0, vx: 16, vz: 0, mass: 1.5 });
  const b = makeDummyFighter({ id: 'b', x: 1.2, z: 0, vx: 0, vz: 0, mass: 1.0 });
  const impact = resolveFighterCollision(a, b);
  assert.ok(impact > 10, 'Shoving collision should exchange strong impulse');
  assert.ok(b.vx > 8, 'Target fighter should receive strong forward shove velocity');

  const wallTarget = makeDummyFighter({
    id: 'wall_victim',
    x: ARENA_RADIUS - 0.3,
    z: 0,
    vx: 18,
    vz: 0,
    radius: 0.85,
  });
  const wallRes = resolveArenaWallCollision(wallTarget, ARENA_RADIUS);
  assert.equal(wallRes.slammed, true, 'High-velocity impact into arena wall should trigger wall slam');
  assert.ok(wallTarget.x <= ARENA_RADIUS - wallTarget.radius + 1e-5);
}

// 6. Backstabs only trigger from the rear arc, with a meaningful damage bonus
{
  // Dummy faces +Z. Attacker south of dummy is behind it.
  assert.equal(isBackstab(0, -2, 0, 0, 0), true);
  // Attacker directly in front should never backstab.
  assert.equal(isBackstab(0, 2, 0, 0, 0), false);
  // Diagonal rear arc is still a backstab.
  assert.equal(isBackstab(1.4, -1.4, 0, 0, 0), true);
  // Diagonal front arc is not.
  assert.equal(isBackstab(1.4, 1.4, 0, 0, 0), false);
  assert.equal(BACKSTAB_DAMAGE_MULT, 1.8);
}

console.log('ALL PHYSICS & GRAB TESTS PASSED!');


// --- Spear charge: swept hit test & wall slide ---
{
  // A target lying on the swept path is hit even when the frame step skips over it.
  assert.ok(pointToSegmentDistance(0, 3, 0, 0, 0, 8) < 1e-9, 'target on path has zero distance');
  assert.ok(Math.abs(pointToSegmentDistance(1, 3, 0, 0, 0, 8) - 1) < 1e-9, 'lateral offset is measured to the segment');
  // Beyond the tip the distance is measured to the end point, not the infinite line.
  assert.ok(Math.abs(pointToSegmentDistance(0, 10, 0, 0, 0, 8) - 2) < 1e-9, 'past the tip uses the end point');
  // Degenerate (zero-length) segment falls back to point distance.
  assert.ok(Math.abs(pointToSegmentDistance(3, 4, 0, 0, 0, 0) - 5) < 1e-9, 'zero-length segment');

  // A dashing player slides along the wall (no bounce back); a normal one still bounces.
  const dashing = makeDummyFighter({ isPlayer: true, x: ARENA_RADIUS, z: 0, vx: 29, vz: 5, dashActiveTimer: 0.2 });
  resolveArenaWallCollision(dashing, ARENA_RADIUS);
  assert.ok(Math.abs(dashing.vx) < 1e-9, 'dash removes only the outward velocity');
  assert.equal(dashing.vz, 5, 'tangential velocity is kept so the charge slides along the wall');

  const walking = makeDummyFighter({ isPlayer: true, x: ARENA_RADIUS, z: 0, vx: 29, vz: 5, dashActiveTimer: 0 });
  resolveArenaWallCollision(walking, ARENA_RADIUS);
  assert.ok(walking.vx < 0, 'normal impacts still bounce');
  console.log('spear charge sweep & wall slide: OK');
}
