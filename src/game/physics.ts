import { SPECTATOR_ROLES } from './catalog';
import { FighterState, SpectatorState } from './types';

export const ARENA_RADIUS = 20.0;

export const BACKSTAB_DAMAGE_MULT = 1.8;

/**
 * A backstab happens when the attacker stands in the rear 120° arc of the target.
 * Facing convention: forward = (sin(facing), cos(facing)).
 */
export function isBackstab(
  attackerX: number,
  attackerZ: number,
  targetX: number,
  targetZ: number,
  targetFacing: number,
  rearThreshold = -0.28
): boolean {
  const dx = attackerX - targetX;
  const dz = attackerZ - targetZ;
  const len = Math.hypot(dx, dz);
  if (len < 1e-5) return false;
  const dot = (dx / len) * Math.sin(targetFacing) + (dz / len) * Math.cos(targetFacing);
  return dot < rearThreshold;
}

export interface Vec3Like {
  x: number;
  y: number;
  z: number;
}

export interface RayLike {
  origin: Vec3Like;
  direction: Vec3Like;
}

export interface GrabHitCandidate {
  targetType: 'fighter' | 'spectator';
  targetId: string;
  label: string;
  rayDistance: number;
  perpDistance: number;
  x: number;
  y: number;
  z: number;
  /** Horizontal distance from the grab origin (usually the player). */
  distance: number;
  /** False when a range origin was supplied and the target is too far away. */
  inRange: boolean;
}

export interface GrabQueryOptions {
  allowEnemyFighters: boolean;
  allowSpectators: boolean;
  /** Where close-range checks are measured from (player position). */
  origin?: { x: number; z: number };
  fighterRange?: number;
  spectatorRange?: number;
}

/**
 * Closest distance from a 3D point to a ray (origin + t * dir, t >= 0).
 */
export function pointToRayDistance(point: Vec3Like, ray: RayLike): { perpDist: number; t: number } {
  const dx = point.x - ray.origin.x;
  const dy = point.y - ray.origin.y;
  const dz = point.z - ray.origin.z;

  const dirLenSq =
    ray.direction.x * ray.direction.x +
    ray.direction.y * ray.direction.y +
    ray.direction.z * ray.direction.z;
  if (dirLenSq < 1e-8) return { perpDist: Math.hypot(dx, dy, dz), t: 0 };

  const tRaw = (dx * ray.direction.x + dy * ray.direction.y + dz * ray.direction.z) / dirLenSq;
  const t = Math.max(0, tRaw);

  const cx = ray.origin.x + ray.direction.x * t;
  const cy = ray.origin.y + ray.direction.y * t;
  const cz = ray.origin.z + ray.direction.z * t;

  return {
    perpDist: Math.hypot(point.x - cx, point.y - cy, point.z - cz),
    t,
  };
}

/**
 * Intersect a ray with horizontal plane y = planeY.
 */
export function intersectRayWithYPlane(ray: RayLike, planeY: number): Vec3Like | null {
  if (Math.abs(ray.direction.y) < 1e-5) return null;
  const t = (planeY - ray.origin.y) / ray.direction.y;
  if (t < 0) return null;
  return {
    x: ray.origin.x + ray.direction.x * t,
    y: planeY,
    z: ray.origin.z + ray.direction.z * t,
  };
}

/**
 * Finds the best grabbable gladiator or spectator under the mouse ray.
 * Grabbing is a close-range action: when an origin is supplied, candidates further away
 * than the range are still reported (for tooltips) but flagged `inRange: false`.
 */
export function findBestGrabTarget(
  ray: RayLike,
  fighters: FighterState[],
  spectators: SpectatorState[],
  options: GrabQueryOptions
): GrabHitCandidate | null {
  let best: GrabHitCandidate | null = null;
  const origin = options.origin;

  const distanceFromOrigin = (x: number, z: number): number =>
    origin ? Math.hypot(x - origin.x, z - origin.z) : 0;

  if (options.allowEnemyFighters) {
    for (const f of fighters) {
      if (f.isPlayer || f.hp <= 0) continue;
      const center: Vec3Like = { x: f.x, y: f.y + 1.05 * f.scale, z: f.z };
      const { perpDist, t } = pointToRayDistance(center, ray);
      const pickRadius = Math.max(1.45, f.radius * 1.9);
      if (perpDist <= pickRadius) {
        if (!best || perpDist < best.perpDistance) {
          const distance = distanceFromOrigin(f.x, f.z);
          best = {
            targetType: 'fighter',
            targetId: f.id,
            label: f.name,
            rayDistance: t,
            perpDistance: perpDist,
            x: f.x,
            y: f.y,
            z: f.z,
            distance,
            inRange: !origin || options.fighterRange === undefined || distance <= options.fighterRange,
          };
        }
      }
    }
  }

  if (options.allowSpectators) {
    for (const s of spectators) {
      if (s.isThrownToArena) continue;
      const center: Vec3Like = { x: s.x, y: s.y + 0.85, z: s.z };
      const { perpDist, t } = pointToRayDistance(center, ray);
      const pickRadius = 1.35;
      if (perpDist <= pickRadius) {
        // Prefer fighters on ties, otherwise closest perpendicular ray distance
        if (!best || (best.targetType === 'spectator' && perpDist < best.perpDistance)) {
          const distance = distanceFromOrigin(s.x, s.z);
          best = {
            targetType: 'spectator',
            targetId: s.id,
            label: SPECTATOR_ROLES[s.role].name,
            rayDistance: t,
            perpDistance: perpDist,
            x: s.x,
            y: s.y,
            z: s.z,
            distance,
            inRange: !origin || options.spectatorRange === undefined || distance <= options.spectatorRange,
          };
        }
      }
    }
  }

  return best;
}

