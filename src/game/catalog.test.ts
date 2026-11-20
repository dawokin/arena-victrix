import assert from 'node:assert/strict';
import {
  ABILITY_META,
  DASH_RECHARGE_ROLL,
  DASH_RECHARGE_SPEAR,
  applyUpgradeToProgression,
  dashRechargeSeconds,
  spendDashCharge,
  tickDashCharges,
  buildUpgradeChoices,
  getSummonCost,
  getThreatTierForTime,
  getXpRequirement,
  pickSpectatorRole,
  SPECTATOR_ROLES,
  WEAPONS,
} from './catalog';
import { PlayerProgression } from './types';

function makeFreshProgression(): PlayerProgression {
  return {
    level: 1,
    xp: 0,
    xpToNext: 85,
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
      specialMult: 1,
    },
    appliedUpgradeIds: {},
  };
}

// 1. Level-up from Lv1 offers weapon choices right away
{
  const prog = makeFreshProgression();
  const choices = buildUpgradeChoices(prog);
  assert.equal(choices.length, 3);
  const weaponChoices = choices.filter((c) => c.category === 'weapon' && c.weaponId !== 'gladius');
  assert.ok(weaponChoices.length >= 2, 'First level-up should offer new weapon options');

  applyUpgradeToProgression(prog, weaponChoices[0]);
  assert.equal(prog.unlockedWeapons.length, 2);
  assert.equal(prog.equippedWeapon, weaponChoices[0].weaponId);
  assert.ok(WEAPONS[prog.equippedWeapon].advantage.length > 0);
}

// 2. Shield Bash stun & Dash charge upgrades apply cleanly
{
  const prog = makeFreshProgression();
  const choices = [
    {
      id: 'bash_tier_1',
      category: 'shield_bash' as const,
      title: 'Concussive Shield Bash',
      subtitle: '',
      description: '',
      badge: '',
      accentColor: '',
    },
    {
      id: 'dash_tier_1',
      category: 'dash' as const,
      title: 'Battering Bull Charge',
      subtitle: '',
      description: '',
      badge: '',
      accentColor: '',
    },
    {
      id: 'ability_whirlwind',
      category: 'ability' as const,
      title: 'Whirlwind Cleave',
      subtitle: '',
      description: '',
      badge: '',
      accentColor: '',
      abilityId: 'whirlwind' as const,
    },
  ];
  applyUpgradeToProgression(prog, choices[0]);
  applyUpgradeToProgression(prog, choices[1]);
  applyUpgradeToProgression(prog, choices[2]);

  assert.equal(prog.shieldBashTier, 1);
  assert.equal(prog.dashMaxCharges, 2);
  assert.equal(prog.abilitySlots.e, 'whirlwind');
}

// 3. Threat Tiers escalate smoothly over time
{
  const t1 = getThreatTierForTime(5);
  const t3 = getThreatTierForTime(75);
  const t5 = getThreatTierForTime(175);
  assert.equal(t1.tier, 1);
  assert.equal(t3.tier, 3);
  assert.equal(t5.tier, 5);
  assert.ok(t5.statScale > t3.statScale && t3.statScale > t1.statScale);
}

// 4. Slower progression curve: first two levels require significantly more than before
{
  assert.equal(getXpRequirement(1), 130);
  assert.ok(getXpRequirement(2) > 200);
  assert.ok(getXpRequirement(3) > getXpRequirement(2) + 80);
}

// 5. Spectator market: cheap & weak vs. expensive & strong, with patron discounts
{
  const prog = makeFreshProgression();
  const pleb = SPECTATOR_ROLES.pleb;
  const champion = SPECTATOR_ROLES.champion;
  assert.ok(champion.cost > pleb.cost * 5, 'Champions must be far pricier than citizens');
  assert.ok(champion.hp > pleb.hp * 3 && champion.damage > pleb.damage * 3, 'Price buys real strength');
  assert.equal(getSummonCost('veteran', prog), 40);
  assert.equal(getSummonCost('veteran', prog, 0.5), 20, 'Rally discount halves the price');

  applyUpgradeToProgression(prog, {
    id: 'conscript_patron',
    category: 'conscript',
    title: 'Patron of the Plebs',
    subtitle: '',
    description: '',
    badge: '',
    accentColor: '',
  });
  assert.equal(getSummonCost('veteran', prog), 30, 'Patron upgrade cuts costs by 25%');
  assert.equal(prog.denarii, 55, 'Patron upgrade also hands over 25 Denarii');

  // Weighted crowd roll covers every tier, commoners most of all
  assert.equal(pickSpectatorRole(0.0), 'pleb');
  assert.equal(pickSpectatorRole(0.999), 'champion');
  const counts: Record<string, number> = {};
  for (let i = 0; i < 1000; i++) {
    const r = pickSpectatorRole(i / 1000);
    counts[r] = (counts[r] || 0) + 1;
  }
  assert.ok(counts.pleb > counts.champion * 4, 'Citizens should vastly outnumber champions');
  assert.ok(counts.praetorian > 0 && counts.senator > 0 && counts.veteran > 0);
}

