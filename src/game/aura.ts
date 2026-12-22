import * as THREE from 'three';
import { BOSSES } from './bosses';
import { AFFIXES } from './waves';
import { RENDER_ORDER, auraY } from './renderLayers';

/**
 * Floor auras for the stronger enemies — the same visual language as hero auras in
 * Warcraft III / DotA / Heroes of the Storm: a glowing sprite lying on the ground at the
 * character's feet, built from a few counter-rotating rune layers plus pulses that ripple
 * outward. Replaces the plain status ring for elites (affixed enemies) and bosses.
 *
 * All layers are additive, depth-write-free textured quads; the (white) textures are
 * painted once on canvases and shared, every aura only owns its own tinted materials.
 */

export interface AuraSpec {
  /** Changes whenever the look must be rebuilt (kind + colour). */
  key: string;
  color: number;
  boss: boolean;
  /** Secondary colour for the inner sigil (a lighter tint of the main one). */
  accent: number;
}

/** Pure: which aura (if any) a fighter should wear. Shared by the host and the remote client. */
export function auraSpecFor(info: {
  faction: string;
  isBoss: boolean;
  affixes: readonly string[];
  bossKind?: string | null;
}): AuraSpec | null {
  if (info.faction !== 'enemy') return null;
  if (info.isBoss) {
    const def = BOSSES[(info.bossKind ?? 'warlord') as keyof typeof BOSSES] ?? BOSSES.warlord;
    return { key: `boss:${def.kind}`, color: def.accentHex, boss: true, accent: lighten(def.accentHex, 0.45) };
  }
  if (info.affixes.length > 0) {
    const id = info.affixes[0];
    const color = AFFIXES[id]?.colorHex ?? 0xef4444;
    return { key: `elite:${id}`, color, boss: false, accent: lighten(color, 0.4) };
  }
  return null;
}

function lighten(hex: number, amount: number): number {
  const r = (hex >> 16) & 0xff;
  const g = (hex >> 8) & 0xff;
  const b = hex & 0xff;
  const mix = (c: number) => Math.round(c + (255 - c) * amount);
  return (mix(r) << 16) | (mix(g) << 8) | mix(b);
}

/* ------------------------------------------------------------------ */
/* Procedural sprite textures (white on transparent, tinted per aura)  */
/* ------------------------------------------------------------------ */

type SpriteKind = 'glow' | 'runes' | 'hex' | 'octa' | 'ripple' | 'crown';
const textureCache = new Map<SpriteKind, THREE.CanvasTexture>();
const TEX = 256;

