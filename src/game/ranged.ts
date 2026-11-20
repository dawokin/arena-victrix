/**
 * Pure, testable rules for the new ranged enemy (Sagittarius) and its
 * counterable GREEN volleys.
 */

export const SAGITTARIUS_GREEN_CHANCE = 0.35;
/** Wave from which a multi-shot volley always contains at least one green arrow. */
export const GUARANTEED_GREEN_WAVE = 5;
/** Extra guaranteed greens on very late waves. */
export const GUARANTEED_GREEN_TWO_WAVE = 14;
/** How long a GREEN attack telegraph stays visible before the hit lands. */
export const GREEN_WINDUP_SECONDS = 1.15;
export const NORMAL_WINDUP_SECONDS = 0.46;

export interface VolleyPlan {
  green: boolean[];
  count: number;
  guaranteed: boolean;
}

/**
 * Rolls which arrows in a volley are GREEN (counterable).
 *
 * Base chance is 35% per arrow. On later waves a volley of several arrows
 * ALWAYS contains at least one green, so reflecting is always possible even
 * when the RNG is unkind — this is the "one of many is guaranteed" rule.
 */
export function planVolley(
  count: number,
  wave: number,
  greenChance = SAGITTARIUS_GREEN_CHANCE,
  rng: () => number = Math.random
): VolleyPlan {
  const n = Math.max(0, Math.floor(count));
  const green = Array.from({ length: n }, () => rng() < greenChance);
  let guaranteed = false;

  if (n >= 2 && wave >= GUARANTEED_GREEN_WAVE && !green.includes(true)) {
    const idx = Math.floor(rng() * n) % n;
    green[idx] = true;
    guaranteed = true;
  }
  if (n >= 4 && wave >= GUARANTEED_GREEN_TWO_WAVE) {
    const target = 2;
    while (green.filter(Boolean).length < target) {
      const candidates: number[] = [];
      for (let i = 0; i < n; i++) if (!green[i]) candidates.push(i);
      if (!candidates.length) break;
      green[candidates[Math.floor(rng() * candidates.length)]] = true;
      guaranteed = true;
    }
  }
  return { green, count: n, guaranteed };
}

/** Volley size grows with the wave: 1 → 3 → 5 arrows. */
export function volleySize(wave: number): number {
  if (wave >= 14) return 5;
  if (wave >= 8) return 4;
  if (wave >= 4) return 3;
  if (wave >= 2) return 2;
  return 1;
}

export interface Target {
  id: string;
  x: number;
  z: number;
  faction: string;
  hp: number;
  isPlayer: boolean;
}

/** Nearest living enemies, used when a reflected green arrow ricochets. */
export function pickRicochetTargets(
  fromX: number,
  fromZ: number,
  fighters: Target[],
  excludeId: string | null,
  maxTargets: number,
  maxRange = 16
): Target[] {
  return fighters
    .filter(
      (f) =>
        f.faction === 'enemy' &&
        f.hp > 0 &&
        !f.isPlayer &&
        f.id !== excludeId &&
        Math.hypot(f.x - fromX, f.z - fromZ) <= maxRange
    )
    .sort(
      (a, b) =>
        Math.hypot(a.x - fromX, a.z - fromZ) - Math.hypot(b.x - fromX, b.z - fromZ)
    )
    .slice(0, Math.max(0, maxTargets));
}

/** Fan angles for a volley, centred on the aim direction. */
export function volleyAngles(baseAngle: number, count: number, spread = 0.16): number[] {
  if (count <= 0) return [];
  if (count === 1) return [baseAngle];
  return Array.from({ length: count }, (_, i) => {
    const t = i / (count - 1) - 0.5;
    return baseAngle + t * spread * 2;
  });
}

/* ------------------------------------------------------------------ */
/* Sagittarius firing modes                                             */
/* ------------------------------------------------------------------ */

/**
 * An archer picks one of two ways to shoot every time it attacks:
 *  - 'single': one arrow, quick to loose. Only rarely (SINGLE_GREEN_CHANCE) is it a green,
 *    parryable arrow; most of the time the bow flashes red and you must dodge.
 *  - 'multi': a fan of arrows that takes much longer to charge, but at least one arrow in it
 *    is ALWAYS green, so a patient player is rewarded with a reflect.
 */
export type ArcherMode = 'single' | 'multi';

/** Chance that a single shot is a green (parryable) arrow — deliberately small. */
export const SINGLE_GREEN_CHANCE = 0.15;
/** Windup of a red single shot: a quick snipe. */
export const SINGLE_WINDUP_SECONDS = 0.62;
/** Windup of a multishot: noticeably longer than even a green melee telegraph. */
export const MULTI_WINDUP_SECONDS = 1.75;
/** Per-arrow green chance inside a multishot (on top of the guaranteed one). */
export const MULTI_EXTRA_GREEN_CHANCE = 0.25;
/** Wave from which archers may use multishot at all. */
export const MULTI_UNLOCK_WAVE = 3;

export interface ArcherAttackPlan {
  mode: ArcherMode;
  count: number;
  /** One flag per arrow: true = green (parryable). */
  green: boolean[];
  /** Seconds the archer charges before loosing. */
  windup: number;
}

/** Arrows in a multishot: 3 early, 4 mid-game, 5 late. */
export function multiShotCount(wave: number): number {
  if (wave >= 14) return 5;
  if (wave >= 8) return 4;
  return 3;
}

/** Probability that the next archer attack is a multishot. */
export function multiShotChance(wave: number): number {
  if (wave < MULTI_UNLOCK_WAVE) return 0;
  return Math.min(0.55, 0.32 + wave * 0.02);
}

/** Rolls the next archer attack (pure; inject `rng` for tests). */
export function planArcherAttack(
  wave: number,
  rng: () => number = Math.random,
  forceMode?: ArcherMode
): ArcherAttackPlan {
  const mode: ArcherMode = forceMode ?? (rng() < multiShotChance(wave) ? 'multi' : 'single');

  if (mode === 'single') {
    const green = rng() < SINGLE_GREEN_CHANCE;
    return {
      mode,
      count: 1,
      green: [green],
      windup: green ? GREEN_WINDUP_SECONDS : SINGLE_WINDUP_SECONDS,
    };
  }

  const count = multiShotCount(wave);
  const green = Array.from({ length: count }, () => rng() < MULTI_EXTRA_GREEN_CHANCE);
  // The promise of the mode: there is ALWAYS at least one green arrow in a multishot…
  if (!green.includes(true)) green[Math.floor(rng() * count) % count] = true;
  // …and very late in the run, two.
  if (wave >= GUARANTEED_GREEN_TWO_WAVE && green.filter(Boolean).length < 2) {
    const open = green.map((g, i) => (g ? -1 : i)).filter((i) => i >= 0);
    green[open[Math.floor(rng() * open.length) % open.length]] = true;
  }
  return { mode, count, green, windup: MULTI_WINDUP_SECONDS };
}

/** Seconds an archer rests after an attack: a multishot costs a longer recovery. */
export function archerRecovery(mode: ArcherMode): number {
  return mode === 'multi' ? 2.1 : 1.15;
}
