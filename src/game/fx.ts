import * as THREE from 'three';
import { DECAL_BASE_Y, RENDER_ORDER, boostTextureAnisotropy, decalY, getMaxAnisotropy } from './renderLayers';

/* ------------------------------------------------------------------ */
/* Shared procedural textures (built once, reused by every effect)     */
/* ------------------------------------------------------------------ */

let splatTex: THREE.CanvasTexture | null = null;
function getSplatTexture(): THREE.CanvasTexture {
  if (splatTex) return splatTex;
  const size = 128;
  const c = document.createElement('canvas');
  c.width = size;
  c.height = size;
  const ctx = c.getContext('2d')!;
  ctx.clearRect(0, 0, size, size);
  // Irregular splat: a fat core with ragged satellites
  const blob = (x: number, y: number, r: number, a: number) => {
    const g = ctx.createRadialGradient(x, y, 0, x, y, r);
    g.addColorStop(0, `rgba(255,255,255,${a})`);
    g.addColorStop(0.55, `rgba(255,255,255,${a * 0.65})`);
    g.addColorStop(1, 'rgba(255,255,255,0)');
    ctx.fillStyle = g;
    ctx.beginPath();
    ctx.arc(x, y, r, 0, Math.PI * 2);
    ctx.fill();
  };
  blob(size / 2, size / 2, size * 0.3, 0.95);
  for (let i = 0; i < 16; i++) {
    const a = Math.random() * Math.PI * 2;
    const d = size * (0.18 + Math.random() * 0.28);
    blob(size / 2 + Math.cos(a) * d, size / 2 + Math.sin(a) * d, size * (0.03 + Math.random() * 0.07), 0.75);
  }
  splatTex = boostTextureAnisotropy(new THREE.CanvasTexture(c)) as THREE.CanvasTexture;
  splatTex.colorSpace = THREE.SRGBColorSpace;
  splatTex.anisotropy = getMaxAnisotropy();
  return splatTex;
}

let softDot: THREE.CanvasTexture | null = null;
export function getSoftDot(): THREE.CanvasTexture {
  if (softDot) return softDot;
  const size = 64;
  const c = document.createElement('canvas');
  c.width = size;
  c.height = size;
  const ctx = c.getContext('2d')!;
  const g = ctx.createRadialGradient(size / 2, size / 2, 0, size / 2, size / 2, size / 2);
  g.addColorStop(0, 'rgba(255,255,255,1)');
  g.addColorStop(0.4, 'rgba(255,255,255,0.55)');
  g.addColorStop(1, 'rgba(255,255,255,0)');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, size, size);
  softDot = new THREE.CanvasTexture(c);
  softDot.colorSpace = THREE.SRGBColorSpace;
  return softDot;
}

let contactShadowTex: THREE.CanvasTexture | null = null;
export function getContactShadowTexture(): THREE.CanvasTexture {
  if (contactShadowTex) return contactShadowTex;
  const size = 128;
  const c = document.createElement('canvas');
  c.width = size;
  c.height = size;
  const ctx = c.getContext('2d')!;
  const g = ctx.createRadialGradient(size / 2, size / 2, 0, size / 2, size / 2, size / 2);
  g.addColorStop(0, 'rgba(0,0,0,0.62)');
  g.addColorStop(0.45, 'rgba(0,0,0,0.34)');
  g.addColorStop(0.78, 'rgba(0,0,0,0.09)');
  g.addColorStop(1, 'rgba(0,0,0,0)');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, size, size);
  contactShadowTex = boostTextureAnisotropy(new THREE.CanvasTexture(c)) as THREE.CanvasTexture;
  contactShadowTex.colorSpace = THREE.SRGBColorSpace;
  return contactShadowTex;
}

/* ------------------------------------------------------------------ */
/* Particle systems: one draw call each, custom per-particle shader    */
/* ------------------------------------------------------------------ */

const PARTICLE_VERT = /* glsl */ `
  attribute float aSize;
  attribute float aAlpha;
  attribute vec3 aColor;
  varying vec3 vColor;
  varying float vAlpha;
  void main() {
    vColor = aColor;
    vAlpha = aAlpha;
    vec4 mv = modelViewMatrix * vec4(position, 1.0);
    gl_PointSize = aSize * (330.0 / max(1.0, -mv.z));
    gl_Position = projectionMatrix * mv;
  }
`;

