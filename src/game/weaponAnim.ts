import { WeaponId } from './types';

/** A single pose of the weapon arm during an attack. */
export interface SwingPose {
  /** weaponPivot.rotation (radians) */
  pitch: number;
  yaw: number;
  roll: number;
  /** torso counter-twist (added to the windup twist in rig.ts) */
  torso: number;
  /** forward lunge of the whole rig */
  lunge: number;
  /** how much the swing-trail ribbon is shown (0..1) */
  trail: number;
}

export interface SwingProfile {
  id: WeaponId;
  /** Total duration of the swing animation, seconds. */
  duration: number;
  /** fraction of duration spent winding up */
  anticipation: number;
  /** Key poses: windup → strike → recovery → idle */
  windup: SwingPose;
  strike: SwingPose;
  recovery: SwingPose;
}

const P = (pitch: number, yaw: number, roll: number, torso: number, lunge: number, trail: number): SwingPose => ({
  pitch, yaw, roll, torso, lunge, trail,
});

/**
 * Weapon swings are no longer one generic rotation: each weapon has its own
 * silhouette, timing and follow-through.
 */
export const SWING_PROFILES: Record<WeaponId, SwingProfile> = {
  gladius: {
    id: 'gladius', duration: 0.3, anticipation: 0.3,
    windup: P(-0.65, -0.5, 0.15, 0.3, -0.06, 0.1),
    strike: P(1.05, 0.75, -0.25, -0.35, 0.16, 1),
    recovery: P(0.35, 0.2, 0, -0.1, 0.04, 0.35),
  },
  trident: {
    id: 'trident', duration: 0.36, anticipation: 0.34,
    windup: P(-0.35, -0.18, 0, 0.18, -0.08, 0.08),
    strike: P(0.25, 0.1, 0.04, -0.12, 0.3, 0.85), // thrust: small rotation, big lunge
    recovery: P(0.12, 0.05, 0, 0, 0.12, 0.2),
  },
  twin_blades: {
    id: 'twin_blades', duration: 0.21, anticipation: 0.24,
    windup: P(-0.5, 0.55, 0.3, 0.22, -0.03, 0.1),
    strike: P(0.85, -0.85, -0.4, -0.3, 0.12, 1), // alternating diagonal slashes
    recovery: P(0.2, -0.3, 0.1, 0.05, 0.02, 0.3),
  },
  war_hammer: {
    id: 'war_hammer', duration: 0.46, anticipation: 0.48,
    windup: P(-1.25, -0.35, 0.1, 0.5, -0.12, 0.05), // heavy overhead windup
    strike: P(1.55, 0.35, -0.15, -0.55, 0.22, 1),
    recovery: P(0.75, 0.1, 0, -0.2, 0.08, 0.45),
  },
  great_falx: {
    id: 'great_falx', duration: 0.4, anticipation: 0.38,
    windup: P(-0.8, -0.95, 0.25, 0.48, -0.1, 0.1),
    strike: P(0.95, 1.25, -0.35, -0.5, 0.14, 1), // huge two-handed sweep
    recovery: P(0.4, 0.45, 0, -0.15, 0.04, 0.4),
  },
};

const IDLE: SwingPose = P(0, 0, 0, 0, 0, 0);

function lerpPose(a: SwingPose, b: SwingPose, t: number): SwingPose {
  const k = Math.max(0, Math.min(1, t));
  // Smoothstep makes strikes snap and recoveries glide.
  const s = k * k * (3 - 2 * k);
  return {
    pitch: a.pitch + (b.pitch - a.pitch) * s,
    yaw: a.yaw + (b.yaw - a.yaw) * s,
    roll: a.roll + (b.roll - a.roll) * s,
    torso: a.torso + (b.torso - a.torso) * s,
    lunge: a.lunge + (b.lunge - a.lunge) * s,
    trail: a.trail + (b.trail - a.trail) * s,
  };
}