function paint(kind: SpriteKind): THREE.CanvasTexture {
  const canvas = document.createElement('canvas');
  canvas.width = TEX;
  canvas.height = TEX;
  const ctx = canvas.getContext('2d')!;
  const c = TEX / 2;
  ctx.clearRect(0, 0, TEX, TEX);
  ctx.translate(c, c);
  ctx.strokeStyle = '#ffffff';
  ctx.fillStyle = '#ffffff';
  ctx.lineCap = 'round';
  ctx.lineJoin = 'round';

  if (kind === 'glow') {
    // Soft ground light with a brighter rim, like a hero-selection circle.
    const g = ctx.createRadialGradient(0, 0, 0, 0, 0, c);
    g.addColorStop(0, 'rgba(255,255,255,0.55)');
    g.addColorStop(0.55, 'rgba(255,255,255,0.28)');
    g.addColorStop(0.86, 'rgba(255,255,255,0.5)');
    g.addColorStop(0.94, 'rgba(255,255,255,0.12)');
    g.addColorStop(1, 'rgba(255,255,255,0)');
    ctx.fillStyle = g;
    ctx.beginPath();
    ctx.arc(0, 0, c, 0, Math.PI * 2);
    ctx.fill();
  } else if (kind === 'runes') {
    // Outer rune band: double ring, tick marks and carved glyph blocks.
    ctx.lineWidth = 5;
    ctx.beginPath();
    ctx.arc(0, 0, c * 0.93, 0, Math.PI * 2);
    ctx.stroke();
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.arc(0, 0, c * 0.74, 0, Math.PI * 2);
    ctx.stroke();
    for (let i = 0; i < 48; i++) {
      const a = (i / 48) * Math.PI * 2;
      const long = i % 4 === 0;
      ctx.lineWidth = long ? 3 : 1.5;
      ctx.beginPath();
      ctx.moveTo(Math.cos(a) * c * (long ? 0.8 : 0.84), Math.sin(a) * c * (long ? 0.8 : 0.84));
      ctx.lineTo(Math.cos(a) * c * 0.9, Math.sin(a) * c * 0.9);
      ctx.stroke();
    }
    for (let i = 0; i < 12; i++) {
      const a = (i / 12) * Math.PI * 2 + 0.13;
      ctx.save();
      ctx.rotate(a);
      ctx.translate(c * 0.82, 0);
      // a small angular glyph: chevron + dot
      ctx.lineWidth = 2.5;
      ctx.beginPath();
      ctx.moveTo(-5, -6);
      ctx.lineTo(3, 0);
      ctx.lineTo(-5, 6);
      ctx.stroke();
      ctx.beginPath();
      ctx.arc(7, 0, 1.8, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();
    }
  } else if (kind === 'hex' || kind === 'octa') {
    // Inner sigil: star polygon in a circle, with a small centre ring.
    const points = kind === 'hex' ? 6 : 8;
    const skip = kind === 'hex' ? 2 : 3;
    ctx.lineWidth = 3;
    ctx.beginPath();
    ctx.arc(0, 0, c * 0.62, 0, Math.PI * 2);
    ctx.stroke();
    ctx.beginPath();
    for (let i = 0; i <= points; i++) {
      const a = ((i * skip) / points) * Math.PI * 2 - Math.PI / 2;
      const x = Math.cos(a) * c * 0.62;
      const y = Math.sin(a) * c * 0.62;
      if (i === 0) ctx.moveTo(x, y);
      else ctx.lineTo(x, y);
    }
    ctx.stroke();
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.arc(0, 0, c * 0.2, 0, Math.PI * 2);
    ctx.stroke();
    for (let i = 0; i < points; i++) {
      const a = (i / points) * Math.PI * 2 - Math.PI / 2;
      ctx.beginPath();
      ctx.arc(Math.cos(a) * c * 0.62, Math.sin(a) * c * 0.62, 4, 0, Math.PI * 2);
      ctx.fill();
    }
  } else if (kind === 'ripple') {
    // Thin ring with soft falloff: the pulse that radiates outward from the feet.
    const g = ctx.createRadialGradient(0, 0, c * 0.78, 0, 0, c * 0.98);
    g.addColorStop(0, 'rgba(255,255,255,0)');
    g.addColorStop(0.55, 'rgba(255,255,255,1)');
    g.addColorStop(1, 'rgba(255,255,255,0)');
    ctx.fillStyle = g;
    ctx.beginPath();
    ctx.arc(0, 0, c, 0, Math.PI * 2);
    ctx.fill();
  } else {
    // 'crown' — boss-only outer ring of flame-like spikes.
    ctx.lineWidth = 3;
    ctx.beginPath();
    ctx.arc(0, 0, c * 0.8, 0, Math.PI * 2);
    ctx.stroke();
    const spikes = 16;
    for (let i = 0; i < spikes; i++) {
      const a = (i / spikes) * Math.PI * 2;
      const long = i % 2 === 0;
      const r0 = c * 0.8;
      const r1 = c * (long ? 0.98 : 0.9);
      const w = 0.07;
      ctx.beginPath();
      ctx.moveTo(Math.cos(a - w) * r0, Math.sin(a - w) * r0);
      ctx.lineTo(Math.cos(a) * r1, Math.sin(a) * r1);
      ctx.lineTo(Math.cos(a + w) * r0, Math.sin(a + w) * r0);
      ctx.closePath();
      ctx.fill();
    }
  }

  const tex = new THREE.CanvasTexture(canvas);
  tex.anisotropy = 4;
  return tex;
}

function sprite(kind: SpriteKind): THREE.CanvasTexture {
  let t = textureCache.get(kind);
  if (!t) {
    t = paint(kind);
    textureCache.set(kind, t);
  }
  return t;
}

/* ------------------------------------------------------------------ */
/* Aura object                                                         */
/* ------------------------------------------------------------------ */

interface Layer {
  mesh: THREE.Mesh;
  mat: THREE.MeshBasicMaterial;
  /** radians / second (signed: counter-rotation) */
  spin: number;
  baseOpacity: number;
  baseScale: number;
  /** pulse amplitude (scale) */
  breathe: number;
  phase: number;
}

export interface AuraSprite {
  key: string;
  group: THREE.Group;
  layers: Layer[];
  ripples: { mesh: THREE.Mesh; mat: THREE.MeshBasicMaterial; offset: number }[];
  size: number;
  clock: number;
}

function quad(kind: SpriteKind, color: number, size: number, y: number, opacity: number): { mesh: THREE.Mesh; mat: THREE.MeshBasicMaterial } {
  const mat = new THREE.MeshBasicMaterial({
    map: sprite(kind),
    color,
    transparent: true,
    opacity,
    depthWrite: false,
    blending: THREE.AdditiveBlending,
    toneMapped: false,
  });
  const mesh = new THREE.Mesh(new THREE.PlaneGeometry(size, size), mat);
  mesh.rotation.x = -Math.PI / 2;
  mesh.position.y = y;
  mesh.renderOrder = RENDER_ORDER.aura;
  return { mesh, mat };
}

/** Builds the aura for a fighter of the given collision radius. */
export function createAura(spec: AuraSpec, fighterRadius: number): AuraSprite {
  const size = fighterRadius * (spec.boss ? 5.2 : 4.6);
  const group = new THREE.Group();
  const layers: Layer[] = [];
  const push = (kind: SpriteKind, color: number, scale: number, y: number, opacity: number, spin: number, breathe: number, phase: number) => {
    const q = quad(kind, color, size * scale, y, opacity);
    group.add(q.mesh);
    layers.push({ mesh: q.mesh, mat: q.mat, spin, baseOpacity: opacity, baseScale: 1, breathe, phase });
  };

  // Round 37: the aura quads used to sit at 0.030–0.045, i.e. straight through
  // the hazard discs, the contact shadow and the player marker. They now live on
  // their own rungs above every marker (AURA_Y + i * AURA_STEP_Y).
  push('glow', spec.color, 1.0, auraY(0), spec.boss ? 0.62 : 0.5, 0, 0.04, 0);
  push('runes', spec.color, 0.96, auraY(1), 0.85, 0.35, 0, 1.3);
  push(spec.boss ? 'octa' : 'hex', spec.accent, spec.boss ? 0.78 : 0.7, auraY(2), 0.9, -0.9, 0.025, 2.1);
  if (spec.boss) push('crown', spec.color, 1.12, auraY(3), 0.7, 0.22, 0.03, 0.7);

  const ripples: AuraSprite['ripples'] = [];
  const rippleCount = spec.boss ? 3 : 2;
  for (let i = 0; i < rippleCount; i++) {
    const q = quad('ripple', spec.accent, size, auraY(4 + i), 0);
    group.add(q.mesh);
    ripples.push({ mesh: q.mesh, mat: q.mat, offset: i / rippleCount });
  }

  group.position.y = 0;
  return { key: spec.key, group, layers, ripples, size, clock: Math.random() * 10 };
}

/**
 * Advances the animation. `intensity` ≥ 1 revs the aura up (e.g. while the owner winds up an
 * attack): layers spin faster and glow brighter.
 */
export function tickAura(aura: AuraSprite, dt: number, intensity = 1): void {
  aura.clock += dt * (0.8 + intensity * 0.2);
  const t = aura.clock;
  for (const l of aura.layers) {
    l.mesh.rotation.z += l.spin * dt * intensity;
    const breathe = 1 + Math.sin(t * 2.1 + l.phase) * l.breathe;
    l.mesh.scale.setScalar(l.baseScale * breathe);
    const flicker = 0.88 + 0.12 * Math.sin(t * 3.4 + l.phase * 1.7);
    l.mat.opacity = Math.min(1, l.baseOpacity * flicker * (0.85 + 0.15 * intensity));
  }
  // Ripples: each ring grows from the feet to the aura's edge while fading out, staggered.
  for (const r of aura.ripples) {
    const k = (t * 0.55 * intensity + r.offset) % 1;
    const s = 0.35 + k * 0.85;
    r.mesh.scale.setScalar(s);
    r.mat.opacity = Math.sin(Math.min(1, k) * Math.PI) * 0.55 * Math.min(1.4, intensity);
  }
}

/** Frees the materials & quads of an aura (the shared sprite textures stay cached). */
export function disposeAura(aura: AuraSprite): void {
  for (const l of aura.layers) {
    l.mesh.geometry.dispose();
    l.mat.dispose();
  }
  for (const r of aura.ripples) {
    r.mesh.geometry.dispose();
    r.mat.dispose();
  }
}

/** Anything that owns an aura slot (a fighter rig, or the remote client's entry). */
export interface AuraHost {
  root: THREE.Group;
  statusRing: THREE.Mesh;
  aura?: AuraSprite | null;
}

/**
 * Creates / replaces / removes the aura so it matches `spec`, and hides the plain status ring
 * while an aura is active (the aura *replaces* the circle). Call every frame; it is cheap.
 */
export function syncAura(host: AuraHost, spec: AuraSpec | null, fighterRadius: number, dt: number, intensity = 1): void {
  if (!spec) {
    if (host.aura) {
      host.root.remove(host.aura.group);
      disposeAura(host.aura);
      host.aura = null;
    }
    host.statusRing.visible = true;
    return;
  }
  if (!host.aura || host.aura.key !== spec.key) {
    if (host.aura) {
      host.root.remove(host.aura.group);
      disposeAura(host.aura);
    }
    host.aura = createAura(spec, fighterRadius);
    host.root.add(host.aura.group);
  }
  host.statusRing.visible = false;
  tickAura(host.aura, dt, intensity);
}
