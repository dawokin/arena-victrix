import * as THREE from 'three';
import { pickSpectatorRole, SPECTATOR_ROLES } from './catalog';
import { getContactShadowTexture } from './fx';
import { bladeGeometry, buildCuirass, buildHelmet, buildSandal, buildScutum, getMetalTexture, lathe, makeMaterialKit, scutumGeometry, segmentedBand } from './modelDetail';
import { ARENA_RADIUS } from './physics';
import type { AuraSprite } from './aura';
import type { HpArc } from './hpArc';
import { BOSSES } from './bosses';
import { ArenaHazard, FighterState, SpectatorState, WeaponId } from './types';

export interface FighterVisual {
  root: THREE.Group;
  bodyGroup: THREE.Group;
  hips: THREE.Group;
  torso: THREE.Mesh;
  legs: { thigh: THREE.Group; shin: THREE.Group }[];
  leftArm: THREE.Group;
  leftForearm: THREE.Group;
  rightArm: THREE.Group;
  rightForearm: THREE.Group;
  weaponPivot: THREE.Group;
  weaponMesh: THREE.Group;
  /** True for two-handed & dual weapons: both hands are IK-driven onto the haft. */
  twoHanded: boolean;
  /** Grip anchors in weaponPivot space (right hand near base, left hand up the haft). */
  gripMain: THREE.Object3D;
  gripOff: THREE.Object3D;
  /** Rest weapon orientation the idle pose relaxes toward (two-handed stance). */
  restWeaponRot: THREE.Euler;
  trail: THREE.Mesh | null;
  shieldGroup: THREE.Group;
  cape: THREE.Group | null;
  capeSegs: THREE.Group[];
  plume: THREE.Mesh | null;
  pteruges: THREE.Mesh[];
  statusRing: THREE.Mesh;
  /** Animated floor aura for elites & bosses (replaces the plain status ring). */
  aura: AuraSprite | null;
  /** Health / stamina arc under a gladiator's feet. */
  hpArc: HpArc | null;
  stunGroup: THREE.Group;
  hpBarBg: THREE.Mesh;
  hpBarFill: THREE.Mesh;
  mats: THREE.MeshStandardMaterial[];
  headGroup: THREE.Group;
  phase: number;
  recoil: number;
  /** Smoothed animation state written by rig.ts. */
  lean: number;
  windupBlend: number;
  hurtBlend: number;
  currentWeaponId: WeaponId | 'enemy_club' | 'enemy_trident' | 'enemy_maul' | 'enemy_bow';
}

function std(
  color: number,
  opts: Partial<THREE.MeshStandardMaterialParameters> = {}
): THREE.MeshStandardMaterial {
  return new THREE.MeshStandardMaterial({ color, roughness: 0.7, ...opts });
}

/** Build one articulated arm: shoulder pivot → upper arm → elbow pivot → forearm → hand. */
function buildArm(
  skin: THREE.MeshStandardMaterial,
  armor: THREE.MeshStandardMaterial,
  guard: THREE.MeshStandardMaterial,
  side: 1 | -1
): { arm: THREE.Group; forearm: THREE.Group; mats: THREE.MeshStandardMaterial[] } {
  const arm = new THREE.Group();
  const upper = new THREE.Mesh(new THREE.CylinderGeometry(0.115, 0.1, 0.36, 8), skin);
  upper.position.y = -0.18;
  upper.castShadow = true;
  arm.add(upper);

  // Manica (segmented arm guard) — the iconic gladiator detail
  const guardMesh = new THREE.Mesh(new THREE.CylinderGeometry(0.135, 0.125, 0.3, 8), guard);
  guardMesh.position.y = -0.2;
  arm.add(guardMesh);

  const pad = new THREE.Mesh(new THREE.SphereGeometry(0.175, 10, 8), armor);
  pad.scale.set(1, 0.82, 1);
  pad.castShadow = true;
  arm.add(pad);

  const forearm = new THREE.Group();
  forearm.position.y = -0.36;
  const lower = new THREE.Mesh(new THREE.CylinderGeometry(0.098, 0.085, 0.34, 8), skin);
  lower.position.y = -0.17;
  lower.castShadow = true;
  forearm.add(lower);
  const bracer = new THREE.Mesh(new THREE.CylinderGeometry(0.115, 0.105, 0.2, 8), guard);
  bracer.position.y = -0.16;
  forearm.add(bracer);
  const hand = new THREE.Mesh(new THREE.SphereGeometry(0.1, 8, 6), skin);
  hand.position.y = -0.36;
  forearm.add(hand);
  arm.add(forearm);

  arm.position.set(side * 0.44, 1.28, 0);
  arm.rotation.z = side * 0.34;
  return { arm, forearm, mats: [skin, armor, guard] };
}

/** Build one articulated leg: hip pivot → thigh → knee pivot → shin → foot. */
function buildLeg(
  skin: THREE.MeshStandardMaterial,
  greave: THREE.MeshStandardMaterial,
  sandal: THREE.MeshStandardMaterial,
  side: 1 | -1
): { thigh: THREE.Group; shin: THREE.Group } {
  const thigh = new THREE.Group();
  thigh.position.set(side * 0.19, 0.74, 0);
  const upper = new THREE.Mesh(new THREE.CylinderGeometry(0.145, 0.125, 0.34, 8), skin);
  upper.position.y = -0.17;
  upper.castShadow = true;
  thigh.add(upper);

  const shin = new THREE.Group();
  shin.position.y = -0.34;
  const lower = new THREE.Mesh(new THREE.CylinderGeometry(0.125, 0.1, 0.34, 8), skin);
  lower.position.y = -0.17;
  lower.castShadow = true;
  shin.add(lower);
  // Ocrea (bronze greave) on the leading leg
  const greaveMesh = new THREE.Mesh(new THREE.CylinderGeometry(0.14, 0.115, 0.3, 8, 1, true), greave);
  greaveMesh.position.y = -0.17;
  shin.add(greaveMesh);
  const foot = new THREE.Mesh(new THREE.BoxGeometry(0.17, 0.1, 0.3), sandal);
  foot.position.set(0, -0.38, 0.05);
  foot.castShadow = true;
  shin.add(foot);
  thigh.add(shin);
  return { thigh, shin };
}

/** Segmented cape with three nested groups so it can ripple segment by segment. */
function buildCape(color: number, trim: number): { cape: THREE.Group; segs: THREE.Group[]; mat: THREE.MeshStandardMaterial } {
  const cape = new THREE.Group();
  cape.position.set(0, 1.36, -0.26);
  const segs: THREE.Group[] = [];
  let parent: THREE.Group = cape;
  const capeMat = std(color, { roughness: 0.92, side: THREE.DoubleSide });
  const trimMat = std(trim, { roughness: 0.5, metalness: 0.4, side: THREE.DoubleSide });
  for (let i = 0; i < 3; i++) {
    const seg = new THREE.Group();
    seg.position.y = i === 0 ? 0 : -0.42;
    const panel = new THREE.Mesh(new THREE.PlaneGeometry(0.92 - i * 0.12, 0.44, 1, 1), capeMat);
    panel.position.set(0, -0.22, -0.02);
    panel.castShadow = true;
    seg.add(panel);
    const hem = new THREE.Mesh(new THREE.PlaneGeometry(0.92 - i * 0.12, 0.06), trimMat);
    hem.position.set(0, -0.44, -0.02);
    seg.add(hem);
    parent.add(seg);
    segs.push(seg);
    parent = seg;
  }
  return { cape, segs, mat: capeMat };
}

/**
 * Signature headgear per unique boss so every warlord reads instantly:
 * warlord = gilded laurel + transverse crest; dune = desert turban + sun disc;
 * storm = horned helm; frost = ice crown + frost beard; cinder = obsidian
 * crown with ember slits.
 */
