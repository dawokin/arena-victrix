import {
  AbilityId,
  ArenaContractDef,
  EnemyArchetype,
  PlayerProgression,
  SpectatorRole,
  UpgradeOption,
  WeaponDef,
  WeaponId,
} from './types';

export const BERSERK_BASE_DURATION = 8;
export const RAGE_MAX = 100;

export interface SpectatorRoleDef {
  role: SpectatorRole;
  name: string;
  shortName: string;
  cost: number;
  hp: number;
  damage: number;
  moveSpeed: number;
  shielded: boolean;
  taunt: boolean;
  scale: number;
  radius: number;
  mass: number;
  xpValue: number;
  healValue: number;
  tunicColor: number;
  accentColor: number;
  crowdWeight: number;
  description: string;
  archetype: EnemyArchetype;
}

/**
 * The crowd is a market: cheap bodies or expensive killers. Costs are paid in Denarii.
 */
export const SPECTATOR_ROLES: Record<SpectatorRole, SpectatorRoleDef> = {
  pleb: {
    role: 'pleb',
    name: 'Citizen Volunteer',
    shortName: 'Citizen',
    cost: 15,
    hp: 60,
    damage: 9,
    moveSpeed: 6.3,
    shielded: false,
    taunt: false,
    scale: 0.94,
    radius: 0.7,
    mass: 0.85,
    xpValue: 18,
    healValue: 10,
    tunicColor: 0xd6d3d1,
    accentColor: 0x78350f,
    crowdWeight: 48,
    description: 'Cheap and eager. Fragile, but numbers win brawls.',
    archetype: 'conscript_pleb',
  },
  senator: {
    role: 'senator',
    name: 'Senator',
    shortName: 'Senator',
    cost: 25,
    hp: 80,
    damage: 8,
    moveSpeed: 4.9,
    shielded: false,
    taunt: true,
    scale: 0.98,
    radius: 0.74,
    mass: 0.95,
    xpValue: 24,
    healValue: 12,
    tunicColor: 0xfef9c3,
    accentColor: 0x9333ea,
    crowdWeight: 10,
    description: 'Weak sword, loud mouth: enemies swarm him. The crowd adores it (+25 Favor).',
    archetype: 'conscript_senator',
  },
  veteran: {
    role: 'veteran',
    name: 'Legion Veteran',
    shortName: 'Veteran',
    cost: 40,
    hp: 135,
    damage: 18,
    moveSpeed: 5.7,
    shielded: true,
    taunt: false,
    scale: 1.05,
    radius: 0.82,
    mass: 1.25,
    xpValue: 34,
    healValue: 16,
    tunicColor: 0x991b1b,
    accentColor: 0xf59e0b,
    crowdWeight: 22,
    description: 'Retired legionary with a scutum. Reliable frontline.',
    archetype: 'conscript_veteran',
  },
  praetorian: {
    role: 'praetorian',
    name: 'Praetorian Guard',
    shortName: 'Praetorian',
    cost: 70,
    hp: 200,
    damage: 25,
    moveSpeed: 5.5,
    shielded: true,
    taunt: false,
    scale: 1.12,
    radius: 0.9,
    mass: 1.5,
    xpValue: 48,
    healValue: 20,
    tunicColor: 0x111827,
    accentColor: 0xfacc15,
    crowdWeight: 13,
    description: 'Imperial bodyguard. Heavy armor, crushing strikes.',
    archetype: 'conscript_praetorian',
  },
  champion: {
    role: 'champion',
    name: 'Rudiarius Champion',
    shortName: 'Champion',
    cost: 110,
    hp: 270,
    damage: 34,
    moveSpeed: 6.1,
    shielded: false,
    taunt: false,
    scale: 1.2,
    radius: 0.95,
    mass: 1.6,
    xpValue: 70,
    healValue: 26,
    tunicColor: 0x1e293b,
    accentColor: 0xf472b6,
    crowdWeight: 7,
    description: 'A freed champion watching from the stands. Rare, lethal, expensive.',
    archetype: 'conscript_champion',
  },
};

export function pickSpectatorRole(roll: number): SpectatorRole {
  const roles = Object.values(SPECTATOR_ROLES);
  const total = roles.reduce((sum, r) => sum + r.crowdWeight, 0);
  let cursor = Math.max(0, Math.min(0.9999, roll)) * total;
  for (const def of roles) {
    cursor -= def.crowdWeight;
    if (cursor < 0) return def.role;
  }
  return 'pleb';
}

export function getSummonCost(role: SpectatorRole, prog: PlayerProgression, discountMult = 1): number {
  return Math.max(5, Math.round(SPECTATOR_ROLES[role].cost * prog.passives.summonCostMult * discountMult));
}