/** Samples a swing at elapsed time `t`; out-of-range returns the idle pose. */
export function sampleSwing(weapon: WeaponId, t: number): SwingPose {
  const profile = SWING_PROFILES[weapon] ?? SWING_PROFILES.gladius;
  if (t < 0 || t > profile.duration) return IDLE;
  const n = t / profile.duration;
  const a = profile.anticipation;
  if (n < a) return lerpPose(IDLE, profile.windup, n / a);
  // Strike is fast, recovery takes the rest.
  const strikeEnd = a + (1 - a) * 0.4;
  if (n < strikeEnd) return lerpPose(profile.windup, profile.strike, (n - a) / (strikeEnd - a));
  return lerpPose(profile.strike, profile.recovery, (n - strikeEnd) / (1 - strikeEnd));
}

/** Ability cast animation timeline (used by the engine's visual sync). */
export type AbilityIdForAnim =
  | 'pilum_volley'
  | 'whirlwind'
  | 'war_cry'
  | 'seismic_leap'
  | 'rally_conscripts'
  | 'testudo'
  | 'sand_blast'
  | 'chain_hook'
  | 'bloodthirst'
  | 'greek_fire';

export interface CastProfile {
  duration: number;
  /** whole-body spin in radians over the cast */
  spin: number;
  /** upward hop */
  hop: number;
  /** arm raise */
  raise: number;
}

export const CAST_PROFILES: Record<AbilityIdForAnim, CastProfile> = {
  pilum_volley: { duration: 0.44, spin: 0, hop: 0.04, raise: 1.3 },
  whirlwind: { duration: 0.62, spin: Math.PI * 2, hop: 0.1, raise: 0.5 },
  war_cry: { duration: 0.8, spin: 0, hop: 0.28, raise: 1.8 },
  // The leap itself lasts LEAP_AIR_TIME; the rest is the landing squash & recovery.
  seismic_leap: { duration: 0.58, spin: 0, hop: 0, raise: 1.2 },
  rally_conscripts: { duration: 0.66, spin: 0, hop: 0.14, raise: 1.9 },
  testudo: { duration: 0.5, spin: 0, hop: 0, raise: 0.7 },
  sand_blast: { duration: 0.42, spin: 0, hop: 0.03, raise: 0.6 },
  chain_hook: { duration: 0.48, spin: 0, hop: 0.02, raise: 0.9 },
  bloodthirst: { duration: 0.62, spin: 0, hop: 0.1, raise: 1.5 },
  greek_fire: { duration: 0.5, spin: 0, hop: 0.04, raise: 1.2 },
};

/** Seconds the Seismic Leap spends airborne (the engine moves the body, the pose follows it). */
export const LEAP_AIR_TIME = 0.38;

/**
 * Full-body cast pose. Every channel is relative to the normal rig pose and returns to 0
 * at both ends of the timeline, so casts never pop in or out.
 */
export interface CastPose {
  /** whole-body spin around the vertical axis (radians) */
  spin: number;
  /** extra hip height (positive = hop) */
  hop: number;
  /** weapon arm raise */
  raise: number;
  /** hips lowered (negative) — anticipation crouch / landing squash */
  crouch: number;
  /** body pitch: positive leans forward, negative arches back */
  lean: number;
  /** torso counter-twist */
  twist: number;
  /** extra weapon yaw (sweeping the blade sideways) */
  weaponYaw: number;
  /** both arms flung outward */
  spread: number;
}

const CAST_IDLE: CastPose = { spin: 0, hop: 0, raise: 0, crouch: 0, lean: 0, twist: 0, weaponYaw: 0, spread: 0 };

const clamp01 = (x: number): number => Math.max(0, Math.min(1, x));
/** Smooth 0→1 ramp between edges e0 and e1. */
const sstep = (e0: number, e1: number, x: number): number => {
  const k = clamp01((x - e0) / Math.max(1e-6, e1 - e0));
  return k * k * (3 - 2 * k);
};
/** Rises over [a,b], holds, falls over [c,d]. */
const pulse = (a: number, b: number, c: number, d: number, x: number): number =>
  sstep(a, b, x) * (1 - sstep(c, d, x));

