import * as THREE from 'three';
import { FighterVisual } from './meshFactory';
import { FighterState } from './types';
import type { CastPose, MotionPose } from './weaponAnim';

const DOWN = new THREE.Vector3(0, -1, 0);
const UPPER_LEN = 0.36;
const FORE_LEN = 0.36;

/**
 * Analytic two-bone IK in a single local space (hips). Returns the shoulder and
 * elbow quaternions that place the hand on `target`, bending the elbow toward
 * `poleHint`. Reach is clamped so the arm never inverts; when the target is just
 * out of reach the arm points straight at it (reads as a firm grip).
 */
export function solveArmIK(
  shoulder: THREE.Vector3,
  target: THREE.Vector3,
  poleHint: THREE.Vector3,
  L1 = UPPER_LEN,
  L2 = FORE_LEN
): { arm: THREE.Quaternion; fore: THREE.Quaternion; hand: THREE.Vector3 } {
  const dir = new THREE.Vector3().subVectors(target, shoulder);
  let d = dir.length();
  const maxReach = L1 + L2 - 0.005;
  const minReach = Math.abs(L1 - L2) + 0.02;
  d = Math.max(minReach, Math.min(maxReach, d));
  if (dir.lengthSq() < 1e-8) dir.set(0, -1, 0);
  dir.normalize();
  const hand = new THREE.Vector3().copy(shoulder).addScaledVector(dir, d);

  // Distance from shoulder to the elbow's projection on the shoulder→hand line.
  const a = (L1 * L1 - L2 * L2 + d * d) / (2 * d);
  const h = Math.sqrt(Math.max(0, L1 * L1 - a * a));
  // Component of the pole perpendicular to the aim direction.
  const pole = new THREE.Vector3().copy(poleHint).addScaledVector(dir, -poleHint.dot(dir));
  if (pole.lengthSq() < 1e-6) pole.set(0, 0, -1).addScaledVector(dir, -dir.z);
  pole.normalize();
  const elbow = new THREE.Vector3()
    .copy(shoulder)
    .addScaledVector(dir, a)
    .addScaledVector(pole, h);

  const arm = new THREE.Quaternion().setFromUnitVectors(
    DOWN,
    new THREE.Vector3().subVectors(elbow, shoulder).normalize()
  );
  const foreWorld = new THREE.Quaternion().setFromUnitVectors(
    DOWN,
    new THREE.Vector3().subVectors(hand, elbow).normalize()
  );
  const fore = arm.clone().invert().multiply(foreWorld);
  return { arm, fore, hand };
}

const _gripMain = new THREE.Vector3();
const _gripOff = new THREE.Vector3();
const _poleR = new THREE.Vector3(0.5, -0.5, -0.35);
const _poleL = new THREE.Vector3(-0.5, -0.5, -0.35);

/**
 * Drives BOTH arms onto the weapon's grip anchors so a two-handed weapon is
 * genuinely held in two hands and both hands travel with every swing/charge.
 * Must run AFTER the engine has posed weaponPivot for the frame.
 */
export function poseTwoHandedGrip(vis: FighterVisual): void {
  const pivot = vis.weaponPivot;
  pivot.updateMatrix();
  // Grip anchors live in weaponPivot space; bring them into hips space.
  _gripMain.copy(vis.gripMain.position).applyMatrix4(pivot.matrix);
  _gripOff.copy(vis.gripOff.position).applyMatrix4(pivot.matrix);

  const rShoulder = vis.rightArm.position;
  const lShoulder = vis.leftArm.position;

  const r = solveArmIK(rShoulder, _gripMain, _poleR);
  vis.rightArm.quaternion.copy(r.arm);
  vis.rightForearm.quaternion.copy(r.fore);

  const l = solveArmIK(lShoulder, _gripOff, _poleL);
  vis.leftArm.quaternion.copy(l.arm);
  vis.leftForearm.quaternion.copy(l.fore);
}

/**
 * Articulated animation layer for the gladiator rigs.
 *
 * The engine keeps ownership of `bodyGroup.rotation.y` (facing), `weaponPivot` (swing pose)
 * and `shieldGroup` (block pose); this module derives everything else — walk cycle, arm
 * follow-through, cape & plume sway, pteruges swing, hit flash and recoil — from those
 * values plus fighter state, so the two never fight over the same transform.
 */