// 6. Berserk & grip upgrades apply
{
  const prog = makeFreshProgression();
  const mk = (id: string, category: 'berserk' | 'passive') => ({
    id,
    category,
    title: id,
    subtitle: '',
    description: '',
    badge: '',
    accentColor: '',
  });
  applyUpgradeToProgression(prog, mk('berserk_blood', 'berserk'));
  applyUpgradeToProgression(prog, mk('berserk_pack', 'berserk'));
  applyUpgradeToProgression(prog, mk('grapple_iron_grip', 'passive'));
  assert.equal(prog.passives.berserkDurationBonus, 2);
  assert.ok(Math.abs(prog.passives.rageGainMult - 1.3) < 1e-9);
  assert.equal(prog.passives.berserkBuffsAllies, true);
  assert.equal(prog.passives.grabCooldownMult, 0.75);
  assert.equal(prog.passives.shoveDamageMult, 1.5);
}

// --- Shift dash has a REAL cooldown ---
{
  const R = 2.0;
  // One charge: spend it, and it must NOT come back before the recharge time has elapsed.
  const d = { dashCharges: 1, dashCooldown: 0 };
  assert.equal(spendDashCharge(d, R), true);
  assert.equal(d.dashCharges, 0);
  assert.equal(d.dashCooldown, R, 'spending starts the recharge timer');
  assert.equal(spendDashCharge(d, R), false, 'cannot dash with no charges');
  // 1.9 s in 60 fps steps: still no charge (the old code refilled it on the very next frame).
  for (let t = 0; t < 1.9; t += 1 / 60) tickDashCharges(d, 1 / 60, 1, R);
  assert.equal(d.dashCharges, 0, 'no instant refill');
  for (let t = 0; t < 0.2; t += 1 / 60) tickDashCharges(d, 1 / 60, 1, R);
  assert.equal(d.dashCharges, 1, 'charge returns after the recharge time');
  assert.equal(d.dashCooldown, 0);

  // Several charges recharge one at a time, and extra spends do not reset the running timer.
  const m = { dashCharges: 3, dashCooldown: 0 };
  assert.ok(spendDashCharge(m, R));
  tickDashCharges(m, 1.0, 3, R);
  assert.ok(spendDashCharge(m, R));
  assert.ok(Math.abs(m.dashCooldown - 1.0) < 1e-9, 'second spend keeps the timer that is already running');
  assert.equal(m.dashCharges, 1);
  tickDashCharges(m, 1.0, 3, R);
  assert.equal(m.dashCharges, 2, 'first charge back after one period');
  assert.ok(Math.abs(m.dashCooldown - R) < 1e-9, 'the next charge starts its own full period');
  tickDashCharges(m, R, 3, R);
  assert.equal(m.dashCharges, 3);
  assert.equal(m.dashCooldown, 0);

  // Safety net: a charge deficit with no running timer can never refill instantly.
  const broken = { dashCharges: 0, dashCooldown: 0 };
  tickDashCharges(broken, 1 / 60, 1, R);
  assert.equal(broken.dashCharges, 0, 'missing timer is restarted, not refilled');
  assert.ok(broken.dashCooldown > 0);

  // Tuning: the spear charge is an attack, so it recharges slower; tier III is faster.
  assert.equal(dashRechargeSeconds('roll', 0), DASH_RECHARGE_ROLL);
  assert.equal(dashRechargeSeconds('spear_charge', 0), DASH_RECHARGE_SPEAR);
  assert.ok(DASH_RECHARGE_SPEAR > DASH_RECHARGE_ROLL);
  assert.ok(dashRechargeSeconds('roll', 3) < dashRechargeSeconds('roll', 2));
  assert.ok(dashRechargeSeconds('roll', 0) >= 1.5, 'a dash is never spammable');
}

// --- Ability pool: new E/R abilities exist, are tuned sanely and get offered ---
{
  const ids = Object.keys(ABILITY_META);
  for (const id of ['testudo', 'sand_blast', 'chain_hook', 'bloodthirst', 'greek_fire']) {
    assert.ok(ids.includes(id), `${id} is in the ability pool`);
  }
  assert.ok(ids.length >= 10, 'ten abilities to choose from');
  const labels = new Set<string>();
  const colors = new Set<string>();
  for (const [id, meta] of Object.entries(ABILITY_META)) {
    assert.ok(meta.cooldown >= 5 && meta.cooldown <= 16, `${id} cooldown ${meta.cooldown}s is in a sane range`);
    assert.ok(meta.description.length > 20 && meta.name.length > 3, `${id} is described`);
    labels.add(meta.shortLabel);
    colors.add(meta.color);
  }
  assert.equal(labels.size, ids.length, 'HUD labels are unique');
  assert.equal(colors.size, ids.length, 'HUD colours are unique');
  // Defensive / sustain tools cost more than the basic offensive ones.
  assert.ok(ABILITY_META.testudo.cooldown > ABILITY_META.pilum_volley.cooldown);
  assert.ok(ABILITY_META.bloodthirst.cooldown >= ABILITY_META.chain_hook.cooldown);
  // Retuned: the strongest AoE tools sit near the top of the cooldown range.
  assert.ok(ABILITY_META.seismic_leap.cooldown >= 8 && ABILITY_META.whirlwind.cooldown >= 7);

  // Every ability is actually offered as a level-up card for the first (E) slot.
  const prog = makeFreshProgression();
  prog.level = 4; // level 1 → the first card set is reserved for weapons / grip upgrades
  const seen = new Set<string>();
  for (let i = 0; i < 4000; i++) {
    for (const opt of buildUpgradeChoices(prog)) {
      if (opt.abilityId) {
        seen.add(opt.abilityId);
        assert.match(opt.subtitle, /\[E\]/, 'new abilities are offered for the E key first');
      }
    }
  }
  for (const id of ids) assert.ok(seen.has(id), `${id} shows up in level-up choices`);
}

console.log('ALL CATALOG & PROGRESSION TESTS PASSED!');
