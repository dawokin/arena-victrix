import { LocationId } from './locations';
import { BossKindId, EnemyArchetype } from './types';

export type BossSpecialKind =
  | 'rush'
  | 'whirlwind'
  | 'slam'
  | 'summon'
  // Signature attacks: every boss owns exactly one that no other boss uses.
  | 'pilums'
  | 'sand_burst'
  | 'lightning'
  | 'ice_spikes'
  | 'meteors';

/** What a boss's signature attack is, in plain words (also drives the HUD/banner text). */
export interface BossSignature {
  kind: BossSpecialKind;
  /** Short floating-text callout when the attack goes off. */
  callout: { en: string; ru: string };
}

export interface BossBehavior {
  /** Preferred special attacks, cycled in order. */
  pattern: BossSpecialKind[];
  /** The one attack unique to this boss (always part of `pattern`). */
  signature: BossSignature;
  /** Seconds between specials (scaled by wave slightly in the engine). */
  specialCooldown: number;
  /** Minion archetype summoned by the 'summon' special. */
  summonArchetype: EnemyArchetype;
  /** How many minions per summon. */
  summonCount: number;
  /** HP fraction that triggers the one-time summon + enrage. */
  enrageAt: number;
  /** Attack-speed multiplier once enraged. */
  enrageMult: number;
}

export interface FinisherBeat {
  /** Seconds into the cinematic. */
  t: number;
  kind: 'dash' | 'leap' | 'spin' | 'slam' | 'impale' | 'erupt' | 'shatter' | 'bury' | 'skyfall';
  /** FX radius / reach for the beat. */
  radius: number;
}

export interface FinisherDef {
  /** Duration of the whole cinematic, seconds. */
  duration: number;
  beats: FinisherBeat[];
}

/** Weapon models a boss can wield (all exist in meshFactory.createWeaponMesh). */
export type BossWeaponId = 'great_falx' | 'twin_blades' | 'war_hammer' | 'trident' | 'enemy_maul';

export interface BossDef {
  kind: BossKindId;
  /** Signature weapon — unique per boss so they read differently at a glance. */
  weapon: BossWeaponId;
  location: LocationId | 'any';
  name: { en: string; ru: string };
  title: { en: string; ru: string };
  colorPrimary: number;
  colorPlume: number;
  scaleBonus: number;
  behavior: BossBehavior;
  finisher: { name: { en: string; ru: string } } & FinisherDef;
  /** Accent color used by the finisher FX. */
  accentHex: number;
}

export const BOSSES: Record<BossKindId, BossDef> = {
  warlord: {
    kind: 'warlord',
    weapon: 'great_falx',
    location: 'colosseum',
    name: { en: 'Verus the Undefeated', ru: 'Верус Непобеждённый' },
    title: { en: 'Champion of the Sand', ru: 'Чемпион песка' },
    colorPrimary: 0x450a0a,
    colorPlume: 0xfacc15,
    scaleBonus: 0,
    behavior: {
      pattern: ['slam', 'pilums', 'rush', 'summon'],
      signature: { kind: 'pilums', callout: { en: 'PILUM BARRAGE!', ru: 'ЗАЛП ПИЛУМОВ!' } },
      specialCooldown: 6.2,
      summonArchetype: 'pit_fighter',
      summonCount: 2,
      enrageAt: 0.35,
      enrageMult: 1.35,
    },
    finisher: {
      name: { en: 'Decisive Thrust', ru: 'Решающий выпад' },
      duration: 2.2,
      beats: [
        { t: 0.15, kind: 'dash', radius: 3 },
        { t: 0.9, kind: 'impale', radius: 2.5 },
        { t: 1.6, kind: 'erupt', radius: 6 },
      ],
    },
    accentHex: 0xfacc15,
  },
  dune_tyrant: {
    kind: 'dune_tyrant',
    weapon: 'twin_blades',
    location: 'carthage',
    name: { en: 'Amilcar the Dune Tyrant', ru: 'Амилькар, Тиран Дюн' },
    title: { en: 'Tyrant of the Dunes', ru: 'Тиран дюн' },
    colorPrimary: 0x8a5a1e,
    colorPlume: 0xfde68a,
    scaleBonus: 0.06,
    behavior: {
      pattern: ['rush', 'sand_burst', 'summon', 'slam'],
      signature: { kind: 'sand_burst', callout: { en: 'SAND ERUPTION!', ru: 'ПЕСЧАНЫЙ ВЗРЫВ!' } },
      specialCooldown: 4.6,
      summonArchetype: 'skirmisher',
      summonCount: 2,
      enrageAt: 0.5,
      enrageMult: 1.45,
    },
    finisher: {
      name: { en: 'Desert Burial', ru: 'Погребение в песках' },
      duration: 2.5,
      beats: [
        { t: 0.15, kind: 'leap', radius: 4 },
        { t: 1.0, kind: 'slam', radius: 5 },
        { t: 1.8, kind: 'bury', radius: 4 },
      ],
    },
    accentHex: 0xe8a33d,
  },
  storm_chief: {
    kind: 'storm_chief',
    weapon: 'war_hammer',
    location: 'germania',
    name: { en: 'Wulfhere Stormchief', ru: 'Вульфхер Грозовой Вождь' },
    title: { en: 'Voice of the Storm', ru: 'Голос бури' },
    colorPrimary: 0x2c3a2e,
    colorPlume: 0x9be7ff,
    scaleBonus: 0.1,
    behavior: {
      pattern: ['whirlwind', 'lightning', 'summon', 'rush'],
      signature: { kind: 'lightning', callout: { en: 'STORM CALL!', ru: 'ЗОВ БУРИ!' } },
      specialCooldown: 5.0,
      summonArchetype: 'pit_fighter',
      summonCount: 2,
      enrageAt: 0.6,
      enrageMult: 1.4,
    },
    finisher: {
      name: { en: 'Skyfall', ru: 'Небесная кара' },
      duration: 2.6,
      beats: [
        { t: 0.15, kind: 'dash', radius: 3 },
        { t: 0.9, kind: 'spin', radius: 4 },
        { t: 1.7, kind: 'skyfall', radius: 5 },
      ],
    },
    accentHex: 0x9be7ff,
  },
  frost_jarl: {
    kind: 'frost_jarl',
    weapon: 'trident',
    location: 'danube',
    name: { en: 'Jarl Frostmaw', ru: 'Ярл Морозная Пасть' },
    title: { en: 'Maw of the Frozen River', ru: 'Пасть замёрзшей реки' },
    colorPrimary: 0x274b63,
    colorPlume: 0xd6f4ff,
    scaleBonus: 0.16,
    behavior: {
      pattern: ['slam', 'ice_spikes', 'summon', 'rush'],
      signature: { kind: 'ice_spikes', callout: { en: 'ICE SPIKES!', ru: 'ЛЕДЯНЫЕ ШИПЫ!' } },
      specialCooldown: 5.4,
      summonArchetype: 'murmillo',
      summonCount: 1,
      enrageAt: 0.45,
      enrageMult: 1.3,
    },
    finisher: {
      name: { en: 'Shatter', ru: 'Раскол' },
      duration: 2.6,
      beats: [
        { t: 0.15, kind: 'leap', radius: 4 },
        { t: 1.1, kind: 'impale', radius: 2.5 },
        { t: 1.9, kind: 'shatter', radius: 6 },
      ],
    },
    accentHex: 0xbfe9ff,
  },
  cinder_colossus: {
    kind: 'cinder_colossus',
    weapon: 'enemy_maul',
    location: 'pompeii',
    name: { en: 'Cinder Colossus', ru: 'Пепельный Колосс' },
    title: { en: 'Fist of Vesuvius', ru: 'Кулак Везувия' },
    colorPrimary: 0x2b1410,
    colorPlume: 0xff5a1f,
    scaleBonus: 0.22,
    behavior: {
      pattern: ['slam', 'meteors', 'summon', 'slam'],
      signature: { kind: 'meteors', callout: { en: 'METEOR RAIN!', ru: 'МЕТЕОРИТНЫЙ ДОЖДЬ!' } },
      specialCooldown: 5.8,
      summonArchetype: 'skirmisher',
      summonCount: 2,
      enrageAt: 0.4,
      enrageMult: 1.5,
    },
    finisher: {
      name: { en: 'Eruption', ru: 'Извержение' },
      duration: 2.8,
      beats: [
        { t: 0.15, kind: 'dash', radius: 3 },
        { t: 1.0, kind: 'slam', radius: 5 },
        { t: 2.0, kind: 'erupt', radius: 7 },
      ],
    },
    accentHex: 0xff5a1f,
  },
};

