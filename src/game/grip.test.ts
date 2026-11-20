import assert from 'node:assert/strict';

// Minimal canvas stub so the rig's procedural textures build under Node (no WebGL).
const gradient = { addColorStop() {} };
const ctx2d = new Proxy(
  {},
  {
    get(_t, prop) {
      if (prop === 'createRadialGradient' || prop === 'createLinearGradient') return () => gradient;
      if (prop === 'getImageData') return () => ({ data: new Uint8ClampedArray(4) });
      return () => {};
    },
    set() {
      return true;
    },
  }
);
(globalThis as unknown as { document: unknown }).document = {
  createElement(tag: string) {
    if (tag === 'canvas') {
      return { width: 0, height: 0, getContext: () => ctx2d, style: {} };
    }
    return { style: {} };
  },
};

import * as THREE from 'three';
import { configureWeaponGrip, createFighterRig, FighterVisual } from './meshFactory';
import { poseTwoHandedGrip, solveArmIK } from './rig';
import { canUseShield } from './catalog';
import { FighterState, WeaponId } from './types';

function stub(over: Partial<FighterState> = {}): FighterState {
  return {
    id: 'p', isPlayer: true, faction: 'player', archetype: 'player', name: 'Hero',
    x: 0, y: 0, z: 0, vx: 0, vy: 0, vz: 0, radius: 0.8, mass: 1, facing: 0,
    hp: 100, maxHp: 100, damage: 10, moveSpeed: 5, shielded: true, scale: 1,
    colorPrimary: 0x991b1b, colorPlume: 0xfacc15, isBoss: false, affixes: [],
    ...over,
  } as unknown as FighterState;
}

/** World position of a hand probe attached to a forearm's hand socket. */
function handWorld(fore: THREE.Group): THREE.Vector3 {
  const probe = new THREE.Object3D();
  probe.position.set(0, -0.36, 0);
  fore.add(probe);
  fore.updateWorldMatrix(true, true);
  const v = new THREE.Vector3();
  probe.getWorldPosition(v);
  fore.remove(probe);
  return v;
}

// 1. Analytic IK lands the hand on a reachable target and points the elbow back.
{
  const S = new THREE.Vector3(0.44, 1.28, 0);
  const T = new THREE.Vector3(0.1, 1.0, 0.45);
  const { arm, fore, hand } = solveArmIK(S, T, new THREE.Vector3(0.4, -0.5, -0.4));
  assert.ok(hand.distanceTo(T) < 1e-6, 'hand reaches a reachable target exactly');
  assert.ok(Math.abs(arm.length() - 1) < 1e-6 && Math.abs(fore.length() - 1) < 1e-6, 'quaternions normalized');
  // Far target clamps to full reach along the aim direction (never inverts).
  const far = solveArmIK(S, new THREE.Vector3(5, 1, 5), new THREE.Vector3(0, -1, 0));
  assert.ok(far.hand.distanceTo(S) <= 0.72 + 1e-3, 'reach clamped to arm length');
}

// 2. Every two-handed / dual weapon is flagged and held with BOTH hands on the haft.
{
  const scene = new THREE.Scene();
  const twoHandIds: WeaponId[] = ['trident', 'twin_blades', 'war_hammer', 'great_falx'];
  for (const id of twoHandIds) {
    assert.equal(canUseShield(id), false, `${id} must not use a shield`);
    const vis: FighterVisual = createFighterRig(stub(), id);
    scene.add(vis.root);
    configureWeaponGrip(vis, id);
    assert.equal(vis.twoHanded, true, `${id} flagged two-handed`);
    assert.equal(vis.shieldGroup.visible, true, 'visibility is the engine\'s job, not the grip helper');

    // Settle the rest pose and solve the grip.
    vis.weaponPivot.rotation.copy(vis.restWeaponRot);
    vis.root.updateWorldMatrix(true, true);
    poseTwoHandedGrip(vis);
    vis.root.updateWorldMatrix(true, true);

    const gripMainW = new THREE.Vector3();
    const gripOffW = new THREE.Vector3();
    vis.gripMain.getWorldPosition(gripMainW);
    vis.gripOff.getWorldPosition(gripOffW);
    const rHand = handWorld(vis.rightForearm);
    const lHand = handWorld(vis.leftForearm);

    // Both hands must sit on their grip anchors (within a firm-grip tolerance).
    assert.ok(rHand.distanceTo(gripMainW) < 0.09, `${id}: right hand on haft (${rHand.distanceTo(gripMainW).toFixed(3)})`);
    assert.ok(lHand.distanceTo(gripOffW) < 0.12, `${id}: left hand on haft (${lHand.distanceTo(gripOffW).toFixed(3)})`);
    // The two hands are genuinely apart (a two-handed grip, not stacked).
    assert.ok(rHand.distanceTo(lHand) > 0.12, `${id}: hands separated along the weapon`);
    scene.remove(vis.root);
  }
}

// 3. The gladius stays one-handed with a free shield arm.
{
  const vis = createFighterRig(stub(), 'gladius');
  configureWeaponGrip(vis, 'gladius');
  assert.equal(vis.twoHanded, false);
  assert.ok(canUseShield('gladius'));
  assert.ok(Math.abs(vis.weaponPivot.position.x - 0.54) < 1e-6, 'gladius held in the right hand');
}

// 4. The grip tracks the weapon through a swing (hands follow the rotated haft).
{
  const scene = new THREE.Scene();
  const vis = createFighterRig(stub(), 'war_hammer');
  scene.add(vis.root);
  configureWeaponGrip(vis, 'war_hammer');
  vis.root.updateWorldMatrix(true, true);
  poseTwoHandedGrip(vis);
  vis.root.updateWorldMatrix(true, true);
  // The forward (left) hand rides up the haft, so it travels through the swing.
  const before = handWorld(vis.leftForearm);
  vis.weaponPivot.rotation.set(1.4, 0.3, -0.2);
  vis.root.updateWorldMatrix(true, true);
  poseTwoHandedGrip(vis);
  vis.root.updateWorldMatrix(true, true);
  const after = handWorld(vis.leftForearm);
  assert.ok(before.distanceTo(after) > 0.15, 'forward hand travels with the swing');
  const gripW = new THREE.Vector3();
  vis.gripOff.getWorldPosition(gripW);
  // At an extreme overhead the arm extends fully toward the grip (firm reach),
  // so the hand stays within an arm's length of the haft rather than detaching.
  assert.ok(after.distanceTo(gripW) < 0.3, 'hand reaches toward the haft mid-swing');
}

console.log('ALL TWO-HANDED GRIP / IK TESTS PASSED!');
