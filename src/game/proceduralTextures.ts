import * as THREE from 'three';
import { getMaxAnisotropy, tileTexture } from './renderLayers';

/**
 * Procedure-generated, perfectly tiling normal maps for the arena surfaces.
 *
 * Why: every floor/stone material used to be a flat colour with a baked canvas
 * albedo, which reads as plastic under the low sun (a single specular sheen and
 * no micro-relief). A gentle noise normal map gives the sand its grain, the
 * earth its clods and the travertine its pitting, so adjacent surfaces can be
 * told apart by how they catch the light even when their colours are close.
 *
 * Everything is generated once (lazily) and shared by all locations — a few
 * hundred kilobytes of texture, zero per-frame cost.
 */

function mulberry32(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** Tiling value noise: periodic lattice + smoothstep interpolation. */
function periodicNoise(size: number, cells: number, rand: () => number): Float32Array {
  const lattice = new Float32Array(cells * cells);
  for (let i = 0; i < lattice.length; i++) lattice[i] = rand();
  const out = new Float32Array(size * size);
  const smooth = (t: number) => t * t * (3 - 2 * t);
  for (let y = 0; y < size; y++) {
    const fy = (y / size) * cells;
    const y0 = Math.floor(fy) % cells;
    const y1 = (y0 + 1) % cells;
    const ty = smooth(fy - Math.floor(fy));
    for (let x = 0; x < size; x++) {
      const fx = (x / size) * cells;
      const x0 = Math.floor(fx) % cells;
      const x1 = (x0 + 1) % cells;
      const tx = smooth(fx - Math.floor(fx));
      const a = lattice[y0 * cells + x0] * (1 - tx) + lattice[y0 * cells + x1] * tx;
      const b = lattice[y1 * cells + x0] * (1 - tx) + lattice[y1 * cells + x1] * tx;
      out[y * size + x] = a * (1 - ty) + b * ty;
    }
  }
  return out;
}

function heightField(size: number, octaves: { cells: number; weight: number }[], seed: number): Float32Array {
  const rand = mulberry32(seed);
  const out = new Float32Array(size * size);
  for (const { cells, weight } of octaves) {
    const layer = periodicNoise(size, cells, rand);
    for (let i = 0; i < out.length; i++) out[i] += layer[i] * weight;
  }
  return out;
}

/** Bakes a height field into a tangent-space normal map (RGBA8, tiling). */
function normalMapFromHeight(height: Float32Array, size: number, strength: number): THREE.DataTexture {
  const data = new Uint8Array(size * size * 4);
  const at = (x: number, y: number) => height[((y + size) % size) * size + ((x + size) % size)];
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      // Central differences — the same slope OpenGL expects in a normal map.
      const dx = (at(x + 1, y) - at(x - 1, y)) * strength;
      const dy = (at(x, y + 1) - at(x, y - 1)) * strength;
      const nx = -dx;
      const ny = -dy;
      const len = Math.hypot(nx, ny, 1);
      const i = (y * size + x) * 4;
      data[i] = Math.round((nx / len) * 127.5 + 127.5);
      data[i + 1] = Math.round((ny / len) * 127.5 + 127.5);
      data[i + 2] = Math.round((1 / len) * 127.5 + 127.5);
      data[i + 3] = 255;
    }
  }
  const tex = new THREE.DataTexture(data, size, size, THREE.RGBAFormat);
  tex.needsUpdate = true;
  return tex;
}

let sandNormal: THREE.Texture | null = null;
let stoneNormal: THREE.Texture | null = null;
let earthNormal: THREE.Texture | null = null;

/**
 * A tiling variant of a base normal map. Three.js stores `repeat` on the
 * *texture*, not on the material, so an arena floor (41 m across, needs ~16
 * tiles) and a 3 m stone block cannot share one object — they get a clone that
 * reuses the same pixel data.
 */
const variants = new Map<string, THREE.Texture>();
function tiledVariant(base: THREE.Texture, repeat: number): THREE.Texture {
  const key = `${base.uuid}:${repeat}`;
  const cached = variants.get(key);
  if (cached) return cached;
  const copy = base.clone();
  copy.wrapS = THREE.RepeatWrapping;
  copy.wrapT = THREE.RepeatWrapping;
  copy.repeat.set(repeat, repeat);
  copy.anisotropy = getMaxAnisotropy();
  copy.needsUpdate = true;
  variants.set(key, copy);
  return copy;
}

/** Fine grain of sun-bleached sand (also used for the Colosseum's ochre floor). */
export function sandNormalTexture(repeat = 1): THREE.Texture {
  if (!sandNormal) {
    const size = 256;
    const h = heightField(
      size,
      [
        { cells: 48, weight: 0.55 },
        { cells: 96, weight: 0.3 },
        { cells: 16, weight: 0.15 },
      ],
      0x5a4d
    );
    sandNormal = tileTexture(normalMapFromHeight(h, size, 5.5), 1);
  }
  return tiledVariant(sandNormal, repeat);
}

/** Coarse, pitted travertine / sandstone for walls, columns and steps. */
export function stoneNormalTexture(repeat = 1): THREE.Texture {
  if (!stoneNormal) {
    const size = 256;
    const h = heightField(
      size,
      [
        { cells: 8, weight: 0.5 },
        { cells: 24, weight: 0.3 },
        { cells: 64, weight: 0.2 },
      ],
      0x9c3b
    );
    stoneNormal = tileTexture(normalMapFromHeight(h, size, 8), 1);
  }
  return tiledVariant(stoneNormal, repeat);
}

/** Damp forest earth: clods, roots and trodden mud. */
export function earthNormalTexture(repeat = 1): THREE.Texture {
  if (!earthNormal) {
    const size = 256;
    const h = heightField(
      size,
      [
        { cells: 12, weight: 0.45 },
        { cells: 40, weight: 0.35 },
        { cells: 90, weight: 0.2 },
      ],
      0x2f61
    );
    earthNormal = tileTexture(normalMapFromHeight(h, size, 9.5), 1);
  }
  return tiledVariant(earthNormal, repeat);
}
