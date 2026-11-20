import { WeaponId } from './types';

export type PowerUpCategory = 'offense' | 'defense' | 'economy' | 'utility' | 'legend';

export interface PowerUpDef {
  id: string;
  name: string;
  latin: string;
  category: PowerUpCategory;
  accent: string;
  icon: string;
  maxLevel: number;
  baseCost: number;
  costGrowth: number;
  effectLabel: string;
  effectPerLevel: string;
}

/**
 * Barracks power-ups: permanent, bought with Laurels earned across runs
 * (Vampire-Survivors style meta progression).
 */
export const POWER_UPS: PowerUpDef[] = [
  {
    id: 'might',
    name: 'Might',
    latin: 'Vis',
    category: 'offense',
    accent: '#fb7185',
    icon: 'sword',
    maxLevel: 8,
    baseCost: 30,
    costGrowth: 1.45,
    effectLabel: 'Damage',
    effectPerLevel: '+6%',
  },
  {
    id: 'sicarius',
    name: 'Sicarius',
    latin: 'Backstab Mastery',
    category: 'offense',
    accent: '#f472b6',
    icon: 'dagger',
    maxLevel: 5,
    baseCost: 55,
    costGrowth: 1.5,
    effectLabel: 'Backstab multiplier',
    effectPerLevel: '+0.10x',
  },
  {
    id: 'fortuna',
    name: 'Fortuna',
    latin: 'Critical Luck',
    category: 'offense',
    accent: '#fbbf24',
    icon: 'dice',
    maxLevel: 5,
    baseCost: 50,
    costGrowth: 1.5,
    effectLabel: 'Crit chance',
    effectPerLevel: '+2%',
  },
  {
    id: 'fury',
    name: 'Fury',
    latin: 'Ira',
    category: 'offense',
    accent: '#ef4444',
    icon: 'flame',
    maxLevel: 5,
    baseCost: 40,
    costGrowth: 1.45,
    effectLabel: 'Rage generation',
    effectPerLevel: '+12%',
  },
  {
    id: 'wrath',
    name: 'Wrath',
    latin: 'Furor',
    category: 'offense',
    accent: '#f97316',
    icon: 'skull',
    maxLevel: 5,
    baseCost: 60,
    costGrowth: 1.5,
    effectLabel: 'Berserk duration',
    effectPerLevel: '+0.6s',
  },
  {
    id: 'vitality',
    name: 'Vitality',
    latin: 'Vigor',
    category: 'defense',
    accent: '#4ade80',
    icon: 'heart',
    maxLevel: 8,
    baseCost: 28,
    costGrowth: 1.4,
    effectLabel: 'Max health',
    effectPerLevel: '+12',
  },
  {
    id: 'ward',
    name: 'Ward',
    latin: 'Praesidium',
    category: 'defense',
    accent: '#60a5fa',
    icon: 'shield',
    maxLevel: 6,
    baseCost: 45,
    costGrowth: 1.5,
    effectLabel: 'Damage taken',
    effectPerLevel: '-2.5%',
  },
  {
    id: 'recovery',
    name: 'Recovery',
    latin: 'Recuperatio',
    category: 'defense',
    accent: '#34d399',
    icon: 'cross',
    maxLevel: 6,
    baseCost: 42,
    costGrowth: 1.5,
    effectLabel: 'Health regen',
    effectPerLevel: '+0.25/s',
  },
  {
    id: 'swiftness',
    name: 'Swiftness',
    latin: 'Celeritas',
    category: 'utility',
    accent: '#38bdf8',
    icon: 'boot',
    maxLevel: 6,
    baseCost: 32,
    costGrowth: 1.45,
    effectLabel: 'Move speed',
    effectPerLevel: '+3%',
  },
  {
    id: 'alacrity',
    name: 'Alacrity',
    latin: 'Alacritas',
    category: 'utility',
    accent: '#a78bfa',
    icon: 'clock',
    maxLevel: 6,
    baseCost: 48,
    costGrowth: 1.5,
    effectLabel: 'All cooldowns',
    effectPerLevel: '-3%',
  },
  {
    id: 'grip',
    name: 'Iron Grip',
    latin: 'Manus Ferrea',
    category: 'utility',
    accent: '#facc15',
    icon: 'hand',
    maxLevel: 5,
    baseCost: 44,
    costGrowth: 1.45,
    effectLabel: 'Grab/Shove cooldown -6%, grab range +0.2m',
    effectPerLevel: 'per level',
  },
  {
    id: 'lanista',
    name: 'Lanista',
    latin: 'Ally Training',
    category: 'utility',
    accent: '#c084fc',
    icon: 'users',
    maxLevel: 5,
    baseCost: 58,
    costGrowth: 1.5,
    effectLabel: 'Summoned ally power',
    effectPerLevel: '+10%',
  },
  {
    id: 'greed',
    name: 'Greed',
    latin: 'Avaritia',
    category: 'economy',
    accent: '#fbbf24',
    icon: 'coins',
    maxLevel: 6,
    baseCost: 40,
    costGrowth: 1.5,
    effectLabel: 'Denarii gained',
    effectPerLevel: '+12%',
  },
  {
    id: 'growth',
    name: 'Growth',
    latin: 'Incrementum',
    category: 'economy',
    accent: '#a3e635',
    icon: 'star',
    maxLevel: 6,
    baseCost: 46,
    costGrowth: 1.5,
    effectLabel: 'Glory XP gained',
    effectPerLevel: '+8%',
  },
  {
    id: 'purse',
    name: 'Deep Purse',
    latin: 'Crumena',
    category: 'economy',
    accent: '#fde047',
    icon: 'purse',
    maxLevel: 4,
    baseCost: 70,
    costGrowth: 1.6,
    effectLabel: 'Starting Denarii',
    effectPerLevel: '+25',
  },
  {
    id: 'phoenix',
    name: 'Phoenix',
    latin: 'Second Wind',
    category: 'legend',
    accent: '#fb923c',
    icon: 'phoenix',
    maxLevel: 1,
    baseCost: 340,
    costGrowth: 1,
    effectLabel: 'Revive once per run at 40% HP with a shockwave',
    effectPerLevel: 'unique',
  },
  {
    id: 'arms',
    name: "Veteran's Arms",
    latin: 'Arma Veterani',
    category: 'legend',
    accent: '#f8fafc',
    icon: 'trophy',
    maxLevel: 1,
    baseCost: 260,
    costGrowth: 1,
    effectLabel: 'Start every run with the Dacian Great Falx already unlocked',
    effectPerLevel: 'unique',
  },
];