function buildBossAdornment(
  headGroup: THREE.Group,
  hips: THREE.Group,
  kind: string,
  kit: { gold: THREE.MeshStandardMaterial; bronze: THREE.MeshStandardMaterial },
  mats: THREE.MeshStandardMaterial[]
): void {
  const gold = kit.gold;
  const bronze = kit.bronze;
  const add = (mesh: THREE.Mesh, parent: THREE.Object3D = headGroup) => {
    mesh.castShadow = true;
    parent.add(mesh);
    return mesh;
  };
  if (kind === 'dune_tyrant') {
    const turbanMat = std(0xe8d9b0, { roughness: 0.9 });
    mats.push(turbanMat);
    const turban = add(new THREE.Mesh(new THREE.SphereGeometry(0.32, 12, 8, 0, Math.PI * 2, 0, Math.PI * 0.55), turbanMat));
    turban.position.y = 0.22;
    const band = add(new THREE.Mesh(new THREE.TorusGeometry(0.3, 0.035, 6, 16), gold));
    band.rotation.x = Math.PI / 2;
    band.position.y = 0.2;
    const disc = add(new THREE.Mesh(new THREE.CylinderGeometry(0.09, 0.09, 0.03, 12), gold));
    disc.rotation.x = Math.PI / 2;
    disc.position.set(0, 0.24, 0.3);
  } else if (kind === 'storm_chief') {
    [-1, 1].forEach((s) => {
      const horn = add(new THREE.Mesh(new THREE.ConeGeometry(0.09, 0.5, 7), bronze));
      horn.position.set(s * 0.34, 0.42, -0.02);
      horn.rotation.z = -s * 0.7;
      const tip = add(new THREE.Mesh(new THREE.SphereGeometry(0.035, 6, 5), gold));
      tip.position.set(s * 0.5, 0.62, -0.02);
    });
    const band = add(new THREE.Mesh(new THREE.TorusGeometry(0.3, 0.04, 6, 16), bronze));
    band.rotation.x = Math.PI / 2;
    band.position.y = 0.28;
  } else if (kind === 'frost_jarl') {
    const iceMat = std(0xbfe9ff, { roughness: 0.15, metalness: 0.2 });
    mats.push(iceMat);
    for (let i = 0; i < 7; i++) {
      const a = (i / 7) * Math.PI * 2;
      const spike = add(new THREE.Mesh(new THREE.ConeGeometry(0.06, 0.34, 5), iceMat));
      spike.position.set(Math.cos(a) * 0.28, 0.42, Math.sin(a) * 0.28);
    }
    const beardMat = std(0xdceef8, { roughness: 0.95 });
    mats.push(beardMat);
    const beard = add(new THREE.Mesh(new THREE.ConeGeometry(0.16, 0.42, 7), beardMat));
    beard.position.set(0, -0.18, 0.2);
    beard.rotation.x = Math.PI;
  } else if (kind === 'cinder_colossus') {
    const obsidian = std(0x1a0f0c, { roughness: 0.35, metalness: 0.6 });
    mats.push(obsidian);
    for (let i = 0; i < 5; i++) {
      const a = (i / 5) * Math.PI * 2;
      const shard = add(new THREE.Mesh(new THREE.ConeGeometry(0.08, 0.4, 4), obsidian));
      shard.position.set(Math.cos(a) * 0.26, 0.44, Math.sin(a) * 0.26);
    }
    const slitMat = new THREE.MeshBasicMaterial({ color: 0xff5a1f });
    const slit = new THREE.Mesh(new THREE.BoxGeometry(0.3, 0.05, 0.02), slitMat);
    slit.position.set(0, 0.1, 0.28);
    headGroup.add(slit);
    [-1, 1].forEach((s) => {
      const pauldron = new THREE.Mesh(new THREE.DodecahedronGeometry(0.22, 0), obsidian);
      pauldron.position.set(s * 0.52, 1.32, 0);
      pauldron.castShadow = true;
      hips.add(pauldron);
    });
  } else {
    // warlord: gilded laurel wreath + transverse officer crest
    for (let i = 0; i < 10; i++) {
      const a = (i / 10) * Math.PI * 2;
      const leaf = add(new THREE.Mesh(new THREE.ConeGeometry(0.045, 0.15, 4), gold));
      leaf.position.set(Math.cos(a) * 0.3, 0.3, Math.sin(a) * 0.3);
      leaf.rotation.z = -Math.cos(a) * 0.5;
      leaf.rotation.x = Math.sin(a) * 0.5;
    }
  }
}


function makeSandTexture(): THREE.CanvasTexture {
  const size = 512;
  const canvas = document.createElement('canvas');
  canvas.width = size;
  canvas.height = size;
  const ctx = canvas.getContext('2d')!;

  const grad = ctx.createRadialGradient(size / 2, size / 2, 20, size / 2, size / 2, size / 2);
  grad.addColorStop(0, '#dfc08d');
  grad.addColorStop(0.55, '#d2ae76');
  grad.addColorStop(1, '#b88f56');
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, size, size);

  // Grain speckles
  for (let i = 0; i < 6500; i++) {
    const x = Math.random() * size;
    const y = Math.random() * size;
    const shade = Math.random() > 0.5 ? 'rgba(255,244,214,0.14)' : 'rgba(110,76,38,0.13)';
    ctx.fillStyle = shade;
    ctx.fillRect(x, y, 2, 2);
  }

  // Concentric Roman arena sand rings & subtle center mosaic emblem
  ctx.strokeStyle = 'rgba(140, 98, 48, 0.22)';
  ctx.lineWidth = 3;
  [80, 145, 205].forEach((r) => {
    ctx.beginPath();
    ctx.arc(size / 2, size / 2, r, 0, Math.PI * 2);
    ctx.stroke();
  });

  // Subtle carved sun-compass lines in center
  ctx.strokeStyle = 'rgba(155, 58, 36, 0.16)';
  ctx.lineWidth = 2;
  for (let a = 0; a < 8; a++) {
    const ang = (a / 8) * Math.PI * 2;
    ctx.beginPath();
    ctx.moveTo(size / 2 + Math.cos(ang) * 18, size / 2 + Math.sin(ang) * 18);
    ctx.lineTo(size / 2 + Math.cos(ang) * 65, size / 2 + Math.sin(ang) * 65);
    ctx.stroke();
  }

  // SPQR emblem stamped into the sand at the arena heart
  ctx.save();
  ctx.translate(size / 2, size / 2);
  ctx.strokeStyle = 'rgba(122, 44, 26, 0.30)';
  ctx.lineWidth = 5;
  ctx.beginPath();
  ctx.arc(0, 0, 52, 0, Math.PI * 2);
  ctx.stroke();
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.arc(0, 0, 44, 0, Math.PI * 2);
  ctx.stroke();
  ctx.fillStyle = 'rgba(122, 44, 26, 0.34)';
  ctx.font = 'bold 30px Georgia, serif';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText('S·P·Q·R', 0, 0);
  // Laurel sprigs flanking the emblem
  ctx.strokeStyle = 'rgba(96, 62, 26, 0.28)';
  ctx.lineWidth = 3;
  [-1, 1].forEach((side) => {
    ctx.beginPath();
    ctx.arc(side * 46, 0, 26, side > 0 ? Math.PI * 0.6 : Math.PI * 1.4, side > 0 ? Math.PI * 1.4 : Math.PI * 0.4, side < 0);
    ctx.stroke();
  });
  ctx.restore();

  // Scuff & blood stains so the sand reads as fought-over
  for (let i = 0; i < 26; i++) {
    const a = Math.random() * Math.PI * 2;
    const r = 40 + Math.random() * 190;
    const x = size / 2 + Math.cos(a) * r;
    const y = size / 2 + Math.sin(a) * r;
    const rad = 6 + Math.random() * 22;
    const stain = ctx.createRadialGradient(x, y, 0, x, y, rad);
    const dark = Math.random() < 0.4;
    stain.addColorStop(0, dark ? 'rgba(96, 30, 20, 0.22)' : 'rgba(120, 88, 48, 0.18)');
    stain.addColorStop(1, 'rgba(0,0,0,0)');
    ctx.fillStyle = stain;
    ctx.beginPath();
    ctx.arc(x, y, rad, 0, Math.PI * 2);
    ctx.fill();
  }

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

