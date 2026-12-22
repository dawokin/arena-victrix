/**
 * Headless model-quality regression test. Three.js geometry/material creation
 * works without WebGL, so we can verify the high-detail builders actually
 * produce real topology (not just flat primitives) in any environment.
 */
import assert from 'node:assert/strict';
import * as THREE from 'three';
import {
  bladeGeometry,
  buildHelmet,
  buildScutum,
  getMetalTexture,
  lathe,
  makeMaterialKit,
  scutumGeometry,
  segmentedBand,
} from './modelDetail';
import { createWeaponMesh } from './meshFactory';
import { WeaponId } from './types';

// 1. The metal texture is DOM-independent and cached
{
  const a = getMetalTexture();
  const b = getMetalTexture();
  assert.equal(a, b, 'texture must be created once and reused');
  assert.ok(a instanceof THREE.Texture);
}

// 2. Blade is a real tapered, ridged solid — not a box
{
  const straight = bladeGeometry(1.3, 0.11, 0.03);
  const pos = straight.getAttribute('position');
  assert.ok(pos.count >= 50, `blade needs many vertices (got ${pos.count})`);
  assert.ok(straight.getIndex()!.count >= 100, 'blade must be indexed triangles');
  assert.ok(straight.getAttribute('normal'), 'normals must be computed for lighting');

  // Width tapers toward the tip
  let baseWidth = 0;
  let tipWidth = 0;
  for (let i = 0; i < pos.count; i += 4) {
    const z = pos.getZ(i);
    if (z < 0.01) baseWidth = Math.max(baseWidth, Math.abs(pos.getX(i)));
    if (z > 1.29) tipWidth = Math.max(tipWidth, Math.abs(pos.getX(i)));
  }
  assert.ok(baseWidth > tipWidth * 3, `blade must taper to a point (${baseWidth} vs ${tipWidth})`);

  // Curvature is measured at the spine of the last ring (vertex index 4*seg+1):
  // the blade's *edge* vertices are pulled back by half the width, so checking
  // them measures the profile, not the curve. The straight blade must stay on
  // the axis while the curved one sweeps a third of a metre to the side.
  const straightTipX = straight.getAttribute('position').getX(4 * 16 + 1);
  assert.ok(Math.abs(straightTipX) < 0.01, `straight blade must not curve (got ${straightTipX})`);
  const curved = bladeGeometry(1.3, 0.11, 0.03, 0.3);
  const curvedTipX = curved.getAttribute('position').getX(4 * 16 + 1);
  assert.ok(curvedTipX > 0.2, `curved blade offsets its tip (got ${curvedTipX.toFixed(3)})`);
}

// 3. Lathe + extruded shield produce smooth, bevelled solids
{
  const l = lathe([[0.1, 0], [0.4, 0.3], [0.2, 0.8]], 16);
  assert.ok(l.getAttribute('position').count > 40, 'lathe has real vertical segments');
  const sc = scutumGeometry(1, 1.5, 0.09);
  assert.ok(sc.getAttribute('position').count > 60, 'shield is bevelled, not a plane');
  assert.ok(sc.getAttribute('normal'), 'shield normals for highlights');
}

// 4. Helmet & scutum assemblies contain many recognisable parts
{
  const kit = makeMaterialKit(0x991b1b, 0xfacc15, true);
  assert.ok(kit.all.length >= 8, 'full material kit');
  assert.ok(kit.steel.metalness > 0.7 && kit.gold.metalness > 0.8, 'metal must look like metal');

  const group = new THREE.Group();
  const helmet = buildHelmet(group, kit, 0xfacc15, 'boss');
  let helmetMeshes = 0;
  helmet.traverse((o) => { if ((o as THREE.Mesh).isMesh) helmetMeshes++; });
  assert.ok(helmetMeshes >= 12, `helmet needs dome, brow, nasal, cheeks, eyes, crest (got ${helmetMeshes})`);

  // The player's horsehair crest should read as a broad transverse fan from the top-down game camera.
  const playerHead = new THREE.Group();
  const playerHelmet = buildHelmet(playerHead, kit, 0xfacc15, 'player');
  const playerCrest = playerHelmet.children.find((child) => child instanceof THREE.Group) as THREE.Group;
  const crestSize = new THREE.Box3().setFromObject(playerCrest).getSize(new THREE.Vector3());
  assert.ok(crestSize.x > 0.42, `player crest needs a wide silhouette from above (got ${crestSize.x.toFixed(3)})`);

  const shieldGroup = new THREE.Group();
  const scutum = buildScutum(shieldGroup, kit, 0x991b1b);
  let shieldMeshes = 0;
  scutum.traverse((o) => { if ((o as THREE.Mesh).isMesh) shieldMeshes++; });
  assert.ok(shieldMeshes >= 15, `scutum needs rim, boss, wings, rivets (got ${shieldMeshes})`);

  const bandParent = new THREE.Group();
  const strips = segmentedBand(bandParent, {
    count: 11, radius: 0.34, y: 0.44, stripHeight: 0.36, stripWidth: 0.14, mat: kit.leather,
  });
  assert.equal(strips.length, 11);
  assert.equal(bandParent.children.length, 11);
}

// 5. EVERY weapon has a detailed multi-part model with a tagged material
{
  const ids: (WeaponId | 'enemy_club' | 'enemy_trident' | 'enemy_maul')[] = [
    'gladius', 'trident', 'twin_blades', 'war_hammer', 'great_falx',
    'enemy_club', 'enemy_trident', 'enemy_maul',
  ];
  for (const id of ids) {
    const g = createWeaponMesh(id);
    let meshes = 0;
    let tagged = 0;
    g.traverse((o) => {
      const m = o as THREE.Mesh;
      if (!m.isMesh) return;
      meshes++;
      const mat = m.material as THREE.Material;
      if (mat.userData.weaponMat) tagged++;
      assert.ok(m.geometry.getAttribute('position'), `${id}: geometry missing`);
    });
    assert.ok(meshes >= 4, `${id} must be multi-part (got ${meshes})`);
    assert.equal(tagged, meshes, `${id}: every part must be tagged for emissive green attacks`);
  }
}

console.log('ALL MODEL DETAIL TESTS PASSED!');