export function animateRig(
  vis: FighterVisual,
  f: FighterState,
  dt: number,
  time: number,
  opts: { friction: number }
): void {
  const hips = vis.hips;
  const speed = Math.hypot(f.vx, f.vz);
  const airborne = f.y > 0.12;

  const swingRot = vis.weaponPivot.rotation;

  // Smoothed animation state (critically damped springs, not instant snapping).
  vis.lean = THREE.MathUtils.lerp(vis.lean, THREE.MathUtils.clamp(speed / 11, 0, 1), Math.min(1, dt * 7));
  vis.windupBlend = THREE.MathUtils.lerp(
    vis.windupBlend,
    f.windupTimer > 0 ? 1 - f.windupTimer / Math.max(0.01, f.windupTotal) : 0,
    Math.min(1, dt * 18)
  );
  vis.hurtBlend = Math.max(0, f.hitFlashTimer / 0.16);

  /* ---- walk / run cycle ---- */
  const gait = f.isPlayer && f.berserkTimer > 0 ? 1.35 : 1;
  vis.phase += dt * (2.2 + speed * 1.85) * gait;
  const ph = vis.phase;
  const stride = Math.min(1, speed / 7) * (airborne ? 0.25 : 1);

  for (let i = 0; i < vis.legs.length; i++) {
    const leg = vis.legs[i];
    const dir = i === 0 ? 1 : -1;
    const swing = Math.sin(ph) * dir * stride;
    leg.thigh.rotation.x = swing * 0.95;
    // Knee bends more on the backstroke, straightens on the planting leg
    leg.shin.rotation.x = Math.max(0, -Math.sin(ph + 0.6)) * dir * stride * 1.25 + stride * 0.12;
    leg.thigh.rotation.z = dir * (0.05 + stride * 0.06) * Math.cos(ph * 0.5);
  }

  // Hips bob & counter-rotate against the stride
  const bob = Math.abs(Math.sin(ph)) * stride * 0.11 + (airborne ? 0.05 : 0);
  hips.position.y = THREE.MathUtils.lerp(hips.position.y, bob, Math.min(1, dt * 16));
  hips.rotation.z = THREE.MathUtils.lerp(
    hips.rotation.z,
    Math.sin(ph) * stride * 0.075 + (f.isGrabbed ? Math.sin(time * 16) * 0.2 : 0),
    Math.min(1, dt * 12)
  );
  hips.rotation.x = THREE.MathUtils.lerp(
    hips.rotation.x,
    stride * 0.1 + vis.lean * 0.14 + (airborne ? -0.18 : 0) + (f.blocking ? 0.06 : 0) - vis.hurtBlend * 0.16,
    Math.min(1, dt * 10)
  );

  /* ---- torso breathing / berserk heave ---- */
  const breathe = f.berserkTimer > 0 ? 0.055 : 0.022;
  const rate = f.berserkTimer > 0 ? 9 : 2.4;
  vis.torso.scale.set(
    1 + Math.sin(time * rate) * breathe * 0.5,
    1 + Math.sin(time * rate) * breathe,
    1 + Math.sin(time * rate) * breathe * 0.5
  );
  // Torso counter-rotates during a windup then unwinds through the strike.
  hips.rotation.y = THREE.MathUtils.lerp(
    hips.rotation.y,
    vis.windupBlend * 0.34 - (swingRot.y > 0 ? swingRot.y * 0.45 : 0) - vis.hurtBlend * 0.2,
    Math.min(1, dt * 14)
  );

  /* ---- arms ----
   * Two-handed / dual weapons drive BOTH arms with IK onto the weapon's grip
   * anchors (poseTwoHandedGrip, run after the weapon pose is final). Only the
   * one-handed shield build poses the arms here, so the systems never fight. */
  const wp = vis.weaponPivot.rotation;
  const swingAmount = THREE.MathUtils.clamp(Math.abs(wp.x) + Math.abs(wp.y) * 0.6, 0, 1.6);
  if (!vis.twoHanded) {
    vis.rightArm.rotation.x = THREE.MathUtils.lerp(
      vis.rightArm.rotation.x,
      -0.25 + wp.x * 1.15 - stride * Math.sin(ph) * 0.35 - vis.windupBlend * 0.55 + vis.hurtBlend * 0.3,
      Math.min(1, dt * 22)
    );
    vis.rightArm.rotation.z = THREE.MathUtils.lerp(
      vis.rightArm.rotation.z,
      -0.34 + wp.y * 0.7,
      Math.min(1, dt * 20)
    );
    vis.rightForearm.rotation.x = THREE.MathUtils.lerp(
      vis.rightForearm.rotation.x,
      -0.42 - swingAmount * 0.55,
      Math.min(1, dt * 20)
    );

    /* ---- left arm reaches toward the shield the engine posed ---- */
    const sg = vis.shieldGroup.position;
    const raise = THREE.MathUtils.clamp((sg.z - 0.28) / 0.36, -0.4, 1.4);
    vis.leftArm.rotation.x = THREE.MathUtils.lerp(
      vis.leftArm.rotation.x,
      -0.3 - raise * 0.75 + stride * Math.sin(ph) * 0.35,
      Math.min(1, dt * 16)
    );
    vis.leftArm.rotation.z = THREE.MathUtils.lerp(
      vis.leftArm.rotation.z,
      0.42 - (sg.x + 0.56) * 0.55,
      Math.min(1, dt * 16)
    );
    vis.leftForearm.rotation.x = THREE.MathUtils.lerp(
      vis.leftForearm.rotation.x,
      -0.75 - raise * 0.5,
      Math.min(1, dt * 16)
    );
  }

  /* ---- swing trail ribbon ---- */
  if (vis.trail) {
    const tm = vis.trail.material as THREE.MeshBasicMaterial;
    const targetOpacity = swingAmount > 0.35 ? Math.min(0.85, (swingAmount - 0.35) * 1.1) : 0;
    tm.opacity = THREE.MathUtils.lerp(tm.opacity, targetOpacity, Math.min(1, dt * 26));
    vis.trail.visible = tm.opacity > 0.02;
    vis.trail.rotation.z = -wp.y * 0.9;
    const s = 0.8 + swingAmount * 0.5;
    vis.trail.scale.set(s, s, 1);
  }

  /* ---- cape, plume & skirt: secondary motion ---- */
  const drag = THREE.MathUtils.clamp(speed / 9, 0, 1);
  if (vis.cape) {
    vis.cape.rotation.x = THREE.MathUtils.lerp(
      vis.cape.rotation.x,
      -0.12 - drag * 0.85 - (airborne ? 0.4 : 0) - vis.hurtBlend * 0.3,
      Math.min(1, dt * 9)
    );
    for (let i = 0; i < vis.capeSegs.length; i++) {
      const seg = vis.capeSegs[i];
      const k = (i + 1) / vis.capeSegs.length;
      seg.rotation.x =
        Math.sin(time * (5 + drag * 9) - i * 0.75) * (0.06 + drag * 0.22) * k -
        drag * 0.3 * k;
    }
  }
  if (vis.plume) {
    vis.plume.rotation.x = THREE.MathUtils.lerp(
      vis.plume.rotation.x,
      -drag * 0.5 + Math.sin(time * 6.5) * 0.06,
      Math.min(1, dt * 8)
    );
    vis.plume.rotation.z = Math.sin(time * 4.2 + f.x) * (0.05 + drag * 0.14);
  }
  for (let i = 0; i < vis.pteruges.length; i++) {
    const strip = vis.pteruges[i];
    const k = i / Math.max(1, vis.pteruges.length);
    strip.rotation.x =
      Math.sin(time * (4 + drag * 8) + k * 6.28) * (0.05 + drag * 0.2) + stride * 0.16;
    strip.rotation.z = Math.cos(time * 3.1 + k * 6.28) * 0.05;
  }

  /* ---- head tracks movement, idle looks around, hit flinch ---- */
  const head = vis.headGroup;
  if (head) {
    const idleLook = Math.sin(time * 0.8 + f.x * 0.2) * 0.14;
    const runLook = Math.sin(ph) * stride * 0.08;
    head.rotation.y = THREE.MathUtils.lerp(
      head.rotation.y,
      idleLook + runLook - vis.windupBlend * 0.2,
      Math.min(1, dt * 6)
    );
    head.rotation.x = THREE.MathUtils.lerp(
      head.rotation.x,
      vis.lean * 0.09 + vis.hurtBlend * -0.28 + (f.blocking ? 0.1 : 0),
      Math.min(1, dt * 10)
    );
  }

  /* ---- stun wobble, grabbed flailing, slow shuffle ---- */
  if (f.stunTimer > 0) {
    vis.bodyGroup.rotation.z = Math.sin(time * 11) * 0.13;
    vis.bodyGroup.rotation.x = Math.sin(time * 7.3) * 0.07;
  } else if (!f.isGrabbed) {
    vis.bodyGroup.rotation.x = THREE.MathUtils.lerp(vis.bodyGroup.rotation.x, 0, Math.min(1, dt * 10));
  }
  if (f.slowTimer > 0 && f.stunTimer <= 0) {
    // Snared: legs churn uselessly
    for (const leg of vis.legs) leg.thigh.rotation.x *= 1 + Math.sin(time * 22) * 0.25;
  }

  /* ---- hit flash & material response ---- */
  const flash = THREE.MathUtils.clamp(f.hitFlashTimer / 0.16, 0, 1);
  const counterGlow = THREE.MathUtils.clamp(f.counterGlowTimer / 0.55, 0, 1);
  const berserk = f.isPlayer && f.berserkTimer > 0 ? 1 : 0;
  const exhaust = f.isPlayer && f.exhaustTimer > 0 ? 1 : 0;
  const rally = f.faction === 'conscript' && f.rallyTimer > 0 ? 1 : 0;
  const bleed = f.bleedTimer > 0 ? Math.min(1, f.bleedDps / 8) : 0;

  for (const mat of vis.mats) {
    if (!mat.emissive) continue;
    // Base emissive is owned by the engine for weapons; only touch body materials.
    if (mat.userData.weaponMat) continue;
    const r =
      flash * 1.5 +
      counterGlow * 0.5 +
      berserk * (0.45 + Math.sin(time * 14) * 0.2) +
      rally * 0.3 +
      bleed * 0.18;
    const g = counterGlow * 1.1 + rally * 0.12 + berserk * 0.06;
    const b = exhaust * 0.05;
    mat.emissive.setRGB(r, g, b);
    mat.emissiveIntensity = 1;
  }

  // Recoil: knocked-back fighters lean away from the blow
  vis.recoil = Math.max(0, vis.recoil - dt * 4.5);
  if (flash > 0.5 && vis.recoil < 0.1) vis.recoil = 0.55;
  hips.position.z = THREE.MathUtils.lerp(hips.position.z, -vis.recoil * 0.28, Math.min(1, dt * 14));

  /* ---- ice: skaters lean and skid ---- */
  if (opts.friction < 1) {
    const lean = THREE.MathUtils.clamp(speed / 8, 0, 1) * 0.22;
    hips.rotation.x -= lean * 0.6;
    for (const leg of vis.legs) leg.thigh.rotation.x *= 0.55;
  }
}