/**
 * Deliberately slower glory curve: each level demands substantially more kills.
 * Level 1 starts at 130 XP (around 5 early kills), then compounds by ~1.32x + 40.
 */
export function getXpRequirement(level: number): number {
  let requirement = 130;
  for (let i = 1; i < level; i++) {
    requirement = Math.round(requirement * 1.32 + 40);
  }
  return requirement;
}

export const ARENA_CONTRACTS: ArenaContractDef[] = [
  {
    id: 'contract_backstab',
    title: 'Dagger in the Dark',
    description: 'Strike gladiators from behind for backstab damage.',
    metric: 'backstabs',
    baseTarget: 2,
    rewardLabel: '30 HP • 55 Glory • 60 Denarii • +150 Renown',
    accentColor: '#f472b6',
  },
  {
    id: 'contract_wall',
    title: 'Into the Stone',
    description: 'Shove gladiators into the Colosseum wall.',
    metric: 'wallSlams',
    baseTarget: 2,
    rewardLabel: '30 HP • 55 Glory • 60 Denarii • +150 Renown',
    accentColor: '#fb923c',
  },
  {
    id: 'contract_parry',
    title: 'Emerald Discipline',
    description: 'Block enemy GREEN attacks to unleash counters.',
    metric: 'greenCounters',
    baseTarget: 2,
    rewardLabel: '30 HP • 55 Glory • 60 Denarii • +150 Renown',
    accentColor: '#22c55e',
  },
  {
    id: 'contract_brazier',
    title: 'Trial by Fire',
    description: 'Shove a gladiator into a burning brazier.',
    metric: 'brazierSlams',
    baseTarget: 1,
    rewardLabel: '30 HP • 55 Glory • 60 Denarii • +150 Renown',
    accentColor: '#f97316',
  },
  {
    id: 'contract_toss',
    title: 'Bread & Circuses',
    description: 'Grab a spectator and throw them into the arena.',
    metric: 'spectatorsTossed',
    baseTarget: 1,
    rewardLabel: '30 HP • 55 Glory • 60 Denarii • +150 Renown',
    accentColor: '#c084fc',
  },
  {
    id: 'contract_kills',
    title: 'The Crowd Thirsts',
    description: 'Defeat gladiators in the sand.',
    metric: 'kills',
    baseTarget: 5,
    rewardLabel: '30 HP • 55 Glory • 60 Denarii • +150 Renown',
    accentColor: '#facc15',
  },
];