export const POWER_UP_BY_ID: Record<string, PowerUpDef> = Object.fromEntries(
  POWER_UPS.map((p) => [p.id, p])
);

export interface MetaSave {
  laurels: number;
  totalLaurels: number;
  levels: Record<string, number>;
  runs: number;
  bestWave: number;
  bestKills: number;
  bossesSlain: number;
  /** Deepest wave reached per location id. */
  locations: Record<string, number>;
  /** Location ids conquered (goal wave reached at least once). */
  conquered: string[];
}

const STORAGE_KEY = 'arena-victrix-meta-v1';

export const EMPTY_META: MetaSave = {
  laurels: 0,
  totalLaurels: 0,
  levels: {},
  runs: 0,
  bestWave: 0,
  bestKills: 0,
  bossesSlain: 0,
  locations: {},
  conquered: [],
};

export function loadMeta(): MetaSave {
  if (typeof window === 'undefined') return { ...EMPTY_META, levels: {}, locations: {}, conquered: [] };
  try {
    const raw = window.localStorage.getItem(STORAGE_KEY);
    if (!raw) return { ...EMPTY_META, levels: {}, locations: {}, conquered: [] };
    const parsed = JSON.parse(raw) as Partial<MetaSave>;
    const levels: Record<string, number> = {};
    for (const def of POWER_UPS) {
      const lv = Number(parsed.levels?.[def.id] ?? 0);
      levels[def.id] = Math.max(0, Math.min(def.maxLevel, Math.floor(lv || 0)));
    }
    return {
      laurels: Math.max(0, Math.floor(Number(parsed.laurels) || 0)),
      totalLaurels: Math.max(0, Math.floor(Number(parsed.totalLaurels) || 0)),
      levels,
      runs: Math.max(0, Math.floor(Number(parsed.runs) || 0)),
      bestWave: Math.max(0, Math.floor(Number(parsed.bestWave) || 0)),
      bestKills: Math.max(0, Math.floor(Number(parsed.bestKills) || 0)),
      bossesSlain: Math.max(0, Math.floor(Number(parsed.bossesSlain) || 0)),
      locations: Object.fromEntries(
        Object.entries(parsed.locations ?? {}).map(([k, v]) => [k, Math.max(0, Math.floor(Number(v) || 0))])
      ),
      conquered: Array.isArray(parsed.conquered) ? parsed.conquered.filter((x) => typeof x === "string") : [],
    };
  } catch {
    return { ...EMPTY_META, levels: {}, locations: {}, conquered: [] };
  }
}

