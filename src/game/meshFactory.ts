import * as THREE from 'three';
import { pickSpectatorRole, SPECTATOR_ROLES } from './catalog';
import { getContactShadowTexture } from './fx';
import {
  bladeGeometry,
  buildCuirass,
  buildHelmet,
  buildSandal,
  buildScutum,
  getMetalTexture,
  lathe,
  makeMaterialKit,
  scutumGeometry,
  segmentedBand,
} from './modelDetail';
import { ARENA_RADIUS } from './physics';
import {
  FLOOR_TRIM_Y,
  FLOOR_Y,
  HAZARD_Y,
  MARK_Y,
  MARKER_Y,
  SHADOW_Y,
  TELEGRAPH_Y,
  boostTextureAnisotropy,
  glowGroundMaterial,
  layFlat,
  paintedGroundMaterial,
} from './renderLayers';
import { sandNormalTexture, stoneNormalTexture } from './proceduralTextures';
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
  telegraphWedge: THREE.Mesh;
  greenBeacon: THREE.Mesh;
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

/** Build one articulated arm: sculpted deltoid pauldron -> muscular upper arm -> elbow -> forearm bracer -> armored gauntlet. */
function buildArm(
  skin: THREE.MeshStandardMaterial,
  armor: THREE.MeshStandardMaterial,
  guard: THREE.MeshStandardMaterial,
  side: 1 | -1
): { arm: THREE.Group; forearm: THREE.Group; mats: THREE.MeshStandardMaterial[] } {
  const arm = new THREE.Group();

  // Sculpted deltoid + bicep taper
  const upper = new THREE.Mesh(
    lathe(
      [
        [0.095, -0.36],
        [0.115, -0.24],
        [0.132, -0.11],
        [0.125, 0.0],
      ],
      10
    ),
    skin
  );
  upper.castShadow = true;
  arm.add(upper);

  // Manica (overlapping segmented arm guard plates)
  for (let i = 0; i < 4; i++) {
    const seg = new THREE.Mesh(
      new THREE.CylinderGeometry(0.138 - i * 0.005, 0.144 - i * 0.005, 0.068, 10),
      guard
    );
    seg.position.y = -0.09 - i * 0.065;
    seg.castShadow = true;
    arm.add(seg);
  }

  // Layered Pauldron (Galerus shoulder armor)
  const pad = new THREE.Mesh(
    new THREE.SphereGeometry(0.19, 12, 10, 0, Math.PI * 2, 0, Math.PI * 0.62),
    armor
  );
  pad.scale.set(1.05, 0.85, 1.05);
  pad.position.set(side * 0.02, 0.02, 0);
  pad.rotation.z = -side * 0.25;
  pad.castShadow = true;
  arm.add(pad);

  const padTrim = new THREE.Mesh(new THREE.TorusGeometry(0.185, 0.02, 6, 14), guard);
  padTrim.rotation.x = Math.PI / 2;
  padTrim.rotation.y = side * 0.25;
  padTrim.position.set(side * 0.02, -0.02, 0);
  arm.add(padTrim);

  // Elbow cop
  const elbow = new THREE.Mesh(new THREE.SphereGeometry(0.105, 8, 6), guard);
  elbow.position.y = -0.36;
  arm.add(elbow);

  const forearm = new THREE.Group();
  forearm.position.y = -0.36;
  const lower = new THREE.Mesh(
    lathe(
      [
        [0.082, -0.33],
        [0.092, -0.2],
        [0.108, -0.06],
        [0.098, 0.0],
      ],
      10
    ),
    skin
  );
  lower.castShadow = true;
  forearm.add(lower);

  // Forearm vambrace with leather straps
  const bracer = new THREE.Mesh(new THREE.CylinderGeometry(0.118, 0.104, 0.21, 10), guard);
  bracer.position.y = -0.17;
  bracer.castShadow = true;
  forearm.add(bracer);

  [-0.11, -0.23].forEach((sy) => {
    const strap = new THREE.Mesh(new THREE.TorusGeometry(0.114, 0.014, 5, 12), std(0x4a2c16));
    strap.rotation.x = Math.PI / 2;
    strap.position.y = sy;
    forearm.add(strap);
  });

  // Gauntlet fist
  const hand = new THREE.Mesh(new THREE.SphereGeometry(0.102, 10, 8), guard);
  hand.scale.set(1.0, 1.1, 0.92);
  hand.position.y = -0.35;
  forearm.add(hand);
  arm.add(forearm);

  arm.position.set(side * 0.45, 1.29, 0);
  arm.rotation.z = side * 0.34;
  return { arm, forearm, mats: [skin, armor, guard] };
}

/** Build one articulated leg: muscular thigh -> knee guard -> shin with ocrea greave -> sandal. */
function buildLeg(
  skin: THREE.MeshStandardMaterial,
  greave: THREE.MeshStandardMaterial,
  sandal: THREE.MeshStandardMaterial,
  side: 1 | -1
): { thigh: THREE.Group; shin: THREE.Group } {
  const thigh = new THREE.Group();
  thigh.position.set(side * 0.19, 0.74, 0);
  const upper = new THREE.Mesh(
    lathe(
      [
        [0.115, -0.34],
        [0.138, -0.2],
        [0.155, -0.06],
        [0.145, 0.0],
      ],
      10
    ),
    skin
  );
  upper.castShadow = true;
  thigh.add(upper);

  // Quilted thigh padding band
  const thighBand = new THREE.Mesh(new THREE.TorusGeometry(0.132, 0.018, 5, 12), sandal);
  thighBand.rotation.x = Math.PI / 2;
  thighBand.position.y = -0.24;
  thigh.add(thighBand);

  const shin = new THREE.Group();
  shin.position.y = -0.34;

  // Knee poleyn
  const knee = new THREE.Mesh(new THREE.SphereGeometry(0.125, 10, 8), greave);
  knee.scale.set(1.0, 0.95, 1.15);
  knee.position.set(0, -0.01, 0.03);
  shin.add(knee);

  const lower = new THREE.Mesh(
    lathe(
      [
        [0.095, -0.34],
        [0.105, -0.22],
        [0.132, -0.1],
        [0.118, 0.0],
      ],
      10
    ),
    skin
  );
  lower.castShadow = true;
  shin.add(lower);

  // Bronze Ocrea (shin greave)
  const greaveMesh = new THREE.Mesh(
    new THREE.CylinderGeometry(0.142, 0.112, 0.31, 10, 1, true, -Math.PI * 0.45, Math.PI * 0.9),
    greave
  );
  greaveMesh.position.set(0, -0.17, 0.015);
  shin.add(greaveMesh);

  const foot = new THREE.Mesh(new THREE.BoxGeometry(0.17, 0.09, 0.3), sandal);
  foot.position.set(0, -0.37, 0.05);
  foot.castShadow = true;
  shin.add(foot);
  thigh.add(shin);
  return { thigh, shin };
}

