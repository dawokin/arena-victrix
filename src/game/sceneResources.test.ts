import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import * as THREE from 'three';
import { clearAndDisposeGroup } from './meshFactory';

// Snapshot replacement must release GPU resources as well as detach scene nodes.
{
  const group = new THREE.Group();
  const geometry = new THREE.BoxGeometry(1, 1, 1);
  const material = new THREE.MeshBasicMaterial();
  let geometryDisposals = 0;
  let materialDisposals = 0;
  geometry.addEventListener('dispose', () => geometryDisposals++);
  material.addEventListener('dispose', () => materialDisposals++);
  group.add(new THREE.Mesh(geometry, material));

  clearAndDisposeGroup(group);

  assert.equal(group.children.length, 0, 'old snapshot meshes are removed');
  assert.equal(geometryDisposals, 1, 'mesh geometry is disposed');
  assert.equal(materialDisposals, 1, 'mesh material is disposed');
}

// Remote snapshot churn must dispose transient meshes and retired fighter rigs.
{
  const arena = fs.readFileSync(path.join(process.cwd(), 'src/game/remoteArena.ts'), 'utf8');
  for (const group of ['projectileGroup', 'pickupGroup', 'strikeGroup']) {
    assert.ok(arena.includes(`clearAndDisposeGroup(this.${group})`), `${group} snapshot resources are released`);
  }
  assert.ok(arena.includes('disposeTree(entry.vis.root)'), 'vanished remote fighters release their rig resources');
}

console.log('ALL SCENE RESOURCE LIFECYCLE TESTS PASSED!');
