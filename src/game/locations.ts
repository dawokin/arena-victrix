import * as THREE from 'three';
import {
  Atmosphere,
  AtmosphereOptions,
  buildColosseumEnvironment,
  createAtmosphere,
  createSpectators,
  DEFAULT_ATMOSPHERE,
} from './meshFactory';
import { MetaSave } from './meta';
import { createFireFx, createGodRays, FireFx, GodRays } from './firefx';
import { FxManager } from './fx';
import { ARENA_RADIUS } from './physics';
import {
  FLOOR_Y,
  GROUND_Y,
  HAZARD_TOP_Y,
  HAZARD_Y,
  MARK_Y,
  boostTextureAnisotropy,
  glowGroundMaterial,
  layFlat,
  makeFlatOverlay,
  paintedGroundMaterial,
} from './renderLayers';
import { earthNormalTexture, sandNormalTexture, stoneNormalTexture } from './proceduralTextures';
import { ArenaHazard, EnemyArchetype, SpectatorState } from './types';
import { WaveConfig } from './waves';

export type LocationId = 'colosseum' | 'carthage' | 'germania' | 'danube' | 'pompeii';

/** Demo build: every arena is playable from the start. */
export const DEMO_ALL_LOCATIONS = true;

export interface Loc {
  en: string;
  ru: string;
}

export interface LocationEvent {
  kind: 'meteor' | 'lightning' | 'icicle';
  /** Seconds between strikes [min, max]; shrinks as waves climb. */
  interval: [number, number];
  radius: number;
  damage: number;
  telegraph: number;
  color: number;
}

export type LocationTag =
  | 'braziers'
  | 'quicksand'
  | 'pillars'
  | 'bonfires'
  | 'storm'
  | 'ice'
  | 'holes'
  | 'lava'
  | 'meteors';

export interface LocationDef {
  id: LocationId;
  order: number;
  name: Loc;
  region: Loc;
  description: Loc;
  gimmick: Loc;
  /** Survive this wave to conquer the location and unlock the next one. */
  goalWave: number;
  difficulty: number;
  eliteBonus: number;
  laurelMult: number;
  denariiMult: number;
  conquestLaurels: number;
  /** 1 = sand; < 1 = slick (ice). Scales acceleration and ground drag. */
  friction: number;
  signatureAffix: string | null;
  compositionBias: EnemyArchetype[];
  enemyPalette: number[];
  accent: string;
  lighting: {
    background: number;
    fog: number;
    fogDensity: number;
    hemiSky: number;
    hemiGround: number;
    hemiIntensity: number;
    sunColor: number;
    sunIntensity: number;
    exposure: number;
  };
  atmosphere: AtmosphereOptions;
  event: LocationEvent | null;
  tags: LocationTag[];
}

/**
 * Guarantees a readable arena in EVERY location. Night/volcanic presets used to
 * combine a near-black background, dense fog, weak hemi light and a heavy
 * vignette — producing an almost completely black playfield. Clamp the dark
 * presets to a playable minimum while leaving bright arenas untouched.
 */
export interface LightingConfig {
  background: number;
  fog: number;
  fogDensity: number;
  hemiSky: number;
  hemiGround: number;
  hemiIntensity: number;
  sunColor: number;
  sunIntensity: number;
  exposure: number;
}

function liftColor(hex: number, floorValue = 0.16): number {
  const r = Math.max(((hex >> 16) & 0xff) / 255, floorValue);
  const g = Math.max(((hex >> 8) & 0xff) / 255, floorValue);
  const b = Math.max((hex & 0xff) / 255, floorValue);
  return (Math.round(r * 255) << 16) | (Math.round(g * 255) << 8) | Math.round(b * 255);
}

export function normalizeLighting(L: LightingConfig): LightingConfig {
  return {
    ...L,
    background: liftColor(L.background, 0.11),
    fog: liftColor(L.fog, 0.16),
    fogDensity: Math.min(0.009, L.fogDensity),
    hemiIntensity: Math.max(1.25, L.hemiIntensity),
    sunIntensity: Math.max(1.85, L.sunIntensity),
    exposure: Math.max(1.06, L.exposure),
  };
}