/** Segmented cape with three nested groups so it can ripple segment by segment. */
function buildCape(
  color: number,
  trim: number
): { cape: THREE.Group; segs: THREE.Group[]; mat: THREE.MeshStandardMaterial } {
  const cape = new THREE.Group();
  cape.position.set(0, 1.37, -0.26);
  const segs: THREE.Group[] = [];
  let parent: THREE.Group = cape;
  const capeMat = std(color, { roughness: 0.9, side: THREE.DoubleSide });
  const trimMat = std(trim, { roughness: 0.42, metalness: 0.55, side: THREE.DoubleSide });
  for (let i = 0; i < 3; i++) {
    const seg = new THREE.Group();
    seg.position.y = i === 0 ? 0 : -0.42;
    const panel = new THREE.Mesh(new THREE.PlaneGeometry(0.96 - i * 0.1, 0.44, 1, 1), capeMat);
    panel.position.set(0, -0.22, -0.02);
    panel.castShadow = true;
    seg.add(panel);
    const hem = new THREE.Mesh(new THREE.PlaneGeometry(0.96 - i * 0.1, 0.065), trimMat);
    hem.position.set(0, -0.44, -0.02);
    seg.add(hem);
    parent.add(seg);
    segs.push(seg);
    parent = seg;
  }
  return { cape, segs, mat: capeMat };
}