export function buildColosseumEnvironment(scene: THREE.Object3D): {
  hazards: ArenaHazard[];
  brazierFlames: THREE.Mesh[];
  brazierLights: THREE.PointLight[];
} {
  const envGroup = new THREE.Group();
  const hazards: ArenaHazard[] = [];
  const brazierFlames: THREE.Mesh[] = [];
  const brazierLights: THREE.PointLight[] = [];

  // Sand floor
  const sandGeo = new THREE.CircleGeometry(ARENA_RADIUS + 0.5, 64);
  sandGeo.rotateX(-Math.PI / 2);
  const sandMat = new THREE.MeshStandardMaterial({
    map: makeSandTexture(),
    roughness: 0.94,
    metalness: 0.04,
  });
  const sandMesh = new THREE.Mesh(sandGeo, sandMat);
  sandMesh.receiveShadow = true;
  envGroup.add(sandMesh);

  // Subtle stone rim border inside floor
  const rimGeo = new THREE.RingGeometry(ARENA_RADIUS - 0.35, ARENA_RADIUS + 0.3, 64);
  rimGeo.rotateX(-Math.PI / 2);
  const rimMat = new THREE.MeshStandardMaterial({ color: 0x8f7e67, roughness: 0.85 });
  const rimMesh = new THREE.Mesh(rimGeo, rimMat);
  rimMesh.position.y = 0.02;
  rimMesh.receiveShadow = true;
  envGroup.add(rimMesh);

  // Materials for travertine stone
  const stoneLight = new THREE.MeshStandardMaterial({ color: 0xc9b595, roughness: 0.82 });
  const stoneMid = new THREE.MeshStandardMaterial({ color: 0xa89274, roughness: 0.88 });
  const stoneDark = new THREE.MeshStandardMaterial({ color: 0x6f5e4a, roughness: 0.92 });
  const imperialPurple = new THREE.MeshStandardMaterial({ color: 0x6b21a8, roughness: 0.65 });
  const goldMat = new THREE.MeshStandardMaterial({ color: 0xf59e0b, roughness: 0.3, metalness: 0.7 });

  // Inner Podium Wall (cylinder shell made of segments + arch columns)
  const podiumSegs = 40;
  for (let i = 0; i < podiumSegs; i++) {
    const angle = (i / podiumSegs) * Math.PI * 2;
    const isGate = i % 10 === 0;
    const r = ARENA_RADIUS + 0.9;
    const x = Math.cos(angle) * r;
    const z = Math.sin(angle) * r;

    const block = new THREE.Mesh(
      new THREE.BoxGeometry(isGate ? 2.2 : 3.55, isGate ? 1.0 : 3.3, 1.8),
      isGate ? stoneDark : stoneMid
    );
    block.position.set(x, isGate ? 3.2 : 1.65, z);
    block.rotation.y = -angle + Math.PI / 2;
    block.castShadow = true;
    block.receiveShadow = true;
    envGroup.add(block);

    // Podium ledge coping
    const coping = new THREE.Mesh(new THREE.BoxGeometry(3.65, 0.35, 2.2), stoneLight);
    coping.position.set(x, 3.4, z);
    coping.rotation.y = -angle + Math.PI / 2;
    envGroup.add(coping);

    // Decorative pilasters every 2 segments
    if (i % 2 === 0) {
      const pilaster = new THREE.Mesh(new THREE.BoxGeometry(0.65, 3.6, 0.55), stoneLight);
      pilaster.position.set(
        Math.cos(angle) * (ARENA_RADIUS + 0.08),
        1.8,
        Math.sin(angle) * (ARENA_RADIUS + 0.08)
      );
      pilaster.rotation.y = -angle + Math.PI / 2;
      pilaster.castShadow = true;
      envGroup.add(pilaster);
    }
  }

  // Tiered Colosseum Seating Rings (3 rising stone amphitheater tiers)
  const tiers = [
    { innerR: 20.9, outerR: 24.1, y: 3.3, height: 1.4, mat: stoneMid },
    { innerR: 23.9, outerR: 27.2, y: 4.6, height: 1.6, mat: stoneLight },
    { innerR: 27.0, outerR: 30.6, y: 6.1, height: 1.8, mat: stoneMid },
  ];

  tiers.forEach((tier) => {
    const segs = 48;
    for (let i = 0; i < segs; i++) {
      const a = (i / segs) * Math.PI * 2;
      const midR = (tier.innerR + tier.outerR) / 2;
      const depth = tier.outerR - tier.innerR;
      const width = (2 * Math.PI * midR) / segs + 0.25;
      const step = new THREE.Mesh(new THREE.BoxGeometry(width, tier.height, depth), tier.mat);
      step.position.set(Math.cos(a) * midR, tier.y + tier.height / 2 - 1.2, Math.sin(a) * midR);
      step.rotation.y = -a + Math.PI / 2;
      step.receiveShadow = true;
      envGroup.add(step);
    }
  });

  // Outer Colonnade Arches & Pillars
  const colonnadeCount = 28;
  for (let i = 0; i < colonnadeCount; i++) {
    const a = (i / colonnadeCount) * Math.PI * 2;
    const r = 30.8;
    const col = new THREE.Mesh(new THREE.CylinderGeometry(0.55, 0.65, 5.6, 10), stoneLight);
    col.position.set(Math.cos(a) * r, 8.9, Math.sin(a) * r);
    col.castShadow = true;
    envGroup.add(col);

    // Top lintel ring piece
    const lintel = new THREE.Mesh(new THREE.BoxGeometry(7.4, 1.3, 1.8), stoneLight);
    lintel.position.set(Math.cos(a) * r, 11.9, Math.sin(a) * r);
    lintel.rotation.y = -a + Math.PI / 2;
    envGroup.add(lintel);
  }

  // Emperor's Imperial Box (Pulvinar) at North rim (angle = -PI/2, z < 0)
  const boxGroup = new THREE.Group();
  boxGroup.position.set(0, 4.6, -(ARENA_RADIUS + 3.2));
  const canopy = new THREE.Mesh(new THREE.BoxGeometry(8.5, 0.5, 4.4), imperialPurple);
  canopy.position.set(0, 4.2, 0);
  canopy.castShadow = true;
  boxGroup.add(canopy);
  const goldTrim = new THREE.Mesh(new THREE.BoxGeometry(8.8, 0.24, 4.7), goldMat);
  goldTrim.position.set(0, 3.95, 0);
  boxGroup.add(goldTrim);
  [-3.8, 3.8].forEach((px) => {
    const p = new THREE.Mesh(new THREE.CylinderGeometry(0.24, 0.28, 4.2, 10), stoneLight);
    p.position.set(px, 2.0, 1.6);
    boxGroup.add(p);
    const eagle = new THREE.Mesh(new THREE.OctahedronGeometry(0.45, 0), goldMat);
    eagle.position.set(px, 4.85, 1.6);
    boxGroup.add(eagle);
  });
  const throne = new THREE.Mesh(new THREE.BoxGeometry(2.0, 1.8, 1.4), goldMat);
  throne.position.set(0, 0.9, 0.2);
  boxGroup.add(throne);
  envGroup.add(boxGroup);

  // 4 Flaming Spiked Arena Braziers (interactive shove hazards!)
  const hazardAngles = [Math.PI * 0.25, Math.PI * 0.75, Math.PI * 1.25, Math.PI * 1.75];
  const ironMat = new THREE.MeshStandardMaterial({ color: 0x3f3a36, roughness: 0.45, metalness: 0.7 });
  const spikeMat = new THREE.MeshStandardMaterial({ color: 0x9ca3af, roughness: 0.3, metalness: 0.85 });
  const emberMat = new THREE.MeshBasicMaterial({ color: 0xff6b1a });

  hazardAngles.forEach((ang, idx) => {
    const r = 12.2;
    const x = Math.cos(ang) * r;
    const z = Math.sin(ang) * r;

    const brazier = new THREE.Group();
    brazier.position.set(x, 0, z);

    const base = new THREE.Mesh(new THREE.CylinderGeometry(1.05, 1.3, 0.65, 12), stoneDark);
    base.position.y = 0.32;
    base.castShadow = true;
    base.receiveShadow = true;
    brazier.add(base);

    const bowl = new THREE.Mesh(new THREE.CylinderGeometry(1.15, 0.65, 0.95, 12), ironMat);
    bowl.position.y = 1.05;
    bowl.castShadow = true;
    brazier.add(bowl);

    // Iron spikes around base so shoving enemies into it clearly hurts!
    for (let s = 0; s < 8; s++) {
      const sa = (s / 8) * Math.PI * 2;
      const spike = new THREE.Mesh(new THREE.ConeGeometry(0.14, 0.65, 6), spikeMat);
      spike.position.set(Math.cos(sa) * 1.15, 0.72, Math.sin(sa) * 1.15);
      spike.rotation.z = -Math.cos(sa) * 0.85;
      spike.rotation.x = Math.sin(sa) * 0.85;
      brazier.add(spike);
    }

    const flame = new THREE.Mesh(new THREE.ConeGeometry(0.68, 1.35, 8), emberMat);
    flame.position.y = 1.95;
    brazier.add(flame);
    brazierFlames.push(flame);

    // Danger ring on sand
    const hazardRing = new THREE.Mesh(
      new THREE.RingGeometry(1.25, 1.48, 24),
      new THREE.MeshBasicMaterial({ color: 0xf97316, transparent: true, opacity: 0.38, side: THREE.DoubleSide })
    );
    hazardRing.rotation.x = -Math.PI / 2;
    hazardRing.position.y = 0.03;
    brazier.add(hazardRing);

    if (idx % 2 === 0) {
      const pLight = new THREE.PointLight(0xff7a22, 6.5, 11);
      pLight.position.set(x, 2.5, z);
      envGroup.add(pLight);
      brazierLights.push(pLight);
    }

    envGroup.add(brazier);
    hazards.push({
      id: `hazard_${idx}`,
      kind: 'brazier',
      x,
      z,
      radius: 1.35,
      damage: 22,
    });
  });

  scene.add(envGroup);
  return { hazards, brazierFlames, brazierLights };
}

export interface Atmosphere {
  dust: THREE.Points;
  banners: THREE.Mesh[];
  velarium: THREE.Mesh;
  sky: THREE.Mesh;
  update: (time: number, dt: number) => void;
}

export interface AtmosphereOptions {
  sky: [string, string, string, string];
  velarium: boolean;
  banners: boolean;
  bannerColors?: number[];
  particles: {
    color: number;
    size: number;
    count: number;
    /** + rises (dust, embers, fireflies), − falls (snow, ash) */
    speed: number;
    opacity: number;
    wind: number;
    additive?: boolean;
  };
}

export const DEFAULT_ATMOSPHERE: AtmosphereOptions = {
  sky: ['#2b1c12', '#7a4a22', '#d98f45', '#ffe6b8'],
  velarium: true,
  banners: true,
  particles: { color: 0xffe6b0, size: 0.16, count: 420, speed: 0.4, opacity: 0.5, wind: 0.004 },
};