export const LOCATIONS: LocationDef[] = [
  {
    id: 'colosseum',
    order: 0,
    name: { en: 'The Colosseum', ru: 'Колизей' },
    region: { en: 'Roma', ru: 'Рим' },
    description: {
      en: 'The Flavian Amphitheater at golden hour. Fifty thousand voices, one sand.',
      ru: 'Амфитеатр Флавиев на закате. Пятьдесят тысяч голосов и один песок.',
    },
    gimmick: {
      en: 'Spiked braziers burn anyone shoved into them. The full crowd is yours to recruit.',
      ru: 'Шипастые жаровни обжигают всех, кого в них толкнули. Полные трибуны для найма.',
    },
    goalWave: 8,
    difficulty: 1,
    eliteBonus: 0,
    laurelMult: 1,
    denariiMult: 1,
    conquestLaurels: 150,
    friction: 1,
    signatureAffix: null,
    compositionBias: [],
    enemyPalette: [],
    accent: '#f59e0b',
    lighting: {
      background: 0x1c140e,
      fog: 0x261a12,
      fogDensity: 0.0085,
      hemiSky: 0xfff1d6,
      hemiGround: 0x5c3d24,
      hemiIntensity: 0.85,
      sunColor: 0xffe2b0,
      sunIntensity: 2.15,
      exposure: 1.08,
    },
    atmosphere: DEFAULT_ATMOSPHERE,
    event: null,
    tags: ['braziers'],
  },
  {
    id: 'carthage',
    order: 1,
    name: { en: 'Ruins of Carthage', ru: 'Руины Карфагена' },
    region: { en: 'Africa Proconsularis', ru: 'Африка Проконсульская' },
    description: {
      en: 'A dead city at sunset. Desert raiders fight fast and loose among broken columns.',
      ru: 'Мёртвый город на закате. Пустынные налётчики бьются среди разбитых колонн.',
    },
    gimmick: {
      en: 'Quicksand pits slow everyone inside — shove foes in. Broken columns stop charges cold.',
      ru: 'Зыбучие пески замедляют всех внутри — толкайте туда врагов. Колонны гасят любой таран.',
    },
    goalWave: 9,
    difficulty: 1.18,
    eliteBonus: 0.05,
    laurelMult: 1.3,
    denariiMult: 1.15,
    conquestLaurels: 260,
    friction: 1,
    signatureAffix: 'swift',
    compositionBias: ['skirmisher', 'retiarius'],
    enemyPalette: [0xb45309, 0x92400e, 0xd6b27c],
    accent: '#fb923c',
    lighting: {
      background: 0x2a1a10,
      fog: 0x8a5a32,
      fogDensity: 0.0105,
      hemiSky: 0xffd7a0,
      hemiGround: 0x7a4a22,
      hemiIntensity: 0.95,
      sunColor: 0xff9a4a,
      sunIntensity: 2.4,
      exposure: 1.12,
    },
    atmosphere: {
      sky: ['#2a1236', '#6b2f4a', '#e0743a', '#ffd08a'],
      velarium: false,
      banners: false,
      particles: { color: 0xe8c890, size: 0.14, count: 520, speed: 0.12, opacity: 0.45, wind: 0.03 },
    },
    event: null,
    tags: ['quicksand', 'pillars'],
  },
  {
    id: 'germania',
    order: 2,
    name: { en: 'Teutoburg Clearing', ru: 'Тевтобургская поляна' },
    region: { en: 'Germania Magna', ru: 'Великая Германия' },
    description: {
      en: 'A palisade ring in a black forest. The tribes fight in a frenzy under the storm.',
      ru: 'Частокол в чёрном лесу. Племена бьются в исступлении под грозой.',
    },
    gimmick: {
      en: 'Night storm: lightning hits marked spots — lure barbarians under it. Bonfires burn.',
      ru: 'Ночная гроза: молнии бьют в отмеченные места — заманивайте варваров. Костры жгут.',
    },
    goalWave: 10,
    difficulty: 1.38,
    eliteBonus: 0.08,
    laurelMult: 1.6,
    denariiMult: 1.25,
    conquestLaurels: 380,
    friction: 1,
    signatureAffix: 'frenzied',
    compositionBias: ['pit_fighter', 'pit_fighter', 'skirmisher'],
    enemyPalette: [0x3f2a1d, 0x52525b, 0x7c5f3d],
    accent: '#4ade80',
    lighting: {
      background: 0x05080d,
      fog: 0x0b1620,
      fogDensity: 0.016,
      hemiSky: 0x6f8fb3,
      hemiGround: 0x1a1410,
      hemiIntensity: 0.6,
      sunColor: 0x9ec3ff,
      sunIntensity: 1.15,
      exposure: 1.3,
    },
    atmosphere: {
      sky: ['#020409', '#0b1622', '#1c2e3f', '#3b5266'],
      velarium: false,
      banners: false,
      particles: { color: 0xd9f99d, size: 0.2, count: 160, speed: 0.18, opacity: 0.85, wind: 0.01, additive: true },
    },
    event: { kind: 'lightning', interval: [5, 9], radius: 3.2, damage: 34, telegraph: 1.3, color: 0xbfe3ff },
    tags: ['bonfires', 'storm'],
  },
  {
    id: 'danube',
    order: 3,
    name: { en: 'Frozen Danube', ru: 'Скованный Дунай' },
    region: { en: 'Pannonia', ru: 'Паннония' },
    description: {
      en: 'The river froze solid. Giant northmen and armored legionaries skid across the ice.',
      ru: 'Река промёрзла насквозь. Гиганты-северяне и латники скользят по льду.',
    },
    gimmick: {
      en: 'Slick ice: everyone slides and shoves fly twice as far. Ice holes drown foes; icicles fall.',
      ru: 'Скользкий лёд: все скользят, толчки летят вдвое дальше. Полыньи топят врагов, падают сосульки.',
    },
    goalWave: 11,
    difficulty: 1.6,
    eliteBonus: 0.1,
    laurelMult: 1.9,
    denariiMult: 1.35,
    conquestLaurels: 520,
    friction: 0.32,
    signatureAffix: 'titan',
    compositionBias: ['murmillo'],
    enemyPalette: [0x94a3b8, 0x1e3a5f, 0xe2e8f0],
    accent: '#7dd3fc',
    lighting: {
      background: 0x8aa3b8,
      fog: 0xbcd3e3,
      fogDensity: 0.012,
      hemiSky: 0xe0f2fe,
      hemiGround: 0x5b7189,
      hemiIntensity: 1.0,
      sunColor: 0xe6f3ff,
      sunIntensity: 1.8,
      exposure: 1.02,
    },
    atmosphere: {
      sky: ['#3d5468', '#7f9bb3', '#c4d6e4', '#eef6fb'],
      velarium: false,
      banners: false,
      particles: { color: 0xffffff, size: 0.22, count: 650, speed: -1.2, opacity: 0.85, wind: 0.02 },
    },
    event: { kind: 'icicle', interval: [6, 10], radius: 2.6, damage: 30, telegraph: 1.2, color: 0x9be7ff },
    tags: ['ice', 'holes'],
  },
  {
    id: 'pompeii',
    order: 4,
    name: { en: 'Fall of Pompeii', ru: 'Гибель Помпей' },
    region: { en: 'Campania', ru: 'Кампания' },
    description: {
      en: 'Vesuvius wakes. The last games of Pompeii are fought under a burning sky.',
      ru: 'Везувий проснулся. Последние игры Помпей идут под горящим небом.',
    },
    gimmick: {
      en: 'Molten meteors rain on marked spots and lava pools burn anyone standing in them.',
      ru: 'Огненные метеоры падают в отмеченные места, лавовые озёра жгут всех внутри.',
    },
    goalWave: 12,
    difficulty: 1.85,
    eliteBonus: 0.14,
    laurelMult: 2.4,
    denariiMult: 1.5,
    conquestLaurels: 750,
    friction: 1,
    signatureAffix: 'burning',
    compositionBias: ['champion', 'murmillo'],
    enemyPalette: [0x292524, 0x7f1d1d, 0x44403c],
    accent: '#ef4444',
    lighting: {
      background: 0x1a0705,
      fog: 0x3a120a,
      fogDensity: 0.013,
      hemiSky: 0xff9a6a,
      hemiGround: 0x2a0a05,
      hemiIntensity: 0.78,
      sunColor: 0xff6a3a,
      sunIntensity: 2.0,
      exposure: 1.15,
    },
    atmosphere: {
      sky: ['#120403', '#4a0f07', '#a3260f', '#ff7a3a'],
      velarium: false,
      banners: false,
      particles: { color: 0x9a8f88, size: 0.18, count: 600, speed: -0.6, opacity: 0.7, wind: 0.015 },
    },
    event: { kind: 'meteor', interval: [3.5, 6.5], radius: 3.4, damage: 40, telegraph: 1.5, color: 0xff5a1f },
    tags: ['lava', 'meteors'],
  },
];

export const LOCATION_BY_ID: Record<LocationId, LocationDef> = Object.fromEntries(
  LOCATIONS.map((l) => [l.id, l])
) as Record<LocationId, LocationDef>;

export function getLocation(id: string | null | undefined): LocationDef {
  return (id && LOCATION_BY_ID[id as LocationId]) || LOCATIONS[0];
}

/* ---------------- Progression (pure, testable) ---------------- */

export function isLocationUnlocked(id: LocationId, save: Pick<MetaSave, 'conquered'>): boolean {
  // DEMO: the whole campaign is open so players can try every arena.
  if (DEMO_ALL_LOCATIONS) return true;
  const def = getLocation(id);
  if (def.order === 0) return true;
  const prev = LOCATIONS[def.order - 1];
  return (save.conquered ?? []).includes(prev.id);
}

export function isLocationConquered(id: LocationId, save: Pick<MetaSave, 'conquered'>): boolean {
  return (save.conquered ?? []).includes(id);
}

/**
 * Records the deepest wave reached in a location. Reaching the goal wave conquers it
 * (once), which unlocks the next location and pays the conquest bounty.
 */
export function recordLocationWave(
  save: MetaSave,
  id: LocationId,
  wave: number
): { save: MetaSave; newlyConquered: boolean; unlocked: LocationDef | null; bounty: number } {
  const def = getLocation(id);
  const locations = { ...(save.locations ?? {}) };
  locations[id] = Math.max(locations[id] ?? 0, Math.floor(wave));
  const conquered = [...(save.conquered ?? [])];
  let newlyConquered = false;
  let bounty = 0;
  if (wave >= def.goalWave && !conquered.includes(id)) {
    conquered.push(id);
    newlyConquered = true;
    bounty = def.conquestLaurels;
  }
  const next = LOCATIONS[def.order + 1] ?? null;
  return {
    save: {
      ...save,
      locations,
      conquered,
      laurels: save.laurels + bounty,
      totalLaurels: save.totalLaurels + bounty,
    },
    newlyConquered,
    unlocked: newlyConquered ? next : null,
    bounty,
  };
}

/** Folds a location's identity into the endless wave director. */
export function applyLocationToWave(cfg: WaveConfig, def: LocationDef): WaveConfig {
  const affixPool = [...cfg.affixPool];
  if (def.signatureAffix && cfg.wave >= 2 && !affixPool.includes(def.signatureAffix)) {
    affixPool.push(def.signatureAffix);
  }
  const bias = def.compositionBias.filter((a) => {
    if (a === 'champion') return cfg.wave >= 4;
    if (a === 'murmillo' || a === 'retiarius') return cfg.wave >= 2;
    return true;
  });
  return {
    ...cfg,
    statScale: cfg.statScale * def.difficulty,
    eliteChance: affixPool.length > 0 ? Math.min(0.95, cfg.eliteChance + def.eliteBonus) : 0,
    affixPool,
    composition: [...cfg.composition, ...bias],
    clearDenarii: Math.round(cfg.clearDenarii * def.denariiMult),
  };
}

