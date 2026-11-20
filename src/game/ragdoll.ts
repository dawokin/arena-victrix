import * as THREE from 'three';
import { getMetalTexture, makeMaterialKit, scutumGeometry, segmentedBand } from './modelDetail';
import { ARENA_RADIUS } from './physics';
import { FighterState } from './types';

/**
 * Position-Based Dynamics ragdoll.
 *
 * A fallen gladiator becomes 12 point masses joined by distance constraints
 * (bones) plus a few angular braces (keeping the torso from folding inside out).
 * Each substep: Verlet integration → constraint projection → floor/wall/body
 * collisions → velocity reconstruction. It's deterministic, cheap (12 particles,
 * ~20 constraints, 3 iterations) and stable at any frame rate.
 */

export interface BoneNode {
  x: number; y: number; z: number;
  px: number; py: number; pz: number;
  radius: number;
  mass: number;
  pinned: boolean;
}

interface Link {
  a: number; b: number;
  length: number;
  stiffness: number;
}

// Node indices, in local standing pose (y is up).
const N = {
  head: 0,
  neck: 1,
  chest: 2,
  pelvis: 3,
  shoulderL: 4, shoulderR: 5,
  elbowL: 6, elbowR: 7,
  handL: 8, handR: 9,
  kneeL: 10, kneeR: 11,
  footL: 12, footR: 13,
} as const;

const NODE_COUNT = 14;

function localPose(scale: number): { x: number; y: number; z: number; radius: number; mass: number }[] {
  const p = (x: number, y: number, z: number, radius: number, mass: number) => ({
    x: x * scale, y: y * scale, z: z * scale, radius: radius * scale, mass,
  });
  return [
    p(0, 1.78, 0.02, 0.28, 1.1),   // head
    p(0, 1.48, 0, 0.15, 0.7),      // neck
    p(0, 1.14, 0, 0.34, 2.4),      // chest
    p(0, 0.78, 0, 0.3, 2.2),       // pelvis
    p(-0.46, 1.3, 0, 0.18, 0.8),   // shoulder L
    p(0.46, 1.3, 0, 0.18, 0.8),    // shoulder R
    p(-0.6, 0.98, 0.06, 0.12, 0.6),// elbow L
    p(0.6, 0.98, 0.06, 0.12, 0.6), // elbow R
    p(-0.62, 0.68, 0.14, 0.11, 0.4),// hand L
    p(0.62, 0.68, 0.14, 0.11, 0.4), // hand R
    p(-0.2, 0.4, 0, 0.14, 0.8),    // knee L
    p(0.2, 0.4, 0, 0.14, 0.8),     // knee R
    p(-0.2, 0.08, 0.08, 0.13, 0.5),// foot L
    p(0.2, 0.08, 0.08, 0.13, 0.5), // foot R
  ];
}

function bone(a: number, b: number, nodes: BoneNode[], stiffness = 1): Link {
  const dx = nodes[b].x - nodes[a].x;
  const dy = nodes[b].y - nodes[a].y;
  const dz = nodes[b].z - nodes[a].z;
  return { a, b, length: Math.hypot(dx, dy, dz), stiffness };
}

/** Visual pieces; each is driven by one or two nodes. */
export interface RagdollVisual {
  group: THREE.Group;
  parts: { mesh: THREE.Mesh; a: number; b?: number }[];
  materials: THREE.Material[];
}

export interface CorpseSpawn {
  x: number; z: number;
  /** Direction & force of the killing blow (world units/s). */
  impulseX: number; impulseZ: number; impulseY?: number;
  scale: number;
  colorPrimary: number;
  colorPlume: number;
  shielded?: boolean;
  isBoss?: boolean;
  /** Optional spin from a backstab / spin attack. */
  spin?: number;
}