/**
 * Sky dome, optional imperial awning & vexilla banners, plus themed particles
 * (sunlit dust, snow, volcanic ash, forest fireflies, desert sand).
 */
export function createAtmosphere(
  scene: THREE.Object3D,
  opts: AtmosphereOptions = DEFAULT_ATMOSPHERE
): Atmosphere {
  const skyCanvas = document.createElement('canvas');
  skyCanvas.width = 8;
  skyCanvas.height = 256;
  const sctx = skyCanvas.getContext('2d')!;
  const grad = sctx.createLinearGradient(0, 0, 0, 256);
  grad.addColorStop(0, opts.sky[0]);
  grad.addColorStop(0.42, opts.sky[1]);
  grad.addColorStop(0.72, opts.sky[2]);
  grad.addColorStop(1, opts.sky[3]);
  sctx.fillStyle = grad;
  sctx.fillRect(0, 0, 8, 256);
  const skyTex = new THREE.CanvasTexture(skyCanvas);
  skyTex.colorSpace = THREE.SRGBColorSpace;
  const sky = new THREE.Mesh(
    new THREE.SphereGeometry(140, 24, 16),
    new THREE.MeshBasicMaterial({ map: skyTex, side: THREE.BackSide, fog: false })
  );
  scene.add(sky);

  const velarium = new THREE.Mesh(
    new THREE.RingGeometry(24.5, 34.5, 48, 1),
    new THREE.MeshStandardMaterial({
      color: 0x7c2d12,
      roughness: 0.85,
      side: THREE.DoubleSide,
      transparent: true,
      opacity: 0.92,
    })
  );
  velarium.rotation.x = -Math.PI / 2;
  velarium.position.y = 14.6;
  velarium.visible = opts.velarium;
  scene.add(velarium);

  if (opts.velarium) {
    const goldRing = new THREE.Mesh(
      new THREE.TorusGeometry(29.5, 0.22, 8, 64),
      new THREE.MeshStandardMaterial({ color: 0xf59e0b, metalness: 0.75, roughness: 0.3 })
    );
    goldRing.rotation.x = Math.PI / 2;
    goldRing.position.y = 14.4;
    scene.add(goldRing);
  }

  const banners: THREE.Mesh[] = [];
  if (opts.banners) {
    const bannerColors = opts.bannerColors ?? [0x991b1b, 0xfacc15, 0x6b21a8, 0x0f766e];
    for (let i = 0; i < 16; i++) {
      const a = (i / 16) * Math.PI * 2 + 0.1;
      const banner = new THREE.Mesh(
        new THREE.PlaneGeometry(1.5, 4.2),
        new THREE.MeshStandardMaterial({
          color: bannerColors[i % bannerColors.length],
          roughness: 0.9,
          side: THREE.DoubleSide,
        })
      );
      banner.position.set(Math.cos(a) * (ARENA_RADIUS + 0.55), 1.5, Math.sin(a) * (ARENA_RADIUS + 0.55));
      banner.rotation.y = -a + Math.PI / 2;
      banner.userData.phase = i * 0.7;
      scene.add(banner);
      banners.push(banner);
      const fringe = new THREE.Mesh(
        new THREE.PlaneGeometry(1.55, 0.28),
        new THREE.MeshStandardMaterial({ color: 0xfbbf24, roughness: 0.4, metalness: 0.5, side: THREE.DoubleSide })
      );
      fringe.position.set(0, -2.2, 0.01);
      banner.add(fringe);
    }
  }

  const pc = opts.particles;
  const count = pc.count;
  const positions = new Float32Array(count * 3);
  const speeds = new Float32Array(count);
  for (let i = 0; i < count; i++) {
    const a = Math.random() * Math.PI * 2;
    const r = Math.random() * (ARENA_RADIUS + 6);
    positions[i * 3] = Math.cos(a) * r;
    positions[i * 3 + 1] = Math.random() * 15;
    positions[i * 3 + 2] = Math.sin(a) * r;
    speeds[i] = pc.speed * (0.45 + Math.random() * 1.1);
  }
  const dustGeo = new THREE.BufferGeometry();
  dustGeo.setAttribute('position', new THREE.BufferAttribute(positions, 3));
  const dust = new THREE.Points(
    dustGeo,
    new THREE.PointsMaterial({
      color: pc.color,
      size: pc.size,
      transparent: true,
      opacity: pc.opacity,
      sizeAttenuation: true,
      depthWrite: false,
      blending: pc.additive ? THREE.AdditiveBlending : THREE.NormalBlending,
    })
  );
  scene.add(dust);

  return {
    dust,
    banners,
    velarium,
    sky,
    update: (time: number, dt: number) => {
      const pos = dustGeo.getAttribute('position') as THREE.BufferAttribute;
      for (let i = 0; i < count; i++) {
        let y = pos.getY(i) + speeds[i] * dt;
        if (y > 15) y = 0.2;
        if (y < 0) y = 14.8;
        pos.setY(i, y);
        pos.setX(i, pos.getX(i) + Math.sin(time * 0.6 + i) * pc.wind + pc.wind * 0.6);
        if (pos.getX(i) > ARENA_RADIUS + 8) pos.setX(i, -(ARENA_RADIUS + 8));
      }
      pos.needsUpdate = true;

      banners.forEach((b) => {
        const phase = (b.userData.phase as number) || 0;
        b.rotation.z = Math.sin(time * 1.6 + phase) * 0.07;
        b.position.y = 1.5 + Math.sin(time * 1.1 + phase) * 0.06;
      });
      velarium.rotation.z = time * 0.006;
    },
  };
}

/** Vertical light column marking elites (affix colour) and bosses (gold). */
export function createEliteBeam(colorHex: number, boss = false): THREE.Group {
  const g = new THREE.Group();
  const beam = new THREE.Mesh(
    new THREE.CylinderGeometry(boss ? 1.5 : 0.85, boss ? 1.9 : 1.05, boss ? 12 : 8, 12, 1, true),
    new THREE.MeshBasicMaterial({
      color: colorHex,
      transparent: true,
      opacity: boss ? 0.24 : 0.16,
      side: THREE.DoubleSide,
      depthWrite: false,
      blending: THREE.AdditiveBlending,
    })
  );
  beam.position.y = boss ? 6 : 4;
  g.add(beam);

  const rune = new THREE.Mesh(
    new THREE.TorusGeometry(boss ? 1.5 : 1.05, 0.05, 6, 26),
    new THREE.MeshBasicMaterial({ color: colorHex, transparent: true, opacity: 0.75 })
  );
  rune.rotation.x = Math.PI / 2;
  rune.position.y = 0.2;
  g.add(rune);
  return g;
}

export interface CrowdOptions {
  tiers?: { tierIndex: number; radius: number; y: number; count: number }[];
  palette?: number[];
  background?: boolean;
  backgroundY?: number;
}

