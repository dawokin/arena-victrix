import assert from 'node:assert/strict';
import {
  ACTION_TTL_MS,
  ATTACK_THRESHOLD,
  STICK_DEADZONE,
  TouchInput,
  isAttackAim,
  stickFromDrag,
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

console.log('ALL TOUCH INPUT TESTS PASSED!');