export function eventInterval(def: LocationDef, wave: number): number {
  if (!def.event) return Infinity;
  const [lo, hi] = def.event.interval;
  const squeeze = Math.max(0.45, 1 - wave * 0.03);
  return (lo + Math.random() * (hi - lo)) * squeeze;
}

/* ---------------- 3D builders ---------------- */

export interface BuiltLocation {
  group: THREE.Group;
  hazards: ArenaHazard[];
  flames: THREE.Mesh[];
  lights: THREE.PointLight[];
  spectators: SpectatorState[];
  spectatorMeshes: Map<string, THREE.Group>;
  atmosphere: Atmosphere;
  update: (time: number, dt: number, fx?: FxManager) => void;
  dispose: () => void;
}

function std(color: number, extra: Partial<THREE.MeshStandardMaterialParameters> = {}): THREE.MeshStandardMaterial {
  return new THREE.MeshStandardMaterial({ color, roughness: 0.88, metalness: 0.02, ...extra });
}

/** Weather-beaten stone: matte, pitted, never plastic. */
function stone(color: number, rough = 0.92): THREE.MeshStandardMaterial {
  return new THREE.MeshStandardMaterial({
    color,
    roughness: rough,
    metalness: 0.02,
    normalMap: stoneNormalTexture(3),
    normalScale: new THREE.Vector2(0.55, 0.55),
  });
}

function canvas(size = 512): [HTMLCanvasElement, CanvasRenderingContext2D] {
  const c = document.createElement('canvas');
  c.width = size;
  c.height = size;
  return [c, c.getContext('2d')!];
}

function tex(c: HTMLCanvasElement): THREE.CanvasTexture {
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  // Mipmaps + anisotropic filtering: thin painted lines and the sand grain must
  // not crawl/shimmer while the camera tracks the fight.
  return boostTextureAnisotropy(t) as THREE.CanvasTexture;
}

function speckle(ctx: CanvasRenderingContext2D, size: number, n: number, light: string, dark: string): void {
  for (let i = 0; i < n; i++) {
    ctx.fillStyle = Math.random() > 0.5 ? light : dark;
    ctx.fillRect(Math.random() * size, Math.random() * size, 2, 2);
  }
}

function crackPath(ctx: CanvasRenderingContext2D, size: number, count: number): void {
  for (let i = 0; i < count; i++) {
    let x = Math.random() * size;
    let y = Math.random() * size;
    ctx.beginPath();
    ctx.moveTo(x, y);
    const steps = 6 + Math.floor(Math.random() * 10);
    for (let s = 0; s < steps; s++) {
      x += (Math.random() - 0.5) * 60;
      y += (Math.random() - 0.5) * 60;
      ctx.lineTo(x, y);
    }
    ctx.stroke();
  }
}

function radialBase(ctx: CanvasRenderingContext2D, size: number, stops: [string, string, string]): void {
  const g = ctx.createRadialGradient(size / 2, size / 2, 20, size / 2, size / 2, size / 2);
  g.addColorStop(0, stops[0]);
  g.addColorStop(0.55, stops[1]);
  g.addColorStop(1, stops[2]);
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, size, size);
}

function makeFloor(id: LocationId): { map: THREE.CanvasTexture; emissive: THREE.CanvasTexture | null; params: Partial<THREE.MeshStandardMaterialParameters> } {
  const size = 512;
  const [c, ctx] = canvas(size);
  let emissive: THREE.CanvasTexture | null = null;
  let params: Partial<THREE.MeshStandardMaterialParameters> = { roughness: 0.92, metalness: 0.02 };

  if (id === 'carthage') {
    // Round 37: sun-bleached, drier sand (#c9a66b) so the dark sandstone ruins
    // read as a separate plane instead of blending into a bright orange field.
    radialBase(ctx, size, ['#d6b57e', '#c9a66b', '#a5834e']);
    speckle(ctx, size, 9000, 'rgba(255,238,200,0.2)', 'rgba(92,66,32,0.2)');
    // Stone chips and rubble crumbs scattered through the dunes
    for (let i = 0; i < 900; i++) {
      const x = Math.random() * size;
      const y = Math.random() * size;
      const g = 150 + Math.random() * 70;
      ctx.fillStyle = `rgba(${g},${Math.round(g * 0.9)},${Math.round(g * 0.74)},0.18)`;
      ctx.beginPath();
      ctx.ellipse(x, y, 1 + Math.random() * 2.4, 1 + Math.random() * 1.6, Math.random() * 3, 0, Math.PI * 2);
      ctx.fill();
    }
    // Shattered mosaic tiles peeking through the dunes
    for (let i = 0; i < 70; i++) {
      const a = Math.random() * Math.PI * 2;
      const r = 40 + Math.random() * 160;
      ctx.fillStyle = ['rgba(30,90,110,0.35)', 'rgba(170,60,40,0.32)', 'rgba(240,220,170,0.35)'][i % 3];
      ctx.save();
      ctx.translate(size / 2 + Math.cos(a) * r, size / 2 + Math.sin(a) * r);
      ctx.rotate(Math.random());
      ctx.fillRect(-7, -7, 14, 14);
      ctx.restore();
    }
    ctx.strokeStyle = 'rgba(90,50,20,0.25)';
    ctx.lineWidth = 2;
    crackPath(ctx, size, 14);
  } else if (id === 'germania') {
    // Round 37: muted damp earth (#5c5338 … #6e6041) with dry grass — the old
    // acid green turned the whole clearing into a green screen and swallowed the
    // bronze-and-gold gladiators standing on it.
    radialBase(ctx, size, ['#6e6041', '#5c5338', '#3f3a28']);
    speckle(ctx, size, 9000, 'rgba(140,128,86,0.2)', 'rgba(26,22,14,0.28)');
    // Dry grass tufts and leafy litter pressed into the mud
    for (let i = 0; i < 420; i++) {
      const x = Math.random() * size;
      const y = Math.random() * size;
      ctx.strokeStyle = Math.random() > 0.5 ? 'rgba(146,132,84,0.33)' : 'rgba(96,86,50,0.3)';
      ctx.lineWidth = 1;
      ctx.beginPath();
      ctx.moveTo(x, y);
      ctx.lineTo(x + (Math.random() - 0.5) * 9, y - 3 - Math.random() * 8);
      ctx.stroke();
    }
    // Trampled mud ring & roots
    ctx.strokeStyle = 'rgba(48,40,26,0.5)';
    ctx.lineWidth = 26;
    ctx.beginPath();
    ctx.arc(size / 2, size / 2, 120, 0, Math.PI * 2);
    ctx.stroke();
    ctx.strokeStyle = 'rgba(30,24,16,0.45)';
    ctx.lineWidth = 3;
    crackPath(ctx, size, 22);
  } else if (id === 'danube') {
    radialBase(ctx, size, ['#d8eef8', '#a9d2e6', '#7fb3cf']);
    speckle(ctx, size, 4000, 'rgba(255,255,255,0.35)', 'rgba(80,130,160,0.18)');
    ctx.strokeStyle = 'rgba(255,255,255,0.65)';
    ctx.lineWidth = 1.6;
    crackPath(ctx, size, 30);
    ctx.strokeStyle = 'rgba(60,110,140,0.35)';
    ctx.lineWidth = 1;
    crackPath(ctx, size, 20);
    // Snow drifts along the rim
    const drift = ctx.createRadialGradient(size / 2, size / 2, size * 0.36, size / 2, size / 2, size / 2);
    drift.addColorStop(0, 'rgba(255,255,255,0)');
    drift.addColorStop(1, 'rgba(255,255,255,0.85)');
    ctx.fillStyle = drift;
    ctx.fillRect(0, 0, size, size);
    params = { roughness: 0.16, metalness: 0.28 };
  } else if (id === 'pompeii') {
    radialBase(ctx, size, ['#4a3e38', '#332a26', '#1d1715']);
    speckle(ctx, size, 8000, 'rgba(160,140,130,0.14)', 'rgba(0,0,0,0.3)');
    // Lava cracks: drawn twice — dark on the albedo, glowing on the emissive map
    const [ec, ectx] = canvas(size);
    ectx.fillStyle = '#000';
    ectx.fillRect(0, 0, size, size);
    const seedCracks = (g: CanvasRenderingContext2D, stroke: string, w: number) => {
      g.strokeStyle = stroke;
      g.lineWidth = w;
      g.lineCap = 'round';
    };
    const state = Math.random;
    const cracks: [number, number][][] = [];
    for (let i = 0; i < 26; i++) {
      let x = state() * size;
      let y = state() * size;
      const pts: [number, number][] = [[x, y]];
      for (let s = 0; s < 8 + Math.floor(state() * 8); s++) {
        x += (state() - 0.5) * 70;
        y += (state() - 0.5) * 70;
        pts.push([x, y]);
      }
      cracks.push(pts);
    }
    seedCracks(ctx, 'rgba(20,6,2,0.9)', 5);
    seedCracks(ectx, '#ff7a2a', 3);
    for (const pts of cracks) {
      for (const g of [ctx, ectx]) {
        g.beginPath();
        g.moveTo(pts[0][0], pts[0][1]);
        pts.slice(1).forEach(([px, py]) => g.lineTo(px, py));
        g.stroke();
      }
    }
    emissive = new THREE.CanvasTexture(ec);
    params = { roughness: 0.9, metalness: 0.05, emissive: new THREE.Color(0xff5a1f), emissiveIntensity: 1.1 };
  }

  return { map: tex(c), emissive, params };
}