export const WEAPONS: Record<WeaponId, WeaponDef> = {
  gladius: {
    id: 'gladius',
    name: 'Legionary Gladius',
    latinTitle: 'Gladius Hispaniensis',
    description: 'Balanced legionary short-sword built for crisp parries and steady three-hit combos.',
    advantage: 'Only weapon that keeps the Scutum: Shield Block & Shield Bash.',
    grip: 'shield',
    mobility: 'roll',
    guardName: 'Scutum Block',
    special: {
      id: 'shield_bash', name: 'Shield Bash', shortLabel: 'Bash',
      description: 'Slam the scutum into foes: knockback, and with upgrades a stun or seismic wave.',
      cooldown: 3.6, color: '#60a5fa', radius: 3.4, arcDeg: 130,
      damageMult: 0.45, shoveForce: 19, stun: 0, bleed: 0,
    },
    damage: 24, range: 3.1, arcDeg: 115, cooldown: 0.36,
    shoveForce: 8.5, critChance: 0.14, pierce: false, bleedDps: 0, moveSpeedBonus: 0.04,
    colorHex: '#e2e8f0', accentHex: 0xe2e8f0,
  },
  // Hasta: a true one-piece spear (not a fisherman's fork). Two-handed, no shield.
  trident: {
    id: 'trident',
    name: 'Hasta Spear',
    latinTitle: 'Hasta Longa',
    description: 'Long two-handed thrusting spear with a leaf blade and bronze butt-spike.',
    advantage: 'Longest reach (4.8m); SHIFT becomes a piercing Spear Charge that skewers a whole line.',
    grip: 'two_hand',
    mobility: 'spear_charge',
    guardName: 'Spear Guard',
    special: {
      id: 'spear_sweep', name: 'Spear Sweep', shortLabel: 'Sweep',
      description: 'Sweep the haft in a wide circle, shoving every foe back and opening their guard.',
      cooldown: 4.2, color: '#38bdf8', radius: 4.6, arcDeg: 300,
      damageMult: 0.8, shoveForce: 17, stun: 0.5, bleed: 0,
    },
    damage: 27, range: 4.8, arcDeg: 48, cooldown: 0.44,
    shoveForce: 11.5, critChance: 0.18, pierce: true, bleedDps: 0, moveSpeedBonus: 0.08,
    colorHex: '#38bdf8', accentHex: 0x38bdf8,
  },
  twin_blades: {
    id: 'twin_blades',
    name: 'Dimachaerus Twin Sicae',
    latinTitle: 'Sicae Geminae',
    description: 'Two curved blades; both hands are full, so no shield — pure aggression.',
    advantage: 'Fastest attacks (0.23s), 30% crit & Blade Flurry spins through crowds.',
    grip: 'dual',
    mobility: 'roll',
    guardName: 'Crossed Blades',
    special: {
      id: 'blade_flurry', name: 'Blade Flurry', shortLabel: 'Flurry',
      description: 'A lightning 360° flurry of alternating diagonal cuts with a high crit chance.',
      cooldown: 4.0, color: '#f472b6', radius: 3.6, arcDeg: 360,
      damageMult: 1.1, shoveForce: 6, stun: 0, bleed: 4,
    },
    damage: 17, range: 2.75, arcDeg: 135, cooldown: 0.23,
    shoveForce: 5.5, critChance: 0.3, pierce: false, bleedDps: 0, moveSpeedBonus: 0.15,
    colorHex: '#f472b6', accentHex: 0xf472b6,
  },
  war_hammer: {
    id: 'war_hammer',
    name: 'Colossal Malleus',
    latinTitle: 'Malleus Ferreus',
    description: 'A two-handed bronze war maul: no shield, but the Quake Slam shakes the sand.',
    advantage: 'Huge damage (42), colossal shove & an AoE Quake Slam that stuns everything nearby.',
    grip: 'two_hand',
    mobility: 'roll',
    guardName: 'Maul Guard',
    special: {
      id: 'quake_slam', name: 'Quake Slam', shortLabel: 'Quake',
      description: 'Bring both hands down: a radial shockwave that stuns and launches nearby foes.',
      cooldown: 6.2, color: '#fbbf24', radius: 5.0, arcDeg: 360,
      damageMult: 1.4, shoveForce: 24, stun: 1.6, bleed: 0,
    },
    damage: 42, range: 3.35, arcDeg: 125, cooldown: 0.62,
    shoveForce: 19.5, critChance: 0.15, pierce: false, bleedDps: 0, moveSpeedBonus: -0.04,
    colorHex: '#fbbf24', accentHex: 0xfbbf24,
  },
  great_falx: {
    id: 'great_falx',
    name: 'Dacian Great Falx',
    latinTitle: 'Falx Supina',
    description: 'Two-handed curved blade; a Reaper Sweep replaces the shield bash.',
    advantage: 'Huge 230° cleave, deep bleeding & a Reaper Sweep that shreds shields.',
    grip: 'two_hand',
    mobility: 'roll',
    guardName: 'Falx Guard',
    special: {
      id: 'reaper_sweep', name: 'Reaper Sweep', shortLabel: 'Reaper',
      description: 'A full-circle harvest: heavy bleeding and a wide knockback on every foe caught.',
      cooldown: 5.4, color: '#f87171', radius: 4.8, arcDeg: 360,
      damageMult: 1.2, shoveForce: 13, stun: 0.4, bleed: 10,
    },
    damage: 29, range: 3.85, arcDeg: 230, cooldown: 0.49,
    shoveForce: 10.5, critChance: 0.15, pierce: false, bleedDps: 8, moveSpeedBonus: 0,
    colorHex: '#f87171', accentHex: 0xf87171,
  },
};

/** Pure helpers so the UI, engine and tests agree on grip rules. */
export function canUseShield(id: WeaponId): boolean {
  return WEAPONS[id].grip === 'shield';
}
export function weaponSpecial(id: WeaponId) {
  return WEAPONS[id].special;
}
export function weaponMobility(id: WeaponId) {
  return WEAPONS[id].mobility;
}

export const ABILITY_META: Record<
  AbilityId,
  { name: string; cooldown: number; shortLabel: string; description: string; color: string }