/**
 * Signature headgear per unique boss so every warlord reads instantly.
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
    const turban = add(
      new THREE.Mesh(new THREE.SphereGeometry(0.32, 12, 8, 0, Math.PI * 2, 0, Math.PI * 0.55), turbanMat)
    );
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

  // Round 37: the Colosseum floor is warm ochre-beige (#c49555) in the middle
  // and noticeably darker/greyer on the outer kerb, so the playfield reads as a
  // lit stage rather than one flat sheet of colour.
  const grad = ctx.createRadialGradient(size / 2, size / 2, 20, size / 2, size / 2, size / 2);
  grad.addColorStop(0, '#d3b183');
  grad.addColorStop(0.58, '#c49555');
  grad.addColorStop(0.86, '#b0833f');
  grad.addColorStop(1, '#8c6631');
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, size, size);

  for (let i = 0; i < 9000; i++) {
    const x = Math.random() * size;
    const y = Math.random() * size;
    const shade = Math.random() > 0.5 ? 'rgba(255,244,214,0.18)' : 'rgba(96,64,30,0.16)';
    ctx.fillStyle = shade;
    ctx.fillRect(x, y, 2, 2);
  }

  ctx.strokeStyle = 'rgba(140, 98, 48, 0.30)';
  ctx.lineWidth = 3;
  [80, 145, 205].forEach((r) => {
    ctx.beginPath();
    ctx.arc(size / 2, size / 2, r, 0, Math.PI * 2);
    ctx.stroke();
  });

  ctx.strokeStyle = 'rgba(143, 98, 50, 0.34)';
  ctx.lineWidth = 2;
  for (let a = 0; a < 8; a++) {
    const ang = (a / 8) * Math.PI * 2;
    ctx.beginPath();
    ctx.moveTo(size / 2 + Math.cos(ang) * 18, size / 2 + Math.sin(ang) * 18);
    ctx.lineTo(size / 2 + Math.cos(ang) * 65, size / 2 + Math.sin(ang) * 65);
    ctx.stroke();
  }

  ctx.save();
  ctx.translate(size / 2, size / 2);
  ctx.strokeStyle = 'rgba(143, 98, 50, 0.66)';
  ctx.lineWidth = 5;
  ctx.beginPath();
  ctx.arc(0, 0, 52, 0, Math.PI * 2);
  ctx.stroke();
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.arc(0, 0, 44, 0, Math.PI * 2);
  ctx.stroke();
  ctx.fillStyle = 'rgba(143, 98, 50, 0.72)';
  ctx.font = 'bold 30px Georgia, serif';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText('S·P·Q·R', 0, 0);
  ctx.strokeStyle = 'rgba(112, 76, 38, 0.5)';
  ctx.lineWidth = 3;
  [-1, 1].forEach((side) => {
    ctx.beginPath();
    ctx.arc(
      side * 46,
      0,
      26,
      side > 0 ? Math.PI * 0.6 : Math.PI * 1.4,
      side > 0 ? Math.PI * 1.4 : Math.PI * 0.4,
      side < 0
    );
    ctx.stroke();
  });
  ctx.restore();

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
  // Mipmaps + anisotropy: without them the painted SPQR rings shimmer while the
  // camera follows the gladiator across the sand.
  return boostTextureAnisotropy(tex) as THREE.CanvasTexture;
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

  const sandGeo = new THREE.CircleGeometry(ARENA_RADIUS + 0.5, 64);
  sandGeo.rotateX(-Math.PI / 2);
  const sandMat = new THREE.MeshStandardMaterial({
    map: makeSandTexture(),
    // Procedural grain normal map: the sand catches the low sun with real
    // relief instead of the uniform plastic sheen of a flat-coloured disc.
    normalMap: sandNormalTexture(16),
    normalScale: new THREE.Vector2(0.45, 0.45),
    roughness: 0.94,
    metalness: 0.02,
  });
  const sandMesh = new THREE.Mesh(sandGeo, sandMat);
  sandMesh.position.y = FLOOR_Y;
  sandMesh.receiveShadow = true;
  envGroup.add(sandMesh);

  // Stone kerb just above the sand — a flat overlay, so it must not write depth
  // and must sit on its own rung of the layer ladder (was 0.02 = decal band).
  const rimGeo = new THREE.RingGeometry(ARENA_RADIUS - 0.35, ARENA_RADIUS + 0.3, 64);
  rimGeo.rotateX(-Math.PI / 2);
  const rimMat = new THREE.MeshStandardMaterial({
    color: 0x7f6f59,
    roughness: 0.92,
    normalMap: stoneNormalTexture(8),
    normalScale: new THREE.Vector2(0.6, 0.6),
  });
  const rimMesh = new THREE.Mesh(rimGeo, rimMat);
  rimMesh.position.y = FLOOR_TRIM_Y;
  rimMesh.renderOrder = 10;
  rimMesh.receiveShadow = true;
  envGroup.add(rimMesh);

  // Travertine: light limestone (#d8cbb8 on the lit faces) that darkens towards
  // the sand, where dust and blood collect — the arena edge no longer melts
  // into the bleachers.
  const stoneTex = stoneNormalTexture(3);
  const stoneLight = new THREE.MeshStandardMaterial({
    color: 0xd8cbb8,
    roughness: 0.88,
    normalMap: stoneTex,
    normalScale: new THREE.Vector2(0.5, 0.5),
  });
  const stoneMid = new THREE.MeshStandardMaterial({
    color: 0xb9a996,
    roughness: 0.9,
    normalMap: stoneTex,
    normalScale: new THREE.Vector2(0.6, 0.6),
  });
  const stoneDark = new THREE.MeshStandardMaterial({
    color: 0x8a7a66,
    roughness: 0.94,
    normalMap: stoneTex,
    normalScale: new THREE.Vector2(0.7, 0.7),
  });
  const imperialPurple = new THREE.MeshStandardMaterial({ color: 0x6b21a8, roughness: 0.65 });
  const goldMat = new THREE.MeshStandardMaterial({ color: 0xf59e0b, roughness: 0.3, metalness: 0.7 });

  const podiumSegs = 40;
  for (let i = 0; i < podiumSegs; i++) {
    const angle = (i / podiumSegs) * Math.PI * 2;
    const isGate = i % 10 === 0;
    const r = ARENA_RADIUS + 0.9;
    const x = Math.cos(angle) * r;
    const z = Math.sin(angle) * r;

    // Round 37: every 40th block is a gate, and its top face used to land on
    // exactly the same 3.2 m plane as the neighbouring coping — a guaranteed
    // z-fight ring around the arena. Drop the blocks 3 cm into the sand and
    // stagger the gates by 4 mm; invisible to the eye, fatal to the flicker.
    const sink = 0.03;
    // Neighbouring blocks overlap by ~27 cm so no gap shows — which also puts
    // their top faces on one plane. 2 mm of alternation kills the fight.
    const gateJitter = (isGate ? 0.004 : 0) + (i % 2) * 0.002;
    const block = new THREE.Mesh(
      new THREE.BoxGeometry(isGate ? 2.2 : 3.55, isGate ? 1.0 : 3.3, 1.8),
      isGate ? stoneDark : stoneMid
    );
    block.position.set(x, (isGate ? 3.2 : 1.65) - sink + gateJitter, z);
    block.rotation.y = -angle + Math.PI / 2;
    block.castShadow = true;
    block.receiveShadow = true;
    envGroup.add(block);

    const coping = new THREE.Mesh(new THREE.BoxGeometry(3.65, 0.35, 2.2), stoneLight);
    coping.position.set(x, 3.4 - sink + gateJitter, z);
    coping.rotation.y = -angle + Math.PI / 2;
    coping.receiveShadow = true;
    envGroup.add(coping);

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

  // Contact grime: a dark, soft band where the podium meets the sand. It is the
  // cheapest possible ambient-occlusion and it is what makes the pale travertine
  // separate from the ochre floor instead of melting into one beige mass.
  {
    const grime = new THREE.Mesh(
      new THREE.CylinderGeometry(ARENA_RADIUS + 0.03, ARENA_RADIUS + 0.03, 1.05, 64, 1, true),
      new THREE.MeshStandardMaterial({
        color: 0x4a3a28,
        roughness: 1,
        metalness: 0,
        transparent: true,
        opacity: 0.55,
        side: THREE.DoubleSide,
        depthWrite: false,
      })
    );
    grime.position.y = 0.5;
    envGroup.add(grime);
  }

  const tiers = [
    { innerR: 20.9, outerR: 24.1, y: 3.3, height: 1.4, mat: stoneMid },
    { innerR: 23.9, outerR: 27.2, y: 4.6, height: 1.6, mat: stoneLight },
    { innerR: 27.0, outerR: 30.6, y: 6.1, height: 1.8, mat: stoneMid },
  ];

  tiers.forEach((tier, tierIndex) => {
    const segs = 48;
    for (let i = 0; i < segs; i++) {
      const a = (i / segs) * Math.PI * 2;
      const midR = (tier.innerR + tier.outerR) / 2;
      const depth = tier.outerR - tier.innerR;
      // Segments overlap by 25 cm so no gap shows between them — which used to
      // put two identical top faces on the same plane on every seam. A 3 mm
      // stagger per segment removes the coplanarity without being visible.
      const width = (2 * Math.PI * midR) / segs + 0.25;
      const step = new THREE.Mesh(new THREE.BoxGeometry(width, tier.height, depth), tier.mat);
      const stagger = (i % 2) * 0.0015 + tierIndex * 0.004;
      step.position.set(Math.cos(a) * midR, tier.y + tier.height / 2 - 1.2 + stagger, Math.sin(a) * midR);
      step.rotation.y = -a + Math.PI / 2;
      step.receiveShadow = true;
      envGroup.add(step);
    }
    // Dust/grime skirt at the foot of the tier: a cheap contact-occlusion band
    // that separates the bleachers from the sand.
    const skirtMat = paintedGroundMaterial(
      { color: 0x6b5a45, opacity: 0.55, roughness: 1 },
      'mark'
    );
    const skirt = new THREE.Mesh(new THREE.RingGeometry(tier.innerR - 0.05, tier.innerR + 0.45, 64), skirtMat);
    layFlat(skirt, MARK_Y + 0.0006 * (tierIndex + 1), 'mark');
    envGroup.add(skirt);
  });

  const colonnadeCount = 28;
  for (let i = 0; i < colonnadeCount; i++) {
    const a = (i / colonnadeCount) * Math.PI * 2;
    const r = 30.8;
    const col = new THREE.Mesh(new THREE.CylinderGeometry(0.55, 0.65, 5.6, 10), stoneLight);
    col.position.set(Math.cos(a) * r, 8.86, Math.sin(a) * r);
    col.castShadow = true;
    envGroup.add(col);

    const lintel = new THREE.Mesh(new THREE.BoxGeometry(7.4, 1.3, 1.8), stoneLight);
    lintel.position.set(Math.cos(a) * r, 11.9, Math.sin(a) * r);
    lintel.rotation.y = -a + Math.PI / 2;
    envGroup.add(lintel);
  }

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

    const hazardRing = new THREE.Mesh(
      new THREE.RingGeometry(1.25, 1.48, 24),
      glowGroundMaterial({ color: 0xf97316, opacity: 0.38 }, 'hazard')
    );
    layFlat(hazardRing, HAZARD_Y, 'hazard');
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

  // Seat rows must rest ON the step tops (3.5 m and 5.0 m in the Colosseum).
  // The second row used to sit at 4.95 — five centimetres inside the stone.
  const tierConfigs = opts.tiers ?? [
    { tierIndex: 0, radius: 22.3, y: 3.55, count: 68 },
    { tierIndex: 1, radius: 25.4, y: 5.05, count: 64 },
  ];

  let idx = 0;
  for (const cfg of tierConfigs) {
    for (let i = 0; i < cfg.count; i++) {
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
        color: accentColor,
        roughness: 0.46,
        metalness: role === 'praetorian' || role === 'champion' ? 0.62 : 0.12,
      });
      const skinTones = [0xe8b48c, 0xd9a06f, 0xb97f52, 0x8a5a34];
      const skinMat = new THREE.MeshStandardMaterial({
        color: skinTones[idx % skinTones.length],
        roughness: 0.75,
      });
      g.scale.y *= 0.92 + (((idx * 37) % 10) / 10) * 0.16;

      const body = new THREE.Mesh(
        lathe(
          [
            [0.16, 0],
            [0.33, 0.04],
            [0.35, 0.3],
            [0.3, 0.62],
            [0.26, 0.86],
            [0.16, 0.92],
          ],
          10
        ),
        tunicMat
      );
      body.position.y = 0.02;
      body.castShadow = true;
      g.add(body);

      [-1, 1].forEach((sx) => {
        const fold = new THREE.Mesh(new THREE.BoxGeometry(0.055, 0.72, 0.03), accentMat);
        fold.position.set(sx * 0.14, 0.5, 0.3);
        fold.rotation.z = sx * 0.06;
        g.add(fold);
      });
      if (role === 'senator') {
        const sash = new THREE.Mesh(new THREE.TorusGeometry(0.3, 0.045, 6, 14, Math.PI * 1.2), accentMat);
        sash.rotation.x = Math.PI / 2.4;
        sash.rotation.z = 0.5;
        sash.position.y = 0.58;
        g.add(sash);
      }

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

/**
 * Upgraded weapon library: fuller-grooved blades, multi-part guards,
 * sculpted pommels, winged spear sockets, barbed tridents, and studded mauls.
 */
