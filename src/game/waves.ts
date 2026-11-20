import { EnemyArchetype } from './types';

export type WaveKind = 'skirmish' | 'horde' | 'elite' | 'boss' | 'assault';

export interface AffixDef {
  id: string;
  name: string;
  description: string;
  color: string;
  colorHex: number;
}

/** Elite affixes: each wave band unlocks new enemy verbs, so the endgame keeps changing. */
export const AFFIXES: Record<string, AffixDef> = {
  swift: {
    id: 'swift',
    name: 'Swift',
    description: '+28% movement speed, tighter strafing.',
    color: '#38bdf8',
    colorHex: 0x38bdf8,
  },
  brutal: {
    id: 'brutal',
    name: 'Brutal',
    description: '+40% damage on every strike.',
    color: '#fb7185',
    colorHex: 0xfb7185,
  },
  aegis: {
    id: 'aegis',
    name: 'Aegis',
    description: 'Carries a tower shield: frontal damage heavily reduced.',
    color: '#94a3b8',
    colorHex: 0x94a3b8,
  },
  vampiric: {
    id: 'vampiric',
    name: 'Vampiric',
    description: 'Heals for 25% of the damage it deals.',
    color: '#a855f7',
    colorHex: 0xa855f7,
  },
  frenzied: {
    id: 'frenzied',
    name: 'Frenzied',
    description: '+40% attack speed and more GREEN parry attempts.',
    color: '#facc15',
    colorHex: 0xfacc15,
  },
  titan: {
    id: 'titan',
    name: 'Titan',
    description: '+80% HP, larger body, nearly unshovable.',
    color: '#f97316',
    colorHex: 0xf97316,
  },
  unstoppable: {
    id: 'unstoppable',
    name: 'Unstoppable',
    description: 'Stuns and bashes barely slow it down.',
    color: '#ef4444',
    colorHex: 0xef4444,
  },
  burning: {
    id: 'burning',
    name: 'Burning',
    description: 'Wreathed in fire: touching it sets you alight.',
    color: '#ff6b1a',
    colorHex: 0xff6b1a,
  },
};

const WAVE_TITLES = [
  'First Blood',
  'The Sand Awakens',
  'Horn of the Lanista',
  'Swift Blades',
  'Iron Discipline',
  'The Crowd Roars',
  'Brutal Games',
  'Aegis of Rome',
  'Blood on the Marble',
  'Frenzied Legion',
  'Titan of the Pit',
  'Unstoppable Tide',
  'Burning Sands',
  'Emperor’s Wrath',
  'The Last Legion',
  'Eternal Gauntlet',
];

/** Localised wave title helper (RU titles live in i18n; this keeps waves.ts dependency-free). */
export function localizedWaveTitleSafe(wave: number, fallback: string): string {
  return fallback || getWaveTitle(wave);
}

export function getWaveTitle(wave: number): string {
  if (wave <= WAVE_TITLES.length) return WAVE_TITLES[wave - 1];
  return `Eternal Gauntlet ${toRoman(wave - WAVE_TITLES.length)}`;
}

export function toRoman(value: number): string {
  const n = Math.max(1, Math.floor(value));
  const table: [number, string][] = [
    [1000, 'M'],
    [900, 'CM'],
    [500, 'D'],
    [400, 'CD'],
    [100, 'C'],
    [90, 'XC'],
    [50, 'L'],
    [40, 'XL'],
    [10, 'X'],
    [9, 'IX'],
    [5, 'V'],
    [4, 'IV'],
    [1, 'I'],
  ];
  let rest = n;
  let out = '';
  for (const [val, sym] of table) {
    while (rest >= val) {
      out += sym;
      rest -= val;
    }
  }
  return out;
}

export interface WaveConfig {
  wave: number;
  title: string;
  kind: WaveKind;
  /** Seconds the wave lasts before the next horn blows. */
  duration: number;
  /** How many enemies the wave may spawn in total. */
  budget: number;
  /** How many may be alive at once. */
  maxAlive: number;
  spawnInterval: number;
  /** Global stat multiplier applied to every enemy this wave. */
  statScale: number;
  /** Chance any given spawn is an affixed elite. */
  eliteChance: number;
  /** How many affixes an elite rolls. */
  affixCount: number;
  affixPool: string[];
  composition: EnemyArchetype[];
  bossWave: boolean;
  /** Denarii paid for surviving the wave. */
  clearDenarii: number;
  /** HP restored on wave clear. */
  clearHeal: number;
}

export function getWaveAffixPool(wave: number): string[] {
  const pool: string[] = [];
  if (wave >= 3) pool.push('swift');
  if (wave >= 5) pool.push('brutal');
  if (wave >= 6) pool.push('aegis');
  if (wave >= 8) pool.push('vampiric');
  if (wave >= 10) pool.push('frenzied');
  if (wave >= 12) pool.push('titan');
  if (wave >= 14) pool.push('unstoppable');
  if (wave >= 16) pool.push('burning');
  return pool;
}

/**
 * Endless difficulty director. Nothing caps out: stats, density and elite density
 * all keep climbing, with rhythmic variety (horde / elite / boss / assault waves).
 */