export function sampleCast(id: AbilityIdForAnim, t: number): CastPose {
  const p = CAST_PROFILES[id];
  if (!p || t < 0 || t > p.duration) return CAST_IDLE;
  const n = t / p.duration;

  switch (id) {
    case 'pilum_volley': {
      // Draw the javelins back over the shoulder, then throw with a full-body lunge.
      const draw = pulse(0, 0.3, 0.3, 0.46, n);
      const thrust = pulse(0.3, 0.46, 0.46, 1, n);
      return {
        spin: 0,
        hop: p.hop * thrust,
        raise: p.raise * draw + 0.35 * thrust,
        crouch: -0.07 * draw,
        lean: -0.14 * draw + 0.34 * thrust,
        twist: -0.5 * draw + 0.32 * thrust,
        weaponYaw: -0.3 * draw,
        spread: 0.25 * draw,
      };
    }
    case 'whirlwind': {
      // Coil low, spin up with the blade out at arm's length, then settle.
      const ease = n < 0.5 ? 2 * n * n : 1 - Math.pow(-2 * n + 2, 2) / 2;
      const body = pulse(0.05, 0.25, 0.78, 1, n);
      return {
        spin: p.spin * ease,
        hop: p.hop * Math.sin(n * Math.PI),
        raise: p.raise * pulse(0, 0.2, 0.8, 1, n),
        crouch: -0.16 * pulse(0, 0.12, 0.12, 0.4, n),
        lean: 0.22 * body,
        twist: 0.25 * body,
        weaponYaw: 0.9 * body,
        spread: 0.7 * body,
      };
    }
    case 'war_cry': {
      // Gather breath, throw the chest open with arms high, slam the fist down.
      const gather = pulse(0, 0.24, 0.24, 0.36, n);
      const rise = pulse(0.24, 0.44, 0.74, 0.88, n);
      const slam = pulse(0.74, 0.88, 0.9, 1, n);
      return {
        spin: 0,
        hop: p.hop * rise,
        raise: p.raise * rise,
        crouch: -0.2 * gather - 0.1 * slam,
        lean: -0.13 * gather - 0.3 * rise + 0.38 * slam,
        twist: 0,
        weaponYaw: 0,
        spread: 0.55 * rise,
      };
    }
    case 'seismic_leap': {
      // Deep crouch → launch → forward tuck in the air → heavy landing squash.
      const air = LEAP_AIR_TIME / p.duration;
      const crouch = pulse(0, 0.08, 0.08, 0.2, n);
      const flight = pulse(0.04, 0.26, air - 0.14, air, n);
      const land = pulse(air - 0.02, air + 0.04, air + 0.04, 1, n);
      return {
        spin: 0,
        hop: 0,
        raise: p.raise * flight - 0.45 * land,
        crouch: -0.4 * crouch - 0.46 * land,
        lean: 0.18 * crouch + 0.42 * flight + 0.3 * land,
        twist: 0.2 * flight,
        weaponYaw: 0,
        spread: 0.35 * flight,
      };
    }
    case 'rally_conscripts': {
      // Weapon thrust skyward, then a sweeping gesture that calls the allies in.
      const up = pulse(0, 0.3, 0.7, 1, n);
      return {
        spin: 0,
        hop: p.hop * Math.sin(n * Math.PI),
        raise: p.raise * up,
        crouch: 0,
        lean: -0.2 * up,
        twist: 0,
        weaponYaw: 0.55 * Math.sin(n * Math.PI * 2) * up,
        spread: 0.4 * up,
      };
    }
    case 'testudo': {
      // Plant the feet, drop low behind the shield and brace.
      const brace = pulse(0, 0.4, 0.7, 1, n);
      return {
        spin: 0,
        hop: 0,
        raise: p.raise * brace,
        crouch: -0.26 * brace,
        lean: 0.24 * brace,
        twist: 0.1 * brace,
        weaponYaw: 0.25 * brace,
        spread: 0.15 * brace,
      };
    }
    case 'sand_blast': {
      // Scoop low, then fling the sand forward in a wide sweep.
      const scoop = pulse(0, 0.3, 0.3, 0.45, n);
      const fling = pulse(0.3, 0.5, 0.5, 1, n);
      return {
        spin: 0,
        hop: p.hop * fling,
        raise: p.raise * fling + 0.2 * scoop,
        crouch: -0.18 * scoop,
        lean: 0.12 * scoop + 0.3 * fling,
        twist: -0.35 * scoop + 0.4 * fling,
        weaponYaw: 0.7 * fling,
        spread: 0.45 * fling,
      };
    }
    case 'chain_hook': {
      // Wind the chain back over the shoulder, snap it out along the line.
      const wind = pulse(0, 0.3, 0.3, 0.46, n);
      const snap = pulse(0.3, 0.5, 0.5, 1, n);
      return {
        spin: 0,
        hop: p.hop * snap,
        raise: p.raise * wind + 0.4 * snap,
        crouch: -0.08 * wind,
        lean: -0.12 * wind + 0.3 * snap,
        twist: -0.55 * wind + 0.4 * snap,
        weaponYaw: -0.3 * wind,
        spread: 0.2 * wind,
      };
    }
    case 'bloodthirst': {
      // Head back, blade raised high: a savage, hungry pose.
      const up = pulse(0, 0.35, 0.7, 1, n);
      return {
        spin: 0,
        hop: p.hop * Math.sin(n * Math.PI),
        raise: p.raise * up,
        crouch: -0.06 * up,
        lean: -0.28 * up,
        twist: 0,
        weaponYaw: 0.2 * up,
        spread: 0.5 * up,
      };
    }
    case 'greek_fire': {
      // Draw the flask back, lob it high toward the cursor.
      const draw = pulse(0, 0.32, 0.32, 0.5, n);
      const lob = pulse(0.32, 0.5, 0.5, 1, n);
      return {
        spin: 0,
        hop: p.hop * lob,
        raise: p.raise * draw + 0.45 * lob,
        crouch: -0.07 * draw,
        lean: -0.2 * draw + 0.28 * lob,
        twist: -0.4 * draw + 0.3 * lob,
        weaponYaw: 0,
        spread: 0.25 * draw,
      };
    }
    default:
      return CAST_IDLE;
  }
}