> = {
  pilum_volley: {
    name: 'Pilum Volley',
    cooldown: 5.5,
    shortLabel: 'Pilum',
    description: 'Hurl 3 piercing Roman javelins toward your cursor that shove & skewer enemies.',
    color: '#38bdf8',
  },
  whirlwind: {
    name: 'Whirlwind Cleave',
    cooldown: 7.0,
    shortLabel: 'Whirl',
    description: 'Spin in a 360° storm of bronze and steel, slicing and shoving all surrounding foes.',
    color: '#fb923c',
  },
  war_cry: {
    name: "Caesar's War Cry",
    cooldown: 12.0,
    shortLabel: 'War Cry',
    description: 'Shockwave roar knocking back nearby foes and granting +30% attack speed & +25% damage for 6s.',
    color: '#facc15',
  },
  seismic_leap: {
    name: 'Seismic Slam',
    cooldown: 8.5,
    shortLabel: 'Slam',
    description: 'Vault into the air toward your cursor and smash down, launching enemies radially.',
    color: '#a78bfa',
  },
  rally_conscripts: {
    name: "Lanista's Rally",
    cooldown: 14.0,
    shortLabel: 'Rally',
    description:
      'Heal drafted allies 35% and rally them for 8s (+45% damage, +30% speed, stun immunity). With no allies present, summon costs are halved for 8s.',
    color: '#c084fc',
  },
  testudo: {
    name: 'Testudo Formation',
    cooldown: 13.0,
    shortLabel: 'Testudo',
    description: 'Lock your shield for 3.5s: take 60% less damage and shrug off stuns, but move 30% slower.',
    color: '#60a5fa',
  },
  sand_blast: {
    name: 'Fistful of Sand',
    cooldown: 8.5,
    shortLabel: 'Sand',
    description: 'Fling sand in a wide cone: foes in front are blinded — stunned for 0.9s and slowed for 3s.',
    color: '#e0b36a',
  },
  chain_hook: {
    name: 'Retiarius Chain Hook',
    cooldown: 8.0,
    shortLabel: 'Hook',
    description: 'Cast a chain along your cursor line: the first foe hit is yanked to your feet, hurt and stunned for 0.9s. Bosses resist the pull.',
    color: '#94a3b8',
  },
  bloodthirst: {
    name: "Gladiator's Thirst",
    cooldown: 15.0,
    shortLabel: 'Thirst',
    description: 'Heal 6% max HP and gain +22% lifesteal on melee hits for 5s.',
    color: '#ef4444',
  },
  greek_fire: {
    name: 'Greek Fire Flask',
    cooldown: 9.0,
    shortLabel: 'Fire',
    description: 'Lob a flask to your cursor (up to 11m): it bursts after a short fuse for 40 damage and sets foes ablaze (9 DPS for 3.5s). Never harms you.',
    color: '#a3e635',
  },
};

/* ------------------------------------------------------------------ */
/* Shift dash: charges + a real recharge timer                          */
/* ------------------------------------------------------------------ */

/** Base seconds to regain ONE dash charge (before cooldown passives). */
export const DASH_RECHARGE_ROLL = 2.0;
/** The spear charge is an attack, so it recharges slower than a plain roll. */
export const DASH_RECHARGE_SPEAR = 2.8;

export interface DashChargeState {
  dashCharges: number;
  dashCooldown: number;
}

/** Seconds to regain one charge; Dash tier III is 25% faster. */
export function dashRechargeSeconds(mobility: 'roll' | 'spear_charge', dashTier: number): number {
  const base = mobility === 'spear_charge' ? DASH_RECHARGE_SPEAR : DASH_RECHARGE_ROLL;
  return base * (dashTier >= 3 ? 0.75 : 1);
}

/**
 * Spends one charge and — crucially — STARTS the recharge timer if it is not already running.
 * (The old code never started it, so the charge came straight back on the next frame and the
 * dash effectively had no cooldown.) Returns false when no charge is available.
 */
export function spendDashCharge(s: DashChargeState, rechargeSeconds: number): boolean {
  if (s.dashCharges <= 0) return false;
  s.dashCharges -= 1;
  if (s.dashCooldown <= 0) s.dashCooldown = rechargeSeconds;
  return true;
}

/** Advances the recharge timer; one charge returns per full `rechargeSeconds`. */
export function tickDashCharges(s: DashChargeState, dt: number, maxCharges: number, rechargeSeconds: number): void {
  if (s.dashCharges >= maxCharges) {
    s.dashCharges = maxCharges;
    s.dashCooldown = 0;
    return;
  }
  // Safety net: a missing timer must never mean an instant refill.
  if (s.dashCooldown <= 0) s.dashCooldown = rechargeSeconds;
  s.dashCooldown -= dt;
  while (s.dashCooldown <= 0 && s.dashCharges < maxCharges) {
    s.dashCharges += 1;
    s.dashCooldown = s.dashCharges < maxCharges ? s.dashCooldown + rechargeSeconds : 0;
  }
}

export interface ThreatTierDef {
  tier: number;
  startTime: number;
  title: string;
  statScale: number;
  spawnInterval: number;
  maxEnemies: number;
  unlockedAbilityLabel?: string;
}