function addPine(group: THREE.Group, x: number, z: number, scale: number, snowy: boolean): void {
  // Round 37: dark bark (#3b2f24) + cold grey-green needles (#2f4734) instead of
  // black trunks and near-black crowns — the glade stays dark, yet every shape
  // inside it is still legible.
  const trunk = new THREE.Mesh(
    new THREE.CylinderGeometry(0.25 * scale, 0.35 * scale, 2.2 * scale, 6),
    std(snowy ? 0x4a3b2c : 0x3b2f24, { roughness: 0.96 })
  );
  trunk.position.set(x, 1.06 * scale, z);
  group.add(trunk);
  const leafMat = std(snowy ? 0x40614f : 0x2f4734, { roughness: 0.95 });
  const snowMat = std(0xeef6fb, { roughness: 0.7 });
  for (let i = 0; i < 3; i++) {
    const cone = new THREE.Mesh(
      new THREE.ConeGeometry((2.1 - i * 0.55) * scale, 2.4 * scale, 7),
      snowy && i === 2 ? snowMat : leafMat
    );
    cone.position.set(x, (2.4 + i * 1.35) * scale, z);
    cone.castShadow = true;
    group.add(cone);
  }
}

function addPalm(group: THREE.Group, x: number, z: number): void {
  const lean = (Math.random() - 0.5) * 0.4;
  const trunk = new THREE.Mesh(new THREE.CylinderGeometry(0.22, 0.38, 6, 6), std(0x7a5230));
  trunk.position.set(x, 3, z);
  trunk.rotation.z = lean;
  group.add(trunk);
  const crown = new THREE.Group();
  crown.position.set(x - Math.sin(lean) * 3, 6, z);
  for (let i = 0; i < 7; i++) {
    const leaf = new THREE.Mesh(new THREE.ConeGeometry(0.5, 3.4, 4), std(0x3f6b2a, { roughness: 0.9 }));
    leaf.rotation.z = Math.PI / 2.4;
    leaf.rotation.y = (i / 7) * Math.PI * 2;
    leaf.position.set(Math.cos((i / 7) * Math.PI * 2) * 1.2, -0.3, Math.sin((i / 7) * Math.PI * 2) * 1.2);
    crown.add(leaf);
  }
  group.add(crown);
}

function addBrokenColumn(group: THREE.Group, x: number, z: number, h: number, color: number): void {
  const mat = stone(color);
  // Footings sink 4 cm into the sand: a box sitting with its bottom exactly on
  // y = 0 fights the floor plane along its whole footprint.
  const col = new THREE.Mesh(new THREE.CylinderGeometry(0.7, 0.8, h, 10), mat);
  col.position.set(x, h / 2 - 0.04, z);
  col.castShadow = true;
  col.receiveShadow = true;
  group.add(col);
  const base = new THREE.Mesh(new THREE.BoxGeometry(2, 0.5, 2), mat);
  base.position.set(x, 0.21, z);
  base.castShadow = true;
  base.receiveShadow = true;
  group.add(base);
  const shard = new THREE.Mesh(new THREE.CylinderGeometry(0.7, 0.7, 0.6, 10), mat);
  shard.position.set(x + 1.2, 0.26, z + 0.4);
  shard.rotation.z = Math.PI / 2;
  shard.castShadow = true;
  group.add(shard);
}

function addCrowdBerm(group: THREE.Group, color: number): void {
  const top = new THREE.Mesh(new THREE.RingGeometry(ARENA_RADIUS + 0.4, 29, 64), std(color));
  top.rotation.x = -Math.PI / 2;
  top.position.y = 1.2;
  top.receiveShadow = true;
  group.add(top);
  // The wall runs 4 cm into the sand: its bottom rim used to end on exactly
  // y = 0, i.e. on the floor plane, which flickered along the whole arena edge.
  const side = new THREE.Mesh(
    new THREE.CylinderGeometry(ARENA_RADIUS + 0.4, ARENA_RADIUS + 0.4, 1.24, 64, 1, true),
    std(color, { side: THREE.DoubleSide, roughness: 0.95 })
  );
  side.position.y = 0.58;
  group.add(side);
  // Grime band where the wall meets the sand — contact occlusion + contrast.
  const grime = new THREE.Mesh(
    new THREE.RingGeometry(ARENA_RADIUS - 0.05, ARENA_RADIUS + 0.45, 64),
    paintedGroundMaterial({ color: 0x3b3123, opacity: 0.35, roughness: 1 }, 'mark')
  );
  layFlat(grime, MARK_Y + 0.0014, 'mark');
  group.add(grime);
}

function placeAround(
  count: number,
  radius: number,
  fn: (x: number, z: number, angle: number, i: number) => void,
  offset = 0
): void {
  for (let i = 0; i < count; i++) {
    const a = (i / count) * Math.PI * 2 + offset;
    fn(Math.cos(a) * radius, Math.sin(a) * radius, a, i);
  }
}