/* ------------------------------------------------------------------ */
/* Weapon-dependent mobility & Q-special animations                     */
/* ------------------------------------------------------------------ */

export interface MotionPose {
  /** body pitch (forward roll) or lean (charge) */
  pitch: number;
  /** body roll rotation */
  roll: number;
  /** how low the rig crouches */
  crouch: number;
  /** weapon pitch while moving */
  weaponPitch: number;
  /** weapon yaw (spear stays levelled) */
  weaponYaw: number;
  /** trail intensity */
  trail: number;
  /** rotate about the hips (somersault) instead of the feet, so the body stays above the sand */
  pivotHips?: boolean;
}

const MOTION_IDLE: MotionPose = {
  pitch: 0, roll: 0, crouch: 0, weaponPitch: 0, weaponYaw: 0, trail: 0,
};

function blendMotion(a: MotionPose, b: MotionPose, t: number): MotionPose {
  const k = Math.max(0, Math.min(1, t));
  const s = k * k * (3 - 2 * k);
  return {
    pitch: a.pitch + (b.pitch - a.pitch) * s,
    roll: a.roll + (b.roll - a.roll) * s,
    crouch: a.crouch + (b.crouch - a.crouch) * s,
    weaponPitch: a.weaponPitch + (b.weaponPitch - a.weaponPitch) * s,
    weaponYaw: a.weaponYaw + (b.weaponYaw - a.weaponYaw) * s,
    trail: a.trail + (b.trail - a.trail) * s,
  };
}

