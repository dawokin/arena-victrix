import assert from 'node:assert/strict';
import { applyUpgradeToProgression, buildUpgradeChoices, canUseShield, WEAPONS, weaponMobility, weaponSpecial } from './catalog';
import { LOCATIONS, normalizeLighting } from './locations';
import { ruText } from './ru';
import { setLang, tw } from './i18n';
import { sampleRoll, sampleSpearCharge, sampleSpecial, ROLL_DURATION, SPEAR_CHARGE_DURATION } from './weaponAnim';
import { WeaponId } from './types';
import fs from 'node:fs';
import path from 'node:path';

const ids: WeaponId[] = ['gladius', 'trident', 'twin_blades', 'war_hammer', 'great_falx'];

// 1. Grip rules: only the gladius keeps the scutum + shield abilities
{
  assert.equal(canUseShield('gladius'), true);
  for (const id of ids.slice(1)) {
    assert.equal(canUseShield(id), false, `${id} must not allow a shield`);
    assert.notEqual(weaponSpecial(id).id, 'shield_bash', `${id} gets its OWN Q ability`);
  }
  assert.equal(WEAPONS.trident.name, 'Hasta Spear', 'trident is now a single-blade spear');
  assert.ok(!/trident|three-pronged|fork/i.test(WEAPONS.trident.name + WEAPONS.trident.description));
  assert.equal(weaponSpecial('gladius').id, 'shield_bash');
  const specials = new Set(ids.map((id) => weaponSpecial(id).id));
  assert.equal(specials.size, ids.length, 'every weapon has a distinct special');
  for (const id of ids) {
    const sp = weaponSpecial(id);
    assert.ok(sp.cooldown > 0 && sp.radius > 0 && sp.damageMult > 0);
    assert.ok(sp.arcDeg > 0 && sp.arcDeg <= 360);
  }
}

// 2. Mobility: spear charges, everything else rolls sideways
{
  assert.equal(weaponMobility('trident'), 'spear_charge');
  for (const id of ids.filter((i) => i !== 'trident')) {
    assert.equal(weaponMobility(id), 'roll', `${id} uses a side roll`);
  }
  const engine = fs.readFileSync(path.join(process.cwd(), 'src/game/engine.ts'), 'utf8');
  assert.ok(engine.includes("motionKind = mobility === 'spear_charge' ? 'spear_charge' : 'roll'"), 'roll/charge motion implemented');
  assert.ok(engine.includes('sampleRoll(anim.motionTimer)') && engine.includes('sampleSpearCharge(anim.motionTimer)'), 'distinct animations wired');
  assert.ok(engine.includes('SPEAR CHARGE!'), 'spear charge deals its own damage label');
  assert.ok(engine.includes('returnToTitle'), 'engine can return to the title screen');
  assert.ok(engine.includes('canUseShield(this.progression.equippedWeapon)'), 'shield gating used in combat');
}

// 3. Unique animation curves for roll / charge / each special
{
  assert.ok(ROLL_DURATION > 0.3 && SPEAR_CHARGE_DURATION > 0.3);
  const rollStart = sampleRoll(0);
  const rollMid = sampleRoll(ROLL_DURATION * 0.5);
  const rollEnd = sampleRoll(ROLL_DURATION + 1);
  assert.ok(Math.abs(rollMid.pitch) > 1, 'roll actually somersaults the body');
  assert.ok(rollMid.pivotHips, 'the somersault pivots about the hips');
  assert.ok(rollMid.crouch < -0.2, 'roll crouches');
  assert.equal(rollEnd.pitch, 0);
  assert.equal(rollStart.crouch, 0);

  const charge = sampleSpearCharge(SPEAR_CHARGE_DURATION * 0.5);
  assert.ok(charge.weaponPitch < -0.8, 'spear is levelled forward during the charge');
  assert.ok(charge.pitch > 0.3, 'body leans into the charge');
  assert.equal(sampleSpearCharge(SPEAR_CHARGE_DURATION + 1).weaponPitch, 0);

  const signatures = new Set<string>();
  for (const id of ids) {
    const p = sampleSpecial(weaponSpecial(id).id, 0.25);
    signatures.add(`${p.pitch.toFixed(2)}|${p.roll.toFixed(2)}|${p.weaponYaw.toFixed(2)}`);
  }
  assert.equal(signatures.size, ids.length, 'every Q special has a distinct animation');
}

