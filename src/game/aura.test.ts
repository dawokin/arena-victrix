import assert from 'node:assert/strict';
import { auraSpecFor } from './aura';
import { BOSSES } from './bosses';
import { AFFIXES } from './waves';

// Plain enemies, allies and gladiators never get an aura: it marks the STRONG ones only.
assert.equal(auraSpecFor({ faction: 'enemy', isBoss: false, affixes: [] }), null, 'a plain enemy keeps the ring');
assert.equal(auraSpecFor({ faction: 'conscript', isBoss: false, affixes: ['swift'] }), null, 'allies never get an enemy aura');
assert.equal(auraSpecFor({ faction: 'player', isBoss: false, affixes: [] }), null, 'gladiators never get one');

// Elites wear their first affix's colour; different affixes look different.
const affixIds = Object.keys(AFFIXES);
assert.ok(affixIds.length >= 3, 'there are several affixes');
const eliteKeys = new Set<string>();
const eliteColors = new Set<number>();
for (const id of affixIds) {
  const spec = auraSpecFor({ faction: 'enemy', isBoss: false, affixes: [id] });
  assert.ok(spec, `${id} elite has an aura`);
  assert.equal(spec!.boss, false);
  assert.equal(spec!.color, AFFIXES[id].colorHex, 'aura uses the affix colour');
  assert.notEqual(spec!.accent, spec!.color, 'inner sigil is a lighter tint');
  eliteKeys.add(spec!.key);
  eliteColors.add(spec!.color);
}
assert.equal(eliteKeys.size, affixIds.length, 'one aura look per affix');
// Several affixes: the first one decides.
assert.equal(
  auraSpecFor({ faction: 'enemy', isBoss: false, affixes: [affixIds[0], affixIds[1]] })!.key,
  auraSpecFor({ faction: 'enemy', isBoss: false, affixes: [affixIds[0]] })!.key
);

// Every location boss has its own boss-class aura in its own colour.
const bossKeys = new Set<string>();
const bossColors = new Set<number>();
for (const def of Object.values(BOSSES)) {
  const spec = auraSpecFor({ faction: 'enemy', isBoss: true, affixes: [], bossKind: def.kind });
  assert.ok(spec && spec.boss, `${def.kind} gets a boss aura`);
  assert.equal(spec!.color, def.accentHex, 'boss aura uses the boss accent colour');
  bossKeys.add(spec!.key);
  bossColors.add(spec!.color);
}
assert.equal(bossKeys.size, Object.keys(BOSSES).length, 'each boss has a distinct aura');
assert.equal(bossColors.size, Object.keys(BOSSES).length, 'and a distinct colour');

// A boss with affixes still shows the BOSS aura (not the elite one).
const b = auraSpecFor({ faction: 'enemy', isBoss: true, affixes: [affixIds[0]], bossKind: 'frost_jarl' })!;
assert.ok(b.boss && b.key === 'boss:frost_jarl');
// Unknown boss kinds fall back to the warlord rather than crashing.
assert.equal(auraSpecFor({ faction: 'enemy', isBoss: true, affixes: [], bossKind: 'nope' })!.key, 'boss:warlord');

console.log('ALL AURA TESTS PASSED!');
