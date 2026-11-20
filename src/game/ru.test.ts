import assert from 'node:assert/strict';
import { hasRussian, ruText, RU_EXACT } from './ru';
import { ABILITY_META, SPECTATOR_ROLES, WEAPONS, buildUpgradeChoices } from './catalog';
import { POWER_UPS } from './meta';
import { AFFIXES } from './waves';
import { LOCATIONS } from './locations';

// 1. Every ability has a Russian name, short label and description
{
  for (const [id, meta] of Object.entries(ABILITY_META)) {
    assert.notEqual(ruText(meta.name), meta.name, `ability ${id} name must be translated`);
    assert.notEqual(ruText(meta.shortLabel), meta.shortLabel, `ability ${id} HUD label must be translated`);
    assert.ok(/[А-Яа-яЁё]/.test(ruText(meta.description)), `ability ${id} description must be Russian`);
  }
}

// 2. Every weapon's name, description and advantage is Russian
{
  for (const [id, w] of Object.entries(WEAPONS)) {
    assert.ok(/[А-Яа-яЁё]/.test(ruText(w.name)), `weapon ${id} name`);
    assert.ok(/[А-Яа-яЁё]/.test(ruText(w.description)), `weapon ${id} description`);
    assert.ok(/[А-Яа-яЁё]/.test(ruText(w.advantage)), `weapon ${id} advantage`);
    // Composite level-up card strings too
    assert.ok(/[А-Яа-яЁё]/.test(ruText(`NEW WEAPON • ${w.latinTitle}`)));
    assert.ok(/[А-Яа-яЁё]/.test(ruText(`${w.description} Advantage: ${w.advantage}`)));
    assert.ok(/[А-Яа-яЁё]/.test(ruText(`Master ${w.name} (Rank 3)`)));
    assert.ok(/[А-Яа-яЁё]/.test(ruText(`Sharpens ${w.name}: +18% weapon damage, +12% shove force, and faster swing recovery.`)));
  }
}

// 3. Every upgrade choice ever offered is fully translated
{
  const prog = {
    level: 1, xp: 0, xpToNext: 100, kills: 0, greenCounters: 0, wallSlams: 0,
    backstabs: 0, brazierSlams: 0, spectatorsTossed: 0, renown: 0, denarii: 0,
    unlockedWeapons: ['gladius'] as ('gladius')[],
    equippedWeapon: 'gladius' as const,
    weaponRanks: { gladius: 1, trident: 1, twin_blades: 1, war_hammer: 1, great_falx: 1 },
    shieldBashTier: 0, dashTier: 0, dashMaxCharges: 1, counterTier: 0,
    unlockedAbilities: [], abilitySlots: { e: null, r: null },
    passives: {
      bonusMaxHp: 0, killHealBonus: 0, damageMult: 1, shoveMult: 1, moveSpeedMult: 1,
      lifestealPct: 0, cooldownMult: 1, backstabBonus: 0, conscriptPowerMult: 0,
      summonCostMult: 1, conscriptKillHeal: 0, conscriptLifesteal: 0, bloodPact: false,
      conscriptDiscipline: false, rageGainMult: 1, berserkDurationBonus: 0,
      berserkBuffsAllies: false, unendingWrath: false, grabCooldownMult: 1, shoveDamageMult: 1,
      specialMult: 1,
    },
    appliedUpgradeIds: {},
  } as never;

  const seen = new Set<string>();
  // Sample many levels so every upgrade family shows up at least once.
  for (let level = 1; level <= 12; level++) {
    (prog as { level: number }).level = level;
    for (const opt of buildUpgradeChoices(prog)) {
      seen.add(opt.id);
      for (const field of ['title', 'subtitle', 'description', 'badge'] as const) {
        const text = opt[field];
        assert.ok(/[А-Яа-яЁё\d+−%]/.test(ruText(text)), `${opt.id}.${field} not translated: "${text}" -> "${ruText(text)}"`);
      }
    }
  }
  assert.ok(seen.size >= 12, `upgrade families covered: ${seen.size}`);
}

// 4. Barracks, spectators, affixes and locations
{
  for (const p of POWER_UPS) {
    assert.ok(/[А-Яа-яЁё]/.test(ruText(p.name)), `power-up ${p.id} name`);
    assert.ok(/[А-Яа-яЁё]/.test(ruText(p.effectLabel)), `power-up ${p.id} effect`);
  }
  for (const [id, r] of Object.entries(SPECTATOR_ROLES)) {
    assert.ok(/[А-Яа-яЁё]/.test(ruText(r.name)), `spectator ${id}`);
    assert.ok(/[А-Яа-яЁё]/.test(ruText(r.description)), `spectator ${id} description`);
  }
  for (const [id, a] of Object.entries(AFFIXES)) {
    assert.ok(/[А-Яа-яЁё]/.test(ruText(a.name)), `affix ${id}`);
  }
  for (const loc of LOCATIONS) {
    assert.ok(/[А-Яа-яЁё]/.test(loc.name.ru), `location ${loc.id} name`);
    assert.ok(/[А-Яа-яЁё]/.test(loc.description.ru), `location ${loc.id} description`);
    assert.ok(/[А-Яа-яЁё]/.test(loc.gimmick.ru), `location ${loc.id} gimmick`);
  }
}

// 5. Banners, combat labels and dynamic numbers
{
  const samples = [
    'THE GAMES BEGIN!', 'BERSERK!', 'PERFECT PARRY!', 'PHOENIX RISES!',
    'BACKSTAB!', 'CRIT!', 'WALL SLAM! -42', 'COUNTER! -138',
    '15 KILL STREAK!', 'WAVE VII SURVIVED', 'WAVE IV — Blood on the Marble',
    'Final score 2 : 1', 'ROUND III', 'ROUND TO THE CHALLENGER',
    'No allies to rally — summon costs halved for 8s. Draft someone!',
  ];
  for (const s of samples) {
    assert.ok(/[А-Яа-яЁё]/.test(ruText(s)), `not translated: ${s} -> ${ruText(s)}`);
  }
  assert.equal(ruText('unknown string 42'), 'unknown string 42', 'unknown strings pass through');
  assert.ok(hasRussian('BERSERK!'));
  assert.ok(!hasRussian('some random text'));
  assert.ok(Object.keys(RU_EXACT).length > 150, 'dictionary must be substantial');
}

console.log('ALL RUSSIAN LOCALIZATION TESTS PASSED!');

// 6. Dynamic HUD hints, enemy names and duel strings
{
  const samples = [
    'Pit Fighter — [G] shove • hold [G] / Alt+Click: grab',
    'Senator — 25◎ • Click: lands beside you • Drag: place',
    'Legion Veteran — need 40◎ (you have 12)',
    'Pit Fighter — too far to grab (9.2m)',
    'Praetorian Guard — move closer (11.4m)',
    'Final score 2 : 1', 'ROUND TO THE HOST', 'BERSERK FADES',
    'WAVE III — Blood on the Marble',
  ];
  for (const x of samples) {
    assert.ok(/[А-Яа-яЁё]/.test(ruText(x)), `hint not translated: ${x} -> ${ruText(x)}`);
  }
}
console.log('ALL DYNAMIC RU HINT TESTS PASSED!');
