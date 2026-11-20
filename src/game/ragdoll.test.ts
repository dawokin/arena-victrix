import assert from 'node:assert/strict';
import {
  bodyCenter,
  corpseFromFighter,
  RAGDOLL_NODE_COUNT,
  Ragdoll,
  solveDistanceLink,
} from './ragdoll';
import { FighterState } from './types';

/** Minimal headless scene: Three.Object3D works without WebGL. */
import * as THREE from 'three';

function makeFighter(over: Partial<FighterState> = {}): FighterState {
  return {
    id: 'victim', isPlayer: false, faction: 'enemy', archetype: 'legionary',
    name: 'Victim', x: 0, y: 0, z: 0, vx: 6, vy: 0, vz: 2,
    radius: 0.8, mass: 1, facing: 0, hp: 0, maxHp: 100, damage: 10,
    moveSpeed: 5, shielded: true, scale: 1,
    colorPrimary: 0x991b1b, colorPlume: 0xfacc15, isBoss: false,
    ...over,
  } as FighterState;
}

// 1. Distance-constraint solver preserves bone length
{
  const nodes = [
    { x: 0, y: 0, z: 0, px: 0, py: 0, pz: 0, radius: 0.2, mass: 1, pinned: false },
    { x: 3, y: 0, z: 0, px: 3, py: 0, pz: 0, radius: 0.2, mass: 1, pinned: false },
  ];
  solveDistanceLink(nodes, { a: 0, b: 1, length: 1, stiffness: 1 });
  const d = Math.hypot(nodes[1].x - nodes[0].x, nodes[1].y - nodes[0].y, nodes[1].z - nodes[0].z);
  assert.ok(Math.abs(d - 1) < 1e-6, `bone length should converge to 1 (got ${d})`);
  assert.ok(Math.abs(nodes[0].x - 1) < 1e-6 && Math.abs(nodes[1].x - 2) < 1e-6, 'both masses move equally');

  // A pinned node must not move
  const fixed = [
    { x: 0, y: 0, z: 0, px: 0, py: 0, pz: 0, radius: 0.2, mass: 1, pinned: true },
    { x: 4, y: 0, z: 0, px: 4, py: 0, pz: 0, radius: 0.2, mass: 1, pinned: false },
  ];
  solveDistanceLink(fixed, { a: 0, b: 1, length: 1, stiffness: 1 });
  assert.equal(fixed[0].x, 0, 'pinned node stays fixed');
  assert.equal(fixed[1].x, 1, 'free node moves the whole distance');
}

// 2. Centre of mass is mass-weighted
{
  const nodes = [
    { x: 0, y: 0, z: 0, px: 0, py: 0, pz: 0, radius: 0.2, mass: 1, pinned: false },
    { x: 3, y: 3, z: 3, px: 3, py: 3, pz: 3, radius: 0.2, mass: 3, pinned: false },
  ];
  const c = bodyCenter(nodes);
  assert.ok(Math.abs(c.x - 2.25) < 1e-6 && Math.abs(c.y - 2.25) < 1e-6);
}

// 3. corpseFromFighter turns the killing blow into a directional impulse
{
  const f = makeFighter();
  const spawn = corpseFromFighter(f, f.x - 2, f.z, 12);
  assert.ok(spawn.impulseX > 0 && spawn.impulseZ > 0, 'impulse follows the blow + momentum');
  assert.ok((spawn.impulseY ?? 0) > 0, 'corpse gets an upward pop');
  assert.equal(spawn.scale, f.scale);
  assert.equal(spawn.shielded, true, 'shield from the dead fighter is carried over');

  const boss = corpseFromFighter(makeFighter({ isBoss: true }), -2, 0, 18);
  assert.equal(boss.isBoss, true);
}

// 4. Full ragdoll simulation: gravity settles the body, it stays in the arena,
//    bones keep their length, and the corpse eventually falls asleep.
{
  const scene = new THREE.Scene();
  const spawn = corpseFromFighter(makeFighter({ x: 5, z: 0, vx: 10, vz: 0 }), 3, 0, 12);
  const rag = new Ragdoll(spawn, scene, { friction: 1 });
  assert.equal(rag.nodes.length, RAGDOLL_NODE_COUNT);
  assert.ok(rag.links.length >= 15, 'skeleton needs angular braces, not just bones');
  assert.equal(rag.visual.parts.length >= 12, true, 'all limbs rendered');

  const startY = bodyCenter(rag.nodes).y;
  for (let i = 0; i < 600; i++) rag.step(1 / 60, [], [], []);
  const end = bodyCenter(rag.nodes);
  assert.ok(end.y < startY, `gravity pulls the corpse down (${startY} -> ${end.y})`);
  assert.ok(end.y >= -0.01, 'corpse does not fall through the floor');
  assert.ok(Math.hypot(end.x, end.z) < 20.1, 'corpse stays inside the arena wall');
  assert.ok(rag.asleep, 'settled corpse sleeps to save CPU');

  // Bone lengths stay close to their rest length after a violent landing
  let maxError = 0;
  for (const link of rag.links) {
    const a = rag.nodes[link.a];
    const b = rag.nodes[link.b];
    const d = Math.hypot(b.x - a.x, b.y - a.y, b.z - a.z);
    maxError = Math.max(maxError, Math.abs(d - link.length) / link.length);
  }
  assert.ok(maxError < 0.45, `bones stay roughly rigid (max error ${maxError.toFixed(3)})`);

  // Visual meshes follow the simulated nodes
  const chestVisual = rag.visual.parts.find((p) => p.a === 2)!;
  assert.ok(Math.hypot(chestVisual.mesh.position.x - end.x) < 2.0, 'mesh follows physics nodes');

  rag.fade(0.5);
  assert.ok(rag.visual.materials.every((m) => (m as THREE.MeshStandardMaterial).transparent));
  rag.dispose(scene);
  assert.equal(scene.children.length, 0, 'dispose removes the corpse from the scene');
}

// 5. External blasts wake a sleeping ragdoll (shockwave / dash interaction)
{
  const scene = new THREE.Scene();
  const rag = new Ragdoll(corpseFromFighter(makeFighter(), -1, 0, 4), scene);
  for (let i = 0; i < 600; i++) rag.step(1 / 60);
  assert.equal(rag.asleep, true);
  rag.push(rag.nodes[2].x, 1, rag.nodes[2].z, 5, 20);
  assert.equal(rag.asleep, false, 'blast wakes the body');
  rag.dispose(scene);
}

console.log('ALL RAGDOLL PHYSICS TESTS PASSED!');