export function createSpectators(scene: THREE.Object3D, opts: CrowdOptions = {}): {
  spectators: SpectatorState[];
  spectatorMeshes: Map<string, THREE.Group>;
} {
  const spectators: SpectatorState[] = [];
  const spectatorMeshes = new Map<string, THREE.Group>();
  const crowdGroup = new THREE.Group();

  const plebColors = opts.palette ?? [0xfef3c7, 0xd6d3d1, 0xb45309, 0x65a30d, 0xc2410c, 0x0f766e];

  const tierConfigs = opts.tiers ?? [
    { tierIndex: 0, radius: 22.3, y: 3.55, count: 68 },
    { tierIndex: 1, radius: 25.4, y: 4.95, count: 64 },
  ];

  let idx = 0;
  for (const cfg of tierConfigs) {
    for (let i = 0; i < cfg.count; i++) {
      // Leave small gap right behind Emperor's seat
      const angle = (i / cfg.count) * Math.PI * 2 + (cfg.tierIndex === 1 ? 0.04 : 0);
      const normAngle = Math.atan2(Math.sin(angle), Math.cos(angle));
      if (Math.abs(normAngle + Math.PI / 2) < 0.22 && cfg.tierIndex === 0) continue;

      const jitterR = (Math.random() - 0.5) * 0.85;
      const r = cfg.radius + jitterR;
      const x = Math.cos(angle) * r;
      const z = Math.sin(angle) * r;

      const role = pickSpectatorRole(Math.random());
      const roleDef = SPECTATOR_ROLES[role];
      const tunicColor =
        role === 'pleb' ? plebColors[Math.floor(Math.random() * plebColors.length)] : roleDef.tunicColor;
      const accentColor = roleDef.accentColor;

      const id = `spec_${idx++}`;
      const spec: SpectatorState = {
        id,
        x,
        y: cfg.y,
        z,
        baseX: x,
        baseY: cfg.y,
        baseZ: z,
        tierIndex: cfg.tierIndex,
        angle,
        seatRadius: r,
        role,
        tunicColor,
        accentColor,
        bobPhase: Math.random() * Math.PI * 2,
        cheerBoost: 0,
        isGrabbed: false,
        isThrownToArena: false,
        vx: 0,
        vy: 0,
        vz: 0,
        radius: 0.65,
      };
      spectators.push(spec);

      const g = new THREE.Group();
      g.position.set(x, cfg.y, z);
      g.rotation.y = Math.atan2(-x, -z);
      if (role === 'champion') g.scale.setScalar(1.12);
      else if (role === 'praetorian') g.scale.setScalar(1.06);

      const tunicMat = new THREE.MeshStandardMaterial({ color: tunicColor, roughness: 0.82 });
      const accentMat = new THREE.MeshStandardMaterial({
        color: accentColor, roughness: 0.46,
        metalness: role === 'praetorian' || role === 'champion' ? 0.62 : 0.12,
      });
      const skinTones = [0xe8b48c, 0xd9a06f, 0xb97f52, 0x8a5a34];
      const skinMat = new THREE.MeshStandardMaterial({
        color: skinTones[idx % skinTones.length], roughness: 0.75,
      });
      // Vary stature so the crowd doesn't read as clones
      g.scale.y *= 0.92 + ((idx * 37) % 10) / 10 * 0.16;

      // Draped tunic: lathed profile + shoulder folds instead of a plain cylinder
      const body = new THREE.Mesh(
        lathe([[0.16, 0], [0.33, 0.04], [0.35, 0.3], [0.3, 0.62], [0.26, 0.86], [0.16, 0.92]], 10),
        tunicMat
      );
      body.position.y = 0.02;
      body.castShadow = true;
      g.add(body);

      // Toga folds / clavus stripes
      [-1, 1].forEach((sx) => {
        const fold = new THREE.Mesh(new THREE.BoxGeometry(0.055, 0.72, 0.03), accentMat);
        fold.position.set(sx * 0.14, 0.5, 0.3);
        fold.rotation.z = sx * 0.06;
        g.add(fold);
      });
      if (role === 'senator') {
        const sash = new THREE.Mesh(
          new THREE.TorusGeometry(0.3, 0.045, 6, 14, Math.PI * 1.2), accentMat
        );
        sash.rotation.x = Math.PI / 2.4;
        sash.rotation.z = 0.5;
        sash.position.y = 0.58;
        g.add(sash);
      }

      // Neck + face with hair and a simple nose
      const neck = new THREE.Mesh(new THREE.CylinderGeometry(0.09, 0.11, 0.13, 8), skinMat);
      neck.position.y = 0.94;
      g.add(neck);
      const head = new THREE.Mesh(new THREE.SphereGeometry(0.22, 12, 10), skinMat);
      head.position.y = 1.12;
      head.castShadow = true;
      g.add(head);
      const hair = new THREE.Mesh(
        new THREE.SphereGeometry(0.225, 10, 8, 0, Math.PI * 2, 0, Math.PI * 0.5),
        new THREE.MeshStandardMaterial({ color: 0x33241a, roughness: 0.95 })
      );
      hair.position.y = 1.15;
      g.add(hair);
      const nose = new THREE.Mesh(new THREE.ConeGeometry(0.04, 0.09, 5), skinMat);
      nose.rotation.x = Math.PI / 2;
      nose.position.set(0, 1.1, 0.22);
      g.add(nose);

      // Elite spectators: crested helmet + armored pauldrons
      if (role === 'praetorian' || role === 'champion') {
        const helm = new THREE.Mesh(
          new THREE.SphereGeometry(0.245, 12, 10, 0, Math.PI * 2, 0, Math.PI * 0.62),
          new THREE.MeshStandardMaterial({ color: 0xb89652, metalness: 0.78, roughness: 0.3 })
        );
        helm.position.y = 1.13;
        g.add(helm);
        const crest = new THREE.Mesh(new THREE.BoxGeometry(0.08, 0.22, 0.46), accentMat);
        crest.position.y = 1.38;
        g.add(crest);
        [-1, 1].forEach((sx) => {
          const pad = new THREE.Mesh(new THREE.SphereGeometry(0.14, 10, 8), accentMat);
          pad.scale.y = 0.75;
          pad.position.set(sx * 0.32, 0.82, 0);
          g.add(pad);
        });
      }

      // Articulated cheering arms with hands
      [-0.36, 0.36].forEach((ax) => {
        const arm = new THREE.Mesh(new THREE.CylinderGeometry(0.075, 0.06, 0.46, 7), skinMat);
        arm.position.set(ax, 0.88, 0.08);
        arm.rotation.z = ax < 0 ? 0.55 : -0.55;
        arm.castShadow = true;
        g.add(arm);
        const hand = new THREE.Mesh(new THREE.SphereGeometry(0.085, 8, 6), skinMat);
        hand.position.set(ax + (ax < 0 ? -0.13 : 0.13), 1.1, 0.08);
        g.add(hand);
      });

      // Crowd variety: pileus caps, fans and scrolls
      if (role === 'pleb' && idx % 3 === 0) {
        const cap = new THREE.Mesh(
          new THREE.ConeGeometry(0.16, 0.2, 8),
          new THREE.MeshStandardMaterial({ color: 0x8a6a42, roughness: 0.95 })
        );
        cap.position.y = 1.32;
        g.add(cap);
      }
      if (idx % 4 === 1) {
        const fan = new THREE.Mesh(
          new THREE.CircleGeometry(0.14, 10, 0, Math.PI),
          new THREE.MeshStandardMaterial({ color: accentColor, roughness: 0.7, side: THREE.DoubleSide })
        );
        fan.position.set(0.5, 1.22, 0.1);
        fan.rotation.z = -0.4;
        g.add(fan);
      } else if (idx % 4 === 3 && role !== 'praetorian' && role !== 'champion') {
        const scroll = new THREE.Mesh(
          new THREE.CylinderGeometry(0.05, 0.05, 0.34, 7),
          new THREE.MeshStandardMaterial({ color: 0xead9b0, roughness: 0.9 })
        );
        scroll.position.set(-0.5, 1.16, 0.1);
        scroll.rotation.z = 0.5;
        g.add(scroll);
      }

      crowdGroup.add(g);
      spectatorMeshes.set(id, g);
    }
  }

  // Non-interactive background Tier 2 spectators via InstancedMesh for grand scale
  const bgCount = opts.background === false ? 0 : 120;
  const bgBodyGeo = new THREE.CylinderGeometry(0.3, 0.38, 1.0, 6);
  const bgMat = new THREE.MeshStandardMaterial({ color: 0xd6c7b2, roughness: 0.85 });
  const inst = new THREE.InstancedMesh(bgBodyGeo, bgMat, bgCount);
  const dummy = new THREE.Object3D();
  const color = new THREE.Color();
  for (let i = 0; i < bgCount; i++) {
    const a = (i / bgCount) * Math.PI * 2;
    const r = 28.4 + (i % 2) * 1.1;
    dummy.position.set(Math.cos(a) * r, 7.15 + (i % 2) * 0.35, Math.sin(a) * r);
    dummy.rotation.y = -a;
    dummy.updateMatrix();
    inst.setMatrixAt(i, dummy.matrix);
    color.setHex(plebColors[i % plebColors.length]);
    inst.setColorAt(i, color);
  }
  inst.instanceMatrix.needsUpdate = true;
  if (inst.instanceColor) inst.instanceColor.needsUpdate = true;
  crowdGroup.add(inst);

  scene.add(crowdGroup);
  return { spectators, spectatorMeshes };
}