export class Ragdoll {
  readonly nodes: BoneNode[];
  readonly links: Link[] = [];
  readonly visual: RagdollVisual;
  age = 0;
  readonly maxAge = 14;
  asleep = false;
  private sleepTimer = 0;
  /** Total mass of the skeleton (used by external impulses). */
  readonly totalMass: number;
  private groundY = 0.03;
  private friction: number;

  constructor(spawn: CorpseSpawn, scene: THREE.Object3D, opts: { friction?: number } = {}) {
    this.friction = opts.friction ?? 1;
    const pose = localPose(spawn.scale * (spawn.isBoss ? 1.35 : 1));
    const c = Math.cos(spawn.spin ?? 0);
    const s = Math.sin(spawn.spin ?? 0);

    this.nodes = pose.map((q) => {
      // Slight randomised collapse so two corpses never land identically.
      const jx = (Math.random() - 0.5) * 0.09;
      const jz = (Math.random() - 0.5) * 0.09;
      const x = spawn.x + q.x * c - q.z * s + jx;
      const z = spawn.z + q.x * s + q.z * c + jz;
      const y = q.y + Math.random() * 0.06;
      return {
        x, y, z,
        px: x - (spawn.impulseX * 0.016 + (Math.random() - 0.5) * 0.05),
        py: y - (spawn.impulseY ?? 3.2) * 0.016,
        pz: z - (spawn.impulseZ * 0.016 + (Math.random() - 0.5) * 0.05),
        radius: q.radius,
        mass: q.mass,
        pinned: false,
      };
    });
    this.totalMass = this.nodes.reduce((sum, n) => sum + n.mass, 0);

    const add = (a: number, b: number, stiff = 1) => this.links.push(bone(a, b, this.nodes, stiff));
    // Spine
    add(N.head, N.neck); add(N.neck, N.chest); add(N.chest, N.pelvis);
    // Shoulders → arms
    add(N.neck, N.shoulderL); add(N.neck, N.shoulderR);
    add(N.shoulderL, N.elbowL); add(N.shoulderR, N.elbowR);
    add(N.elbowL, N.handL); add(N.elbowR, N.handR);
    // Hips → legs
    add(N.pelvis, N.kneeL); add(N.pelvis, N.kneeR);
    add(N.kneeL, N.footL); add(N.kneeR, N.footR);
    // Angular braces: keep the torso and limbs from folding through themselves
    add(N.head, N.chest, 0.55);
    add(N.shoulderL, N.chest, 0.7); add(N.shoulderR, N.chest, 0.7);
    add(N.shoulderL, N.shoulderR, 0.85);
    add(N.kneeL, N.footL, 0.7); // redundant on purpose, adds rigidity
    add(N.chest, N.kneeL, 0.22); add(N.chest, N.kneeR, 0.22);
    add(N.handL, N.pelvis, 0.12); add(N.handR, N.pelvis, 0.12);

    this.visual = buildRagdollVisual(this.nodes, spawn);
    scene.add(this.visual.group);
  }

  /** Adds an external impulse (e.g. a dash, shockwave or another falling body). */
  push(px: number, py: number, pz: number, radius: number, strength: number): void {
    for (const n of this.nodes) {
      const d = Math.hypot(n.x - px, n.z - pz);
      if (d > radius) continue;
      const k = (1 - d / radius) * strength / Math.max(0.4, n.mass);
      n.px -= (n.x - px) / (d || 1) * k * 0.016;
      n.pz -= (n.z - pz) / (d || 1) * k * 0.016;
      n.py -= py * k * 0.016;
    }
    this.asleep = false;
    this.sleepTimer = 0;
  }