// 4. Lighting: no arena may become a black screen
{
  for (const loc of LOCATIONS) {
    const L = normalizeLighting(loc.lighting);
    assert.ok(L.hemiIntensity >= 1.25, `${loc.id}: ambient too dark`);
    assert.ok(L.sunIntensity >= 1.85, `${loc.id}: sun too dark`);
    assert.ok(L.fogDensity <= 0.009, `${loc.id}: fog too dense`);
    const bg = [L.background, L.fog];
    for (const hex of bg) {
      const r = (hex >> 16) & 0xff, g = (hex >> 8) & 0xff, b = hex & 0xff;
      assert.ok(r + g + b >= 65, `${loc.id}: background/fog too black (${hex.toString(16)})`);
    }
  }
  const graphics = fs.readFileSync(path.join(process.cwd(), 'src/game/graphics.ts'), 'utf8');
  assert.ok(graphics.includes('shadowLift'), 'post-processing lifts deep shadows');
  const builder = fs.readFileSync(path.join(process.cwd(), 'src/game/locations.ts'), 'utf8');
  assert.ok(builder.includes('emissiveMap: floor.emissive ?? floor.map'), 'floor is faintly self-lit');
}

// 5. Every string visible on the reported screenshot is Russian in RU mode
{
  const visible = [
    'First Blood', 'The Sand Awakens', 'Horn of the Lanista', 'Eternal Gauntlet',
    '30 HP • 55 Glory • 60 Denarii • +150 Renown',
    'III HP • 25 Glory • 60 Denarii • +150 Renown',
    'Knockback', 'Shove Ram', 'READY!', 'Special', 'Ready', 'Lv Up',
    'Stun T1', 'Ram T2', 'Hold / Green', 'Renown', 'Denarii', 'Glory',
    'RESUME BATTLE', 'Exit to menu', 'MENU', 'Arena Time', 'Best Streak',
    'Hasta Spear', 'Spear Sweep', 'Blade Flurry', 'Quake Slam', 'Reaper Sweep',
    'Scutum Block', 'Spear Guard', 'Weapon Parry', 'Pierce Line', 'Invulnerable',
    'SPEAR CHARGE!', 'SPEAR SWEEP!',
  ];
  for (const text of visible) {
    const out = ruText(text);
    assert.ok(/[А-Яа-яЁё]/.test(out), `untranslated: "${text}" -> "${out}"`);
  }
}

console.log('ALL WEAPON GRIP / LIGHTING / TRANSLATION AUDIT TESTS PASSED!');

// 6. Level-up pool respects grip: no shield-bash upgrades for two-handed builds
{
  const base = {
    level: 1, xp: 0, xpToNext: 100, kills: 0, greenCounters: 0, wallSlams: 0,
    backstabs: 0, brazierSlams: 0, spectatorsTossed: 0, renown: 0, denarii: 0,
    unlockedWeapons: ['gladius', 'great_falx'] as ('gladius' | 'great_falx')[],
    equippedWeapon: 'great_falx' as const,
    weaponRanks: { gladius: 1, trident: 1, twin_blades: 1, war_hammer: 1, great_falx: 1 },
    shieldBashTier: 0, dashTier: 0, dashMaxCharges: 1, counterTier: 0,
    unlockedAbilities: [], abilitySlots: { e: null, r: null },
    passives: {
      bonusMaxHp: 0, killHealBonus: 0, damageMult: 1, shoveMult: 1, moveSpeedMult: 1,
      lifestealPct: 0, cooldownMult: 1, backstabBonus: 0, conscriptPowerMult: 0,
      summonCostMult: 1, conscriptKillHeal: 0, conscriptLifesteal: 0, bloodPact: false,
      conscriptDiscipline: false, rageGainMult: 1, berserkDurationBonus: 0,
      berserkBuffsAllies: false, unendingWrath: false, grabCooldownMult: 1,
      shoveDamageMult: 1, specialMult: 1,
    },
    appliedUpgradeIds: {},
  } as never;
  const choices = buildUpgradeChoices(base);
  assert.ok(!choices.some((c) => c.id.startsWith('bash_tier')), 'no shield-bash upgrades for a two-handed weapon');
  assert.ok(choices.some((c) => c.id === 'special_mastery'), 'weapon special upgrade offered instead');
  const before = (base as { passives: { specialMult: number } }).passives.specialMult;
  applyUpgradeToProgression(base, choices.find((c) => c.id === 'special_mastery')!);
  assert.ok((base as { passives: { specialMult: number } }).passives.specialMult > before);
  for (const c of choices) {
    assert.ok(/[А-Яа-яЁё]/.test(ruText(c.title)), `untranslated upgrade title: ${c.title}`);
    assert.ok(/[А-Яа-яЁё]/.test(ruText(c.description)), `untranslated upgrade: ${c.description}`);
    assert.ok(/[А-Яа-яЁё]/.test(ruText(c.subtitle)), `untranslated subtitle: ${c.subtitle}`);
  }
}
console.log('ALL GRIP-AWARE UPGRADE TESTS PASSED!');

// 7. Weapon names in the HUD's RU table match the current catalog
{
  setLang('ru');
  assert.ok(tw('weapon', 'trident', WEAPONS.trident.name).includes('Копьё'), 'spear name must not be a trident');
  assert.ok(tw('weapon', 'gladius', WEAPONS.gladius.name).includes('гладиус'));
  setLang('en');
}
console.log('ALL RU WEAPON-NAME CONSISTENCY TESTS PASSED!');