export function createWeaponMesh(
  weaponId: WeaponId | 'enemy_club' | 'enemy_trident' | 'enemy_maul' | 'enemy_bow'
): THREE.Group {
  const g = new THREE.Group();
  const kit = makeMaterialKit(0x991b1b, 0xfacc15);
  const steel = kit.steel;
  const bronze = kit.bronze;
  const wood = kit.wood;
  const leather = kit.leather;

  /** Adds a wrapped grip and a pommel to any hafted weapon. */
  const grip = (length: number, radius = 0.055, zStart = 0) => {
    const core = new THREE.Mesh(new THREE.CylinderGeometry(radius, radius * 0.92, length, 10), wood);
    core.rotation.x = Math.PI / 2;
    core.position.z = zStart + length / 2;
    core.castShadow = true;
    g.add(core);
    for (let i = 0; i < 5; i++) {
      const wrap = new THREE.Mesh(new THREE.TorusGeometry(radius * 1.06, 0.012, 4, 10), leather);
      wrap.position.z = zStart + 0.08 + i * (length - 0.16) / 4;
      g.add(wrap);
    }
    const pommel = new THREE.Mesh(
      lathe([[0.02, 0], [radius * 1.4, 0.02], [radius * 1.5, 0.07], [radius * 0.8, 0.11], [0, 0.12]], 10),
      bronze
    );
    pommel.rotation.x = Math.PI / 2;
    pommel.position.z = zStart - 0.05;
    g.add(pommel);
  };

  const rivet = (x: number, z: number) => {
    const r = new THREE.Mesh(new THREE.SphereGeometry(0.022, 6, 5), kit.gold);
    r.position.set(x, 0.035, z);
    g.add(r);
  };

  if (weaponId === 'gladius' || weaponId === 'enemy_club') {
    const isEnemy = weaponId === 'enemy_club';
    grip(0.36, 0.055, -0.02);
    const guard = new THREE.Mesh(new THREE.BoxGeometry(0.34, 0.075, 0.11), bronze);
    guard.position.z = 0.33;
    g.add(guard);
    [-0.13, 0.13].forEach((x) => {
      const q = new THREE.Mesh(new THREE.SphereGeometry(0.04, 8, 6), kit.gold);
      q.position.set(x, 0, 0.33);
      g.add(q);
    });
    const blade = new THREE.Mesh(
      bladeGeometry(isEnemy ? 1.0 : 1.3, 0.105, 0.032),
      isEnemy ? kit.darkSteel : steel
    );
    blade.position.z = 0.38;
    blade.castShadow = true;
    g.add(blade);
    // Fuller line + ricasso + honed bright edges that catch the sun
    const fuller = new THREE.Mesh(new THREE.BoxGeometry(0.012, 0.006, 0.9), kit.darkSteel);
    fuller.position.set(0, 0.034, 0.9);
    g.add(fuller);
    [-1, 1].forEach((sx) => {
      const edge = new THREE.Mesh(
        new THREE.BoxGeometry(0.014, 0.008, 1.15),
        new THREE.MeshStandardMaterial({ color: 0xffffff, metalness: 0.95, roughness: 0.12 })
      );
      edge.position.set(sx * 0.085, 0, 0.95);
      g.add(edge);
    });
  } else if (weaponId === 'trident') {
    // HASTA: two-handed thrusting spear with a single leaf-shaped blade.
    grip(2.45, 0.05, -0.3);
    const collar = new THREE.Mesh(new THREE.CylinderGeometry(0.075, 0.065, 0.16, 10), bronze);
    collar.rotation.x = Math.PI / 2;
    collar.position.z = 2.06;
    g.add(collar);
    const blade = new THREE.Mesh(bladeGeometry(0.85, 0.11, 0.032), steel);
    blade.position.z = 2.14;
    blade.castShadow = true;
    g.add(blade);
    // Central ridge + socket rings
    const ridge = new THREE.Mesh(new THREE.BoxGeometry(0.018, 0.012, 0.76), kit.darkSteel);
    ridge.position.set(0, 0.035, 2.5);
    g.add(ridge);
    for (let i = 0; i < 3; i++) {
      const band = new THREE.Mesh(new THREE.TorusGeometry(0.057, 0.012, 5, 10), bronze);
      band.position.z = 0.35 + i * 0.55;
      g.add(band);
    }
    // Counterweight / bronze butt-spike (sauroter)
    const butt = new THREE.Mesh(new THREE.ConeGeometry(0.06, 0.24, 8), bronze);
    butt.rotation.x = -Math.PI / 2;
    butt.position.z = -0.4;
    g.add(butt);
    // Two-handed grip markers
    [-0.05, 0.42].forEach((z) => {
      const wrap = new THREE.Mesh(new THREE.TorusGeometry(0.056, 0.018, 5, 10), kit.leather);
      wrap.position.z = z;
      g.add(wrap);
    });
  } else if (weaponId === 'enemy_trident') {
    // Retiarius still carries the three-pronged fishing spear.
    grip(2.35, 0.048, -0.25);
    const collar = new THREE.Mesh(new THREE.CylinderGeometry(0.075, 0.065, 0.14, 10), bronze);
    collar.rotation.x = Math.PI / 2;
    collar.position.z = 2.02;
    g.add(collar);
    const crossbar = new THREE.Mesh(new THREE.BoxGeometry(0.62, 0.075, 0.09), bronze);
    crossbar.position.z = 2.16;
    g.add(crossbar);
    [-0.25, 0, 0.25].forEach((px, idx) => {
      const prong = new THREE.Mesh(
        new THREE.CylinderGeometry(0.012, 0.05, idx === 1 ? 0.6 : 0.48, 7), steel
      );
      prong.rotation.x = Math.PI / 2;
      prong.position.set(px, 0, 2.16 + (idx === 1 ? 0.35 : 0.29));
      prong.castShadow = true;
      g.add(prong);
    });
    const butt = new THREE.Mesh(new THREE.ConeGeometry(0.05, 0.18, 7), bronze);
    butt.rotation.x = -Math.PI / 2;
    butt.position.z = -0.33;
    g.add(butt);
  } else if (weaponId === 'twin_blades') {
    [-0.15, 0.15].forEach((ox, i) => {
      const bladeGroup = new THREE.Group();
      bladeGroup.position.x = ox;
      g.add(bladeGroup);
      grip(0.28, 0.045, -0.05);
      const hilt = new THREE.Mesh(new THREE.BoxGeometry(0.2, 0.06, 0.08), kit.gold);
      hilt.position.set(ox, 0, 0.24);
      g.add(hilt);
      const sica = new THREE.Mesh(
        bladeGeometry(1.02, 0.085, 0.028, i === 0 ? -0.14 : 0.14),
        new THREE.MeshStandardMaterial({ color: 0xf6b8d2, metalness: 0.88, roughness: 0.2 })
      );
      sica.position.set(ox, 0, 0.28);
      sica.castShadow = true;
      g.add(sica);
    });
  } else if (weaponId === 'war_hammer' || weaponId === 'enemy_maul') {
    grip(1.6, 0.06, -0.25);
    const collar = new THREE.Mesh(new THREE.CylinderGeometry(0.085, 0.085, 0.1, 10), bronze);
    collar.rotation.x = Math.PI / 2;
    collar.position.z = 1.22;
    g.add(collar);
    const head = new THREE.Mesh(
      new THREE.CylinderGeometry(0.25, 0.25, 0.72, 10), kit.darkSteel
    );
    head.rotation.z = Math.PI / 2;
    head.position.z = 1.4;
    head.castShadow = true;
    g.add(head);
    [-1, 1].forEach((s) => {
      const face = new THREE.Mesh(new THREE.CylinderGeometry(0.27, 0.23, 0.1, 10), kit.gold);
      face.rotation.z = Math.PI / 2;
      face.position.set(s * 0.38, 0, 1.4);
      g.add(face);
      for (let i = 0; i < 6; i++) {
        const stud = new THREE.Mesh(new THREE.ConeGeometry(0.045, 0.09, 5), bronze);
        stud.rotation.z = s * Math.PI / 2;
        stud.position.set(s * 0.45, Math.cos((i / 6) * Math.PI * 2) * 0.16, 1.4 + Math.sin((i / 6) * Math.PI * 2) * 0.16);
        g.add(stud);
      }
    });
    rivet(0, 1.05);
    [-0.2, 0.2].forEach((oz) => {
      const band = new THREE.Mesh(new THREE.TorusGeometry(0.26, 0.02, 5, 12), bronze);
      band.position.z = 1.4 + oz;
      g.add(band);
    });
  } else if (weaponId === 'enemy_bow') {
    // Recurve bow: two curved limbs, grip, string and a nocked arrow.
    const bowMat = kit.wood;
    const limbMat = kit.bronze;
    [-1, 1].forEach((sy) => {
      const limb = new THREE.Mesh(
        new THREE.TorusGeometry(0.52, 0.035, 6, 18, Math.PI * 0.62), limbMat
      );
      limb.position.set(0, sy * 0.5 - 0.25, 0.1);
      limb.rotation.z = sy > 0 ? -Math.PI * 0.3 : Math.PI * 1.3;
      limb.rotation.y = Math.PI / 2;
      g.add(limb);
    });
    const grip = new THREE.Mesh(new THREE.CylinderGeometry(0.055, 0.055, 0.34, 8), bowMat);
    grip.position.set(0, -0.25, 0.1);
    g.add(grip);
    const string = new THREE.Mesh(new THREE.CylinderGeometry(0.008, 0.008, 1.1, 4), kit.leather);
    string.position.set(0, -0.25, -0.12);
    g.add(string);
    const arrow = new THREE.Mesh(new THREE.CylinderGeometry(0.015, 0.015, 1.1, 6), bowMat);
    arrow.rotation.x = Math.PI / 2;
    arrow.position.set(0, -0.25, 0.55);
    g.add(arrow);
    const tip = new THREE.Mesh(new THREE.ConeGeometry(0.035, 0.12, 6), steel);
    tip.rotation.x = Math.PI / 2;
    tip.position.set(0, -0.25, 1.15);
    g.add(tip);
  } else if (weaponId === 'great_falx') {
    grip(1.0, 0.055, -0.15);
    const collar = new THREE.Mesh(new THREE.CylinderGeometry(0.07, 0.07, 0.1, 10), bronze);
    collar.rotation.x = Math.PI / 2;
    collar.position.z = 0.82;
    g.add(collar);
    const blade = new THREE.Mesh(
      bladeGeometry(1.45, 0.13, 0.035, 0.32),
      new THREE.MeshStandardMaterial({ color: 0xfca5a5, metalness: 0.86, roughness: 0.22 })
    );
    blade.position.z = 0.87;
    blade.rotation.y = Math.PI; // curve hooks inward
    blade.castShadow = true;
    g.add(blade);
    // Two-handed lower grip
    const lower = new THREE.Mesh(new THREE.CylinderGeometry(0.065, 0.065, 0.28, 8), leather);
    lower.rotation.x = Math.PI / 2;
    lower.position.z = 0.18;
    g.add(lower);
    // Bright inner cutting edge following the sickle curve
    const falxEdge = new THREE.Mesh(
      new THREE.BoxGeometry(0.02, 0.012, 1.3),
      new THREE.MeshStandardMaterial({ color: 0xffe4e4, metalness: 0.95, roughness: 0.12 })
    );
    falxEdge.position.set(0.3, 0, 1.7);
    falxEdge.rotation.y = -0.3;
    g.add(falxEdge);
  }

  g.traverse((obj) => {
    const mesh = obj as THREE.Mesh;
    const mat = mesh.material as THREE.Material | THREE.Material[] | undefined;
    const list = Array.isArray(mat) ? mat : mat ? [mat] : [];
    for (const m of list) m.userData.weaponMat = true;
  });
  return g;
}