export const THREAT_TIERS: ThreatTierDef[] = [
  {
    tier: 1,
    startTime: 0,
    title: 'Novice Blood',
    statScale: 1.0,
    spawnInterval: 3.3,
    maxEnemies: 5,
    unlockedAbilityLabel: 'Green Parry Strikes (18%)',
  },
  {
    tier: 2,
    startTime: 32,
    title: 'Agile Skirmishers',
    statScale: 1.18,
    spawnInterval: 2.85,
    maxEnemies: 7,
    unlockedAbilityLabel: 'Agile Sidestep & Flanking',
  },
  {
    tier: 3,
    startTime: 70,
    title: 'Armored Murmillones',
    statScale: 1.38,
    spawnInterval: 2.45,
    maxEnemies: 9,
    unlockedAbilityLabel: 'Enemy Bull Rush Charge',
  },
  {
    tier: 4,
    startTime: 115,
    title: 'Arena Specialists',
    statScale: 1.65,
    spawnInterval: 2.15,
    maxEnemies: 11,
    unlockedAbilityLabel: 'Spinning Cleaves & Snare Nets',
  },
  {
    tier: 5,
    startTime: 165,
    title: 'Imperial Champions',
    statScale: 1.98,
    spawnInterval: 1.9,
    maxEnemies: 13,
    unlockedAbilityLabel: 'Champion Shockwave Slams',
  },
  {
    tier: 6,
    startTime: 225,
    title: 'Praetorian Gauntlet',
    statScale: 2.38,
    spawnInterval: 1.65,
    maxEnemies: 15,
    unlockedAbilityLabel: 'Relentless Elite Waves',
  },
];

export function getThreatTierForTime(elapsed: number): ThreatTierDef {
  let current = THREAT_TIERS[0];
  for (const tier of THREAT_TIERS) {
    if (elapsed >= tier.startTime) current = tier;
  }
  return current;
}

