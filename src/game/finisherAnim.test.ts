import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { BOSSES, FINISHER_RANGE, finisherPrompt, FINISHER_PROMPT_HIDE, FINISHER_PROMPT_SHOW } from './bosses';
import { sampleFinisherPose } from './weaponAnim';

const KEYS = ['hop', 'raise', 'crouch', 'lean', 'twist', 'weaponYaw', 'spread'] as const;

// --- the hero performs every beat of every boss finisher ---
for (const def of Object.values(BOSSES)) {
  const beats = def.finisher.beats;
  const D = def.finisher.duration;
  const at = (t: number) => sampleFinisherPose(beats, t, D);

  // Neutral at both ends: no pop when the cinematic starts or ends.
  for (const t of [0, D]) {
    const p = at(t);
    for (const k of KEYS) assert.ok(Math.abs(p[k]) < 1e-9, `${def.kind}: ${k} neutral at t=${t} (got ${p[k]})`);
    const turns = p.spin / (Math.PI * 2);
    assert.ok(Math.abs(turns - Math.round(turns)) < 1e-6, `${def.kind}: spin ends on a whole turn`);
  }

  // Smooth: no frame-to-frame jumps at 60 fps.
  let prev = at(0);
  for (let t = 1 / 60; t <= D; t += 1 / 60) {
    const cur = at(t);
    for (const k of KEYS) assert.ok(Math.abs(cur[k] - prev[k]) < 0.45, `${def.kind}: ${k} jumps at t=${t.toFixed(3)}`);
    assert.ok(Math.abs(cur.spin - prev.spin) < 0.9, `${def.kind}: spin is smooth`);
    prev = cur;
  }

  // It actually MOVES: a wind-up before each blow, a heavy impact on it.
  let travel = 0;
  prev = at(0);
  for (let t = 1 / 60; t <= D; t += 1 / 60) {
    const cur = at(t);
    travel += KEYS.reduce((s, k) => s + Math.abs(cur[k] - prev[k]), 0) + Math.abs(cur.spin - prev.spin);
    prev = cur;
  }
  assert.ok(travel > 3, `${def.kind}: the finisher has real motion (${travel.toFixed(2)})`);

  for (const b of beats) {
    const before = at(b.t - 0.12);
    const onBlow = at(b.t + 0.05);
    const moved = KEYS.some((k) => Math.abs(onBlow[k] - before[k]) > 0.15) || Math.abs(onBlow.spin - before.spin) > 0.3;
    assert.ok(moved, `${def.kind}: the body reacts at the ${b.kind} beat`);
  }
}

// --- beat kinds have their own look ---
{
  const one = (kind: string) => sampleFinisherPose([{ t: 1, kind }], 1.05, 2.2);
  assert.ok(one('slam').lean > 0.3 && one('slam').crouch < -0.1, 'a slam crushes down and forward');
  assert.ok(sampleFinisherPose([{ t: 1, kind: 'slam' }], 0.8, 2.2).raise > 0.8, 'the slam is preceded by a raised weapon');
  assert.ok(one('leap').hop > 0.1 && one('leap').raise > 0.8, 'a leap throws the arms up');
  assert.ok(sampleFinisherPose([{ t: 1, kind: 'spin' }], 1.6, 2.2).spin > 5, 'a spin beat turns the whole body');
  assert.ok(one('impale').twist > 0.1 && one('impale').lean > 0.3, 'an impale drives forward with a body twist');
  // Unknown kinds fall back to something sensible instead of crashing.
  assert.ok(Number.isFinite(one('mystery').lean));
  assert.equal(sampleFinisherPose([], 1, 2).lean, 0, 'no beats = no motion');
  assert.equal(sampleFinisherPose([{ t: 1, kind: 'slam' }], -1, 2).raise, 0, 'before the start = neutral');
}

// --- the Finish button: appears just before the finisher becomes possible, with hysteresis ---
{
  assert.deepEqual(finisherPrompt(false, 1, false), { show: false, inRange: false }, 'a healthy boss: no button');
  assert.deepEqual(finisherPrompt(false, 1, true), { show: false, inRange: false });

  // Armed, far away: the button is not there yet.
  assert.equal(finisherPrompt(true, 20, false).show, false);
  // It appears as you close in (just BEFORE you are in reach)…
  const near = finisherPrompt(true, FINISHER_PROMPT_SHOW - 0.1, false);
  assert.equal(near.show, true);
  assert.equal(near.inRange, false, 'visible but not yet in reach: it is warming up');
  // …and is ready once in reach.
  assert.deepEqual(finisherPrompt(true, FINISHER_RANGE - 0.1, false), { show: true, inRange: true });

  // Hysteresis: once shown it does not flicker away the moment the boss steps back a little.
  assert.equal(finisherPrompt(true, FINISHER_PROMPT_SHOW + 0.5, true).show, true);
  assert.equal(finisherPrompt(true, FINISHER_PROMPT_SHOW + 0.5, false).show, false);
  assert.equal(finisherPrompt(true, FINISHER_PROMPT_HIDE + 0.1, true).show, false, 'but it goes away when you really leave');
  assert.ok(FINISHER_PROMPT_SHOW > FINISHER_RANGE && FINISHER_PROMPT_HIDE > FINISHER_PROMPT_SHOW);
}

// --- integration: the execution is actually drawn, and the Android button follows the rules ---
{
  const root = process.cwd();
  const read = (f: string): string => fs.readFileSync(path.join(root, f), 'utf8');
  const engine = read('src/game/engine.ts');
  const touch = read('src/components/TouchControls.tsx');

  // During the frozen execution the models, effects and crowd are still updated (they used not to be).
  const frozen = engine.slice(engine.indexOf('if (this.updateFinisher(dt)) {'), engine.indexOf('this.updateFinisherArming();'));
  for (const call of ['this.updateEffects(dt)', 'this.syncFighterVisuals(dt)', 'this.animateSpectators(dt)', 'this.updateCamera(dt)']) {
    assert.ok(frozen.includes(call), `the finisher tableau runs ${call}`);
  }
  // The hero's pose + a weapon swing per beat.
  assert.ok(engine.includes('sampleFinisherPose('), 'the rig applies the finisher pose');
  assert.ok(engine.includes('finAnim.swingTimer = 0; // a fresh weapon swing on every beat'), 'a swing on every beat');
  assert.ok(engine.includes('finisher: this.finisherHud()'), 'the HUD gets the finisher state');

  // No keyboard text in the banner; the Android button only exists while a finish is possible.
  assert.ok(!engine.includes('PRESS X') && !engine.includes('нажми X'), 'the banner no longer names a key');
  assert.match(touch, /hud\.finisher \? \['finish'\]/, 'the Finish button is part of the layout only when available');
  assert.ok(!/hud\.boss/.test(touch), 'the button is no longer tied to merely having a boss on screen');
  assert.match(touch, /off=\{!hud\.finisher\.inRange\}/, 'it is dimmed until the execution is in reach');
}

console.log('ALL FINISHER ANIMATION TESTS PASSED!');
