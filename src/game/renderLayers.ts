import * as THREE from 'three';

/**
 * ЕДИНАЯ ЛЕСТНИЦА ПЛОСКИХ СЛОЁВ ЗЕМЛИ.
 *
 * Every flat thing that lives on the arena floor — sand, painted rings, painted
 * SPQR medallion, combat traces, hazard discs, contact shadows, unit markers,
 * auras, attack telegraphs, weather strikes and aim rings — is a horizontal
 * surface with (almost) zero thickness. Two such surfaces at the same height
 * fight for the depth buffer and flicker while the camera moves.
 *
 * The rule of this module: ONE height per layer, ≥ 2 mm apart, and every layer
 * also gets `polygonOffset` so the GPU resolves the order even at grazing
 * angles / far distances where a 2 mm step is smaller than one depth unit.
 *
 * Adding a new flat effect? Take a constant from here (or a rung of the decal
 * ladder) — never hard-code a Y value in a builder.
 */

/** Terrain outside the arena bowl (so the horizon is never void). */
export const GROUND_Y = -0.05;
/** The playfield itself: sand, earth, mud, ice. */
export const FLOOR_Y = 0;
/** Stone kerb ring / arena rim, drawn just above the sand. */
export const FLOOR_TRIM_Y = 0.006;
/** Painted markings: concentric rings, S·P·Q·R medallion, arena sigils. */
export const MARK_Y = 0.015;
/** Base height of the pooled combat traces (blood, grooves, scorch, prints). */
export const DECAL_BASE_Y = 0.02;
/**
 * One rung per pooled decal slot. 42 slots × 0.2 mm keeps the whole pool in
 * 0.020…0.0284 m — under the hazard layer, so a blood pool never covers a
 * quicksand pit and no two traces ever share a plane.
 */
export const DECAL_STEP_Y = 0.0002;
/** Hazard discs (quicksand, lava, ice holes, bonfire/brazier warning rings). */
export const HAZARD_Y = 0.03;
/** The lid that closes a hazard: cracked lava crust, frozen rim of an ice hole. */
export const HAZARD_TOP_Y = 0.0325;
/** Soft contact shadows under the fighters. */
export const SHADOW_Y = 0.035;
/** Player ring and enemy status markers. */
export const MARKER_Y = 0.038;
/** Elite/boss aura quads, stacked 1.5 mm apart. */
export const AURA_Y = 0.042;
export const AURA_STEP_Y = 0.0015;
/** Enemy windup wedge — must read over every trace and marker. */
export const TELEGRAPH_Y = 0.055;
/** Weather-strike telegraph: fill first, then the ring on top of it. */
export const STRIKE_FILL_Y = 0.06;
export const STRIKE_RING_Y = 0.064;
/** Grab-drop / hover rings — the topmost thing on the sand. */
export const AIM_Y = 0.072;

/** Render order for transparent floor overlays (higher = later = on top). */
export const RENDER_ORDER = {
  trim: 10,
  mark: 12,
  decal: 14,
  hazard: 16,
  hazardTop: 17,
  shadow: 18,
  marker: 20,
  aura: 22,
  telegraph: 24,
  strike: 26,
  aim: 28,
} as const;

export type FlatLayer = keyof typeof RENDER_ORDER;

/** Height of pooled decal slot `index` — strictly increasing, never random. */
export function decalY(index: number, slotCount = 42): number {
  const slot = ((index % Math.max(1, slotCount)) + Math.max(1, slotCount)) % Math.max(1, slotCount);
  return DECAL_BASE_Y + slot * DECAL_STEP_Y;
}

/** Height of elite/boss aura layer `index`. */
export function auraY(index: number): number {
  return AURA_Y + index * AURA_STEP_Y;
}

/* ------------------------------------------------------------------ */
/* Depth behaviour for flat ground overlays                            */
/* ------------------------------------------------------------------ */

/**
 * Painted sand / decal material flags:
 *  - `depthWrite: false` — the overlay never writes depth (Godot's
 *    DEPTH_DRAW_DISABLED), so it can't fight with the floor it sits on;
 *  - `polygonOffset` — pulls the polygon a hair towards the camera in depth
 *    space, so even the floor underneath never wins the tie;
 *  - `transparent` + renderOrder — deterministic draw order between layers.
 */
export function makeFlatOverlay<T extends THREE.Material>(material: T, layer: FlatLayer): T {
  material.depthWrite = false;
  material.polygonOffset = true;
  material.polygonOffsetFactor = -1;
  material.polygonOffsetUnits = -2 * (RENDER_ORDER[layer] - RENDER_ORDER.trim + 1);
  (material as unknown as { transparent: boolean }).transparent = true;
  return material;
}

/** Standard-material painted marking (lit, but never a plastic sheen). */
export function paintedGroundMaterial(
  params: THREE.MeshStandardMaterialParameters,
  layer: FlatLayer = 'mark'
): THREE.MeshStandardMaterial {
  return makeFlatOverlay(
    new THREE.MeshStandardMaterial({
      roughness: 0.94,
      metalness: 0,
      side: THREE.DoubleSide,
      transparent: true,
      ...params,
    }),
    layer
  );
}

/** Unlit glowing ground overlay (hazard rims, unit rings, aim helpers). */
export function glowGroundMaterial(
  params: THREE.MeshBasicMaterialParameters,
  layer: FlatLayer = 'hazard'
): THREE.MeshBasicMaterial {
  return makeFlatOverlay(
    new THREE.MeshBasicMaterial({
      side: THREE.DoubleSide,
      transparent: true,
      ...params,
    }),
    layer
  );
}

/** Lays a flat mesh down on the sand at `y` and gives it the layer's draw order. */
export function layFlat(mesh: THREE.Object3D, y: number, layer: FlatLayer): void {
  mesh.rotation.x = -Math.PI / 2;
  mesh.position.y = y;
  mesh.renderOrder = RENDER_ORDER[layer];
  if (mesh instanceof THREE.Mesh) mesh.receiveShadow = false;
}

/* ------------------------------------------------------------------ */
/* Texture quality: mipmaps + anisotropy                               */
/* ------------------------------------------------------------------ */

let maxAnisotropy = 1;

/**
 * Reads `renderer.capabilities.getMaxAnisotropy()` once per engine and stores
 * it for every procedural texture built afterwards. Without mipmaps and
 * anisotropic filtering the thin painted lines and the sand grain shimmer
 * ("zvezdit") as soon as the camera slides over the arena.
 */
export function setMaxAnisotropy(value: number): void {
  maxAnisotropy = Math.max(1, Math.min(16, Math.floor(value) || 1));
}

export function getMaxAnisotropy(): number {
  return maxAnisotropy;
}

/** Applies linear filtering + mipmaps + the best anisotropy the GPU allows. */
export function boostTextureAnisotropy(tex: THREE.Texture): THREE.Texture {
  tex.generateMipmaps = true;
  tex.minFilter = THREE.LinearMipmapLinearFilter;
  tex.magFilter = THREE.LinearFilter;
  tex.anisotropy = maxAnisotropy;
  tex.needsUpdate = true;
  return tex;
}

/** Same, plus tiling — used by floor/stone normal maps. */
export function tileTexture(tex: THREE.Texture, repeatX: number, repeatY = repeatX): THREE.Texture {
  boostTextureAnisotropy(tex);
  tex.wrapS = THREE.RepeatWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.repeat.set(repeatX, repeatY);
  return tex;
}