export function getWaveConfig(wave: number): WaveConfig {
  const w = Math.max(1, Math.floor(wave));
  const bossWave = w % 5 === 0;
  const horde = !bossWave && w % 3 === 2;
  const elite = !bossWave && !horde && w % 4 === 0;
  const assault = !bossWave && w >= 8 && w % 7 === 0;

  const kind: WaveKind = bossWave ? 'boss' : assault ? 'assault' : elite ? 'elite' : horde ? 'horde' : 'skirmish';

  // Quadratic-ish endless curve: gentle early, brutal late, never plateauing.
  const statScale = 1 + (w - 1) * 0.17 + Math.pow(w / 9, 2.05) * 0.42;

  const composition: EnemyArchetype[] = ['pit_fighter', 'skirmisher'];
  if (w >= 3) composition.push('murmillo');
  if (w >= 3) composition.push('sagittarius');
  if (w >= 4) composition.push('retiarius');
  if (w >= 6) composition.push('champion');
  if (w >= 8) composition.push('sagittarius');
  if (w >= 10) composition.push('champion', 'champion');

  let budget = 4 + Math.round(w * 1.35);
  let maxAlive = Math.min(24, 5 + Math.round(w * 0.95));
  let duration = Math.max(23, 42 - w * 0.9);
  let spawnInterval = Math.max(0.7, 3.1 - w * 0.11);
  let eliteChance = Math.min(0.7, 0.04 + w * 0.035);
  let affixCount = Math.min(4, 1 + Math.floor(w / 6));

  if (kind === 'horde') {
    budget = Math.round(budget * 1.85);
    maxAlive = Math.min(28, maxAlive + 6);
    spawnInterval *= 0.55;
    duration += 4;
    eliteChance *= 0.35;
    affixCount = Math.max(1, affixCount - 1);
  } else if (kind === 'elite') {
    budget = Math.max(3, Math.round(budget * 0.5));
    maxAlive = Math.max(4, Math.round(maxAlive * 0.6));
    spawnInterval *= 1.7;
    eliteChance = 1;
    affixCount = Math.min(4, affixCount + 1);
  } else if (kind === 'assault') {
    budget = Math.round(budget * 1.35);
    maxAlive = Math.min(26, maxAlive + 4);
    spawnInterval *= 0.8;
    eliteChance = Math.min(0.85, eliteChance + 0.25);
  } else if (kind === 'boss') {
    budget = Math.max(2, Math.round(budget * 0.35));
    maxAlive = Math.max(5, Math.round(maxAlive * 0.55));
    spawnInterval *= 1.5;
    duration += 8;
    eliteChance = Math.min(0.9, eliteChance + 0.2);
  }

  // Hard floors: no wave may become an unreadable firehose, however deep the run gets.
  spawnInterval = Math.max(0.62, spawnInterval);
  duration = Math.max(20, duration);
  maxAlive = Math.min(30, Math.max(4, maxAlive));
  budget = Math.max(3, budget);

  return {
    wave: w,
    title: getWaveTitle(w),
    kind,
    duration,
    budget,
    maxAlive,
    spawnInterval,
    statScale: kind === 'elite' ? statScale * 1.2 : kind === 'horde' ? statScale * 0.82 : statScale,
    eliteChance,
    affixCount,
    affixPool: getWaveAffixPool(w),
    composition,
    bossWave,
    clearDenarii: 25 + w * 9,
    clearHeal: Math.max(12, 40 - w),
  };
}

export function rollAffixes(cfg: WaveConfig, rng: () => number = Math.random): string[] {
  if (cfg.affixPool.length === 0) return [];
  const count = Math.max(1, Math.min(cfg.affixCount, cfg.affixPool.length));
  const pool = [...cfg.affixPool];
  const out: string[] = [];
  for (let i = 0; i < count; i++) {
    const idx = Math.floor(rng() * pool.length);
    out.push(pool.splice(idx, 1)[0]);
  }
  return out;
}

/** Boss stats scale hard so every 5th wave is a genuine wall. */
export function getBossStats(wave: number): {
  name: string;
  hp: number;
  damage: number;
  moveSpeed: number;
  scale: number;
  radius: number;
  mass: number;
  xpValue: number;
  denarii: number;
  affixCount: number;
} {
  const cfg = getWaveConfig(wave);
  const tier = Math.floor(wave / 5);
  return {
    name: `${['Warlord', 'Butcher', 'Tyrant', 'Colossus', 'Executioner', 'Immortal'][tier % 6]} ${toRoman(Math.max(1, tier + 1))}`,
    hp: Math.round(520 * cfg.statScale * (1 + tier * 0.22)),
    damage: Math.round(28 * (1 + (cfg.statScale - 1) * 0.62)),
    moveSpeed: 5.2 + Math.min(2.4, wave * 0.06),
    scale: 1.55 + Math.min(0.6, wave * 0.02),
    radius: 1.45,
    mass: 2.6,
    xpValue: 180 + wave * 22,
    denarii: 90 + wave * 16,
    affixCount: Math.min(4, 2 + Math.floor(wave / 10)),
  };
}

export interface RunSummary {
  wave: number;
  kills: number;
  level: number;
  renown: number;
  contracts: number;
  bossKills: number;
  spectatorsTossed: number;
  backstabs: number;
  survivedSeconds: number;
}

/** Meta currency for the Barracks (permanent power-ups). */
export function computeRunLaurels(run: RunSummary): number {
  const base =
    run.wave * 26 +
    run.kills * 2.4 +
    run.level * 9 +
    run.renown * 0.05 +
    run.contracts * 12 +
    run.bossKills * 55 +
    run.spectatorsTossed * 6 +
    run.backstabs * 4 +
    run.survivedSeconds * 0.35;
  return Math.max(10, Math.round(base));
}