  /**
   * Steps the PBD solver with a fixed substep. dt is clamped by the caller.
   * `obstacles` are circular hazards to bounce off; `fighters` are living bodies.
   */
  step(
    dt: number,
    obstacles: { x: number; z: number; radius: number }[] = [],
    others: Ragdoll[] = [],
    fighters: { x: number; z: number; radius: number }[] = []
  ): void {
    if (this.asleep) return;
    this.age += dt;
    const substeps = 3;
    const h = dt / substeps;
    const gravity = 26;

    for (let s = 0; s < substeps; s++) {
      // 1. Verlet integration with damping
      for (const n of this.nodes) {
        if (n.pinned) continue;
        const vx = (n.x - n.px) * 0.992;
        const vy = (n.y - n.py) * 0.992;
        const vz = (n.z - n.pz) * 0.992;
        n.px = n.x; n.py = n.y; n.pz = n.z;
        n.x += vx;
        n.y += vy - gravity * h * h;
        n.z += vz;
      }

      // 2. Constraint projection
      for (let iter = 0; iter < 4; iter++) {
        for (const link of this.links) this.solveLink(link);
        this.collideWorld(obstacles, fighters);
      }

      // 3. Corpse-vs-corpse collision (cheap, only nearby nodes)
      for (const other of others) {
        if (other === this || other.asleep) continue;
        const a = this.nodes[N.chest];
        const b = other.nodes[N.chest];
        const dx = b.x - a.x;
        const dz = b.z - a.z;
        const d = Math.hypot(dx, dz);
        const min = (a.radius + b.radius) * 1.7;
        if (d >= min || d < 1e-5) continue;
        const push = (min - d) * 0.5 / d;
        if (!a.pinned) { a.x -= dx * push; a.z -= dz * push; }
        if (!b.pinned) { b.x += dx * push; b.z += dz * push; }
      }
    }

    // Sleep detection saves CPU on settled corpses
    let maxSpeed = 0;
    for (const n of this.nodes) {
      maxSpeed = Math.max(maxSpeed, Math.hypot(n.x - n.px, n.y - n.py, n.z - n.pz));
    }
    if (maxSpeed < 0.0012 && this.age > 0.9) {
      this.sleepTimer += dt;
      if (this.sleepTimer > 0.45) this.asleep = true;
    } else {
      this.sleepTimer = 0;
    }

    this.syncVisual();
  }

  private solveLink(link: Link): void {
    const a = this.nodes[link.a];
    const b = this.nodes[link.b];
    let dx = b.x - a.x;
    let dy = b.y - a.y;
    let dz = b.z - a.z;
    const d = Math.hypot(dx, dy, dz) || 1e-5;
    const diff = ((d - link.length) / d) * link.stiffness;
    const wa = a.pinned ? 0 : 1 / a.mass;
    const wb = b.pinned ? 0 : 1 / b.mass;
    const w = wa + wb;
    if (w < 1e-6) return;
    dx *= diff; dy *= diff; dz *= diff;
    if (!a.pinned) {
      a.x += dx * (wa / w); a.y += dy * (wa / w); a.z += dz * (wa / w);
    }
    if (!b.pinned) {
      b.x -= dx * (wb / w); b.y -= dy * (wb / w); b.z -= dz * (wb / w);
    }
  }

