import assert from 'node:assert/strict';
import {
  applyLocationToWave,
  eventInterval,
  getLocation,
  isLocationConquered,
  isLocationUnlocked,
  LOCATIONS,
  LocationId,
  recordLocationWave,
} from './locations';
import { EMPTY_META, MetaSave } from './meta';
import { AFFIXES, getWaveConfig } from './waves';
import { DEFAULT_GRADE, GRADE_PRESETS } from './graphics';

const fresh = (): MetaSave => ({ ...EMPTY_META, levels: {}, locations: {}, conquered: [] });

// 1. Campaign structure: five distinct arenas that escalate in every dimension
{
  assert.equal(LOCATIONS.length, 5);
  const ids = new Set(LOCATIONS.map((l) => l.id));
  assert.equal(ids.size, LOCATIONS.length, 'location ids must be unique');
  LOCATIONS.forEach((loc, i) => {
    assert.equal(loc.order, i, 'order must follow the campaign route');
    assert.ok(loc.name.en && loc.name.ru, `${loc.id} needs EN+RU names`);
    assert.ok(loc.gimmick.en && loc.gimmick.ru, `${loc.id} needs EN+RU gimmick text`);
    assert.ok(loc.description.en && loc.description.ru);
    assert.match(loc.accent, /^#[0-9a-f]{6}$/i);
    assert.ok(loc.tags.length > 0, 'every arena needs at least one hazard identity');
    if (loc.signatureAffix) assert.ok(AFFIXES[loc.signatureAffix], `${loc.id} signature affix must exist`);
    if (i > 0) {
      const prev = LOCATIONS[i - 1];
      assert.ok(loc.goalWave > prev.goalWave, 'goal waves must climb');
      assert.ok(loc.difficulty > prev.difficulty, 'difficulty must climb');
      assert.ok(loc.laurelMult > prev.laurelMult, 'harder arenas must pay more laurels');
      assert.ok(loc.conquestLaurels > prev.conquestLaurels, 'conquest bounties must climb');
    }
  });
  assert.equal(getLocation('colosseum').friction, 1);
  assert.ok(getLocation('danube').friction < 0.5, 'the frozen Danube must be slick');
  assert.equal(getLocation('nowhere').id, 'colosseum', 'unknown ids fall back to the Colosseum');
  assert.ok(getLocation('pompeii').event, 'Pompeii must rain meteors');
  assert.equal(getLocation('colosseum').event, null, 'the Colosseum has no weather events');
}

// 2. Locations reshape the endless wave director
{
  const base1 = getWaveConfig(1);
  const colo1 = applyLocationToWave(base1, getLocation('colosseum'));
  assert.equal(colo1.statScale, base1.statScale, 'the Colosseum is the baseline');
  assert.equal(colo1.eliteChance, 0, 'no affixes yet means no elites');

  const base2 = getWaveConfig(2);
  const pomp2 = applyLocationToWave(base2, getLocation('pompeii'));
  assert.ok(pomp2.affixPool.includes('burning'), 'signature affix arrives early');
  assert.ok(pomp2.eliteChance > 0, 'signature affix enables elites from wave 2');
  assert.ok(Math.abs(pomp2.statScale - base2.statScale * 1.85) < 1e-9);
  assert.ok(pomp2.clearDenarii > base2.clearDenarii, 'richer arenas pay more per wave');

  const pomp1 = applyLocationToWave(base1, getLocation('pompeii'));
  assert.ok(!pomp1.composition.includes('champion'), 'champions must not appear on wave 1');
  const base6 = getWaveConfig(6);
  const pomp6 = applyLocationToWave(base6, getLocation('pompeii'));
  const champs = (c: string[]) => c.filter((a) => a === 'champion').length;
  assert.ok(champs(pomp6.composition) > champs(base6.composition), 'Pompeii fields extra champions');

  const germ5 = applyLocationToWave(getWaveConfig(5), getLocation('germania'));
  assert.ok(germ5.affixPool.includes('frenzied'), 'Germania tribesmen fight in a frenzy');
  assert.ok(germ5.eliteChance <= 0.95);
}

// 3. Conquest & unlock chain (DEMO build keeps every arena selectable)
{
  let save = fresh();
  assert.equal(isLocationUnlocked('colosseum', save), true);
  // DEMO: all arenas are open from the start; gating is disabled.
  assert.equal(isLocationUnlocked('carthage', save), true);

  let res = recordLocationWave(save, 'colosseum', 7);
  assert.equal(res.newlyConquered, false);
  assert.equal(res.save.locations.colosseum, 7);
  assert.equal(res.bounty, 0);
  save = res.save;

  res = recordLocationWave(save, 'colosseum', 8);
  assert.equal(res.newlyConquered, true, 'surviving the goal wave conquers the arena');
  assert.equal(res.bounty, getLocation('colosseum').conquestLaurels);
  assert.equal(res.save.laurels, save.laurels + res.bounty);
  assert.equal(res.unlocked?.id, 'carthage');
  save = res.save;
  assert.ok(isLocationConquered('colosseum', save));
  assert.ok(isLocationUnlocked('carthage', save));
  assert.ok(isLocationUnlocked('germania', save), 'DEMO: later arenas are also open');

  res = recordLocationWave(save, 'colosseum', 12);
  assert.equal(res.newlyConquered, false, 'conquest pays only once');
  assert.equal(res.bounty, 0);
  assert.equal(res.save.locations.colosseum, 12, 'best wave still updates');

  res = recordLocationWave(res.save, 'colosseum', 3);
  assert.equal(res.save.locations.colosseum, 12, 'a worse run never lowers the record');

  // Conquer the rest of the route
  save = res.save;
  for (const loc of LOCATIONS.slice(1)) {
    assert.ok(isLocationUnlocked(loc.id, save), `${loc.id} should be open by now`);
    const r = recordLocationWave(save, loc.id, loc.goalWave);
    assert.equal(r.newlyConquered, true);
    save = r.save;
  }
  assert.equal(save.conquered.length, LOCATIONS.length);
  const last = recordLocationWave(fresh(), 'pompeii', 99);
  assert.equal(last.unlocked, null, 'the final arena unlocks nothing further');
}

// 4. Weather strikes get more frequent as waves climb
{
  assert.equal(eventInterval(getLocation('colosseum'), 5), Infinity);
  const pomp = getLocation('pompeii');
  const mean = (wave: number) => {
    let sum = 0;
    for (let i = 0; i < 400; i++) sum += eventInterval(pomp, wave);
    return sum / 400;
  };
  for (let i = 0; i < 50; i++) {
    const v = eventInterval(pomp, 1);
    assert.ok(v > 0 && v <= pomp.event!.interval[1]);
  }
  assert.ok(mean(15) < mean(1) * 0.75, 'late waves should bring strikes noticeably faster');
}



// 5. Every arena has its own cinematic grade, and the grades are distinct & sane
{
  for (const loc of LOCATIONS) {
    const g = GRADE_PRESETS[loc.id];
    assert.ok(g, `${loc.id} needs a grade preset`);
    assert.ok((g.bloomStrength ?? 0) > 0.2 && (g.bloomStrength ?? 9) < 1.6, 'bloom must stay tasteful');
    assert.ok((g.bloomThreshold ?? 0) >= 0.3, 'threshold must not bloom the whole scene');
    assert.ok((g.saturation ?? 0) > 0.7 && (g.saturation ?? 9) < 1.4);
    assert.ok((g.contrast ?? 0) > 0.9 && (g.contrast ?? 9) < 1.4);
    assert.ok(g.tint, `${loc.id} needs a tint colour`);
  }
  const ids = new Set(LOCATIONS.map((l) => l.id));
  for (const key of Object.keys(GRADE_PRESETS)) {
    assert.ok(ids.has(key as LocationId), `unknown grade preset ${key}`);
  }

  // Night/volcano arenas must bloom harder than the sunny Colosseum
  assert.ok(GRADE_PRESETS.germania!.bloomStrength! > GRADE_PRESETS.colosseum!.bloomStrength!);
  assert.ok(GRADE_PRESETS.pompeii!.bloomStrength! > GRADE_PRESETS.colosseum!.bloomStrength!);
  assert.ok(GRADE_PRESETS.pompeii!.bloomThreshold! < GRADE_PRESETS.colosseum!.bloomThreshold!);
  assert.ok(DEFAULT_GRADE.grain > 0 && DEFAULT_GRADE.grain < 0.2);
}

console.log('ALL LOCATION & CAMPAIGN TESTS PASSED!');
