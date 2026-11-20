import assert from 'node:assert/strict';
import {
  BOSSES,
  FINISHER_RANGE,
  FINISHER_THRESHOLD,
  getBossForLocation,
  sampleFinisher,
} from './bosses';
import { LOCATIONS } from './locations';

// 1. EVERY location (the Colosseum included) fields its own unique warlord.
{
  const kinds = new Set(Object.values(BOSSES).map((b) => b.kind));
  assert.equal(kinds.size, 5, 'five distinct boss identities');
  assert.equal(LOCATIONS.length, 5, 'one boss per arena');
  const seenLocations = new Set<string>();
  for (const loc of LOCATIONS) {
    const boss = getBossForLocation(loc.id);
    assert.equal(boss.location, loc.id, `${loc.id} must have its own boss`);
    assert.ok(!seenLocations.has(boss.kind), `${loc.id} boss must be unique`);
    seenLocations.add(boss.kind);
  }
  assert.equal(getBossForLocation('colosseum').kind, 'warlord', 'the Colosseum has its own named champion');
  assert.equal(getBossForLocation('colosseum').location, 'colosseum');
}

// 1b. Uniqueness goes deeper than a name: signature attack, weapon, look and colour all differ.
{
  const defs = Object.values(BOSSES);
  const sigs = defs.map((d) => d.behavior.signature.kind);
  assert.equal(new Set(sigs).size, defs.length, 'each boss owns a different signature attack');
  const weapons = defs.map((d) => d.weapon);
  assert.equal(new Set(weapons).size, defs.length, 'each boss wields a different weapon');
  const names = defs.map((d) => d.name.en);
  assert.equal(new Set(names).size, defs.length, 'no two bosses share a name');
  assert.equal(new Set(defs.map((d) => d.accentHex)).size, defs.length, 'every boss has its own aura colour');
  assert.equal(new Set(defs.map((d) => d.colorPrimary)).size, defs.length, 'every boss has its own armour colour');
  for (const d of defs) {
    assert.ok(d.behavior.pattern.includes(d.behavior.signature.kind), `${d.kind} actually uses its signature attack`);
    assert.ok(d.behavior.signature.callout.en && d.behavior.signature.callout.ru, `${d.kind} callout in both languages`);
    // A signature belongs to ONE boss only.
    for (const other of defs) {
      if (other.kind !== d.kind) {
        assert.ok(!other.behavior.pattern.includes(d.behavior.signature.kind), `${other.kind} must not borrow ${d.kind}'s signature`);
      }
    }
  }
}

// 2. Full definitions: names in both languages, behavior, finisher.
{
  for (const def of Object.values(BOSSES)) {
    assert.ok(def.name.en && def.name.ru, `${def.kind} needs EN+RU names`);
    assert.ok(def.title.en && def.title.ru, `${def.kind} needs EN+RU titles`);
    assert.ok(def.finisher.name.en && def.finisher.name.ru, `${def.kind} needs a finisher name`);
    assert.ok(def.finisher.duration >= 2 && def.finisher.duration <= 3.2, 'cinematic stays snappy');
    assert.ok(def.behavior.pattern.length >= 3, 'a real attack rotation');
    assert.ok(def.behavior.specialCooldown >= 2.5, 'specials stay reactable');
    assert.ok(def.behavior.summonCount >= 1, 'every boss calls minions');
    assert.ok(def.behavior.enrageAt > 0.3 && def.behavior.enrageAt < 0.7, 'enrage in the second half');
    assert.ok(def.behavior.enrageMult > 1 && def.behavior.enrageMult <= 1.6, 'enrage is scary but fair');
    assert.ok(def.scaleBonus >= 0 && def.scaleBonus <= 0.3, 'bosses read as huge, not silly');
    // Beats ordered, inside the duration, covering the whole cinematic.
    const times = def.finisher.beats.map((b) => b.t);
    assert.deepEqual(times, [...times].sort((a, b) => a - b), 'beats are chronological');
    assert.ok(times[0] >= 0.1, 'a breath before the first beat');
    assert.ok(times[times.length - 1] < def.finisher.duration, 'finale lands the killing blow');
    for (const b of def.finisher.beats) {
      assert.ok(b.radius > 0 && b.radius <= 8, 'beat FX stays on the sand');
    }
  }
  // Every finisher feels different.
  const sigs = new Set(
    Object.values(BOSSES).map((d) => d.finisher.beats.map((b) => b.kind).join('+'))
  );
  assert.equal(sigs.size, 5, 'each boss has its own finisher choreography');
}

// 3. Finisher tuning constants.
{
  assert.ok(FINISHER_THRESHOLD >= 0.15 && FINISHER_THRESHOLD <= 0.3, 'finisher arms on low HP');
  assert.ok(FINISHER_RANGE >= 4 && FINISHER_RANGE <= 7, 'must close the distance first');
}

// 4. Pure sampler: rush in, hold, recoil; beats fire exactly once each.
{
  const def = BOSSES.storm_chief;
  const fired: number[] = [];
  const p0 = sampleFinisher(def, 0, fired);
  assert.ok(p0.playerDist > 0.9, 'starts at range');
  assert.equal(p0.dueBeats.length, 0, 'no beat at t=0');
  fired.push(...sampleFinisher(def, 0.2, fired).dueBeats);
  assert.deepEqual(fired, [0], 'first beat fires once');
  const mid = sampleFinisher(def, def.finisher.duration * 0.6, fired);
  assert.ok(mid.playerDist < 0.3, 'glued to the boss mid-cinematic');
  assert.ok(mid.playerHeight === 0, 'landed by mid-cinematic');
  fired.push(...mid.dueBeats);
  const end = sampleFinisher(def, def.finisher.duration + 1, fired);
  assert.equal(end.n, 1, 'progress clamps');
  assert.ok(end.playerDist > 0.2, 'recoil on the final blow');
  assert.ok(end.bossShake > 0.2, 'boss convulses at the end');
  fired.push(...end.dueBeats);
  assert.equal(fired.length, def.finisher.beats.length, 'every beat fired exactly once');
  assert.equal(sampleFinisher(def, -5, []).n, 0, 'negative time clamps');
}

console.log('ALL UNIQUE BOSS & FINISHER TESTS PASSED!');
