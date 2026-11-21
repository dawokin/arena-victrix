import * as THREE from 'three';
import { arenaAudio } from './audio';
import {
  ABILITY_META,
  applyUpgradeToProgression,
  dashRechargeSeconds,
  spendDashCharge,
  tickDashCharges,
  ARENA_CONTRACTS,
  BERSERK_BASE_DURATION,
  buildUpgradeChoices,
  getSummonCost,
  getThreatTierForTime,
  getXpRequirement,
  RAGE_MAX,
  SPECTATOR_ROLES,
  WEAPONS,
  canUseShield,
  weaponMobility,
  weaponSpecial,
} from './catalog';
import { GameSettings, loadSettings } from './settings';
import {
  AFFIXES,
  computeRunLaurels,
  getBossStats,
  getWaveAffixPool,
  getWaveConfig,
  rollAffixes,
  toRoman,
  WaveConfig,
} from './waves';
import { computeMetaStats, loadMeta, MetaStats, saveMeta } from './meta';
import {
  createEliteBeam,
  createFighterRig,
  createWeaponMesh,
  Atmosphere,
  FighterVisual,
} from './meshFactory';
import { configureWeaponGrip, disposeTree, enemyWeaponId } from './meshFactory';
import { createGraphicsPipeline, GRADE_PRESETS, GraphicsPipeline } from './graphics';
import { FxManager } from './fx';
import { animateRig, applyCastPose, applyMotionPose, clearCastPose, poseTwoHandedGrip, setWeaponTint } from './rig';
import { auraSpecFor, syncAura } from './aura';
import { createHpArc, updateHpArc } from './hpArc';
import { staminaFraction } from './arcMath';
import { stripKeyHints } from './keyHints';
import { TutorialController, TutorialEventType, TutorialSetup, markTutorialDone } from './tutorial';
import { AIM_DISTANCE, detectMobileDevice, nearestTargetDir, touchAttackIntent, touchInput, walkFactor } from './touchInput';
import { COMBO_WINDOW, comboMultiplier, comboState, crossedTier } from './combo';
import { corpseFromFighter, CorpseSpawn, Ragdoll } from './ragdoll';
import { createHeroLight } from './firefx';
import { BOSSES, FINISHER_RANGE, FINISHER_THRESHOLD, finisherPrompt, getBossForLocation, sampleFinisher } from './bosses';
import { GREEN_WINDUP_SECONDS, archerRecovery, planArcherAttack, volleyAngles, pickRicochetTargets, SAGITTARIUS_GREEN_CHANCE } from './ranged';
import { CAST_PROFILES, SWING_PROFILES, sampleCast, sampleSwing, sampleRoll, sampleSpearCharge, sampleSpecial, ROLL_DURATION, SPEAR_CHARGE_DURATION, SPECIAL_DURATION, LEAP_AIR_TIME, sampleFinisherPose, AbilityIdForAnim, MotionPose } from './weaponAnim';
import { getLang, localizeBanner, localizeLabel } from './i18n';
import {
  applyLocationToWave,
  BuiltLocation,
  buildLocation,
  eventInterval,
  getLocation,
  isLocationUnlocked,
  LocationDef,
  LocationId,
  loadSelectedLocation,
  recordLocationWave,
  saveSelectedLocation,
  normalizeLighting,
} from './locations';
import {
  ClientInput,
  DuelState,
  NetMessage,
  NetMode,
  NetSession,
  RemoteFighter,
  WorldSnapshot,
} from './net';
import {
  ARENA_RADIUS,
  BACKSTAB_DAMAGE_MULT,
  computeThrowVelocity,
  findBestGrabTarget,
  findNearestFighter,
  findNearestSpectator,
  intersectRayWithYPlane,
  isBackstab,
  isPerfectParry,
  promoteSpectatorToFighter,
  pointToSegmentDistance,
  resolveArenaWallCollision,
  resolveFighterCollision,
} from './physics';
import {
  AbilityId,
  ArenaBanner,
  ArenaContractDef,
  ArenaContractInfo,
  ArenaHazard,
  ContractMetric,
  EnemyArchetype,
  FighterState,
  FloatingLabel,
  GamePhase,
  GrabInfo,
  HoverTargetInfo,
  HudSnapshot,
  MouseMode,
  PickupState,
  PlayerProgression,
  ProjectileState,
  SpectatorRole,
  SpectatorState,
  SummonPromptInfo,
  UpgradeOption,
  WeaponId,
} from './types';

// Close-quarters grappling tuning
const GRAB_RANGE_BASE = 3.8; // you must be this close to lift a gladiator
const GRAB_LEASH = 6.5; // a lifted gladiator cannot be dragged further than this from you
const GRAB_MAX_HOLD = 3.0; // seconds before a held gladiator wriggles free
const GRAB_COOLDOWN = 6.5;
const SHOVE_RANGE = 3.4;
const SHOVE_COOLDOWN = 2.4;
const SUMMON_RANGE = 9.0; // how close to the stands you must be to recruit a spectator

interface ShockwaveEffect {
  mesh: THREE.Mesh;
  life: number;
  maxLife: number;
  maxScale: number;
}

interface EngineCallbacks {
  onHudUpdate: (snapshot: HudSnapshot) => void;
  onFloatingLabel: (label: FloatingLabel) => void;
}

type MotionKind = 'none' | 'roll' | 'spear_charge' | 'special';

type StrikeKind = 'lightning' | 'meteor' | 'icicle' | 'sand';

/** Testudo Formation: share of incoming damage that still gets through. */
const TESTUDO_DAMAGE_MULT = 0.4;
/** Testudo Formation: movement multiplier while locked in. */
const TESTUDO_MOVE_MULT = 0.7;
/** Gladiator's Thirst: extra lifesteal on melee hits. */
const THIRST_LIFESTEAL = 0.22;

/** Casting time of each boss signature attack (the weapon glows red for this long). */
const BOSS_CAST_SECONDS: Record<'pilums' | 'sand_burst' | 'lightning' | 'ice_spikes' | 'meteors', number> = {
  pilums: 0.95,
  sand_burst: 0.8,
  lightning: 0.9,
  ice_spikes: 0.85,
  meteors: 1.0,
};

interface AnimState {
  swingTimer: number;
  swingWeapon: WeaponId;
  swingComboFlip: number;
  cast: { id: AbilityIdForAnim; t: number } | null;
  /** Boss-finisher performance (drives the hero's whole body through the cinematic). */
  finisher: { t: number; duration: number; beats: { t: number; kind: string }[] } | null;
  motionKind: MotionKind;
  motionTimer: number;
  motionSpecialId: string;
}

const newAnimState = (): AnimState => ({
  swingTimer: -1,
  swingWeapon: 'gladius',
  swingComboFlip: 1,
  cast: null,
  finisher: null,
  motionKind: 'none',
  motionTimer: 0,
  motionSpecialId: '',
});

export class ColosseumEngine {
  private container: HTMLElement;
  private callbacks: EngineCallbacks;

  private scene: THREE.Scene;
  private camera: THREE.PerspectiveCamera;
  private renderer: THREE.WebGLRenderer;
  private animFrameId = 0;
  private lastTimestamp = 0;
  private disposed = false;

  // Environment
  private hazards: ArenaHazard[] = [];
  private brazierFlames: THREE.Mesh[] = [];
  private brazierLights: THREE.PointLight[] = [];
  private spectators: SpectatorState[] = [];
  private spectatorMeshes = new Map<string, THREE.Group>();

  // Dynamic entities
  private fighters: FighterState[] = [];
  private fighterVisuals = new Map<string, FighterVisual>();
  private projectiles: ProjectileState[] = [];
  private projectileMeshes = new Map<string, THREE.Group>();
  private pickups: PickupState[] = [];
  private pickupMeshes = new Map<string, THREE.Group>();
  private shockwaves: ShockwaveEffect[] = [];

  // Grab visual helpers
  private grabTetherLine: THREE.Line;
  private grabDropRing: THREE.Mesh;
  private hoverRing: THREE.Mesh;

  // Game state
  private phase: GamePhase = 'title';
  private elapsedTime = 0;
  private currentTier = 1;
  private spawnTimer = 1.2;
  private hitstopTimer = 0;
  private shakeIntensity = 0;
  private crowdFavor = 20;
  private killStreak = 0;
  private streakTimer = 0;
  // Rampage juice: cinematic slow-motion + a HUD pulse + a finisher zoom.
  private slowmoTimer = 0;
  private comboFlash = 0;
  private cineZoom = 1;
  private contractsCompleted = 0;
  private activeContract: ArenaContractDef | null = null;
  private activeContractTarget = 0;
  private contractBaseline = 0;
  private hazardCooldowns = new Map<string, number>();
  // Rage / Berserk
  private rage = 0;
  private combatIdleTimer = 0;
  private berserkExtension = 0;
  // Shove & Grab
  private grabCooldown = 0;
  private shoveCooldown = 0;
  private grabHoldTimer = 0;
  private grabKeyHeld = false;
  private grabKeyPendingTimer = 0;
  private grabPressStartedAt = 0;
  private grabPressStartMouse = { x: 0, y: 0 };
  private summonDiscountTimer = 0;
  private settings: GameSettings = loadSettings();

  // Endless wave director
  private wave = 0;
  private waveCfg: WaveConfig = getWaveConfig(1);
  private waveTimer = 0;
  private waveBudgetLeft = 0;
  private bossId: string | null = null;
  private bossKills = 0;
  /** Epic finisher cinematic state (null when inactive). */
  private finisher: {
    bossId: string;
    kind: import('./types').BossKindId;
    t: number;
    fired: number[];
    px: number; pz: number;
  } | null = null;
  private wavesCleared = 0;

  // Meta progression (Barracks power-ups, persisted between runs)
  private meta: MetaStats = computeMetaStats(loadMeta());
  private reviveCharges = 0;
  private lastRunLaurels = 0;

  // Multiplayer (host-authoritative)
  netMode: 'solo' | NetMode = 'solo';
  private netSession: NetSession | null = null;
  private guestId: string | null = null;
  private guestInput: ClientInput | null = null;
  private guestRespawnTimer = 0;
  private duel: DuelState = { round: 1, winsHost: 0, winsGuest: 0, phase: 'fight', timer: 0, winner: null };
  private snapshotTimer = 0;
  private netLabels: WorldSnapshot['labels'] = [];
  private labelCounter = 1;

  // Rendering: post-processing pipeline + pooled VFX
  private pipeline: GraphicsPipeline | null = null;
  private fx!: FxManager;
  private heroLights: ReturnType<typeof createHeroLight>[] = [];

  // Atmosphere & elite auras
  private atmosphere: Atmosphere | null = null;
  private beams = new Map<string, THREE.Group>();

  // Campaign locations
  private hemi!: THREE.HemisphereLight;
  private ambient!: THREE.AmbientLight;
  private sun!: THREE.DirectionalLight;
  private locDef: LocationDef = getLocation('colosseum');
  private builtLocation: BuiltLocation | null = null;
  private locationConqueredThisRun = false;
  private locationAlreadyConquered = false;
  private eventTimer = 6;
  private strikes: {
    x: number;
    z: number;
    radius: number;
    timer: number;
    total: number;
    damage: number;
    color: number;
    /** Visual/impact flavour; defaults to the location's weather event. */
    kind?: StrikeKind;
    /** Boss-cast strikes hurt gladiators and conscripts, never other enemies. */
    hostile?: boolean;
    /** Player-cast strikes (Greek Fire) burn enemies only and never hurt the gladiators. */
    friendly?: boolean;
    ring: THREE.Mesh;
    fill: THREE.Mesh;
  }[] = [];
  private hazardTickTimers = new Map<string, number>();
  private entityIdCounter = 1;
  private labelIdCounter = 1;
  private lastDamageLabelTime = -1;
  /** Weapon & ability animation timelines (host authoritative). */
  /** Per-fighter animation timelines: the host and the co-op partner each animate on their own. */
  private anims = new Map<string, AnimState>();
  private whirlFollowup = 0;
  private whirlOwnerId = 'player';
  private bannerIdCounter = 1;
  private recentBanner: ArenaBanner | null = null;
  private bannerClearTimer = 0;
  private pendingLevelChoices: UpgradeOption[] = [];

  // Camera
  private camZoom = 1.0;
  private camTarget = new THREE.Vector3(0, 0, 0);

  // Input state
  private keys = new Set<string>();
  private mouseNdc = new THREE.Vector2(0, 0);
  private mouseClient = { x: 0, y: 0 };
  /** Last known cursor position in client pixels (null until the mouse moved over the canvas). */
  private lastMouseClient: { x: number; y: number } | null = null;
  /** The training level (null in normal play). */
  private tutorial: TutorialController | null = null;
  private tutorialLastPos = { x: 0, z: 0 };
  /** Touch-control bookkeeping (see applyTouchInput). */
  private touchBlockHeld = false;
  private touchGrabHeld = false;
  private touchAttackOn = false;
  private touchAttackBtnWas = false;
  private raycaster = new THREE.Raycaster();
  private aimWorld = new THREE.Vector3(0, 0, 1);
  private mouseMode: MouseMode = 'attack';
  private lmbDown = false;
  private rmbDown = false;

  // Grab state
  private grabbedTarget: {
    targetType: 'fighter' | 'spectator';
    targetId: string;
    label: string;
    lastX: number;
    lastZ: number;
    throwVx: number;
    throwVz: number;
    overArena: boolean;
    viaKey: boolean;
  } | null = null;
  private hoverTarget: HoverTargetInfo | null = null;

  // Player & Progression
  private player!: FighterState;
  private progression!: PlayerProgression;

  // Leap state for seismic_leap
  /** Per-fighter so a partner's leap in co-op never drags the host through the air too. */
  private leaps = new Map<string, { t: number; sx: number; sz: number; ex: number; ez: number }>();

  // HUD throttle
  private hudSyncTimer = 0;