/** Combat roll: duck, somersault forward a full 2π along the roll direction, spring back up. */
export const ROLL_DURATION = 0.42;
export function sampleRoll(t: number): MotionPose {
  if (t < 0 || t > ROLL_DURATION) return MOTION_IDLE;
  const n = t / ROLL_DURATION;
  const tuck = { pitch: 0.35, roll: 0, crouch: -0.42, weaponPitch: -0.5, weaponYaw: 0.5, trail: 0 };
  const tumble = { pitch: Math.PI * 2 - 0.1, roll: 0, crouch: -0.5, weaponPitch: 0.7, weaponYaw: -0.6, trail: 0.35 };
  // Lands on the same orientation as an un-rotated body (2π ≡ 0), leaning into the recovery.
  const land = { pitch: Math.PI * 2 + 0.12, roll: 0, crouch: -0.16, weaponPitch: 0.2, weaponYaw: 0, trail: 0.1 };
  const stand = { pitch: Math.PI * 2, roll: 0, crouch: 0, weaponPitch: 0, weaponYaw: 0, trail: 0 };
  let pose: MotionPose;
  if (n < 0.16) pose = blendMotion(MOTION_IDLE, tuck, n / 0.16);
  else if (n < 0.72) pose = blendMotion(tuck, tumble, (n - 0.16) / 0.56);
  else if (n < 0.88) pose = blendMotion(tumble, land, (n - 0.72) / 0.16);
  else pose = blendMotion(land, stand, (n - 0.88) / 0.12);
  return { ...pose, pivotHips: true };
}

/** Spear charge: level the hasta, lean far forward, keep the blade fixed. */
// Matches the 0.3 s dash plus a short recovery, so the pose never outlives the movement.
export const SPEAR_CHARGE_DURATION = 0.34;
export function sampleSpearCharge(t: number): MotionPose {
  if (t < 0 || t > SPEAR_CHARGE_DURATION) return MOTION_IDLE;
  const n = t / SPEAR_CHARGE_DURATION;
  const level = {
    pitch: 0.42, roll: 0, crouch: -0.12, weaponPitch: -1.15, weaponYaw: 0,
    trail: 1,
  };
  if (n < 0.2) return blendMotion(MOTION_IDLE, level, n / 0.2);
  if (n < 0.78) return level;
  return blendMotion(level, MOTION_IDLE, (n - 0.78) / 0.22);
}

/** Q-special poses: each weapon has a distinct cast silhouette. */
export const SPECIAL_DURATION = 0.5;
export function sampleSpecial(id: string, t: number): MotionPose {
  if (t < 0 || t > SPECIAL_DURATION) return MOTION_IDLE;
  const n = t / SPECIAL_DURATION;
  const poses: Record<string, MotionPose> = {
    shield_bash: { pitch: 0.3, roll: 0, crouch: -0.1, weaponPitch: -0.5, weaponYaw: 0.35, trail: 0.3 },
    spear_sweep: { pitch: 0, roll: 0.5, crouch: -0.14, weaponPitch: -0.95, weaponYaw: 1.6, trail: 1 },
    blade_flurry: { pitch: 0.12, roll: 0.9, crouch: -0.12, weaponPitch: -0.3, weaponYaw: -1.4, trail: 1 },
    quake_slam: { pitch: 0.75, roll: 0, crouch: -0.35, weaponPitch: -1.5, weaponYaw: 0, trail: 0.6 },
    reaper_sweep: { pitch: 0.1, roll: -0.6, crouch: -0.1, weaponPitch: -1.1, weaponYaw: 1.9, trail: 1 },
  };
  const peak = poses[id] ?? poses.shield_bash;
  if (n < 0.35) return blendMotion(MOTION_IDLE, peak, n / 0.35);
  return blendMotion(peak, MOTION_IDLE, (n - 0.35) / 0.65);
}

/* ------------------------------------------------------------------ */
/* Boss finisher: the hero's full-body performance                      */
/* ------------------------------------------------------------------ */

export interface FinisherBeatLite {
  /** Seconds into the cinematic when the blow lands. */
  t: number;
  kind: string;
}

