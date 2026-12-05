import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  ACTION_TTL_MS,
  AIM_ASSIST_RANGE,
  ATTACK_THRESHOLD,
  STICK_DEADZONE,
  TouchInput,
  isAttackAim,
  nearestTargetDir,
  stickFromDrag,
  touchAttackIntent,
  walkFactor,
} from './touchInput';

const near = (a: number, b: number, eps = 1e-9): boolean => Math.abs(a - b) < eps;

// --- stick maths ---
{
  const R = 60;
  // Inside the deadzone nothing happens (thumb jitter).
  const idle = stickFromDrag(3, -2, R);
  assert.deepEqual(idle, { x: 0, z: 0, magnitude: 0 });
  assert.deepEqual(stickFromDrag(0, 0, R), { x: 0, z: 0, magnitude: 0 });
  assert.deepEqual(stickFromDrag(10, 10, 0), { x: 0, z: 0, magnitude: 0 }, 'a zero-radius stick is inert');

  // Screen right = +x, screen down = +z (the camera never rotates).
  const right = stickFromDrag(R, 0, R);
  assert.ok(near(right.x, 1) && near(right.z, 0) && near(right.magnitude, 1));
  const up = stickFromDrag(0, -R, R);
  assert.ok(near(up.x, 0) && near(up.z, -1), 'dragging up on screen = −z (north on the sand)');
  const down = stickFromDrag(0, R / 2, R);
  assert.ok(near(down.z, 1) && down.magnitude > 0 && down.magnitude < 1);

  // Direction is always a unit vector; pushing past the radius clamps the strength to 1.
  const diag = stickFromDrag(100, 100, R);
  assert.ok(near(Math.hypot(diag.x, diag.z), 1), 'unit direction');
  assert.equal(diag.magnitude, 1, 'overshoot is clamped');

  // The deadzone is rescaled away: the first pixel past it starts at ~0, not at the deadzone.
  const edge = stickFromDrag(R * (STICK_DEADZONE + 0.001), 0, R);
  assert.ok(edge.magnitude > 0 && edge.magnitude < 0.01);
  // Strength grows monotonically with the drag.
  let prev = -1;
  for (let d = 0; d <= R; d += 3) {
    const m = stickFromDrag(d, 0, R).magnitude;
    assert.ok(m >= prev, 'monotonic');
    prev = m;
  }
}

// --- attack threshold & walking factor ---
{
  assert.equal(isAttackAim(0), false);
  assert.equal(isAttackAim(ATTACK_THRESHOLD - 0.01), false, 'a light touch only aims');
  assert.equal(isAttackAim(ATTACK_THRESHOLD), true, 'pushing the stick swings');
  assert.equal(walkFactor(0), 0);
  assert.equal(walkFactor(0.05), 0.4, 'never slower than a creep');
  assert.equal(walkFactor(0.7), 0.7);
  assert.equal(walkFactor(3), 1);
}

// --- state, queue and lifecycle ---
{
  const t = new TouchInput();
  assert.equal(t.enabled, false);
  assert.equal(t.moving, false, 'a disabled touch UI never reports movement');
  t.setMove({ x: 1, z: 0, magnitude: 1 });
  assert.equal(t.moving, false, 'still disabled');

  let notified = 0;
  const off = t.subscribe(() => notified++);
  t.setEnabled(true);
  t.setEnabled(true); // no-op
  assert.equal(notified, 1, 'listeners are told once per change');
  assert.equal(t.moving, true);

  // Attacking needs an active aim stick pushed past the threshold.
  t.setAim({ x: 0, z: -1, magnitude: 0.2 }, true);
  assert.equal(t.attacking, false);
  t.setAim({ x: 0, z: -1, magnitude: 0.8 }, true);
  assert.equal(t.attacking, true);
  t.setAim({ x: 0, z: -1, magnitude: 0.8 }, false);
  assert.equal(t.attacking, false, 'a released stick never attacks');

  // Held buttons.
  t.setHeld('block', true);
  assert.equal(t.held.block, true);
  assert.equal(t.held.grab, false);

  // One-shot presses are drained once, in order.
  t.press('dash', 1000);
  t.press('ability_e', 1010);
  assert.deepEqual(t.drain(1020), ['dash', 'ability_e']);
  assert.deepEqual(t.drain(1030), [], 'drained presses do not fire twice');

  // Stale presses (tapped while paused) are discarded.
  t.press('special', 0);
  assert.deepEqual(t.drain(ACTION_TTL_MS + 50), [], 'old presses are dropped');
  t.press('summon', 5000);
  assert.deepEqual(t.drain(5000 + ACTION_TTL_MS), ['summon'], 'right at the limit still counts');

  // The queue is bounded.
  for (let i = 0; i < 100; i++) t.press('dash', 10_000);
  assert.ok(t.drain(10_000).length <= 24, 'queue is bounded');

  // Reset releases everything.
  t.reset();
  assert.equal(t.moving, false);
  assert.equal(t.attacking, false);
  assert.equal(t.held.block, false);
  assert.deepEqual(t.drain(), []);

  // Disabling clears the controls and notifies.
  t.setMove({ x: 0, z: 1, magnitude: 1 });
  t.setEnabled(false);
  assert.equal(notified, 2);
  assert.equal(t.move.magnitude, 0, 'disabling resets the sticks');
  off();
  t.setEnabled(true);
  assert.equal(notified, 2, 'unsubscribed listeners stay quiet');
}

