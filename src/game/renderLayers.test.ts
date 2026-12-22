import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import * as THREE from 'three';

/* ------------------------------------------------------------------ */
/* A tiny canvas stub: the arena builders only need a 2D context to    */
/* paint procedural albedo maps — no pixels are ever read back here.   */
/* ------------------------------------------------------------------ */

function fakeContext(): CanvasRenderingContext2D {
  const store: Record<string, unknown> = {};
  const gradient = { addColorStop() {} };
  return new Proxy(store, {
    get(target, prop: string) {
      if (prop in target) return target[prop];
      if (prop === 'createRadialGradient' || prop === 'createLinearGradient') return () => gradient;
      if (prop === 'getImageData') return () => ({ data: new Uint8ClampedArray(4) });
      if (prop === 'canvas') return undefined;
      return () => undefined;
    },
    set(target, prop: string, value) {
      target[prop] = value;
      return true;
    },
  }) as unknown as CanvasRenderingContext2D;
}

const g = globalThis as unknown as {
  document?: unknown;
  window?: unknown;
};
if (!g.document) {
  g.document = {
    createElement: (tag: string) => {
      if (tag !== 'canvas') return { style: {}, appendChild() {} };
      const canvas = { width: 0, height: 0, style: {} as Record<string, string> };
      return { ...canvas, getContext: () => fakeContext() };
    },
  };
}

// Imported after the stub is installed: the builders touch `document` at call time.
const { buildLocation, LOCATIONS } = await import('./locations');
const { setMaxAnisotropy, boostTextureAnisotropy } = await import('./renderLayers');
const { buildColosseumEnvironment, createFighterRig } = await import('./meshFactory');
const { FxManager } = await import('./fx');
const layers = await import('./renderLayers');

/* ------------------------------------------------------------------ */
/* 1. The ladder itself: strictly monotonic, ≥ 2 mm apart              */
/* ------------------------------------------------------------------ */

const ladder: [string, number][] = [
  ['ground', layers.GROUND_Y],
  ['floor', layers.FLOOR_Y],
  ['floorTrim', layers.FLOOR_TRIM_Y],
  ['mark', layers.MARK_Y],
  ['decal', layers.DECAL_BASE_Y],
  ['hazard', layers.HAZARD_Y],
  ['hazardTop', layers.HAZARD_TOP_Y],
  ['shadow', layers.SHADOW_Y],
  ['marker', layers.MARKER_Y],
  ['aura', layers.AURA_Y],
  ['telegraph', layers.TELEGRAPH_Y],
  ['strikeFill', layers.STRIKE_FILL_Y],
  ['strikeRing', layers.STRIKE_RING_Y],
  ['aim', layers.AIM_Y],
];
for (let i = 1; i < ladder.length; i++) {
  const [prevName, prevY] = ladder[i - 1];
  const [name, y] = ladder[i];
  assert.ok(y - prevY >= 0.002, `${name} (${y}) must sit at least 2 mm above ${prevName} (${prevY})`);
}

// Render order must follow the same direction, otherwise a lower layer draws on top.
const orders: [string, number][] = [
  ['trim', layers.RENDER_ORDER.trim],
  ['mark', layers.RENDER_ORDER.mark],
  ['decal', layers.RENDER_ORDER.decal],
  ['hazard', layers.RENDER_ORDER.hazard],
  ['hazardTop', layers.RENDER_ORDER.hazardTop],
  ['shadow', layers.RENDER_ORDER.shadow],
  ['marker', layers.RENDER_ORDER.marker],
  ['aura', layers.RENDER_ORDER.aura],
  ['telegraph', layers.RENDER_ORDER.telegraph],
  ['strike', layers.RENDER_ORDER.strike],
  ['aim', layers.RENDER_ORDER.aim],
];
for (let i = 1; i < orders.length; i++) {
  assert.ok(
    orders[i][1] > orders[i - 1][1],
    `render order ${orders[i][0]} must come after ${orders[i - 1][0]}`
  );
}

/* ------------------------------------------------------------------ */
/* 2. The decal pool: one rung per slot, never a random height         */
/* ------------------------------------------------------------------ */