  private collideWorld(
    obstacles: { x: number; z: number; radius: number }[],
    fighters: { x: number; z: number; radius: number }[]
  ): void {
    const wallR = ARENA_RADIUS - 0.25;
    for (const n of this.nodes) {
      // Floor: bounce with restitution and ground friction
      if (n.y < this.groundY + n.radius) {
        const penetration = this.groundY + n.radius - n.y;
        n.y += penetration;
        const vy = n.y - n.py;
        n.py = n.y + vy * 0.24; // damped bounce
        const slide = 0.80 - (1 - this.friction) * 0.5;
        n.px = n.x - (n.x - n.px) * slide;
        n.pz = n.z - (n.z - n.pz) * slide;
      }
      // Circular arena wall
      const r = Math.hypot(n.x, n.z);
      if (r > wallR - n.radius) {
        const nx = n.x / r;
        const nz = n.z / r;
        const target = wallR - n.radius;
        n.x = nx * target;
        n.z = nz * target;
        const vx = n.x - n.px;
        const vz = n.z - n.pz;
        const into = vx * nx + vz * nz;
        if (into > 0) {
          n.px = n.x + (vx - 1.35 * into * nx) * 0.7;
          n.pz = n.z + (vz - 1.35 * into * nz) * 0.7;
        }
      }
      // Braziers / pillars / lava pools
      for (const h of obstacles) {
        const dx = n.x - h.x;
        const dz = n.z - h.z;
        const d = Math.hypot(dx, dz);
        const min = h.radius + n.radius * 0.8;
        if (d >= min || d < 1e-5) continue;
        const nx = dx / d;
        const nz = dz / d;
        n.x = h.x + nx * min;
        n.z = h.z + nz * min;
        n.px = n.x + (n.x - n.px) * 0.35;
        n.pz = n.z + (n.z - n.pz) * 0.35;
      }
      // Living fighters push corpses aside instead of clipping through them
      for (const f of fighters) {
        const dx = n.x - f.x;
        const dz = n.z - f.z;
        const d = Math.hypot(dx, dz);
        const min = f.radius + n.radius * 0.7;
        if (d >= min || d < 1e-5) continue;
        n.x += (dx / d) * (min - d) * 0.55;
        n.z += (dz / d) * (min - d) * 0.55;
      }
    }
  }

  private syncVisual(): void {
    for (const part of this.visual.parts) {
      const a = this.nodes[part.a];
      if (part.b === undefined) {
        part.mesh.position.set(a.x, a.y, a.z);
        continue;
      }
      const b = this.nodes[part.b];
      part.mesh.position.set((a.x + b.x) / 2, (a.y + b.y) / 2, (a.z + b.z) / 2);
      const dx = b.x - a.x;
      const dy = b.y - a.y;
      const dz = b.z - a.z;
      const len = Math.hypot(dx, dy, dz) || 1;
      part.mesh.quaternion.setFromUnitVectors(
        new THREE.Vector3(0, 1, 0),
        new THREE.Vector3(dx / len, dy / len, dz / len)
      );
      // Limbs keep a fixed length; scaling is only a gentle squash.
      const base = part.mesh.userData.baseLength as number;
      part.mesh.scale.y = Math.max(0.65, Math.min(1.35, len / base));
    }
  }

  /** Fade out near the end of the corpse lifetime. */
  fade(alpha: number): void {
    for (const mat of this.visual.materials) {
      const m = mat as THREE.MeshStandardMaterial;
      m.transparent = true;
      m.opacity = alpha;
      m.depthWrite = alpha > 0.85;
    }
  }

  dispose(scene: THREE.Object3D): void {
    scene.remove(this.visual.group);
    for (const part of this.visual.parts) {
      part.mesh.geometry.dispose();
    }
    for (const mat of this.visual.materials) mat.dispose();
  }
}

function limbGeometry(radius: number, len: number): THREE.CapsuleGeometry {
  // Capsules read as flesh/muscle from every angle, unlike flat-ended cylinders.
  return new THREE.CapsuleGeometry(radius, Math.max(0.05, len - radius * 1.2), 5, 10);
}