/** What was layered onto each rig last frame, so it can be peeled off before the rig re-animates. */
const appliedCast = new WeakMap<FighterVisual, CastPose>();

/**
 * Removes last frame's cast offsets. The rig lerps several channels from their previous
 * value, so leaving the offsets in would feed them back and amplify the pose ~3×.
 * (Yaw spin and body lean are re-assigned from scratch by the caller every frame.)
 */
export function clearCastPose(vis: FighterVisual): void {
  const c = appliedCast.get(vis);
  if (!c) return;
  appliedCast.delete(vis);
  vis.hips.position.y -= c.hop + c.crouch;
  vis.hips.rotation.y -= c.twist;
  vis.weaponPivot.rotation.x += c.raise * 0.6;
  vis.weaponPivot.rotation.y -= c.weaponYaw;
  vis.rightArm.rotation.x += c.raise * 0.5;
  vis.leftArm.rotation.x += c.raise * 0.5;
  vis.rightArm.rotation.z += c.spread * 0.6;
  vis.leftArm.rotation.z -= c.spread * 0.6;
  const bend = Math.max(0, -c.crouch);
  for (const leg of vis.legs) {
    leg.thigh.rotation.x += bend * 0.9;
    leg.shin.rotation.x -= bend * 1.2;
  }
}