type PosePart = Partial<CastPose>;

/** Per beat kind: how the body winds up BEFORE the blow ('antic') and lands it ('hit'). */
const FINISHER_BEATS: Record<string, { antic: PosePart; hit: PosePart }> = {
  // a rushing lunge: hunch, then stretch forward
  dash: { antic: { crouch: -0.15, lean: -0.1, raise: 0.3 }, hit: { lean: 0.5, raise: -0.2, spread: 0.3 } },
  // coil low, then fling up into the air with the arms high
  leap: { antic: { crouch: -0.32, lean: -0.12 }, hit: { hop: 0.32, raise: 1.5, lean: -0.1, spread: 0.4 } },
  // a whirling cut: coil against the turn, then arms and blade flung wide
  spin: { antic: { crouch: -0.12, twist: -0.4, spread: 0.2 }, hit: { lean: 0.2, spread: 0.8, weaponYaw: 0.9 } },
  // weapon high overhead, then a crushing chop
  slam: { antic: { raise: 1.9, lean: -0.25, crouch: -0.05 }, hit: { lean: 0.55, crouch: -0.3, raise: -0.35 } },
  // draw back for the thrust, drive it home with the whole body
  impale: { antic: { raise: 1.2, twist: -0.5, lean: -0.2, crouch: -0.1 }, hit: { lean: 0.6, twist: 0.4, crouch: -0.25, raise: 0.4 } },
  // the ground-shaking finishers: weapon to the sky, stomp down
  bury: { antic: { raise: 2.0, lean: -0.3, hop: 0.12 }, hit: { lean: 0.6, crouch: -0.35, raise: -0.3 } },
  skyfall: { antic: { raise: 2.0, lean: -0.3, hop: 0.12 }, hit: { lean: 0.6, crouch: -0.35, raise: -0.3 } },
  shatter: { antic: { raise: 2.0, lean: -0.3, hop: 0.12 }, hit: { lean: 0.6, crouch: -0.35, raise: -0.3 } },
  erupt: { antic: { raise: 2.0, lean: -0.3, hop: 0.12 }, hit: { lean: 0.6, crouch: -0.35, raise: -0.3 } },
};

const FIN_KEYS = ['hop', 'raise', 'crouch', 'lean', 'twist', 'weaponYaw', 'spread'] as const;

/**
 * The hero's pose during a boss finisher: every beat of the cinematic gets a wind-up before it
 * and a heavy impact on it, so the execution reads as a sequence of real moves (rush, leap,
 * spin, slam…) instead of a static model. Pure; applied with `applyCastPose` in the rig.
 * Neutral at both ends of the timeline.
 */
export function sampleFinisherPose(beats: readonly FinisherBeatLite[], t: number, duration: number): CastPose {
  const pose: CastPose = { ...CAST_IDLE };
  if (t < 0 || duration <= 0) return pose;
  const tt = Math.min(t, duration);

  for (const b of beats) {
    const def = FINISHER_BEATS[b.kind] ?? FINISHER_BEATS.slam;
    const u = tt - b.t;
    // wind-up rises in the 0.35 s before the blow and snaps off as it lands…
    const antic = sstep(-0.35, -0.1, u) * (1 - sstep(-0.1, 0.05, u));
    // …the impact peaks right after the beat and fades over the next half second.
    const hit = sstep(-0.04, 0.05, u) * (1 - sstep(0.08, 0.5, u));
    for (const k of FIN_KEYS) {
      pose[k] += (def.antic[k] ?? 0) * antic + (def.hit[k] ?? 0) * hit;
    }
    if (b.kind === 'spin') pose.spin += Math.PI * 2 * sstep(-0.05, 0.45, u);
  }

  // Blend in at the start and out at the end so the pose never pops.
  const k = sstep(0, 0.12, tt) * (1 - sstep(Math.max(0, duration - 0.3), duration, tt));
  for (const key of FIN_KEYS) pose[key] = Math.max(-0.6, Math.min(2.2, pose[key] * k));
  return pose;
}