export function buildUpgradeChoices(prog: PlayerProgression): UpgradeOption[] {
  const pool: UpgradeOption[] = [];

  // 1. Unowned weapons
  const allWeaponIds: WeaponId[] = ['trident', 'twin_blades', 'war_hammer', 'great_falx', 'gladius'];
  for (const wId of allWeaponIds) {
    if (!prog.unlockedWeapons.includes(wId)) {
      const def = WEAPONS[wId];
      pool.push({
        id: `unlock_weapon_${wId}`,
        category: 'weapon',
        title: def.name,
        subtitle: `NEW WEAPON • ${def.latinTitle}`,
        description: `${def.description} Advantage: ${def.advantage}`,
        badge: 'WEAPON',
        accentColor: def.colorHex,
        weaponId: wId,
      });
    } else {
      const rank = prog.weaponRanks[wId] || 1;
      if (rank < 5) {
        const def = WEAPONS[wId];
        pool.push({
          id: `rank_weapon_${wId}`,
          category: 'weapon',
          title: `Master ${def.name} (Rank ${rank + 1})`,
          subtitle: 'WEAPON MASTERY',
          description: `Sharpens ${def.name}: +18% weapon damage, +12% shove force, and faster swing recovery.`,
          badge: `RANK ${rank + 1}`,
          accentColor: def.colorHex,
          weaponId: wId,
        });
      }
    }
  }

  // 2. Q upgrades depend on grip: shield builds improve Shield Bash,
  //    two-handed/dual builds improve their own weapon special instead.
  if (canUseShield(prog.equippedWeapon)) {
    if (prog.shieldBashTier === 0) {
      pool.push({
        id: 'bash_tier_1', category: 'shield_bash', title: 'Concussive Shield Bash',
        subtitle: 'SHIELD BASH [Q] UPGRADE',
        description: 'Shield Bash now STUNS struck enemies for 1.6s, interrupting windups and leaving them helpless.',
        badge: 'UNLOCK STUN', accentColor: '#60a5fa',
      });
    } else if (prog.shieldBashTier === 1) {
      pool.push({
        id: 'bash_tier_2', category: 'shield_bash', title: 'Skull-Cracker Aegis',
        subtitle: 'SHIELD BASH [Q] TIER II',
        description: 'Increases Shield Bash stun to 2.4s, widens knockback cone by +35%, and shatters enemy shields.',
        badge: 'BASH II', accentColor: '#60a5fa',
      });
    } else if (prog.shieldBashTier === 2) {
      pool.push({
        id: 'bash_tier_3', category: 'shield_bash', title: 'Earthshaker Rim',
        subtitle: 'SHIELD BASH [Q] TIER III',
        description: 'Shield Bash erupts a seismic shockwave (+45% knockback, 2.8s stun, -25% cooldown).',
        badge: 'BASH III', accentColor: '#38bdf8',
      });
    }
  } else if ((prog.appliedUpgradeIds['special_mastery'] || 0) < 3) {
    const sp = weaponSpecial(prog.equippedWeapon);
    const lv = (prog.appliedUpgradeIds['special_mastery'] || 0) + 1;
    pool.push({
      id: 'special_mastery',
      category: 'weapon',
      title: `${sp.name} Mastery ${lv}`,
      subtitle: 'WEAPON SPECIAL [Q] UPGRADE',
      description: `${sp.name} deals +30% damage, +15% knockback and gains a wider arc.`,
      badge: `SPECIAL ${lv}`,
      accentColor: sp.color,
    });
  }

  // 3. Dash upgrades
  if (prog.dashTier === 0) {
    pool.push({
      id: 'dash_tier_1',
      category: 'dash',
      title: 'Battering Bull Charge',
      subtitle: 'DASH [SHIFT] UPGRADE',
      description: 'Dash deals +75% collision damage, pushes enemies aside with +50% force, and grants +1 Dash Charge.',
      badge: '+1 CHARGE',
      accentColor: '#f59e0b',
    });
  } else if (prog.dashTier === 1) {
    pool.push({
      id: 'dash_tier_2',
      category: 'dash',
      title: 'Juggernaut Impact',
      subtitle: 'DASH [SHIFT] TIER II',
      description: 'Enemies hit by Dash are stunned for 1.1s and bowl into nearby enemies for chain damage.',
      badge: 'DASH II',
      accentColor: '#f59e0b',
    });
  } else if (prog.dashTier === 2) {
    pool.push({
      id: 'dash_tier_3',
      category: 'dash',
      title: 'Blazing Sand Stride',
      subtitle: 'DASH [SHIFT] TIER III',
      description: 'Gain a 3rd Dash Charge, -25% recharge time, and Dash burns enemies caught in your path.',
      badge: 'DASH III',
      accentColor: '#fb7185',
    });
  }

  // 4. Green Counter-Attack upgrades
  if (prog.counterTier < 3) {
    pool.push({
      id: `counter_tier_${prog.counterTier + 1}`,
      category: 'counter',
      title:
        prog.counterTier === 0
          ? 'Emerald Riposte Mastery'
          : prog.counterTier === 1
          ? 'Thunderous Parry Wave'
          : 'Invictus Counter-God',
      subtitle: 'GREEN BLOCK COUNTER UPGRADE',
      description:
        prog.counterTier === 0
          ? 'Blocking GREEN attacks triggers +45% counter damage, heals +10 HP, and stuns enemies for 2.0s.'
          : prog.counterTier === 1
          ? 'Green Counters unleash a wide 5.5m emerald shockwave that launches all nearby enemies.'
          : 'Green Counters deal massive critical burst (+80%) and immediately reset Shield Bash & Dash cooldowns.',
      badge: `COUNTER ${prog.counterTier + 1}`,
      accentColor: '#22c55e',
    });
  }

  // 5. Extra Active Abilities (E & R)
  const canFillSlot = !prog.abilitySlots.e || !prog.abilitySlots.r;
  if (canFillSlot) {
    const slotKey = !prog.abilitySlots.e ? 'E' : 'R';
    const allAb = Object.keys(ABILITY_META) as AbilityId[];
    for (const abId of allAb) {
      if (!prog.unlockedAbilities.includes(abId)) {
        const meta = ABILITY_META[abId];
        pool.push({
          id: `ability_${abId}`,
          category: 'ability',
          title: meta.name,
          subtitle: `NEW ACTIVE ABILITY [${slotKey}]`,
          description: meta.description,
          badge: `KEY ${slotKey}`,
          accentColor: meta.color,
          abilityId: abId,
        });
      }
    }
  }

  // 6. Gladiator Passives
  pool.push(
    {
      id: 'passive_vampiric',
      category: 'passive',
      title: 'Sanguine Glory',
      subtitle: 'GLADIATOR PASSIVE',
      description: 'Recover +10 extra HP on every kill and gain +6% melee lifesteal.',
      badge: 'HEALING',
      accentColor: '#4ade80',
    },
    {
      id: 'passive_titan',
      category: 'passive',
      title: 'Colossus of Rome',
      subtitle: 'GLADIATOR PASSIVE',
      description: '+35 Max HP (instantly healed), +15% all damage, and +20% shove knockback.',
      badge: 'POWER',
      accentColor: '#f87171',
    },
    {
      id: 'passive_wind',
      category: 'passive',
      title: 'Sand Runner Reflexes',
      subtitle: 'GLADIATOR PASSIVE',
      description: '+12% movement speed and -15% cooldowns on all abilities and weapons.',
      badge: 'AGILITY',
      accentColor: '#38bdf8',
    },
    {
      id: 'passive_ambusher',
      category: 'passive',
      title: 'Silent Sand Ambusher',
      subtitle: 'BACKSTAB PASSIVE',
      description:
        'Backstab damage grows from ×1.8 to ×2.15, +8% movement speed, and every killing blow restores +5 HP.',
      badge: 'AMBUSH',
      accentColor: '#f472b6',
    }
  );

  // 7. Drafted spectator (ally) upgrades
  const taken = (id: string) => prog.appliedUpgradeIds[id] || 0;
  if (taken('conscript_training') < 2) {
    pool.push({
      id: 'conscript_training',
      category: 'conscript',
      title: taken('conscript_training') === 0 ? "Lanista's Drill" : "Lanista's Advanced Drill",
      subtitle: 'DRAFTED ALLY UPGRADE',
      description: 'Spectators you summon fight with +35% HP and +35% damage.',
      badge: 'ALLIES',
      accentColor: '#c084fc',
    });
  }
  if (taken('conscript_patron') < 2) {
    pool.push({
      id: 'conscript_patron',
      category: 'conscript',
      title: 'Patron of the Plebs',
      subtitle: 'DRAFTED ALLY UPGRADE',
      description: 'Summoning spectators costs 25% fewer Denarii. Receive 25 Denarii now.',
      badge: '-25% COST',
      accentColor: '#fbbf24',
    });
  }
  if (taken('conscript_blood_pact') < 1) {
    pool.push({
      id: 'conscript_blood_pact',
      category: 'conscript',
      title: 'Blood Pact',
      subtitle: 'DRAFTED ALLY UPGRADE',
      description: 'Kills by your allies heal you 10 HP and pay full Denarii. Allies gain 10% lifesteal.',
      badge: 'PACT',
      accentColor: '#f87171',
    });
  }
  if (taken('conscript_discipline') < 1) {
    pool.push({
      id: 'conscript_discipline',
      category: 'conscript',
      title: 'Iron Discipline',
      subtitle: 'DRAFTED ALLY UPGRADE',
      description: 'Allies arrive shielded with +25% HP and cannot be stunned.',
      badge: 'SHIELDS',
      accentColor: '#60a5fa',
    });
  }

  // 8. Berserk upgrades
  if (taken('berserk_blood') < 2) {
    pool.push({
      id: 'berserk_blood',
      category: 'berserk',
      title: 'Berserker Blood',
      subtitle: 'BERSERK [F] UPGRADE',
      description: '+30% Rage generation and +2s Berserk duration.',
      badge: 'RAGE',
      accentColor: '#fb7185',
    });
  }
  if (taken('berserk_pack') < 1) {
    pool.push({
      id: 'berserk_pack',
      category: 'berserk',
      title: 'Frenzied Pack',
      subtitle: 'BERSERK [F] UPGRADE',
      description: 'Entering Berserk rallies all drafted allies for its full duration (+45% damage, +30% speed).',
      badge: 'PACK',
      accentColor: '#f472b6',
    });
  }
  if (taken('berserk_wrath') < 1) {
    pool.push({
      id: 'berserk_wrath',
      category: 'berserk',
      title: 'Unending Wrath',
      subtitle: 'BERSERK [F] UPGRADE',
      description: 'Kills during Berserk extend it by 1s (up to +4s) and refund 10 Rage when it ends.',
      badge: 'WRATH',
      accentColor: '#ef4444',
    });
  }

  // 9. Shove & Grab upgrade
  if (taken('grapple_iron_grip') < 2) {
    pool.push({
      id: 'grapple_iron_grip',
      category: 'passive',
      title: 'Iron Grip',
      subtitle: 'SHOVE & GRAB [G] UPGRADE',
      description: 'Shove and Grab recharge 25% faster; shoved bodies deal +50% crash damage.',
      badge: 'GRIP',
      accentColor: '#fbbf24',
    });
  }

  // Curate 3 varied, exciting choices!
  const picks: UpgradeOption[] = [];
  const shuffled = [...pool].sort(() => Math.random() - 0.5);

  // At level 2 (first level up), guarantee at least one unowned weapon AND a
  // grip-appropriate Q upgrade, so a two-handed build is never offered a shield bash.
  if (prog.level === 1) {
    const unownedWeapons = shuffled.filter(
      (o) => o.category === 'weapon' && o.id.startsWith('unlock_weapon_')
    );
    const gripUpgrade = shuffled.find(
      (o) => o.category === 'shield_bash' || o.id === 'special_mastery'
    );
    if (unownedWeapons[0]) picks.push(unownedWeapons[0]);
    if (gripUpgrade && !picks.includes(gripUpgrade)) picks.push(gripUpgrade);
    if (unownedWeapons[1]) picks.push(unownedWeapons[1]);
  } else {
    // Later levels still surface the weapon special upgrade for two-handed builds.
    const special = shuffled.find((o) => o.id === 'special_mastery');
    if (special) picks.push(special);
  }

  // Try to pick distinct categories
  const seenCats = new Set(picks.map((p) => p.category));
  for (const item of shuffled) {
    if (picks.length >= 3) break;
    if (!picks.includes(item) && !seenCats.has(item.category)) {
      picks.push(item);
      seenCats.add(item.category);
    }
  }
  for (const item of shuffled) {
    if (picks.length >= 3) break;
    if (!picks.includes(item)) picks.push(item);
  }

  return picks.slice(0, 3);
}