{
  const values: number[] = [];
  for (let i = 0; i < 42; i++) values.push(layers.decalY(i, 42));
  for (let i = 1; i < values.length; i++) {
    assert.ok(values[i] > values[i - 1], 'each decal slot owns a higher rung than the previous one');
  }
  assert.ok(values[0] >= layers.DECAL_BASE_Y, 'the pool starts exactly at the decal band');
  assert.ok(
    values[values.length - 1] < layers.HAZARD_Y,
    'the whole decal pool must stay under the hazard discs'
  );
  assert.notEqual(layers.decalY(0), layers.decalY(7), 'two slots never share a height');
  assert.equal(layers.decalY(42, 42), layers.decalY(0, 42), 'the ladder wraps with the pool');

  const fx = new FxManager(new THREE.Scene(), { gore: true });
  const decals = (fx as unknown as { decals: { mesh: THREE.Mesh }[] }).decals;
  assert.equal(decals.length, 42);
  const heights = decals.map((d) => d.mesh.position.y);
  assert.equal(new Set(heights.map((h) => h.toFixed(4))).size, 42, 'every pooled decal has its own plane');
  for (const d of decals) {
    const mat = d.mesh.material as THREE.MeshBasicMaterial;
    assert.equal(mat.depthWrite, false, 'decals never write depth');
    assert.equal(mat.polygonOffset, true, 'decals bias themselves against the sand');
    assert.equal(d.mesh.renderOrder, layers.RENDER_ORDER.decal);
  }
  fx.dispose();
}

/* ------------------------------------------------------------------ */
/* 3. Texture quality: mipmaps + anisotropy everywhere                 */
/* ------------------------------------------------------------------ */

{
  setMaxAnisotropy(8);
  const tex = boostTextureAnisotropy(new THREE.CanvasTexture({ width: 4, height: 4 } as unknown as HTMLCanvasElement));
  assert.equal(tex.generateMipmaps, true, 'procedural textures must generate mipmaps');
  assert.equal(tex.minFilter, THREE.LinearMipmapLinearFilter, 'mipmapped trilinear minification');
  assert.equal(tex.magFilter, THREE.LinearFilter, 'linear magnification');
  assert.equal(tex.anisotropy, 8, 'the GPU anisotropy limit is applied');
  setMaxAnisotropy(1000);
  assert.equal(layers.getMaxAnisotropy(), 16, 'anisotropy is clamped to 16');
  setMaxAnisotropy(4);
}

/* ------------------------------------------------------------------ */
/* 4. Every arena keeps every flat surface on a rung                   */
/* ------------------------------------------------------------------ */

/** Documented layer heights, used to identify which rung a mesh is on. */
const RUNGS: { name: string; y: number }[] = [
  { name: 'ground', y: layers.GROUND_Y },
  { name: 'floor', y: layers.FLOOR_Y },
  { name: 'floorTrim', y: layers.FLOOR_TRIM_Y },
  { name: 'mark', y: layers.MARK_Y },
  { name: 'decal', y: layers.DECAL_BASE_Y },
  { name: 'hazardTop', y: layers.HAZARD_TOP_Y },
  { name: 'hazard', y: layers.HAZARD_Y },
  { name: 'shadow', y: layers.SHADOW_Y },
  { name: 'marker', y: layers.MARKER_Y },
  { name: 'telegraph', y: layers.TELEGRAPH_Y },
  { name: 'strike', y: layers.STRIKE_RING_Y },
  { name: 'aim', y: layers.AIM_Y },
];

interface FlatPatch {
  label: string;
  x: number;
  z: number;
  y: number;
  inner: number;
  outer: number;
}

function isFlatGroundGeometry(geo: THREE.BufferGeometry): boolean {
  return geo instanceof THREE.CircleGeometry || geo instanceof THREE.RingGeometry;
}

/** Radial extent of a ground patch, read straight from the geometry parameters. */
function patchOf(mesh: THREE.Mesh, world: THREE.Vector3): FlatPatch {
  const geo = mesh.geometry as THREE.CircleGeometry | THREE.RingGeometry;
  const p = geo.parameters as { radius?: number; innerRadius?: number; outerRadius?: number };
  const inner = p.innerRadius ?? 0;
  const outer = p.outerRadius ?? p.radius ?? 0;
  return {
    label: `${geo.type}@${world.x.toFixed(1)},${world.z.toFixed(1)}`,
    x: world.x,
    z: world.z,
    y: world.y,
    inner,
    outer,
  };
}