// --- Auto-attack option: tap = one swing; holding repeats ONLY when auto-attack is on ---
{
  const base = { autoAttack: true, attackHeld: false, prevAttackHeld: false, stickAttacking: false };
  // Nothing pressed → nothing happens (the weapon never swings by itself).
  assert.deepEqual(touchAttackIntent(base), { swingNow: false, hold: false });
  assert.deepEqual(touchAttackIntent({ ...base, autoAttack: false }), { swingNow: false, hold: false });

  // A fresh tap always swings once, in both modes.
  assert.equal(touchAttackIntent({ ...base, attackHeld: true }).swingNow, true);
  assert.equal(touchAttackIntent({ ...base, autoAttack: false, attackHeld: true }).swingNow, true);
  // Still held next tick → no second tap.
  assert.equal(touchAttackIntent({ ...base, attackHeld: true, prevAttackHeld: true }).swingNow, false);

  // Auto-attack ON: holding the button or pushing the aim stick keeps swinging.
  assert.equal(touchAttackIntent({ ...base, attackHeld: true, prevAttackHeld: true }).hold, true);
  assert.equal(touchAttackIntent({ ...base, stickAttacking: true }).hold, true);
  // Auto-attack OFF: holding does NOTHING extra, and the aim stick only aims.
  const off = { ...base, autoAttack: false };
  assert.equal(touchAttackIntent({ ...off, attackHeld: true, prevAttackHeld: true }).hold, false);
  assert.equal(touchAttackIntent({ ...off, stickAttacking: true }).hold, false, 'the stick never attacks on its own');
  assert.equal(touchAttackIntent({ ...off, stickAttacking: true, attackHeld: true }).swingNow, true, 'but the button still swings');

  // The shared state defaults to auto-attack and releases the attack button on reset.
  const t = new TouchInput();
  assert.equal(t.autoAttack, true);
  t.setHeld('attack', true);
  assert.equal(t.held.attack, true);
  t.reset();
  assert.equal(t.held.attack, false);
}

// --- Aim assist: an attack turns toward the nearest enemy in range ---
{
  assert.equal(nearestTargetDir(0, 0, []), null);
  assert.equal(nearestTargetDir(0, 0, [{ x: AIM_ASSIST_RANGE + 1, z: 0 }]), null, 'out of range is ignored');
  const d = nearestTargetDir(0, 0, [{ x: 6, z: 0 }, { x: 0, z: -3 }, { x: -2, z: 5 }])!;
  assert.ok(near(d.x, 0) && near(d.z, -1), 'picks the nearest one (3 units north)');
  const diag = nearestTargetDir(1, 1, [{ x: 4, z: 5 }])!;
  assert.ok(near(Math.hypot(diag.x, diag.z), 1), 'unit direction');
  assert.equal(nearestTargetDir(2, 2, [{ x: 2, z: 2 }]), null, 'a target exactly on top gives no direction');
}

// --- Regression: phantom mouse events on touch devices froze the hero's facing ---
{
  const root = process.cwd();
  const engine = fs.readFileSync(path.join(root, 'src/game/engine.ts'), 'utf8');
  const remote = fs.readFileSync(path.join(root, 'src/game/remoteArena.ts'), 'utf8');
  // The stale-cursor re-cast must not run on touch devices (it overwrote the joystick aim every frame).
  assert.match(engine, /private refreshAimFromCursor\(\): void \{[\s\S]{0,400}?if \(touchInput\.enabled\) return;/);
  for (const handler of ['onMouseMove', 'onMouseDown', 'onMouseUp']) {
    assert.match(engine, new RegExp(`private ${handler} = \\(e: MouseEvent\\): void => \\{[\\s\\S]{0,120}?if \\(touchInput\\.enabled\\) return;`), `host ${handler} ignores touch-generated mouse events`);
    assert.match(remote, new RegExp(`private ${handler} = \\(e: MouseEvent\\) => \\{[\\s\\S]{0,160}?if \\(touchInput\\.enabled\\) return;`), `guest ${handler} ignores touch-generated mouse events`);
  }
  assert.match(remote, /private updateAimFromNdc\(\): void \{\s*if \(touchInput\.enabled/);
}

console.log('ALL TOUCH INPUT TESTS PASSED!');