/**
 * Disposes geometries/materials of a detached object tree. Shared by the engine
 * when waves of fighters, projectiles and pickups are cleared between runs.
 */
export function disposeTree(root: THREE.Object3D): void {
  root.traverse((obj) => {
    const mesh = obj as THREE.Mesh;
    if (mesh.geometry) mesh.geometry.dispose();
    const mat = mesh.material as THREE.Material | THREE.Material[] | undefined;
    const list = Array.isArray(mat) ? mat : mat ? [mat] : [];
    for (const m of list) m.dispose();
  });
}

/** Dispose uniquely-owned mesh resources before removing a transient group snapshot. */
export function clearAndDisposeGroup(group: THREE.Group): void {
  for (const child of [...group.children]) {
    group.remove(child);
    disposeTree(child);
  }
}

type GripWeaponId = WeaponId | 'enemy_club' | 'enemy_trident' | 'enemy_maul' | 'enemy_bow';

/**
 * Places the weapon and its two grip anchors for a believable hold. One-handed
 * (shield) weapons sit in the right hand; two-handed & dual weapons are centred
 * and angled across the body so BOTH hands rest on the haft within arm's reach.
 */
export function configureWeaponGrip(vis: FighterVisual, weaponId: GripWeaponId): void {
  const p = vis.weaponPivot;
  const setGrips = (mainZ: number, offZ: number, mainX = 0, offX = 0) => {
    vis.gripMain.position.set(mainX, 0, mainZ);
    vis.gripOff.position.set(offX, 0, offZ);
  };
  switch (weaponId) {
    case 'trident':
    case 'enemy_trident':
      // Spear held across the body, blade forward-left; both hands on the haft.
      vis.twoHanded = true;
      p.position.set(0.12, 1.02, 0.24);
      vis.restWeaponRot.set(0.1, -0.82, 0);
      setGrips(0.05, 0.4);
      break;
    case 'war_hammer':
    case 'enemy_maul':
      vis.twoHanded = true;
      p.position.set(0.1, 1.04, 0.22);
      vis.restWeaponRot.set(0.08, -0.72, 0);
      setGrips(0.0, 0.36);
      break;
    case 'great_falx':
      vis.twoHanded = true;
      p.position.set(0.1, 1.04, 0.24);
      vis.restWeaponRot.set(0.1, -0.76, 0);
      setGrips(0.0, 0.34);
      break;
    case 'twin_blades':
      vis.twoHanded = true;
      p.position.set(0.0, 1.02, 0.26);
      vis.restWeaponRot.set(0.05, 0, 0);
      setGrips(0.06, 0.06, 0.15, -0.15);
      break;
    default:
      // gladius / enemy_club / enemy_bow — single-hand hold, shield arm free.
      vis.twoHanded = false;
      p.position.set(0.54, 1.05, 0.18);
      vis.restWeaponRot.set(0, 0, 0);
      setGrips(0.08, 0.42);
      break;
  }
  p.rotation.copy(vis.restWeaponRot);
}

/** The weapon an AI fighter wields: bosses their own, everyone else by archetype. */
export function enemyWeaponId(
  f: Pick<FighterState, 'archetype' | 'isBoss' | 'bossKind'>
): FighterVisual['currentWeaponId'] {
  if (f.isBoss && f.bossKind && BOSSES[f.bossKind]) return BOSSES[f.bossKind].weapon;
  if (f.archetype === 'sagittarius') return 'enemy_bow';
  if (f.archetype === 'retiarius') return 'enemy_trident';
  if (f.archetype === 'champion' || f.archetype === 'conscript_praetorian') return 'enemy_maul';
  if (f.archetype === 'conscript_champion') return 'gladius';
  return 'enemy_club';
}

