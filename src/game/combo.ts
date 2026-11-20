/**
 * RAMPAGE combo ladder — the core "one more kill" hook. Each kill within the
 * decay window raises the streak; crossing a tier threshold fires a cinematic
 * slow-motion beat, a crowd roar and a screen flash. Pure data + helpers so the
 * thresholds and multiplier curve are unit-testable without a renderer.
 */
export interface ComboTier {
  id: string;
  name: string;
  /** Streak required to reach this tier. */
  min: number;
  color: string;
  glow: string;
}

export const COMBO_TIERS: ComboTier[] = [
  { id: 'bloodthirsty', name: 'BLOODTHIRSTY', min: 3, color: '#fbbf24', glow: 'rgba(251,191,36,0.55)' },
  { id: 'rampage', name: 'RAMPAGE', min: 6, color: '#fb923c', glow: 'rgba(251,146,60,0.6)' },
  { id: 'savage', name: 'SAVAGE', min: 11, color: '#f43f5e', glow: 'rgba(244,63,94,0.65)' },
  { id: 'unstoppable', name: 'UNSTOPPABLE', min: 18, color: '#e11d48', glow: 'rgba(225,29,72,0.7)' },
  { id: 'godlike', name: 'GODLIKE', min: 28, color: '#a855f7', glow: 'rgba(168,85,247,0.75)' },
];

/** Seconds the streak survives without a kill before it resets. */
export const COMBO_WINDOW = 5.0;

export interface ComboState {
  /** -1 when no active tier (streak below the first threshold). */
  index: number;
  tier: ComboTier | null;
  next: ComboTier | null;
  /** 0..1 progress from the current tier toward the next (1 when maxed). */
  toNext: number;
}

export function comboState(streak: number): ComboState {
  let index = -1;
  for (let i = 0; i < COMBO_TIERS.length; i++) {
    if (streak >= COMBO_TIERS[i].min) index = i;
  }
  const tier = index >= 0 ? COMBO_TIERS[index] : null;
  const next = index + 1 < COMBO_TIERS.length ? COMBO_TIERS[index + 1] : null;
  let toNext = 1;
  if (next) {
    const base = tier ? tier.min : 0;
    toNext = Math.max(0, Math.min(1, (streak - base) / (next.min - base)));
  }
  return { index, tier, next, toNext };
}

/** Renown/denarii multiplier for a streak (matches the engine's reward curve). */
export function comboMultiplier(streak: number): number {
  return Math.min(5, 1 + Math.floor(Math.max(0, streak - 1) / 2) * 0.5);
}

/** True when this kill crosses INTO a new tier (fires the cinematic beat). */
export function crossedTier(prevStreak: number, newStreak: number): ComboTier | null {
  const before = comboState(prevStreak).index;
  const after = comboState(newStreak).index;
  return after > before && after >= 0 ? COMBO_TIERS[after] : null;
}