export function createWeaponMesh(
  weaponId: WeaponId | 'enemy_club' | 'enemy_trident' | 'enemy_maul' | 'enemy_bow'
): THREE.Group {
  const g = new THREE.Group();
  const kit = makeMaterialKit(0x991b1b, 0xfacc15);
  const steel = kit.steel;
  const bronze = kit.bronze;
  const wood = kit.wood;
  const leather = kit.leather;

  const honedEdgeMat = new THREE.MeshStandardMaterial({
    color: 0xffffff,
    metalness: 0.96,
    roughness: 0.1,
  });

  /** Adds a ribbed leather grip, bronze ferrules, and a multi-stage pommel. */
  const grip = (length: number, radius = 0.055, zStart = 0, target: THREE.Object3D = g) => {
    const core = new THREE.Mesh(new THREE.CylinderGeometry(radius, radius * 0.92, length, 12), wood);
    core.rotation.x = Math.PI / 2;
    core.position.z = zStart + length / 2;
    core.castShadow = true;
    target.add(core);

    const wraps = Math.max(4, Math.round(length * 14));
    for (let i = 0; i < wraps; i++) {
      const wrap = new THREE.Mesh(new THREE.TorusGeometry(radius * 1.07, 0.011, 5, 12), leather);
      wrap.position.z = zStart + 0.05 + (i * (length - 0.1)) / Math.max(1, wraps - 1);
      target.add(wrap);
    }

    // Top & bottom metal ferrules
    [zStart + 0.015, zStart + length - 0.015].forEach((fz) => {
      const ferrule = new THREE.Mesh(new THREE.CylinderGeometry(radius * 1.15, radius * 1.15, 0.032, 12), bronze);
      ferrule.rotation.x = Math.PI / 2;
      ferrule.position.z = fz;
      target.add(ferrule);
    });

    const pommel = new THREE.Mesh(
      lathe(
        [
          [0.015, 0],
          [radius * 1.45, 0.025],
          [radius * 1.6, 0.065],
          [radius * 0.85, 0.11],
          [0.01, 0.13],
        ],
        12
      ),
      kit.gold
    );
    pommel.rotation.x = Math.PI / 2;
    pommel.position.z = zStart - 0.055;
    target.add(pommel);
  };

  if (weaponId === 'gladius') {
    grip(0.36, 0.054, -0.02);
    // Boat-shaped Roman handguard (capulus) with inset gold plate
    const guard = new THREE.Mesh(new THREE.BoxGeometry(0.36, 0.082, 0.115), bronze);
    guard.position.z = 0.335;
    g.add(guard);

    const guardInlay = new THREE.Mesh(new THREE.BoxGeometry(0.24, 0.088, 0.065), kit.gold);
    guardInlay.position.z = 0.335;
    g.add(guardInlay);

    [-0.15, 0.15].forEach((x) => {
      const finial = new THREE.Mesh(new THREE.SphereGeometry(0.042, 8, 6), kit.gold);
      finial.position.set(x, 0, 0.335);
      g.add(finial);
    });

    const blade = new THREE.Mesh(bladeGeometry(1.34, 0.112, 0.034), steel);
    blade.position.z = 0.39;
    blade.castShadow = true;
    g.add(blade);

    // Double blood-fullers + mirror-honed edges
    [-0.022, 0.022].forEach((fx) => {
      const fuller = new THREE.Mesh(new THREE.BoxGeometry(0.011, 0.008, 0.92), kit.darkSteel);
      fuller.position.set(fx, 0.033, 0.92);
      g.add(fuller);
    });
    [-1, 1].forEach((sx) => {
      const edge = new THREE.Mesh(new THREE.BoxGeometry(0.015, 0.008, 1.14), honedEdgeMat);
      edge.position.set(sx * 0.09, 0, 0.96);
      g.add(edge);
    });
  } else if (weaponId === 'enemy_club') {
    // Iron-banded spiked gladiatorial cudgel / Spatha-mace
    grip(0.42, 0.055, -0.02);
    const shaft = new THREE.Mesh(new THREE.CylinderGeometry(0.11, 0.068, 0.92, 10), wood);
    shaft.rotation.x = Math.PI / 2;
    shaft.position.z = 0.82;
    shaft.castShadow = true;
    g.add(shaft);

    for (let i = 0; i < 3; i++) {
      const bandZ = 0.58 + i * 0.28;
      const r = 0.082 + i * 0.014;
      const band = new THREE.Mesh(new THREE.CylinderGeometry(r, r, 0.065, 10), kit.darkSteel);
      band.rotation.x = Math.PI / 2;
      band.position.z = bandZ;
      g.add(band);

      for (let s = 0; s < 4; s++) {
        const a = (s / 4) * Math.PI * 2 + i * 0.4;
        const spike = new THREE.Mesh(new THREE.ConeGeometry(0.028, 0.085, 5), steel);
        spike.position.set(Math.cos(a) * (r + 0.03), Math.sin(a) * (r + 0.03), bandZ);
        spike.rotation.z = -Math.cos(a) * (Math.PI / 2);
        spike.rotation.x = Math.sin(a) * (Math.PI / 2);
        g.add(spike);
      }
    }
    const crown = new THREE.Mesh(new THREE.ConeGeometry(0.11, 0.16, 10), kit.darkSteel);
    crown.rotation.x = Math.PI / 2;
    crown.position.z = 1.35;
    g.add(crown);
  } else if (weaponId === 'trident') {
    // Winged Roman Hasta Spear: tapered ash shaft, bronze socket, winged lugs, leaf blade & sauroter spike
    grip(2.48, 0.048, -0.32);
    const collar = new THREE.Mesh(new THREE.CylinderGeometry(0.078, 0.062, 0.2, 12), bronze);
    collar.rotation.x = Math.PI / 2;
    collar.position.z = 2.06;
    g.add(collar);

    // Winged cross-lugs at socket base
    [-1, 1].forEach((sx) => {
      const lug = new THREE.Mesh(new THREE.ConeGeometry(0.036, 0.18, 6), kit.gold);
      lug.position.set(sx * 0.11, 0, 2.08);
      lug.rotation.z = -sx * 1.15;
      g.add(lug);
    });

    const blade = new THREE.Mesh(bladeGeometry(0.88, 0.12, 0.034), steel);
    blade.position.z = 2.16;
    blade.castShadow = true;
    g.add(blade);

    const ridge = new THREE.Mesh(new THREE.BoxGeometry(0.02, 0.014, 0.78), kit.gold);
    ridge.position.set(0, 0.034, 2.52);
    g.add(ridge);

    for (let i = 0; i < 4; i++) {
      const band = new THREE.Mesh(new THREE.TorusGeometry(0.055, 0.013, 6, 12), bronze);
      band.position.z = 0.25 + i * 0.48;
      g.add(band);
    }

    // Faceted bronze sauroter butt-spike
    const butt = new THREE.Mesh(new THREE.ConeGeometry(0.064, 0.28, 8), bronze);
    butt.rotation.x = -Math.PI / 2;
    butt.position.z = -0.44;
    g.add(butt);
  } else if (weaponId === 'enemy_trident') {
    // Retiarius barbed three-pronged trident (fuscina)
    grip(2.35, 0.048, -0.25);
    const collar = new THREE.Mesh(new THREE.CylinderGeometry(0.08, 0.065, 0.16, 12), bronze);
    collar.rotation.x = Math.PI / 2;
    collar.position.z = 2.02;
    g.add(collar);

    const crossbar = new THREE.Mesh(new THREE.BoxGeometry(0.66, 0.08, 0.095), bronze);
    crossbar.position.z = 2.16;
    g.add(crossbar);

    [-0.27, 0, 0.27].forEach((px, idx) => {
      const len = idx === 1 ? 0.64 : 0.5;
      const prong = new THREE.Mesh(bladeGeometry(len, 0.055, 0.024), steel);
      prong.position.set(px, 0, 2.18);
      prong.castShadow = true;
      g.add(prong);

      // Barbed hooks on outer tines
      if (idx !== 1) {
        const barb = new THREE.Mesh(new THREE.ConeGeometry(0.025, 0.1, 5), steel);
        barb.position.set(px + (px > 0 ? 0.03 : -0.03), 0, 2.52);
        barb.rotation.z = px > 0 ? 2.4 : -2.4;
        g.add(barb);
      }
    });

    const butt = new THREE.Mesh(new THREE.ConeGeometry(0.055, 0.2, 8), bronze);
    butt.rotation.x = -Math.PI / 2;
    butt.position.z = -0.35;
    g.add(butt);
  } else if (weaponId === 'twin_blades') {
    // Dimachaerus Twin Curved Sicae with knuckle guards and blood-etched crimson-steel blades
    const sicaMat = new THREE.MeshStandardMaterial({
      color: 0xf8c6dc,
      metalness: 0.9,
      roughness: 0.18,
      roughnessMap: getMetalTexture(),
    });
    [-0.15, 0.15].forEach((ox, i) => {
      const sub = new THREE.Group();
      sub.position.x = ox;
      g.add(sub);
      grip(0.28, 0.044, -0.05, sub);

      const hilt = new THREE.Mesh(new THREE.BoxGeometry(0.22, 0.065, 0.085), kit.gold);
      hilt.position.set(0, 0, 0.24);
      sub.add(hilt);

      const sica = new THREE.Mesh(bladeGeometry(1.06, 0.09, 0.03, i === 0 ? -0.16 : 0.16), sicaMat);
      sica.position.set(0, 0, 0.28);
      sica.castShadow = true;
      sub.add(sica);

      const edge = new THREE.Mesh(new THREE.BoxGeometry(0.012, 0.007, 0.92), honedEdgeMat);
      edge.position.set(i === 0 ? 0.06 : -0.06, 0, 0.78);
      edge.rotation.y = i === 0 ? -0.14 : 0.14;
      sub.add(edge);
    });
  } else if (weaponId === 'war_hammer' || weaponId === 'enemy_maul') {
    // Colossal Malleus: reinforced oak haft, octagonal dark-iron head, golden striking faces, pyramidal studs
    grip(1.62, 0.06, -0.25);
    const collar = new THREE.Mesh(new THREE.CylinderGeometry(0.09, 0.09, 0.14, 12), bronze);
    collar.rotation.x = Math.PI / 2;
    collar.position.z = 1.22;
    g.add(collar);

    const head = new THREE.Mesh(new THREE.CylinderGeometry(0.26, 0.26, 0.76, 8), kit.darkSteel);
    head.rotation.z = Math.PI / 2;
    head.position.z = 1.42;
    head.castShadow = true;
    g.add(head);

    // Top spike finial on hammer crown
    const topSpike = new THREE.Mesh(new THREE.ConeGeometry(0.075, 0.24, 6), kit.gold);
    topSpike.rotation.x = Math.PI / 2;
    topSpike.position.z = 1.72;
    g.add(topSpike);

    [-1, 1].forEach((s) => {
      const face = new THREE.Mesh(new THREE.CylinderGeometry(0.28, 0.24, 0.11, 8), kit.gold);
      face.rotation.z = Math.PI / 2;
      face.position.set(s * 0.4, 0, 1.42);
      g.add(face);
      for (let i = 0; i < 6; i++) {
        const stud = new THREE.Mesh(new THREE.ConeGeometry(0.048, 0.1, 4), bronze);
        stud.rotation.z = s * Math.PI / 2;
        stud.position.set(
          s * 0.48,
          Math.cos((i / 6) * Math.PI * 2) * 0.165,
          1.42 + Math.sin((i / 6) * Math.PI * 2) * 0.165
        );
        g.add(stud);
      }
    });

    [-0.22, 0, 0.22].forEach((ox) => {
      const band = new THREE.Mesh(new THREE.TorusGeometry(0.268, 0.022, 6, 12), bronze);
      band.rotation.y = Math.PI / 2;
      band.position.set(ox, 0, 1.42);
      g.add(band);
    });
  } else if (weaponId === 'enemy_bow') {
    const bowMat = kit.wood;
    const limbMat = kit.bronze;
    [-1, 1].forEach((sy) => {
      const limb = new THREE.Mesh(new THREE.TorusGeometry(0.54, 0.038, 8, 20, Math.PI * 0.64), limbMat);
      limb.position.set(0, sy * 0.5 - 0.25, 0.1);
      limb.rotation.z = sy > 0 ? -Math.PI * 0.3 : Math.PI * 1.3;
      limb.rotation.y = Math.PI / 2;
      g.add(limb);

      const nock = new THREE.Mesh(new THREE.SphereGeometry(0.035, 6, 5), kit.gold);
      nock.position.set(0, sy * 0.82 - 0.25, -0.12);
      g.add(nock);
    });
    const bowGrip = new THREE.Mesh(new THREE.CylinderGeometry(0.058, 0.058, 0.36, 10), bowMat);
    bowGrip.position.set(0, -0.25, 0.1);
    g.add(bowGrip);

    const bowString = new THREE.Mesh(new THREE.CylinderGeometry(0.009, 0.009, 1.14, 4), kit.leather);
    bowString.position.set(0, -0.25, -0.12);
    g.add(bowString);

    const arrow = new THREE.Mesh(new THREE.CylinderGeometry(0.016, 0.016, 1.14, 6), bowMat);
    arrow.rotation.x = Math.PI / 2;
    arrow.position.set(0, -0.25, 0.56);
    g.add(arrow);

    const tip = new THREE.Mesh(new THREE.ConeGeometry(0.04, 0.14, 6), steel);
    tip.rotation.x = Math.PI / 2;
    tip.position.set(0, -0.25, 1.18);
    g.add(tip);
  } else if (weaponId === 'great_falx') {
    // Dacian Great Falx: two-handed long ash haft + forward-hooking heavy sickle blade with reinforced spine
    grip(1.02, 0.056, -0.16);
    const collar = new THREE.Mesh(new THREE.CylinderGeometry(0.076, 0.07, 0.14, 12), bronze);
    collar.rotation.x = Math.PI / 2;
    collar.position.z = 0.84;
    g.add(collar);

    const blade = new THREE.Mesh(
      bladeGeometry(1.5, 0.14, 0.038, 0.36),
      new THREE.MeshStandardMaterial({
        color: 0xfca5a5,
        metalness: 0.88,
        roughness: 0.2,
        roughnessMap: getMetalTexture(),
      })
    );
    blade.position.z = 0.9;
    blade.rotation.y = Math.PI;
    blade.castShadow = true;
    g.add(blade);

    const lower = new THREE.Mesh(new THREE.CylinderGeometry(0.068, 0.068, 0.3, 10), leather);
    lower.rotation.x = Math.PI / 2;
    lower.position.z = 0.18;
    g.add(lower);

    const falxEdge = new THREE.Mesh(new THREE.BoxGeometry(0.02, 0.012, 1.35), honedEdgeMat);
    falxEdge.position.set(0.32, 0, 1.72);
    falxEdge.rotation.y = -0.32;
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

export function disposeTree(root: THREE.Object3D): void {
  root.traverse((obj) => {
    const mesh = obj as THREE.Mesh;
    if (mesh.geometry) mesh.geometry.dispose();
    const mat = mesh.material as THREE.Material | THREE.Material[] | undefined;
    const list = Array.isArray(mat) ? mat : mat ? [mat] : [];
    for (const m of list) m.dispose();
  });
}

export function clearAndDisposeGroup(group: THREE.Group): void {
  for (const child of [...group.children]) {
    group.remove(child);
    disposeTree(child);
  }
}

type GripWeaponId = WeaponId | 'enemy_club' | 'enemy_trident' | 'enemy_maul' | 'enemy_bow';

export function configureWeaponGrip(vis: FighterVisual, weaponId: GripWeaponId): void {
  const p = vis.weaponPivot;
  const setGrips = (mainZ: number, offZ: number, mainX = 0, offX = 0) => {
    vis.gripMain.position.set(mainX, 0, mainZ);
    vis.gripOff.position.set(offX, 0, offZ);
  };
  switch (weaponId) {
    case 'trident':
    case 'enemy_trident':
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
      vis.twoHanded = false;
      p.position.set(0.54, 1.05, 0.18);
      vis.restWeaponRot.set(0, 0, 0);
      setGrips(0.08, 0.42);
      break;
  }
  p.rotation.copy(vis.restWeaponRot);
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
    glowGroundMaterial({ map: getContactShadowTexture(), opacity: 0.85, color: 0xffffff }, 'shadow')
  );
  layFlat(shadow, SHADOW_Y, 'shadow');
  root.add(shadow);

  /* ---- status ring ---- */
  const ringColor = isPlayer ? 0x38bdf8 : isConscript ? 0xc084fc : 0xef4444;
  const statusRing = new THREE.Mesh(
    new THREE.RingGeometry(fighter.radius * 0.92, fighter.radius * 1.18, 32),
    glowGroundMaterial({ color: ringColor, opacity: isPlayer ? 0.8 : 0.5 }, 'marker')
  );
  layFlat(statusRing, MARKER_Y, 'marker');
  root.add(statusRing);

  /* ---- attack telegraph arc ---- */
  const telegraphGeo = new THREE.RingGeometry(
    0.35,
    2.7,
    26,
    1,
    -Math.PI / 2 - (130 * Math.PI) / 360,
    (130 * Math.PI) / 180
  );
  telegraphGeo.rotateX(-Math.PI / 2);
  const telegraphWedge = new THREE.Mesh(
    telegraphGeo,
    glowGroundMaterial({ color: 0xef4444, opacity: 0 }, 'telegraph')
  );
  telegraphWedge.position.y = TELEGRAPH_Y;
  telegraphWedge.renderOrder = 24;
  root.add(telegraphWedge);

  /* ---- green counter beacon ---- */
  const greenBeacon = new THREE.Mesh(
    new THREE.OctahedronGeometry(0.36, 0),
    new THREE.MeshBasicMaterial({ color: 0x22ff66 })
  );
  greenBeacon.position.set(0, 2.75 * fighter.scale, 0);
  greenBeacon.visible = false;
  root.add(greenBeacon);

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

  /* ---- materials ---- */
  const kit = makeMaterialKit(fighter.colorPrimary, fighter.colorPlume, isBoss);
  const armorMat = new THREE.MeshStandardMaterial({
    color: fighter.colorPrimary,
    roughness: 0.44,
    metalness: 0.42,
    roughnessMap: getMetalTexture(),
  });
  const skinMat = kit.skin;
  const plumeMat = new THREE.MeshStandardMaterial({ color: fighter.colorPlume, roughness: 0.72 });
  const leatherMat = kit.leather;
  const guardMat = kit.bronze;
  const trimMat = kit.gold;
  const mats: THREE.MeshStandardMaterial[] = [
    armorMat,
    trimMat,
    skinMat,
    kit.darkSteel,
    plumeMat,
    leatherMat,
    guardMat,
    kit.wood,
    ...kit.all,
  ];

  const hips = new THREE.Group();
  bodyGroup.add(hips);

  /* ---- muscle cuirass ---- */
  const cuirassGroup = new THREE.Group();
  cuirassGroup.position.y = 0.66;
  hips.add(cuirassGroup);
  const torso = buildCuirass(cuirassGroup, kit, fighter.colorPrimary);

  // Overlapping lorica segmentata bands
  segmentedBand(cuirassGroup, {
    count: 10,
    radius: 0.415,
    y: 0.28,
    stripHeight: 0.16,
    stripWidth: 0.19,
    mat: kit.darkSteel,
    tilt: 0.05,
  });
  segmentedBand(cuirassGroup, {
    count: 10,
    radius: 0.405,
    y: 0.46,
    stripHeight: 0.16,
    stripWidth: 0.19,
    mat: kit.bronze,
    tilt: -0.04,
    phase: 0.14,
  });

  // Cingulum militare belt + studded leather groin apron (balteus)
  const belt = new THREE.Mesh(new THREE.TorusGeometry(0.375, 0.048, 8, 22), trimMat);
  belt.rotation.x = Math.PI / 2;
  belt.position.y = 0.63;
  hips.add(belt);
  for (let i = 0; i < 8; i++) {
    const a = (i / 8) * Math.PI * 2;
    const stud = new THREE.Mesh(new THREE.SphereGeometry(0.028, 6, 5), kit.gold);
    stud.position.set(Math.cos(a) * 0.385, 0.63, Math.sin(a) * 0.385);
    hips.add(stud);
  }
  const buckle = new THREE.Mesh(scutumGeometry(0.17, 0.15, 0.038), kit.gold);
  buckle.position.set(0, 0.63, 0.395);
  hips.add(buckle);

  // Roman cingulum hanging front leather straps with bronze discs
  [-0.08, 0, 0.08].forEach((ax) => {
    const apronStrap = new THREE.Mesh(new THREE.BoxGeometry(0.045, 0.34, 0.025), leatherMat);
    apronStrap.position.set(ax, 0.44, 0.38);
    apronStrap.rotation.x = -0.06;
    hips.add(apronStrap);
    for (let d = 0; d < 3; d++) {
      const disc = new THREE.Mesh(new THREE.CylinderGeometry(0.022, 0.022, 0.015, 8), kit.gold);
      disc.rotation.x = Math.PI / 2;
      disc.position.set(ax, 0.54 - d * 0.1, 0.395);
      hips.add(disc);
    }
  });

  /* ---- pteruges ---- */
  const pteruges = segmentedBand(hips, {
    count: 11,
    radius: 0.345,
    y: 0.44,
    stripHeight: 0.36,
    stripWidth: 0.145,
    mat: leatherMat,
    tilt: 0.08,
  });
  pteruges.forEach((strip) => {
    const tip = new THREE.Mesh(new THREE.BoxGeometry(0.145, 0.048, 0.056), trimMat);
    tip.position.y = -0.17;
    strip.add(tip);
  });

  /* ---- legs ---- */
  const legs: { thigh: THREE.Group; shin: THREE.Group }[] = [];
  ([-1, 1] as const).forEach((side) => {
    const leg = buildLeg(skinMat, guardMat, kit.leather, side);
    buildSandal(leg.shin, kit);
    for (let i = 0; i < 3; i++) {
      const plate = new THREE.Mesh(
        new THREE.CylinderGeometry(0.144 - i * 0.008, 0.138, 0.09, 10, 1, true, -Math.PI * 0.4, Math.PI * 1.5),
        kit.bronze
      );
      plate.position.y = -0.06 - i * 0.1;
      leg.shin.add(plate);
    }
    bodyGroup.add(leg.thigh);
    legs.push(leg);
  });

  /* ---- arms ---- */
  const left = buildArm(skinMat, armorMat, guardMat, -1);
  const right = buildArm(skinMat, armorMat, guardMat, 1);
  for (const built of [left, right]) {
    for (let i = 0; i < 4; i++) {
      const r = new THREE.Mesh(new THREE.SphereGeometry(0.024, 6, 5), kit.gold);
      const a = (i / 4) * Math.PI * 2;
      r.position.set(Math.cos(a) * 0.145, Math.sin(a) * 0.1, 0.11);
      built.arm.add(r);
    }
  }
  hips.add(left.arm, right.arm);

  /* ---- head ---- */
  const headGroup = new THREE.Group();
  headGroup.position.y = 1.5;
  hips.add(headGroup);
  const neck = new THREE.Mesh(
    lathe(
      [
        [0.125, 0],
        [0.155, 0.06],
        [0.135, 0.14],
      ],
      10
    ),
    skinMat
  );
  neck.position.y = -0.08;
  headGroup.add(neck);
  const helmetGroup = buildHelmet(
    headGroup,
    kit,
    fighter.colorPlume,
    isPlayer ? 'player' : isBoss ? 'boss' : isConscript ? 'conscript' : 'enemy'
  );
  helmetGroup.position.y = 0.15;
  if (isBoss) buildBossAdornment(headGroup, hips, fighter.bossKind ?? 'warlord', kit, mats);
  const plume = (helmetGroup.children.find((c) => c instanceof THREE.Group) as unknown as THREE.Mesh) ?? null;

  /* ---- cape ---- */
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
    [-1, 1].forEach((s) => {
      const pin = new THREE.Mesh(new THREE.SphereGeometry(0.06, 8, 6), trimMat);
      pin.position.set(s * 0.34, 1.37, -0.2);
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

  const gripMain = new THREE.Object3D();
  gripMain.position.set(0, 0, 0.08);
  const gripOff = new THREE.Object3D();
  gripOff.position.set(0, 0, 0.42);
  weaponPivot.add(gripMain, gripOff);
  const restWeaponRot = new THREE.Euler(0, 0, 0);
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

  /* ---- left-arm scutum ---- */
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
    telegraphWedge,
    greenBeacon,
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

export function enemyWeaponId(
  fighter: Pick<FighterState, 'archetype'>
): WeaponId | 'enemy_club' | 'enemy_trident' | 'enemy_maul' | 'enemy_bow' {
  switch (fighter.archetype) {
    case 'sagittarius':
      return 'enemy_bow';
    case 'retiarius':
      return 'enemy_trident';
    case 'champion':
    case 'conscript_praetorian':
      return 'enemy_maul';
    case 'conscript_champion':
      return 'gladius';
    default:
      return 'enemy_club';
  }
}