const PARTICLE_FRAG = /* glsl */ `
  uniform sampler2D uSprite;
  varying vec3 vColor;
  varying float vAlpha;
  void main() {
    vec4 s = texture2D(uSprite, gl_PointCoord);
    if (s.a * vAlpha < 0.01) discard;
    gl_FragColor = vec4(vColor, s.a * vAlpha);
  }
`;

interface ParticlePool {
  max: number;
  cursor: number;
  positions: Float32Array;
  velocities: Float32Array;
  colors: Float32Array;
  sizes: Float32Array;
  alphas: Float32Array;
  lives: Float32Array;
  maxLives: Float32Array;
  gravity: Float32Array;
  drag: Float32Array;
  geo: THREE.BufferGeometry;
  points: THREE.Points;
}

function makePool(scene: THREE.Object3D, max: number, additive: boolean): ParticlePool {
  const positions = new Float32Array(max * 3);
  const colors = new Float32Array(max * 3);
  const sizes = new Float32Array(max);
  const alphas = new Float32Array(max);
  for (let i = 0; i < max; i++) positions[i * 3 + 1] = -999;

  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.BufferAttribute(positions, 3));
  geo.setAttribute('aColor', new THREE.BufferAttribute(colors, 3));
  geo.setAttribute('aSize', new THREE.BufferAttribute(sizes, 1));
  geo.setAttribute('aAlpha', new THREE.BufferAttribute(alphas, 1));
  geo.boundingSphere = new THREE.Sphere(new THREE.Vector3(), 400);

  const mat = new THREE.ShaderMaterial({
    uniforms: { uSprite: { value: getSoftDot() } },
    vertexShader: PARTICLE_VERT,
    fragmentShader: PARTICLE_FRAG,
    transparent: true,
    depthWrite: false,
    blending: additive ? THREE.AdditiveBlending : THREE.NormalBlending,
  });
  const points = new THREE.Points(geo, mat);
  points.frustumCulled = false;
  scene.add(points);

  return {
    max,
    cursor: 0,
    positions,
    velocities: new Float32Array(max * 3),
    colors,
    sizes,
    alphas,
    lives: new Float32Array(max),
    maxLives: new Float32Array(max),
    gravity: new Float32Array(max),
    drag: new Float32Array(max),
    geo,
    points,
  };
}

function emit(
  pool: ParticlePool,
  count: number,
  spawn: (i: number) => {
    x: number; y: number; z: number;
    vx: number; vy: number; vz: number;
    color: THREE.Color; size: number; life: number; gravity: number; drag: number;
  }
): void {
  for (let n = 0; n < count; n++) {
    const i = pool.cursor;
    pool.cursor = (pool.cursor + 1) % pool.max;
    const p = spawn(n);
    pool.positions[i * 3] = p.x;
    pool.positions[i * 3 + 1] = p.y;
    pool.positions[i * 3 + 2] = p.z;
    pool.velocities[i * 3] = p.vx;
    pool.velocities[i * 3 + 1] = p.vy;
    pool.velocities[i * 3 + 2] = p.vz;
    pool.colors[i * 3] = p.color.r;
    pool.colors[i * 3 + 1] = p.color.g;
    pool.colors[i * 3 + 2] = p.color.b;
    pool.sizes[i] = p.size;
    pool.alphas[i] = 1;
    pool.lives[i] = p.life;
    pool.maxLives[i] = p.life;
    pool.gravity[i] = p.gravity;
    pool.drag[i] = p.drag;
  }
}