function buildRagdollVisual(nodes: BoneNode[], spawn: CorpseSpawn): RagdollVisual {
  const group = new THREE.Group();
  const parts: RagdollVisual['parts'] = [];
  const materials: THREE.Material[] = [];

  const kit = makeMaterialKit(spawn.colorPrimary, spawn.colorPlume, spawn.isBoss);
  const armor = new THREE.MeshStandardMaterial({
    color: spawn.colorPrimary, roughness: 0.52, metalness: 0.38, roughnessMap: getMetalTexture(),
  });
  const plume = new THREE.MeshStandardMaterial({ color: spawn.colorPlume, roughness: 0.74 });
  materials.push(armor, kit.skin, kit.bronze, kit.gold, plume);

  const addBall = (idx: number, radius: number, mat: THREE.Material, detail?: THREE.Object3D) => {
    const mesh = new THREE.Mesh(new THREE.SphereGeometry(radius, 12, 10), mat);
    mesh.castShadow = true;
    mesh.position.set(nodes[idx].x, nodes[idx].y, nodes[idx].z);
    if (detail) mesh.add(detail);
    group.add(mesh);
    parts.push({ mesh, a: idx });
  };

  const addLimb = (a: number, b: number, radius: number, mat: THREE.Material) => {
    const A = nodes[a];
    const B = nodes[b];
    const len = Math.hypot(B.x - A.x, B.y - A.y, B.z - A.z);
    const mesh = new THREE.Mesh(limbGeometry(radius, len), mat);
    mesh.userData.baseLength = len;
    mesh.castShadow = true;
    group.add(mesh);
    parts.push({ mesh, a, b });
    // Bronze cuff / joint ring at one end of the limb
    const cuff = new THREE.Mesh(
      new THREE.TorusGeometry(radius * 1.06, 0.018, 5, 10), kit.bronze
    );
    cuff.rotation.x = Math.PI / 2;
    cuff.position.y = len * 0.28;
    mesh.add(cuff);
  };

  const scale = spawn.scale * (spawn.isBoss ? 1.35 : 1);

  // Helmet with a brow, nasal guard and crest — readable even sprawled on the sand
  const helmDetail = new THREE.Group();
  const nasal = new THREE.Mesh(new THREE.BoxGeometry(0.05, 0.2, 0.07), kit.gold);
  nasal.position.set(0, -0.05, 0.26 * scale);
  helmDetail.add(nasal);
  for (let i = 0; i < 5; i++) {
    const tuft = new THREE.Mesh(new THREE.ConeGeometry(0.045 * scale, 0.26 * scale, 5), plume);
    tuft.position.set(0, 0.3 * scale, (-0.18 + i * 0.09) * scale);
    helmDetail.add(tuft);
  }
  addBall(N.head, nodes[N.head].radius, kit.bronze, helmDetail);

  addLimb(N.head, N.neck, 0.11 * scale, kit.skin);

  // Muscle cuirass: a lathered chest with pectoral plates
  const chestDetail = new THREE.Group();
  [-1, 1].forEach((sx) => {
    const pec = new THREE.Mesh(new THREE.SphereGeometry(0.16 * scale, 10, 8), kit.bronze);
    pec.scale.set(1, 0.55, 0.5);
    pec.position.set(sx * 0.14 * scale, 0.05 * scale, 0.24 * scale);
    chestDetail.add(pec);
  });
  addBall(N.chest, nodes[N.chest].radius, armor, chestDetail);
  addLimb(N.chest, N.pelvis, 0.26 * scale, armor);
  addBall(N.pelvis, nodes[N.pelvis].radius, armor);
  addLimb(N.shoulderL, N.elbowL, 0.11 * scale, kit.skin);
  addLimb(N.shoulderR, N.elbowR, 0.11 * scale, kit.skin);
  addLimb(N.elbowL, N.handL, 0.09 * scale, kit.skin);
  addLimb(N.elbowR, N.handR, 0.09 * scale, kit.skin);
  addLimb(N.pelvis, N.kneeL, 0.15 * scale, kit.skin);
  addLimb(N.pelvis, N.kneeR, 0.15 * scale, kit.skin);
  addLimb(N.kneeL, N.footL, 0.12 * scale, kit.skin);
  addLimb(N.kneeR, N.footR, 0.12 * scale, kit.skin);
  addBall(N.shoulderL, 0.16 * scale, kit.bronze);
  addBall(N.shoulderR, 0.16 * scale, kit.bronze);
  // Elbow + knee + wrist + ankle joints so bent limbs don't pinch
  addBall(N.elbowL, 0.1 * scale, kit.skin);
  addBall(N.elbowR, 0.1 * scale, kit.skin);
  addBall(N.kneeL, 0.13 * scale, kit.skin);
  addBall(N.kneeR, 0.13 * scale, kit.skin);
  addBall(N.handL, 0.1 * scale, kit.skin);
  addBall(N.handR, 0.1 * scale, kit.skin);
  // Feet: tapered boxes instead of spheres
  [N.footL, N.footR].forEach((idx) => {
    const foot = new THREE.Mesh(new THREE.BoxGeometry(0.16 * scale, 0.1 * scale, 0.3 * scale), kit.leather);
    foot.castShadow = true;
    group.add(foot);
    parts.push({ mesh: foot, a: idx });
  });

  // Pteruges hanging from the pelvis
  const skirt = new THREE.Group();
  segmentedBand(skirt, {
    count: 8, radius: 0.3 * scale, y: -0.08 * scale,
    stripHeight: 0.28 * scale, stripWidth: 0.11 * scale, mat: kit.leather,
  });
  addBall(N.pelvis, 0.02, armor, skirt);

  if (spawn.shielded) {
    const shield = new THREE.Mesh(
      scutumGeometry(0.9 * scale, 1.35 * scale, 0.08), armor
    );
    const boss = new THREE.Mesh(new THREE.SphereGeometry(0.14 * scale, 10, 8), kit.gold);
    boss.position.z = 0.1 * scale;
    shield.add(boss);
    // Bronze rim binding + spine so the dropped scutum still reads as a shield
    const rim = new THREE.Mesh(new THREE.TorusGeometry(0.5 * scale, 0.03 * scale, 5, 18), kit.bronze);
    rim.scale.set(1, 1.35, 1);
    rim.position.z = 0.05 * scale;
    shield.add(rim);
    shield.castShadow = true;
    group.add(shield);
    parts.push({ mesh: shield, a: N.handL });
  }

  return { group, parts, materials };
}