/**
 * Layers an ability cast pose on top of the already-animated rig (call after animateRig and
 * the swing pose). Shared by the host engine and the remote client so both show the same cast.
 */
export function applyCastPose(vis: FighterVisual, cast: CastPose): void {
  vis.bodyGroup.rotation.y += cast.spin;
  vis.bodyGroup.rotation.x += cast.lean;
  vis.hips.position.y += cast.hop + cast.crouch;
  vis.hips.rotation.y += cast.twist;
  vis.weaponPivot.rotation.x -= cast.raise * 0.6;
  vis.weaponPivot.rotation.y += cast.weaponYaw;
  vis.rightArm.rotation.x -= cast.raise * 0.5;
  vis.leftArm.rotation.x -= cast.raise * 0.5;
  vis.rightArm.rotation.z -= cast.spread * 0.6;
  vis.leftArm.rotation.z += cast.spread * 0.6;
  // Knees bend with the crouch so a squat reads as a squat, not a sinking statue.
  const bend = Math.max(0, -cast.crouch);
  for (const leg of vis.legs) {
    leg.thigh.rotation.x -= bend * 0.9;
    leg.shin.rotation.x += bend * 1.2;
  }
  appliedCast.set(vis, cast);
}

/**
 * Roll / spear-charge / weapon-special body pose, applied after animateRig and the swing pose.
 * Shared by the host engine and the remote client so both screens show the same movement art.
 */