export function saveMeta(save: MetaSave): void {
  try {
    window.localStorage.setItem(STORAGE_KEY, JSON.stringify(save));
  } catch {
    // Storage blocked: progression stays in memory for this session.
  }
}

export function powerUpCost(def: PowerUpDef, currentLevel: number): number {
  if (currentLevel >= def.maxLevel) return Infinity;
  return Math.round(def.baseCost * Math.pow(def.costGrowth, currentLevel));
}

export function buyPowerUp(save: MetaSave, id: string): { save: MetaSave; ok: boolean; cost: number } {
  const def = POWER_UP_BY_ID[id];
  if (!def) return { save, ok: false, cost: 0 };
  const level = save.levels[id] || 0;
  const cost = powerUpCost(def, level);
  if (level >= def.maxLevel || save.laurels < cost) return { save, ok: false, cost };
  const next: MetaSave = {
    ...save,
    laurels: save.laurels - cost,
    levels: { ...save.levels, [id]: level + 1 },
  };
  saveMeta(next);
  return { save: next, ok: true, cost };
}

export interface MetaStats {
  damageMult: number;
  backstabBonus: number;
  critBonus: number;
  rageGainMult: number;
  berserkDurationBonus: number;
  maxHpBonus: number;
  damageTakenMult: number;
  regenPerSec: number;
  moveSpeedMult: number;
  cooldownMult: number;
  grabCooldownMult: number;
  grabRangeBonus: number;
  allyPowerMult: number;
  denariiMult: number;
  xpMult: number;
  startDenarii: number;
  reviveCharges: number;
  extraStartWeapon: WeaponId | null;
  investedLevels: number;
}

export function computeMetaStats(save: MetaSave): MetaStats {
  const lv = (id: string) => save.levels[id] || 0;
  let invested = 0;
  for (const def of POWER_UPS) invested += lv(def.id);
  return {
    damageMult: 1 + lv('might') * 0.06,
    backstabBonus: lv('sicarius') * 0.1,
    critBonus: lv('fortuna') * 0.02,
    rageGainMult: 1 + lv('fury') * 0.12,
    berserkDurationBonus: lv('wrath') * 0.6,
    maxHpBonus: lv('vitality') * 12,
    damageTakenMult: Math.max(0.5, 1 - lv('ward') * 0.025),
    regenPerSec: lv('recovery') * 0.25,
    moveSpeedMult: 1 + lv('swiftness') * 0.03,
    cooldownMult: Math.max(0.6, 1 - lv('alacrity') * 0.03),
    grabCooldownMult: Math.max(0.5, 1 - lv('grip') * 0.06),
    grabRangeBonus: lv('grip') * 0.2,
    allyPowerMult: lv('lanista') * 0.1,
    denariiMult: 1 + lv('greed') * 0.12,
    xpMult: 1 + lv('growth') * 0.08,
    startDenarii: lv('purse') * 25,
    reviveCharges: lv('phoenix'),
    extraStartWeapon: lv('arms') > 0 ? 'great_falx' : null,
    investedLevels: invested,
  };
}

/** Total laurels required to max everything — shown as a long-term goal. */
export function totalMaxCost(): number {
  let sum = 0;
  for (const def of POWER_UPS) {
    for (let i = 0; i < def.maxLevel; i++) sum += powerUpCost(def, i);
  }
  return sum;
}