function stepPool(pool: ParticlePool, dt: number): void {
  const pos = pool.positions;
  const vel = pool.velocities;
  for (let i = 0; i < pool.max; i++) {
    if (pool.lives[i] <= 0) {
      if (pool.alphas[i] !== 0) {
        pool.alphas[i] = 0;
        pos[i * 3 + 1] = -999;
      }
      continue;
    }
    pool.lives[i] -= dt;
    const d = Math.pow(pool.drag[i], dt);
    vel[i * 3] *= d;
    vel[i * 3 + 1] = vel[i * 3 + 1] * d - pool.gravity[i] * dt;
    vel[i * 3 + 2] *= d;
    pos[i * 3] += vel[i * 3] * dt;
    pos[i * 3 + 1] += vel[i * 3 + 1] * dt;
    pos[i * 3 + 2] += vel[i * 3 + 2] * dt;
    if (pos[i * 3 + 1] < 0.02) {
      pos[i * 3 + 1] = 0.02;
      vel[i * 3 + 1] *= -0.28;
      vel[i * 3] *= 0.7;
      vel[i * 3 + 2] *= 0.7;
    }
    const t = Math.max(0, pool.lives[i] / Math.max(0.001, pool.maxLives[i]));
    pool.alphas[i] = t * t * 0.9 + t * 0.1;
  }
  (pool.geo.getAttribute('position') as THREE.BufferAttribute).needsUpdate = true;
  (pool.geo.getAttribute('aAlpha') as THREE.BufferAttribute).needsUpdate = true;
  (pool.geo.getAttribute('aColor') as THREE.BufferAttribute).needsUpdate = true;
  (pool.geo.getAttribute('aSize') as THREE.BufferAttribute).needsUpdate = true;
}

/* ------------------------------------------------------------------ */
/* FxManager                                                           */
/* ------------------------------------------------------------------ */

const RIBBON_POOL = 14;
const DECAL_POOL = 42;

export interface FxOptions {
  /** 0 disables decals & blood (used by the "damage numbers"/gore-light setting). */
  gore: boolean;
}

export class FxManager {
  private scene: THREE.Object3D;
  private sparks: ParticlePool;
  private dust: ParticlePool;
  private ribbons: { mesh: THREE.Mesh; life: number; maxLife: number; grow: number; baseOpacity: number }[] = [];
  private ribbonCursor = 0;
  private decals: { mesh: THREE.Mesh; life: number; maxLife: number }[] = [];
  private decalCursor = 0;
  private tmp = new THREE.Color();
  private opts: FxOptions;

  constructor(scene: THREE.Object3D, opts: Partial<FxOptions> = {}) {
    this.scene = scene;
    this.opts = { gore: opts.gore ?? true };

    this.sparks = makePool(scene, 700, true);
    this.dust = makePool(scene, 520, false);

    // Ribbon pool: additive arcs used for weapon slashes and dash trails
    for (let i = 0; i < RIBBON_POOL; i++) {
      const mesh = new THREE.Mesh(
        new THREE.PlaneGeometry(1, 1, 1, 1),
        new THREE.MeshBasicMaterial({
          color: 0xffffff,
          transparent: true,
          opacity: 0,
          blending: THREE.AdditiveBlending,
          depthWrite: false,
          side: THREE.DoubleSide,
        })
      );
      mesh.visible = false;
      mesh.frustumCulled = false;
      scene.add(mesh);
      this.ribbons.push({ mesh, life: 0, maxLife: 1, grow: 1, baseOpacity: 0.32 });
    }

    // Decal pool: blood / scorch stains baked into the sand.
    // Every slot owns a rung of the decal ladder (decalY(i)) and its own depth
    // bias, so a fresh blood pool can never flicker against an older groove —
    // the old code randomised Y inside a 4 mm band and relied on that alone.
    const splat = getSplatTexture();
    for (let i = 0; i < DECAL_POOL; i++) {
      const mesh = new THREE.Mesh(
        new THREE.PlaneGeometry(1, 1),
        new THREE.MeshBasicMaterial({
          map: splat,
          color: 0x8a1010,
          transparent: true,
          opacity: 0,
          depthWrite: false,
          polygonOffset: true,
          polygonOffsetFactor: -1,
          polygonOffsetUnits: -20 - i * 2,
          side: THREE.DoubleSide,
        })
      );
      mesh.rotation.x = -Math.PI / 2;
      mesh.position.y = decalY(i, DECAL_POOL);
      mesh.renderOrder = RENDER_ORDER.decal;
      mesh.visible = false;
      scene.add(mesh);
      this.decals.push({ mesh, life: 0, maxLife: 1 });
    }
  }

  setGore(on: boolean): void {
    this.opts.gore = on;
  }