export function applyMotionPose(vis: FighterVisual, motion: MotionPose): void {
  if (motion.pivotHips) {
    // Somersault about the hips, not the feet: shift the whole body so the hip joint stays
    // put while it rotates, and cancel the knee-crouch drop so the head never dips into the sand.
    const h = 0.95;
    const dz = -h * Math.sin(motion.pitch);
    const yaw = vis.bodyGroup.rotation.y;
    vis.bodyGroup.position.set(
      Math.sin(yaw) * dz,
      h * (1 - Math.cos(motion.pitch)) + Math.max(0, -motion.crouch),
      Math.cos(yaw) * dz
    );
  }
  vis.bodyGroup.rotation.x = motion.pitch;
  vis.bodyGroup.rotation.z = motion.roll;
  vis.hips.position.y += motion.crouch;
  vis.weaponPivot.rotation.x += motion.weaponPitch;
  vis.weaponPivot.rotation.y += motion.weaponYaw;
  if (vis.trail) {
    const tm = vis.trail.material as THREE.MeshBasicMaterial;
    tm.opacity = Math.max(tm.opacity, motion.trail * 0.3);
    vis.trail.visible = tm.opacity > 0.02;
  }
}


/* ------------------------------------------------------------------ */
/* Attack read-out: the weapon itself changes colour while winding up. */
/* ------------------------------------------------------------------ */

/** 'parry' = can be blocked/parried (green), 'danger' = cannot be parried (red). */
export type AttackTint = 'parry' | 'danger' | null;

interface WeaponMatBase {
  color: THREE.Color;
  emissive: THREE.Color | null;
  intensity: number;
}
const weaponBase = new WeakMap<THREE.Material, WeaponMatBase>();
const tintedRigs = new WeakSet<FighterVisual>();

const PARRY_COLOR = 0x22ff66;
const DANGER_COLOR = 0xff1f1f;

/**
 * Floods the whole weapon with a signal colour: green when the coming attack is parryable,
 * red when it is not. `progress` (0..1) is how far the windup is; the pulse quickens as the
 * blow gets closer so the moment of impact is readable too. `null` restores the original look.
 */
export function setWeaponTint(vis: FighterVisual, tint: AttackTint, progress = 0, time = 0): void {
  if (!tint) {
    if (!tintedRigs.has(vis)) return;
    tintedRigs.delete(vis);
    vis.weaponMesh.traverse((obj) => {
      const mesh = obj as THREE.Mesh;
      const mat = mesh.material as THREE.Material | undefined;
      if (!mat) return;
      const base = weaponBase.get(mat);
      if (!base) return;
      const std = mat as THREE.MeshStandardMaterial;
      (mat as THREE.MeshBasicMaterial).color.copy(base.color);
      if (base.emissive && std.emissive) {
        std.emissive.copy(base.emissive);
        std.emissiveIntensity = base.intensity;
      }
    });
    return;
  }

  const target = new THREE.Color(tint === 'parry' ? PARRY_COLOR : DANGER_COLOR);
  const rate = 12 + 20 * Math.max(0, Math.min(1, progress));
  const pulse = 0.72 + 0.28 * Math.sin(time * rate);
  tintedRigs.add(vis);
  vis.weaponMesh.traverse((obj) => {
    const mesh = obj as THREE.Mesh;
    const mat = mesh.material as THREE.Material | undefined;
    if (!mat) return;
    const std = mat as THREE.MeshStandardMaterial;
    const basic = mat as THREE.MeshBasicMaterial;
    if (!basic.color) return;
    let base = weaponBase.get(mat);
    if (!base) {
      base = {
        color: basic.color.clone(),
        emissive: std.emissive ? std.emissive.clone() : null,
        intensity: typeof std.emissiveIntensity === 'number' ? std.emissiveIntensity : 0,
      };
      weaponBase.set(mat, base);
    }
    // Repaint the surface itself (not just a faint glow) so it reads from the top-down camera.
    basic.color.copy(base.color).lerp(target, 0.78);
    if (std.emissive) {
      std.emissive.copy(target);
      std.emissiveIntensity = 1.2 + 1.3 * pulse;
    }
  });
}