/** Two annuli overlap in plan when one's radial band reaches the other's. */
function patchesOverlap(a: FlatPatch, b: FlatPatch): boolean {
  const d = Math.hypot(a.x - b.x, a.z - b.z);
  const bBand: [number, number] = [Math.max(0, d - b.outer), d + b.outer];
  const aBand: [number, number] = [Math.max(0, d - a.outer), d + a.outer];
  const hit = (band: [number, number], inner: number, outer: number) => band[1] >= inner && band[0] <= outer;
  return hit(bBand, a.inner, a.outer) && hit(aBand, b.inner, b.outer);
}

function checkArena(label: string, root: THREE.Object3D): number {
  root.updateMatrixWorld(true);
  const world = new THREE.Vector3();
  const patches: FlatPatch[] = [];
  let flat = 0;
  root.traverse((obj) => {
    const mesh = obj as THREE.Mesh;
    if (!mesh.isMesh || !isFlatGroundGeometry(mesh.geometry)) return;
    if (mesh.visible === false) return;
    if (typeof mesh.position.y !== 'number') return;
    mesh.getWorldPosition(world);
    // Only the arena's own bowl (not the sky, banners or crown rings).
    if (world.y > layers.AIM_Y + 0.02) return;
    if (Math.hypot(world.x, world.z) > 40) return;
    flat++;
    patches.push(patchOf(mesh, world));
    const nearest = RUNGS.reduce(
      (best, rung) => (Math.abs(rung.y - world.y) < Math.abs(best.y - world.y) ? rung : best),
      RUNGS[0]
    );
    assert.ok(
      Math.abs(nearest.y - world.y) <= 0.0035,
      `${label}: flat overlay at y=${world.y.toFixed(4)} belongs to no layer (nearest ${nearest.name}=${nearest.y})`
    );
    const mat = (Array.isArray(mesh.material) ? mesh.material[0] : mesh.material) as THREE.MeshStandardMaterial;
    const opaqueSolid = mat.transparent !== true && (mat.opacity ?? 1) >= 1;
    if (opaqueSolid) {
      assert.ok(
        nearest.name === 'floor' || nearest.name === 'floorTrim' || nearest.name === 'ground',
        `${label}: solid flat mesh on the ${nearest.name} rung would fight a translucent overlay`
      );
    } else {
      assert.equal(mat.depthWrite, false, `${label}: translucent ground overlay at y=${world.y.toFixed(4)} still writes depth`);
    }
  });
  // The actual Z-fighting rule: two flat surfaces that overlap in plan must be
  // at least 1 mm apart in height.
  for (let i = 0; i < patches.length; i++) {
    for (let j = i + 1; j < patches.length; j++) {
      const a = patches[i];
      const b = patches[j];
      if (!patchesOverlap(a, b)) continue;
      assert.ok(
        Math.abs(a.y - b.y) >= 0.001,
        `${label}: ${a.label} (y=${a.y.toFixed(4)}) and ${b.label} (y=${b.y.toFixed(4)}) overlap and would flicker`
      );
    }
  }
  return flat;
}

for (const def of LOCATIONS) {
  const scene = new THREE.Scene();
  const built = buildLocation(scene, def);
  const flat = checkArena(def.id, built.group);
  assert.ok(flat > 0, `${def.id}: expected flat ground overlays to check`);
  built.dispose();
}

// The Colosseum floor comes from its own environment builder, not `makeFloor`.
{
  const scene = new THREE.Scene();
  const group = new THREE.Group();
  scene.add(group);
  const env = buildColosseumEnvironment(group);
  assert.ok(env.hazards.length >= 4, 'the Colosseum still spawns its braziers');
  checkArena('colosseum-env', group);
}

/* ------------------------------------------------------------------ */
/* 5. Fighters: shadow → marker → telegraph, never coplanar            */
/* ------------------------------------------------------------------ */