/**
 * Nearest living fighter within `range` of a point that satisfies the predicate.
 */
export function findNearestFighter(
  x: number,
  z: number,
  fighters: FighterState[],
  range: number,
  predicate: (f: FighterState) => boolean
): FighterState | null {
  let best: FighterState | null = null;
  let bestDist = range;
  for (const f of fighters) {
    if (!predicate(f)) continue;
    const d = Math.hypot(f.x - x, f.z - z) - f.radius;
    if (d <= bestDist) {
      bestDist = d;
      best = f;
    }
  }
  return best;
}

/**
 * Nearest seated spectator within `range` of a point (used for click-to-summon & the T hotkey).
 */
export function findNearestSpectator(
  x: number,
  z: number,
  spectators: SpectatorState[],
  range: number
): { spectator: SpectatorState; distance: number } | null {
  let best: SpectatorState | null = null;
  let bestDist = range;
  for (const s of spectators) {
    if (s.isThrownToArena || s.isGrabbed) continue;
    const d = Math.hypot(s.x - x, s.z - z);
    if (d <= bestDist) {
      bestDist = d;
      best = s;
    }
  }
  return best ? { spectator: best, distance: bestDist } : null;
}

/**
 * Computes throw velocity from recent drag displacement, clamped to playable bounds.
 */
export function computeThrowVelocity(
  dx: number,
  dz: number,
  dt: number,
  maxSpeed = 30
): { vx: number; vz: number } {
  const safeDt = Math.max(dt, 0.016);
  let vx = (dx / safeDt) * 0.65;
  let vz = (dz / safeDt) * 0.65;
  const speed = Math.hypot(vx, vz);
  if (speed > maxSpeed) {
    const k = maxSpeed / speed;
    vx *= k;
    vz *= k;
  }
  return { vx, vz };
}

/**
 * Shortest distance from point (px, pz) to the segment A→B on the arena floor.
 * Used for swept dash hits so a fast charge can never tunnel through a target.
 */
export function pointToSegmentDistance(
  px: number,
  pz: number,
  ax: number,
  az: number,
  bx: number,
  bz: number
): number {
  const dx = bx - ax;
  const dz = bz - az;
  const lenSq = dx * dx + dz * dz;
  let t = 0;
  if (lenSq > 1e-9) {
    t = ((px - ax) * dx + (pz - az) * dz) / lenSq;
    t = Math.max(0, Math.min(1, t));
  }
  return Math.hypot(px - (ax + dx * t), pz - (az + dz * t));
}

/**
 * Keeps fighter inside circular Colosseum wall and detects forceful wall slams.
 */
export function resolveArenaWallCollision(
  f: FighterState,
  arenaRadius = ARENA_RADIUS
): { slammed: boolean; impactSpeed: number; nx: number; nz: number } {
  const dist = Math.hypot(f.x, f.z);
  const maxR = arenaRadius - f.radius;
  if (dist <= maxR || dist < 1e-6) {
    return { slammed: false, impactSpeed: 0, nx: 0, nz: 0 };
  }

  const nx = f.x / dist;
  const nz = f.z / dist;
  f.x = nx * maxR;
  f.z = nz * maxR;

  const outwardSpeed = f.vx * nx + f.vz * nz;
  let slammed = false;
  let impactSpeed = 0;

  if (outwardSpeed > 0) {
    impactSpeed = outwardSpeed;
    // A dashing player slides along the wall instead of bouncing back off it.
    const restitution = f.isPlayer && f.dashActiveTimer > 0 ? 0 : 0.42;
    f.vx -= (1 + restitution) * outwardSpeed * nx;
    f.vz -= (1 + restitution) * outwardSpeed * nz;
    if (outwardSpeed >= 10.5 && !f.isPlayer) {
      slammed = true;
    }
  }

  return { slammed, impactSpeed, nx, nz };
}