/** Boss identity for a location: every arena fields its own named warlord. */
export function getBossForLocation(loc: LocationId): BossDef {
  for (const def of Object.values(BOSSES)) {
    if (def.location === loc) return def;
  }
  return BOSSES.warlord;
}

/** HP fraction at or below which the boss can be finished. */
export const FINISHER_THRESHOLD = 0.22;
/** How close the player must be to start the finisher. */
export const FINISHER_RANGE = 5.0;
/** The Finish button appears a little BEFORE the finisher is in reach, and hides only once you leave. */
export const FINISHER_PROMPT_SHOW = FINISHER_RANGE + 1.2;
export const FINISHER_PROMPT_HIDE = FINISHER_RANGE + 2.6;

/**
 * Whether the on-screen Finish button is shown. `armed` = the boss is weak enough to be finished.
 * `wasShown` gives hysteresis so the button does not flicker while the boss moves around.
 */
export function finisherPrompt(armed: boolean, distance: number, wasShown: boolean): { show: boolean; inRange: boolean } {
  if (!armed) return { show: false, inRange: false };
  const limit = wasShown ? FINISHER_PROMPT_HIDE : FINISHER_PROMPT_SHOW;
  return { show: distance <= limit, inRange: distance <= FINISHER_RANGE };
}

export interface FinisherPose {
  /** 0..1 progress through the cinematic. */
  n: number;
  /** Player distance from the boss (1 = start, 0 = point blank). */
  playerDist: number;
  /** Player height above the sand. */
  playerHeight: number;
  /** Boss shake intensity. */
  bossShake: number;
  /** Beat indexes whose time has been reached. */
  dueBeats: number[];
}

/** Pure sampler: where everyone should be at time `t` of the finisher. */
export function sampleFinisher(def: BossDef, t: number, fired: readonly number[]): FinisherPose {
  const n = Math.max(0, Math.min(1, t / def.finisher.duration));
  // Rush in during the first third, stay glued, recoil at the final blow.
  const playerDist = n < 0.3 ? 1 - (n / 0.3) * 0.85 : n > 0.86 ? (n - 0.86) * 2.4 : 0.15;
  const playerHeight = n < 0.3 ? Math.sin((n / 0.3) * Math.PI) * 2.2 : 0;
  const dueBeats: number[] = [];
  def.finisher.beats.forEach((b, i) => {
    if (!fired.includes(i) && t >= b.t) dueBeats.push(i);
  });
  return { n, playerDist, playerHeight, bossShake: n > 0.86 ? (n - 0.86) * 6 : Math.sin(n * 40) * 0.12, dueBeats };
}