export function createFighterRig(fighter: FighterState, weaponId: WeaponId): FighterVisual {
  const root = new THREE.Group();
  root.position.set(fighter.x, fighter.y, fighter.z);

  const bodyGroup = new THREE.Group();
  bodyGroup.scale.setScalar(fighter.scale);
  root.add(bodyGroup);

  const isPlayer = fighter.isPlayer;
  const isBoss = fighter.isBoss;
  const isConscript = fighter.faction === 'conscript';

  /* ---- soft contact shadow ---- */
  const shadow = new THREE.Mesh(
    new THREE.PlaneGeometry(fighter.radius * 3.1, fighter.radius * 3.1),
    new THREE.MeshBasicMaterial({
      map: getContactShadowTexture(),
      transparent: true,
      opacity: 0.85,
      depthWrite: false,
    })
  );
  shadow.rotation.x = -Math.PI / 2;
  shadow.position.y = 0.022;
  root.add(shadow);

  /* ---- status ring (player / enemy / conscript / green counter / grab hover) ---- */
  const ringColor = isPlayer ? 0x38bdf8 : isConscript ? 0xc084fc : 0xef4444;
  const statusRing = new THREE.Mesh(
    new THREE.RingGeometry(fighter.radius * 0.92, fighter.radius * 1.18, 32),
    new THREE.MeshBasicMaterial({
      color: ringColor,
      transparent: true,
      opacity: isPlayer ? 0.78 : 0.45,
      side: THREE.DoubleSide,
    })
  );
  statusRing.rotation.x = -Math.PI / 2;
  statusRing.position.y = 0.04;
  root.add(statusRing);

  /* ---- stun stars ---- */
  const stunGroup = new THREE.Group();
  stunGroup.position.set(0, 2.38 * fighter.scale, 0);
  for (let i = 0; i < 3; i++) {
    const a = (i / 3) * Math.PI * 2;
    const star = new THREE.Mesh(
      new THREE.OctahedronGeometry(0.14, 0),
      new THREE.MeshBasicMaterial({ color: 0xfacc15 })
    );
    star.position.set(Math.cos(a) * 0.52, 0, Math.sin(a) * 0.52);
    stunGroup.add(star);
  }
  stunGroup.visible = false;
  root.add(stunGroup);

  /* ---- materials: shared metal kit + role-specific tunic/plume ---- */
  const kit = makeMaterialKit(fighter.colorPrimary, fighter.colorPlume, isBoss);
  const armorMat = new THREE.MeshStandardMaterial({
    color: fighter.colorPrimary, roughness: 0.46, metalness: 0.4, roughnessMap: getMetalTexture(),
  });
  const skinMat = kit.skin;
  const plumeMat = new THREE.MeshStandardMaterial({ color: fighter.colorPlume, roughness: 0.76 });
  const leatherMat = kit.leather;
  const guardMat = kit.bronze;
  const trimMat = kit.gold;
  const mats: THREE.MeshStandardMaterial[] = [
    armorMat, trimMat, skinMat, kit.darkSteel, plumeMat, leatherMat, guardMat, kit.wood, ...kit.all,
  ];

  const hips = new THREE.Group();
  bodyGroup.add(hips);

  /* ---- muscle cuirass with pectoral plates and abdominal ridges ---- */
  const cuirassGroup = new THREE.Group();
  cuirassGroup.position.y = 0.66;
  hips.add(cuirassGroup);
  const torso = buildCuirass(cuirassGroup, kit, fighter.colorPrimary);

  // Lorica segmentata: overlapping iron hoops around the chest
  segmentedBand(cuirassGroup, {
    count: 10, radius: 0.41, y: 0.28, stripHeight: 0.16, stripWidth: 0.19,
    mat: kit.darkSteel, tilt: 0.05,
  });
  segmentedBand(cuirassGroup, {
    count: 10, radius: 0.4, y: 0.46, stripHeight: 0.16, stripWidth: 0.19,
    mat: kit.bronze, tilt: -0.04, phase: 0.14,
  });

  // Cingulum militare: studded belt with a hanging apron
  const belt = new THREE.Mesh(new THREE.TorusGeometry(0.37, 0.045, 8, 20), trimMat);
  belt.rotation.x = Math.PI / 2;
  belt.position.y = 0.63;
  hips.add(belt);
  for (let i = 0; i < 8; i++) {
    const a = (i / 8) * Math.PI * 2;
    const stud = new THREE.Mesh(new THREE.SphereGeometry(0.028, 6, 5), kit.gold);
    stud.position.set(Math.cos(a) * 0.38, 0.63, Math.sin(a) * 0.38);
    hips.add(stud);
  }
  const buckle = new THREE.Mesh(
    scutumGeometry(0.16, 0.15, 0.035), kit.gold
  );
  buckle.position.set(0, 0.63, 0.39);
  hips.add(buckle);

  /* ---- pteruges: leather skirt strips, individually animated ---- */
  const pteruges = segmentedBand(hips, {
    count: 11, radius: 0.34, y: 0.44, stripHeight: 0.36, stripWidth: 0.14,
    mat: leatherMat, tilt: 0.08,
  });
  // Bronze tips on every strip
  pteruges.forEach((strip) => {
    const tip = new THREE.Mesh(new THREE.BoxGeometry(0.14, 0.045, 0.055), trimMat);
    tip.position.y = -0.17;
    strip.add(tip);
  });

  /* ---- legs: tapered limbs, greaves, laced sandals ---- */
  const legs: { thigh: THREE.Group; shin: THREE.Group }[] = [];
  ([-1, 1] as const).forEach((side) => {
    const leg = buildLeg(skinMat, guardMat, kit.leather, side);
    buildSandal(leg.shin, kit);
    // Ocrea plates stacked over the shin
    for (let i = 0; i < 3; i++) {
      const plate = new THREE.Mesh(
        new THREE.CylinderGeometry(0.14 - i * 0.008, 0.135, 0.09, 10, 1, true, -Math.PI * 0.4, Math.PI * 1.5),
        kit.bronze
      );
      plate.position.y = -0.06 - i * 0.1;
      leg.shin.add(plate);
    }
    bodyGroup.add(leg.thigh);
    legs.push(leg);
  });

  /* ---- arms: manica hoops + riveted pauldrons ---- */
  const left = buildArm(skinMat, armorMat, guardMat, -1);
  const right = buildArm(skinMat, armorMat, guardMat, 1);
  for (const built of [left, right]) {
    for (let i = 0; i < 3; i++) {
      const hoop = new THREE.Mesh(new THREE.TorusGeometry(0.13, 0.018, 5, 12), kit.bronze);
      hoop.rotation.x = Math.PI / 2;
      hoop.position.y = -0.08 - i * 0.09;
      built.arm.add(hoop);
    }
    // Shoulder rivets
    for (let i = 0; i < 4; i++) {
      const r = new THREE.Mesh(new THREE.SphereGeometry(0.022, 6, 5), kit.gold);
      const a = (i / 4) * Math.PI * 2;
      r.position.set(Math.cos(a) * 0.14, Math.sin(a) * 0.1, 0.1);
      built.arm.add(r);
    }
  }
  hips.add(left.arm, right.arm);

  /* ---- head: detailed galea helmet with crest, nasal, cheek guards ---- */
  const headGroup = new THREE.Group();
  headGroup.position.y = 1.5;
  hips.add(headGroup);
  const neck = new THREE.Mesh(
    lathe([[0.12, 0], [0.15, 0.06], [0.13, 0.14]], 10), skinMat
  );
  neck.position.y = -0.08;
  headGroup.add(neck);
  const helmetGroup = buildHelmet(
    headGroup, kit, fighter.colorPlume,
    isPlayer ? 'player' : isBoss ? 'boss' : isConscript ? 'conscript' : 'enemy'
  );
  helmetGroup.position.y = 0.15;
  if (isBoss) buildBossAdornment(headGroup, hips, fighter.bossKind ?? 'warlord', kit, mats);
  const plume = helmetGroup.children.find(
    (c) => c instanceof THREE.Group
  ) as unknown as THREE.Mesh ?? null;

  /* ---- cape for heroes, bosses, champions and conscripts ---- */
  let cape: THREE.Group | null = null;
  let capeSegs: THREE.Group[] = [];
  const wantsCape = isPlayer || isBoss || isConscript || fighter.archetype === 'champion';
  if (wantsCape) {
    const built = buildCape(
      isBoss ? 0x7f1d1d : isPlayer ? 0x991b1b : isConscript ? 0x4c1d95 : 0x3f3f46,
      isBoss || isPlayer ? 0xf59e0b : 0x78716c
    );
    cape = built.cape;
    capeSegs = built.segs;
    mats.push(built.mat);
    // Clasp pins at the shoulders
    [-1, 1].forEach((s) => {
      const pin = new THREE.Mesh(new THREE.SphereGeometry(0.055, 8, 6), trimMat);
      pin.position.set(s * 0.34, 1.36, -0.2);
      hips.add(pin);
    });
    hips.add(cape);
  }

  /* ---- weapon pivot + swing trail ---- */
  const weaponPivot = new THREE.Group();
  weaponPivot.position.set(0.54, 1.05, 0.18);
  const initialWepId: FighterVisual['currentWeaponId'] = isPlayer ? weaponId : enemyWeaponId(fighter);
  const weaponMesh = createWeaponMesh(initialWepId);
  weaponPivot.add(weaponMesh);
  hips.add(weaponPivot);

  // Grip anchors: invisible points on the haft the hands are IK-solved onto.
  const gripMain = new THREE.Object3D();
  gripMain.position.set(0, 0, 0.08);
  const gripOff = new THREE.Object3D();
  gripOff.position.set(0, 0, 0.42);
  weaponPivot.add(gripMain, gripOff);
  const restWeaponRot = new THREE.Euler(0, 0, 0);
  // Enemy mauls / tridents are two-handed too; the bow is held across the body.
  const twoHanded =
    initialWepId === 'trident' ||
    initialWepId === 'twin_blades' ||
    initialWepId === 'war_hammer' ||
    initialWepId === 'great_falx' ||
    initialWepId === 'enemy_maul' ||
    initialWepId === 'enemy_trident';

  const trailMat = new THREE.MeshBasicMaterial({
    color: isPlayer ? 0xffe6a8 : isBoss ? 0xfacc15 : 0xff9d7a,
    transparent: true,
    opacity: 0,
    blending: THREE.AdditiveBlending,
    depthWrite: false,
    side: THREE.DoubleSide,
  });
  const trail = new THREE.Mesh(new THREE.PlaneGeometry(0.5, 2.3), trailMat);
  trail.rotation.y = Math.PI / 2;
  trail.position.set(0, 0.25, 1.05);
  trail.visible = false;
  weaponPivot.add(trail);

  /* ---- left-arm scutum: curved bevelled face, boss, wings, rivets ---- */
  const shieldGroup = new THREE.Group();
  shieldGroup.position.set(-0.56, 1.0, 0.28);
  if (isPlayer || fighter.shielded) {
    const scutum = buildScutum(shieldGroup, kit, isPlayer ? 0x991b1b : 0x475569);
    scutum.rotation.y = Math.PI / 2;
    scutum.scale.setScalar(0.92);
  }
  hips.add(shieldGroup);

  /* ---- overhead mini HP bar ---- */
  const hpBarBg = new THREE.Mesh(
    new THREE.PlaneGeometry(1.25, 0.14),
    new THREE.MeshBasicMaterial({ color: 0x1c1917, side: THREE.DoubleSide, transparent: true, opacity: 0.85 })
  );
  hpBarBg.position.set(0, 2.38 * fighter.scale, 0);
  hpBarBg.rotation.x = -Math.PI / 3;
  hpBarBg.visible = !isPlayer;
  root.add(hpBarBg);

  const hpBarFill = new THREE.Mesh(
    new THREE.PlaneGeometry(1.18, 0.09),
    new THREE.MeshBasicMaterial({
      color: isConscript ? 0xc084fc : isBoss ? 0xfacc15 : 0xef4444,
      side: THREE.DoubleSide,
    })
  );
  hpBarFill.position.set(0, 2.39 * fighter.scale, 0.01);
  hpBarFill.rotation.x = -Math.PI / 3;
  hpBarFill.visible = !isPlayer;
  root.add(hpBarFill);

  const visual: FighterVisual = {
    root,
    bodyGroup,
    hips,
    torso,
    legs,
    leftArm: left.arm,
    leftForearm: left.forearm,
    rightArm: right.arm,
    rightForearm: right.forearm,
    weaponPivot,
    weaponMesh,
    twoHanded,
    gripMain,
    gripOff,
    restWeaponRot,
    trail,
    shieldGroup,
    cape,
    capeSegs,
    plume,
    pteruges,
    statusRing,
    aura: null,
    hpArc: null,
    stunGroup,
    hpBarBg,
    hpBarFill,
    mats,
    headGroup,
    phase: Math.random() * Math.PI * 2,
    recoil: 0,
    lean: 0,
    windupBlend: 0,
    hurtBlend: 0,
    currentWeaponId: initialWepId,
  };
  configureWeaponGrip(visual, initialWepId);
  return visual;
}