/**
 * Resolves physical shoving & momentum exchange between two fighters.
 * Returns collision intensity if significant shove/bowl-over occurred.
 */
export function resolveFighterCollision(a: FighterState, b: FighterState): number {
  if (a.isGrabbed || b.isGrabbed) return 0;
  if (Math.abs(a.y - b.y) > 1.7) return 0;

  const dx = b.x - a.x;
  const dz = b.z - a.z;
  const dist = Math.hypot(dx, dz);
  const minDist = a.radius + b.radius;

  if (dist >= minDist || dist < 1e-6) return 0;

  const nx = dx / dist;
  const nz = dz / dist;
  const overlap = minDist - dist;

  const totalMass = a.mass + b.mass;
  const aRatio = b.mass / totalMass;
  const bRatio = a.mass / totalMass;

  a.x -= nx * overlap * aRatio;
  a.z -= nz * overlap * aRatio;
  b.x += nx * overlap * bRatio;
  b.z += nz * overlap * bRatio;

  const rvx = b.vx - a.vx;
  const rvz = b.vz - a.vz;
  const velAlongNormal = rvx * nx + rvz * nz;

  if (velAlongNormal > 0) return 0;

  const restitution = 0.48;
  const impulseMag = (-(1 + restitution) * velAlongNormal) / (1 / a.mass + 1 / b.mass);
  const ix = impulseMag * nx;
  const iz = impulseMag * nz;

  a.vx -= ix / a.mass;
  a.vz -= iz / a.mass;
  b.vx += ix / b.mass;
  b.vz += iz / b.mass;

  return Math.abs(velAlongNormal);
}

/**
 * Converts a spectator dropped inside the Colosseum sand into an active arena fighter.
 * Recruits now cost Denarii, so they arrive noticeably stronger than the old free drafts
 * and scale with the current threat tier plus the player's ally upgrades.
 */
export function promoteSpectatorToFighter(
  spectator: SpectatorState,
  id: string,
  statScale: number,
  powerMult = 1,
  discipline = false
): FighterState {
  const def = SPECTATOR_ROLES[spectator.role];
  const scale = Math.max(1, statScale) * 1.1 * powerMult;
  const maxHp = Math.round(def.hp * scale * (discipline ? 1.25 : 1));
  const damage = Math.round(def.damage * scale);

  return {
    id,
    isPlayer: false,
    faction: 'conscript',
    archetype: def.archetype,
    name: def.name,
    x: spectator.x,
    y: 0,
    z: spectator.z,
    vx: spectator.vx * 0.4,
    vy: 0,
    vz: spectator.vz * 0.4,
    radius: def.radius,
    mass: def.mass,
    facing: Math.atan2(-spectator.x, -spectator.z),
    hp: maxHp,
    maxHp,
    damage,
    moveSpeed: def.moveSpeed,
    shielded: def.shielded || discipline,
    attackCooldown: 0.5,
    windupTimer: 0,
    windupTotal: 0.5,
    windupType: 'none',
    pendingAttackRange: 2.3 * def.scale,
    pendingAttackArc: 100,
    pendingDashTargetX: 0,
    pendingDashTargetZ: 0,
    stunTimer: 0,
    slowTimer: 0,
    bleedTimer: 0,
    bleedDps: 0,
    invulnTimer: 1.2,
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
    aiOrbitDir: Math.random() < 0.5 ? -1 : 1,
    aiStrafeTimer: 1.2,
    aiDodgeCooldown: 1.5,
    aiAbilityCooldown: 3.0,
    isGrabbed: false,
    grabThrowArmed: false,
    lastShovedByPlayerTimer: 0,
    hitFlashTimer: 0,
    counterGlowTimer: 0,
    rallyTimer: 0,
    berserkTimer: 0,
    exhaustTimer: 0,
    shoveImpactArmed: false,
    taunt: def.taunt,
    affixes: [],
    isBoss: false,
    stunResist: false,
    burning: false,
    denariiValue: Math.round(def.cost * 0.4),
    lastDamagedBy: 'other',
    xpValue: def.xpValue,
    healValue: def.healValue,
    colorPrimary: spectator.tunicColor,
    colorPlume: spectator.accentColor,
    scale: def.scale,
  };
}

/**
 * A "perfect parry" rewards raising the shield right as a blow lands.
 * It only works against a foe in the frontal arc and within a short timing window,
 * so it is a skill expression rather than a permanent immunity.
 */
export function isPerfectParry(
  blockStartTimer: number,
  angleToAttacker: number,
  windowSeconds = 0.2,
  frontalArcRad = 1.35
): boolean {
  if (blockStartTimer <= 0) return false;
  const remaining = 0.36 - blockStartTimer;
  if (remaining > windowSeconds) return false;
  return Math.abs(Math.atan2(Math.sin(angleToAttacker), Math.cos(angleToAttacker))) <= frontalArcRad;
}
