import type { TutorialView } from './tutorial';

export type WeaponId = 'gladius' | 'trident' | 'twin_blades' | 'war_hammer' | 'great_falx';

export type AbilityId =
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

export type SpectatorRole = 'pleb' | 'senator' | 'veteran' | 'praetorian' | 'champion';

export type EnemyArchetype =
  | 'pit_fighter'
  | 'skirmisher'
  | 'murmillo'
  | 'retiarius'
  | 'champion'
  | 'sagittarius'
  | 'conscript_pleb'
  | 'conscript_veteran'
  | 'conscript_senator'
  | 'conscript_praetorian'
  | 'conscript_champion';

export type BossKindId = 'warlord' | 'dune_tyrant' | 'storm_chief' | 'frost_jarl' | 'cinder_colossus';

export type GamePhase = 'title' | 'playing' | 'level_up' | 'paused' | 'game_over';

export type MouseMode = 'attack' | 'grab';

export type WeaponGrip = 'shield' | 'two_hand' | 'dual';
export type WeaponSpecialId =
  | 'shield_bash'
  | 'spear_sweep'
  | 'blade_flurry'
  | 'quake_slam'
  | 'reaper_sweep';
export type WeaponMobility = 'roll' | 'spear_charge';

export interface WeaponSpecialDef {
  id: WeaponSpecialId;
  name: string;
  shortLabel: string;
  description: string;
  cooldown: number;
  color: string;
  radius: number;
  arcDeg: number;
  damageMult: number;
  shoveForce: number;
  stun: number;
  bleed: number;
}

export interface WeaponDef {
  id: WeaponId;
  name: string;
  latinTitle: string;
  description: string;
  advantage: string;
  /** Only one-handed shield weapons may raise a scutum. */
  grip: WeaponGrip;
  /** SHIFT behaviour: a lateral combat roll, or a piercing spear charge. */
  mobility: WeaponMobility;
  special: WeaponSpecialDef;
  guardName: string;
  damage: number;
  range: number;
  arcDeg: number; // 360 for full cleave, narrower for thrust
  cooldown: number;
  shoveForce: number;
  critChance: number;
  pierce: boolean;
  bleedDps: number;
  moveSpeedBonus: number;
  colorHex: string;
  accentHex: number;
}

export interface UpgradeOption {
  id: string;
  category: 'weapon' | 'shield_bash' | 'dash' | 'counter' | 'ability' | 'passive' | 'conscript' | 'berserk';
  title: string;
  subtitle: string;
  description: string;
  badge: string;
  accentColor: string;
  weaponId?: WeaponId;
  abilityId?: AbilityId;
  maxStacks?: number;
}

export interface PlayerProgression {
  level: number;
  xp: number;
  xpToNext: number;
  kills: number;
  greenCounters: number;
  wallSlams: number;
  backstabs: number;
  brazierSlams: number;
  spectatorsTossed: number;
  renown: number;
  denarii: number;
  unlockedWeapons: WeaponId[];
  equippedWeapon: WeaponId;
  weaponRanks: Record<WeaponId, number>;
  shieldBashTier: number; // 0 = base shove, 1 = 1.5s stun, 2 = 2.4s stun + wider, 3 = seismic shockwave
  dashTier: number; // 0 = base, 1+ = extra damage, charges, flame trail
  dashMaxCharges: number;
  counterTier: number; // empowers green counter-attack
  unlockedAbilities: AbilityId[];
  abilitySlots: {
    e: AbilityId | null;
    r: AbilityId | null;
  };
  passives: {
    bonusMaxHp: number;
    killHealBonus: number;
    damageMult: number;
    shoveMult: number;
    moveSpeedMult: number;
    lifestealPct: number;
    cooldownMult: number;
    backstabBonus: number;
    // Drafted spectator (ally) perks
    conscriptPowerMult: number;
    summonCostMult: number;
    conscriptKillHeal: number;
    conscriptLifesteal: number;
    bloodPact: boolean;
    conscriptDiscipline: boolean;
    // Berserk perks
    rageGainMult: number;
    berserkDurationBonus: number;
    berserkBuffsAllies: boolean;
    unendingWrath: boolean;
    // Shove & Grab perks
    grabCooldownMult: number;
    shoveDamageMult: number;
    /** Weapon-specific Q special damage multiplier. */
    specialMult: number;
  };
  appliedUpgradeIds: Record<string, number>;
}

export interface Vec2 {
  x: number;
  z: number;
}