  constructor(container: HTMLElement, callbacks: EngineCallbacks) {
    this.container = container;
    this.callbacks = callbacks;

    this.scene = new THREE.Scene();
    this.scene.background = new THREE.Color(0x1c140e);
    this.scene.fog = new THREE.FogExp2(0x261a12, 0.0085);

    const w = Math.max(1, container.clientWidth);
    const h = Math.max(1, container.clientHeight);
    this.camera = new THREE.PerspectiveCamera(52, w / h, 0.5, 160);
    this.camera.position.set(0, 31, 15);
    this.camera.lookAt(0, 0, 0);

    this.renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
    this.renderer.setSize(w, h);
    // Phones: a lower pixel-ratio cap keeps the 3D arena smooth (and the battery alive).
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio, detectMobileDevice() ? 1.5 : 2));
    // Honour the saved choice from the first frame (it used to be applied only after toggling).
    this.renderer.shadowMap.enabled = this.settings.shadows;
    this.renderer.shadowMap.type = THREE.PCFShadowMap;
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.08;
    container.appendChild(this.renderer.domElement);

    // Pooled particles, blood decals, slash ribbons + bloom/grade post chain
    this.fx = new FxManager(this.scene, { gore: true });
    this.pipeline = createGraphicsPipeline(this.renderer, this.scene, this.camera, this.settings.graphics);
    this.pipeline.setGrade(GRADE_PRESETS[loadSelectedLocation()] ?? {});

    // Key lighting — retinted per location (sunset desert, stormy night, pale ice, volcanic glow)
    const hemi = new THREE.HemisphereLight(0xfff1d6, 0x5c3d24, 0.85);
    this.hemi = hemi;
    this.ambient = new THREE.AmbientLight(0xffffff, 0.55);
    this.scene.add(this.ambient);
    this.scene.add(hemi);

    const sun = new THREE.DirectionalLight(0xffe2b0, 2.15);
    this.sun = sun;
    sun.position.set(22, 42, 18);
    sun.castShadow = true;
    sun.shadow.mapSize.set(2048, 2048);
    sun.shadow.camera.near = 5;
    sun.shadow.camera.far = 110;
    const d = 32;
    sun.shadow.camera.left = -d;
    sun.shadow.camera.right = d;
    sun.shadow.camera.top = d;
    sun.shadow.camera.bottom = -d;
    sun.shadow.bias = -0.0008;
    this.scene.add(sun);

    this.buildLocationScene(loadSelectedLocation());

    // Grab visuals
    const tetherGeo = new THREE.BufferGeometry().setFromPoints([
      new THREE.Vector3(0, 0, 0),
      new THREE.Vector3(0, 3, 0),
    ]);
    this.grabTetherLine = new THREE.Line(
      tetherGeo,
      new THREE.LineBasicMaterial({ color: 0xfacc15, transparent: true, opacity: 0.9 })
    );
    this.grabTetherLine.visible = false;
    this.scene.add(this.grabTetherLine);

    this.grabDropRing = new THREE.Mesh(
      new THREE.RingGeometry(0.95, 1.35, 28),
      new THREE.MeshBasicMaterial({
        color: 0x22c55e,
        transparent: true,
        opacity: 0.78,
        side: THREE.DoubleSide,
      })
    );
    this.grabDropRing.rotation.x = -Math.PI / 2;
    this.grabDropRing.visible = false;
    this.scene.add(this.grabDropRing);

    this.hoverRing = new THREE.Mesh(
      new THREE.RingGeometry(0.85, 1.15, 24),
      new THREE.MeshBasicMaterial({
        color: 0xfacc15,
        transparent: true,
        opacity: 0.85,
        side: THREE.DoubleSide,
      })
    );
    this.hoverRing.rotation.x = -Math.PI / 2;
    this.hoverRing.visible = false;
    this.scene.add(this.hoverRing);

    this.resetWorldState('title');
    this.bindEvents();
    this.lastTimestamp = performance.now();
    this.loop(this.lastTimestamp);
  }

  /**
   * Barracks power-ups fold straight into the run's progression stats so every
   * existing combat formula respects permanent meta upgrades.
   */
  private applyMetaToProgression(): void {
    const p = this.progression.passives;
    const m = this.meta;
    p.damageMult *= m.damageMult;
    p.backstabBonus += m.backstabBonus;
    p.moveSpeedMult *= m.moveSpeedMult;
    p.cooldownMult *= m.cooldownMult;
    p.grabCooldownMult *= m.grabCooldownMult;
    p.rageGainMult *= m.rageGainMult;
    p.berserkDurationBonus += m.berserkDurationBonus;
    p.conscriptPowerMult += m.allyPowerMult;
    p.bonusMaxHp += m.maxHpBonus;
    this.progression.denarii += m.startDenarii;
    if (m.extraStartWeapon && !this.progression.unlockedWeapons.includes(m.extraStartWeapon)) {
      this.progression.unlockedWeapons.push(m.extraStartWeapon);
      this.progression.weaponRanks[m.extraStartWeapon] = 1;
    }
  }

  /** Denarii income is scaled by the Greed power-up. */
  private awardDenarii(amount: number, silent = false): number {
    const gained = Math.max(0, Math.round(amount * this.meta.denariiMult));
    this.progression.denarii += gained;
    if (!silent && gained > 0) arenaAudio.playCoin();
    return gained;
  }

  private contractMetricValue(metric: ContractMetric): number {
    if (metric === 'kills') return this.progression.kills;
    if (metric === 'backstabs') return this.progression.backstabs;
    if (metric === 'greenCounters') return this.progression.greenCounters;
    if (metric === 'wallSlams') return this.progression.wallSlams;
    if (metric === 'brazierSlams') return this.progression.brazierSlams;
    return this.progression.spectatorsTossed;
  }

  private assignNextContract(): void {
    const pool = ARENA_CONTRACTS.filter((c) => c.metric !== this.activeContract?.metric);
    const def = pool[Math.floor(Math.random() * pool.length)] || ARENA_CONTRACTS[0];
    this.activeContract = def;
    this.activeContractTarget = def.baseTarget + Math.floor(this.contractsCompleted / 2);
    this.contractBaseline = this.contractMetricValue(def.metric);
  }

  private getContractInfo(): ArenaContractInfo | null {
    if (!this.activeContract) return null;
    const progress = Math.max(
      0,
      this.contractMetricValue(this.activeContract.metric) - this.contractBaseline
    );
    return {
      id: this.activeContract.id,
      title: this.activeContract.title,
      description: this.activeContract.description,
      progress: Math.min(this.activeContractTarget, progress),
      target: this.activeContractTarget,
      rewardLabel: this.activeContract.rewardLabel,
      accentColor: this.activeContract.accentColor,
    };
  }

  private checkContractCompletion(): void {
    const info = this.getContractInfo();
    if (!info || info.progress < info.target) return;

    this.contractsCompleted += 1;
    this.progression.renown += 150;
    this.awardDenarii(60);
    this.awardXp(55);
    this.crowdFavor = Math.min(100, this.crowdFavor + 22);
    this.healPlayer(30, 'CONTRACT BONUS +30 HP');
    this.spawnCrowdPickup(
      'laurel',
      this.player.x + (Math.random() - 0.5) * 4,
      this.player.z + (Math.random() - 0.5) * 4
    );
    this.pushBanner(
      'CROWD CONTRACT COMPLETE!',
      `${info.title} — +150 Renown, +55 Glory, Crowd Gift!`,
      'emerald'
    );
    arenaAudio.playChallengeComplete();
    this.activeContract = null;
    this.assignNextContract();
  }

  private createInitialProgression(): PlayerProgression {
    return {
      level: 1,
      xp: 0,
      xpToNext: getXpRequirement(1),
      kills: 0,
      greenCounters: 0,
      wallSlams: 0,
      backstabs: 0,
      brazierSlams: 0,
      spectatorsTossed: 0,
      renown: 0,
      denarii: 30,
      unlockedWeapons: ['gladius'],
      equippedWeapon: 'gladius',
      weaponRanks: {
        gladius: 1,
        trident: 1,
        twin_blades: 1,
        war_hammer: 1,
        great_falx: 1,
      },
      shieldBashTier: 0,
      dashTier: 0,
      dashMaxCharges: 1,
      counterTier: 0,
      unlockedAbilities: [],
      abilitySlots: { e: null, r: null },
      passives: {
        bonusMaxHp: 0,
        killHealBonus: 0,
        damageMult: 1.0,
        shoveMult: 1.0,
        moveSpeedMult: 1.0,
        lifestealPct: 0,
        cooldownMult: 1.0,
        backstabBonus: 0,
        conscriptPowerMult: 0,
        summonCostMult: 1.0,
        conscriptKillHeal: 0,
        conscriptLifesteal: 0,
        bloodPact: false,
        conscriptDiscipline: false,
        rageGainMult: 1.0,
        berserkDurationBonus: 0,
        berserkBuffsAllies: false,
        unendingWrath: false,
        grabCooldownMult: 1.0,
        shoveDamageMult: 1.0,
        specialMult: 1.0,
      },
      appliedUpgradeIds: {},
    };
  }

  public getSettings(): GameSettings {
    return { ...this.settings };
  }

  /** Re-read persisted Barracks upgrades (called after any purchase in the menu). */
  public refreshMeta(): void {
    this.meta = computeMetaStats(loadMeta());
  }

  /* ---------------- Campaign locations ---------------- */

  private buildLocationScene(id: LocationId): void {
    this.builtLocation?.dispose();
    for (const s of this.strikes) {
      this.scene.remove(s.ring);
      this.scene.remove(s.fill);
    }
    this.strikes = [];
    const def = getLocation(id);
    this.locDef = def;
    const built = buildLocation(this.scene, def);
    this.builtLocation = built;
    this.hazards = built.hazards;
    this.brazierFlames = built.flames;
    this.brazierLights = built.lights;
    this.spectators = built.spectators;
    this.spectatorMeshes = built.spectatorMeshes;
    this.atmosphere = {
      ...built.atmosphere,
      update: (t: number, dt: number) => built.update(t, dt, this.fx),
    };
    for (const hl of this.heroLights) hl.dispose();
    this.heroLights = [];

    const L = normalizeLighting(def.lighting);
    this.scene.background = new THREE.Color(L.background);
    this.scene.fog = new THREE.FogExp2(L.fog, L.fogDensity);
    this.hemi.color.setHex(L.hemiSky);
    this.hemi.groundColor.setHex(L.hemiGround);
    this.hemi.intensity = L.hemiIntensity;
    this.sun.color.setHex(L.sunColor);
    this.sun.intensity = L.sunIntensity;
    this.renderer.toneMappingExposure = L.exposure;
    this.pipeline?.setGrade(GRADE_PRESETS[def.id] ?? {});
  }

  /** Swap the arena (menu only). Locked locations are refused. */
  public setLocation(id: LocationId): boolean {
    if (this.phase === 'playing' || this.phase === 'paused' || this.phase === 'level_up') return false;
    if (!isLocationUnlocked(id, loadMeta())) return false;
    saveSelectedLocation(id);
    if (id !== this.locDef.id) {
      this.buildLocationScene(id);
      this.resetWorldState('title');
    }
    this.emitHudSnapshot();
    return true;
  }

  public getLocationId(): LocationId {
    return this.locDef.id;
  }

  /** Back to the living menu backdrop (clears the game-over state). */
  public returnToTitle(): void {
    this.netMode = 'solo';
    this.resetWorldState('title');
    this.emitHudSnapshot();
  }

  private flashTimer = 0;

  /** Location set-pieces: lightning, molten meteors and icicles on telegraphed spots. */
  private updateLocationEvent(dt: number): void {
    const ev = this.locDef.event;
    const L = normalizeLighting(this.locDef.lighting);
    if (this.flashTimer > 0) {
      this.flashTimer = Math.max(0, this.flashTimer - dt);
      this.hemi.intensity = L.hemiIntensity + this.flashTimer * 14;
    } else if (this.hemi.intensity !== L.hemiIntensity) {
      this.hemi.intensity = L.hemiIntensity;
    }

    if (ev) {
      this.eventTimer -= dt;
      if (this.eventTimer <= 0) {
        this.eventTimer = eventInterval(this.locDef, Math.max(1, this.wave || 3));
        this.spawnStrike(ev);
        // Late waves double up the barrage.
        if (this.wave >= 8 && Math.random() < 0.35) this.spawnStrike(ev);
      }
    }

    for (let i = this.strikes.length - 1; i >= 0; i--) {
      const s = this.strikes[i];
      s.timer -= dt;
      const prog = 1 - Math.max(0, s.timer) / s.total;
      (s.fill.material as THREE.MeshBasicMaterial).opacity = 0.12 + prog * 0.38;
      s.fill.scale.setScalar(Math.max(0.05, prog));
      (s.ring.material as THREE.MeshBasicMaterial).opacity = 0.55 + Math.sin(this.elapsedTime * 22) * 0.3;
      const falling = s.ring.userData.falling as THREE.Mesh | undefined;
      if (falling) falling.position.y = 0.4 + 18 * Math.pow(1 - prog, 2);
      if (s.timer <= 0) {
        this.impactStrike(s);
        this.scene.remove(s.ring);
        this.scene.remove(s.fill);
        if (falling) this.scene.remove(falling);
        this.strikes.splice(i, 1);
      }
    }
  }

  private spawnStrike(ev: NonNullable<LocationDef['event']>): void {
    const players = this.playerFighters();
    const enemies = this.fighters.filter((f) => f.faction === 'enemy' && f.hp > 0);
    let x: number;
    let z: number;
    const roll = Math.random();
    const anchor =
      roll < 0.55 && players.length
        ? players[Math.floor(Math.random() * players.length)]
        : enemies.length
        ? enemies[Math.floor(Math.random() * enemies.length)]
        : null;
    if (anchor) {
      const a = Math.random() * Math.PI * 2;
      const r = Math.random() * 3.5;
      x = anchor.x + Math.cos(a) * r;
      z = anchor.z + Math.sin(a) * r;
    } else {
      const a = Math.random() * Math.PI * 2;
      const r = Math.random() * (ARENA_RADIUS - 3);
      x = Math.cos(a) * r;
      z = Math.sin(a) * r;
    }
    const rr = Math.hypot(x, z);
    if (rr > ARENA_RADIUS - 2) {
      x *= (ARENA_RADIUS - 2) / rr;
      z *= (ARENA_RADIUS - 2) / rr;
    }

    this.spawnStrikeAt(x, z, {
      radius: ev.radius,
      telegraph: ev.telegraph,
      damage: ev.damage,
      color: ev.color,
      kind: ev.kind as StrikeKind,
    });
  }

  /** One telegraphed ground strike (weather events and boss signature attacks share this). */
  private spawnStrikeAt(
    x: number,
    z: number,
    spec: { radius: number; telegraph: number; damage: number; color: number; kind: StrikeKind; hostile?: boolean; friendly?: boolean }
  ): void {
    const ring = new THREE.Mesh(
      new THREE.RingGeometry(spec.radius * 0.9, spec.radius, 36),
      new THREE.MeshBasicMaterial({ color: spec.color, transparent: true, opacity: 0.8, side: THREE.DoubleSide, depthWrite: false })
    );
    ring.rotation.x = -Math.PI / 2;
    ring.position.set(x, 0.07, z);
    const fill = new THREE.Mesh(
      new THREE.CircleGeometry(spec.radius, 36),
      new THREE.MeshBasicMaterial({ color: spec.color, transparent: true, opacity: 0.15, side: THREE.DoubleSide, depthWrite: false })
    );
    fill.rotation.x = -Math.PI / 2;
    fill.position.set(x, 0.06, z);
    this.scene.add(ring, fill);

    if (spec.kind === 'meteor' || spec.kind === 'icicle') {
      const falling = new THREE.Mesh(
        spec.kind === 'meteor' ? new THREE.SphereGeometry(0.75, 10, 8) : new THREE.ConeGeometry(0.45, 2.2, 6),
        new THREE.MeshBasicMaterial({ color: spec.kind === 'meteor' ? 0xff7a2a : 0xd6f4ff })
      );
      if (spec.kind === 'icicle') falling.rotation.x = Math.PI;
      falling.position.set(x, 18, z);
      this.scene.add(falling);
      ring.userData.falling = falling;
    }

    this.strikes.push({
      x,
      z,
      radius: spec.radius,
      timer: spec.telegraph,
      total: spec.telegraph,
      damage: spec.damage,
      color: spec.color,
      kind: spec.kind,
      hostile: spec.hostile,
      friendly: spec.friendly,
      ring,
      fill,
    });
  }

  private impactStrike(s: (typeof this.strikes)[number]): void {
    const ev = this.locDef.event;
    const kind: StrikeKind = s.kind ?? (ev?.kind as StrikeKind | undefined) ?? 'meteor';
    this.spawnShockwave(s.x, s.z, s.radius * 1.15, s.color);
    this.spawnBurstParticles(s.x, 0.6, s.z, s.color, 22);
    this.shakeIntensity = Math.max(this.shakeIntensity, 0.38);
    arenaAudio.playHit(true);
    if (kind === 'lightning') {
      this.flashTimer = 0.16;
      arenaAudio.playBash();
      if (!this.boltGeo) this.boltGeo = new THREE.CylinderGeometry(0.35, 0.18, 24, 6, 1, true);
      const bolt = new THREE.Mesh(
        this.boltGeo,
        new THREE.MeshBasicMaterial({
          color: 0xe0f2ff,
          transparent: true,
          opacity: 0.95,
          blending: THREE.AdditiveBlending,
          depthWrite: false,
        })
      );
      bolt.position.set(s.x, 12, s.z);
      this.scene.add(bolt);
      this.shockwaves.push({ mesh: bolt, life: 0.22, maxLife: 0.22, maxScale: 1 });
    }

    const scale = 1 + Math.max(0, this.wave - 1) * 0.025;
    for (const f of this.fighters) {
      if (f.hp <= 0 || f.isGrabbed) continue;
      if (Math.hypot(f.x - s.x, f.z - s.z) > s.radius + f.radius * 0.5) continue;
      if (s.friendly) {
        // Greek Fire: scorches enemies only — burning for a few seconds on top of the burst.
        if (f.faction === 'enemy') {
          f.bleedTimer = Math.max(f.bleedTimer, 3.5);
          f.bleedDps = Math.max(f.bleedDps, 9);
          if (!f.stunResist) f.stunTimer = Math.max(f.stunTimer, 0.5);
          this.damageFighter(f, s.damage, s.x, s.z, 9, 'GREEK FIRE!', 'player');
        }
        continue;
      }
      if (f.isPlayer) {
        if (f.invulnTimer > 0) continue;
        const dmg = Math.round(s.damage * scale * this.incomingMult(f));
        f.hp = Math.max(0, f.hp - dmg);
        f.hitFlashTimer = 0.2;
        f.stunTimer = Math.max(f.stunTimer, kind === 'icicle' ? 0.6 : 0.35);
        if (kind === 'sand' || kind === 'icicle') f.slowTimer = Math.max(f.slowTimer, 2.2);
        this.spawnFloatingText(f.x, 2.1, f.z, `-${dmg}`, '#f87171', true);
        if (f.hp <= 0) {
          if (f.id === 'player') this.tryReviveOrGameOver();
          else this.handlePlayerDown(f);
        }
      } else if (s.hostile) {
        // A boss's own strike: it only burns the gladiators' conscript allies, never its own side.
        if (f.faction === 'conscript') this.damageFighter(f, s.damage * scale, s.x, s.z, 9);
      } else {
        // Luring enemies under the strike pays double.
        const dmg = s.damage * 2 * scale;
        f.stunTimer = Math.max(f.stunTimer, f.stunResist ? 0.3 : 1.1);
        if (kind === 'icicle') f.slowTimer = Math.max(f.slowTimer, 2.5);
        this.damageFighter(f, dmg, s.x, s.z, 13, undefined, 'player');
      }
    }
  }

  /** Floor hazards that you stand in rather than bump into. */
  private applyZoneHazard(f: FighterState, h: ArenaHazard, dt: number): void {
    const key = `${f.id}_${h.id}`;
    const ready = (this.hazardTickTimers.get(key) || 0) <= this.elapsedTime;
    const shoved = f.lastShovedByPlayerTimer > 0 || Math.hypot(f.vx, f.vz) > 6;

    if (h.kind === 'quicksand') {
      f.slowTimer = Math.max(f.slowTimer, 0.35);
      f.vx *= Math.pow(0.12, dt);
      f.vz *= Math.pow(0.12, dt);
      if (!f.isPlayer && ready && shoved) {
        this.hazardTickTimers.set(key, this.elapsedTime + 2.5);
        f.stunTimer = Math.max(f.stunTimer, f.stunResist ? 0.3 : 1.4);
        f.lastDamagedBy = 'player';
        this.progression.brazierSlams += 1;
        this.awardDenarii(4, true);
        this.spawnBurstParticles(f.x, 0.4, f.z, 0xb07a45, 12);
        this.spawnFloatingText(f.x, 2.1, f.z, 'SUCKED IN!', '#fbbf24', true);
      }
      return;
    }

    if (!ready) return;

    if (h.kind === 'icehole') {
      this.hazardTickTimers.set(key, this.elapsedTime + (f.isPlayer ? 0.8 : 1.2));
      if (f.isPlayer) {
        if (f.invulnTimer > 0) return;
        const dmg = Math.round(5 * this.incomingMult(f));
        f.hp = Math.max(0, f.hp - dmg);
        f.slowTimer = Math.max(f.slowTimer, 1.0);
        this.spawnFloatingText(f.x, 2.0, f.z, `FREEZING -${dmg}`, '#7dd3fc');
      } else {
        const dmg = shoved ? h.damage : 8;
        f.hp -= dmg;
        f.hitFlashTimer = 0.15;
        f.slowTimer = Math.max(f.slowTimer, 3);
        f.stunTimer = Math.max(f.stunTimer, f.stunResist ? 0.3 : 0.8);
        if (shoved) {
          f.lastDamagedBy = 'player';
          this.progression.brazierSlams += 1;
          this.awardDenarii(6, true);
          this.addCrowdFavor(4);
        }
        this.spawnBurstParticles(f.x, 0.4, f.z, 0x7dd3fc, 12);
        this.spawnFloatingText(f.x, 2.1, f.z, `ICE PLUNGE! -${Math.round(dmg)}`, '#7dd3fc', shoved);
      }
    } else if (h.kind === 'lava') {
      this.hazardTickTimers.set(key, this.elapsedTime + 0.5);
      if (f.isPlayer) {
        if (f.invulnTimer > 0) return;
        const dmg = Math.round(7 * this.incomingMult(f));
        f.hp = Math.max(0, f.hp - dmg);
        f.hitFlashTimer = 0.12;
        this.spawnFloatingText(f.x, 2.0, f.z, `LAVA -${dmg}`, '#fb923c');
      } else {
        const bonusKey = `${key}_bonus`;
        const bonusReady = (this.hazardTickTimers.get(bonusKey) || 0) <= this.elapsedTime;
        const dmg = 12 + (shoved && bonusReady ? h.damage : 0);
        if (shoved && bonusReady) {
          this.hazardTickTimers.set(bonusKey, this.elapsedTime + 2.5);
          f.lastDamagedBy = 'player';
          this.progression.brazierSlams += 1;
          this.awardDenarii(6, true);
          this.addCrowdFavor(4);
        }
        f.hp -= dmg;
        f.hitFlashTimer = 0.12;
        f.bleedDps = Math.max(f.bleedDps, 6);
        f.bleedTimer = Math.max(f.bleedTimer, 1.5);
        this.spawnBurstParticles(f.x, 0.5, f.z, 0xff5a1f, 6);
        this.spawnFloatingText(f.x, 2.1, f.z, `LAVA -${dmg}`, '#fb923c', dmg > 20);
      }
    }

    if (f.isPlayer && f.hp <= 0) {
      if (f.id === 'player') this.tryReviveOrGameOver();
      else this.handlePlayerDown(f);
    }
  }

  public applySettings(next: GameSettings): void {
    const shadowsChanged = next.shadows !== this.settings.shadows;
    this.settings = { ...next };
    arenaAudio.setVolume(next.volume);
    this.pipeline?.setQuality(next.graphics);
    this.fx?.setGore(next.gore);
    if (shadowsChanged) {
      this.renderer.shadowMap.enabled = next.shadows;
      this.scene.traverse((obj) => {
        if (obj instanceof THREE.Mesh) {
          const mats = Array.isArray(obj.material) ? obj.material : [obj.material];
          for (const m of mats) m.needsUpdate = true;
        }
      });
    }
    this.emitHudSnapshot();
  }

  /** Host a co-op or duel room: the second gladiator is driven by remote input. */
  public startHostedGame(mode: NetMode, session: NetSession): void {
    arenaAudio.unlock();
    this.refreshMeta();
    this.netMode = mode;
    this.netSession = session;
    this.resetWorldState('playing');
    this.pushBanner(
      mode === 'duel' ? 'DUEL — BEST OF THREE' : 'CO-OP — TWO GLADIATORS, ONE SAND',
      mode === 'duel'
        ? 'No waves. No mercy. First to two rounds takes the crown.'
        : 'Shared armory, shared Denarii, shared blessings. Fall and you return in 6s.',
      'cyan'
    );
    arenaAudio.playWarHorn();
    this.emitHudSnapshot();
  }

  public leaveNet(): void {
    this.netSession?.close();
    this.netSession = null;
    this.netMode = 'solo';
    this.guestId = null;
    this.guestInput = null;
  }

  public getNetMode(): 'solo' | NetMode {
    return this.netMode;
  }

  /* ================================================================== */
  /* Training level                                                      */
  /* ================================================================== */

  private tutorialPrevLocation: LocationId | null = null;
  /** Hysteresis state of the on-screen Finish button. */
  private finisherPromptShown = false;

  /** Forwards a gameplay event to the tutorial (no-op in normal play; only the host's hero counts). */
  private tEmit(type: TutorialEventType, id?: string): void {
    if (!this.tutorial || this.player.id !== 'player') return;
    this.tutorial.emit({ type, id });
  }

  public isTutorial(): boolean {
    return this.tutorial !== null;
  }

  /** Starts the scripted training level on the Colosseum sand. Nothing in it is saved or scored. */
  public startTutorial(): void {
    arenaAudio.unlock();
    this.refreshMeta();
    this.netMode = 'solo';
    this.guestId = null;
    this.guestInput = null;
    this.tutorialPrevLocation = this.locDef.id;
    if (this.locDef.id !== 'colosseum') this.buildLocationScene('colosseum');
    this.resetWorldState('playing');
    this.tutorial = new TutorialController(touchInput.enabled);
    this.tutorialLastPos = { x: this.player.x, z: this.player.z };
    this.applyTutorialSetups(this.tutorial.consumeSetups());
    this.emitHudSnapshot();
  }

  /** The player closed a popup ("Got it"). */
  public tutorialDismiss(): void {
    const t = this.tutorial;
    if (!t) return;
    t.dismiss();
    this.applyTutorialSetups(t.consumeSetups());
    if (t.finished) this.finishTutorial();
    else this.emitHudSnapshot();
  }

  public tutorialSkip(): void {
    const t = this.tutorial;
    if (!t) return;
    t.skip();
    this.finishTutorial();
  }

  private finishTutorial(): void {
    markTutorialDone();
    const back = this.tutorialPrevLocation;
    this.tutorialPrevLocation = null;
    this.keys.clear();
    this.lmbDown = false;
    this.rmbDown = false;
    // Put the player's chosen arena back (the tutorial borrowed the Colosseum).
    if (back && back !== this.locDef.id) this.buildLocationScene(back);
    this.returnToTitle();
  }

  private updateTutorial(dt: number): void {
    const t = this.tutorial;
    if (!t) return;
    const p = this.player;

    // The "Get moving" task counts metres actually run.
    const moved = Math.hypot(p.x - this.tutorialLastPos.x, p.z - this.tutorialLastPos.z);
    this.tutorialLastPos = { x: p.x, z: p.z };
    if (moved > 0 && moved < 2.5 && p.y < 0.5) t.emit({ type: 'moved', amount: moved });

    // The training ground is forgiving: no deaths, and the dummies take any beating.
    if (p.hp < p.maxHp * 0.4) p.hp = p.maxHp;
    for (const f of this.fighters) {
      if (f.tutorialRole && f.hp < f.maxHp * 0.5) f.hp = f.maxHp;
    }

    t.update(dt);
    const setups = t.consumeSetups();
    if (setups.length) {
      this.applyTutorialSetups(setups);
      this.emitHudSnapshot();
    }
    if (t.finished) this.finishTutorial();
  }

  /** Silently removes every training actor and projectile (no loot, no corpses). */
  private clearTutorialActors(): void {
    this.cancelGrab();
    for (let i = this.fighters.length - 1; i >= 0; i--) {
      const f = this.fighters[i];
      if (f.isPlayer) continue;
      const vis = this.fighterVisuals.get(f.id);
      if (vis) {
        this.scene.remove(vis.root);
        disposeTree(vis.root);
        this.fighterVisuals.delete(f.id);
      }
      const beam = this.beams.get(f.id);
      if (beam) this.beams.delete(f.id);
      this.fighters.splice(i, 1);
    }
    for (const m of this.projectileMeshes.values()) {
      this.scene.remove(m);
      disposeTree(m);
    }
    this.projectileMeshes.clear();
    this.projectiles.length = 0;
  }

  private spawnTutorialActor(role: 'dummy' | 'sparring', x: number, z: number, green = 0): void {
    const before = this.fighters.length;
    this.spawnEnemy('pit_fighter', x, z, []);
    const f = this.fighters[this.fighters.length - 1];
    if (!f || this.fighters.length === before) return;
    f.tutorialRole = role;
    f.name = role === 'dummy' ? 'Training Dummy' : 'Sparring Partner';
    f.maxHp = 600;
    f.hp = 600;
    f.xpValue = 0;
    f.healValue = 0;
    f.facing = Math.atan2(this.player.x - f.x, this.player.z - f.z);
    if (role === 'dummy') {
      f.damage = 0;
      f.moveSpeed = 0;
      f.stunResist = false;
    } else {
      // A gentle sparring partner: swings often enough to practise on, but hardly hurts.
      f.damage = 4;
      f.moveSpeed = 3.2;
      f.greenChance = green;
      f.attackSpeedMult = 0.9;
    }
  }

  /** Puts the arena into the state a tutorial step needs (see TutorialSetup). */
  private applyTutorialSetups(list: TutorialSetup[]): void {
    const p = this.player;
    for (const setup of list) {
      switch (setup) {
        case 'clear':
          this.clearTutorialActors();
          break;
        case 'center':
          p.x = 0;
          p.z = 3;
          p.vx = 0;
          p.vz = 0;
          p.facing = Math.PI;
          this.tutorialLastPos = { x: p.x, z: p.z };
          break;
        case 'dummy':
          this.spawnTutorialActor('dummy', p.x, p.z - 5);
          break;
        case 'dummies_ring':
          for (let i = 0; i < 4; i++) {
            const a = (i / 4) * Math.PI * 2 + Math.PI / 4;
            this.spawnTutorialActor('dummy', p.x + Math.cos(a) * 3.2, p.z + Math.sin(a) * 3.2);
          }
          break;
        case 'dummies_line':
          p.facing = Math.PI;
          for (let i = 0; i < 4; i++) this.spawnTutorialActor('dummy', p.x, p.z - 4 - i * 2.4);
          break;
        case 'dummy_pair':
          this.spawnTutorialActor('dummy', p.x - 1.8, p.z - 4.5);
          this.spawnTutorialActor('dummy', p.x + 1.8, p.z - 4.5);
          break;
        case 'sparring_red':
          this.spawnTutorialActor('sparring', p.x, p.z - 7, 0);
          break;
        case 'sparring_green':
          this.spawnTutorialActor('sparring', p.x, p.z - 7, 1);
          break;
        case 'give_whirlwind':
          if (!this.progression.unlockedAbilities.includes('whirlwind')) this.progression.unlockedAbilities.push('whirlwind');
          this.progression.abilitySlots.e = 'whirlwind';
          p.abilityECooldown = 0;
          break;
        case 'give_pilum':
          if (!this.progression.unlockedAbilities.includes('pilum_volley')) this.progression.unlockedAbilities.push('pilum_volley');
          this.progression.abilitySlots.r = 'pilum_volley';
          p.abilityRCooldown = 0;
          break;
        case 'full_rage':
          this.rage = RAGE_MAX;
          break;
        case 'gold':
          this.progression.denarii = Math.max(this.progression.denarii, 300);
          break;
        case 'near_stands': {
          // Spectators only join if you stand close to the stands.
          const r = ARENA_RADIUS - 2.2;
          p.x = r;
          p.z = 0;
          p.vx = 0;
          p.vz = 0;
          p.facing = Math.PI / 2;
          this.tutorialLastPos = { x: p.x, z: p.z };
          break;
        }
        case 'second_weapon': {
          const extra = (Object.keys(WEAPONS) as WeaponId[]).find((w) => !this.progression.unlockedWeapons.includes(w));
          if (extra) this.progression.unlockedWeapons.push(extra);
          break;
        }
      }
    }
  }

  public startNewGame(): void {
    arenaAudio.unlock();
    // Always start from the freshest Barracks state.
    this.refreshMeta();
    this.netMode = 'solo';
    this.guestId = null;
    this.guestInput = null;
    this.resetWorldState('playing');
    this.pushBanner('THE GAMES BEGIN!', 'Survive the sand. Be remembered.', 'gold');
    arenaAudio.playWarHorn();
    this.emitHudSnapshot();
  }

  public pauseGame(): void {
    if (this.phase !== 'playing') return;
    this.phase = 'paused';
    this.keys.clear();
    this.lmbDown = false;
    this.rmbDown = false;
    this.grabKeyHeld = false;
    this.grabKeyPendingTimer = 0;
    this.player.blocking = false;
    this.cancelGrab();
    this.emitHudSnapshot();
  }

  public resumeGame(): void {
    if (this.phase !== 'paused') return;
    this.phase = 'playing';
    this.lastTimestamp = performance.now();
    this.emitHudSnapshot();
  }

  public togglePause(): void {
    if (this.phase === 'playing') this.pauseGame();
    else if (this.phase === 'paused') this.resumeGame();
  }

  /* ---------------- Multiplayer (host authoritative) ---------------- */

  private hostFighter(): FighterState {
    return this.fighters.find((f) => f.id === 'player') ?? this.player;
  }

  private guestFighter(): FighterState | null {
    return this.guestId ? this.fighters.find((f) => f.id === this.guestId) ?? null : null;
  }

  private playerFighters(): FighterState[] {
    return this.fighters.filter((f) => f.isPlayer && f.hp > 0);
  }

  private createGuestFighter(): void {
    const duel = this.netMode === 'duel';
    const maxHp = duel ? 220 : 150 + this.progression.passives.bonusMaxHp;
    const guest: FighterState = {
      ...this.hostFighter(),
      id: 'guest',
      x: duel ? 0 : 2.4,
      z: duel ? -6 : 3,
      vx: 0,
      vy: 0,
      vz: 0,
      facing: duel ? 0 : Math.PI,
      hp: maxHp,
      maxHp,
      dashHitIds: new Set(),
      affixes: [],
      isBoss: false,
      colorPrimary: 0x0e7490,
      colorPlume: 0xe0f2fe,
      isGrabbed: false,
      blocking: false,
      berserkTimer: 0,
      exhaustTimer: 0,
      stunTimer: 0,
      slowTimer: 0,
      invulnTimer: 1.5,
      attackCooldown: 0,
      bashCooldown: 0,
      dashCharges: this.progression.dashMaxCharges,
      dashActiveTimer: 0,
      abilityECooldown: 0,
      abilityRCooldown: 0,
      warCryTimer: 0,
      name: 'Partner Gladiator',
    };
    this.guestId = guest.id;
    this.fighters.push(guest);
    const rig = createFighterRig(guest, this.progression.equippedWeapon);
    this.fighterVisuals.set(guest.id, rig);
    this.scene.add(rig.root);
  }

  public handleNetMessage(msg: NetMessage): void {
    if (msg.kind === 'input') {
      this.guestInput = msg.input;
    } else if (msg.kind === 'choice') {
      if (this.phase === 'level_up') this.pickUpgrade(msg.optionId);
    } else if (msg.kind === 'bye') {
      this.guestInput = null;
      this.pushBanner('PARTNER LEFT', 'The second gladiator withdrew from the sand.', 'crimson');
    }
  }

  /**
   * The guest is simulated with the very same combat code as the local player:
   * we temporarily adopt its body, input and aim, run one step, then hand control back.
   */
  private applyGuestInput(dt: number): void {
    const guest = this.guestFighter();
    const input = this.guestInput;
    if (!guest || !input || this.phase !== 'playing') return;

    const hostPlayer = this.player;
    const hostKeys = this.keys;
    const hostAim = this.aimWorld.clone();
    const hostLmb = this.lmbDown;
    const hostRmb = this.rmbDown;

    const gkeys = new Set<string>();
    // A partner on a touch stick sends analog values: ignore the light ones so a mostly-sideways
    // push does not turn into a diagonal.
    if (input.mx < -0.38) gkeys.add('KeyA');
    if (input.mx > 0.38) gkeys.add('KeyD');
    if (input.mz < -0.38) gkeys.add('KeyW');
    if (input.mz > 0.38) gkeys.add('KeyS');
    if (input.block) gkeys.add('Space');

    this.keys = gkeys;
    this.aimWorld.set(input.aimX, 0, input.aimZ);
    this.lmbDown = input.attack;
    this.rmbDown = input.block;
    this.player = guest;

    guest.blocking = input.block && guest.berserkTimer <= 0;
    if (input.block && guest.blockStartTimer <= 0) guest.blockStartTimer = 0.36;

    this.updatePlayer(dt);
    if (input.bash) this.tryPlayerShieldBash();
    if (input.dash) this.tryPlayerDash();
    if (input.shove) this.tryPlayerShove();
    if (input.summon) this.trySummonNearestSpectator();
    if (input.finisher) this.tryFinisher();
    if (input.berserk) this.tryBerserk();
    if (input.abilityE) this.tryPlayerAbility('e');
    if (input.abilityR) this.tryPlayerAbility('r');
    if (input.grab) {
      if (this.grabbedTarget && this.grabbedTarget.viaKey) this.releaseGrabbedTarget();
      else if (!this.grabbedTarget) this.startKeyGrabNearest();
    }

    this.player = hostPlayer;
    this.keys = hostKeys;
    this.aimWorld.copy(hostAim);
    this.lmbDown = hostLmb;
    this.rmbDown = hostRmb;

    // Weapon swaps are shared progression, but must never hijack the host's
    // keyboard state, so apply them after restoring the host's input snapshot.
    if (input.weapon) this.selectWeapon(input.weapon);
  }

  private respawnGuest(): void {
    const guest = this.guestFighter();
    if (!guest) return;
    this.spawnBurstParticles(guest.x, 1, guest.z, 0x22d3ee, 18);

    // The Phoenix charge is shared between partners: spend it before waiting.
    if (this.reviveCharges > 0) {
      this.reviveCharges -= 1;
      guest.hp = Math.round(guest.maxHp * 0.5);
      guest.invulnTimer = 2.4;
      guest.stunTimer = 0;
      guest.slowTimer = 0;
      guest.bleedTimer = 0;
      this.spawnShockwave(guest.x, guest.z, 5.0, 0xfb923c);
      this.spawnBurstParticles(guest.x, 1.2, guest.z, 0xfb923c, 24);
      this.spawnFloatingText(guest.x, 2.3, guest.z, 'PHOENIX!', '#fb923c', true);
      this.pushBanner('PHOENIX SAVES YOUR PARTNER', 'One shared charge spent — they rise at half health.', 'gold');
      return;
    }

    this.guestRespawnTimer = 6;
    guest.hp = 0;
    guest.vx = 0;
    guest.vz = 0;
    guest.blocking = false;
    guest.dashActiveTimer = 0;
    const vis = this.fighterVisuals.get(guest.id);
    if (vis) vis.root.visible = false;
    this.pushBanner('PARTNER FELL', 'They return to the sand in 6 seconds.', 'cyan');
  }

  private finishGuestRespawn(): void {
    const guest = this.guestFighter();
    if (!guest) return;
    guest.hp = Math.round(guest.maxHp * 0.6);
    guest.x = 0;
    guest.z = 5;
    guest.vx = 0;
    guest.vz = 0;
    guest.stunTimer = 0;
    guest.slowTimer = 0;
    guest.bleedTimer = 0;
    guest.invulnTimer = 2.0;
    const vis = this.fighterVisuals.get(guest.id);
    if (vis) vis.root.visible = true;
    this.spawnShockwave(guest.x, guest.z, 3.4, 0x22d3ee);
    this.spawnBurstParticles(guest.x, 1, guest.z, 0x22d3ee, 16);
  }

  private handlePlayerDown(victim: FighterState): void {
    if (this.netMode === 'duel') {
      this.endDuelRound(victim.id === 'guest' ? 'host' : 'guest');
      return;
    }
    if (this.netMode === 'coop' && victim.id === 'guest') {
      this.respawnGuest();
      return;
    }
    this.tryReviveOrGameOver();
  }

  private endDuelRound(winner: 'host' | 'guest'): void {
    if (this.duel.phase !== 'fight') return;
    if (winner === 'host') this.duel.winsHost += 1;
    else this.duel.winsGuest += 1;
    this.duel.phase = 'roundEnd';
    this.duel.timer = 2.8;
    this.duel.winner = winner;
    this.shakeIntensity = 0.5;
    arenaAudio.playWarHorn();
    arenaAudio.playCrowdCheer();

    const host = this.hostFighter();
    const guest = this.guestFighter();
    if (guest) {
      guest.hp = Math.max(0, guest.hp);
      guest.blocking = false;
    }
    host.blocking = false;

    if (this.duel.winsHost >= 2 || this.duel.winsGuest >= 2) {
      this.duel.phase = 'matchEnd';
      const hostWon = this.duel.winsHost >= 2;
      this.pushBanner(
        hostWon ? 'VICTORY — THE CROWD CHANTS YOUR NAME' : 'DEFEAT — THE SAND REMEMBERS',
        `Final score ${this.duel.winsHost} : ${this.duel.winsGuest}`,
        hostWon ? 'gold' : 'crimson'
      );
      this.triggerGameOver();
      return;
    }
    this.pushBanner(
      winner === 'host' ? 'ROUND TO THE HOST' : 'ROUND TO THE CHALLENGER',
      `Score ${this.duel.winsHost} : ${this.duel.winsGuest} — first to two takes the crown`,
      winner === 'host' ? 'gold' : 'cyan'
    );
  }

  private resetDuelRound(): void {
    const host = this.hostFighter();
    const guest = this.guestFighter();
    this.duel.round += 1;
    this.duel.phase = 'fight';
    this.duel.timer = 0;
    this.duel.winner = null;
    for (const f of [host, guest]) {
      if (!f) continue;
      f.hp = f.maxHp;
      f.stunTimer = 0;
      f.slowTimer = 0;
      f.bleedTimer = 0;
      f.bleedDps = 0;
      f.berserkTimer = 0;
      f.exhaustTimer = 0;
      f.blocking = false;
      f.invulnTimer = 1.2;
      f.vx = 0;
      f.vz = 0;
      f.dashCharges = this.progression.dashMaxCharges;
      f.attackCooldown = 0;
      f.bashCooldown = 0;
    }
    host.x = 0;
    host.z = 6;
    host.facing = Math.PI;
    if (guest) {
      guest.x = 0;
      guest.z = -6;
      guest.facing = 0;
    }
    this.rage = Math.min(this.rage, 50);
    this.pushBanner(`ROUND ${toRoman(this.duel.round)}`, 'Fight!', 'gold');
  }

  private updateDuel(dt: number): void {
    if (this.duel.phase === 'roundEnd') {
      this.duel.timer -= dt;
      if (this.duel.timer <= 0) this.resetDuelRound();
    }
  }

  private buildSnapshot(): WorldSnapshot {
    const guest = this.guestFighter();
    const fighters: RemoteFighter[] = this.fighters
      .filter((f) => f.hp > 0 || f.isPlayer)
      .map((f) => ({
        id: f.id,
        faction: f.faction,
        x: f.x,
        y: f.y,
        z: f.z,
        facing: f.facing,
        hp: Math.max(0, Math.round(f.hp)),
        maxHp: f.maxHp,
        scale: f.scale,
        radius: f.radius,
        colorPrimary: f.colorPrimary,
        colorPlume: f.colorPlume,
        name: f.name,
        affixes: f.affixes,
        isBoss: f.isBoss,
        bossKind: f.bossKind ?? undefined,
        windupType: f.windupType,
        windupRatio: f.windupTotal > 0 ? 1 - f.windupTimer / f.windupTotal : 0,
        volleyHasGreen: (f.volleyGreen ?? []).includes(true),
        stun: f.stunTimer > 0,
        blocking: f.blocking,
        grabbed: f.isGrabbed,
        rally: f.rallyTimer > 0,
        // Enemies send their real weapon (bows, mauls, boss weapons) — a guest used to see clubs.
        weapon: f.isPlayer ? this.progression.equippedWeapon : enemyWeaponId(f),
        isSelf: Boolean(guest && f.id === guest.id),
        anim: f.isPlayer ? this.netAnimOf(f) : undefined,
      }));

    const hud = this.buildHudForActor(guest ?? this.player);

    return {
      tick: this.entityIdCounter,
      time: this.elapsedTime,
      mode: this.netMode === 'duel' ? 'duel' : 'coop',
      fighters,
      projectiles: this.projectiles.map((p) => ({ x: p.x, y: p.y, z: p.z, kind: p.kind, green: p.isGreen })),
      pickups: this.pickups.map((p) => ({ x: p.x, z: p.z, kind: p.kind })),
      labels: this.netLabels.splice(0, this.netLabels.length),
      deaths: this.pendingDeaths.splice(0, this.pendingDeaths.length).map((d) => ({
        x: d.x, z: d.z, vx: d.impulseX, vz: d.impulseZ,
        scale: d.scale, color: d.colorPrimary, plume: d.colorPlume, boss: Boolean(d.isBoss),
      })),
      hud,
      duel: this.netMode === 'duel' ? { ...this.duel } : null,
      location: this.locDef.id,
      strikes: this.strikes.map((st) => ({
        x: st.x,
        z: st.z,
        radius: st.radius,
        progress: 1 - Math.max(0, st.timer) / st.total,
        color: st.color,
      })),
    };
  }

  /** Reuses the exact HUD builder, temporarily adopting another gladiator's body. */
  private buildHudForActor(actor: FighterState): HudSnapshot {
    const host = this.player;
    let captured: HudSnapshot | null = null;
    const original = this.callbacks.onHudUpdate;
    this.player = actor;
    this.callbacks.onHudUpdate = (snap) => {
      captured = snap;
    };
    this.emitHudSnapshot();
    this.callbacks.onHudUpdate = original;
    this.player = host;
    return captured!;
  }

  private sendSnapshot(): void {
    if (!this.netSession || this.netMode === 'solo' || !this.netSession.connected) return;
    this.snapshotTimer -= 1 / 20;
    if (this.snapshotTimer > 0) return;
    this.snapshotTimer = 0;
    this.netSession.send({ kind: 'snapshot', snap: this.buildSnapshot() });
  }

  private cancelGrab(): void {
    if (!this.grabbedTarget) return;
    const g = this.grabbedTarget;
    this.grabbedTarget = null;
    this.grabHoldTimer = 0;
    this.grabTetherLine.visible = false;
    this.grabDropRing.visible = false;
    if (g.targetType === 'fighter') {
      const fighter = this.fighters.find((f) => f.id === g.targetId);
      if (fighter) {
        fighter.isGrabbed = false;
        fighter.vx = 0;
        fighter.vz = 0;
        fighter.vy = 0;
        fighter.y = 0;
      }
    } else {
      const spec = this.spectators.find((s) => s.id === g.targetId);
      if (spec) {
        spec.isGrabbed = false;
        spec.x = spec.baseX;
        spec.y = spec.baseY;
        spec.z = spec.baseZ;
        const mesh = this.spectatorMeshes.get(spec.id);
        if (mesh) mesh.position.set(spec.x, spec.y, spec.z);
      }
    }
    this.emitHudSnapshot();
  }

  public toggleMute(): void {
    arenaAudio.muted = !arenaAudio.muted;
    this.emitHudSnapshot();
  }

  public toggleMouseMode(): void {
    this.mouseMode = this.mouseMode === 'attack' ? 'grab' : 'attack';
    this.emitHudSnapshot();
  }

  public setMouseMode(mode: MouseMode): void {
    this.mouseMode = mode;
    this.emitHudSnapshot();
  }

  public selectWeapon(weaponId: WeaponId): void {
    if (!this.progression.unlockedWeapons.includes(weaponId)) return;
    const changed = this.progression.equippedWeapon !== weaponId;
    this.progression.equippedWeapon = weaponId;
    if (changed) this.tEmit('weapon');
    this.syncPlayerWeaponVisual();
    this.emitHudSnapshot();
  }

  public triggerAbilityFromHud(
    key: 'bash' | 'dash' | 'e' | 'r' | 'shove' | 'berserk' | 'summon'
  ): void {
    if (this.phase !== 'playing') return;
    if (key === 'bash') this.tryPlayerShieldBash();
    else if (key === 'dash') this.tryPlayerDash();
    else if (key === 'e') this.tryPlayerAbility('e');
    else if (key === 'r') this.tryPlayerAbility('r');
    else if (key === 'shove') this.tryPlayerShove();
    else if (key === 'berserk') this.tryBerserk();
    else if (key === 'summon') this.trySummonNearestSpectator();
  }

  public pickUpgrade(optionId: string): void {
    if (this.phase !== 'level_up') return;
    const chosen = this.pendingLevelChoices.find((c) => c.id === optionId);
    if (!chosen) return;

    const { healAmount } = applyUpgradeToProgression(this.progression, chosen);
    this.player.maxHp = 150 + this.progression.passives.bonusMaxHp;
    this.player.dashCharges = this.progression.dashMaxCharges;
    this.healPlayer(20 + healAmount, 'LEVEL UP!');
    this.syncPlayerWeaponVisual();

    this.pendingLevelChoices = [];
    this.phase = 'playing';
    // A slim toast (no keyboard hints): the new ability shows up in its slot, not in a big popup.
    this.pushBanner(`${chosen.title.toUpperCase()}`, stripKeyHints(chosen.subtitle), 'gold');
    this.emitHudSnapshot();
  }

  private resetWorldState(nextPhase: GamePhase): void {
    this.tutorial = null;
    // Remove dynamic meshes and release their GPU memory (long sessions spawn thousands).
    for (const v of this.fighterVisuals.values()) {
      this.scene.remove(v.root);
      disposeTree(v.root);
    }
    this.fighterVisuals.clear();
    for (const m of this.projectileMeshes.values()) {
      this.scene.remove(m);
      disposeTree(m);
    }
    this.projectileMeshes.clear();
    for (const m of this.pickupMeshes.values()) {
      this.scene.remove(m);
      disposeTree(m);
    }
    this.pickupMeshes.clear();

    for (const s of this.shockwaves) s.mesh.visible = false;
    this.shockwaves = [];

    // Restore spectators back to seats
    for (const spec of this.spectators) {
      spec.isGrabbed = false;
      spec.isThrownToArena = false;
      spec.x = spec.baseX;
      spec.y = spec.baseY;
      spec.z = spec.baseZ;
      spec.vx = 0;
      spec.vy = 0;
      spec.vz = 0;
      const mesh = this.spectatorMeshes.get(spec.id);
      if (mesh) {
        mesh.visible = true;
        mesh.position.set(spec.x, spec.y, spec.z);
        mesh.rotation.set(0, Math.atan2(-spec.x, -spec.z), 0);
      }
    }

    this.fighters = [];
    this.projectiles = [];
    this.pickups = [];
    this.grabbedTarget = null;
    this.hoverTarget = null;
    this.grabTetherLine.visible = false;
    this.grabDropRing.visible = false;
    this.hoverRing.visible = false;

    this.progression = this.createInitialProgression();
    this.applyMetaToProgression();
    this.elapsedTime = 0;
    this.lastDamageLabelTime = -1;
    this.currentTier = 1;
    this.spawnTimer = 0.8;
    this.bossId = null;
    this.finisher = null;
    this.locationConqueredThisRun = false;
    this.locationAlreadyConquered = loadMeta().conquered.includes(this.locDef.id);
    this.eventTimer = 6;
    this.hazardTickTimers.clear();
    for (const rag of this.ragdolls) rag.dispose(this.scene);
    this.ragdolls = [];
    this.pendingDeaths = [];
    this.fx?.clear();
    for (const hl of this.heroLights) hl.dispose();
    this.heroLights = [];
    for (const st of this.strikes) {
      this.scene.remove(st.ring);
      this.scene.remove(st.fill);
      const fall = st.ring.userData.falling as THREE.Mesh | undefined;
      if (fall) this.scene.remove(fall);
    }
    this.strikes = [];
    this.bossKills = 0;
    this.wavesCleared = 0;
    this.lastRunLaurels = 0;
    this.reviveCharges = this.meta.reviveCharges;
    this.wave = 0;
    this.waveCfg = getWaveConfig(1);
    this.waveTimer = 0;
    this.waveBudgetLeft = 0;
    this.crowdFavor = 20;
    this.hitstopTimer = 0;
    this.anims.clear();
    this.whirlFollowup = 0;
    this.shakeIntensity = 0;
    this.pendingLevelChoices = [];
    this.recentBanner = null;
    this.leaps.clear();
    this.killStreak = 0;
    this.streakTimer = 0;
    this.slowmoTimer = 0;
    this.comboFlash = 0;
    this.cineZoom = 1;
    this.contractsCompleted = 0;
    this.hazardCooldowns.clear();
    this.rage = 0;
    this.combatIdleTimer = 0;
    this.berserkExtension = 0;
    this.grabCooldown = 0;
    this.shoveCooldown = 0;
    this.grabHoldTimer = 0;
    this.grabKeyHeld = false;
    this.grabKeyPendingTimer = 0;
    this.summonDiscountTimer = 0;
    this.activeContract = ARENA_CONTRACTS[0];
    this.activeContractTarget = ARENA_CONTRACTS[0].baseTarget;
    this.contractBaseline = 0;
    this.phase = nextPhase;

    // Create Player
    this.player = {
      id: 'player',
      isPlayer: true,
      faction: 'player',
      archetype: 'player',
      name: 'Gladiator',
      x: 0,
      y: 0,
      z: 3,
      vx: 0,
      vy: 0,
      vz: 0,
      radius: 0.85,
      mass: 1.35,
      facing: Math.PI,
      hp: 150,
      maxHp: 150,
      damage: 24,
      moveSpeed: 8.6,
      shielded: true,
      attackCooldown: 0,
      windupTimer: 0,
      windupTotal: 0,
      windupType: 'none',
      pendingAttackRange: 3.1,
      pendingAttackArc: 115,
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
      dashCharges: 1,
      dashActiveTimer: 0,
      dashHitIds: new Set(),
      abilityECooldown: 0,
      abilityRCooldown: 0,
      warCryTimer: 0,
      comboStep: 0,
      aiOrbitDir: 1,
      aiStrafeTimer: 0,
      aiDodgeCooldown: 0,
      aiAbilityCooldown: 0,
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
      denariiValue: 0,
      lastDamagedBy: 'other',
      xpValue: 0,
      healValue: 0,
      colorPrimary: 0x991b1b,
      colorPlume: 0xfacc15,
      scale: 1.06,
    };

    this.fighters.push(this.player);
    const playerRig = createFighterRig(this.player, this.progression.equippedWeapon);
    this.fighterVisuals.set(this.player.id, playerRig);
    this.scene.add(playerRig.root);

    this.duel = { round: 1, winsHost: 0, winsGuest: 0, phase: 'fight', timer: 0, winner: null };
    this.guestRespawnTimer = 0;
    this.guestInput = null;
    this.netLabels = [];
    for (const beam of this.beams.values()) this.scene.remove(beam);
    this.beams.clear();

    if (this.netMode === 'duel') {
      // Pure 1v1: empty sand, both gladiators at opposite gates.
      this.player.x = 0;
      this.player.z = 6;
      this.player.maxHp = 220 + this.progression.passives.bonusMaxHp;
      this.player.hp = this.player.maxHp;
      this.createGuestFighter();
      return;
    }

    if (this.netMode === 'coop') {
      this.createGuestFighter();
    }

    // Spawn initial 3 foes so arena looks alive on title & immediately playable
    this.spawnEnemy('pit_fighter', -7, -6);
    this.spawnEnemy('skirmisher', 7, -6);
    this.spawnEnemy('pit_fighter', 0, -10);
  }

  private syncPlayerWeaponVisual(): void {
    const vis = this.fighterVisuals.get('player');
    if (!vis) return;
    // Grip decides whether the scutum exists at all.
    vis.shieldGroup.visible = canUseShield(this.progression.equippedWeapon);
    if (vis.currentWeaponId === this.progression.equippedWeapon) return;
    vis.weaponPivot.remove(vis.weaponMesh);
    disposeTree(vis.weaponMesh);
    vis.weaponMesh = createWeaponMesh(this.progression.equippedWeapon);
    vis.weaponPivot.add(vis.weaponMesh);
    vis.currentWeaponId = this.progression.equippedWeapon;
    // Re-seat the weapon and its grip anchors; two-handed weapons are IK-held
    // in both hands, the gladius keeps the right hand + scutum.
    configureWeaponGrip(vis, this.progression.equippedWeapon);
  }

  private bindEvents(): void {
    window.addEventListener('resize', this.onResize);
    window.addEventListener('keydown', this.onKeyDown);
    window.addEventListener('keyup', this.onKeyUp);
    window.addEventListener('blur', this.onWindowBlur);
    const dom = this.renderer.domElement;
    dom.addEventListener('mousemove', this.onMouseMove);
    dom.addEventListener('mousedown', this.onMouseDown);
    window.addEventListener('mouseup', this.onMouseUp);
    dom.addEventListener('wheel', this.onWheel, { passive: true });
    dom.addEventListener('contextmenu', this.onContextMenu);
  }

  public dispose(): void {
    this.disposed = true;
    cancelAnimationFrame(this.animFrameId);
    window.removeEventListener('resize', this.onResize);
    window.removeEventListener('keydown', this.onKeyDown);
    window.removeEventListener('keyup', this.onKeyUp);
    window.removeEventListener('blur', this.onWindowBlur);
    const dom = this.renderer.domElement;
    dom.removeEventListener('mousemove', this.onMouseMove);
    dom.removeEventListener('mousedown', this.onMouseDown);
    window.removeEventListener('mouseup', this.onMouseUp);
    dom.removeEventListener('wheel', this.onWheel);
    dom.removeEventListener('contextmenu', this.onContextMenu);
    for (const hl of this.heroLights) hl.dispose();
    this.heroLights = [];
    for (const rag of this.ragdolls) rag.dispose(this.scene);
    this.ragdolls = [];
    this.shockwaveGeo?.dispose();
    this.boltGeo?.dispose();
    for (const e of this.shockwavePool) {
      this.scene.remove(e.mesh);
      (e.mesh.material as THREE.Material).dispose();
    }
    this.shockwavePool = [];
    this.fx?.dispose();
    this.pipeline?.dispose();
    this.renderer.dispose();
    if (dom.parentElement === this.container) {
      this.container.removeChild(dom);
    }
  }

  private onWindowBlur = (): void => {
    this.keys.clear();
    this.lmbDown = false;
    this.rmbDown = false;
    if (this.player) this.player.blocking = false;
    this.cancelGrab();
    if (this.phase === 'playing') this.pauseGame();
  };

  private onContextMenu = (e: MouseEvent): void => {
    e.preventDefault();
  };

  private onResize = (): void => {
    if (!this.container) return;
    const w = Math.max(1, this.container.clientWidth);
    const h = Math.max(1, this.container.clientHeight);
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
    this.renderer.setSize(w, h);
    this.pipeline?.resize(w, h);
  };

  private onWheel = (e: WheelEvent): void => {
    this.camZoom = Math.max(0.75, Math.min(1.42, this.camZoom + e.deltaY * 0.0006));
  };

  private onKeyDown = (e: KeyboardEvent): void => {
    const code = e.code;

    if (code === 'Escape' || code === 'KeyP') {
      e.preventDefault();
      this.togglePause();
      return;
    }

    this.keys.add(code);

    if (this.phase !== 'playing') return;

    if (code === 'Space') {
      e.preventDefault();
      if (!this.player.blocking) {
        this.player.blocking = true;
        this.player.blockStartTimer = 0.36;
      }
    } else if (code === 'KeyQ') {
      this.tryPlayerShieldBash();
    } else if (code === 'ShiftLeft' || code === 'ShiftRight') {
      this.tryPlayerDash();
    } else if (code === 'KeyE') {
      this.tryPlayerAbility('e');
    } else if (code === 'KeyR') {
      this.tryPlayerAbility('r');
    } else if (code === 'KeyG') {
      // Tap = shove the nearest body. Hold = lift the nearest gladiator and throw them.
      if (!e.repeat) this.beginGrabKeyPress();
    } else if (code === 'KeyF') {
      this.tryBerserk();
    } else if (code === 'KeyX') {
      if (!e.repeat) this.tryFinisher();
    } else if (code === 'KeyT') {
      this.trySummonNearestSpectator();
    } else if (code === 'KeyV') {
      this.toggleMouseMode();
    } else if (code === 'Digit1') {
      this.selectWeapon(this.progression.unlockedWeapons[0]);
    } else if (code === 'Digit2' && this.progression.unlockedWeapons[1]) {
      this.selectWeapon(this.progression.unlockedWeapons[1]);
    } else if (code === 'Digit3' && this.progression.unlockedWeapons[2]) {
      this.selectWeapon(this.progression.unlockedWeapons[2]);
    } else if (code === 'Digit4' && this.progression.unlockedWeapons[3]) {
      this.selectWeapon(this.progression.unlockedWeapons[3]);
    } else if (code === 'Digit5' && this.progression.unlockedWeapons[4]) {
      this.selectWeapon(this.progression.unlockedWeapons[4]);
    }
  };

  private onKeyUp = (e: KeyboardEvent): void => {
    this.keys.delete(e.code);
    if (e.code === 'Space' && !this.rmbDown) {
      this.player.blocking = false;
    }
    if (e.code === 'KeyG') {
      this.endGrabKeyPress();
    }
  };

  private beginGrabKeyPress(): void {
    if (this.grabKeyHeld) return;
    this.grabKeyHeld = true;
    this.grabKeyPendingTimer = 0.16;
  }

  private endGrabKeyPress(): void {
    if (!this.grabKeyHeld) return;
    this.grabKeyHeld = false;
    if (this.phase !== 'playing') {
      this.grabKeyPendingTimer = 0;
      return;
    }
    if (this.grabbedTarget && this.grabbedTarget.viaKey) {
      this.releaseGrabbedTarget();
      return;
    }
    if (this.grabKeyPendingTimer > 0) {
      this.grabKeyPendingTimer = 0;
      this.tryPlayerShove();
    }
  }

  /**
   * The camera follows the player, so a cursor that stands still on screen points at a
   * different world position every frame. Re-cast the last cursor position each tick so
   * attacks, abilities and the spear charge always go where the cursor really is.
   */
  private refreshAimFromCursor(): void {
    // On touch devices the browser sends phantom mouse events after every tap; re-casting that
    // stale cursor each frame used to overwrite the joystick aim, so the hero stopped turning
    // toward where he walked and looked frozen.
    if (touchInput.enabled) return;
    if (!this.lastMouseClient) return;
    this.updateMouseRay(this.lastMouseClient.x, this.lastMouseClient.y);
  }

  private updateMouseRay(clientX: number, clientY: number): void {
    this.lastMouseClient = { x: clientX, y: clientY };
    const rect = this.renderer.domElement.getBoundingClientRect();
    this.mouseClient.x = clientX - rect.left;
    this.mouseClient.y = clientY - rect.top;
    this.mouseNdc.x = ((clientX - rect.left) / Math.max(1, rect.width)) * 2 - 1;
    this.mouseNdc.y = -((clientY - rect.top) / Math.max(1, rect.height)) * 2 + 1;
    this.raycaster.setFromCamera(this.mouseNdc, this.camera);

    const floorHit = intersectRayWithYPlane(
      { origin: this.raycaster.ray.origin, direction: this.raycaster.ray.direction },
      0
    );
    if (floorHit) {
      this.aimWorld.set(floorHit.x, 0, floorHit.z);
    }
  }

  private onMouseMove = (e: MouseEvent): void => {
    if (touchInput.enabled) return;
    this.updateMouseRay(e.clientX, e.clientY);
  };

  private onMouseDown = (e: MouseEvent): void => {
    if (touchInput.enabled) return; // phantom mouse events from taps must never attack/grab
    if (this.phase !== 'playing') return;
    arenaAudio.unlock();
    this.updateMouseRay(e.clientX, e.clientY);

    if (e.button === 2) {
      // RIGHT MOUSE = hold up the Scutum to shield-block incoming strikes.
      e.preventDefault();
      this.rmbDown = true;
      if (!this.player.blocking) {
        this.player.blocking = true;
        this.player.blockStartTimer = 0.36;
      }
      return;
    }

    if (e.button === 0) {
      this.lmbDown = true;
      this.grabPressStartedAt = performance.now();
      this.grabPressStartMouse = { x: e.clientX, y: e.clientY };
      const wantsGrab = this.mouseMode === 'grab' || e.altKey;
      // In attack mode, clicking a spectator in the stands still recruits them.
      const handled = wantsGrab ? this.tryStartGrab(true, true) : this.tryStartGrab(false, true);
      if (!handled) this.tryPlayerAttack();
    }
  };

  private onMouseUp = (e: MouseEvent): void => {
    if (touchInput.enabled) return;
    if (e.button === 0) {
      this.lmbDown = false;
      if (this.grabbedTarget && !this.grabbedTarget.viaKey) {
        const heldMs = performance.now() - this.grabPressStartedAt;
        const moved = Math.hypot(
          e.clientX - this.grabPressStartMouse.x,
          e.clientY - this.grabPressStartMouse.y
        );
        // A quick click on a spectator (no drag) makes them leap down beside you.
        if (this.grabbedTarget.targetType === 'spectator' && (heldMs < 240 || moved < 14)) {
          this.summonGrabbedSpectatorBesidePlayer();
        } else {
          this.releaseGrabbedTarget();
        }
      }
    }
    if (e.button === 2) {
      this.rmbDown = false;
      if (!this.keys.has('Space')) this.player.blocking = false;
    }
  };

  /** Iron Grip power-up extends your grappling reach. */
  private get grabRange(): number {
    return GRAB_RANGE_BASE + this.meta.grabRangeBonus;
  }

  private summonCostFor(role: SpectatorRole): number {
    return getSummonCost(role, this.progression, this.summonDiscountTimer > 0 ? 0.5 : 1);
  }

  private beginFighterGrab(f: FighterState, viaKey: boolean): void {
    f.isGrabbed = true;
    f.windupTimer = 0;
    f.windupType = 'none';
    f.vx = 0;
    f.vz = 0;
    f.vy = 0;
    this.grabbedTarget = {
      targetType: 'fighter',
      targetId: f.id,
      label: f.name,
      lastX: f.x,
      lastZ: f.z,
      throwVx: 0,
      throwVz: 0,
      overArena: true,
      viaKey,
    };
    this.grabHoldTimer = GRAB_MAX_HOLD;
    this.player.facing = Math.atan2(f.x - this.player.x, f.z - this.player.z);
    arenaAudio.playGrab(false);
    this.emitHudSnapshot();
  }

  /** Hold [G]: lift the nearest gladiator within arm's reach. */
  private startKeyGrabNearest(): boolean {
    if (this.grabbedTarget) return true;
    if (this.grabCooldown > 0) return false;
    const target = findNearestFighter(
      this.player.x,
      this.player.z,
      this.fighters,
      this.grabRange,
      (f) => !f.isPlayer && f.hp > 0 && !f.isGrabbed
    );
    if (!target) return false;
    this.beginFighterGrab(target, true);
    return true;
  }

  /**
   * Mouse grab: returns true when the click was consumed (even if the grab was refused),
   * so the player does not accidentally swing at a spectator they tried to recruit.
   */
  private tryStartGrab(allowEnemyFighters: boolean, allowSpectators: boolean): boolean {
    if (this.grabbedTarget) return false;
    const hit = findBestGrabTarget(
      { origin: this.raycaster.ray.origin, direction: this.raycaster.ray.direction },
      this.fighters,
      this.spectators,
      {
        allowEnemyFighters,
        allowSpectators,
        origin: { x: this.player.x, z: this.player.z },
        fighterRange: this.grabRange,
        spectatorRange: SUMMON_RANGE,
      }
    );
    if (!hit) return false;

    if (!hit.inRange) {
      this.spawnFloatingText(
        hit.x,
        hit.y + 2.2,
        hit.z,
        hit.targetType === 'spectator'
          ? `MOVE CLOSER TO THE STANDS (${hit.distance.toFixed(1)}m)`
          : `TOO FAR TO GRAB (${hit.distance.toFixed(1)}m)`,
        '#fbbf24'
      );
      return true;
    }

    if (hit.targetType === 'fighter') {
      const f = this.fighters.find((x) => x.id === hit.targetId);
      if (!f) return false;
      if (this.grabCooldown > 0) {
        this.spawnFloatingText(
          f.x,
          2.3 * f.scale,
          f.z,
          `GRAB RECHARGING ${this.grabCooldown.toFixed(1)}s`,
          '#a8a29e'
        );
        return true;
      }
      this.beginFighterGrab(f, false);
      return true;
    }

    const s = this.spectators.find((x) => x.id === hit.targetId);
    if (!s || s.isThrownToArena) return false;
    const cost = this.summonCostFor(s.role);
    if (this.progression.denarii < cost) {
      arenaAudio.playSwing(0.5);
      this.spawnFloatingText(
        s.x,
        s.y + 2.0,
        s.z,
        `NEED ${cost} DENARII (YOU HAVE ${this.progression.denarii})`,
        '#f87171',
        true
      );
      return true;
    }
    s.isGrabbed = true;
    this.grabbedTarget = {
      targetType: 'spectator',
      targetId: s.id,
      label: hit.label,
      lastX: s.x,
      lastZ: s.z,
      throwVx: 0,
      throwVz: 0,
      overArena: false,
      viaKey: false,
    };
    arenaAudio.playGrab(true);
    this.emitHudSnapshot();
    return true;
  }

  private returnSpectatorToSeat(s: SpectatorState): void {
    s.isGrabbed = false;
    s.x = s.baseX;
    s.y = s.baseY;
    s.z = s.baseZ;
    s.vx = 0;
    s.vz = 0;
    const mesh = this.spectatorMeshes.get(s.id);
    if (mesh) {
      mesh.position.set(s.x, s.y, s.z);
      mesh.rotation.set(0, Math.atan2(-s.x, -s.z), 0);
    }
  }

  private summonGrabbedSpectatorBesidePlayer(): void {
    const g = this.grabbedTarget;
    if (!g || g.targetType !== 'spectator') return;
    this.grabbedTarget = null;
    this.grabTetherLine.visible = false;
    this.grabDropRing.visible = false;
    const s = this.spectators.find((x) => x.id === g.targetId);
    if (!s) return;
    s.isGrabbed = false;
    this.landSpectatorBesidePlayer(s);
  }

  private landSpectatorBesidePlayer(s: SpectatorState): void {
    const dirX = s.baseX - this.player.x;
    const dirZ = s.baseZ - this.player.z;
    const len = Math.hypot(dirX, dirZ) || 1;
    let x = this.player.x + (dirX / len) * 2.3;
    let z = this.player.z + (dirZ / len) * 2.3;
    const r = Math.hypot(x, z);
    const maxR = ARENA_RADIUS - 1.6;
    if (r > maxR) {
      x *= maxR / r;
      z *= maxR / r;
    }
    s.x = x;
    s.z = z;
    s.y = 0;
    s.vx = 0;
    s.vz = 0;
    this.placeConscript(s);
  }

  /** [T]: the nearest spectator in reach vaults the wall and lands beside you. */
  private trySummonNearestSpectator(): void {
    if (this.phase !== 'playing' || this.grabbedTarget) return;
    const found = findNearestSpectator(this.player.x, this.player.z, this.spectators, SUMMON_RANGE);
    if (!found) {
      this.spawnFloatingText(this.player.x, 2.4, this.player.z, 'NO SPECTATORS NEARBY', '#a8a29e');
      return;
    }
    const cost = this.summonCostFor(found.spectator.role);
    if (this.progression.denarii < cost) {
      arenaAudio.playSwing(0.5);
      this.spawnFloatingText(
        this.player.x,
        2.4,
        this.player.z,
        `NEED ${cost} DENARII FOR ${SPECTATOR_ROLES[found.spectator.role].name.toUpperCase()}`,
        '#f87171',
        true
      );
      return;
    }
    this.landSpectatorBesidePlayer(found.spectator);
  }

  /** Pays the Denarii and turns a spectator standing on the sand into a drafted ally. */
  private placeConscript(s: SpectatorState): void {
    this.tEmit('summon');
    const def = SPECTATOR_ROLES[s.role];
    const cost = this.summonCostFor(s.role);
    this.progression.denarii = Math.max(0, this.progression.denarii - cost);
    s.isThrownToArena = true;
    s.isGrabbed = false;
    const mesh = this.spectatorMeshes.get(s.id);
    if (mesh) mesh.visible = false;

    const tier = getThreatTierForTime(this.elapsedTime);
    const conscript = promoteSpectatorToFighter(
      s,
      `conscript_${this.entityIdCounter++}`,
      tier.statScale,
      1 + this.progression.passives.conscriptPowerMult,
      this.progression.passives.conscriptDiscipline
    );
    if (this.player.berserkTimer > 0 && this.progression.passives.berserkBuffsAllies) {
      conscript.rallyTimer = this.player.berserkTimer;
    }
    this.fighters.push(conscript);
    const rig = createFighterRig(conscript, 'gladius');
    this.fighterVisuals.set(conscript.id, rig);
    this.scene.add(rig.root);

    // Landing shockwave: the heavier the recruit, the harder the body drop.
    this.spawnShockwave(conscript.x, conscript.z, 3.6, 0xc084fc);
    this.spawnBurstParticles(conscript.x, 0.8, conscript.z, 0xd6b27c, 16);
    const dropDmg = 22 + Math.round(conscript.damage * 0.6);
    for (const enemy of this.fighters) {
      if (enemy.faction !== 'enemy' || enemy.hp <= 0) continue;
      if (Math.hypot(enemy.x - conscript.x, enemy.z - conscript.z) < 3.4) {
        this.damageFighter(enemy, dropDmg, conscript.x, conscript.z, 14, 'BODY DROP!');
      }
    }

    this.progression.spectatorsTossed += 1;
    this.addCrowdFavor(def.taunt ? 25 : 12);
    arenaAudio.playSummon();
    arenaAudio.playCrowdCheer();
    this.spawnFloatingText(
      conscript.x,
      2.3,
      conscript.z,
      `${def.name.toUpperCase()} JOINS! -${cost} DENARII`,
      '#e879f9',
      true
    );
    this.pushBanner(
      `${def.name.toUpperCase()} ENTERS THE ARENA!`,
      `${cost} Denarii paid • ${this.progression.denarii} left • ${def.description}`,
      'cyan'
    );
    this.emitHudSnapshot();
  }

  /** Tap [G]: shoulder-check the nearest body. Whatever it crashes into is damaged and slowed. */
  private tryPlayerShove(): void {
    const p = this.player;
    if (this.phase !== 'playing' || this.shoveCooldown > 0 || p.stunTimer > 0 || this.grabbedTarget) return;
    const target = findNearestFighter(
      p.x,
      p.z,
      this.fighters,
      SHOVE_RANGE,
      (f) => !f.isPlayer && f.hp > 0 && !f.isGrabbed
    );
    if (!target) {
      this.shoveCooldown = 0.5;
      arenaAudio.playSwing(0.6);
      this.spawnFloatingText(p.x, 2.2, p.z, 'NO ONE TO SHOVE', '#a8a29e');
      return;
    }

    this.shoveCooldown = SHOVE_COOLDOWN * this.progression.passives.grabCooldownMult;
    const dx = target.x - p.x;
    const dz = target.z - p.z;
    const len = Math.hypot(dx, dz) || 1;
    p.facing = Math.atan2(dx, dz);

    const berserkMult = p.berserkTimer > 0 ? 1.35 : 1;
    const force = (21 * this.progression.passives.shoveMult * berserkMult) / Math.max(0.75, target.mass * 0.8);
    target.vx = (dx / len) * force;
    target.vz = (dz / len) * force;
    target.vy = 2.2;
    target.lastShovedByPlayerTimer = 1.6;
    target.shoveImpactArmed = true;
    target.windupTimer = 0;
    target.windupType = 'none';
    target.stunTimer = Math.max(target.stunTimer, 0.35);

    if (target.faction === 'enemy') {
      const dmg =
        (12 + this.progression.level * 1.5) *
        this.progression.passives.damageMult *
        this.progression.passives.shoveDamageMult;
      this.damageFighter(target, dmg, p.x, p.z, 2, 'SHOVE!');
      this.addRage(4);
    } else {
      this.spawnFloatingText(target.x, 2.2 * target.scale, target.z, 'ALLY HURLED!', '#c084fc');
    }

    p.vx += (dx / len) * 4;
    p.vz += (dz / len) * 4;
    arenaAudio.playBash();
    this.spawnSlashArcEffect(p.x, p.z, p.facing, 2.6, 90, 0xfbbf24);
    this.spawnBurstParticles(target.x, 1.0, target.z, 0xfbbf24, 8);
    this.shakeIntensity = Math.max(this.shakeIntensity, 0.15);
    this.emitHudSnapshot();
  }

  /** Requests a cinematic bullet-time beat (never stacks below the current one). */
  private triggerSlowmo(duration: number): void {
    if (!this.settings.screenShake) return; // respect the "reduced motion" toggle
    this.slowmoTimer = Math.max(this.slowmoTimer, duration);
  }

  private addRage(amount: number): void {
    const p = this.player;
    this.combatIdleTimer = 0;
    if (p.berserkTimer > 0) return;
    const mult = this.progression.passives.rageGainMult * (p.exhaustTimer > 0 ? 0.5 : 1);
    const before = this.rage;
    this.rage = Math.min(RAGE_MAX, this.rage + amount * mult);
    if (before < RAGE_MAX && this.rage >= RAGE_MAX) {
      arenaAudio.playGreenTelegraph();
      this.spawnFloatingText(p.x, 2.6, p.z, 'BERSERK READY — PRESS F', '#fb7185', true);
    }
  }

  private rallyConscripts(duration: number, heal: boolean): number {
    let count = 0;
    for (const f of this.fighters) {
      if (f.faction !== 'conscript' || f.hp <= 0) continue;
      count++;
      f.rallyTimer = Math.max(f.rallyTimer, duration);
      f.stunTimer = 0;
      f.slowTimer = 0;
      if (heal) f.hp = Math.min(f.maxHp, f.hp + f.maxHp * 0.35);
      this.spawnBurstParticles(f.x, 1.2, f.z, 0xc084fc, 8);
    }
    return count;
  }

  /** [F]: spend a full Rage bar. Shield down, blood up. */
  private tryBerserk(): void {
    const p = this.player;
    if (this.phase !== 'playing' || p.berserkTimer > 0 || p.stunTimer > 0) return;
    if (this.rage < RAGE_MAX) {
      this.spawnFloatingText(p.x, 2.4, p.z, `RAGE ${Math.round(this.rage)} / ${RAGE_MAX}`, '#fda4af');
      return;
    }
    this.rage = 0;
    this.berserkExtension = 0;
    p.berserkTimer = BERSERK_BASE_DURATION + this.progression.passives.berserkDurationBonus;
    this.tEmit('berserk');
    p.blocking = false;
    p.slowTimer = 0;
    p.stunTimer = 0;
    p.invulnTimer = Math.max(p.invulnTimer, 0.4);
    this.hitstopTimer = 0.05;
    this.shakeIntensity = Math.max(this.shakeIntensity, 0.35);

    arenaAudio.playBerserk();
    this.pipeline?.punch(0.85);
    this.fx.beam(p.x, p.z, 9.5, 0xef4444, 0.42);
    this.fx.spark(p.x, 1.2, p.z, 0xff3b1f, 40, 1.7);
    this.spawnShockwave(p.x, p.z, 4.8, 0xef4444);
    this.spawnBurstParticles(p.x, 1.2, p.z, 0xef4444, 22);
    for (const f of this.fighters) {
      if (f.faction !== 'enemy' || f.hp <= 0 || f.isGrabbed) continue;
      if (Math.hypot(f.x - p.x, f.z - p.z) <= 4.8 + f.radius) {
        this.damageFighter(f, 12 * this.progression.passives.damageMult, p.x, p.z, 14 * this.progression.passives.shoveMult);
      }
    }
    if (this.progression.passives.berserkBuffsAllies) {
      this.rallyConscripts(p.berserkTimer, false);
    }
    this.addCrowdFavor(12);
    this.pushBanner(
      'BERSERK!',
      'Shield down, blood up: +40% damage, +30% attack speed, lifesteal, unstoppable.',
      'crimson'
    );
    this.emitHudSnapshot();
  }

  private releaseGrabbedTarget(): void {
    if (!this.grabbedTarget) return;
    const g = this.grabbedTarget;
    this.grabbedTarget = null;
    this.grabHoldTimer = 0;
    this.grabTetherLine.visible = false;
    this.grabDropRing.visible = false;

    if (g.targetType === 'fighter') {
      const f = this.fighters.find((x) => x.id === g.targetId);
      if (f) {
        f.isGrabbed = false;
        f.vx = g.throwVx;
        f.vz = g.throwVz;
        f.vy = -6.0;
        f.grabThrowArmed = true;
        f.shoveImpactArmed = true;
        f.lastShovedByPlayerTimer = 1.8;
        f.stunTimer = Math.max(f.stunTimer, 0.7);
      }
      this.grabCooldown = GRAB_COOLDOWN * this.progression.passives.grabCooldownMult;
      arenaAudio.playThrow();
      this.tEmit('thrown');
    } else {
      const s = this.spectators.find((x) => x.id === g.targetId);
      if (s) {
        s.isGrabbed = false;
        const insideArena = Math.hypot(s.x, s.z) < ARENA_RADIUS - 0.65;
        if (insideArena && this.progression.denarii >= this.summonCostFor(s.role)) {
          s.vx = g.throwVx;
          s.vz = g.throwVz;
          s.y = 0;
          arenaAudio.playThrow();
          this.placeConscript(s);
        } else {
          if (insideArena) {
            this.spawnFloatingText(s.x, 2.2, s.z, 'NOT ENOUGH DENARII', '#f87171');
          }
          this.returnSpectatorToSeat(s);
        }
      }
    }
    this.emitHudSnapshot();
  }

  /** Every point of damage a gladiator takes goes through this: meta perks × Testudo Formation. */
  private incomingMult(p: FighterState): number {
    return this.meta.damageTakenMult * ((p.testudoTimer ?? 0) > 0 ? TESTUDO_DAMAGE_MULT : 1);
  }

  private isLeaping(f: FighterState): boolean {
    return this.leaps.has(f.id);
  }

  private animOf(f: FighterState): AnimState {
    let a = this.anims.get(f.id);
    if (!a) {
      a = newAnimState();
      this.anims.set(f.id, a);
    }
    return a;
  }

  /** Compact per-fighter animation for the co-op partner's screen (undefined when idle). */
  private netAnimOf(f: FighterState): RemoteFighter['anim'] {
    const a = this.anims.get(f.id);
    if (!a) return undefined;
    const out: NonNullable<RemoteFighter['anim']> = {};
    if (a.swingTimer >= 0) {
      out.swingWeapon = a.swingWeapon;
      out.swingT = a.swingTimer;
      out.flip = a.swingComboFlip;
    }
    if (a.cast) {
      out.castId = a.cast.id;
      out.castT = a.cast.t;
    }
    if (a.motionKind !== 'none') {
      out.motionKind = a.motionKind;
      out.motionT = a.motionTimer;
      out.special = a.motionSpecialId;
    }
    return Object.keys(out).length ? out : undefined;
  }

  /** Only the host's own gladiator listens to the touch sticks (never the co-op partner). */
  private touchDrives(p: FighterState): boolean {
    return touchInput.enabled && p.id === 'player';
  }

  private cycleWeapon(): void {
    const list = this.progression.unlockedWeapons;
    if (list.length < 2) return;
    const i = list.indexOf(this.progression.equippedWeapon);
    this.selectWeapon(list[(i + 1) % list.length]);
  }

  /**
   * Translates the on-screen controls (touchInput.ts) into the very same actions the keyboard
   * and mouse trigger: queued button presses, the aim point, hold-to-attack, hold-to-block and
   * hold-to-grab. Runs once per simulation step.
   */
  private applyTouchInput(): void {
    if (!touchInput.enabled) {
      // The touch UI went away mid-fight: let go of anything it was holding.
      if (this.touchAttackOn) {
        this.touchAttackOn = false;
        this.lmbDown = false;
      }
      if (this.touchBlockHeld) {
        this.touchBlockHeld = false;
        this.rmbDown = false;
      }
      if (this.touchGrabHeld) {
        this.touchGrabHeld = false;
        this.endGrabKeyPress();
      }
      return;
    }
    const p = this.player;
    if (this.mouseMode !== 'attack') this.mouseMode = 'attack';

    for (const action of touchInput.drain()) {
      switch (action) {
        case 'dash':
          this.tryPlayerDash();
          break;
        case 'ability_e':
          this.tryPlayerAbility('e');
          break;
        case 'ability_r':
          this.tryPlayerAbility('r');
          break;
        case 'special':
          this.tryPlayerShieldBash();
          break;
        case 'shove':
          this.tryPlayerShove();
          break;
        case 'berserk':
          this.tryBerserk();
          break;
        case 'finisher':
          this.tryFinisher();
          break;
        case 'summon':
          this.trySummonNearestSpectator();
          break;
        case 'weapon_next':
          this.cycleWeapon();
          break;
      }
    }

    // What the attack controls mean this tick (tap = one swing; hold only with auto-attack on).
    const attackHeld = touchInput.held.attack;
    const intent = touchAttackIntent({
      autoAttack: touchInput.autoAttack,
      attackHeld,
      prevAttackHeld: this.touchAttackBtnWas,
      stickAttacking: touchInput.attacking,
    });
    this.touchAttackBtnWas = attackHeld;

    // Aim: the right stick points the weapon. Without it an attack turns toward the nearest enemy
    // (aim assist); otherwise the gladiator simply faces where he walks.
    const aim = touchInput.aim;
    const move = touchInput.move;
    if (aim.active && aim.magnitude > 0) {
      this.aimWorld.set(p.x + aim.x * AIM_DISTANCE, 0, p.z + aim.z * AIM_DISTANCE);
    } else {
      const assist =
        attackHeld || intent.hold
          ? nearestTargetDir(
              p.x,
              p.z,
              this.fighters.filter((f) => f.faction === 'enemy' && f.hp > 0)
            )
          : null;
      if (assist) {
        this.aimWorld.set(p.x + assist.x * AIM_DISTANCE, 0, p.z + assist.z * AIM_DISTANCE);
      } else if (move.magnitude > 0) {
        this.aimWorld.set(p.x + move.x * AIM_DISTANCE, 0, p.z + move.z * AIM_DISTANCE);
      }
    }

    // Attack: a tap swings once; holding keeps swinging only when auto-attack is enabled.
    if (intent.swingNow && !this.grabbedTarget) this.tryPlayerAttack();
    const wantAttack = intent.hold && !this.grabbedTarget;
    if (wantAttack !== this.touchAttackOn) {
      this.touchAttackOn = wantAttack;
      this.lmbDown = wantAttack;
    }

    // Block: hold the shield button (like the right mouse button).
    const wantBlock = touchInput.held.block;
    if (wantBlock !== this.touchBlockHeld) {
      this.touchBlockHeld = wantBlock;
      this.rmbDown = wantBlock;
      if (wantBlock) {
        if (!p.blocking) {
          p.blocking = true;
          p.blockStartTimer = 0.36;
        }
      } else if (!this.keys.has('Space')) {
        p.blocking = false;
      }
    }

    // Grab: tap = shove, hold = lift & throw (exactly like the G key).
    const wantGrab = touchInput.held.grab;
    if (wantGrab !== this.touchGrabHeld) {
      this.touchGrabHeld = wantGrab;
      if (wantGrab) this.beginGrabKeyPress();
      else this.endGrabKeyPress();
    }
  }

  private hasMoveInput(): boolean {
    if (touchInput.moving && this.touchDrives(this.player)) return true;
    return (
      this.keys.has('KeyW') || this.keys.has('ArrowUp') ||
      this.keys.has('KeyS') || this.keys.has('ArrowDown') ||
      this.keys.has('KeyA') || this.keys.has('ArrowLeft') ||
      this.keys.has('KeyD') || this.keys.has('ArrowRight')
    );
  }

  /**
   * Animation-cancel: the hit lands the instant the swing starts, so the long recovery
   * pose is purely cosmetic. As soon as the strike has played, any movement input ends
   * the swing and the rig blends back to its run stance instead of staying locked in the pose.
   */
  private cancelSwingRecoveryOnMove(): void {
    const a = this.animOf(this.player);
    if (a.swingTimer < 0 || !this.hasMoveInput()) return;
    const profile = SWING_PROFILES[a.swingWeapon];
    if (!profile) return;
    const strikeDoneAt = profile.duration * (profile.anticipation + (1 - profile.anticipation) * 0.4) * 0.8;
    if (a.swingTimer >= strikeDoneAt) a.swingTimer = -1;
  }

  private tryPlayerAttack(): void {
    if (this.player.attackCooldown > 0 || this.player.stunTimer > 0 || this.isLeaping(this.player)) return;

    const wep = WEAPONS[this.progression.equippedWeapon];
    const rank = this.progression.weaponRanks[wep.id] || 1;
    const berserk = this.player.berserkTimer > 0;
    const warCryBonus = this.player.warCryTimer > 0 ? 1.3 : 1.0;
    const speedMult = warCryBonus * (berserk ? 1.3 : 1.0) * (1 + (rank - 1) * 0.06);

    this.player.blocking = false;
    this.player.attackCooldown = (wep.cooldown * this.progression.passives.cooldownMult) / speedMult;
    const atkAnim = this.animOf(this.player);
    atkAnim.swingTimer = 0;
    atkAnim.swingWeapon = wep.id;
    atkAnim.swingComboFlip *= -1;
    this.player.comboStep = (this.player.comboStep + 1) % 3;

    // Face mouse cursor on swing
    const dxAim = this.aimWorld.x - this.player.x;
    const dzAim = this.aimWorld.z - this.player.z;
    if (Math.hypot(dxAim, dzAim) > 0.1) {
      this.player.facing = Math.atan2(dxAim, dzAim);
    }

    // Small forward lunge step — only when standing still. While the player is already
    // running it must not drag them toward the cursor or cancel their own momentum.
    const lungeForce = this.hasMoveInput() ? 0.9 : 3.8;
    this.player.vx += Math.sin(this.player.facing) * lungeForce;
    this.player.vz += Math.cos(this.player.facing) * lungeForce;

    arenaAudio.playSwing(wep.id === 'twin_blades' ? 1.3 : wep.id === 'war_hammer' ? 0.72 : 1.0);
    this.spawnSlashArcEffect(this.player.x, this.player.z, this.player.facing, wep.range, wep.arcDeg, wep.accentHex);

    const halfArcRad = ((wep.arcDeg * Math.PI) / 180) * 0.5;
    const isGladiusComboShove = wep.id === 'gladius' && this.player.comboStep === 0;
    const rankDmgScale = 1 + (rank - 1) * 0.18;
    const rankShoveScale = 1 + (rank - 1) * 0.12;
    const baseDmg =
      wep.damage *
      rankDmgScale *
      this.progression.passives.damageMult *
      (this.player.warCryTimer > 0 ? 1.25 : 1.0) *
      (berserk ? 1.4 : 1.0);
    const lifestealPct =
      this.progression.passives.lifestealPct + (berserk ? 0.15 : 0) + ((this.player.thirstTimer ?? 0) > 0 ? THIRST_LIFESTEAL : 0);

    let hitCount = 0;
    for (const target of this.fighters) {
      if (target.isPlayer || target.hp <= 0 || target.isGrabbed) continue;
      // Don't murder drafted conscript allies unless player has nothing else; actually conscripts help fight enemies!
      if (target.faction === 'conscript') continue;

      const tx = target.x - this.player.x;
      const tz = target.z - this.player.z;
      const dist = Math.hypot(tx, tz);
      if (dist > wep.range + target.radius) continue;

      let inHitZone = false;
      if (wep.arcDeg >= 350) {
        inHitZone = true;
      } else {
        const angToTarget = Math.atan2(tx, tz);
        const diff = Math.abs(Math.atan2(Math.sin(angToTarget - this.player.facing), Math.cos(angToTarget - this.player.facing)));
        inHitZone = diff <= halfArcRad + 0.18;
      }

      if (!inHitZone) continue;
      if (!wep.pierce && wep.arcDeg < 100 && hitCount >= 2) break;

      hitCount++;
      const isCrit = Math.random() < wep.critChance + this.meta.critBonus;
      const backstab = isBackstab(
        this.player.x,
        this.player.z,
        target.x,
        target.z,
        target.facing
      );
      let dmg = baseDmg * (isCrit ? 1.55 : 1.0);

      // Shielded enemy frontal reduction unless broken/hammer/falx
      if (target.shielded && target.stunTimer <= 0 && wep.id !== 'war_hammer' && wep.id !== 'great_falx') {
        const toPlayerAng = Math.atan2(this.player.x - target.x, this.player.z - target.z);
        const faceDiff = Math.abs(
          Math.atan2(Math.sin(toPlayerAng - target.facing), Math.cos(toPlayerAng - target.facing))
        );
        if (faceDiff < 0.85) {
          dmg *= 0.65;
        }
      }

      const backstabMult = BACKSTAB_DAMAGE_MULT + this.progression.passives.backstabBonus;
      if (backstab) {
        // BACKSTAB: punish enemies who turn their back or commit to a windup.
        dmg *= backstabMult;
        this.progression.backstabs += 1;
        target.stunTimer = Math.max(target.stunTimer, 0.42);
        target.shielded = false;
        this.addCrowdFavor(5);
        arenaAudio.playBackstab();
        this.spawnBurstParticles(target.x, 1.25, target.z, 0xf472b6, 12);
      }

      // Rear ambush hits ignore the shield entirely and force a stagger.
      const shove =
        wep.shoveForce *
        rankShoveScale *
        this.progression.passives.shoveMult *
        (isGladiusComboShove ? 1.55 : 1.0) *
        (backstab ? 1.18 : 1.0);

      if (wep.bleedDps > 0) {
        target.bleedDps = wep.bleedDps;
        target.bleedTimer = 3.0;
      }

      this.damageFighter(
        target,
        dmg,
        this.player.x,
        this.player.z,
        shove,
        backstab ? 'BACKSTAB!' : isCrit ? 'CRIT!' : undefined
      );
      if (backstab) {
        this.spawnFloatingText(
          target.x,
          2.7 * target.scale,
          target.z,
          `AMBUSH ×${backstabMult.toFixed(2).replace(/0+$/, '').replace(/\.$/, '')}`,
          '#f472b6',
          true
        );
      }

      if (lifestealPct > 0) {
        const ls = dmg * lifestealPct;
        this.player.hp = Math.min(this.player.maxHp, this.player.hp + ls);
      }
      this.addRage(backstab ? 9 : 5);
    }

    if (hitCount > 0) {
      arenaAudio.playHit(wep.id === 'war_hammer');
      this.shakeIntensity = Math.max(this.shakeIntensity, wep.id === 'war_hammer' ? 0.28 : 0.12);
    }
  }

  /** Weapon-specific Q ability. No scutum means no shield bash. */
  private tryWeaponSpecial(): void {
    const p = this.player;
    const wep = WEAPONS[this.progression.equippedWeapon];
    const sp = weaponSpecial(this.progression.equippedWeapon);
    p.blocking = false;
    p.bashCooldown = sp.cooldown * this.progression.passives.cooldownMult;
    this.tEmit('special');
    {
      const a = this.animOf(this.player);
      a.motionKind = 'special';
      a.motionTimer = 0;
      a.motionSpecialId = sp.id;
    }

    const dxAim = this.aimWorld.x - p.x;
    const dzAim = this.aimWorld.z - p.z;
    if (Math.hypot(dxAim, dzAim) > 0.1) p.facing = Math.atan2(dxAim, dzAim);

    const color = new THREE.Color(sp.color).getHex();
    arenaAudio.playSwing(sp.id === 'quake_slam' ? 0.6 : 1.15);
    this.spawnSlashArcEffect(p.x, p.z, p.facing, sp.radius, sp.arcDeg, color);
    this.spawnShockwave(p.x, p.z, sp.radius * 0.8, color);
    this.fx.spark(p.x, 1.0, p.z, color, 18, 1.1);
    this.pipeline?.punch(0.3);
    this.shakeIntensity = Math.max(this.shakeIntensity, sp.id === 'quake_slam' ? 0.45 : 0.22);

    const halfArc = (sp.arcDeg * Math.PI) / 360;
    for (const f of this.fighters) {
      if (f.faction !== 'enemy' || f.hp <= 0 || f.isGrabbed) continue;
      const dx = f.x - p.x;
      const dz = f.z - p.z;
      const dist = Math.hypot(dx, dz);
      if (dist > sp.radius + f.radius) continue;
      const ang = Math.atan2(dx, dz);
      const diff = Math.abs(Math.atan2(Math.sin(ang - p.facing), Math.cos(ang - p.facing)));
      if (sp.arcDeg < 360 && diff > halfArc + 0.25) continue;

      const dmg = wep.damage * sp.damageMult * this.progression.passives.damageMult * this.progression.passives.specialMult;
      f.shoveImpactArmed = true;
      if (sp.stun > 0) f.stunTimer = Math.max(f.stunTimer, f.stunResist ? 0.3 : sp.stun);
      if (sp.bleed > 0) {
        f.bleedDps = Math.max(f.bleedDps, sp.bleed);
        f.bleedTimer = Math.max(f.bleedTimer, 3.2);
      }
      f.shielded = false;
      this.damageFighter(f, dmg, p.x, p.z, sp.shoveForce * this.progression.passives.shoveMult, sp.shortLabel.toUpperCase() + '!');
    }
    this.emitHudSnapshot();
  }

  private tryPlayerShieldBash(): void {
    if (this.player.bashCooldown > 0 || this.player.stunTimer > 0 || this.isLeaping(this.player)) return;
    if (!canUseShield(this.progression.equippedWeapon)) {
      this.tryWeaponSpecial();
      return;
    }
    const tier = this.progression.shieldBashTier;
    const maxCd = (tier >= 3 ? 2.7 : 3.6) * this.progression.passives.cooldownMult;
    this.player.bashCooldown = maxCd;
    this.player.blocking = false;
    this.tEmit('special');
    {
      const a = this.animOf(this.player);
      a.motionKind = 'special';
      a.motionTimer = 0;
      a.motionSpecialId = 'shield_bash';
    }

    const dxAim = this.aimWorld.x - this.player.x;
    const dzAim = this.aimWorld.z - this.player.z;
    if (Math.hypot(dxAim, dzAim) > 0.1) {
      this.player.facing = Math.atan2(dxAim, dzAim);
    }

    // Short aggressive bash step
    this.player.vx += Math.sin(this.player.facing) * 10.5;
    this.player.vz += Math.cos(this.player.facing) * 10.5;

    arenaAudio.playBash();
    const bashRange = tier >= 2 ? 4.1 : 3.4;
    const bashArcRad = ((tier >= 2 ? 165 : 130) * Math.PI) / 180 * 0.5;
    this.spawnSlashArcEffect(this.player.x, this.player.z, this.player.facing, bashRange, tier >= 2 ? 165 : 130, 0x60a5fa);

    if (tier >= 3) {
      this.spawnShockwave(
        this.player.x + Math.sin(this.player.facing) * 1.4,
        this.player.z + Math.cos(this.player.facing) * 1.4,
        4.6,
        0x38bdf8
      );
    }

    const bashDmg = 11 + tier * 4;
    const bashShove = (19 + tier * 4.5) * this.progression.passives.shoveMult;
    const stunDur = tier === 0 ? 0 : tier === 1 ? 1.6 : tier === 2 ? 2.4 : 2.8;

    let bashedAny = false;
    for (const target of this.fighters) {
      if (target.isPlayer || target.hp <= 0 || target.isGrabbed) continue;
      const tx = target.x - this.player.x;
      const tz = target.z - this.player.z;
      const dist = Math.hypot(tx, tz);
      if (dist > bashRange + target.radius) continue;

      const ang = Math.atan2(tx, tz);
      const diff = Math.abs(Math.atan2(Math.sin(ang - this.player.facing), Math.cos(ang - this.player.facing)));
      if (diff <= bashArcRad + 0.22) {
        bashedAny = true;
        target.windupTimer = 0;
        target.windupType = 'none';
        if (tier >= 2) target.shielded = false;
        if (stunDur > 0) {
          target.stunTimer = Math.max(target.stunTimer, stunDur);
        }
        this.damageFighter(
          target,
          bashDmg,
          this.player.x,
          this.player.z,
          bashShove,
          stunDur > 0 ? 'BASH STUN!' : 'BASH SHOVE!'
        );
      }
    }

    if (bashedAny) {
      this.shakeIntensity = Math.max(this.shakeIntensity, 0.25);
    }
  }

  /** SHIFT is weapon-dependent: a lateral combat roll or a piercing spear charge. */
  private tryPlayerDash(): void {
    const p = this.player;
    if (p.dashCharges <= 0 || p.dashActiveTimer > 0 || p.stunTimer > 0 || this.isLeaping(p)) return;
    const mobility = weaponMobility(this.progression.equippedWeapon);

    // Spend a charge AND start its recharge timer (previously the timer never started, so the
    // charge came back the very next frame and Shift had no real cooldown).
    const dashRecharge = dashRechargeSeconds(mobility, this.progression.dashTier) * this.progression.passives.cooldownMult;
    if (!spendDashCharge(p, dashRecharge)) return;
    this.tEmit('dash');
    p.blocking = false;
    p.dashHitIds.clear();
    p.invulnTimer = Math.max(p.invulnTimer, mobility === 'roll' ? 0.42 : 0.3);

    let mx = 0;
    let mz = 0;
    if (mobility === 'spear_charge') {
      // The spear charge is an attack: it always thrusts exactly toward the mouse cursor,
      // regardless of where the gladiator currently looks or which way WASD is held.
      mx = this.aimWorld.x - p.x;
      mz = this.aimWorld.z - p.z;
      if (Math.hypot(mx, mz) < 0.25) {
        // Cursor is on top of the player: fall back to the current facing.
        mx = Math.sin(p.facing);
        mz = Math.cos(p.facing);
      }
    } else {
      if (this.keys.has('KeyW') || this.keys.has('ArrowUp')) mz -= 1;
      if (this.keys.has('KeyS') || this.keys.has('ArrowDown')) mz += 1;
      if (this.keys.has('KeyA') || this.keys.has('ArrowLeft')) mx -= 1;
      if (this.keys.has('KeyD') || this.keys.has('ArrowRight')) mx += 1;
      if (mx === 0 && mz === 0 && this.touchDrives(p) && touchInput.moving) {
        mx = touchInput.move.x;
        mz = touchInput.move.z;
      }
      if (mx === 0 && mz === 0) {
        // No input = roll to the side of the current facing, never forward.
        mx = Math.cos(p.facing);
        mz = -Math.sin(p.facing);
        if (Math.random() < 0.5) { mx *= -1; mz *= -1; }
      }
    }
    const len = Math.hypot(mx, mz) || 1;
    mx /= len;
    mz /= len;
    p.facing = Math.atan2(mx, mz);
    p.vx = mx * (mobility === 'spear_charge' ? 29 : 17.5);
    p.vz = mz * (mobility === 'spear_charge' ? 29 : 17.5);

    p.dashActiveTimer = mobility === 'spear_charge' ? 0.3 : 0.4;
    {
      const a = this.animOf(p);
      a.motionKind = mobility === 'spear_charge' ? 'spear_charge' : 'roll';
      a.motionTimer = 0;
    }

    arenaAudio.playDash();
    this.fx.dustPuff(p.x, 0.25, p.z, 0xd6b27c, mobility === 'roll' ? 12 : 8, 1.1);
    if (mobility === 'spear_charge') {
      this.fx.beam(p.x, p.z, 2.4, 0x38bdf8, 0.3);
      this.pipeline?.punch(0.25);
    }
    this.emitHudSnapshot();
  }

  private tryPlayerAbility(slot: 'e' | 'r'): void {
    const abId: AbilityId | null = this.progression.abilitySlots[slot];
    if (!abId || this.player.stunTimer > 0 || this.isLeaping(this.player)) return;
    if (slot === 'e' && this.player.abilityECooldown > 0) return;
    if (slot === 'r' && this.player.abilityRCooldown > 0) return;

    const meta = ABILITY_META[abId];
    this.animOf(this.player).cast = { id: abId as AbilityIdForAnim, t: 0 };
    this.tEmit('ability', abId);
    const cd = meta.cooldown * this.progression.passives.cooldownMult;
    if (slot === 'e') this.player.abilityECooldown = cd;
    else this.player.abilityRCooldown = cd;

    const dxAim = this.aimWorld.x - this.player.x;
    const dzAim = this.aimWorld.z - this.player.z;
    const aimRaw = Math.hypot(dxAim, dzAim);
    // A cursor sitting on the gladiator must not snap him to facing 0.
    if (aimRaw > 0.1) this.player.facing = Math.atan2(dxAim, dzAim);

    if (abId === 'pilum_volley') {
      arenaAudio.playSwing(1.2);
      this.fx.spark(
        this.player.x + Math.sin(this.player.facing) * 1.1,
        1.2,
        this.player.z + Math.cos(this.player.facing) * 1.1,
        0x7dd3fc, 14, 0.9,
        Math.sin(this.player.facing), Math.cos(this.player.facing)
      );
      this.pipeline?.punch(0.22);
      const baseAngle = this.player.facing;
      [-0.18, 0, 0.18].forEach((offset) => {
        const ang = baseAngle + offset;
        const speed = 26;
        const proj: ProjectileState = {
          id: `proj_${this.entityIdCounter++}`,
          ownerFaction: 'player',
          kind: 'pilum',
          x: this.player.x + Math.sin(ang) * 1.1,
          y: 1.0,
          z: this.player.z + Math.cos(ang) * 1.1,
          vx: Math.sin(ang) * speed,
          vz: Math.cos(ang) * speed,
          radius: 0.45,
          damage: 28 * this.progression.passives.damageMult,
          shoveForce: 12 * this.progression.passives.shoveMult,
          life: 1.4,
          hitIds: new Set(),
          // "Piercing javelins" really pierce now: each skewers up to 3 foes, losing 20% per body.
          pierceLeft: 2,
        };
        this.projectiles.push(proj);
        const m = new THREE.Group();
        const shaft = new THREE.Mesh(
          new THREE.CylinderGeometry(0.05, 0.05, 1.8, 6),
          new THREE.MeshStandardMaterial({ color: 0x38bdf8, emissive: 0x0284c7, emissiveIntensity: 0.6 })
        );
        shaft.rotation.x = Math.PI / 2;
        m.add(shaft);
        const head = new THREE.Mesh(
          new THREE.ConeGeometry(0.12, 0.42, 8),
          new THREE.MeshStandardMaterial({ color: 0xe0f2fe, emissive: 0x38bdf8, emissiveIntensity: 1.1 })
        );
        head.rotation.x = Math.PI / 2;
        head.position.z = 1.0;
        m.add(head);
        m.position.set(proj.x, proj.y, proj.z);
        m.rotation.y = ang;
        this.projectileMeshes.set(proj.id, m);
        this.scene.add(m);
      });
    } else if (abId === 'whirlwind') {
      arenaAudio.playSwing(0.8);
      // Two intersecting crescents sell the 360° spin.
      this.spawnSlashArcEffect(this.player.x, this.player.z, this.player.facing, 4.4, 360, 0xfb923c);
      this.whirlFollowup = 0.3;
      this.whirlOwnerId = this.player.id;
      this.fx.beam(this.player.x, this.player.z, 3.2, 0xfb923c, 0.34);
      this.spawnShockwave(this.player.x, this.player.z, 4.5, 0xfb923c);
      for (const f of this.fighters) {
        if (f.faction !== 'enemy' || f.hp <= 0 || f.isGrabbed) continue;
        if (Math.hypot(f.x - this.player.x, f.z - this.player.z) <= 4.4 + f.radius) {
          this.damageFighter(
            f,
            30 * this.progression.passives.damageMult,
            this.player.x,
            this.player.z,
            14.5 * this.progression.passives.shoveMult,
            'WHIRL!'
          );
        }
      }
      this.shakeIntensity = Math.max(this.shakeIntensity, 0.25);
    } else if (abId === 'war_cry') {
      arenaAudio.playWarHorn();
      this.fx.beam(this.player.x, this.player.z, 6.0, 0xfacc15, 0.45);
      this.fx.spark(this.player.x, 1.5, this.player.z, 0xfde047, 26, 1.2);
      this.player.warCryTimer = 6.0;
      this.addRage(40);
      this.rallyConscripts(6, false);
      this.spawnShockwave(this.player.x, this.player.z, 6.2, 0xfacc15);
      this.spawnFloatingText(this.player.x, 2.4, this.player.z, 'FOR ROME! +40 RAGE', '#fde047', true);
      for (const f of this.fighters) {
        if (f.faction !== 'enemy' || f.hp <= 0 || f.isGrabbed) continue;
        if (Math.hypot(f.x - this.player.x, f.z - this.player.z) <= 6.2) {
          this.damageFighter(
            f,
            16 * this.progression.passives.damageMult,
            this.player.x,
            this.player.z,
            16 * this.progression.passives.shoveMult
          );
        }
      }
      this.addCrowdFavor(10);
      this.shakeIntensity = Math.max(this.shakeIntensity, 0.3);
    } else if (abId === 'seismic_leap') {
      arenaAudio.playDash();
      // Always a real jump: a cursor right on top of the player still launches a short hop
      // along the facing instead of wasting the cooldown on a zero-length leap.
      let ldx = dxAim;
      let ldz = dzAim;
      let lLen = aimRaw;
      if (lLen < 0.1) {
        ldx = Math.sin(this.player.facing);
        ldz = Math.cos(this.player.facing);
        lLen = 1;
      }
      const jumpDist = Math.max(3.2, Math.min(9.5, lLen));
      const tx = this.player.x + (ldx / lLen) * jumpDist;
      const tz = this.player.z + (ldz / lLen) * jumpDist;
      const clampR = Math.hypot(tx, tz);
      const scale = clampR > ARENA_RADIUS - 1.5 ? (ARENA_RADIUS - 1.5) / clampR : 1;
      this.leaps.set(this.player.id, {
        t: LEAP_AIR_TIME,
        sx: this.player.x,
        sz: this.player.z,
        ex: tx * scale,
        ez: tz * scale,
      });
      this.player.invulnTimer = Math.max(this.player.invulnTimer, LEAP_AIR_TIME + 0.06);
      // Take-off: dust burst and a ring where the gladiator pushed off.
      this.fx.dustPuff(this.player.x, 0.2, this.player.z, 0xd6b27c, 14, 1.4);
      this.spawnShockwave(this.player.x, this.player.z, 2.4, 0xa78bfa);
    } else if (abId === 'rally_conscripts') {
      arenaAudio.playWarHorn();
      this.fx.beam(this.player.x, this.player.z, 5.0, 0xc084fc, 0.4);
      this.spawnShockwave(this.player.x, this.player.z, 5.5, 0xc084fc);
      const rallied = this.rallyConscripts(8, true);
      if (rallied === 0) {
        this.summonDiscountTimer = 8;
        this.pushBanner('THE CROWD ROARS!', 'No allies to rally — summon costs halved for 8s. Draft someone!', 'cyan');
      } else {
        this.pushBanner(
          `${rallied} ${rallied === 1 ? 'ALLY' : 'ALLIES'} RALLIED!`,
          '+45% damage, +30% speed, healed 35%, stun immunity for 8s.',
          'cyan'
        );
      }
      this.addRage(10);
      this.addCrowdFavor(8);
    } else if (abId === 'testudo') {
      // Lock shields: heavy damage reduction + stun immunity, paid for with mobility.
      arenaAudio.playShieldBlock();
      this.player.testudoTimer = 3.5;
      this.player.stunTimer = 0;
      this.fx.beam(this.player.x, this.player.z, 2.4, 0x60a5fa, 0.45);
      this.spawnShockwave(this.player.x, this.player.z, 2.8, 0x60a5fa);
      this.fx.spark(this.player.x, 1.2, this.player.z, 0x93c5fd, 16, 0.9);
      this.spawnFloatingText(this.player.x, 2.4, this.player.z, 'TESTUDO!', '#93c5fd', true);
    } else if (abId === 'sand_blast') {
      // A wide cone of blinding sand: damage is token, the stun + slow is the point.
      arenaAudio.playSwing(0.7);
      const range = 6.0;
      const half = 0.9;
      const px = this.player.x;
      const pz = this.player.z;
      this.spawnSlashArcEffect(px, pz, this.player.facing, range, 103, 0xe0b36a);
      this.fx.dustPuff(px + Math.sin(this.player.facing) * 2.2, 0.8, pz + Math.cos(this.player.facing) * 2.2, 0xe8c890, 22, 2.4);
      let blinded = 0;
      for (const f of this.fighters) {
        if (f.faction !== 'enemy' || f.hp <= 0 || f.isGrabbed) continue;
        const ex = f.x - px;
        const ez = f.z - pz;
        const d = Math.hypot(ex, ez);
        if (d > range + f.radius) continue;
        let da = Math.atan2(ex, ez) - this.player.facing;
        da = Math.atan2(Math.sin(da), Math.cos(da));
        if (Math.abs(da) > half && d > f.radius + 0.8) continue;
        blinded++;
        this.damageFighter(f, 10 * this.progression.passives.damageMult, px, pz, 8 * this.progression.passives.shoveMult, 'BLINDED!');
        f.stunTimer = Math.max(f.stunTimer, f.stunResist ? 0.3 : 0.9);
        f.slowTimer = Math.max(f.slowTimer, 3.0);
      }
      if (blinded === 0) this.spawnFloatingText(px, 2.2, pz, 'NO TARGETS', '#e0b36a', false);
      this.shakeIntensity = Math.max(this.shakeIntensity, 0.12);
    } else if (abId === 'chain_hook') {
      // Retiarius chain: instant line cast, the first foe is yanked to the gladiator's feet.
      arenaAudio.playThrow();
      const reach = 12;
      const px = this.player.x;
      const pz = this.player.z;
      const dirX = Math.sin(this.player.facing);
      const dirZ = Math.cos(this.player.facing);
      let hook: FighterState | null = null;
      let bestAlong = Infinity;
      for (const f of this.fighters) {
        if (f.faction !== 'enemy' || f.hp <= 0 || f.isGrabbed) continue;
        const off = pointToSegmentDistance(f.x, f.z, px, pz, px + dirX * reach, pz + dirZ * reach);
        if (off > f.radius + 0.6) continue;
        const along = Math.hypot(f.x - px, f.z - pz);
        if (along < bestAlong) {
          bestAlong = along;
          hook = f;
        }
      }
      // The chain itself: a line of sparks to wherever it ended.
      const endLen = hook ? Math.min(reach, bestAlong) : reach;
      for (let i = 1; i <= 9; i++) {
        const k = (i / 9) * endLen;
        this.fx.spark(px + dirX * k, 1.1, pz + dirZ * k, 0xcbd5e1, 1, 0.35);
      }
      if (!hook) {
        // A miss must not cost the full cooldown.
        const missCd = cd * 0.35;
        if (slot === 'e') this.player.abilityECooldown = missCd;
        else this.player.abilityRCooldown = missCd;
        this.spawnFloatingText(px, 2.2, pz, 'MISSED', '#94a3b8', false);
      } else {
        const hx = hook.x;
        const hz = hook.z;
        if (!hook.isBoss) {
          const gap = this.player.radius + hook.radius + 0.5;
          hook.x = px + dirX * gap;
          hook.z = pz + dirZ * gap;
          hook.vx = 0;
          hook.vz = 0;
        }
        this.damageFighter(hook, 24 * this.progression.passives.damageMult, hx, hz, 3, 'HOOKED!');
        const stun = hook.isBoss ? 0.4 : hook.stunResist ? 0.3 : 0.9;
        hook.stunTimer = Math.max(hook.stunTimer, stun);
        this.fx.spark(hook.x, 1.2, hook.z, 0xe2e8f0, 12, 0.9);
        this.shakeIntensity = Math.max(this.shakeIntensity, 0.18);
        this.addCrowdFavor(4);
      }
    } else if (abId === 'bloodthirst') {
      arenaAudio.playBerserk();
      this.player.thirstTimer = 5.0;
      this.player.hp = Math.min(this.player.maxHp, this.player.hp + this.player.maxHp * 0.06);
      this.fx.beam(this.player.x, this.player.z, 2.6, 0xef4444, 0.4);
      this.fx.spark(this.player.x, 1.3, this.player.z, 0xfca5a5, 16, 1.0);
      this.spawnFloatingText(this.player.x, 2.4, this.player.z, 'THIRST!', '#fca5a5', true);
    } else if (abId === 'greek_fire') {
      // Lobbed flask: bursts at the cursor after a short fuse; burns foes, never the gladiators.
      arenaAudio.playThrow();
      const maxReach = 11;
      const reach = Math.min(maxReach, aimRaw > 0.1 ? aimRaw : 4);
      const fdx = aimRaw > 0.1 ? dxAim / aimRaw : Math.sin(this.player.facing);
      const fdz = aimRaw > 0.1 ? dzAim / aimRaw : Math.cos(this.player.facing);
      const tx = this.player.x + fdx * reach;
      const tz = this.player.z + fdz * reach;
      const lim = ARENA_RADIUS - 1.2;
      const rr = Math.hypot(tx, tz);
      const sc = rr > lim ? lim / rr : 1;
      this.spawnStrikeAt(tx * sc, tz * sc, {
        radius: 3.0,
        telegraph: 0.6,
        damage: 40 * this.progression.passives.damageMult,
        color: 0xa3e635,
        kind: 'meteor',
        friendly: true,
      });
    }

    this.emitHudSnapshot();
  }

  private spawnEnemy(
    archetype: EnemyArchetype,
    x: number,
    z: number,
    forceAffixes?: string[]
  ): void {
    const cfg = this.waveCfg;
    const scale = cfg.statScale;
    const affixes =
      forceAffixes ??
      (cfg.affixPool.length > 0 && Math.random() < cfg.eliteChance
        ? rollAffixes(cfg)
        : []);

    let name = 'Pit Fighter';
    let baseHp = 58;
    let baseDmg = 13;
    let speed = 5.4;
    let radius = 0.82;
    let mass = 1.0;
    let shielded = false;
    let modelScale = 1.0;
    let colorPrimary = 0x78350f;
    let colorPlume = 0xef4444;
    let xpValue = 26;
    let healValue = 14;

    if (archetype === 'skirmisher') {
      name = 'Agile Skirmisher';
      baseHp = 44;
      baseDmg = 11;
      speed = 6.9;
      radius = 0.74;
      mass = 0.85;
      modelScale = 0.94;
      colorPrimary = 0x334155;
      colorPlume = 0xf97316;
      xpValue = 28;
      healValue = 13;
    } else if (archetype === 'murmillo') {
      name = 'Armored Murmillo';
      baseHp = 94;
      baseDmg = 17;
      speed = 4.65;
      radius = 0.94;
      mass = 1.45;
      shielded = true;
      modelScale = 1.12;
      colorPrimary = 0x475569;
      colorPlume = 0xdc2626;
      xpValue = 40;
      healValue = 18;
    } else if (archetype === 'retiarius') {
      name = 'Retiarius Trident';
      baseHp = 64;
      baseDmg = 15;
      speed = 6.2;
      radius = 0.8;
      mass = 0.95;
      modelScale = 1.0;
      colorPrimary = 0x0f766e;
      colorPlume = 0x38bdf8;
      xpValue = 38;
      healValue = 16;
    } else if (archetype === 'sagittarius') {
      name = 'Sagittarius Archer';
      baseHp = 46;
      baseDmg = 12;
      speed = 6.1;
      radius = 0.76;
      mass = 0.88;
      modelScale = 0.97;
      colorPrimary = 0x166534;
      colorPlume = 0x86efac;
      xpValue = 34;
      healValue = 13;
    } else if (archetype === 'champion') {
      name = 'Imperial Champion';
      baseHp = 185;
      baseDmg = 25;
      speed = 5.1;
      radius = 1.14;
      mass = 1.95;
      shielded = true;
      modelScale = 1.32;
      colorPrimary = 0x7f1d1d;
      colorPlume = 0xfacc15;
      xpValue = 95;
      healValue = 28;
    }

    // Locations dress the rank-and-file in local colours (desert raiders, furred tribesmen…)
    const palette = this.locDef.enemyPalette;
    if (palette.length > 0 && (archetype === 'pit_fighter' || archetype === 'skirmisher')) {
      colorPrimary = palette[Math.floor(Math.random() * palette.length)];
    }
    // Elite affixes stack on top of the wave curve — late waves are genuinely different beasts.
    const has = (id: string) => affixes.includes(id);
    let maxHp = Math.round(baseHp * scale * (has('titan') ? 1.8 : 1));
    let damage = Math.round(baseDmg * (1 + (scale - 1) * 0.7) * (has('brutal') ? 1.4 : 1));
    let speedBoost = Math.min(1.75, 1 + (scale - 1) * 0.24) * (has('swift') ? 1.28 : 1);
    if (has('titan')) {
      modelScale *= 1.22;
      radius *= 1.18;
      mass *= 1.6;
      speedBoost *= 0.88;
    }
    if (has('aegis')) shielded = true;
    const attackSpeedMult = has('frenzied') ? 1.4 : 1;
    const greenChance = Math.min(0.2, 0.16 + this.wave * 0.002) * (has('frenzied') ? 1.5 : 1);

    const enemy: FighterState = {
      id: `enemy_${this.entityIdCounter++}`,
      isPlayer: false,
      faction: 'enemy',
      archetype,
      name,
      x,
      y: 0,
      z,
      vx: 0,
      vy: 0,
      vz: 0,
      radius,
      mass,
      facing: Math.atan2(this.player.x - x, this.player.z - z),
      hp: maxHp,
      maxHp,
      damage,
      moveSpeed: speed * speedBoost,
      shielded,
      attackCooldown: (0.7 + Math.random() * 0.6) / attackSpeedMult,
      windupTimer: 0,
      windupTotal: 0.55,
      windupType: 'none',
      pendingAttackRange: archetype === 'retiarius' ? 3.9 : 2.6,
      pendingAttackArc: 105,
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
      aiOrbitDir: Math.random() < 0.5 ? -1 : 1,
      aiStrafeTimer: has('swift') ? 0.5 + Math.random() * 0.6 : 1.0 + Math.random() * 1.5,
      aiDodgeCooldown: (1.5 + Math.random() * 1.5) / (has('swift') ? 1.7 : 1),
      aiAbilityCooldown: 2.8 + Math.random() * 2.5,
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
      affixes,
      isBoss: false,
      stunResist: has('unstoppable'),
      burning: has('burning'),
      denariiValue: Math.round((xpValue * 0.42 + affixes.length * 6) * (has('titan') ? 1.6 : 1)),
      lastDamagedBy: 'player',
      xpValue: Math.round(xpValue * (1 + affixes.length * 0.25)),
      healValue,
      colorPrimary,
      colorPlume: affixes.length > 0 ? AFFIXES[affixes[0]].colorHex : colorPlume,
      scale: modelScale,
    };
    enemy.greenChance = archetype === 'sagittarius' ? SAGITTARIUS_GREEN_CHANCE : greenChance;
    enemy.attackSpeedMult = attackSpeedMult;

    this.fighters.push(enemy);
    const rig = createFighterRig(enemy, 'gladius');
    this.fighterVisuals.set(enemy.id, rig);
    this.scene.add(rig.root);
    this.spawnBurstParticles(x, 0.5, z, affixes.length > 0 ? AFFIXES[affixes[0]].colorHex : 0xd6b27c, 8 + affixes.length * 3);
  }

  /** Boss waves: after the Colosseum every arena fields its own unique warlord. */
  private spawnBoss(): void {
    const identity = getBossForLocation(this.locDef.id);
    const stats = getBossStats(this.wave);
    const lang = getLang();
    // Repeat Colosseum bosses are told apart by a Roman numeral; every other arena has one named boss.
    const bossName = `${identity.name[lang]}${this.locDef.id === 'colosseum' ? ' ' + stats.name.split(' ').pop() : ''}`;
    stats.hp = Math.round(stats.hp * this.locDef.difficulty);
    stats.damage = Math.round(stats.damage * (1 + (this.locDef.difficulty - 1) * 0.6));
    const cfg = this.waveCfg;
    const affixes = rollAffixes({ ...cfg, affixCount: stats.affixCount });
    const ang = Math.random() * Math.PI * 2;
    const x = Math.cos(ang) * (ARENA_RADIUS - 3.2);
    const z = Math.sin(ang) * (ARENA_RADIUS - 3.2);

    const boss: FighterState = {
      id: `boss_${this.entityIdCounter++}`,
      isPlayer: false,
      faction: 'enemy',
      archetype: 'champion',
      name: bossName,
      bossKind: identity.kind,
      x,
      y: 0,
      z,
      vx: 0,
      vy: 0,
      vz: 0,
      radius: stats.radius,
      mass: stats.mass,
      facing: Math.atan2(this.player.x - x, this.player.z - z),
      hp: stats.hp,
      maxHp: stats.hp,
      damage: stats.damage,
      moveSpeed: stats.moveSpeed,
      shielded: affixes.includes('aegis'),
      attackCooldown: 1.1,
      windupTimer: 0,
      windupTotal: 0.7,
      windupType: 'none',
      pendingAttackRange: 3.6,
      pendingAttackArc: 130,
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
      aiDodgeCooldown: 3.0,
      aiAbilityCooldown: 3.5,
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
      affixes,
      isBoss: true,
      stunResist: true,
      burning: affixes.includes('burning'),
      denariiValue: stats.denarii,
      lastDamagedBy: 'player',
      xpValue: stats.xpValue,
      healValue: 45,
      colorPrimary: identity.colorPrimary,
      colorPlume: identity.colorPlume,
      scale: stats.scale + identity.scaleBonus,
      bossPatternIdx: 0,
      enraged: false,
      finisherArmed: false,
    };
    boss.greenChance = 0.2;
    boss.attackSpeedMult = affixes.includes('frenzied') ? 1.4 : 1.1;

    this.fighters.push(boss);
    this.bossId = boss.id;
    const rig = createFighterRig(boss, 'gladius');
    this.fighterVisuals.set(boss.id, rig);
    this.scene.add(rig.root);

    this.spawnShockwave(x, z, 7.5, 0xfacc15);
    this.spawnBurstParticles(x, 1.4, z, 0xfacc15, 26);
    this.shakeIntensity = Math.max(this.shakeIntensity, 0.55);
    arenaAudio.playWarHorn();
    arenaAudio.playBerserk();
    this.pushBanner(
      `${bossName.toUpperCase()} ENTERS THE ARENA`,
      `${identity.title[lang]} • ${affixes.map((a) => AFFIXES[a].name).join(' • ') || 'Unaffixed'} — the crowd demands blood!`,
      'crimson'
    );
  }

  private loop = (now: number): void => {
    if (this.disposed) return;
    this.animFrameId = requestAnimationFrame(this.loop);

    const rawDt = Math.min(0.05, (now - this.lastTimestamp) / 1000);
    this.lastTimestamp = now;

    // Cinematic slow-motion finisher: the whole simulation (and its particles)
    // eases into bullet-time, then ramps back. Real-time timers keep ticking.
    let simScale = 1;
    if (this.slowmoTimer > 0) {
      this.slowmoTimer = Math.max(0, this.slowmoTimer - rawDt);
      const k = this.slowmoTimer > 0.12 ? 1 : this.slowmoTimer / 0.12;
      simScale = 1 - 0.68 * k;
    }
    this.comboFlash = Math.max(0, this.comboFlash - rawDt * 2.4);
    const targetZoom = this.slowmoTimer > 0 ? 0.9 : 1;
    this.cineZoom += (targetZoom - this.cineZoom) * Math.min(1, rawDt * 9);

    if (this.phase === 'playing') {
      if (this.tutorial?.blocking) {
        // A tutorial popup is open: the world holds its breath until the player taps "Got it".
        this.syncFighterVisuals(0.0001);
        this.updateCamera(rawDt);
      } else if (this.hitstopTimer > 0) {
        this.hitstopTimer -= rawDt;
      } else {
        this.stepSimulation(rawDt * simScale);
      }
    } else if (this.phase === 'title') {
      // Gentle cinematic idle animation in Colosseum
      this.animateSpectators(rawDt);
      this.animateBraziers(now * 0.001);
      this.atmosphere?.update(now * 0.001, rawDt);
      const t = now * 0.00025;
      this.camera.position.set(Math.sin(t) * 8, 28, 16 + Math.cos(t) * 4);
      this.camera.lookAt(0, 0.8, 0);
    }

    // CRITICAL: pooled particles/ribbons/decals must age on every frame.
    // Without this they accumulate forever and blow the screen out with white light.
    // During a finisher they slow with the world so the beat reads as bullet-time.
    this.fx.update(this.phase === 'playing' ? rawDt * simScale : rawDt);
    if (this.pipeline) this.pipeline.render(rawDt);
    else this.renderer.render(this.scene, this.camera);
  };

  private stepSimulation(dt: number): void {
    this.applyTouchInput();
    this.refreshAimFromCursor();
    this.elapsedTime += dt;
    for (const a of this.anims.values()) {
      if (a.swingTimer >= 0) {
        a.swingTimer += dt;
        const sp = SWING_PROFILES[a.swingWeapon];
        if (sp && a.swingTimer > sp.duration) a.swingTimer = -1;
      }
      if (a.motionKind !== 'none') {
        a.motionTimer += dt;
        const life = a.motionKind === 'roll' ? ROLL_DURATION
          : a.motionKind === 'spear_charge' ? SPEAR_CHARGE_DURATION : SPECIAL_DURATION;
        if (a.motionTimer > life) a.motionKind = 'none';
      }
      if (a.cast) {
        a.cast.t += dt;
        if (a.cast.t > CAST_PROFILES[a.cast.id].duration) a.cast = null;
      }
    }
    if (this.whirlFollowup > 0) {
      this.whirlFollowup -= dt;
      const owner = this.fighters.find((o) => o.id === this.whirlOwnerId);
      if (this.whirlFollowup <= 0 && this.phase === 'playing' && owner && owner.hp > 0) {
        // Second half of the spin: the blade comes round again and bites for real.
        this.spawnSlashArcEffect(owner.x, owner.z, owner.facing + Math.PI / 2, 4.0, 300, 0xfacc15);
        this.fx.spark(owner.x, 1.1, owner.z, 0xfb923c, 12, 0.9);
        arenaAudio.playSwing(0.9);
        for (const f of this.fighters) {
          if (f.faction !== 'enemy' || f.hp <= 0 || f.isGrabbed) continue;
          if (Math.hypot(f.x - owner.x, f.z - owner.z) <= 4.0 + f.radius) {
            this.damageFighter(
              f,
              30 * 0.4 * this.progression.passives.damageMult,
              owner.x,
              owner.z,
              7 * this.progression.passives.shoveMult
            );
          }
        }
      }
    }

    if (this.streakTimer > 0) {
      this.streakTimer = Math.max(0, this.streakTimer - dt);
      if (this.streakTimer <= 0) this.killStreak = 0;
    }

    // Epic finisher tableau: the world freezes while the execution plays.
    if (this.updateFinisher(dt)) {
      // The world holds still, but the PERFORMANCE does not: models, sparks, shockwaves and the
      // crowd keep animating (before, the execution showed no hero animation or effects at all).
      this.updateEffects(dt);
      this.animateSpectators(dt);
      this.animateBraziers(this.elapsedTime);
      this.syncFighterVisuals(dt);
      this.updateCamera(dt);
      this.hudSyncTimer -= dt;
      if (this.hudSyncTimer <= 0) {
        this.hudSyncTimer = 0.065;
        this.emitHudSnapshot();
      }
      return;
    }
    this.updateFinisherArming();

    // Endless wave director (duels skip it entirely: two gladiators, no crowd of foes).
    if (this.tutorial) this.updateTutorial(dt);
    else if (this.netMode === 'duel') this.updateDuel(dt);
    else this.updateWaveDirector(dt);

    // Fallen bodies settle with real physics.
    this.updateRagdolls(dt);

    // Multiplayer: remote gladiator, respawns and authoritative snapshots.
    if (this.netMode !== 'solo') {
      this.applyGuestInput(dt);
      if (this.guestRespawnTimer > 0) {
        this.guestRespawnTimer -= dt;
        if (this.guestRespawnTimer <= 0) this.finishGuestRespawn();
      }
      this.sendSnapshot();
    }
    this.atmosphere?.update(this.elapsedTime, dt);
    if (!this.tutorial) this.updateLocationEvent(dt);

    // Banner decay
    if (this.bannerClearTimer > 0) {
      this.bannerClearTimer -= dt;
      if (this.bannerClearTimer <= 0) this.recentBanner = null;
    }

    // Enemy spawning (wave budget + density cap)
    const activeEnemyCount = this.fighters.filter((f) => f.faction === 'enemy' && f.hp > 0).length;
    this.spawnTimer -= dt;
    if (
      this.spawnTimer <= 0 &&
      this.waveBudgetLeft > 0 &&
      activeEnemyCount < this.waveCfg.maxAlive
    ) {
      this.spawnTimer = this.waveCfg.spawnInterval;
      this.waveBudgetLeft -= 1;
      this.spawnEnemyForCurrentTier();
    }

    // Update Player movement & timers
    this.updatePlayer(dt);

    // Update AI Enemies & Conscripts
    for (const f of this.fighters) {
      if (f.isPlayer || f.hp <= 0) continue;
      this.updateAiFighter(f, dt);
    }

    // Update Grabbed Target
    this.updateGrabbedTarget(dt);
    this.updateHoverDetection();

    // Physics integration, shoving collisions & wall/hazard slams
    this.stepPhysicsAndCollisions(dt);

    // Update Projectiles & Pickups
    this.updateProjectiles(dt);
    this.updatePickups(dt);

    // Update Particles & Shockwaves
    this.updateEffects(dt);
    this.animateSpectators(dt);
    this.animateBraziers(this.elapsedTime);

    // Sync 3D fighter rigs
    this.syncFighterVisuals(dt);

    // Smooth camera follow + zoom + shake
    this.updateCamera(dt);

    // Clean up dead fighters
    this.cleanupDeadFighters();
    this.checkContractCompletion();

    // Sync HUD ~15Hz
    this.hudSyncTimer -= dt;
    if (this.hudSyncTimer <= 0) {
      this.hudSyncTimer = 0.065;
      this.emitHudSnapshot();
    }
  }

  /** Wave-driven composition: elites arrive in packs on elite waves, swarms on horde waves. */
  private spawnEnemyForCurrentTier(): void {
    const cfg = this.waveCfg;
    const ang = Math.random() * Math.PI * 2;
    const r = ARENA_RADIUS - 2.2 - Math.random() * 1.4;
    const x = Math.cos(ang) * r;
    const z = Math.sin(ang) * r;

    const pool = cfg.composition;
    const arch = pool[Math.floor(Math.random() * pool.length)] || 'pit_fighter';
    this.spawnEnemy(arch, x, z);

    // Assault/horde waves spill in extra bodies around the same gate for real pressure.
    if (cfg.kind === 'assault' && Math.random() < 0.45 && this.waveBudgetLeft > 0) {
      this.waveBudgetLeft -= 1;
      const a2 = ang + (Math.random() - 0.5) * 0.7;
      this.spawnEnemy(pool[Math.floor(Math.random() * pool.length)] || arch, Math.cos(a2) * r, Math.sin(a2) * r);
    }
  }

  private startNextWave(): void {
    this.wave += 1;
    this.waveCfg = applyLocationToWave(getWaveConfig(this.wave), this.locDef);
    this.waveTimer = this.waveCfg.duration;
    this.waveBudgetLeft = this.waveCfg.budget;
    this.spawnTimer = Math.min(this.spawnTimer, 0.5);
    this.currentTier = Math.min(6, 1 + Math.floor((this.wave - 1) / 3));

    // Keep AI ability unlocks tied to the escalation the player actually faces.
    const tierDef = getThreatTierForTime(this.elapsedTime);
    if (tierDef.tier > this.currentTier) this.currentTier = Math.min(6, tierDef.tier);

    arenaAudio.playWarHorn();
    const affixes = getWaveAffixPool(this.wave);
    const newest = affixes.length > 0 ? AFFIXES[affixes[affixes.length - 1]] : null;
    this.pushBanner(
      `WAVE ${toRoman(this.wave)} — ${this.waveCfg.title.toUpperCase()}`,
      this.waveCfg.bossWave
        ? 'BOSS WAVE: a named warlord steps onto the sand.'
        : `${this.waveCfg.kind.toUpperCase()} • ${this.waveCfg.budget} enemies • ×${this.waveCfg.statScale.toFixed(2)} stats${
            newest ? ` • new affix: ${newest.name}` : ''
          }`,
      this.waveCfg.bossWave ? 'crimson' : 'gold'
    );

    if (this.waveCfg.bossWave) {
      this.spawnBoss();
    }
    // Small breather gift every wave so long runs stay playable but never free.
    if (this.wave > 1) {
      this.healPlayer(this.waveCfg.clearHeal, `WAVE ${this.wave} • +${this.waveCfg.clearHeal} HP`);
    }
    this.emitHudSnapshot();
  }

  private completeWave(): void {
    this.wavesCleared += 1;
    if (!this.locationConqueredThisRun && this.netMode !== 'duel' && this.wave >= this.locDef.goalWave) {
      this.locationConqueredThisRun = true;
      const res = recordLocationWave(loadMeta(), this.locDef.id, this.wave);
      saveMeta(res.save);
      this.meta = computeMetaStats(res.save);
      const lang = getLang();
      const name = this.locDef.name[lang].toUpperCase();
      if (res.newlyConquered) {
        arenaAudio.playLevelUp();
        this.addCrowdFavor(40);
        this.pushBanner(
          lang === 'ru' ? `${name} ЗАВОЁВАН!` : `${name} CONQUERED!`,
          lang === 'ru'
            ? `+${res.bounty} лавров${res.unlocked ? ` • открыта локация «${res.unlocked.name.ru}»` : ' • кампания пройдена!'} • бой продолжается`
            : `+${res.bounty} Laurels${res.unlocked ? ` • ${res.unlocked.name.en} unlocked` : ' • campaign complete!'} • the fight goes on`,
          'gold'
        );
        for (let g = 0; g < 4; g++) {
          const ga = (g / 4) * Math.PI * 2;
          this.spawnCrowdPickup(g % 2 ? 'coins' : 'laurel', Math.cos(ga) * 4, Math.sin(ga) * 4);
        }
        this.emitHudSnapshot();
        this.startNextWave();
        return;
      }
    }
    const paid = this.awardDenarii(this.waveCfg.clearDenarii);
    this.addCrowdFavor(12);
    this.addRage(20);
    this.progression.renown += 40 + this.wave * 6;
    arenaAudio.playCrowdCheer();
    arenaAudio.playChallengeComplete();
    this.pushBanner(
      `WAVE ${toRoman(this.wave)} SURVIVED`,
      `+${paid} Denarii • +${40 + this.wave * 6} Renown • the crowd throws gifts`,
      'emerald'
    );
    // Reward pouches rain onto the sand between waves.
    const gifts = this.waveCfg.bossWave ? 3 : 1 + (this.wave % 3 === 0 ? 1 : 0);
    for (let i = 0; i < gifts; i++) {
      const a = Math.random() * Math.PI * 2;
      const r = 3 + Math.random() * 9;
      const roll = Math.random();
      this.spawnCrowdPickup(
        roll < 0.4 ? 'heal' : roll < 0.72 ? 'coins' : roll < 0.9 ? 'laurel' : 'fury',
        Math.cos(a) * r,
        Math.sin(a) * r
      );
    }
    this.startNextWave();
  }

  private updateWaveDirector(dt: number): void {
    if (this.wave === 0) {
      this.startNextWave();
      return;
    }

    const alive = this.fighters.filter((f) => f.faction === 'enemy' && f.hp > 0).length;
    const bossAlive = this.bossId ? this.fighters.some((f) => f.id === this.bossId && f.hp > 0) : false;

    // The clock pauses while a warlord still stands: no free wave skips on boss waves.
    this.waveTimer = bossAlive ? Math.max(0, this.waveTimer) : this.waveTimer - dt;

    // Wave ends on the clock, or early when the sand is cleared (boss must fall first).
    const cleared = this.waveBudgetLeft <= 0 && alive === 0 && !bossAlive;
    if ((this.waveTimer <= 0 && !bossAlive) || cleared) {
      this.completeWave();
      return;
    }

    // Late-wave pressure: if the clock is nearly up, pour in the remaining budget faster.
    if (this.waveTimer < 6 && this.waveBudgetLeft > 0) {
      this.spawnTimer = Math.min(this.spawnTimer, this.waveCfg.spawnInterval * 0.5);
    }
  }

  private updatePlayer(dt: number): void {
    const p = this.player;
    this.cancelSwingRecoveryOnMove();
    p.attackCooldown = Math.max(0, p.attackCooldown - dt);
    p.bashCooldown = Math.max(0, p.bashCooldown - dt);
    p.abilityECooldown = Math.max(0, p.abilityECooldown - dt);
    p.abilityRCooldown = Math.max(0, p.abilityRCooldown - dt);
    p.invulnTimer = Math.max(0, p.invulnTimer - dt);
    p.stunTimer = Math.max(0, p.stunTimer - dt);
    p.slowTimer = Math.max(0, p.slowTimer - dt);
    p.hitFlashTimer = Math.max(0, p.hitFlashTimer - dt);
    p.counterGlowTimer = Math.max(0, p.counterGlowTimer - dt);
    p.warCryTimer = Math.max(0, p.warCryTimer - dt);
    p.testudoTimer = Math.max(0, (p.testudoTimer ?? 0) - dt);
    p.thirstTimer = Math.max(0, (p.thirstTimer ?? 0) - dt);
    // Testudo: locked shields cannot be stunned.
    if (p.testudoTimer > 0) p.stunTimer = 0;
    p.blockStartTimer = Math.max(0, p.blockStartTimer - dt);

    this.grabCooldown = Math.max(0, this.grabCooldown - dt);
    this.shoveCooldown = Math.max(0, this.shoveCooldown - dt);
    this.summonDiscountTimer = Math.max(0, this.summonDiscountTimer - dt);

    // Berserk: shield slung, blood pumping. Afterwards: exhaustion.
    if (p.berserkTimer > 0) {
      p.berserkTimer -= dt;
      p.blocking = false;
      p.slowTimer = 0;
      p.stunTimer = 0;
      if (Math.random() < 0.4) this.spawnBurstParticles(p.x, 0.6, p.z, 0xef4444, 1);
      if (p.berserkTimer <= 0) {
        p.berserkTimer = 0;
        p.exhaustTimer = 3.0;
        if (this.progression.passives.unendingWrath) this.rage = Math.min(RAGE_MAX, this.rage + 10);
        this.spawnFloatingText(p.x, 2.4, p.z, 'EXHAUSTED...', '#a8a29e');
        this.pushBanner('BERSERK FADES', 'Exhausted for 3s: slower, and rage builds half as fast.', 'gold');
      }
    } else if (p.exhaustTimer > 0) {
      p.exhaustTimer = Math.max(0, p.exhaustTimer - dt);
    }

    // Rage slowly cools down out of combat (a full bar is kept for the right moment).
    this.combatIdleTimer += dt;
    if (this.combatIdleTimer > 4 && this.rage > 0 && this.rage < RAGE_MAX) {
      this.rage = Math.max(0, this.rage - 4 * dt);
    }

    // Holding [G] past a tap lifts the nearest gladiator; otherwise the release will shove.
    if (this.grabKeyHeld && this.grabKeyPendingTimer > 0) {
      this.grabKeyPendingTimer -= dt;
      if (this.grabKeyPendingTimer <= 0) {
        this.grabKeyPendingTimer = 0;
        if (!this.startKeyGrabNearest()) this.tryPlayerShove();
      }
    }

    // Holding the right mouse keeps the Scutum raised between attacks (never while berserk).
    if (this.rmbDown && !p.blocking && !this.grabbedTarget && p.berserkTimer <= 0) {
      p.blocking = true;
    }

    // Recovery power-up: slow but relentless regeneration.
    if (this.meta.regenPerSec > 0 && p.hp > 0 && p.hp < p.maxHp) {
      p.hp = Math.min(p.maxHp, p.hp + this.meta.regenPerSec * dt);
    }

    // Dash charge recovery: one charge per recharge period, shown on the HUD as the dash cooldown.
    tickDashCharges(
      p,
      dt,
      this.progression.dashMaxCharges,
      dashRechargeSeconds(weaponMobility(this.progression.equippedWeapon), this.progression.dashTier) *
        this.progression.passives.cooldownMult
    );

    // Hold LMB continuous attack when in attack mode
    if (this.lmbDown && this.mouseMode === 'attack' && !this.grabbedTarget && p.attackCooldown <= 0) {
      this.tryPlayerAttack();
    }

    // Seismic Leap airborne trajectory
    const leap = this.leaps.get(p.id);
    if (leap) {
      leap.t -= dt;
      const progress = 1 - Math.max(0, leap.t) / LEAP_AIR_TIME;
      p.x = THREE.MathUtils.lerp(leap.sx, leap.ex, progress);
      p.z = THREE.MathUtils.lerp(leap.sz, leap.ez, progress);
      p.y = Math.sin(progress * Math.PI) * 4.5;
      p.vx = 0;
      p.vz = 0;
      // Dust trail under the flying gladiator.
      if (Math.random() < 0.5) this.fx.dustPuff(p.x, 0.15, p.z, 0xd6b27c, 1, 0.6);
      if (leap.t <= 0) {
        this.leaps.delete(p.id);
        p.y = 0;
        arenaAudio.playBash();
        this.spawnShockwave(p.x, p.z, 5.2, 0xa78bfa);
        this.spawnBurstParticles(p.x, 0.3, p.z, 0xd6b27c, 18);
        this.fx.dustPuff(p.x, 0.2, p.z, 0xd6b27c, 16, 2.0);
        this.shakeIntensity = Math.max(this.shakeIntensity, 0.4);
        for (const f of this.fighters) {
          if (f.faction !== 'enemy' || f.hp <= 0 || f.isGrabbed) continue;
          if (Math.hypot(f.x - p.x, f.z - p.z) <= 5.0 + f.radius) {
            f.stunTimer = Math.max(f.stunTimer, 1.4);
            this.damageFighter(
              f,
              42 * this.progression.passives.damageMult,
              p.x,
              p.z,
              18 * this.progression.passives.shoveMult,
              'SEISMIC SLAM!'
            );
          }
        }
      }
      return;
    }

    // Dash Charge collision handling!
    if (p.dashActiveTimer > 0) {
      p.dashActiveTimer -= dt;
      if (Math.random() < 0.7) {
        this.spawnBurstParticles(
          p.x,
          0.35,
          p.z,
          this.progression.dashTier >= 3 ? 0xf97316 : 0xeab308,
          2
        );
      }

      // Swept hit test: the body travels `v*dt` this frame and the spear tip reaches
      // further ahead, so fast charges (or low FPS) can never tunnel through a target.
      // Derived from the weapon (not the host-only animation state) so a partner's dash behaves too.
      const isSpearDash = weaponMobility(this.progression.equippedWeapon) === 'spear_charge';
      const reach = isSpearDash ? 1.5 : 0;
      const dirX = Math.sin(p.facing);
      const dirZ = Math.cos(p.facing);
      const segAx = p.x;
      const segAz = p.z;
      const segBx = p.x + p.vx * dt + dirX * reach;
      const segBz = p.z + p.vz * dt + dirZ * reach;

      for (const target of this.fighters) {
        if (target.isPlayer || target.hp <= 0 || target.isGrabbed || p.dashHitIds.has(target.id)) continue;
        const dist = pointToSegmentDistance(target.x, target.z, segAx, segAz, segBx, segBz);
        if (dist <= p.radius + target.radius + 0.65) {
          p.dashHitIds.add(target.id);
          // Push enemy aside (blended perpendicular + forward vector!)
          const forwardX = Math.sin(p.facing);
          const forwardZ = Math.cos(p.facing);
          const toTargetX = target.x - p.x;
          const toTargetZ = target.z - p.z;
          const sideSign = toTargetX * -forwardZ + toTargetZ * forwardX >= 0 ? 1 : -1;
          const pushX = forwardX * 0.65 + -forwardZ * sideSign * 0.75;
          const pushZ = forwardZ * 0.65 + forwardX * sideSign * 0.75;
          const pushLen = Math.hypot(pushX, pushZ) || 1;
          const pushForce =
            (16 + this.progression.dashTier * 5) * this.progression.passives.shoveMult;

          target.vx += (pushX / pushLen) * pushForce;
          target.vz += (pushZ / pushLen) * pushForce;
          target.lastShovedByPlayerTimer = 1.6;
          target.windupTimer = 0;
          target.windupType = 'none';

          if (this.progression.dashTier >= 2) {
            target.stunTimer = Math.max(target.stunTimer, 1.15);
          }
          if (this.progression.dashTier >= 3) {
            target.bleedDps = Math.max(target.bleedDps, 10);
            target.bleedTimer = Math.max(target.bleedTimer, 2.5);
          }

          if (!isSpearDash) {
            // A dodge, not an attack: graze enemies aside but deal no damage.
            target.vx += (pushX / pushLen) * 5;
            target.vz += (pushZ / pushLen) * 5;
            continue;
          }
          const isSpear = isSpearDash;
          const dashDmg = isSpear
            ? WEAPONS[this.progression.equippedWeapon].damage * (1.25 + this.progression.dashTier * 0.2) * this.progression.passives.damageMult
            : (16 + this.progression.dashTier * 11) * this.progression.passives.damageMult;
          this.damageFighter(target, dashDmg, p.x, p.z, isSpear ? 5 : 2, isSpear ? 'SPEAR CHARGE!' : 'DASH RAM!');
          if (isSpear) {
            target.stunTimer = Math.max(target.stunTimer, Math.min(1.2, 0.4 + this.progression.dashTier * 0.2));
            target.lastShovedByPlayerTimer = 1.6;
          }
          arenaAudio.playHit(true);
          this.shakeIntensity = Math.max(this.shakeIntensity, isSpear ? 0.3 : 0.22);
        }
      }
      return;
    }

    // Normal WASD movement
    let mx = 0;
    let mz = 0;
    if (this.keys.has('KeyW') || this.keys.has('ArrowUp')) mz -= 1;
    if (this.keys.has('KeyS') || this.keys.has('ArrowDown')) mz += 1;
    if (this.keys.has('KeyA') || this.keys.has('ArrowLeft')) mx -= 1;
    if (this.keys.has('KeyD') || this.keys.has('ArrowRight')) mx += 1;
    // Left stick: analog steering (a gentle push is a slow walk). Keys win if both are used.
    let analog = 1;
    if (mx === 0 && mz === 0 && this.touchDrives(p) && touchInput.moving) {
      mx = touchInput.move.x;
      mz = touchInput.move.z;
      analog = walkFactor(touchInput.move.magnitude);
    }

    const wep = WEAPONS[this.progression.equippedWeapon];
    const blockMult = p.blocking ? 0.56 : 1.0;
    const slowMult = p.slowTimer > 0 ? 0.52 : 1.0;
    const berserkMult = p.berserkTimer > 0 ? 1.15 : p.exhaustTimer > 0 ? 0.8 : 1.0;
    const speed =
      p.moveSpeed *
      (1 + wep.moveSpeedBonus) *
      this.progression.passives.moveSpeedMult *
      blockMult *
      slowMult *
      berserkMult *
      ((p.testudoTimer ?? 0) > 0 ? TESTUDO_MOVE_MULT : 1);

    if (mx !== 0 || mz !== 0) {
      const len = Math.hypot(mx, mz);
      const targetVx = (mx / len) * speed * analog;
      const targetVz = (mz / len) * speed * analog;
      p.vx = THREE.MathUtils.lerp(p.vx, targetVx, Math.min(1, dt * 14 * this.locDef.friction));
      p.vz = THREE.MathUtils.lerp(p.vz, targetVz, Math.min(1, dt * 14 * this.locDef.friction));
    } else {
      const idleDrag = this.locDef.friction < 1 ? 0.35 : 0.001;
      p.vx *= Math.pow(idleDrag, dt);
      p.vz *= Math.pow(idleDrag, dt);
    }

    // Smoothly face mouse cursor
    const dxAim = this.aimWorld.x - p.x;
    const dzAim = this.aimWorld.z - p.z;
    if (Math.hypot(dxAim, dzAim) > 0.1) {
      const targetAng = Math.atan2(dxAim, dzAim);
      const diff = Math.atan2(Math.sin(targetAng - p.facing), Math.cos(targetAng - p.facing));
      p.facing += diff * Math.min(1, dt * 18);
    }
  }

  private updateAiFighter(f: FighterState, dt: number): void {
    f.attackCooldown = Math.max(0, f.attackCooldown - dt);
    f.stunTimer = Math.max(0, f.stunTimer - dt);
    // Unstoppable elites shake off stuns almost instantly.
    if (f.stunResist && f.stunTimer > 0.3) f.stunTimer = 0.3;
    f.slowTimer = Math.max(0, f.slowTimer - dt);
    f.hitFlashTimer = Math.max(0, f.hitFlashTimer - dt);
    f.counterGlowTimer = Math.max(0, f.counterGlowTimer - dt);
    f.lastShovedByPlayerTimer = Math.max(0, f.lastShovedByPlayerTimer - dt);
    f.aiDodgeCooldown = Math.max(0, f.aiDodgeCooldown - dt);
    f.aiAbilityCooldown = Math.max(0, f.aiAbilityCooldown - dt);

    if (f.bleedTimer > 0) {
      f.bleedTimer -= dt;
      f.hp -= f.bleedDps * dt;
    }

    if (f.faction === 'conscript') {
      f.rallyTimer = Math.max(0, f.rallyTimer - dt);
      // Rallied or disciplined allies shrug off stuns.
      if (f.rallyTimer > 0 || this.progression.passives.conscriptDiscipline) f.stunTimer = 0;
    }

    if (f.tutorialRole === 'dummy') {
      // Training dummy: stands there and takes it. It never attacks; a shove just settles.
      f.windupTimer = 0;
      f.windupType = 'none';
      if (!f.isGrabbed && f.y <= 0.35) {
        f.vx *= Math.pow(0.04, dt);
        f.vz *= Math.pow(0.04, dt);
      }
      return;
    }

    if (f.isGrabbed || f.y > 0.35) return;

    if (f.stunTimer > 0) {
      f.windupTimer = 0;
      f.windupType = 'none';
      f.vx *= Math.pow(0.04, dt);
      f.vz *= Math.pow(0.04, dt);
      return;
    }

    // Target selection: enemies target player OR nearby conscripts; conscripts target enemies!
    let target: FighterState | null = null;
    if (f.faction === 'conscript') {
      let bestDist = Infinity;
      for (const other of this.fighters) {
        if (other.faction !== 'enemy' || other.hp <= 0 || other.isGrabbed) continue;
        const d = Math.hypot(other.x - f.x, other.z - f.z);
        if (d < bestDist) {
          bestDist = d;
          target = other;
        }
      }
      // If no enemies, orbit near arena edge/cheer
      if (!target) {
        f.vx *= Math.pow(this.locDef.friction < 1 ? 0.45 : 0.05, dt);
        f.vz *= Math.pow(this.locDef.friction < 1 ? 0.45 : 0.05, dt);
        return;
      }
    } else {
      // Hunt whichever gladiator is closest (co-op has two of them).
      const players = this.playerFighters();
      target = players[0] ?? this.player;
      let bestDist = Infinity;
      for (const pl of players) {
        const d = Math.hypot(pl.x - f.x, pl.z - f.z);
        if (d < bestDist) {
          bestDist = d;
          target = pl;
        }
      }
      if (!isFinite(bestDist)) bestDist = Math.hypot(this.player.x - f.x, this.player.z - f.z);
      // Opportunistically strike adjacent conscripts; loud-mouthed Senators actively draw aggro.
      for (const other of this.fighters) {
        if (other.faction !== 'conscript' || other.hp <= 0 || other.isGrabbed) continue;
        const d = Math.hypot(other.x - f.x, other.z - f.z);
        const threshold = other.taunt && d < 9 ? bestDist * 1.25 : bestDist * 0.65;
        if (d < threshold) {
          bestDist = d;
          target = other;
        }
      }
    }

    const dx = target.x - f.x;
    const dz = target.z - f.z;
    const dist = Math.hypot(dx, dz) || 0.001;
    const nx = dx / dist;
    const nz = dz / dist;

    // Handle active windup attack telegraph
    if (f.windupTimer > 0) {
      f.windupTimer -= dt;
      if (f.windupType !== 'rush') {
        // Track target slowly at start of windup, lock near end
        if (f.windupTimer > f.windupTotal * 0.35) {
          f.facing = Math.atan2(dx, dz);
        }
        f.vx *= Math.pow(0.02, dt);
        f.vz *= Math.pow(0.02, dt);
      }

      if (f.windupTimer <= 0) {
        this.executeAiWindupAttack(f, target);
      }
      return;
    }

    // Smoothly face target
    const targetAng = Math.atan2(dx, dz);
    const angDiff = Math.atan2(Math.sin(targetAng - f.facing), Math.cos(targetAng - f.facing));
    f.facing += angDiff * Math.min(1, dt * 10);

    // Agile flanking & strafe flipping
    f.aiStrafeTimer -= dt;
    if (f.aiStrafeTimer <= 0) {
      f.aiStrafeTimer = 0.9 + Math.random() * 1.4;
      if (Math.random() < 0.45) f.aiOrbitDir *= -1;
    }

    // Agile Sidestep / Dodge when Tier >= 2 and player attacks nearby!
    if (
      f.faction === 'enemy' &&
      this.currentTier >= 2 &&
      f.aiDodgeCooldown <= 0 &&
      dist < 4.5 &&
      this.player.attackCooldown > 0.15
    ) {
      f.aiDodgeCooldown = f.archetype === 'skirmisher' ? 2.4 : 4.2;
      const sideX = -nz * f.aiOrbitDir;
      const sideZ = nx * f.aiOrbitDir;
      f.vx = sideX * 13.5 - nx * 3.5;
      f.vz = sideZ * 13.5 - nz * 3.5;
      f.vy = 2.6;
      this.spawnBurstParticles(f.x, 0.25, f.z, 0xd6b27c, 5);
      return;
    }

    // Unique bosses run their own pattern first; everyone else uses tier specials.
    if (f.isBoss && this.updateBossBehavior(f, dt, target, dist)) return;

    // Special enemy abilities unlocked as time passes!
    if (f.faction === 'enemy' && f.aiAbilityCooldown <= 0 && f.attackCooldown <= 0) {
      // Tier 3+: Murmillo Bull Rush
      if (this.currentTier >= 3 && f.archetype === 'murmillo' && dist > 3.5 && dist < 9.5) {
        f.aiAbilityCooldown = 6.5;
        f.windupType = 'rush';
        f.windupTotal = 0.72;
        f.windupTimer = 0.72;
        f.pendingDashTargetX = nx;
        f.pendingDashTargetZ = nz;
        f.facing = Math.atan2(dx, dz);
        return;
      }
      // Tier 4+: Retiarius Net Toss
      if (this.currentTier >= 4 && f.archetype === 'retiarius' && dist > 4.2 && dist < 11.5) {
        f.aiAbilityCooldown = 7.0;
        f.windupType = 'net';
        f.windupTotal = 0.55;
        f.windupTimer = 0.55;
        f.facing = Math.atan2(dx, dz);
        return;
      }
      // Tier 4+: Pit/Skirmisher Whirlwind
      if (
        this.currentTier >= 4 &&
        (f.archetype === 'pit_fighter' || f.archetype === 'skirmisher') &&
        dist < 3.6
      ) {
        f.aiAbilityCooldown = 7.5;
        f.windupType = 'whirlwind';
        f.windupTotal = 0.65;
        f.windupTimer = 0.65;
        f.pendingAttackRange = 3.6;
        return;
      }
      // Tier 5+: Champion Ground Slam
      if (this.currentTier >= 5 && f.archetype === 'champion' && dist < 5.0) {
        f.aiAbilityCooldown = 6.2;
        f.windupType = 'slam';
        f.windupTotal = 0.85;
        f.windupTimer = 0.85;
        f.pendingAttackRange = 4.9;
        return;
      }
    }

    // Decide approach vs agile orbiting vs initiating attack
    const isArcher = f.archetype === 'sagittarius';
    const desiredRange = isArcher ? 9.5 : f.archetype === 'retiarius' ? 3.2 : 2.15 * f.scale;
    const slowMult = f.slowTimer > 0 ? 0.55 : 1.0;
    const rallyMult = f.rallyTimer > 0 ? 1.3 : 1.0;
    const spd = f.moveSpeed * slowMult * rallyMult;

    if (dist > desiredRange + 0.55) {
      // Approach + subtle diagonal weave so enemies flank rather than conga-lining
      const perpX = -nz * f.aiOrbitDir;
      const perpZ = nx * f.aiOrbitDir;
      const weave = dist < 7.0 ? 0.52 : 0.22;
      const mvx = nx + perpX * weave;
      const mvz = nz + perpZ * weave;
      const mlen = Math.hypot(mvx, mvz) || 1;
      f.vx = THREE.MathUtils.lerp(f.vx, (mvx / mlen) * spd, Math.min(1, dt * 8 * this.locDef.friction));
      f.vz = THREE.MathUtils.lerp(f.vz, (mvz / mlen) * spd, Math.min(1, dt * 8 * this.locDef.friction));
    } else {
      // Orbit smoothly in melee pocket
      const perpX = -nz * f.aiOrbitDir;
      const perpZ = nx * f.aiOrbitDir;
      const radialPush = dist < desiredRange * (isArcher ? 0.95 : 0.72) ? (isArcher ? -1.25 : -0.4) : 0.15;
      const mvx = perpX * 0.9 + nx * radialPush;
      const mvz = perpZ * 0.9 + nz * radialPush;
      const mlen = Math.hypot(mvx, mvz) || 1;
      f.vx = THREE.MathUtils.lerp(f.vx, (mvx / mlen) * spd * 0.85, Math.min(1, dt * 8 * this.locDef.friction));
      f.vz = THREE.MathUtils.lerp(f.vz, (mvz / mlen) * spd * 0.85, Math.min(1, dt * 8 * this.locDef.friction));

      // Initiate Strike!
      if (f.attackCooldown <= 0) {
        if (isArcher) {
          // Sagittarii never melee. Each attack is either a quick SINGLE shot (rarely green) or a
          // slow-charging MULTISHOT fan that always carries at least one green arrow.
          const plan = planArcherAttack(this.wave);
          f.windupType = 'volley';
          f.windupTotal = plan.windup;
          f.windupTimer = plan.windup;
          f.pendingAttackRange = 14;
          f.volleyGreen = plan.green;
          f.volleyMode = plan.mode;
          f.facing = Math.atan2(dx, dz);
          return;
        }
        // Aggressive AI hunts exposed backs: ambushes wind up far faster.
        const strikeFromBehind =
          target.isPlayer && isBackstab(f.x, f.z, target.x, target.z, target.facing);
        // 18% chance (within 15-20% requirement!) of a GREEN counterable strike when attacking player!
        const isGreen = target.isPlayer && Math.random() < (f.greenChance ?? 0.18);
        f.windupType = isGreen ? 'green' : 'normal';
        // GREEN attacks get a long, readable telegraph so a shield block is fair.
        f.windupTotal = isGreen
          ? GREEN_WINDUP_SECONDS
          : strikeFromBehind ? 0.34 : 0.46;
        f.windupTimer = f.windupTotal;
        f.pendingAttackRange = f.archetype === 'retiarius' ? 3.9 : 2.65 * f.scale;
        f.pendingAttackArc = isGreen ? 120 : 105;
        if (strikeFromBehind) {
          f.facing = Math.atan2(dx, dz);
          f.attackCooldown = Math.max(f.attackCooldown, 0.12);
        }
        if (isGreen) {
          arenaAudio.playGreenTelegraph();
        }
      }
    }
  }

  /** Visual for any projectile: shafts, glowing arrowheads, green halo. */
  private createProjectileVisual(pr: ProjectileState): THREE.Group {
    const m = new THREE.Group();
    const green = Boolean(pr.isGreen);
    const color = green ? 0x22ff66 : pr.kind === 'net' ? 0x38bdf8 : pr.kind === 'arrow' ? 0xfbbf24 : 0x7dd3fc;
    const emissive = green ? 0x0c7a2c : pr.ownerFaction === 'enemy' ? 0x7f1d1d : 0x075985;

    if (pr.kind === 'net') {
      const ring = new THREE.Mesh(
        new THREE.TorusGeometry(0.55, 0.08, 6, 14),
        new THREE.MeshStandardMaterial({ color, emissive, emissiveIntensity: 0.5, metalness: 0.6 })
      );
      ring.rotation.x = Math.PI / 2;
      m.add(ring);
    } else {
      const shaft = new THREE.Mesh(
        new THREE.CylinderGeometry(pr.kind === 'arrow' ? 0.022 : 0.045, pr.kind === 'arrow' ? 0.022 : 0.045, pr.kind === 'arrow' ? 1.15 : 1.8, 7),
        new THREE.MeshStandardMaterial({ color: 0x6b4423, roughness: 0.8 })
      );
      shaft.rotation.x = Math.PI / 2;
      m.add(shaft);
      const head = new THREE.Mesh(
        new THREE.ConeGeometry(pr.kind === 'arrow' ? 0.07 : 0.1, 0.26, 7),
        new THREE.MeshStandardMaterial({ color, emissive, emissiveIntensity: green ? 1.1 : 0.6, metalness: 0.8 })
      );
      head.rotation.x = Math.PI / 2;
      head.position.z = pr.kind === 'arrow' ? 0.68 : 0.95;
      m.add(head);
      // Fletching
      for (let i = 0; i < 3; i++) {
        const f = new THREE.Mesh(
          new THREE.BoxGeometry(0.02, 0.13, 0.2),
          new THREE.MeshStandardMaterial({ color: green ? 0x86efac : 0xf8fafc, side: THREE.DoubleSide })
        );
        f.position.z = -0.52;
        f.rotation.z = (i / 3) * Math.PI * 2;
        m.add(f);
      }
      if (green) {
        const halo = new THREE.Mesh(
          new THREE.TorusGeometry(0.22, 0.045, 6, 16),
          new THREE.MeshBasicMaterial({ color: 0x22ff66, transparent: true, opacity: 0.85 })
        );
        halo.rotation.x = Math.PI / 2;
        halo.position.z = 0.4;
        m.add(halo);
      }
    }
    const speed = Math.hypot(pr.vx, pr.vz) || 1;
    m.position.set(pr.x, pr.y, pr.z);
    m.rotation.y = Math.atan2(pr.vx / speed, pr.vz / speed);
    this.scene.add(m);
    this.projectileMeshes.set(pr.id, m);
    return m;
  }

  /** Spawns one arrow (used by volleys and by reflected ricochets). */
  private spawnArrow(
    ownerFaction: 'player' | 'enemy',
    x: number, z: number,
    vx: number, vz: number,
    opts: { isGreen?: boolean; damage: number; life?: number; reflected?: boolean; ricochetLeft?: number }
  ): ProjectileState {
    const pr: ProjectileState = {
      id: `proj_${this.entityIdCounter++}`,
      ownerFaction,
      kind: 'arrow',
      x, y: 1.05, z,
      vx, vz,
      radius: 0.4,
      damage: opts.damage,
      shoveForce: ownerFaction === 'player' ? 10 : 6,
      life: opts.life ?? 2.2,
      hitIds: new Set(),
      isGreen: Boolean(opts.isGreen),
      reflected: Boolean(opts.reflected),
      ricochetLeft: opts.ricochetLeft ?? 0,
    };
    this.projectiles.push(pr);
    this.createProjectileVisual(pr);
    return pr;
  }

  /**
   * Sagittarius attack. Two modes (see ranged.ts): a quick single arrow that is only rarely
   * GREEN, or a slow-charging multishot fan that ALWAYS contains at least one GREEN arrow.
   * Green arrows are the parryable ones; the bow itself flashes green/red during the charge.
   */
  private fireSagittariusVolley(f: FighterState, target: FighterState): void {
    const green = f.volleyGreen && f.volleyGreen.length > 0 ? f.volleyGreen : planArcherAttack(this.wave).green;
    const count = green.length;
    const mode = f.volleyMode ?? (count > 1 ? 'multi' : 'single');
    const plan = { green };
    f.volleyGreen = undefined;
    f.volleyMode = undefined;
    // The recovery depends on the mode: a multishot leaves the archer exposed for longer.
    f.attackCooldown = archerRecovery(mode) / (f.attackSpeedMult ?? 1);
    const base = Math.atan2(target.x - f.x, target.z - f.z);
    const angles = volleyAngles(base, count, mode === 'multi' ? 0.2 : 0);
    const speed = 18 + Math.min(6, this.wave * 0.25);
    arenaAudio.playSwing(1.35);

    angles.forEach((ang, i) => {
      const isGreen = plan.green[i];
      this.spawnArrow(
        'enemy',
        f.x + Math.sin(ang) * 0.9,
        f.z + Math.cos(ang) * 0.9,
        Math.sin(ang) * speed,
        Math.cos(ang) * speed,
        { isGreen, damage: f.damage * 0.85 }
      );
    });

    if (plan.green.includes(true)) {
      arenaAudio.playGreenTelegraph();
      this.spawnFloatingText(f.x, 2.3, f.z, mode === 'multi' ? 'GREEN VOLLEY!' : 'GREEN ARROW!', '#22ff66', true);
      this.spawnShockwave(f.x, f.z, 2.2, 0x22ff66);
    }
    this.fx?.dustPuff(f.x, 0.4, f.z, 0xa3e635, 4, 0.6);
  }

  /**
   * A reflected GREEN arrow splits into homing ricochets aimed at the nearest
   * enemies — the signature reward for reading and blocking the green telegraph.
   */
  private reflectGreenArrow(pr: ProjectileState, victim: FighterState): void {
    const targets = pickRicochetTargets(
      pr.x, pr.z,
      this.fighters.map((f) => ({
        id: f.id, x: f.x, z: f.z, faction: f.faction, hp: f.hp, isPlayer: f.isPlayer,
      })),
      null, 3
    );
    arenaAudio.playGreenCounter();
    this.pipeline?.punch(0.45);
    this.addRage(16);
    this.healPlayer(6);
    this.addCrowdFavor(6);
    this.spawnShockwave(victim.x, victim.z, 3.4, 0x22ff66);
    this.fx?.spark(pr.x, pr.y, pr.z, 0x22ff66, 24, 1.3);
    this.spawnFloatingText(victim.x, 2.4, victim.z, 'ARROW REFLECTED!', '#4ade80', true);

    if (!targets.length) return;
    const speed = 24;
    for (const t of targets) {
      const dx = t.x - pr.x;
      const dz = t.z - pr.z;
      const len = Math.hypot(dx, dz) || 1;
      this.spawnArrow('player', pr.x, pr.z, (dx / len) * speed, (dz / len) * speed, {
        isGreen: true,
        damage: Math.max(30, pr.damage * 3.2),
        reflected: true,
        ricochetLeft: 2,
        life: 1.8,
      });
    }
  }

  /* ---------------- Unique boss behavior & epic finishers ---------------- */

  private bossDefOf(f: FighterState) {
    return BOSSES[f.bossKind ?? 'warlord'] ?? BOSSES.warlord;
  }

  /** Bosses cycle their own pattern, enrage, and summon location-flavoured adds. */
  private updateBossBehavior(f: FighterState, _dt: number, target: FighterState, dist: number): boolean {
    if (!f.isBoss || f.hp <= 0) return false;
    const def = this.bossDefOf(f);

    if (!f.enraged && f.hp / f.maxHp <= def.behavior.enrageAt) {
      f.enraged = true;
      f.attackSpeedMult = (f.attackSpeedMult ?? 1) * def.behavior.enrageMult;
      f.counterGlowTimer = 0.8;
      arenaAudio.playBerserk();
      this.spawnShockwave(f.x, f.z, 5, 0xef4444);
      this.pushBanner(`${f.name.toUpperCase()} ENRAGED`, def.title[getLang()], 'crimson');
    }

    if (f.aiAbilityCooldown > 0 || f.attackCooldown > 0) return false;
    const next = def.behavior.pattern[(f.bossPatternIdx ?? 0) % def.behavior.pattern.length];
    f.bossPatternIdx = (f.bossPatternIdx ?? 0) + 1;
    const cd = Math.max(2.6, def.behavior.specialCooldown - this.wave * 0.06);

    if (next === 'summon') {
      f.aiAbilityCooldown = cd;
      arenaAudio.playWarHorn();
      for (let i = 0; i < def.behavior.summonCount; i++) {
        const a = Math.random() * Math.PI * 2;
        this.spawnEnemy(
          def.behavior.summonArchetype,
          f.x + Math.cos(a) * 3.4,
          f.z + Math.sin(a) * 3.4
        );
      }
      this.spawnFloatingText(f.x, 2.6, f.z, 'MINIONS!', '#fbbf24', true);
      return true;
    }
    if (next === 'pilums' || next === 'sand_burst' || next === 'lightning' || next === 'ice_spikes' || next === 'meteors') {
      // Signature attacks: a readable casting pose (weapon glows red — none of them is parryable),
      // then the effect lands at the moment the windup ends.
      const castTime = BOSS_CAST_SECONDS[next];
      f.aiAbilityCooldown = cd;
      f.windupType = 'cast';
      f.windupTotal = castTime;
      f.windupTimer = castTime;
      f.pendingBossSpecial = next;
      f.facing = Math.atan2(target.x - f.x, target.z - f.z);
      return true;
    }
    if (next === 'rush' && dist > 3.2 && dist < 12) {
      f.aiAbilityCooldown = cd;
      f.windupType = 'rush';
      f.windupTotal = 0.72;
      f.windupTimer = 0.72;
      f.pendingDashTargetX = (target.x - f.x) / dist;
      f.pendingDashTargetZ = (target.z - f.z) / dist;
      f.facing = Math.atan2(target.x - f.x, target.z - f.z);
      return true;
    }
    if (next === 'whirlwind' && dist < 4.2) {
      f.aiAbilityCooldown = cd;
      f.windupType = 'whirlwind';
      f.windupTotal = 0.7;
      f.windupTimer = 0.7;
      f.pendingAttackRange = 4.2;
      return true;
    }
    if (next === 'slam' && dist < 5.4) {
      f.aiAbilityCooldown = cd;
      f.windupType = 'slam';
      f.windupTotal = 0.85;
      f.windupTimer = 0.85;
      f.pendingAttackRange = 5.2;
      return true;
    }
    return false;
  }

  /**
   * What the on-screen Finish button should do: absent until the boss is weak enough, shown just
   * BEFORE the finisher is in reach, lit up once it is. (null = hide the button.)
   */
  private finisherHud(): { inRange: boolean } | null {
    if (this.finisher) return null;
    const boss = this.bossId ? this.fighters.find((f) => f.id === this.bossId && f.hp > 0 && f.finisherArmed) : null;
    const actor = this.playerFighters().find((p) => p.hp > 0) ?? (this.player.hp > 0 ? this.player : null);
    if (!boss || !actor) {
      this.finisherPromptShown = false;
      return null;
    }
    const prompt = finisherPrompt(true, Math.hypot(actor.x - boss.x, actor.z - boss.z), this.finisherPromptShown);
    this.finisherPromptShown = prompt.show;
    return prompt.show ? { inRange: prompt.inRange } : null;
  }

  /** Arm the finisher prompt once the boss is on its last legs. */
  private updateFinisherArming(): void {
    if (this.finisher) return;
    const boss = this.bossId ? this.fighters.find((f) => f.id === this.bossId && f.hp > 0) : null;
    if (!boss || boss.finisherArmed) return;
    if (boss.hp / boss.maxHp > FINISHER_THRESHOLD) return;
    boss.finisherArmed = true;
    boss.windupTimer = 0;
    boss.windupType = 'none';
    arenaAudio.playGreenTelegraph();
    this.triggerSlowmo(0.35);
    this.pushBanner(
      getLang() === 'ru' ? 'ДОБЕЙ!' : 'FINISH HIM!',
      getLang() === 'ru' ? `Подойди к ${boss.name}` : `Get close to ${boss.name}`,
      'gold'
    );
  }

  /** X key: begin the cinematic execution if an armed boss is in reach. */
  private tryFinisher(): void {
    if (this.phase !== 'playing' || this.finisher) return;
    const actor =
      this.playerFighters().find((p) => p.hp > 0) ?? (this.player.hp > 0 ? this.player : null);
    const boss = this.bossId
      ? this.fighters.find((f) => f.id === this.bossId && f.hp > 0 && f.finisherArmed)
      : null;
    if (!actor || !boss) return;
    if (Math.hypot(actor.x - boss.x, actor.z - boss.z) > FINISHER_RANGE) {
      this.spawnFloatingText(actor.x, 2.2, actor.z, getLang() === 'ru' ? 'БЛИЖЕ!' : 'CLOSER!', '#fbbf24');
      return;
    }
    const def = this.bossDefOf(boss);
    this.finisher = { bossId: boss.id, kind: def.kind, t: 0, fired: [], px: actor.x, pz: actor.z };
    {
      const a = this.animOf(actor);
      a.swingTimer = -1;
      a.cast = null;
      a.motionKind = 'none';
      this.finisherPromptShown = false;
    }
    boss.windupTimer = 0;
    boss.windupType = 'none';
    boss.stunTimer = 99;
    actor.invulnTimer = Math.max(actor.invulnTimer, def.finisher.duration + 0.4);
    this.triggerSlowmo(def.finisher.duration + 0.3);
    this.hitstopTimer = Math.max(this.hitstopTimer, 0.12);
    this.camTarget.x = boss.x;
    this.camTarget.z = boss.z;
    this.camZoom = Math.max(0.75, this.camZoom - 0.18);
    arenaAudio.playBerserk();
    const lang = getLang();
    this.pushBanner(def.finisher.name[lang].toUpperCase(), `${boss.name} — ${def.title[lang]}`, 'crimson');
  }

  /** Runs the finisher tableau; returns true while the world stays frozen. */
  private updateFinisher(dt: number): boolean {
    const fin = this.finisher;
    if (!fin) return false;
    const boss = this.fighters.find((f) => f.id === fin.bossId);
    const actor = this.playerFighters().find((p) => p.hp > 0) ?? (this.player.hp > 0 ? this.player : null);
    const def = BOSSES[fin.kind];
    if (!boss || boss.hp <= 0 || !actor || actor.hp <= 0) {
      this.finisher = null;
      for (const a of this.anims.values()) a.finisher = null;
      return false;
    }
    fin.t += dt;
    const pose = sampleFinisher(def, fin.t, fin.fired);
    fin.fired.push(...pose.dueBeats);

    // Tableau: actor rushes to point blank, boss trembles.
    const ang = Math.atan2(actor.x - boss.x, actor.z - boss.z);
    const startDist = Math.max(1.4, Math.hypot(fin.px - boss.x, fin.pz - boss.z));
    const dist = 1.6 + pose.playerDist * startDist;
    actor.x = boss.x + Math.sin(ang) * dist;
    actor.z = boss.z + Math.cos(ang) * dist;
    actor.y = pose.playerHeight;
    actor.vx = 0;
    actor.vz = 0;
    actor.facing = Math.atan2(boss.x - actor.x, boss.z - actor.z);
    boss.x += (Math.random() - 0.5) * pose.bossShake * 0.3;
    boss.z += (Math.random() - 0.5) * pose.bossShake * 0.3;
    // The hero's performance: a whole-body pose timeline (wind-up → blow for every beat) plus a
    // weapon swing restarted on each beat. The sim loop that normally advances these is frozen.
    const finAnim = this.animOf(actor);
    finAnim.swingWeapon = this.progression.equippedWeapon;
    if (finAnim.swingTimer >= 0) finAnim.swingTimer += dt;
    finAnim.finisher = {
      t: fin.t,
      duration: def.finisher.duration,
      beats: def.finisher.beats.map((b) => ({ t: b.t, kind: b.kind })),
    };

    for (const bi of pose.dueBeats) {
      finAnim.swingTimer = 0; // a fresh weapon swing on every beat
      this.executeFinisherBeat(def, boss, actor, bi);
    }

    if (fin.t >= def.finisher.duration) {
      this.finishFinisher(def, boss, actor);
      return false;
    }
    return true;
  }

  private executeFinisherBeat(
    def: import('./bosses').BossDef,
    boss: FighterState,
    actor: FighterState,
    beatIdx: number
  ): void {
    const beat = def.finisher.beats[beatIdx];
    const accent = def.accentHex;
    const facing = Math.atan2(boss.x - actor.x, boss.z - actor.z);
    actor.facing = facing;
    this.shakeIntensity = Math.max(this.shakeIntensity, 0.4);
    this.hitstopTimer = Math.max(this.hitstopTimer, 0.05);

    if (beat.kind === 'dash') {
      arenaAudio.playDash();
      this.fx.dustPuff(actor.x, 0.3, actor.z, 0xd6b27c, 14, 1.2);
      this.spawnSlashArcEffect(actor.x, actor.z, facing, 3.2, 160, accent);
    } else if (beat.kind === 'leap') {
      actor.vy = 7;
      arenaAudio.playDash();
      this.spawnShockwave(actor.x, actor.z, 3, accent);
    } else if (beat.kind === 'spin') {
      arenaAudio.playSwing(1.1);
      this.animOf(actor).swingTimer = 0;
      this.spawnSlashArcEffect(actor.x, actor.z, facing, 4.2, 360, accent);
      this.spawnSlashArcEffect(actor.x, actor.z, facing + Math.PI / 2, 3.6, 300, 0xffffff);
    } else if (beat.kind === 'slam' || beat.kind === 'impale') {
      arenaAudio.playHit(true);
      this.spawnSlashArcEffect(actor.x, actor.z, facing, beat.radius, 200, accent);
      this.spawnBurstParticles(boss.x, 1.2, boss.z, accent, 22);
      boss.hitFlashTimer = 0.25;
    } else if (beat.kind === 'bury') {
      this.spawnShockwave(boss.x, boss.z, beat.radius, 0xe8a33d);
      this.fx.dustPuff(boss.x, 0.5, boss.z, 0xc98a3d, 30, 1.6);
      arenaAudio.playBash();
    } else if (beat.kind === 'skyfall') {
      this.flashTimer = 0.2;
      arenaAudio.playBash();
      this.spawnShockwave(boss.x, boss.z, beat.radius, 0xbfe3ff);
      this.fx.spark?.(boss.x, 4, boss.z, 0xbfe3ff, 30, 1.6);
      boss.hitFlashTimer = 0.25;
    } else if (beat.kind === 'shatter') {
      arenaAudio.playHit(true);
      this.spawnShockwave(boss.x, boss.z, beat.radius, 0xbfe9ff);
      this.fx.spark?.(boss.x, 1.2, boss.z, 0xbfe9ff, 40, 1.8);
      boss.hitFlashTimer = 0.3;
    } else if (beat.kind === 'erupt') {
      arenaAudio.playBerserk();
      this.spawnShockwave(boss.x, boss.z, beat.radius, 0xff5a1f);
      this.fx.spark?.(boss.x, 1.0, boss.z, 0xff5a1f, 46, 2.0);
      this.shakeIntensity = Math.max(this.shakeIntensity, 0.65);
    }
    this.pipeline?.punch(0.4);
  }

  private finishFinisher(
    def: import('./bosses').BossDef,
    boss: FighterState,
    actor: FighterState
  ): void {
    const lang = getLang();
    const dx = boss.x - actor.x;
    const dz = boss.z - actor.z;
    const len = Math.hypot(dx, dz) || 1;
    // Launch the corpse: the ragdoll solver turns velocity into a sprawl.
    boss.vx = (dx / len) * 16;
    boss.vz = (dz / len) * 16;
    boss.vy = 6;
    boss.stunTimer = 0;
    this.finisher = null;
    for (const a of this.anims.values()) a.finisher = null;
    this.camZoom = Math.min(1.42, this.camZoom + 0.18);
    this.damageFighter(boss, boss.maxHp * 10, actor.x, actor.z, 4, `${def.finisher.name[lang].toUpperCase()}!`);
    this.awardDenarii(50);
    this.addCrowdFavor(20);
    this.rage = RAGE_MAX;
    this.pushBanner(
      `${def.finisher.name[lang].toUpperCase()} — ${boss.name.toUpperCase()} SLAIN`,
      def.title[lang],
      'gold'
    );
  }

  /** Spawns a ring of telegraphed boss strikes with a staggered timeline. */
  private bossStrike(x: number, z: number, delay: number, kind: StrikeKind, radius: number, damage: number, color: number): void {
    const r = Math.hypot(x, z);
    const lim = ARENA_RADIUS - 1.5;
    if (r > lim) {
      x *= lim / r;
      z *= lim / r;
    }
    this.spawnStrikeAt(x, z, { radius, telegraph: delay, damage, color, kind, hostile: true });
  }

  /** The unique signature attack of each location boss (see bosses.ts). */
  private executeBossSpecial(f: FighterState, target: FighterState): void {
    const special = f.pendingBossSpecial;
    f.pendingBossSpecial = undefined;
    if (!special) return;
    const def = this.bossDefOf(f);
    const dmg = f.damage * 0.9;
    const enrage = f.enraged ? 1.25 : 1;
    const dx = target.x - f.x;
    const dz = target.z - f.z;
    const len = Math.hypot(dx, dz) || 1;
    const ux = dx / len;
    const uz = dz / len;
    this.spawnFloatingText(f.x, 2.8, f.z, def.behavior.signature.callout[getLang()], '#fbbf24', true);
    this.shakeIntensity = Math.max(this.shakeIntensity, 0.3);

    if (special === 'pilums') {
      // Colosseum: a fan of heavy pilums. Not parryable — dodge the lanes or take the block hit.
      arenaAudio.playSwing(1.4);
      const n = f.enraged ? 7 : 5;
      for (let i = 0; i < n; i++) {
        const ang = Math.atan2(ux, uz) + (i - (n - 1) / 2) * 0.2;
        const speed = 23;
        const pr: ProjectileState = {
          id: `proj_${this.entityIdCounter++}`,
          ownerFaction: 'enemy',
          kind: 'pilum',
          x: f.x + Math.sin(ang) * 1.2,
          y: 1.1,
          z: f.z + Math.cos(ang) * 1.2,
          vx: Math.sin(ang) * speed,
          vz: Math.cos(ang) * speed,
          radius: 0.55,
          damage: dmg * 0.8,
          shoveForce: 12,
          life: 1.6,
          hitIds: new Set(),
        };
        this.projectiles.push(pr);
        this.createProjectileVisual(pr);
      }
      this.fx.spark(f.x + ux * 1.2, 1.3, f.z + uz * 1.2, 0xfacc15, 14, 1.0, ux, uz);
      return;
    }

    if (special === 'sand_burst') {
      // Carthage: the tyrant slams the dunes — three eruptions burst under the gladiator's path.
      arenaAudio.playBash();
      this.fx.dustPuff(f.x, 0.3, f.z, 0xe8a33d, 14, 1.8);
      for (let i = 0; i < 3 * enrage; i++) {
        const sx = target.x + target.vx * 0.35 * (i + 1) + (Math.random() - 0.5) * 1.5;
        const sz = target.z + target.vz * 0.35 * (i + 1) + (Math.random() - 0.5) * 1.5;
        this.bossStrike(sx, sz, 0.55 + i * 0.4, 'sand', 2.6, dmg * 0.9, 0xe8a33d);
      }
      return;
    }

    if (special === 'lightning') {
      // Germania: the storm answers — bolts crash down around and finally ON the target.
      arenaAudio.playBash();
      const bolts = f.enraged ? 6 : 4;
      for (let i = 0; i < bolts; i++) {
        const last = i === bolts - 1;
        const a = Math.random() * Math.PI * 2;
        const rr = last ? 0 : 2.5 + Math.random() * 3;
        this.bossStrike(target.x + Math.cos(a) * rr, target.z + Math.sin(a) * rr, 0.6 + i * 0.28, 'lightning', last ? 2.4 : 1.9, dmg * (last ? 1.1 : 0.8), 0x9be7ff);
      }
      return;
    }

    if (special === 'ice_spikes') {
      // Danube: a lane of ice spikes erupts from the jarl towards the gladiator, row by row.
      arenaAudio.playBash();
      const rows = f.enraged ? 8 : 6;
      for (let i = 0; i < rows; i++) {
        const d = 2.4 + i * 2.1;
        const wob = (i % 2 === 0 ? 1 : -1) * 0.7;
        this.bossStrike(f.x + ux * d - uz * wob, f.z + uz * d + ux * wob, 0.4 + i * 0.16, 'icicle', 1.7, dmg * 0.8, 0xbfe9ff);
      }
      return;
    }

    if (special === 'meteors') {
      // Pompeii: Vesuvius rains fire — a ring of meteors closes in on the gladiator.
      arenaAudio.playBash();
      const n = f.enraged ? 8 : 5;
      for (let i = 0; i < n; i++) {
        const a = (i / n) * Math.PI * 2 + Math.random() * 0.4;
        const rr = i === 0 ? 0 : 3.2 + Math.random() * 2.2;
        this.bossStrike(target.x + Math.cos(a) * rr, target.z + Math.sin(a) * rr, 0.85 + i * 0.18, 'meteor', 2.3, dmg * 1.0, 0xff7a2a);
      }
    }
  }

  private executeAiWindupAttack(f: FighterState, target: FighterState): void {
    const kind = f.windupType;
    f.windupType = 'none';
    f.attackCooldown =
      (f.archetype === 'skirmisher' ? 1.05 : f.isBoss ? 1.15 : 1.35) / (f.attackSpeedMult ?? 1);

    if (kind === 'rush') {
      // Bull Rush charge toward locked vector
      f.vx = f.pendingDashTargetX * 21;
      f.vz = f.pendingDashTargetZ * 21;
      f.vy = 1.4;
      arenaAudio.playDash();
      this.spawnBurstParticles(f.x, 0.3, f.z, 0xf87171, 8);
      // Immediate lunge check along path
      if (Math.hypot(this.player.x - f.x, this.player.z - f.z) < 3.4) {
        this.applyEnemyHitToPlayer(f, f.damage * 1.35, 16, false);
      }
      return;
    }

    if (kind === 'volley') {
      this.fireSagittariusVolley(f, target);
      return;
    }

    if (kind === 'cast') {
      this.executeBossSpecial(f, target);
      return;
    }

    if (kind === 'net') {
      const ang = Math.atan2(target.x - f.x, target.z - f.z);
      const proj: ProjectileState = {
        id: `proj_${this.entityIdCounter++}`,
        ownerFaction: 'enemy',
        kind: 'net',
        x: f.x + Math.sin(ang) * 0.9,
        y: 1.0,
        z: f.z + Math.cos(ang) * 0.9,
        vx: Math.sin(ang) * 14.5,
        vz: Math.cos(ang) * 14.5,
        radius: 0.65,
        damage: 8,
        shoveForce: 4,
        life: 1.6,
        hitIds: new Set(),
      };
      this.projectiles.push(proj);
      const m = new THREE.Group();
      const ring = new THREE.Mesh(
        new THREE.TorusGeometry(0.55, 0.08, 6, 14),
        new THREE.MeshBasicMaterial({ color: 0x38bdf8 })
      );
      ring.rotation.x = Math.PI / 2;
      m.add(ring);
      m.position.set(proj.x, proj.y, proj.z);
      this.projectileMeshes.set(proj.id, m);
      this.scene.add(m);
      return;
    }

    if (kind === 'whirlwind') {
      arenaAudio.playSwing(0.9);
      this.spawnSlashArcEffect(f.x, f.z, f.facing, f.pendingAttackRange, 360, 0xf87171);
      if (Math.hypot(this.player.x - f.x, this.player.z - f.z) <= f.pendingAttackRange + this.player.radius) {
        this.applyEnemyHitToPlayer(f, f.damage * 1.15, 11, false);
      }
      return;
    }

    if (kind === 'slam') {
      arenaAudio.playBash();
      this.spawnShockwave(f.x, f.z, f.pendingAttackRange, 0xef4444);
      this.shakeIntensity = Math.max(this.shakeIntensity, 0.28);
      if (Math.hypot(this.player.x - f.x, this.player.z - f.z) <= f.pendingAttackRange + this.player.radius) {
        this.applyEnemyHitToPlayer(f, f.damage * 1.45, 15, false);
      }
      return;
    }

    // Normal or Green Melee Strike!
    const isGreen = kind === 'green';
    f.vx += Math.sin(f.facing) * 6.5;
    f.vz += Math.cos(f.facing) * 6.5;
    arenaAudio.playSwing(isGreen ? 0.82 : 1.08);
    this.spawnSlashArcEffect(
      f.x,
      f.z,
      f.facing,
      f.pendingAttackRange,
      f.pendingAttackArc,
      isGreen ? 0x22ff66 : 0xef4444
    );

    // Check hit against target (or player)
    const victims =
      f.faction === 'conscript'
        ? this.fighters.filter((x) => x.faction === 'enemy')
        : [...this.playerFighters(), ...this.fighters.filter((x) => x.faction === 'conscript')];
    for (const v of victims) {
      if (v.hp <= 0 || v.isGrabbed) continue;
      const vx = v.x - f.x;
      const vz = v.z - f.z;
      const d = Math.hypot(vx, vz);
      if (d > f.pendingAttackRange + v.radius) continue;
      const ang = Math.atan2(vx, vz);
      const diff = Math.abs(Math.atan2(Math.sin(ang - f.facing), Math.cos(ang - f.facing)));
      if (diff <= ((f.pendingAttackArc * Math.PI) / 180) * 0.5 + 0.22) {
        if (v.isPlayer) {
          this.applyEnemyHitToPlayer(f, f.damage * (isGreen ? 1.45 : 1.0), isGreen ? 12 : 7, isGreen, v);
        } else if (f.faction === 'conscript') {
          const allyDmg = f.damage * (f.rallyTimer > 0 ? 1.45 : 1.0);
          this.damageFighter(v, allyDmg, f.x, f.z, 7, undefined, 'conscript');
          if (this.progression.passives.conscriptLifesteal > 0) {
            f.hp = Math.min(f.maxHp, f.hp + allyDmg * this.progression.passives.conscriptLifesteal);
          }
        } else {
          this.damageFighter(v, f.damage, f.x, f.z, 7, undefined, 'other');
        }
      }
    }
  }

  private applyEnemyHitToPlayer(
    attacker: FighterState,
    rawDmg: number,
    shoveForce: number,
    isGreenAttack: boolean,
    victim?: FighterState
  ): void {
    const p = victim ?? this.player;
    if (p.invulnTimer > 0 || p.hp <= 0) return;

    const backstab = isBackstab(attacker.x, attacker.z, p.x, p.z, p.facing);
    const berserk = p.berserkTimer > 0;

    // Guard coverage depends on grip: the Scutum is generous, a weapon guard is narrow.
    const hasShield = canUseShield(this.progression.equippedWeapon);
    const guardArc = hasShield ? 1.85 : 1.2;
    let blocked = false;
    if (p.blocking && !berserk) {
      const toAttackerAng = Math.atan2(attacker.x - p.x, attacker.z - p.z);
      const faceDiff = Math.abs(
        Math.atan2(Math.sin(toAttackerAng - p.facing), Math.cos(toAttackerAng - p.facing))
      );
      if (p.blockStartTimer > 0) {
        // A snap-raised Scutum covers 360°; weapon guards still need a frontal angle.
        blocked = hasShield || (faceDiff <= guardArc && !backstab);
      } else if (!backstab) {
        blocked = faceDiff <= guardArc;
      }
    }

    if (blocked && isGreenAttack) {
      // TRIGGER POWERFUL GREEN COUNTER-ATTACK!
      this.triggerGreenCounterAttack(attacker, p);
      return;
    }

    // Perfect parry: raising the scutum at the last instant against a frontal blow.
    if (blocked && !backstab) {
      const toAttacker = Math.atan2(attacker.x - p.x, attacker.z - p.z);
      const angleDiff = toAttacker - p.facing;
      if (isPerfectParry(p.blockStartTimer, angleDiff)) {
        p.blockStartTimer = 0;
        attacker.stunTimer = Math.max(attacker.stunTimer, attacker.stunResist ? 0.3 : 1.0);
        attacker.windupTimer = 0;
        attacker.windupType = 'none';
        const dx = attacker.x - p.x;
        const dz = attacker.z - p.z;
        const len = Math.hypot(dx, dz) || 1;
        attacker.vx += (dx / len) * 11;
        attacker.vz += (dz / len) * 11;
        this.addRage(14);
        this.addCrowdFavor(4);
        this.tEmit('blocked');
        this.healPlayer(5, undefined);
        this.spawnShockwave(p.x, p.z, 2.8, 0xfbbf24);
        this.spawnFloatingText(p.x, 2.3, p.z, 'PERFECT PARRY!', '#fde047', true);
        this.pipeline?.punch(0.3);
        this.triggerSlowmo(0.28);
        arenaAudio.playShieldBlock();
        return;
      }
    }

    if (blocked) {
      // Scutum mitigates 80%; a two-handed weapon guard only 55% (but still parries GREEN).
      const chipMult = canUseShield(this.progression.equippedWeapon) ? 0.2 : 0.45;
      const chip = Math.max(1, Math.round(rawDmg * chipMult));
      p.hp = Math.max(0, p.hp - chip);
      arenaAudio.playShieldBlock();
      this.spawnBurstParticles(
        p.x + Math.sin(p.facing) * 0.7,
        1.1,
        p.z + Math.cos(p.facing) * 0.7,
        0xfbbf24,
        10
      );
      this.spawnFloatingText(p.x, 2.1, p.z, `BLOCKED (-${chip})`, '#93c5fd');
      this.addRage(2);
      this.tEmit('blocked');
      return;
    }

    // Unblocked hit — enemies can punish an exposed back too, and berserkers bleed more.
    const finalDmg = Math.max(
      1,
      Math.round(rawDmg * (backstab ? 1.45 : 1) * (berserk ? 1.15 : 1) * this.incomingMult(p))
    );
    this.addRage(6);

    // Vampiric elites drink what they spill.
    if (attacker.affixes.includes('vampiric')) {
      attacker.hp = Math.min(attacker.maxHp, attacker.hp + finalDmg * 0.25);
      this.spawnBurstParticles(attacker.x, 1.3, attacker.z, 0xa855f7, 6);
    }
    p.hp = Math.max(0, p.hp - finalDmg);
    p.hitFlashTimer = 0.2;
    this.pipeline?.setHurt(Math.min(1, finalDmg / 42));
    this.pipeline?.punch(0.35);
    this.fx.blood(p.x, 1.1, p.z, p.x - attacker.x, p.z - attacker.z, 1.1);
    const dx = p.x - attacker.x;
    const dz = p.z - attacker.z;
    const d = Math.hypot(dx, dz) || 1;
    p.vx += (dx / d) * shoveForce;
    p.vz += (dz / d) * shoveForce;

    this.killStreak = 0;
    this.streakTimer = 0;
    arenaAudio.playHit(isGreenAttack);
    if (backstab) arenaAudio.playBackstab();
    this.shakeIntensity = Math.max(this.shakeIntensity, backstab ? 0.34 : 0.26);
    this.spawnBurstParticles(p.x, 1.0, p.z, 0xef4444, 8);
    this.spawnFloatingText(
      p.x,
      2.0,
      p.z,
      backstab ? `BACKSTABBED! -${finalDmg}` : `-${finalDmg}`,
      backstab ? '#f472b6' : '#f87171',
      backstab
    );
    if (backstab) this.addCrowdFavor(3);

    if (p.hp <= 0) {
      if (this.tutorial && p.id === 'player') {
        // Nobody dies in training.
        p.hp = p.maxHp * 0.6;
        p.invulnTimer = Math.max(p.invulnTimer, 1.2);
        return;
      }
      if (p.id === 'player') this.tryReviveOrGameOver();
      else this.handlePlayerDown(p);
    }
  }

  /** Phoenix power-up: one cheating death per run, paid for in laurels beforehand. */
  private tryReviveOrGameOver(): void {
    const p = this.player;
    if (this.reviveCharges > 0) {
      this.reviveCharges -= 1;
      p.hp = Math.round(p.maxHp * 0.4);
      p.invulnTimer = 2.2;
      p.stunTimer = 0;
      p.slowTimer = 0;
      p.exhaustTimer = 0;
      this.rage = RAGE_MAX;
      this.hitstopTimer = 0.09;
      this.shakeIntensity = 0.6;
      arenaAudio.playBerserk();
      arenaAudio.playLevelUp();
      this.spawnShockwave(p.x, p.z, 7.5, 0xfb923c);
      this.spawnBurstParticles(p.x, 1.2, p.z, 0xfb923c, 30);
      // The phoenix blast throws everyone clear.
      for (const f of this.fighters) {
        if (f.faction === 'player' || f.hp <= 0 || f.isGrabbed) continue;
        if (Math.hypot(f.x - p.x, f.z - p.z) <= 7.5) {
          this.damageFighter(f, 45, p.x, p.z, 22, 'PHOENIX!');
          f.stunTimer = Math.max(f.stunTimer, f.stunResist ? 0.3 : 1.4);
        }
      }
      this.pushBanner(
        'PHOENIX RISES!',
        this.reviveCharges > 0
          ? `Revived at 40% HP with full Rage — ${this.reviveCharges} left.`
          : 'Revived at 40% HP with full Rage — the last of your borrowed lives.',
        'gold'
      );
      return;
    }
    this.triggerGameOver();
  }

  private triggerGreenCounterAttack(attacker: FighterState, victim?: FighterState): void {
    const p = victim ?? this.player;
    this.tEmit('counter');
    const cTier = this.progression.counterTier;
    const wep = WEAPONS[this.progression.equippedWeapon];

    this.progression.greenCounters += 1;
    this.progression.denarii += 8;
    this.addRage(15);
    p.counterGlowTimer = 0.55;
    p.invulnTimer = Math.max(p.invulnTimer, 0.45);
    this.hitstopTimer = 0.065;
    this.shakeIntensity = Math.max(this.shakeIntensity, 0.45);

    arenaAudio.playGreenCounter();
    const shockRadius = cTier >= 2 ? 6.0 : 4.5;
    this.pipeline?.punch(0.75);
    this.fx.beam(p.x, p.z, 7.5, 0x22ff66, 0.34);
    this.fx.spark(p.x, 1.4, p.z, 0x22ff66, 34, 1.5);
    this.spawnShockwave(p.x, p.z, shockRadius, 0x22ff66);
    this.spawnSlashArcEffect(p.x, p.z, Math.atan2(attacker.x - p.x, attacker.z - p.z), 4.5, 160, 0x22ff66);
    this.spawnBurstParticles(attacker.x, 1.2, attacker.z, 0x22ff66, 20);

    // Gladius gets +25% bonus counter damage!
    const gladiusBonus = wep.id === 'gladius' ? 1.25 : 1.0;
    const counterDmg =
      (wep.damage * 2.4 + 34 + cTier * 24) *
      this.progression.passives.damageMult *
      gladiusBonus;

    attacker.stunTimer = Math.max(attacker.stunTimer, 1.7 + cTier * 0.45);
    attacker.shielded = false;
    this.damageFighter(
      attacker,
      counterDmg,
      p.x,
      p.z,
      20 * this.progression.passives.shoveMult,
      `COUNTER! -${Math.round(counterDmg)}`
    );

    // Splash shockwave to nearby enemies
    for (const other of this.fighters) {
      if (other.faction !== 'enemy' || other.id === attacker.id || other.hp <= 0 || other.isGrabbed) continue;
      if (Math.hypot(other.x - p.x, other.z - p.z) <= shockRadius) {
        other.stunTimer = Math.max(other.stunTimer, 1.0);
        this.damageFighter(
          other,
          counterDmg * (cTier >= 2 ? 0.65 : 0.42),
          p.x,
          p.z,
          15 * this.progression.passives.shoveMult
        );
      }
    }

    // Heal & Cooldown perk
    const heal = 8 + cTier * 6;
    this.healPlayer(heal, `PARRY +${heal} HP`);
    this.addCrowdFavor(18);

    if (cTier >= 3) {
      p.bashCooldown = 0;
      p.dashCharges = this.progression.dashMaxCharges;
    }
  }

  private damageFighter(
    target: FighterState,
    amount: number,
    srcX: number,
    srcZ: number,
    shoveForce: number,
    labelOverride?: string,
    source: 'player' | 'conscript' | 'other' = 'player'
  ): void {
    const dmg = Math.max(1, Math.round(amount));
    if (target.tutorialRole === 'dummy' && source === 'player') this.tEmit('dummyHit');
    const wasAlive = target.hp > 0;
    target.hp -= dmg;
    target.hitFlashTimer = 0.16;
    target.lastDamagedBy = source;

    // Directional blood spray + a stain left on the sand
    const bdx = target.x - srcX;
    const bdz = target.z - srcZ;
    this.fx.blood(target.x, 1.05 * target.scale, target.z, bdx, bdz, Math.min(2.2, 0.7 + dmg / 26));
    this.fx.dustPuff(target.x, 0.12, target.z, 0xc8a878, 4, 0.7);
    if (wasAlive && dmg >= 26) this.pipeline?.punch(Math.min(0.5, dmg / 90));

    const dx = target.x - srcX;
    const dz = target.z - srcZ;
    const len = Math.hypot(dx, dz) || 1;
    target.vx += (dx / len) * (shoveForce / Math.max(0.75, target.mass));
    target.vz += (dz / len) * (shoveForce / Math.max(0.75, target.mass));
    target.lastShovedByPlayerTimer = 1.6;

    this.spawnBurstParticles(target.x, 1.0, target.z, 0xfef08a, 6);
    this.spawnFloatingText(
      target.x,
      2.1 * target.scale,
      target.z,
      labelOverride ? `${labelOverride}` : `-${dmg}`,
      labelOverride ? '#4ade80' : '#fef08a',
      Boolean(labelOverride)
    );
  }

  private updateGrabbedTarget(dt: number): void {
    if (!this.grabbedTarget) return;

    const dragY = 3.6;
    const hit = intersectRayWithYPlane(
      { origin: this.raycaster.ray.origin, direction: this.raycaster.ray.direction },
      dragY
    );
    if (!hit) return;

    // Clamp max drag distance slightly inside outer Colosseum seating
    const maxR = 28.5;
    let nx = hit.x;
    let nz = hit.z;
    const r = Math.hypot(nx, nz);
    if (r > maxR) {
      nx = (nx / r) * maxR;
      nz = (nz / r) * maxR;
    }

    const dx = nx - this.grabbedTarget.lastX;
    const dz = nz - this.grabbedTarget.lastZ;
    const vel = computeThrowVelocity(dx, dz, dt, 30);
    this.grabbedTarget.throwVx = vel.vx;
    this.grabbedTarget.throwVz = vel.vz;
    this.grabbedTarget.lastX = nx;
    this.grabbedTarget.lastZ = nz;

    const overArena = Math.hypot(nx, nz) < ARENA_RADIUS - 0.65;
    this.grabbedTarget.overArena = overArena;

    if (this.grabbedTarget.targetType === 'fighter') {
      const f = this.fighters.find((x) => x.id === this.grabbedTarget!.targetId);
      if (!f || f.hp <= 0) {
        this.grabbedTarget = null;
        this.grabTetherLine.visible = false;
        this.grabDropRing.visible = false;
        return;
      }
      // Held gladiators struggle free after a few seconds.
      this.grabHoldTimer -= dt;
      if (this.grabHoldTimer <= 0) {
        this.spawnFloatingText(f.x, 2.4 * f.scale, f.z, 'BROKE FREE!', '#fbbf24');
        this.releaseGrabbedTarget();
        return;
      }
      // Close-quarters leash: a lifted gladiator stays within arm's reach of the player.
      let tx = nx;
      let tz = nz;
      const lx = tx - this.player.x;
      const lz = tz - this.player.z;
      const ld = Math.hypot(lx, lz);
      if (ld > GRAB_LEASH) {
        tx = this.player.x + (lx / ld) * GRAB_LEASH;
        tz = this.player.z + (lz / ld) * GRAB_LEASH;
      }
      // Keep grabbed fighters inside the arena rim
      const fr = Math.hypot(tx, tz);
      const maxArenaR = ARENA_RADIUS - f.radius - 0.2;
      if (fr > maxArenaR) {
        f.x = (tx / fr) * maxArenaR;
        f.z = (tz / fr) * maxArenaR;
      } else {
        f.x = tx;
        f.z = tz;
      }
      f.y = THREE.MathUtils.lerp(f.y, dragY, Math.min(1, dt * 16));
    } else {
      const s = this.spectators.find((x) => x.id === this.grabbedTarget!.targetId);
      if (!s) return;
      s.x = nx;
      s.z = nz;
      s.y = THREE.MathUtils.lerp(s.y, overArena ? dragY : 5.4, Math.min(1, dt * 14));
      const mesh = this.spectatorMeshes.get(s.id);
      if (mesh) {
        mesh.position.set(s.x, s.y, s.z);
        mesh.rotation.z = Math.sin(this.elapsedTime * 18) * 0.22;
      }
    }

    // Update Tether & Drop Zone Ring
    const targetPos =
      this.grabbedTarget.targetType === 'fighter'
        ? (() => {
            const f = this.fighters.find((x) => x.id === this.grabbedTarget!.targetId);
            return new THREE.Vector3(f ? f.x : nx, f ? f.y + 1.2 : dragY, f ? f.z : nz);
          })()
        : new THREE.Vector3(nx, dragY + 0.6, nz);

    const posAttr = this.grabTetherLine.geometry.getAttribute('position') as THREE.BufferAttribute;
    posAttr.setXYZ(0, this.player.x, 1.5, this.player.z);
    posAttr.setXYZ(1, targetPos.x, targetPos.y, targetPos.z);
    posAttr.needsUpdate = true;
    this.grabTetherLine.visible = true;

    this.grabDropRing.position.set(targetPos.x, 0.07, targetPos.z);
    (this.grabDropRing.material as THREE.MeshBasicMaterial).color.setHex(
      overArena ? 0x22c55e : 0xfacc15
    );
    this.grabDropRing.visible = true;
  }

  private updateHoverDetection(): void {
    const prevId = this.hoverTarget?.targetId || null;

    if (this.grabbedTarget) {
      this.hoverTarget = null;
      this.hoverRing.visible = false;
      return;
    }

    const hit = findBestGrabTarget(
      { origin: this.raycaster.ray.origin, direction: this.raycaster.ray.direction },
      this.fighters,
      this.spectators,
      {
        allowEnemyFighters: true,
        allowSpectators: true,
        origin: { x: this.player.x, z: this.player.z },
        fighterRange: this.grabRange,
        spectatorRange: SUMMON_RANGE,
      }
    );

    if (!hit) {
      this.hoverTarget = null;
      this.hoverRing.visible = false;
      if (prevId !== null) this.hudSyncTimer = 0;
      return;
    }

    const screen = this.projectToScreen(hit.x, hit.y + 2.1, hit.z);
    let cost: number | undefined;
    let affordable: boolean | undefined;
    if (hit.targetType === 'spectator') {
      const s = this.spectators.find((x) => x.id === hit.targetId);
      if (s) {
        cost = this.summonCostFor(s.role);
        affordable = this.progression.denarii >= cost;
      }
    }
    this.hoverTarget = {
      targetType: hit.targetType,
      targetId: hit.targetId,
      label: hit.label,
      screenX: screen.x,
      screenY: screen.y,
      inRange: hit.inRange,
      distance: hit.distance,
      cost,
      affordable,
    };
    if (prevId !== hit.targetId) this.hudSyncTimer = 0;

    this.hoverRing.position.set(hit.x, hit.y + 0.08, hit.z);
    const ringColor = !hit.inRange
      ? 0x78716c
      : hit.targetType === 'spectator'
      ? affordable
        ? 0x22c55e
        : 0xef4444
      : this.grabCooldown > 0
      ? 0x78716c
      : 0xfacc15;
    (this.hoverRing.material as THREE.MeshBasicMaterial).color.setHex(ringColor);
    this.hoverRing.visible = true;
  }

  private stepPhysicsAndCollisions(dt: number): void {
    // 1. Integrate positions & gravity
    for (const f of this.fighters) {
      if (f.hp <= 0 || f.isGrabbed) continue;
      if (this.leaps.has(f.id)) continue;

      f.x += f.vx * dt;
      f.z += f.vz * dt;

      if (f.y > 0 || f.vy !== 0) {
        f.y += f.vy * dt;
        f.vy -= 26 * dt;
        if (f.y <= 0) {
          f.y = 0;
          f.vy = 0;
          if (f.grabThrowArmed) {
            f.grabThrowArmed = false;
            this.spawnBurstParticles(f.x, 0.3, f.z, 0xd6b27c, 10);
            // Landing slam onto nearby enemies!
            for (const other of this.fighters) {
              if (other.id === f.id || other.faction !== 'enemy' || other.hp <= 0) continue;
              if (Math.hypot(other.x - f.x, other.z - f.z) < 2.6) {
                this.damageFighter(other, 24, f.x, f.z, 12, 'BODY SLAM!');
              }
            }
          }
        }
      }

      // Ground sand friction
      if (f.y <= 0.05 && !f.isPlayer && f.windupTimer <= 0) {
        f.vx *= Math.pow(this.locDef.friction < 1 ? 0.45 : 0.05, dt);
        f.vz *= Math.pow(this.locDef.friction < 1 ? 0.45 : 0.05, dt);
      }

      // Wall collision & Wall Slam check!
      const wallRes = resolveArenaWallCollision(f, ARENA_RADIUS);
      if (wallRes.slammed && f.lastShovedByPlayerTimer > 0) {
        f.lastShovedByPlayerTimer = 0;
        const slamDmg = Math.round(22 + wallRes.impactSpeed * 0.9);
        f.hp -= slamDmg;
        f.lastDamagedBy = 'player';
        f.stunTimer = Math.max(f.stunTimer, 1.35);
        this.progression.wallSlams += 1;
        this.awardDenarii(6, true);
        this.addRage(8);
        this.addCrowdFavor(8);
        arenaAudio.playHit(true);
        this.shakeIntensity = Math.max(this.shakeIntensity, 0.25);
        this.spawnBurstParticles(f.x, 1.1, f.z, 0xfbbf24, 12);
        this.spawnFloatingText(f.x, 2.3, f.z, `WALL SLAM! -${slamDmg}`, '#fb923c', true);
      }

      // Arena Brazier Spike Hazards!
      for (const h of this.hazards) {
        const dx = f.x - h.x;
        const dz = f.z - h.z;
        const dist = Math.hypot(dx, dz);
        if (h.kind === 'quicksand' || h.kind === 'icehole' || h.kind === 'lava') {
          if (dist <= h.radius && f.y < 0.6) this.applyZoneHazard(f, h, dt);
          continue;
        }
        const minD = f.radius + h.radius;
        if (dist < minD && dist > 1e-4) {
          const nx = dx / dist;
          const nz = dz / dist;
          const relSpeed = -(f.vx * nx + f.vz * nz);
          f.x = h.x + nx * minD;
          f.z = h.z + nz * minD;
          f.vx = nx * Math.max(8, relSpeed * 0.65);
          f.vz = nz * Math.max(8, relSpeed * 0.65);

          const hazardKey = `${f.id}_${h.id}`;
          const hazardReady = (this.hazardCooldowns.get(hazardKey) || 0) <= this.elapsedTime;
          if (
            hazardReady &&
            !f.isPlayer &&
            (relSpeed > 5.0 || f.lastShovedByPlayerTimer > 0)
          ) {
            this.hazardCooldowns.set(hazardKey, this.elapsedTime + 0.9);
            const fire = h.kind !== 'pillar';
            f.hp -= h.damage;
            if (fire) {
              f.bleedDps = Math.max(f.bleedDps, 6);
              f.bleedTimer = Math.max(f.bleedTimer, 2.5);
            } else {
              f.stunTimer = Math.max(f.stunTimer, f.stunResist ? 0.3 : 1.2);
            }
            arenaAudio.playHit(true);
            this.spawnBurstParticles(h.x, 1.2, h.z, fire ? 0xff6b1a : 0xd6b27c, 14);
            if (f.lastShovedByPlayerTimer > 0) {
              f.lastDamagedBy = 'player';
              this.progression.brazierSlams += 1;
              this.awardDenarii(6, true);
              this.addCrowdFavor(5);
            }
            this.spawnFloatingText(f.x, 2.2, f.z, fire ? `BRAZIER BURN! -${h.damage}` : `PILLAR SMASH! -${h.damage}`, fire ? '#fb7185' : '#fbbf24', true);
          }
        }
      }
    }

    // 1b. Burning elites set the player alight on contact (tick-limited).
    for (const f of this.fighters) {
      if (f.faction !== 'enemy' || !f.burning || f.hp <= 0) continue;
      const d = Math.hypot(this.player.x - f.x, this.player.z - f.z);
      if (d > f.radius + this.player.radius + 0.35) continue;
      const key = `burn_${f.id}`;
      if ((this.hazardCooldowns.get(key) || 0) > this.elapsedTime) continue;
      this.hazardCooldowns.set(key, this.elapsedTime + 0.8);
      const burnDmg = Math.round((6 + this.wave * 0.8) * this.incomingMult(f));
      if (this.player.invulnTimer <= 0) {
        this.player.hp = Math.max(0, this.player.hp - burnDmg);
        this.player.hitFlashTimer = 0.15;
        this.spawnBurstParticles(this.player.x, 1.1, this.player.z, 0xff6b1a, 6);
        this.spawnFloatingText(this.player.x, 2.0, this.player.z, `BURNING -${burnDmg}`, '#fb923c');
        this.addRage(3);
        if (this.player.hp <= 0) this.tryReviveOrGameOver();
      }
    }

    // 2. Fighter-to-Fighter Shoving Collisions!
    for (let i = 0; i < this.fighters.length; i++) {
      const a = this.fighters[i];
      if (a.hp <= 0) continue;
      for (let j = i + 1; j < this.fighters.length; j++) {
        const b = this.fighters[j];
        if (b.hp <= 0) continue;
        // A charging/rolling gladiator phases through bodies instead of stalling on them:
        // the spear pierces, the roll slips past. Overlaps are sorted out once the dash ends.
        if ((a.isPlayer && a.dashActiveTimer > 0 && !b.isPlayer) || (b.isPlayer && b.dashActiveTimer > 0 && !a.isPlayer)) continue;
        const impact = resolveFighterCollision(a, b);
        if (impact <= 0) continue;

        // A body you shoved or threw is a projectile: the first thing it crashes into is hurt & slowed.
        const armed = a.shoveImpactArmed ? a : b.shoveImpactArmed ? b : null;
        if (armed && impact > 5.5) {
          const other = armed === a ? b : a;
          if (!other.isPlayer) {
            armed.shoveImpactArmed = false;
            const crashDmg = Math.round(14 * this.progression.passives.shoveDamageMult);
            if (other.faction === 'enemy') {
              other.hp -= crashDmg;
              other.hitFlashTimer = 0.15;
              other.lastDamagedBy = 'player';
              other.slowTimer = Math.max(other.slowTimer, 2.4);
              other.stunTimer = Math.max(other.stunTimer, 0.55);
              this.addRage(5);
              this.spawnFloatingText(
                other.x,
                2.2 * other.scale,
                other.z,
                `CRASH -${crashDmg} • SLOWED`,
                '#fde047',
                true
              );
            }
            if (armed.faction === 'enemy') {
              armed.hp -= Math.round(crashDmg * 0.6);
              armed.lastDamagedBy = 'player';
              armed.stunTimer = Math.max(armed.stunTimer, 0.5);
            } else {
              armed.stunTimer = Math.max(armed.stunTimer, 0.3);
            }
            arenaAudio.playHit(true);
            this.spawnBurstParticles((a.x + b.x) / 2, 1.0, (a.z + b.z) / 2, 0xfde047, 10);
            this.shakeIntensity = Math.max(this.shakeIntensity, 0.18);
            continue;
          }
        }

        if (impact > 9.5) {
          // Bowling pin knock-on damage!
          if (!a.isPlayer && !b.isPlayer && (a.lastShovedByPlayerTimer > 0 || b.lastShovedByPlayerTimer > 0)) {
            const bowlDmg = 12;
            a.hp -= bowlDmg;
            b.hp -= bowlDmg;
            a.stunTimer = Math.max(a.stunTimer, 0.7);
            b.stunTimer = Math.max(b.stunTimer, 0.7);
            arenaAudio.playHit(false);
            this.spawnBurstParticles((a.x + b.x) / 2, 1.0, (a.z + b.z) / 2, 0xfef08a, 8);
            this.spawnFloatingText((a.x + b.x) / 2, 2.1, (a.z + b.z) / 2, 'SHOVE CRASH!', '#fde047');
          }
        }
      }
    }
  }

  private updateProjectiles(dt: number): void {
    for (let i = this.projectiles.length - 1; i >= 0; i--) {
      const pr = this.projectiles[i];
      pr.life -= dt;
      pr.x += pr.vx * dt;
      pr.z += pr.vz * dt;
      const mesh = this.projectileMeshes.get(pr.id);
      if (mesh) {
        mesh.position.set(pr.x, pr.y, pr.z);
        if (pr.kind === 'net') mesh.rotation.y += dt * 10;
        else if (pr.kind === 'pilum') {
          // Glowing wake so the volley reads as three streaks of light.
          if (Math.random() < 0.7) this.fx.spark(pr.x - pr.vx * 0.03, pr.y, pr.z - pr.vz * 0.03, 0x7dd3fc, 1, 0.25);
        } else if (pr.kind === 'arrow') {
          // arrows tilt slightly along their flight for a sense of speed
          mesh.rotation.z = Math.sin(this.elapsedTime * 18 + i) * 0.05;
        }
      }

      let remove = pr.life <= 0 || Math.hypot(pr.x, pr.z) >= ARENA_RADIUS;

      if (!remove && pr.ownerFaction === 'player') {
        for (const f of this.fighters) {
          if (f.faction !== 'enemy' || f.hp <= 0 || f.isGrabbed || pr.hitIds.has(f.id)) continue;
          // Swept test: a 26 u/s pilum covers ~0.4 u per frame, more on a slow frame.
          if (pointToSegmentDistance(f.x, f.z, pr.x - pr.vx * dt, pr.z - pr.vz * dt, pr.x, pr.z) > f.radius + pr.radius) continue;
          pr.hitIds.add(f.id);
          this.damageFighter(
            f, pr.damage,
            pr.x - pr.vx * 0.1, pr.z - pr.vz * 0.1,
            pr.shoveForce,
            pr.reflected ? 'RICOCHET!' : undefined
          );
          arenaAudio.playHit(false);

          // A reflected green arrow can chain into the next closest enemy.
          if (pr.reflected && (pr.ricochetLeft ?? 0) > 0) {
            const next = pickRicochetTargets(
              f.x, f.z,
              this.fighters.map((o) => ({
                id: o.id, x: o.x, z: o.z, faction: o.faction, hp: o.hp, isPlayer: o.isPlayer,
              })),
              f.id, 1
            )[0];
            if (next) {
              const dx = next.x - f.x;
              const dz = next.z - f.z;
              const len = Math.hypot(dx, dz) || 1;
              this.spawnArrow('player', f.x, f.z, (dx / len) * 26, (dz / len) * 26, {
                isGreen: true, damage: pr.damage * 0.75, reflected: true,
                ricochetLeft: (pr.ricochetLeft ?? 1) - 1, life: 1.2,
              });
            }
            remove = true; // chain spawns a fresh arrow
          }
          if (pr.kind === 'arrow') remove = true;
          else if (pr.kind === 'pilum') {
            pr.pierceLeft = (pr.pierceLeft ?? 0) - 1;
            pr.damage *= 0.8;
            if (pr.pierceLeft < 0) remove = true;
          }
          break;
        }
      } else if (!remove && pr.ownerFaction === 'enemy') {
        // Enemy projectiles can hit either gladiator in co-op.
        for (const p of this.playerFighters()) {
          if (p.invulnTimer > 0 || p.hp <= 0) continue;
          if (Math.hypot(p.x - pr.x, p.z - pr.z) > p.radius + pr.radius) continue;
          remove = true;

          const blocked = p.blocking && p.berserkTimer <= 0;
          if (blocked && pr.isGreen) {
            // GREEN arrow reflected into the nearest enemies.
            this.reflectGreenArrow(pr, p);
          } else if (blocked) {
            arenaAudio.playShieldBlock();
            this.spawnFloatingText(p.x, 2.1, p.z, pr.kind === 'net' ? 'NET DEFLECTED!' : 'BLOCKED!', '#93c5fd');
            this.addRage(3);
          } else {
            p.hp = Math.max(0, p.hp - Math.max(1, Math.round(pr.damage * this.incomingMult(p))));
            p.hitFlashTimer = 0.18;
            this.pipeline?.setHurt(0.4);
            if (pr.kind === 'net') {
              p.slowTimer = 2.4;
              this.spawnFloatingText(p.x, 2.1, p.z, 'SNARED!', '#38bdf8');
            } else {
              this.spawnFloatingText(p.x, 2.1, p.z, `-${Math.round(pr.damage)}`, '#f87171');
              p.vx += pr.vx * 0.12;
              p.vz += pr.vz * 0.12;
            }
            if (p.hp <= 0) this.handlePlayerDown(p);
          }
          break;
        }
      }

      if (remove) {
        if (mesh) {
          this.scene.remove(mesh);
          disposeTree(mesh);
          this.projectileMeshes.delete(pr.id);
        }
        this.projectiles.splice(i, 1);
      }
    }
  }

  private spawnCrowdPickup(kind: PickupState['kind'], x: number, z: number): void {
    const id = `pickup_${this.entityIdCounter++}`;
    const pickup: PickupState = { id, kind, x, z, life: 16, bobPhase: 0 };
    this.pickups.push(pickup);

    const g = new THREE.Group();
    const color =
      kind === 'heal' ? 0x22c55e : kind === 'laurel' ? 0xfacc15 : kind === 'coins' ? 0xf59e0b : 0xf97316;
    const orb = new THREE.Mesh(
      kind === 'coins' ? new THREE.CylinderGeometry(0.42, 0.42, 0.22, 12) : new THREE.OctahedronGeometry(0.45, 0),
      new THREE.MeshStandardMaterial({ color, emissive: color, emissiveIntensity: 0.45, metalness: kind === 'coins' ? 0.8 : 0 })
    );
    orb.position.y = 0.65;
    const ring = new THREE.Mesh(
      new THREE.RingGeometry(0.55, 0.72, 18),
      new THREE.MeshBasicMaterial({ color, transparent: true, opacity: 0.65, side: THREE.DoubleSide })
    );
    ring.rotation.x = -Math.PI / 2;
    ring.position.y = 0.04;
    g.add(orb, ring);
    g.position.set(x, 0, z);
    this.pickupMeshes.set(id, g);
    this.scene.add(g);
  }

  private updatePickups(dt: number): void {
    for (let i = this.pickups.length - 1; i >= 0; i--) {
      const pk = this.pickups[i];
      pk.life -= dt;
      pk.bobPhase += dt * 4;
      const m = this.pickupMeshes.get(pk.id);
      if (m) {
        m.children[0].position.y = 0.65 + Math.sin(pk.bobPhase) * 0.16;
        m.children[0].rotation.y += dt * 2.5;
      }

      const d = Math.hypot(this.player.x - pk.x, this.player.z - pk.z);
      if (d < this.player.radius + 0.9) {
        if (pk.kind === 'heal') {
          this.healPlayer(35, 'CROWD ROAST +35 HP!');
        } else if (pk.kind === 'laurel') {
          this.awardXp(45);
          this.healPlayer(15, 'GOLDEN LAUREL!');
        } else if (pk.kind === 'coins') {
          const coins = this.awardDenarii(35);
          this.spawnFloatingText(
            this.player.x,
            2.2,
            this.player.z,
            `COIN PURSE +${coins} DENARII`,
            '#fbbf24',
            true
          );
        } else {
          this.addRage(50);
          this.spawnFloatingText(this.player.x, 2.2, this.player.z, 'ARENA FURY +50 RAGE!', '#fb923c', true);
        }
        if (m) {
          this.scene.remove(m);
          this.pickupMeshes.delete(pk.id);
        }
        this.pickups.splice(i, 1);
        continue;
      }

      if (pk.life <= 0) {
        if (m) {
          this.scene.remove(m);
          this.pickupMeshes.delete(pk.id);
        }
        this.pickups.splice(i, 1);
      }
    }
  }

  private spawnRagdoll(spawn: CorpseSpawn): void {
    // Cap the number of bodies: the oldest sleeps / fades first.
    if (this.ragdolls.length >= 18) {
      const oldest = this.ragdolls.shift();
      oldest?.dispose(this.scene);
    }
    this.ragdolls.push(
      new Ragdoll(spawn, this.scene, { friction: this.locDef.friction })
    );
  }

  private updateRagdolls(dt: number): void {
    if (!this.ragdolls.length) return;
    const obstacles = this.hazards.map((h) => ({ x: h.x, z: h.z, radius: h.radius }));
    const fighters = this.fighters
      .filter((f) => f.hp > 0)
      .map((f) => ({ x: f.x, z: f.z, radius: f.radius }));
    for (let i = this.ragdolls.length - 1; i >= 0; i--) {
      const rag = this.ragdolls[i];
      rag.step(Math.min(dt, 0.035), obstacles, this.ragdolls, fighters);
      if (rag.age > rag.maxAge - 2.5) {
        rag.fade(Math.max(0, (rag.maxAge - rag.age) / 2.5));
      }
      if (rag.age >= rag.maxAge) {
        rag.dispose(this.scene);
        this.ragdolls.splice(i, 1);
      }
    }
  }

  /** Ragdolls react to blasts, dashes and other bodies landing nearby. */
  public shockCorpses(x: number, z: number, radius: number, strength: number): void {
    for (const rag of this.ragdolls) rag.push(x, 1.2, z, radius, strength);
  }

  private cleanupDeadFighters(): void {
    for (let i = this.fighters.length - 1; i >= 0; i--) {
      const f = this.fighters[i];
      if (f.isPlayer || f.hp > 0) continue;

      // Death effects & rewards!
      this.spawnBurstParticles(f.x, 0.9, f.z, f.colorPrimary, 16);
      if (f.faction === 'enemy') {
        const byAlly = f.lastDamagedBy === 'conscript';
        this.progression.kills += 1;
        const prevStreak = this.killStreak;
        this.killStreak += 1;
        this.streakTimer = COMBO_WINDOW;
        this.comboFlash = 1;
        const renownMultiplier = comboMultiplier(this.killStreak);
        if (!byAlly) arenaAudio.playComboKill(this.killStreak);

        // Crossing into a new rampage tier: bullet-time, a power chord, a roar.
        const tierUp = crossedTier(prevStreak, this.killStreak);
        if (tierUp && !byAlly) {
          const tierIndex = comboState(this.killStreak).index;
          this.triggerSlowmo(0.5);
          this.hitstopTimer = Math.max(this.hitstopTimer, 0.06);
          this.shakeIntensity = Math.max(this.shakeIntensity, 0.4);
          arenaAudio.playRampage(tierIndex);
          arenaAudio.playCrowdCheer();
          this.addCrowdFavor(8);
          this.spawnShockwave(this.player.x, this.player.z, 5.5, parseInt(tierUp.color.slice(1), 16));
          this.spawnBurstParticles(this.player.x, 1.3, this.player.z, parseInt(tierUp.color.slice(1), 16), 26);
          this.pushBanner(tierUp.name, `${this.killStreak} KILL STREAK`, 'crimson');
        }
        const renownGain = Math.round(f.xpValue * renownMultiplier);
        this.progression.renown += renownGain;

        // Denarii: the crowd pays for blood. Ally kills pay half unless you share a Blood Pact.
        const denariiGain = this.awardDenarii(
          (f.denariiValue || f.xpValue * 0.42) *
            (1 + (renownMultiplier - 1) * 0.5) *
            (byAlly && !this.progression.passives.bloodPact ? 0.5 : 1)
        );

        // Boss down: the whole Colosseum erupts and the purse spills.
        if (f.isBoss) {
          this.bossKills += 1;
          if (this.bossId === f.id) this.bossId = null;
          this.progression.renown += 250;
          this.awardDenarii(60 + this.wave * 6);
          this.addCrowdFavor(35);
          this.shakeIntensity = 0.7;
          this.hitstopTimer = 0.12;
          this.triggerSlowmo(1.0);
          arenaAudio.playCrowdCheer();
          arenaAudio.playLevelUp();
          this.spawnShockwave(f.x, f.z, 9.5, 0xfacc15);
          this.spawnBurstParticles(f.x, 1.5, f.z, 0xfacc15, 34);
          for (let g = 0; g < 3; g++) {
            const ga = Math.random() * Math.PI * 2;
            this.spawnCrowdPickup(
              g === 0 ? 'fury' : g === 1 ? 'coins' : 'heal',
              f.x + Math.cos(ga) * 2.4,
              f.z + Math.sin(ga) * 2.4
            );
          }
          this.pushBanner(
            `${f.name.toUpperCase()} HAS FALLEN`,
            `Boss of Wave ${toRoman(this.wave)} slain • +250 Renown • the sand runs gold`,
            'gold'
          );
        }

        if (byAlly) {
          if (this.progression.passives.conscriptKillHeal > 0) {
            this.healPlayer(this.progression.passives.conscriptKillHeal, 'BLOOD PACT +HP');
          }
          this.awardXp(Math.round(f.xpValue * 0.75));
          this.addRage(4);
        } else {
          const healAmt = f.healValue + this.progression.passives.killHealBonus;
          this.healPlayer(healAmt, `+${healAmt} HP`);
          this.awardXp(f.xpValue);
          this.addRage(12);
        }
        this.addCrowdFavor(10);

        // Unending Wrath: kills feed the frenzy.
        if (this.player.berserkTimer > 0 && this.progression.passives.unendingWrath && this.berserkExtension < 4) {
          this.berserkExtension += 1;
          this.player.berserkTimer += 1;
        }

        this.spawnFloatingText(
          f.x,
          3.1,
          f.z,
          `+${denariiGain} DENARII • +${renownGain} RENOWN${renownMultiplier > 1 ? ` ×${renownMultiplier}` : ''}`,
          '#fde047'
        );

        if (this.killStreak > 0 && this.killStreak % 5 === 0) {
          this.crowdFavor = Math.min(100, this.crowdFavor + 15);
          this.spawnCrowdPickup(
            this.killStreak % 10 === 0 ? 'fury' : 'heal',
            this.player.x + (Math.random() - 0.5) * 5,
            this.player.z + (Math.random() - 0.5) * 5
          );
          this.spawnFloatingText(
            this.player.x,
            2.8,
            this.player.z,
            `${this.killStreak} KILL STREAK!`,
            '#fb923c',
            true
          );
          this.pushBanner(
            `${this.killStreak} GLADIATOR STREAK!`,
            `×${renownMultiplier} Renown — the crowd throws a gift!`,
            'gold'
          );
        }
      } else {
        // Defeated conscript drops bonus healing fruit
        this.spawnCrowdPickup('heal', f.x, f.z);
      }

      if (this.grabbedTarget && this.grabbedTarget.targetId === f.id) {
        this.grabbedTarget = null;
        this.grabTetherLine.visible = false;
        this.grabDropRing.visible = false;
      }

      const beam = this.beams.get(f.id);
      if (beam) this.beams.delete(f.id);

      // Death: hand the body to the PBD ragdoll solver, using the last hit direction.
      const spawn = corpseFromFighter(
        f,
        f.x - (f.vx || 0) * 0.1 - 0.01,
        f.z - (f.vz || 0) * 0.1 - 0.01,
        f.isBoss ? 18 : 10
      );
      spawn.impulseX = f.vx * 0.55 + (Math.random() - 0.5) * 3;
      spawn.impulseZ = f.vz * 0.55 + (Math.random() - 0.5) * 3;
      this.spawnRagdoll(spawn);
      this.pendingDeaths.push(spawn);

      const vis = this.fighterVisuals.get(f.id);
      if (vis) {
        this.scene.remove(vis.root);
        disposeTree(vis.root);
        this.fighterVisuals.delete(f.id);
      }
      this.fighters.splice(i, 1);
    }
  }

  private healPlayer(amount: number, label?: string): void {
    const before = this.player.hp;
    this.player.hp = Math.min(this.player.maxHp, this.player.hp + amount);
    const actual = Math.round(this.player.hp - before);
    arenaAudio.playHeal();
    if (label) {
      this.spawnFloatingText(
        this.player.x,
        2.3,
        this.player.z,
        actual > 0 && label.startsWith('+') ? `+${actual} HP` : label,
        '#4ade80'
      );
    }
  }

  private awardXp(xp: number): void {
    this.progression.xp += Math.round(xp * this.meta.xpMult);
    if (this.progression.xp >= this.progression.xpToNext) {
      this.progression.xp -= this.progression.xpToNext;
      this.progression.level += 1;
      // Slower, compounding glory curve: upgrades should feel earned.
      this.progression.xpToNext = getXpRequirement(this.progression.level);
      this.pendingLevelChoices = buildUpgradeChoices(this.progression);
      this.phase = 'level_up';
      this.lmbDown = false;
      this.rmbDown = false;
      this.player.blocking = false;
      if (this.grabbedTarget) this.releaseGrabbedTarget();
      arenaAudio.playLevelUp();
      this.emitHudSnapshot();
    }
  }

  private addCrowdFavor(amount: number): void {
    this.crowdFavor += amount;
    // Make nearby spectators bounce excitedly!
    for (const s of this.spectators) {
      if (Math.random() < 0.35) s.cheerBoost = 1.4;
    }
    if (this.crowdFavor >= 100) {
      this.crowdFavor -= 100;
      arenaAudio.playCrowdCheer();
      const ang = Math.random() * Math.PI * 2;
      const r = 4 + Math.random() * 8;
      const roll = Math.random();
      const kind = roll < 0.45 ? 'heal' : roll < 0.75 ? 'laurel' : 'coins';
      this.spawnCrowdPickup(kind, Math.cos(ang) * r, Math.sin(ang) * r);
      this.pushBanner('CROWD FAVOR GIFT!', 'The Colosseum throws a gift into the sand!', 'emerald');
    }
  }

  private triggerGameOver(): void {
    this.phase = 'game_over';
    this.lmbDown = false;
    this.rmbDown = false;
    this.grabKeyHeld = false;
    this.grabKeyPendingTimer = 0;
    this.player.blocking = false;
    if (this.grabbedTarget) this.cancelGrab();

    // Bank the run into permanent meta progression (Barracks power-ups).
    const earned = computeRunLaurels({
      wave: this.wave,
      kills: this.progression.kills,
      level: this.progression.level,
      renown: this.progression.renown,
      contracts: this.contractsCompleted,
      bossKills: this.bossKills,
      spectatorsTossed: this.progression.spectatorsTossed,
      backstabs: this.progression.backstabs,
      survivedSeconds: this.elapsedTime,
    });
    const locEarned = Math.round(earned * this.locDef.laurelMult);
    this.lastRunLaurels = locEarned;
    const save = recordLocationWave(loadMeta(), this.locDef.id, Math.max(0, this.wave - 1)).save;
    save.laurels += locEarned;
    save.totalLaurels += locEarned;
    save.runs += 1;
    save.bestWave = Math.max(save.bestWave, this.wave);
    save.bestKills = Math.max(save.bestKills, this.progression.kills);
    save.bossesSlain += this.bossKills;
    saveMeta(save);
    this.meta = computeMetaStats(save);

    arenaAudio.playWarHorn();
    this.emitHudSnapshot();
  }

  private syncFighterVisuals(dt: number): void {
    // Dim every rim light first; living heroes re-light themselves below.
    for (const hl of this.heroLights) hl.follow(hl.light.position.x, -50, hl.light.position.z, -1);
    for (const f of this.fighters) {
      const vis = this.fighterVisuals.get(f.id);
      if (!vis) continue;

      clearCastPose(vis);
      vis.root.position.set(f.x, f.y, f.z);
      vis.bodyGroup.rotation.y = f.facing;
      // Yaw first, then pitch/roll about the BODY's own axes — with the default XYZ order a
      // roll or forward lean tilted around the world X axis whenever the hero faced sideways.
      vis.bodyGroup.rotation.order = 'YXZ';
      vis.bodyGroup.rotation.x = 0;
      vis.bodyGroup.position.set(0, 0, 0);
      const anim = this.anims.get(f.id) ?? null;

      // Articulated walk cycle, cape/plume sway, hit flash, recoil
      animateRig(vis, f, dt, this.elapsedTime, { friction: this.locDef.friction });

      // Rim light per hero so they always read against the arena backdrop
      if (f.isPlayer && f.hp > 0) {
        const idx = this.playerFighters().indexOf(f);
        while (this.heroLights.length <= Math.max(0, idx)) {
          const L = normalizeLighting(this.locDef.lighting);
          this.heroLights.push(
            createHeroLight(
              this.scene,
              L.sunColor,
              THREE.MathUtils.clamp(1.8 + (1.6 - L.hemiIntensity) * 2, 1.8, 4.5),
              13
            )
          );
        }
        if (idx >= 0 && this.heroLights[idx]) {
          this.heroLights[idx].follow(
            f.x,
            f.y,
            f.z,
            f.berserkTimer > 0 ? 0.55 + Math.sin(this.elapsedTime * 12) * 0.3 : f.counterGlowTimer > 0 ? 0.8 : 0
          );
        }
      }

      // Footstep dust kicks up while running on loose ground
      const fSpeed = Math.hypot(f.vx, f.vz);
      if (f.y <= 0.05 && fSpeed > 3.2) {
        const key = `step_${f.id}`;
        const ready = (this.hazardTickTimers.get(key) || 0) <= this.elapsedTime;
        if (ready) {
          this.hazardTickTimers.set(key, this.elapsedTime + 0.22);
          const dustColor =
            this.locDef.id === 'danube' ? 0xdceef8 : this.locDef.id === 'germania' ? 0x6b5a3a : 0xc8a878;
          this.fx.dustPuff(f.x - Math.sin(f.facing) * 0.3, 0.1, f.z - Math.cos(f.facing) * 0.3, dustColor, 2, 0.5);
        }
      }
      if (f.dashActiveTimer > 0) {
        this.fx.dustPuff(f.x, 0.25, f.z, 0xfbbf24, 3, 1.1);
      }

      // Subtle tilt while moving/grabbed
      if (f.isGrabbed) {
        vis.bodyGroup.rotation.z = Math.sin(this.elapsedTime * 16) * 0.18;
      } else {
        vis.bodyGroup.rotation.z = 0;
      }

      // Shield blocking posture — only for the one-handed gladius build.
      if (f.isPlayer) {
        const hasShield = canUseShield(this.progression.equippedWeapon);
        vis.shieldGroup.visible = hasShield;
        if (hasShield) {
          // Shield bash: slam the scutum out in front of the body, then draw it back.
          const bashing = !!anim && anim.motionKind === 'special' && anim.motionSpecialId === 'shield_bash' && anim.motionTimer < 0.3;
          const targetShieldX = bashing ? 0.0 : f.blocking ? -0.14 : -0.56;
          const targetShieldZ = bashing ? 1.15 : f.blocking ? 0.64 : 0.28;
          const targetRotY = bashing || f.blocking ? Math.PI / 2 - 0.15 : 0;
          const shieldRate = bashing ? 34 : 18;
          vis.shieldGroup.position.x = THREE.MathUtils.lerp(vis.shieldGroup.position.x, targetShieldX, Math.min(1, dt * shieldRate));
          vis.shieldGroup.position.z = THREE.MathUtils.lerp(vis.shieldGroup.position.z, targetShieldZ, Math.min(1, dt * shieldRate));
          vis.shieldGroup.rotation.y = THREE.MathUtils.lerp(vis.shieldGroup.rotation.y, targetRotY, Math.min(1, dt * shieldRate));
        }

        // Roll / spear-charge / weapon-special body animation.
        let motion: MotionPose | null = null;
        if (!anim) motion = null;
        else if (anim.motionKind === 'roll') motion = sampleRoll(anim.motionTimer);
        else if (anim.motionKind === 'spear_charge') motion = sampleSpearCharge(anim.motionTimer);
        else if (anim.motionKind === 'special') motion = sampleSpecial(anim.motionSpecialId, anim.motionTimer);
        if (motion) {
          applyMotionPose(vis, motion);
          if (anim && anim.motionKind === 'roll') {
            this.fx.dustPuff(f.x, 0.18, f.z, 0xd6b27c, 1, 0.6);
          }
        }
      }

      // Weapon swing / windup pose — weapon-specific swing timelines for the heroes.
      if (anim && anim.swingTimer >= 0) {
        const pose = sampleSwing(anim.swingWeapon, anim.swingTimer);
        const flip = anim.swingWeapon === 'twin_blades' ? anim.swingComboFlip : 1;
        vis.weaponPivot.rotation.x = pose.pitch;
        vis.weaponPivot.rotation.y = pose.yaw * flip;
        vis.weaponPivot.rotation.z = pose.roll * flip;
        vis.hips.position.z = pose.lunge;
        vis.hips.rotation.y += pose.torso;
        if (vis.trail) {
          const tm = vis.trail.material as THREE.MeshBasicMaterial;
          tm.opacity = pose.trail * 0.32;
          vis.trail.visible = tm.opacity > 0.02;
        }
      } else if (f.windupTimer > 0) {
        const p = 1 - f.windupTimer / Math.max(0.01, f.windupTotal);
        vis.weaponPivot.rotation.x = -0.75 * p;
        vis.weaponPivot.rotation.y = -0.6 * p;
      } else {
        // Relax toward the weapon's rest stance (two-handed weapons keep their
        // across-the-body angle so both hands stay on the haft while idle).
        const rest = vis.restWeaponRot;
        vis.weaponPivot.rotation.x = THREE.MathUtils.lerp(vis.weaponPivot.rotation.x, rest.x, dt * 14);
        vis.weaponPivot.rotation.y = THREE.MathUtils.lerp(vis.weaponPivot.rotation.y, rest.y, dt * 14);
        vis.weaponPivot.rotation.z = THREE.MathUtils.lerp(vis.weaponPivot.rotation.z, rest.z, dt * 14);
        vis.hips.position.z = THREE.MathUtils.lerp(vis.hips.position.z, 0, dt * 10);
      }

      // Ability cast animation: whirlwind spins, war cry vaults, volley thrusts…
      if (anim?.finisher) {
        applyCastPose(vis, sampleFinisherPose(anim.finisher.beats, anim.finisher.t, anim.finisher.duration));
      } else if (anim?.cast) {
        applyCastPose(vis, sampleCast(anim.cast.id, anim.cast.t));
      }

      // Attack read-out. There is no ground telegraph any more: the enemy's WEAPON changes colour
      // while it winds up — green = this blow can be parried/countered, red = it cannot.
      const ringMat = vis.statusRing.material as THREE.MeshBasicMaterial;
      let auraIntensity = 1;

      if (f.windupTimer > 0) {
        if (f.faction === 'enemy') {
          const parryable = f.windupType === 'green' || (f.windupType === 'volley' && (f.volleyGreen ?? []).includes(true));
          const prog = 1 - f.windupTimer / Math.max(0.01, f.windupTotal);
          setWeaponTint(vis, parryable ? 'parry' : 'danger', prog, this.elapsedTime);
          auraIntensity = 1.7;
        }
      } else {
        setWeaponTint(vis, null);
        const berserkGlow = f.isPlayer && f.berserkTimer > 0;
        const rallyGlow = f.faction === 'conscript' && f.rallyTimer > 0;
        vis.weaponMesh.traverse((obj) => {
          if (obj instanceof THREE.Mesh && obj.material instanceof THREE.MeshStandardMaterial) {
            if (berserkGlow) {
              obj.material.emissive.setHex(0xff2d2d);
              obj.material.emissiveIntensity = 0.85;
            } else if (rallyGlow) {
              obj.material.emissive.setHex(0xc084fc);
              obj.material.emissiveIntensity = 0.6;
            } else {
              obj.material.emissiveIntensity = 0;
            }
          }
        });
        if (f.isPlayer) {
          if (berserkGlow) {
            ringMat.color.setHex(0xff3b1f);
            ringMat.opacity = 0.7 + Math.sin(this.elapsedTime * 16) * 0.3;
          } else {
            ringMat.color.setHex(
              f.counterGlowTimer > 0
                ? 0x22ff66
                : f.exhaustTimer > 0
                ? 0x78716c
                : (f.testudoTimer ?? 0) > 0
                ? 0x93c5fd
                : (f.thirstTimer ?? 0) > 0
                ? 0xef4444
                : f.warCryTimer > 0
                ? 0xfacc15
                : f.blocking
                ? 0x60a5fa
                : 0x38bdf8
            );
            ringMat.opacity = 0.85;
          }
        } else if (f.faction === 'conscript') {
          ringMat.color.setHex(rallyGlow ? 0xe879f9 : 0xc084fc);
          ringMat.opacity = rallyGlow ? 0.85 : 0.5;
        } else {
          // Elites glow in their affix colour; bosses burn gold so you can read the threat instantly.
          ringMat.color.setHex(
            f.isBoss
              ? 0xfacc15
              : f.affixes.length > 0
              ? AFFIXES[f.affixes[0]]?.colorHex ?? 0xef4444
              : 0xef4444
          );
          ringMat.opacity = f.isBoss ? 0.95 : f.affixes.length > 0 ? 0.78 : 0.48;
        }
      }

      // Gladiators carry a health (+ dash stamina) arc on the sand under their feet.
      if (f.isPlayer) {
        if (!vis.hpArc) {
          vis.hpArc = createHpArc(f.radius, f.id === 'player');
          vis.root.add(vis.hpArc.group);
        }
        let stamina: number | null = null;
        if (f.id === 'player') {
          const recharge =
            dashRechargeSeconds(weaponMobility(this.progression.equippedWeapon), this.progression.dashTier) *
            this.progression.passives.cooldownMult;
          stamina = staminaFraction(f.dashCharges, this.progression.dashMaxCharges, f.dashCooldown, recharge);
        }
        updateHpArc(vis.hpArc, f.hp / Math.max(1, f.maxHp), stamina, f.hp > 0);
      }

      // Elites & bosses wear an animated floor aura instead of the plain circle.
      syncAura(
        vis,
        auraSpecFor({ faction: f.faction, isBoss: f.isBoss, affixes: f.affixes, bossKind: f.bossKind }),
        f.radius,
        dt,
        auraIntensity
      );

      // Stun stars
      vis.stunGroup.visible = f.stunTimer > 0;
      if (f.stunTimer > 0) vis.stunGroup.rotation.y += dt * 5;

      // Elite / boss light columns so late waves read instantly from above
      const beamKey = f.isBoss ? 'boss' : f.affixes[0] || '';
      const existingBeam = this.beams.get(f.id);
      if (beamKey && !existingBeam) {
        const color = f.isBoss ? 0xfacc15 : AFFIXES[beamKey]?.colorHex ?? 0xef4444;
        const beam = createEliteBeam(color, f.isBoss);
        vis.root.add(beam);
        this.beams.set(f.id, beam);
      } else if (!beamKey && existingBeam) {
        vis.root.remove(existingBeam);
        this.beams.delete(f.id);
      }
      const beam = this.beams.get(f.id);
      if (beam) beam.rotation.y += dt * (f.isBoss ? 1.1 : 2.4);

      // Enemy overhead HP bar
      if (!f.isPlayer) {
        const ratio = Math.max(0.01, f.hp / Math.max(1, f.maxHp));
        vis.hpBarFill.scale.x = ratio;
        vis.hpBarFill.position.x = -(1 - ratio) * 0.59;
        // A gold bar tells the player this foe can be finished with a backstab.
        (vis.hpBarFill.material as THREE.MeshBasicMaterial).color.setHex(
          ratio < 0.22 ? 0xfacc15 : f.faction === 'conscript' ? 0xc084fc : 0xef4444
        );
        if (ratio < 0.22 && f.windupTimer <= 0) {
          ringMat.color.setHex(0xfacc15);
          ringMat.opacity = 0.55 + Math.sin(this.elapsedTime * 12) * 0.28;
        }
      }

      // Two-handed / dual grip: solve BOTH arms onto the haft after the weapon
      // pose is final, so the weapon is genuinely held in two hands every frame.
      if (vis.twoHanded) poseTwoHandedGrip(vis);
    }
  }

  private animateSpectators(dt: number): void {
    const t = this.elapsedTime;
    for (const s of this.spectators) {
      if (s.isGrabbed || s.isThrownToArena) continue;
      s.cheerBoost = Math.max(0, s.cheerBoost - dt);
      const m = this.spectatorMeshes.get(s.id);
      if (!m) continue;
      const bounceAmp = 0.08 + s.cheerBoost * 0.24;
      const freq = 3.5 + s.cheerBoost * 8.0;
      m.position.y = s.baseY + Math.abs(Math.sin(t * freq + s.bobPhase)) * bounceAmp;
    }
  }

  private animateBraziers(t: number): void {
    this.brazierFlames.forEach((fl, i) => {
      fl.scale.y = 0.9 + Math.sin(t * 14 + i * 2) * 0.22;
      fl.rotation.y += 0.05;
    });
    this.brazierLights.forEach((lt, i) => {
      lt.intensity = 6.0 + Math.sin(t * 12 + i * 1.7) * 1.8;
    });
  }

  private spawnSlashArcEffect(
    x: number,
    z: number,
    facing: number,
    range: number,
    arcDeg: number,
    colorHex: number
  ): void {
    // Additive crescent ribbon that sweeps outward, plus a spark rim along the arc
    this.fx.slash(x, z, facing, range, arcDeg, colorHex, 0.2);
    const rimCount = Math.max(6, Math.round(arcDeg / 14));
    for (let i = 0; i < rimCount; i++) {
      const a = facing - ((arcDeg * Math.PI) / 180) / 2 + ((arcDeg * Math.PI) / 180) * (i / (rimCount - 1));
      this.fx.spark(
        x + Math.sin(a) * range * 0.85,
        0.95,
        z + Math.cos(a) * range * 0.85,
        colorHex,
        1,
        0.55
      );
    }
    this.pipeline?.punch(0.22);
  }

  // Ring geometry is shared by every shockwave; only material colour and
  // transform change. This removes a geometry+material allocation per hit.
  private shockwaveGeo: THREE.RingGeometry | null = null;
  private boltGeo: THREE.CylinderGeometry | null = null;
  private shockwavePool: { mesh: THREE.Mesh; life: number; maxLife: number; maxScale: number }[] = [];

  // Fallen gladiators keep fighting gravity instead of vanishing instantly.
  private ragdolls: Ragdoll[] = [];
  private pendingDeaths: CorpseSpawn[] = [];

  private spawnShockwave(x: number, z: number, radius: number, colorHex: number): void {
    this.shockCorpses(x, z, radius * 1.2, 9);
    if (!this.shockwaveGeo) {
      this.shockwaveGeo = new THREE.RingGeometry(0.25, 0.55, 28);
      this.shockwaveGeo.rotateX(-Math.PI / 2);
    }
    let effect = this.shockwavePool.find((e) => e.life <= 0);
    if (!effect) {
      const mesh = new THREE.Mesh(
        this.shockwaveGeo,
        new THREE.MeshBasicMaterial({
          color: colorHex,
          transparent: true,
          opacity: 0.85,
          side: THREE.DoubleSide,
          depthWrite: false,
        })
      );
      effect = { mesh, life: 0, maxLife: 0.34, maxScale: radius * 1.8 };
      this.shockwavePool.push(effect);
      this.scene.add(mesh);
    }
    effect.mesh.position.set(x, 0.12, z);
    effect.mesh.visible = true;
    effect.mesh.scale.set(1, 1, 1);
    (effect.mesh.material as THREE.MeshBasicMaterial).color.setHex(colorHex);
    (effect.mesh.material as THREE.MeshBasicMaterial).opacity = 0.85;
    effect.life = 0.34;
    effect.maxLife = 0.34;
    effect.maxScale = radius * 1.8;
    this.shockwaves.push(effect);
  }

  private spawnBurstParticles(
    x: number,
    y: number,
    z: number,
    colorHex: number,
    count: number
  ): void {
    // Single pooled draw call instead of one mesh+material per shard
    this.fx.spark(x, y, z, colorHex, count, 1);
  }

  private updateEffects(dt: number): void {
    for (let i = this.shockwaves.length - 1; i >= 0; i--) {
      const s = this.shockwaves[i];
      s.life -= dt;
      const prog = 1 - Math.max(0, s.life) / s.maxLife;
      const sc = THREE.MathUtils.lerp(1, s.maxScale, prog);
      s.mesh.scale.set(sc, 1, sc);
      const mat = s.mesh.material as THREE.MeshBasicMaterial;
      mat.opacity = Math.max(0, (1 - prog) * 0.8);
      if (s.life <= 0) {
        // Return to the pool instead of destroying GPU resources each hit.
        s.mesh.visible = false;
        this.shockwaves.splice(i, 1);
      }
    }
  }

  private updateCamera(dt: number): void {
    const desiredX = this.player.x * 0.52;
    const desiredZ = this.player.z * 0.52;
    this.camTarget.x = THREE.MathUtils.lerp(this.camTarget.x, desiredX, Math.min(1, dt * 6));
    this.camTarget.z = THREE.MathUtils.lerp(this.camTarget.z, desiredZ, Math.min(1, dt * 6));

    let sx = 0;
    let sy = 0;
    if (this.shakeIntensity > 0.005) {
      const shakeScale = this.settings.screenShake ? 1 : 0;
      sx = (Math.random() - 0.5) * this.shakeIntensity * 1.4 * shakeScale;
      sy = (Math.random() - 0.5) * this.shakeIntensity * 1.4 * shakeScale;
      this.shakeIntensity *= Math.pow(0.002, dt);
    } else {
      this.shakeIntensity = 0;
    }

    const zoom = this.camZoom * this.cineZoom;
    this.camera.position.set(
      this.camTarget.x + sx,
      30.5 * zoom + sy,
      this.camTarget.z + 14.5 * zoom
    );
    this.camera.lookAt(this.camTarget.x, 0.5, this.camTarget.z - 0.8);
  }

  private projectToScreen(x: number, y: number, z: number): { x: number; y: number } {
    const v = new THREE.Vector3(x, y, z).project(this.camera);
    const rect = this.renderer.domElement.getBoundingClientRect();
    return {
      x: ((v.x + 1) * 0.5) * rect.width,
      y: ((-v.y + 1) * 0.5) * rect.height,
    };
  }

  private spawnFloatingText(
    x: number,
    y: number,
    z: number,
    text: string,
    color: string,
    large = false
  ): void {
    // "Damage numbers" option hides plain numeric popups while keeping event callouts.
    if (!this.settings.damageNumbers && !large && /^[-+]\d/.test(text)) return;
    // Rate-limit plain numbers: rapid weapons would otherwise stack dozens of labels.
    if (!large && /^-\d+$/.test(text)) {
      if (this.elapsedTime - this.lastDamageLabelTime < 0.085) return;
      this.lastDamageLabelTime = this.elapsedTime;
    }
    const localized = localizeLabel(text);
    const screen = this.projectToScreen(x, y, z);
    // Remote players receive world-space labels and project them with their own camera.
    if (this.netMode !== 'solo') {
      this.netLabels.push({
        id: this.labelCounter++,
        text: localized,
        color,
        x,
        y,
        z,
        large,
      });
    }
    this.callbacks.onFloatingLabel({
      id: this.labelIdCounter++,
      text: localized,
      color,
      screenX: screen.x,
      screenY: screen.y,
      large,
    });
  }

  private pushBanner(
    title: string,
    subtitle: string,
    tone: ArenaBanner['tone']
  ): void {
    const [lt, ls] = localizeBanner(title, subtitle);
    this.recentBanner = {
      id: this.bannerIdCounter++,
      title: lt,
      subtitle: ls || subtitle,
      tone,
    };
    this.bannerClearTimer = 3.2;
  }

  private emitHudSnapshot(): void {
    const tierDef = getThreatTierForTime(this.elapsedTime);
    const nextTier = getThreatTierForTime(this.elapsedTime + 999);
    let nextTierTime = 0;
    if (tierDef.tier < nextTier.tier) {
      const tiers = [0, 32, 70, 115, 165, 225];
      nextTierTime = tiers[tierDef.tier] || 0;
    }

    const wep = WEAPONS[this.progression.equippedWeapon];
    const bashMax = (canUseShield(this.progression.equippedWeapon)
      ? this.progression.shieldBashTier >= 3 ? 2.7 : 3.6
      : weaponSpecial(this.progression.equippedWeapon).cooldown) * this.progression.passives.cooldownMult;
    const dashMax = (this.progression.dashTier >= 3 ? 1.9 : 2.6) * this.progression.passives.cooldownMult;
    const eAb = this.progression.abilitySlots.e;
    const rAb = this.progression.abilitySlots.r;

    const unlockedEnemyAbilities: string[] = ['Green Counter Strike (18%)'];
    if (this.currentTier >= 2) unlockedEnemyAbilities.push('Agile Sidestep');
    if (this.currentTier >= 3) unlockedEnemyAbilities.push('Murmillo Bull Rush');
    if (this.currentTier >= 4) unlockedEnemyAbilities.push('Whirlwind & Snare Net');
    if (this.currentTier >= 5) unlockedEnemyAbilities.push('Champion Shockwave');

    const grabbing: GrabInfo | null = this.grabbedTarget
      ? {
          targetType: this.grabbedTarget.targetType,
          targetId: this.grabbedTarget.targetId,
          label: this.grabbedTarget.label,
          overArena: this.grabbedTarget.overArena,
        }
      : null;

    const bossFighter = this.bossId
      ? this.fighters.find((f) => f.id === this.bossId && f.hp > 0)
      : undefined;
    const aliveEnemies = this.fighters.filter((f) => f.faction === 'enemy' && f.hp > 0).length;
    const weaponReach = WEAPONS[this.progression.equippedWeapon].range;
    const backstabReady = this.fighters.some(
      (f) =>
        f.faction === 'enemy' &&
        f.hp > 0 &&
        !f.isGrabbed &&
        Math.hypot(f.x - this.player.x, f.z - this.player.z) <= weaponReach + f.radius &&
        isBackstab(this.player.x, this.player.z, f.x, f.z, f.facing)
    );

    const nearestSpectator = findNearestSpectator(this.player.x, this.player.z, this.spectators, SUMMON_RANGE);
    let summonPrompt: SummonPromptInfo | null = null;
    if (nearestSpectator) {
      const cost = this.summonCostFor(nearestSpectator.spectator.role);
      summonPrompt = {
        spectatorId: nearestSpectator.spectator.id,
        roleName: SPECTATOR_ROLES[nearestSpectator.spectator.role].name,
        cost,
        affordable: this.progression.denarii >= cost,
        distance: nearestSpectator.distance,
      };
    }
    const nearestGrabbable = findNearestFighter(
      this.player.x,
      this.player.z,
      this.fighters,
      this.grabRange,
      (f) => !f.isPlayer && f.hp > 0 && !f.isGrabbed
    );

    this.callbacks.onHudUpdate({
      phase: this.phase,
      tutorial: this.tutorial ? this.tutorial.view(getLang()) : null,
      finisher: this.finisherHud(),
      elapsedTime: this.elapsedTime,
      backstabReady,
      denarii: this.progression.denarii,
      rage: this.rage,
      rageMax: RAGE_MAX,
      berserkActive: this.player.berserkTimer > 0,
      berserkTimer: this.player.berserkTimer,
      berserkDuration: BERSERK_BASE_DURATION + this.progression.passives.berserkDurationBonus + this.berserkExtension,
      exhausted: this.player.exhaustTimer > 0,
      grabCooldown: this.grabCooldown,
      grabCooldownMax: GRAB_COOLDOWN * this.progression.passives.grabCooldownMult,
      shoveCooldown: this.shoveCooldown,
      shoveCooldownMax: SHOVE_COOLDOWN * this.progression.passives.grabCooldownMult,
      grabPrompt: nearestGrabbable ? nearestGrabbable.name : null,
      summonPrompt,
      rallyActive: this.fighters.some((f) => f.faction === 'conscript' && f.hp > 0 && f.rallyTimer > 0),
      summonDiscountActive: this.summonDiscountTimer > 0,
      wave: {
        wave: this.wave,
        title: this.waveCfg.title,
        kind: this.waveCfg.kind,
        duration: this.waveCfg.duration,
        timeLeft: Math.max(0, this.waveTimer),
        budgetLeft: this.waveBudgetLeft,
        alive: aliveEnemies,
        maxAlive: this.waveCfg.maxAlive,
        unlockedAffixes: getWaveAffixPool(this.wave),
      },
      boss: bossFighter
        ? {
            name: bossFighter.name,
            hp: Math.max(0, Math.round(bossFighter.hp)),
            maxHp: bossFighter.maxHp,
            affixes: bossFighter.affixes.map((a) => AFFIXES[a]?.name || a),
            kind: bossFighter.bossKind ?? null,
            finisherArmed: Boolean(bossFighter.finisherArmed),
          }
        : null,
      bossKills: this.bossKills,
      reviveCharges: this.reviveCharges,
      runLaurels:
        this.phase === 'game_over'
          ? this.lastRunLaurels
          : computeRunLaurels({
              wave: this.wave,
              kills: this.progression.kills,
              level: this.progression.level,
              renown: this.progression.renown,
              contracts: this.contractsCompleted,
              bossKills: this.bossKills,
              spectatorsTossed: this.progression.spectatorsTossed,
              backstabs: this.progression.backstabs,
              survivedSeconds: this.elapsedTime,
            }),
      regenPerSec: this.meta.regenPerSec,
      locationId: this.locDef.id,
      locationGoal: this.locDef.goalWave,
      locationConquered: this.locationConqueredThisRun || this.locationAlreadyConquered,
      threatTier: tierDef.tier,
      threatTitle: tierDef.title,
      nextTierTime,
      unlockedEnemyAbilities,
      crowdFavor: Math.round(this.crowdFavor),
      hp: Math.max(0, Math.round(this.player.hp)),
      maxHp: this.player.maxHp,
      xp: this.progression.xp,
      xpToNext: this.progression.xpToNext,
      level: this.progression.level,
      kills: this.progression.kills,
      greenCounters: this.progression.greenCounters,
      wallSlams: this.progression.wallSlams,
      backstabs: this.progression.backstabs,
      brazierSlams: this.progression.brazierSlams,
      spectatorsTossed: this.progression.spectatorsTossed,
      renown: this.progression.renown,
      killStreak: this.killStreak,
      renownMultiplier: comboMultiplier(this.killStreak),
      combo: (() => {
        const cs = comboState(this.killStreak);
        return {
          tierId: cs.tier?.id ?? null,
          tierIndex: cs.index,
          color: cs.tier?.color ?? '#fbbf24',
          glow: cs.tier?.glow ?? 'rgba(251,191,36,0.5)',
          decay: Math.max(0, Math.min(1, this.streakTimer / COMBO_WINDOW)),
          toNext: cs.toNext,
          flash: this.comboFlash,
        };
      })(),
      slowmoActive: this.slowmoTimer > 0,
      contractsCompleted: this.contractsCompleted,
      challenge: this.getContractInfo(),
      activeEnemies: aliveEnemies,
      activeConscripts: this.fighters.filter((f) => f.faction === 'conscript' && f.hp > 0).length,
      mouseMode: this.mouseMode,
      grabbing,
      hoverTarget: this.hoverTarget,
      equippedWeapon: this.progression.equippedWeapon,
      weaponCombat: (() => {
        const w = WEAPONS[this.progression.equippedWeapon];
        return {
          grip: w.grip,
          specialName: w.special.name,
          specialShort: w.special.shortLabel,
          specialId: w.special.id,
          mobility: w.mobility,
          guardName: w.guardName,
        };
      })(),
      unlockedWeapons: [...this.progression.unlockedWeapons],
      weaponRanks: { ...this.progression.weaponRanks },
      blocking: this.player.blocking,
      warCryActive: this.player.warCryTimer > 0,
      shieldBashTier: this.progression.shieldBashTier,
      dashTier: this.progression.dashTier,
      dashCharges: this.player.dashCharges,
      dashMaxCharges: this.progression.dashMaxCharges,
      cooldowns: {
        attack: this.player.attackCooldown,
        attackMax: wep.cooldown,
        bash: this.player.bashCooldown,
        bashMax,
        dash: this.player.dashCooldown,
        dashMax,
        abilityE: this.player.abilityECooldown,
        abilityEMax: eAb ? ABILITY_META[eAb].cooldown * this.progression.passives.cooldownMult : 1,
        abilityR: this.player.abilityRCooldown,
        abilityRMax: rAb ? ABILITY_META[rAb].cooldown * this.progression.passives.cooldownMult : 1,
      },
      abilitySlots: { ...this.progression.abilitySlots },
      muted: arenaAudio.muted,
      pendingLevelChoices: this.pendingLevelChoices,
      recentBanner: this.recentBanner,
    });
  }
}