export function applyUpgradeToProgression(prog: PlayerProgression, opt: UpgradeOption): { healAmount: number } {
  let healAmount = 0;
  prog.appliedUpgradeIds[opt.id] = (prog.appliedUpgradeIds[opt.id] || 0) + 1;

  if (opt.category === 'weapon' && opt.weaponId) {
    if (!prog.unlockedWeapons.includes(opt.weaponId)) {
      prog.unlockedWeapons.push(opt.weaponId);
      prog.weaponRanks[opt.weaponId] = 1;
      prog.equippedWeapon = opt.weaponId;
    } else {
      prog.weaponRanks[opt.weaponId] = (prog.weaponRanks[opt.weaponId] || 1) + 1;
      prog.equippedWeapon = opt.weaponId;
    }
  } else if (opt.category === 'shield_bash') {
    prog.shieldBashTier = Math.min(3, prog.shieldBashTier + 1);
  } else if (opt.category === 'dash') {
    prog.dashTier = Math.min(3, prog.dashTier + 1);
    if (prog.dashTier === 1) prog.dashMaxCharges = 2;
    if (prog.dashTier === 3) prog.dashMaxCharges = 3;
  } else if (opt.category === 'counter') {
    prog.counterTier = Math.min(3, prog.counterTier + 1);
  } else if (opt.category === 'ability' && opt.abilityId) {
    if (!prog.unlockedAbilities.includes(opt.abilityId)) {
      prog.unlockedAbilities.push(opt.abilityId);
      if (!prog.abilitySlots.e) prog.abilitySlots.e = opt.abilityId;
      else if (!prog.abilitySlots.r) prog.abilitySlots.r = opt.abilityId;
    }
  } else if (opt.id === 'passive_vampiric') {
    prog.passives.killHealBonus += 10;
    prog.passives.lifestealPct += 0.06;
  } else if (opt.id === 'passive_titan') {
    prog.passives.bonusMaxHp += 35;
    prog.passives.damageMult += 0.15;
    prog.passives.shoveMult += 0.2;
    healAmount += 35;
  } else if (opt.id === 'passive_wind') {
    prog.passives.moveSpeedMult += 0.12;
    prog.passives.cooldownMult *= 0.85;
  } else if (opt.id === 'passive_ambusher') {
    prog.passives.backstabBonus += 0.35;
    prog.passives.moveSpeedMult += 0.08;
    prog.passives.killHealBonus += 5;
  } else if (opt.id === 'conscript_training') {
    prog.passives.conscriptPowerMult += 0.35;
  } else if (opt.id === 'conscript_patron') {
    prog.passives.summonCostMult *= 0.75;
    prog.denarii += 25;
  } else if (opt.id === 'conscript_blood_pact') {
    prog.passives.conscriptKillHeal += 10;
    prog.passives.conscriptLifesteal += 0.1;
    prog.passives.bloodPact = true;
  } else if (opt.id === 'conscript_discipline') {
    prog.passives.conscriptDiscipline = true;
  } else if (opt.id === 'berserk_blood') {
    prog.passives.rageGainMult += 0.3;
    prog.passives.berserkDurationBonus += 2;
  } else if (opt.id === 'berserk_pack') {
    prog.passives.berserkBuffsAllies = true;
  } else if (opt.id === 'berserk_wrath') {
    prog.passives.unendingWrath = true;
  } else if (opt.id === 'special_mastery') {
    prog.passives.specialMult += 0.3;
  } else if (opt.id === 'grapple_iron_grip') {
    prog.passives.grabCooldownMult *= 0.75;
    prog.passives.shoveDamageMult += 0.5;
  }

  return { healAmount };
}
