import assert from 'node:assert/strict';
import {
  AbilityIdForAnim,
  CAST_PROFILES,
  LEAP_AIR_TIME,
  ROLL_DURATION,
  SPEAR_CHARGE_DURATION,
  sampleCast,
  sampleRoll,
  sampleSpearCharge,
} from './weaponAnim';

const ids = Object.keys(CAST_PROFILES) as AbilityIdForAnim[];
const channels = ['hop', 'raise', 'crouch', 'lean', 'twist', 'weaponYaw', 'spread'] as const;

// Every cast starts and ends at the neutral pose, so abilities never pop in or out.
for (const id of ids) {
  const d = CAST_PROFILES[id].duration;
  for (const t of [0, d]) {
    const pose = sampleCast(id, t);
    for (const ch of channels) {
      assert.ok(Math.abs(pose[ch]) < 1e-6, `${id}: ${ch} is neutral at t=${t} (got ${pose[ch]})`);
    }
  }
  // The pose is continuous: no frame-to-frame jump bigger than a sane step at 60 fps (the pilum release is deliberately snappy).
  let prev = sampleCast(id, 0);
  for (let t = 1 / 60; t <= d; t += 1 / 60) {
    const cur = sampleCast(id, t);
    for (const ch of channels) {
      assert.ok(Math.abs(cur[ch] - prev[ch]) < 0.5, `${id}: ${ch} jumps at t=${t.toFixed(3)}`);
    }
    prev = cur;
  }
  // Out of range = idle.
  assert.equal(sampleCast(id, d + 0.5).spin, 0);
  assert.equal(sampleCast(id, -0.1).raise, 0);
}

// The leap pose must squash on landing (after LEAP_AIR_TIME) and be airborne-tucked before it.
const leapD = CAST_PROFILES.seismic_leap.duration;
assert.ok(leapD > LEAP_AIR_TIME + 0.1, 'leap pose leaves time for a landing recovery');
assert.ok(sampleCast('seismic_leap', 0.04).crouch < -0.1, 'crouch before take-off');
assert.ok(sampleCast('seismic_leap', LEAP_AIR_TIME * 0.6).lean > 0.2, 'forward tuck in the air');
assert.ok(sampleCast('seismic_leap', LEAP_AIR_TIME + 0.05).crouch < -0.3, 'landing squash');

// Whirlwind: a full revolution, wide arms, blade out.
assert.ok(Math.abs(sampleCast('whirlwind', CAST_PROFILES.whirlwind.duration).spin - Math.PI * 2) < 1e-6);
const whirlMid = sampleCast('whirlwind', CAST_PROFILES.whirlwind.duration / 2);
assert.ok(whirlMid.spread > 0.3 && whirlMid.weaponYaw > 0.3, 'whirlwind extends arms and blade');

// Pilum volley winds back (leans back, twists) before the throw (leans forward).
const draw = sampleCast('pilum_volley', CAST_PROFILES.pilum_volley.duration * 0.28);
const throwP = sampleCast('pilum_volley', CAST_PROFILES.pilum_volley.duration * 0.46);
assert.ok(draw.lean < 0 && throwP.lean > 0.2, 'pilum: draw back, then throw forward');

// War cry: crouch, open the chest (lean back), then slam forward.
const wc = CAST_PROFILES.war_cry.duration;
assert.ok(sampleCast('war_cry', wc * 0.24).crouch < -0.1, 'war cry gathers first');
assert.ok(sampleCast('war_cry', wc * 0.5).lean < -0.1, 'war cry opens the chest');
assert.ok(sampleCast('war_cry', wc * 0.88).lean > 0.1, 'war cry ends in a slam');

console.log('ability cast animation poses: OK');

// Roll: a forward somersault that starts and ends upright (2π is a full turn) and pivots on the hips.
{
  const TAU = Math.PI * 2;
  const norm = (a: number): number => Math.atan2(Math.sin(a), Math.cos(a));
  assert.ok(Math.abs(norm(sampleRoll(0).pitch)) < 1e-9, 'roll starts upright');
  assert.ok(Math.abs(norm(sampleRoll(ROLL_DURATION).pitch)) < 1e-6, 'roll ends upright (a whole number of turns)');
  assert.ok(sampleRoll(ROLL_DURATION * 0.5).pitch > Math.PI, 'mid-roll the body is past upside-down');
  assert.ok(sampleRoll(ROLL_DURATION * 0.5).pivotHips === true, 'rolls pivot about the hips');
  let prev = sampleRoll(0).pitch;
  for (let t = 1 / 60; t <= ROLL_DURATION; t += 1 / 60) {
    const cur = sampleRoll(t).pitch;
    assert.ok(cur >= prev - 0.15 && cur - prev < 1.2, `roll pitch advances smoothly at t=${t.toFixed(3)}`);
    prev = cur;
  }
  assert.ok(prev <= TAU + 0.2, 'roll does not over-rotate');
}

// The spear-charge pose must not outlive the 0.3 s dash by more than a short recovery.
assert.ok(SPEAR_CHARGE_DURATION >= 0.3 && SPEAR_CHARGE_DURATION <= 0.4, 'charge pose matches the dash length');
assert.ok(sampleSpearCharge(SPEAR_CHARGE_DURATION * 0.5).pitch > 0.3, 'charge leans in');
console.log('roll & charge poses: OK');