export interface FighterState {
  id: string;
  isPlayer: boolean;
  faction: 'player' | 'enemy' | 'conscript';
  archetype: EnemyArchetype | 'player';
  name: string;
  x: number;
  y: number;
  z: number;
  vx: number;
  vy: number;
  vz: number;
  radius: number;
  mass: number;
  facing: number; // radians
  hp: number;
  maxHp: number;
  damage: number;
  moveSpeed: number;
  shielded: boolean;
  // Per-enemy wave tuning (optional, set by the spawner)
  greenChance?: number;
  attackSpeedMult?: number;
  // Combat states
  attackCooldown: number;
  windupTimer: number;
  windupTotal: number;
  windupType: 'none' | 'normal' | 'green' | 'rush' | 'whirlwind' | 'slam' | 'net' | 'volley' | 'cast';
  pendingAttackRange: number;
  pendingAttackArc: number;
  /** Pre-rolled GREEN flags for a Sagittarius volley (drives the telegraph). */
  volleyGreen?: boolean[];
  /** Which firing mode the archer's current attack uses. */
  volleyMode?: 'single' | 'multi';
  /** Boss signature attack queued behind a 'cast' windup. */
  pendingBossSpecial?: string;
  /** Tutorial actors: a passive training dummy or a sparring partner with scripted attacks. */
  tutorialRole?: 'dummy' | 'sparring';
  pendingDashTargetX: number;
  pendingDashTargetZ: number;
  stunTimer: number;
  slowTimer: number;
  bleedTimer: number;
  bleedDps: number;
  invulnTimer: number;
  blocking: boolean;
  blockStartTimer: number; // tracks recent block press for crisp parry feel
  bashCooldown: number;
  dashCooldown: number;
  dashCharges: number;
  dashActiveTimer: number;
  dashHitIds: Set<string>;
  abilityECooldown: number;
  abilityRCooldown: number;
  warCryTimer: number;
  /** Testudo Formation: remaining seconds of heavy damage reduction. */
  testudoTimer?: number;
  /** Gladiator's Thirst: remaining seconds of bonus lifesteal. */
  thirstTimer?: number;
  comboStep: number;
  // AI fields
  aiOrbitDir: number; // -1 or 1
  aiStrafeTimer: number;
  aiDodgeCooldown: number;
  aiAbilityCooldown: number;
  // Grab physics
  isGrabbed: boolean;
  grabThrowArmed: boolean;
  lastShovedByPlayerTimer: number;
  // Visual flash
  hitFlashTimer: number;
  counterGlowTimer: number;
  // Ally rally buff / player berserk state
  rallyTimer: number;
  berserkTimer: number;
  exhaustTimer: number;
  // When shoved/thrown by the player, the first body this fighter crashes into is damaged & slowed
  shoveImpactArmed: boolean;
  taunt: boolean;
  // Wave-scaled elite modifiers
  affixes: string[];
  isBoss: boolean;
  bossKind?: BossKindId | null;
  finisherArmed?: boolean;
  enraged?: boolean;
  bossPatternIdx?: number;
  stunResist: boolean;
  burning: boolean;
  denariiValue: number;
  lastDamagedBy: 'player' | 'conscript' | 'other';
  xpValue: number;
  healValue: number;
  colorPrimary: number;
  colorPlume: number;
  scale: number;
}

export interface SpectatorState {
  id: string;
  x: number;
  y: number;
  z: number;
  baseX: number;
  baseY: number;
  baseZ: number;
  tierIndex: number;
  angle: number;
  seatRadius: number;
  role: SpectatorRole;
  tunicColor: number;
  accentColor: number;
  bobPhase: number;
  cheerBoost: number;
  isGrabbed: boolean;
  isThrownToArena: boolean;
  vx: number;
  vy: number;
  vz: number;
  radius: number;
}

export interface ProjectileState {
  id: string;
  ownerFaction: 'player' | 'enemy';
  kind: 'pilum' | 'net' | 'arrow';
  /** GREEN arrows can be blocked and reflected into nearby enemies. */
  isGreen?: boolean;
  /** Number of remaining ricochets after a reflect. */
  ricochetLeft?: number;
  reflected?: boolean;
  x: number;
  y: number;
  z: number;
  vx: number;
  vz: number;
  radius: number;
  damage: number;
  shoveForce: number;
  life: number;
  hitIds: Set<string>;
  /** Extra enemies a pilum may skewer after its first hit. */
  pierceLeft?: number;
}

export interface PickupState {
  id: string;
  kind: 'heal' | 'laurel' | 'fury' | 'coins';
  x: number;
  z: number;
  life: number;
  bobPhase: number;
}

export interface ArenaHazard {
  id: string;
  kind: 'brazier' | 'spike_pillar' | 'bonfire' | 'pillar' | 'quicksand' | 'icehole' | 'lava';
  x: number;
  z: number;
  radius: number;
  damage: number;
}

export interface GrabInfo {
  targetType: 'fighter' | 'spectator';
  targetId: string;
  label: string;
  overArena: boolean;
}