{
  const fighter = {
    id: 'p',
    x: 0,
    y: 0,
    z: 0,
    radius: 0.6,
    scale: 1,
    isPlayer: true,
    faction: 'legionary',
    isBoss: false,
  } as unknown as Parameters<typeof createFighterRig>[0];
  const rig = createFighterRig(fighter, 'gladius');
  const shadow = rig.root.children.find((c) => c instanceof THREE.Mesh && c.geometry instanceof THREE.PlaneGeometry) as THREE.Mesh;
  const marker = rig.root.children.find((c) => c instanceof THREE.Mesh && c.geometry instanceof THREE.RingGeometry) as THREE.Mesh;
  assert.ok(shadow && marker, 'rig exposes its contact shadow and status ring');
  assert.equal(shadow.position.y, layers.SHADOW_Y);
  assert.equal(marker.position.y, layers.MARKER_Y);
  assert.ok(marker.position.y - shadow.position.y >= 0.002, 'shadow and marker never share a plane');
  const rigFlat = rig.root.children
    .filter((c) => c instanceof THREE.Mesh)
    .map((c) => (c as THREE.Mesh).position.y)
    .filter((y) => y < layers.AIM_Y + 0.01);
  assert.equal(new Set(rigFlat.map((y) => y.toFixed(4))).size, rigFlat.length, 'rig ground decals are all on different rungs');
  // The contact shadow is wider than the status ring and sits right under it.
  assert.ok(marker.position.y - shadow.position.y >= 0.001, 'shadow and ring overlap in plan, so they need real separation');
}

/* ------------------------------------------------------------------ */
/* 6. Camera clip planes stay in the depth-friendly window             */
/* ------------------------------------------------------------------ */

{
  const files = ['src/game/engine.ts', 'src/game/remoteArena.ts'];
  for (const file of files) {
    const src = fs.readFileSync(path.join(process.cwd(), file), 'utf8');
    const m = src.match(/new THREE\.PerspectiveCamera\([^)]*?,\s*([\d.]+),\s*([\d.]+)\)/);
    assert.ok(m, `${file}: perspective camera must be constructed with explicit near/far`);
    const near = Number(m[1]);
    const far = Number(m[2]);
    assert.ok(near >= 0.3, `${file}: near plane ${near} is too close (Z-fighting on the sand)`);
    assert.ok(near <= 1.0, `${file}: near plane ${near} wastes depth precision`);
    assert.ok(far <= 250, `${file}: far plane ${far} exceeds the 250 m budget`);
    assert.ok(far / near <= 500, `${file}: near/far ratio ${far / near} is too wide for a 24-bit depth buffer`);
  }
}

/* ------------------------------------------------------------------ */
/* 7. No builder hard-codes a floor height any more                    */
/* ------------------------------------------------------------------ */

{
  const sources = ['src/game/locations.ts', 'src/game/fx.ts', 'src/game/engine.ts'];
  const forbidden = [
    /position\.y\s*=\s*0\.0(1|2|3|4|5)\b/, // the old decal / marker band
    /ring\.position\.set\([^)]*,\s*0\.0\d+/, // hand-placed ground rings
  ];
  for (const file of sources) {
    const src = fs.readFileSync(path.join(process.cwd(), file), 'utf8');
    for (const rule of forbidden) {
      assert.ok(!rule.test(src), `${file} still hand-places a flat layer height (${rule})`);
    }
  }
  const needs: [string, string[]][] = [
    ['src/game/locations.ts', ['FLOOR_Y', 'GROUND_Y', 'HAZARD_Y', 'MARK_Y']],
    ['src/game/meshFactory.ts', ['FLOOR_Y', 'FLOOR_TRIM_Y', 'SHADOW_Y', 'MARKER_Y', 'TELEGRAPH_Y']],
    ['src/game/fx.ts', ['DECAL_BASE_Y', 'decalY']],
    ['src/game/aura.ts', ['auraY']],
  ];
  for (const [file, keys] of needs) {
    const src = fs.readFileSync(path.join(process.cwd(), file), 'utf8');
    for (const key of keys) assert.ok(src.includes(key), `${file} must use the ${key} layer constant`);
  }
}

console.log('ALL ARENA LAYER / Z-FIGHTING TESTS PASSED!');
export {};