export function buildLocation(scene: THREE.Scene, def: LocationDef): BuiltLocation {
  const group = new THREE.Group();
  scene.add(group);
  const hazards: ArenaHazard[] = [];
  const flames: THREE.Mesh[] = [];
  const lights: THREE.PointLight[] = [];
  const animated: { mesh: THREE.Object3D; spin: number }[] = [];
  const pulsing: THREE.MeshStandardMaterial[] = [];
  let spectators: SpectatorState[] = [];
  let spectatorMeshes = new Map<string, THREE.Group>();

  /** Flat accent medallion baked onto the sand: each arena gets its own sigil. */
  const addFloorEmblem = (color: number, inner: number, outer: number) => {
    // Painted sigil: lit sand paint, no depth write, its own rung of the ladder
    // (the old 0.025/0.026 pair sat exactly in the combat-trace band).
    const ring = new THREE.Mesh(
      new THREE.RingGeometry(inner, outer, 48),
      paintedGroundMaterial({ color, opacity: 0.45, roughness: 0.95 }, 'mark')
    );
    layFlat(ring, MARK_Y, 'mark');
    group.add(ring);
    const disc = new THREE.Mesh(
      new THREE.CircleGeometry(inner * 0.45, 32),
      paintedGroundMaterial({ color, opacity: 0.28, roughness: 0.95 }, 'mark')
    );
    layFlat(disc, MARK_Y + 0.0008, 'mark');
    group.add(disc);
  };

  if (def.id === 'colosseum') {
    const env = buildColosseumEnvironment(group);
    hazards.push(...env.hazards);
    flames.push(...env.brazierFlames);
    lights.push(...env.brazierLights);
    const crowd = createSpectators(group);
    spectators = crowd.spectators;
    spectatorMeshes = crowd.spectatorMeshes;
    // Marble champion statues between the gates + laurel banners on the podium
    const marble = std(0xd8cfc0, { roughness: 0.6 });
    const bronzeDark = std(0x8a6a30, { roughness: 0.4, metalness: 0.7 });
    [0.5, 1.6, 3.6, 4.7, 5.8].forEach((ang, i) => {
      const x = Math.cos(ang) * (ARENA_RADIUS + 2.6);
      const z = Math.sin(ang) * (ARENA_RADIUS + 2.6);
      const ped = new THREE.Mesh(new THREE.BoxGeometry(1.4, 1.6, 1.4), std(0x9a917f, { roughness: 0.8 }));
      ped.position.set(x, 0.8, z);
      ped.castShadow = true;
      group.add(ped);
      const torsoS = new THREE.Mesh(new THREE.CylinderGeometry(0.42, 0.3, 1.1, 10), marble);
      torsoS.position.set(x, 2.15, z);
      torsoS.castShadow = true;
      group.add(torsoS);
      const headS = new THREE.Mesh(new THREE.SphereGeometry(0.26, 10, 8), marble);
      headS.position.set(x, 2.95, z);
      group.add(headS);
      const wreath = new THREE.Mesh(new THREE.TorusGeometry(0.28, 0.05, 6, 14), bronzeDark);
      wreath.rotation.x = Math.PI / 2.3;
      wreath.position.set(x, 3.05, z);
      group.add(wreath);
      const sword = new THREE.Mesh(new THREE.BoxGeometry(0.09, 1.5, 0.09), bronzeDark);
      sword.position.set(x + 0.55, 2.1, z);
      group.add(sword);
      if (i % 2 === 0) animated.push({ mesh: wreath, spin: 0.1 });
    });
    for (let i = 0; i < 8; i++) {
      const a = (i / 8) * Math.PI * 2 + 0.2;
      const pole = new THREE.Mesh(new THREE.CylinderGeometry(0.06, 0.06, 3.4, 6), bronzeDark);
      pole.position.set(Math.cos(a) * (ARENA_RADIUS + 0.4), 4.6, Math.sin(a) * (ARENA_RADIUS + 0.4));
      group.add(pole);
      const cloth = new THREE.Mesh(
        new THREE.PlaneGeometry(0.9, 1.7),
        new THREE.MeshStandardMaterial({ color: i % 2 ? 0x991b1b : 0xf59e0b, roughness: 0.85, side: THREE.DoubleSide })
      );
      cloth.position.set(Math.cos(a) * (ARENA_RADIUS + 0.4), 3.4, Math.sin(a) * (ARENA_RADIUS + 0.4));
      cloth.rotation.y = -a + Math.PI / 2;
      group.add(cloth);
      animated.push({ mesh: cloth, spin: 0.4 + (i % 3) * 0.2 });
    }
    addFloorEmblem(0xb98a2f, 3.2, 3.7);
  } else {
    // Arena floor
    const floor = makeFloor(def.id);
    // Every floor gets micro-relief: grain for sand, clods for earth, so the
    // low sun draws the surface instead of a flat plastic sheen.
    const grain = def.id === 'germania' ? earthNormalTexture(12) : sandNormalTexture(16);
    const farGrain = def.id === 'germania' ? earthNormalTexture(5) : sandNormalTexture(6);
    const floorMat = new THREE.MeshStandardMaterial({
      map: floor.map,
      // A faint self-lit copy of the floor texture prevents pitch-black arenas
      // when a location's sun is low (night forest, volcanic pit).
      emissive: new THREE.Color(floor.emissive ? 0xffffff : 0x9b8c78),
      emissiveMap: floor.emissive ?? floor.map,
      emissiveIntensity: floor.emissive ? 0.75 : 0.28,
      normalMap: grain,
      normalScale: new THREE.Vector2(def.id === 'germania' ? 0.9 : 0.55, def.id === 'germania' ? 0.9 : 0.55),
      ...floor.params,
    });
    if (floor.emissive) pulsing.push(floorMat);
    const floorMesh = new THREE.Mesh(new THREE.CircleGeometry(ARENA_RADIUS + 0.5, 64), floorMat);
    floorMesh.rotation.x = -Math.PI / 2;
    floorMesh.position.y = FLOOR_Y;
    floorMesh.receiveShadow = true;
    group.add(floorMesh);

    // Surrounding terrain so the horizon is never void — sunk 5 cm below the
    // playfield so the two discs never share a plane at the arena edge.
    const groundColor =
      def.id === 'carthage' ? 0x9c7442 : def.id === 'germania' ? 0x3a3426 : def.id === 'danube' ? 0xe6f1f7 : 0x231a17;
    const ground = new THREE.Mesh(
      new THREE.CircleGeometry(135, 48),
      std(groundColor, { roughness: 1, normalMap: farGrain, normalScale: new THREE.Vector2(1, 1) })
    );
    ground.rotation.x = -Math.PI / 2;
    ground.position.y = GROUND_Y;
    ground.receiveShadow = true;
    group.add(ground);

    const bermColor =
      def.id === 'carthage' ? 0x8f6b3f : def.id === 'germania' ? 0x2f2a1d : def.id === 'danube' ? 0xcfe3ee : 0x2e2522;
    addCrowdBerm(group, bermColor);

    if (def.id === 'carthage') {
      // Weathered sandstone walls (#8a7355) over dark stone (#6e5a42): the ruins
      // must read as solid mass against the pale dune floor, not as more sand.
      const sandStone = stone(0x8a7355, 0.94);
      const darkStone = stone(0x6e5a42, 0.95);
      placeAround(36, ARENA_RADIUS + 0.9, (x, z, a, i) => {
        if (Math.random() < 0.22) return;
        const h = 1 + Math.random() * 2.2;
        const block = new THREE.Mesh(new THREE.BoxGeometry(3.3, h, 1.2), i % 2 ? sandStone : darkStone);
        block.position.set(x, h / 2 - 0.03, z);
        block.rotation.y = -a + Math.PI / 2 + (Math.random() - 0.5) * 0.15;
        block.castShadow = true;
        block.receiveShadow = true;
        group.add(block);
      });
      placeAround(10, 31, (x, z) => addBrokenColumn(group, x, z, 2 + Math.random() * 5, 0x8a7355), 0.2);
      placeAround(14, 38 + Math.random() * 4, (x, z) => addPalm(group, x + (Math.random() - 0.5) * 6, z), 0.1);
      // Triumphal arch fragment on the east rim
      {
        const ax = ARENA_RADIUS + 7.5, az = 0;
        [-2.6, 2.6].forEach((off) => addBrokenColumn(group, ax, az + off, 7.5, 0xd9b27a));
        const lintel = new THREE.Mesh(new THREE.BoxGeometry(1.6, 1.4, 7.6), stone(0x8a7355, 0.93));
        lintel.position.set(ax, 8.1, az);
        lintel.castShadow = true;
        group.add(lintel);
        const relief = new THREE.Mesh(
          new THREE.BoxGeometry(1.7, 0.5, 6.2),
          std(0x8a5a1e, { roughness: 0.8, metalness: 0.15 })
        );
        relief.position.set(ax, 7.2, az);
        group.add(relief);
      }
      // Desert obelisk with a gilded pyramidion
      {
        const ob = new THREE.Mesh(new THREE.CylinderGeometry(0.7, 1.1, 7, 4), stone(0x8a7355, 0.93));
        ob.position.set(-(ARENA_RADIUS + 8), 3.46, 6);
        ob.rotation.y = Math.PI / 4;
        ob.castShadow = true;
        group.add(ob);
        const tip = new THREE.Mesh(
          new THREE.ConeGeometry(0.75, 0.9, 4),
          std(0xf59e0b, { metalness: 0.85, roughness: 0.25 })
        );
        tip.position.set(-(ARENA_RADIUS + 8), 7.4, 6);
        tip.rotation.y = Math.PI / 4;
        group.add(tip);
      }
      addFloorEmblem(0x8a5a1e, 3.4, 3.9);

      // Quicksand pits — swirling discs
      [0.3, 2.4, 4.4].forEach((ang, i) => {
        const x = Math.cos(ang) * 11;
        const z = Math.sin(ang) * 11;
        const [qc, qctx] = canvas(256);
        const g = qctx.createRadialGradient(128, 128, 4, 128, 128, 128);
        g.addColorStop(0, '#5c3a1c');
        g.addColorStop(0.6, '#8a5a2c');
        g.addColorStop(1, 'rgba(176,122,69,0)');
        qctx.fillStyle = g;
        qctx.fillRect(0, 0, 256, 256);
        qctx.strokeStyle = 'rgba(60,35,15,0.55)';
        qctx.lineWidth = 4;
        for (let s = 0; s < 5; s++) {
          qctx.beginPath();
          qctx.arc(128, 128, 20 + s * 20, s, s + 4.2);
          qctx.stroke();
        }
        const pit = new THREE.Mesh(
          new THREE.CircleGeometry(2.9, 32),
          makeFlatOverlay(
            new THREE.MeshStandardMaterial({
              map: tex(qc),
              transparent: true,
              roughness: 1,
              metalness: 0,
              side: THREE.DoubleSide,
            }),
            'hazard'
          )
        );
        layFlat(pit, HAZARD_Y, 'hazard');
        pit.position.x = x;
        pit.position.z = z;
        group.add(pit);
        animated.push({ mesh: pit, spin: 0.5 + i * 0.15 });
        hazards.push({ id: `quicksand_${i}`, kind: 'quicksand', x, z, radius: 2.6, damage: 0 });
      });
      [1.3, 3.4, 5.5].forEach((ang, i) => {
        const x = Math.cos(ang) * 7;
        const z = Math.sin(ang) * 7;
        addBrokenColumn(group, x, z, 2.2 + i * 0.4, 0x9c8a6b);
        hazards.push({ id: `pillar_${i}`, kind: 'pillar', x, z, radius: 0.95, damage: 18 });
      });
    } else if (def.id === 'germania') {
      // Dark bark (#3b2f24) for the palisade: it must cut a hard silhouette
      // against the pale sand ring, not dissolve into the night.
      const wood = std(0x3b2f24, { roughness: 0.97 });
      placeAround(96, ARENA_RADIUS + 0.45, (x, z) => {
        const h = 2.4 + Math.random() * 0.9;
        const stake = new THREE.Mesh(new THREE.CylinderGeometry(0.22, 0.24, h, 6), wood);
        stake.position.set(x, h / 2 - 0.03, z);
        stake.castShadow = true;
        stake.receiveShadow = true;
        group.add(stake);
        const tip = new THREE.Mesh(new THREE.ConeGeometry(0.24, 0.6, 6), wood);
        tip.position.set(x, h + 0.27, z);
        group.add(tip);
      });
      placeAround(46, 34, (x, z, _a, i) => {
        const r = 1 + (i % 3) * 0.18;
        addPine(group, x * r + (Math.random() - 0.5) * 5, z * r + (Math.random() - 0.5) * 5, 1.1 + Math.random() * 0.8, false);
      });
      // Wet grey boulders (#5d615e) in the treeline — cold stone mass that makes
      // the warm bronze armour pop out of the dark green background.
      const boulderMat = new THREE.MeshStandardMaterial({
        color: 0x5d615e,
        roughness: 0.62,
        metalness: 0.06,
        normalMap: stoneNormalTexture(4),
        normalScale: new THREE.Vector2(0.9, 0.9),
      });
      placeAround(12, 25.5, (x, z, _a, i) => {
        const s0 = 0.9 + (i % 4) * 0.35;
        const boulder = new THREE.Mesh(new THREE.DodecahedronGeometry(s0, 0), boulderMat);
        boulder.position.set(x + (Math.random() - 0.5) * 3, s0 * 0.55 - 0.06, z + (Math.random() - 0.5) * 3);
        boulder.rotation.set(Math.random(), Math.random() * 3, Math.random() * 0.4);
        boulder.scale.y = 0.72;
        boulder.castShadow = true;
        boulder.receiveShadow = true;
        group.add(boulder);
      }, 0.4);
      // Bonfires (burn like braziers, light the night)
      const ember = new THREE.MeshBasicMaterial({ color: 0xff7a1a });
      [0.5, 2.6, 4.7].forEach((ang, i) => {
        const x = Math.cos(ang) * 12;
        const z = Math.sin(ang) * 12;
        for (let l = 0; l < 4; l++) {
          const log = new THREE.Mesh(new THREE.CylinderGeometry(0.16, 0.18, 2.1, 6), std(0x3b2414));
          log.position.set(x, 0.21, z);
          log.rotation.z = Math.PI / 2;
          log.rotation.y = (l / 4) * Math.PI;
          group.add(log);
        }
        const flame = new THREE.Mesh(new THREE.ConeGeometry(0.8, 1.9, 8), ember);
        flame.position.set(x, 1.1, z);
        group.add(flame);
        flames.push(flame);
        const light = new THREE.PointLight(0xff8a2a, 8, 14);
        light.position.set(x, 2.2, z);
        group.add(light);
        lights.push(light);
        // Scorched circle under the logs: a hazard-layer overlay so it can never
        // share a plane with the quicksand/lava discs of other arenas.
        const ring = new THREE.Mesh(
          new THREE.RingGeometry(1.05, 1.5, 24),
          glowGroundMaterial({ color: 0x7a3d12, opacity: 0.55 }, 'hazard')
        );
        layFlat(ring, HAZARD_Y, 'hazard');
        ring.position.x = x;
        ring.position.z = z;
        group.add(ring);
        hazards.push({ id: `bonfire_${i}`, kind: 'bonfire', x, z, radius: 1.3, damage: 24 });
      });
      // Carved war totems with skulls + war drums around the palisade
      [0.2, 2.2, 4.2].forEach((ang, i) => {
        const x = Math.cos(ang) * (ARENA_RADIUS + 3.4);
        const z = Math.sin(ang) * (ARENA_RADIUS + 3.4);
        const pole = new THREE.Mesh(new THREE.CylinderGeometry(0.3, 0.38, 6.5, 8), std(0x2f1f10));
        pole.position.set(x, 3.21, z);
        pole.castShadow = true;
        group.add(pole);
        for (let k = 0; k < 3; k++) {
          const skull = new THREE.Mesh(
            new THREE.SphereGeometry(0.26 - k * 0.03, 8, 6),
            std(0xd8cfc0, { roughness: 0.9 })
          );
          skull.position.set(x, 5.6 - k * 0.75, z + 0.35);
          group.add(skull);
        }
        const drum = new THREE.Mesh(new THREE.CylinderGeometry(0.7, 0.7, 0.9, 12), std(0x4a2f18));
        drum.position.set(x + Math.cos(ang + 1) * 2.2, 0.42, z + Math.sin(ang + 1) * 2.2);
        drum.castShadow = true;
        group.add(drum);
        const skin = new THREE.Mesh(new THREE.CylinderGeometry(0.72, 0.72, 0.06, 12), std(0xd8cfc0, { roughness: 0.9 }));
        skin.position.copy(drum.position);
        skin.position.y = 0.93;
        group.add(skin);
        void i;
      });
      // Hanging skull lanterns: cold blue point lights in the dark
      [1.1, 3.3, 5.5].forEach((ang) => {
        const x = Math.cos(ang) * (ARENA_RADIUS + 1.6);
        const z = Math.sin(ang) * (ARENA_RADIUS + 1.6);
        const post = new THREE.Mesh(new THREE.CylinderGeometry(0.09, 0.11, 4.4, 6), std(0x2c1c10));
        post.position.set(x, 2.16, z);
        group.add(post);
        const lamp = new THREE.Mesh(
          new THREE.SphereGeometry(0.22, 8, 6),
          new THREE.MeshBasicMaterial({ color: 0x9be7ff })
        );
        lamp.position.set(x, 4.1, z);
        group.add(lamp);
        const l = new THREE.PointLight(0x9be7ff, 5, 12);
        l.position.set(x, 4.1, z);
        group.add(l);
        lights.push(l);
      });
      addFloorEmblem(0x4a5a3a, 3.0, 3.5);
    } else if (def.id === 'danube') {
      const iceMat = new THREE.MeshStandardMaterial({
        color: 0xbfe6ff,
        roughness: 0.08,
        metalness: 0.2,
        transparent: true,
        opacity: 0.82,
      });
      placeAround(30, ARENA_RADIUS + 1, (x, z) => {
        const h = 1.6 + Math.random() * 2.6;
        const shard = new THREE.Mesh(new THREE.ConeGeometry(1 + Math.random() * 0.6, h, 5), iceMat);
        shard.position.set(x, h / 2 - 0.05, z);
        shard.rotation.set((Math.random() - 0.5) * 0.3, Math.random() * 3, (Math.random() - 0.5) * 0.3);
        shard.castShadow = true;
        group.add(shard);
      });
      placeAround(40, 35, (x, z) => addPine(group, x + (Math.random() - 0.5) * 7, z + (Math.random() - 0.5) * 7, 1 + Math.random() * 0.7, true));
      // Frozen legion standards
      placeAround(4, ARENA_RADIUS + 2.2, (x, z) => {
        const pole = new THREE.Mesh(new THREE.CylinderGeometry(0.07, 0.07, 4.2, 6), std(0x6b5a3a));
        pole.position.set(x, 3.26, z);
        group.add(pole);
        const eagle = new THREE.Mesh(
          new THREE.OctahedronGeometry(0.4, 0),
          std(0xf59e0b, { metalness: 0.8, roughness: 0.3 })
        );
        eagle.position.set(x, 5.6, z);
        group.add(eagle);
      }, Math.PI / 4);
      // Aurora ribbons shimmering high above the ice
      for (let i = 0; i < 3; i++) {
        const aurora = new THREE.Mesh(
          new THREE.PlaneGeometry(46 - i * 9, 5 - i),
          new THREE.MeshBasicMaterial({
            color: [0x5eead4, 0x93c5fd, 0xc4b5fd][i],
            transparent: true, opacity: 0.16, side: THREE.DoubleSide,
            blending: THREE.AdditiveBlending, depthWrite: false, fog: false,
          })
        );
        aurora.position.set(-6 + i * 8, 26 + i * 3, -52 - i * 6);
        aurora.rotation.set(0.15, 0.3 + i * 0.2, 0.12 * (i - 1));
        group.add(aurora);
        animated.push({ mesh: aurora, spin: 0.02 + i * 0.008 });
      }
      // Frozen waterfall wall on the north rim
      {
        const wall = new THREE.Mesh(
          new THREE.BoxGeometry(26, 9, 1.6),
          new THREE.MeshStandardMaterial({
            color: 0x9fd4e8, roughness: 0.12, metalness: 0.1,
            transparent: true, opacity: 0.75,
          })
        );
        wall.position.set(0, 4.5, -(ARENA_RADIUS + 12));
        group.add(wall);
        for (let i = 0; i < 9; i++) {
          const spike = new THREE.Mesh(
            new THREE.ConeGeometry(0.35, 1.6 + (i % 3), 5),
            new THREE.MeshStandardMaterial({ color: 0xd6f4ff, roughness: 0.1 })
          );
          spike.position.set(-12 + i * 3, 0.8, -(ARENA_RADIUS + 11.2));
          spike.rotation.x = Math.PI;
          group.add(spike);
        }
      }
      // Glowing ice-crystal cluster east of the arena
      {
        const cx = ARENA_RADIUS + 6.5, cz = 3;
        for (let i = 0; i < 7; i++) {
          const a = (i / 7) * Math.PI * 2;
          const cry = new THREE.Mesh(
            new THREE.OctahedronGeometry(0.5 + (i % 3) * 0.25, 0),
            new THREE.MeshStandardMaterial({
              color: 0x9be7ff, roughness: 0.1, metalness: 0.2,
              emissive: new THREE.Color(0x1d4e5f), emissiveIntensity: 0.8,
            })
          );
          cry.position.set(cx + Math.cos(a) * 1.6, 0.7 + (i % 2) * 0.5, cz + Math.sin(a) * 1.6);
          cry.castShadow = true;
          group.add(cry);
        }
        const cl = new THREE.PointLight(0x9be7ff, 6, 14);
        cl.position.set(cx, 2.2, cz);
        group.add(cl);
        lights.push(cl);
      }
      addFloorEmblem(0x2e6f8e, 3.2, 3.7);
      // Ice holes
      [0.8, 2.9, 5.0].forEach((ang, i) => {
        const x = Math.cos(ang) * 10.5;
        const z = Math.sin(ang) * 10.5;
        const water = new THREE.Mesh(
          new THREE.CircleGeometry(2.3, 28),
          makeFlatOverlay(
            new THREE.MeshStandardMaterial({
              color: 0x0b2a3d,
              roughness: 0.12,
              metalness: 0.35,
              side: THREE.DoubleSide,
            }),
            'hazard'
          )
        );
        layFlat(water, HAZARD_Y, 'hazard');
        water.position.x = x;
        water.position.z = z;
        group.add(water);
        const rim = new THREE.Mesh(
          new THREE.RingGeometry(2.2, 2.7, 28),
          glowGroundMaterial({ color: 0xeaf6ff, opacity: 0.9 }, 'hazardTop')
        );
        layFlat(rim, HAZARD_TOP_Y, 'hazardTop');
        rim.position.x = x;
        rim.position.z = z;
        group.add(rim);
        hazards.push({ id: `icehole_${i}`, kind: 'icehole', x, z, radius: 2.2, damage: 30 });
      });
    } else if (def.id === 'pompeii') {
      const ruin = stone(0x57534e, 0.95);
      placeAround(34, ARENA_RADIUS + 0.9, (x, z, a) => {
        if (Math.random() < 0.18) return;
        const h = 1.2 + Math.random() * 2.6;
        const block = new THREE.Mesh(new THREE.BoxGeometry(3.4, h, 1.3), ruin);
        block.position.set(x, h / 2 - 0.03, z);
        block.rotation.y = -a + Math.PI / 2;
        block.castShadow = true;
        block.receiveShadow = true;
        group.add(block);
      });
      placeAround(8, 31, (x, z) => addBrokenColumn(group, x, z, 2 + Math.random() * 4.5, 0x6b6560), 0.35);

      // Vesuvius on the horizon
      const volcano = new THREE.Mesh(new THREE.ConeGeometry(46, 38, 24, 1, true), std(0x2a1a14, { roughness: 1 }));
      volcano.position.set(-18, 17, -96);
      group.add(volcano);
      const crater = new THREE.Mesh(
        new THREE.ConeGeometry(9, 6, 16),
        new THREE.MeshBasicMaterial({ color: 0xff4a12, fog: false })
      );
      crater.position.set(-18, 34, -96);
      group.add(crater);
      const plume = new THREE.Mesh(
        new THREE.SphereGeometry(16, 12, 10),
        new THREE.MeshBasicMaterial({ color: 0x2b1712, transparent: true, opacity: 0.75, fog: false })
      );
      plume.position.set(-14, 52, -100);
      plume.scale.set(1.4, 0.8, 1);
      group.add(plume);
      animated.push({ mesh: plume, spin: 0.05 });
      const glow = new THREE.PointLight(0xff4a12, 30, 120);
      glow.position.set(-18, 36, -90);
      group.add(glow);

      // Collapsed temple pediment on the west rim
      {
        const px = -(ARENA_RADIUS + 7), pz = -4;
        const slab = new THREE.Mesh(new THREE.BoxGeometry(1.2, 7.5, 9), std(0x6b6560));
        slab.position.set(px, 3.4, pz);
        slab.rotation.z = 0.5;
        slab.castShadow = true;
        group.add(slab);
        [-2.6, 0, 2.6].forEach((off) => addBrokenColumn(group, px + 1.4, pz + off, 4.5, 0x7d766f));
      }
      // Breathing ember vents between the lava pools
      [0.2, 2.2, 4.3, 5.7].forEach((ang, i) => {
        const x = Math.cos(ang) * 15.5;
        const z = Math.sin(ang) * 15.5;
        const vent = new THREE.Mesh(
          new THREE.ConeGeometry(1.1, 1.1, 9, 1, true),
          std(0x241512, { roughness: 1, side: THREE.DoubleSide })
        );
        vent.position.set(x, 0.55, z);
        group.add(vent);
        const glowMat = new THREE.MeshStandardMaterial({
          color: 0xff5a1f, emissive: new THREE.Color(0xff3d0a), emissiveIntensity: 1.2,
        });
        const glowDisc = new THREE.Mesh(new THREE.CircleGeometry(0.85, 18), glowMat);
        glowDisc.rotation.x = -Math.PI / 2;
        glowDisc.position.set(x, 0.66, z);
        group.add(glowDisc);
        pulsing.push(glowMat);
        const vl = new THREE.PointLight(0xff5a1f, 4, 9);
        vl.position.set(x, 1.6, z);
        group.add(vl);
        lights.push(vl);
        void i;
      });
      addFloorEmblem(0x7a2a12, 3.0, 3.5);
      // Lava pools
      [0.9, 3.0, 5.1].forEach((ang, i) => {
        const x = Math.cos(ang) * 10.5;
        const z = Math.sin(ang) * 10.5;
        const lavaMat = makeFlatOverlay(
          new THREE.MeshStandardMaterial({
            color: 0xff5a1f,
            emissive: new THREE.Color(0xff3d0a),
            emissiveIntensity: 1.4,
            roughness: 0.6,
            side: THREE.DoubleSide,
          }),
          'hazard'
        );
        pulsing.push(lavaMat);
        const pool = new THREE.Mesh(new THREE.CircleGeometry(2.4, 28), lavaMat);
        layFlat(pool, HAZARD_Y, 'hazard');
        pool.position.x = x;
        pool.position.z = z;
        group.add(pool);
        const crust = new THREE.Mesh(
          new THREE.RingGeometry(2.3, 2.9, 28),
          paintedGroundMaterial({ color: 0x1a1210, opacity: 0.95, roughness: 1 }, 'hazardTop')
        );
        layFlat(crust, HAZARD_TOP_Y, 'hazardTop');
        crust.position.x = x;
        crust.position.z = z;
        group.add(crust);
        const light = new THREE.PointLight(0xff5a1f, 7, 10);
        light.position.set(x, 1.6, z);
        group.add(light);
        lights.push(light);
        hazards.push({ id: `lava_${i}`, kind: 'lava', x, z, radius: 2.4, damage: 26 });
      });
    }

    const palette =
      def.id === 'carthage'
        ? [0xd6b27c, 0xf5e6c8, 0x9a3412, 0x0f766e, 0xa16207]
        : def.id === 'germania'
        ? [0x3f2a1d, 0x52525b, 0x7c5f3d, 0x365314, 0x1c1917]
        : def.id === 'danube'
        ? [0x7c8ea0, 0x1e3a5f, 0x8b5e34, 0xe2e8f0, 0x475569]
        : [0x44403c, 0x7f1d1d, 0x78716c, 0xd6d3d1, 0x292524];
    const crowd = createSpectators(group, {
      tiers: [
        { tierIndex: 0, radius: 22.3, y: 1.2, count: 54 },
        { tierIndex: 1, radius: 25.2, y: 1.2, count: 44 },
      ],
      palette,
      background: false,
    });
    spectators = crowd.spectators;
    spectatorMeshes = crowd.spectatorMeshes;
  }

  const atmosphere = createAtmosphere(group, def.atmosphere);

  // Layered fire: white-hot core, additive glow, flicker light and rising embers
  let fire: FireFx | null = null;
  if (flames.length > 0) {
    const warm = def.id === 'pompeii' ? 0xff4a12 : def.id === 'germania' ? 0xff9a3a : 0xff7a1a;
    fire = createFireFx(group, flames, {
      color: warm,
      lightColor: warm,
      emberColor: def.id === 'germania' ? 0xffb45a : 0xffa040,
      withLights: false, // arena builder already provides brazier point lights
    });
  }

  // Sun shafts through the open sky — only where there is a blazing sun overhead
  let rays: GodRays | null = null;
  if (def.id === 'colosseum') {
    rays = createGodRays(group, { count: 3, color: 0xffe0a8, topY: 17, height: 17, spread: 14 });
  } else if (def.id === 'carthage') {
    rays = createGodRays(group, { count: 3, color: 0xffb066, topY: 20, height: 20, spread: 15 });
  }

  return {
    group,
    hazards,
    flames,
    lights,
    spectators,
    spectatorMeshes,
    atmosphere,
    update: (time: number, dt: number, fx?: FxManager) => {
      atmosphere.update(time, dt);
      fire?.update(time, dt, fx);
      rays?.update(time, dt);
      for (const a of animated) a.mesh.rotation.z += a.spin * dt;
      for (const m of pulsing) m.emissiveIntensity = 1.05 + Math.sin(time * 2.4) * 0.35;
    },
    dispose: () => {
      fire?.dispose();
      rays?.dispose();
      scene.remove(group);
      group.traverse((obj) => {
        const mesh = obj as THREE.Mesh;
        if (mesh.geometry) mesh.geometry.dispose();
        const mat = mesh.material as THREE.Material | THREE.Material[] | undefined;
        if (Array.isArray(mat)) mat.forEach((m) => m.dispose());
        else mat?.dispose();
      });
    },
  };
}

/* ---------------- Selected location (persisted) ---------------- */

const SELECTED_KEY = 'arena-victrix-location';

export function loadSelectedLocation(): LocationId {
  if (typeof window === 'undefined') return 'colosseum';
  try {
    const raw = window.localStorage.getItem(SELECTED_KEY);
    if (raw && LOCATION_BY_ID[raw as LocationId]) return raw as LocationId;
  } catch {
    /* storage blocked */
  }
  return 'colosseum';
}

export function saveSelectedLocation(id: LocationId): void {
  try {
    window.localStorage.setItem(SELECTED_KEY, id);
  } catch {
    /* storage blocked */
  }
}