  /** Bright additive shard burst — parries, counters, crits, weapon impacts. */
  spark(
    x: number,
    y: number,
    z: number,
    colorHex: number,
    count: number,
    power = 1,
    dirX = 0,
    dirZ = 0
  ): void {
    this.tmp.setHex(colorHex);
    const c = this.tmp.clone();
    emit(this.sparks, count, () => {
      const a = Math.random() * Math.PI * 2;
      const up = 2.2 + Math.random() * 6.5 * power;
      const sp = (1.8 + Math.random() * 7.5) * power;
      const bias = 0.55;
      return {
        x: x + (Math.random() - 0.5) * 0.3,
        y: y + Math.random() * 0.4,
        z: z + (Math.random() - 0.5) * 0.3,
        vx: Math.cos(a) * sp + dirX * sp * bias,
        vy: up,
        vz: Math.sin(a) * sp + dirZ * sp * bias,
        color: c,
        size: 0.16 + Math.random() * 0.3 * power,
        life: 0.26 + Math.random() * 0.34,
        gravity: 13 + Math.random() * 9,
        drag: 0.06,
      };
    });
  }

  /** Soft opaque puff — footsteps, landings, shoves, sand kicks. */
  dustPuff(x: number, y: number, z: number, colorHex: number, count: number, power = 1): void {
    this.tmp.setHex(colorHex);
    const c = this.tmp.clone();
    emit(this.dust, count, () => {
      const a = Math.random() * Math.PI * 2;
      const sp = (0.9 + Math.random() * 3.2) * power;
      return {
        x: x + (Math.random() - 0.5) * 0.5,
        y: y + Math.random() * 0.25,
        z: z + (Math.random() - 0.5) * 0.5,
        vx: Math.cos(a) * sp,
        vy: (0.7 + Math.random() * 2.4) * power,
        vz: Math.sin(a) * sp,
        color: c,
        size: 0.4 + Math.random() * 0.75 * power,
        life: 0.4 + Math.random() * 0.5,
        gravity: 2.4,
        drag: 0.12,
      };
    });
  }

  /** Blood spray + a stain left on the sand. */
  blood(x: number, y: number, z: number, dirX: number, dirZ: number, amount = 1): void {
    if (!this.opts.gore) return;
    const len = Math.hypot(dirX, dirZ) || 1;
    this.spark(x, y, z, 0xa11212, Math.round(9 * amount), 0.85 + amount * 0.3, dirX / len, dirZ / len);
    this.decal(x + (dirX / len) * 0.5, z + (dirZ / len) * 0.5, 1.1 + amount * 0.9, 0x7d0f0f, 26);
  }

  /** Persistent ground stain (blood, scorch, frost). */
  decal(x: number, z: number, scale: number, colorHex: number, life = 22): void {
    if (!this.opts.gore && colorHex === 0x7d0f0f) return;
    const d = this.decals[this.decalCursor];
    this.decalCursor = (this.decalCursor + 1) % this.decals.length;
    const mat = d.mesh.material as THREE.MeshBasicMaterial;
    mat.color.setHex(colorHex);
    mat.opacity = 0.82;
    // Keep the slot's fixed rung: no per-spawn Y jitter, no z-fighting.
    d.mesh.position.set(x, d.mesh.position.y || DECAL_BASE_Y, z);
    d.mesh.rotation.z = Math.random() * Math.PI * 2;
    d.mesh.scale.setScalar(scale);
    d.mesh.visible = true;
    d.life = life;
    d.maxLife = life;
  }

  /**
   * Weapon slash: a curved additive ribbon that sweeps out and fades.
   * Far richer than a flat ring and it reads the swing direction instantly.
   */
  slash(
    x: number,
    z: number,
    facing: number,
    range: number,
    arcDeg: number,
    colorHex: number,
    life = 0.15
  ): void {
    const r = this.ribbons[this.ribbonCursor];
    this.ribbonCursor = (this.ribbonCursor + 1) % this.ribbons.length;

    const rad = (Math.max(20, arcDeg) * Math.PI) / 180;
    r.mesh.geometry.dispose();
    // Crescent: outer arc minus inner arc, built as a triangle strip fan
    const seg = Math.max(8, Math.round(arcDeg / 8));
    const inner = Math.max(0.45, range * 0.42);
    const outer = Math.max(0.6, range);
    const verts: number[] = [];
    const idx: number[] = [];
    for (let i = 0; i <= seg; i++) {
      const a = -rad / 2 + (rad * i) / seg;
      verts.push(Math.sin(a) * inner, 0, Math.cos(a) * inner);
      verts.push(Math.sin(a) * outer, 0, Math.cos(a) * outer);
      if (i < seg) {
        const b = i * 2;
        idx.push(b, b + 1, b + 2, b + 1, b + 3, b + 2);
      }
    }
    const geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.Float32BufferAttribute(verts, 3));
    geo.setIndex(idx);
    geo.computeVertexNormals();
    r.mesh.geometry = geo;