export interface HoverTargetInfo {
  targetType: 'fighter' | 'spectator';
  targetId: string;
  label: string;
  screenX: number;
  screenY: number;
  inRange: boolean;
  distance: number;
  cost?: number;
  affordable?: boolean;
}

export interface SummonPromptInfo {
  spectatorId: string;
  roleName: string;
  cost: number;
  affordable: boolean;
  distance: number;
}

export interface ArenaContractInfo {
  id: string;
  title: string;
  description: string;
  progress: number;
  target: number;
  rewardLabel: string;
  accentColor: string;
}

export type ContractMetric =
  | 'kills'
  | 'backstabs'
  | 'greenCounters'
  | 'wallSlams'
  | 'spectatorsTossed'
  | 'brazierSlams';

export interface ArenaContractDef {
  id: string;
  title: string;
  description: string;
  metric: ContractMetric;
  baseTarget: number;
  rewardLabel: string;
  accentColor: string;
}

export interface FloatingLabel {
  id: number;
  text: string;
  color: string;
  screenX: number;
  screenY: number;
  large?: boolean;
}

export interface ArenaBanner {
  id: number;
  title: string;
  subtitle: string;
  tone: 'emerald' | 'gold' | 'crimson' | 'cyan';
}

export interface BossSnapshot {
  name: string;
  hp: number;
  maxHp: number;
  affixes: string[];
  kind?: BossKindId | null;
  finisherArmed?: boolean;
}

export interface WaveSnapshot {
  wave: number;
  title: string;
  kind: string;
  duration: number;
  timeLeft: number;
  budgetLeft: number;
  alive: number;
  maxAlive: number;
  unlockedAffixes: string[];
}

export interface HudSnapshot {
  /** Present only during the training level: the current popup / task. */
  tutorial?: TutorialView | null;
  /** The Finish button: present only while a weakened boss can be (almost) finished. */
  finisher?: { inRange: boolean } | null;
  phase: GamePhase;
  elapsedTime: number;
  threatTier: number;
  threatTitle: string;
  nextTierTime: number;
  unlockedEnemyAbilities: string[];
  crowdFavor: number; // 0..100
  hp: number;
  maxHp: number;
  xp: number;
  xpToNext: number;
  level: number;
  kills: number;
  greenCounters: number;
  wallSlams: number;
  backstabs: number;
  brazierSlams: number;
  spectatorsTossed: number;
  renown: number;
  killStreak: number;
  renownMultiplier: number;
  /** Rampage combo presentation. */
  combo: {
    tierId: string | null;
    tierIndex: number;
    color: string;
    glow: string;
    /** 0..1 decay of the streak window (urgency bar). */
    decay: number;
    /** 0..1 progress toward the next tier. */
    toNext: number;
    /** 0..1 pulse that spikes on each kill. */
    flash: number;
  };
  slowmoActive: boolean;
  contractsCompleted: number;
  challenge: ArenaContractInfo | null;
  backstabReady: boolean;
  denarii: number;
  rage: number;
  rageMax: number;
  berserkActive: boolean;
  berserkTimer: number;
  berserkDuration: number;
  exhausted: boolean;
  grabCooldown: number;
  grabCooldownMax: number;
  shoveCooldown: number;
  shoveCooldownMax: number;
  grabPrompt: string | null;
  summonPrompt: SummonPromptInfo | null;
  rallyActive: boolean;
  summonDiscountActive: boolean;
  wave: WaveSnapshot;
  boss: BossSnapshot | null;
  bossKills: number;
  reviveCharges: number;
  runLaurels: number;
  regenPerSec: number;
  locationId: string;
  locationGoal: number;
  locationConquered: boolean;
  activeEnemies: number;
  activeConscripts: number;
  mouseMode: MouseMode;
  grabbing: GrabInfo | null;
  hoverTarget: HoverTargetInfo | null;
  equippedWeapon: WeaponId;
  /** Weapons determine which actions exist (shield vs. guard / Q / SHIFT). */
  weaponCombat: {
    grip: WeaponGrip;
    specialName: string;
    specialShort: string;
    specialId: WeaponSpecialId;
    mobility: WeaponMobility;
    guardName: string;
  };
  unlockedWeapons: WeaponId[];
  weaponRanks: Record<WeaponId, number>;
  blocking: boolean;
  warCryActive: boolean;
  shieldBashTier: number;
  dashTier: number;
  dashCharges: number;
  dashMaxCharges: number;
  cooldowns: {
    attack: number;
    attackMax: number;
    bash: number;
    bashMax: number;
    dash: number;
    dashMax: number;
    abilityE: number;
    abilityEMax: number;
    abilityR: number;
    abilityRMax: number;
  };
  abilitySlots: {
    e: AbilityId | null;
    r: AbilityId | null;
  };
  muted: boolean;
  pendingLevelChoices: UpgradeOption[];
  recentBanner: ArenaBanner | null;
}
