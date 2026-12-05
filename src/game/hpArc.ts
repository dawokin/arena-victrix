import * as THREE from 'three';
import { ARC_SEGMENTS, arcDrawCount, hpArcColor } from './arcMath';

/**
 * A curved gauge on the sand beneath a gladiator's feet: a green health arc over a red "missing"
 * arc, with a thinner cyan stamina (dash) arc inside it. It lets players track their state
 * without glancing at the HUD. The arc lies flat, bulging toward the camera (screen-down), and
 * stays screen-aligned while the hero turns (it is a child of the fighter root, not the body).
 */

export interface HpArc {
  group: THREE.Group;
  hpFill: THREE.Mesh;
  hpFillMat: THREE.MeshBasicMaterial;
  stamFill: THREE.Mesh | null;
}

// RingGeometry angles run counter-clockwise from +X; once laid flat (x→x, y→−z) the angles in
// (π, 2π) land on the +Z side — the lower half of the screen. Fills grow from the left end.
const START = Math.PI + 0.3;
const LENGTH = Math.PI - 0.6;

function ring(inner: number, outer: number, color: number, opacity: number, order: number): { mesh: THREE.Mesh; mat: THREE.MeshBasicMaterial } {
  const mat = new THREE.MeshBasicMaterial({
    color,
    transparent: true,
    opacity,
    depthWrite: false,
    side: THREE.DoubleSide,
    toneMapped: false,
  });
  const mesh = new THREE.Mesh(new THREE.RingGeometry(inner, outer, ARC_SEGMENTS, 1, START, LENGTH), mat);
  mesh.rotation.x = -Math.PI / 2;
  mesh.renderOrder = order;
  return { mesh, mat };
}

/** `radius` is the fighter's collision radius; `withStamina` adds the dash-charge arc. */
export function createHpArc(radius: number, withStamina: boolean): HpArc {
  const group = new THREE.Group();
  group.position.y = 0.06;
  const r = radius * 1.55 + 0.35;
  const w = 0.2;

  const back = ring(r, r + w, 0x7f1d1d, 0.8, 3);
  const fill = ring(r, r + w, 0x22c55e, 0.95, 4);
  group.add(back.mesh, fill.mesh);

  let stamFill: THREE.Mesh | null = null;
  if (withStamina) {
    const r2 = r - 0.2;
    const w2 = 0.09;
    const sBack = ring(r2 - w2, r2, 0x0c4a6e, 0.7, 3);
    const sFill = ring(r2 - w2, r2, 0x38bdf8, 0.95, 4);
    group.add(sBack.mesh, sFill.mesh);
    stamFill = sFill.mesh;
  }
  return { group, hpFill: fill.mesh, hpFillMat: fill.mat, stamFill };
}

/** `hpFrac` / `stamFrac` are 0..1; `alive` hides a dead fighter's arc. */
export function updateHpArc(arc: HpArc, hpFrac: number, stamFrac: number | null, alive = true): void {
  arc.group.visible = alive;
  if (!alive) return;
  arc.hpFill.geometry.setDrawRange(0, arcDrawCount(hpFrac, ARC_SEGMENTS, true));
  arc.hpFillMat.color.setHex(hpArcColor(hpFrac));
  if (arc.stamFill && stamFrac !== null) arc.stamFill.geometry.setDrawRange(0, arcDrawCount(stamFrac, ARC_SEGMENTS, false));
}