/** Builds a spawn descriptor straight from the dying fighter + killing blow. */
export function corpseFromFighter(f: FighterState, srcX: number, srcZ: number, killForce = 10): CorpseSpawn {
  const dx = f.x - srcX;
  const dz = f.z - srcZ;
  const len = Math.hypot(dx, dz) || 1;
  return {
    x: f.x,
    z: f.z,
    impulseX: (dx / len) * killForce + f.vx * 0.4,
    impulseZ: (dz / len) * killForce + f.vz * 0.4,
    impulseY: 3.0 + Math.min(6, killForce * 0.22),
    scale: f.scale,
    colorPrimary: f.colorPrimary,
    colorPlume: f.colorPlume,
    shielded: f.shielded,
    isBoss: f.isBoss,
    spin: (Math.random() - 0.5) * 1.6,
  };
}

/** Pure solver helpers exported for tests. */
export function solveDistanceLink(nodes: BoneNode[], link: Link): void {
  const a = nodes[link.a];
  const b = nodes[link.b];
  const dx = b.x - a.x;
  const dy = b.y - a.y;
  const dz = b.z - a.z;
  const d = Math.hypot(dx, dy, dz) || 1e-5;
  const diff = ((d - link.length) / d) * link.stiffness;
  const wa = a.pinned ? 0 : 1 / a.mass;
  const wb = b.pinned ? 0 : 1 / b.mass;
  const w = wa + wb || 1;
  if (!a.pinned) { a.x += dx * diff * (wa / w); a.y += dy * diff * (wa / w); a.z += dz * diff * (wa / w); }
  if (!b.pinned) { b.x -= dx * diff * (wb / w); b.y -= dy * diff * (wb / w); b.z -= dz * diff * (wb / w); }
}

export function bodyCenter(nodes: BoneNode[]): { x: number; y: number; z: number } {
  let x = 0, y = 0, z = 0, m = 0;
  for (const n of nodes) { x += n.x * n.mass; y += n.y * n.mass; z += n.z * n.mass; m += n.mass; }
  return { x: x / m, y: y / m, z: z / m };
}

export const RAGDOLL_NODE_COUNT = NODE_COUNT;