    const mat = r.mesh.material as THREE.MeshBasicMaterial;
    mat.color.setHex(colorHex);
    mat.opacity = 0.32;
    r.baseOpacity = 0.32;
    r.mesh.position.set(x, 1.0, z);
    r.mesh.rotation.set(0, facing, 0);
    r.mesh.scale.setScalar(0.72);
    r.mesh.visible = true;
    r.life = life;
    r.maxLife = life;
    r.grow = 1.5;
  }

  /** Vertical light blade used by dashes, leaps and shockwave impacts. */
  beam(x: number, z: number, height: number, colorHex: number, life = 0.28): void {
    const r = this.ribbons[this.ribbonCursor];
    this.ribbonCursor = (this.ribbonCursor + 1) % this.ribbons.length;
    r.mesh.geometry.dispose();
    r.mesh.geometry = new THREE.CylinderGeometry(0.45, 0.9, height, 10, 1, true);
    const mat = r.mesh.material as THREE.MeshBasicMaterial;
    mat.color.setHex(colorHex);
    mat.opacity = 0.24;
    r.baseOpacity = 0.24;
    mat.side = THREE.DoubleSide;
    r.mesh.position.set(x, height / 2, z);
    r.mesh.rotation.set(0, 0, 0);
    r.mesh.scale.setScalar(1);
    r.mesh.visible = true;
    r.life = life;
    r.maxLife = life;
    r.grow = 2.6;
  }

  update(dt: number): void {
    stepPool(this.sparks, dt);
    stepPool(this.dust, dt);

    for (const r of this.ribbons) {
      if (r.life <= 0) continue;
      r.life -= dt;
      const t = Math.max(0, r.life / r.maxLife);
      const mat = r.mesh.material as THREE.MeshBasicMaterial;
      mat.opacity = t * r.baseOpacity;
      const s = THREE.MathUtils.lerp(r.grow, 1, t);
      r.mesh.scale.setScalar(s);
      if (r.life <= 0) {
        r.mesh.visible = false;
        mat.opacity = 0;
      }
    }

    for (const d of this.decals) {
      if (d.life <= 0) continue;
      d.life -= dt;
      const t = Math.max(0, d.life / d.maxLife);
      const mat = d.mesh.material as THREE.MeshBasicMaterial;
      // Stains dry out: shrink slightly and fade near the end of their life
      mat.opacity = Math.min(0.82, t * 1.6);
      if (t < 0.25) d.mesh.scale.multiplyScalar(1 - dt * 0.12);
      if (d.life <= 0) {
        d.mesh.visible = false;
        mat.opacity = 0;
      }
    }
  }

  clear(): void {
    for (const d of this.decals) {
      d.life = 0;
      d.mesh.visible = false;
      (d.mesh.material as THREE.MeshBasicMaterial).opacity = 0;
    }
    for (const r of this.ribbons) {
      r.life = 0;
      r.mesh.visible = false;
    }
    for (const pool of [this.sparks, this.dust]) {
      for (let i = 0; i < pool.max; i++) {
        pool.lives[i] = 0;
        pool.alphas[i] = 0;
        pool.positions[i * 3 + 1] = -999;
      }
      (pool.geo.getAttribute('position') as THREE.BufferAttribute).needsUpdate = true;
      (pool.geo.getAttribute('aAlpha') as THREE.BufferAttribute).needsUpdate = true;
    }
  }

  dispose(): void {
    this.clear();
    this.scene.remove(this.sparks.points);
    this.scene.remove(this.dust.points);
    this.sparks.geo.dispose();
    this.dust.geo.dispose();
    (this.sparks.points.material as THREE.Material).dispose();
    (this.dust.points.material as THREE.Material).dispose();
    for (const r of this.ribbons) {
      r.mesh.geometry.dispose();
      (r.mesh.material as THREE.Material).dispose();
      this.scene.remove(r.mesh);
    }
    for (const d of this.decals) {
      d.mesh.geometry.dispose();
      (d.mesh.material as THREE.Material).dispose();
      this.scene.remove(d.mesh);
    }
  }
}
