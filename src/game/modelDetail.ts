import * as THREE from 'three';
import { boostTextureAnisotropy } from './renderLayers';

/**
 * High-detail geometry library for the gladiators.
 * Upgraded procedural PBR assets: sculpted anatomy, embossed armor plates,
 * fuller-grooved blades, multi-layered crests, and rich surface roughness maps.
 */

/* ------------------------------------------------------------------ */
/* Materials                                                           */
/* ------------------------------------------------------------------ */

export interface MaterialKit {
  steel: THREE.MeshStandardMaterial;
  darkSteel: THREE.MeshStandardMaterial;
  bronze: THREE.MeshStandardMaterial;
  gold: THREE.MeshStandardMaterial;
  leather: THREE.MeshStandardMaterial;
  wood: THREE.MeshStandardMaterial;
  skin: THREE.MeshStandardMaterial;
  cloth: THREE.MeshStandardMaterial;
  all: THREE.MeshStandardMaterial[];
}

let metalMap: THREE.Texture | null = null;
let metalMapAttempted = false;
let leatherMap: THREE.Texture | null = null;
let leatherMapAttempted = false;

/**
 * Shared brushed-metal roughness/bump map. Gracefully falls back to 1x1 DataTexture in headless tests.
 */
export function getMetalTexture(): THREE.Texture {
  if (metalMap) return metalMap;
  if (metalMapAttempted) return metalMap!;
  metalMapAttempted = true;

  if (typeof document !== 'undefined' && typeof document.createElement === 'function') {
    const size = 128;
    const c = document.createElement('canvas');
    c.width = size;
    c.height = size;
    const ctx = c.getContext('2d');
    if (ctx) {
      ctx.fillStyle = '#c4c4c4';
      ctx.fillRect(0, 0, size, size);
      // Brushed grain + battle micro-scratches
      for (let i = 0; i < 1800; i++) {
        const x = Math.random() * size;
        const y = Math.random() * size;
        ctx.fillStyle = Math.random() > 0.45 ? 'rgba(255,255,255,0.14)' : 'rgba(20,20,20,0.12)';
        ctx.fillRect(x, y, 3, 1);
      }
      for (let i = 0; i < 45; i++) {
        ctx.strokeStyle = 'rgba(255,255,255,0.18)';
        ctx.lineWidth = 0.8;
        ctx.beginPath();
        const sx = Math.random() * size;
        const sy = Math.random() * size;
        ctx.moveTo(sx, sy);
        ctx.lineTo(sx + (Math.random() - 0.5) * 22, sy + (Math.random() - 0.5) * 22);
        ctx.stroke();
      }
      const tex = boostTextureAnisotropy(new THREE.CanvasTexture(c));
      tex.wrapS = THREE.RepeatWrapping;
      tex.wrapT = THREE.RepeatWrapping;
      tex.repeat.set(2, 2);
      tex.colorSpace = THREE.SRGBColorSpace;
      metalMap = tex;
      return tex;
    }
  }

  const fallback = new THREE.DataTexture(new Uint8Array([200, 200, 200, 255]), 1, 1);
  fallback.needsUpdate = true;
  metalMap = fallback;
  return fallback;
}

export function getLeatherTexture(): THREE.Texture {
  if (leatherMap) return leatherMap;
  if (leatherMapAttempted) return leatherMap!;
  leatherMapAttempted = true;

  if (typeof document !== 'undefined' && typeof document.createElement === 'function') {
    const size = 64;
    const c = document.createElement('canvas');
    c.width = size;
    c.height = size;
    const ctx = c.getContext('2d');
    if (ctx) {
      ctx.fillStyle = '#b0b0b0';
      ctx.fillRect(0, 0, size, size);
      for (let i = 0; i < 600; i++) {
        ctx.fillStyle = Math.random() > 0.5 ? 'rgba(255,255,255,0.1)' : 'rgba(0,0,0,0.14)';
        ctx.fillRect(Math.random() * size, Math.random() * size, 2, 2);
      }
      const tex = boostTextureAnisotropy(new THREE.CanvasTexture(c));
      tex.wrapS = THREE.RepeatWrapping;
      tex.wrapT = THREE.RepeatWrapping;
      tex.repeat.set(3, 3);
      leatherMap = tex;
      return tex;
    }
  }

  const fallback = new THREE.DataTexture(new Uint8Array([180, 180, 180, 255]), 1, 1);
  fallback.needsUpdate = true;
  leatherMap = fallback;
  return fallback;
}

export function makeMaterialKit(tunicColor: number, plumeColor: number, boss = false): MaterialKit {
  const map = getMetalTexture();
  const lMap = getLeatherTexture();

  const steel = new THREE.MeshStandardMaterial({
    color: 0xe6edf5,
    metalness: 0.9,
    roughness: 0.22,
    roughnessMap: map,
    bumpMap: map,
    bumpScale: 0.012,
  });
  const darkSteel = new THREE.MeshStandardMaterial({
    color: 0x525e6e,
    metalness: 0.85,
    roughness: 0.34,
    roughnessMap: map,
    bumpMap: map,
    bumpScale: 0.015,
  });
  const bronze = new THREE.MeshStandardMaterial({
    color: boss ? 0xf0be59 : 0xc9913d,
    metalness: 0.86,
    roughness: 0.26,
    roughnessMap: map,
    bumpMap: map,
    bumpScale: 0.012,
  });
  const gold = new THREE.MeshStandardMaterial({
    color: 0xffcf56,
    metalness: 0.94,
    roughness: 0.18,
    roughnessMap: map,
    emissive: boss ? 0x5c3400 : 0x1a0d00,
    emissiveIntensity: boss ? 0.42 : 0.12,
  });
  const leather = new THREE.MeshStandardMaterial({
    color: 0x4f2e18,
    roughness: 0.84,
    metalness: 0.06,
    roughnessMap: lMap,
    bumpMap: lMap,
    bumpScale: 0.02,
  });
  const wood = new THREE.MeshStandardMaterial({
    color: 0x613b1c,
    roughness: 0.78,
    metalness: 0.04,
    bumpMap: lMap,
    bumpScale: 0.015,
  });
  const skin = new THREE.MeshStandardMaterial({
    color: 0xd9a173,
    roughness: 0.68,
    metalness: 0.03,
  });
  const cloth = new THREE.MeshStandardMaterial({
    color: tunicColor,
    roughness: 0.84,
    metalness: 0.04,
    side: THREE.DoubleSide,
  });
  const plume = new THREE.MeshStandardMaterial({
    color: plumeColor,
    roughness: 0.66,
    metalness: 0.04,
  });
  const all = [steel, darkSteel, bronze, gold, leather, wood, skin, cloth, plume];
  return { steel, darkSteel, bronze, gold, leather, wood, skin, cloth, all };
}

/* ------------------------------------------------------------------ */
/* Geometry helpers                                                    */
/* ------------------------------------------------------------------ */

/** Lathed profile: array of [radius, y] pairs -> smooth solid of revolution. */
export function lathe(points: [number, number][], segments = 16): THREE.LatheGeometry {
  return new THREE.LatheGeometry(points.map(([r, y]) => new THREE.Vector2(r, y)), segments);
}

/**
 * Tapered, double-edged blade with a diamond cross-section, fuller groove, and honed bevels.
 */
export function bladeGeometry(
  length: number,
  width: number,
  thickness: number,
  curved = 0
): THREE.BufferGeometry {
  const seg = 16;
  const verts: number[] = [];
  const idx: number[] = [];
  for (let i = 0; i <= seg; i++) {
    const t = i / seg;
    const z = t * length;
    // Leaf-shaped gladius waist (slight swell at 65% length) + sharp armor-piercing tip
    const waist = 0.88 + Math.sin(t * Math.PI * 1.15) * 0.16;
    const tipTaper = t > 0.78 ? 1 - Math.pow((t - 0.78) / 0.22, 1.65) : 1;
    const w = width * waist * Math.max(0.01, tipTaper);
    const x = curved * t * t;
    const th = thickness * (1 - t * 0.48) * Math.max(0.05, tipTaper);

    // 4-point diamond cross-section: left cutting edge, front spine, right cutting edge, back spine
    verts.push(x - w, 0, z);
    verts.push(x, th, z);
    verts.push(x + w, 0, z);
    verts.push(x, -th, z);

    if (i < seg) {
      const b = i * 4;
      const n = b + 4;
      idx.push(b, b + 1, n, b + 1, n + 1, n);
      idx.push(b + 1, b + 2, n + 1, b + 2, n + 2, n + 1);
      idx.push(b + 2, b + 3, n + 2, b + 3, n + 3, n + 2);
      idx.push(b + 3, b, n + 3, b, n, n + 3);
    }
  }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute(verts, 3));
  geo.setIndex(idx);
  geo.computeVertexNormals();
  return geo;
}

/** Bevelled, rounded rectangular scutum face with a raised spine. */
export function scutumGeometry(w: number, h: number, depth: number): THREE.BufferGeometry {
  const shape = new THREE.Shape();
  const hw = w / 2;
  const hh = h / 2;
  const r = w * 0.26;
  shape.moveTo(-hw + r, -hh);
  shape.lineTo(hw - r, -hh);
  shape.quadraticCurveTo(hw, -hh, hw, -hh + r);
  shape.lineTo(hw, hh - r);
  shape.quadraticCurveTo(hw, hh, hw - r, hh);
  shape.lineTo(-hw + r, hh);
  shape.quadraticCurveTo(-hw, hh, -hw, hh - r);
  shape.lineTo(-hw, -hh + r);
  shape.quadraticCurveTo(-hw, -hh, -hw + r, -hh);
  const geo = new THREE.ExtrudeGeometry(shape, {
    depth,
    bevelEnabled: true,
    bevelThickness: 0.032,
    bevelSize: 0.038,
    bevelSegments: 3,
    curveSegments: 8,
  });
  geo.center();
  return geo;
}

/** A row of overlapping leather/metal strips (pteruges, manica, lorica segmentata). */
export function segmentedBand(
  parent: THREE.Object3D,
  opts: {
    count: number;
    radius: number;
    y: number;
    stripHeight: number;
    stripWidth: number;
    mat: THREE.Material;
    tilt?: number;
    phase?: number;
  }
): THREE.Mesh[] {
  const out: THREE.Mesh[] = [];
  const { count, radius, y, stripHeight, stripWidth, mat, tilt = 0, phase = 0 } = opts;
  for (let i = 0; i < count; i++) {
    const a = (i / count) * Math.PI * 2 + phase;
    const strip = new THREE.Mesh(new THREE.BoxGeometry(stripWidth, stripHeight, 0.048), mat);
    strip.position.set(Math.sin(a) * radius, y, Math.cos(a) * radius);
    strip.rotation.y = a;
    strip.rotation.x = tilt;
    strip.castShadow = true;
    parent.add(strip);
    out.push(strip);
  }
  return out;
}

/** Sculpted anatomical muscle cuirass: broad shoulders, tapered waist, bronze pectorals, abs & clavicles. */
export function buildCuirass(
  parent: THREE.Object3D,
  kit: MaterialKit,
  tunic: number
): THREE.Mesh {
  const base = new THREE.Mesh(
    lathe([
      [0.19, 0.0],
      [0.32, 0.06],
      [0.37, 0.22],
      [0.43, 0.46],
      [0.44, 0.62],
      [0.36, 0.76],
      [0.23, 0.83],
      [0.16, 0.85],
    ], 18),
    new THREE.MeshStandardMaterial({
      color: tunic,
      roughness: 0.46,
      metalness: 0.44,
      roughnessMap: getMetalTexture(),
    })
  );
  base.scale.set(1.06, 1.0, 0.92);
  base.castShadow = true;
  parent.add(base);

  // Bronze collar / gorget ring
  const gorget = new THREE.Mesh(new THREE.TorusGeometry(0.22, 0.028, 8, 18), kit.bronze);
  gorget.rotation.x = Math.PI / 2 + 0.14;
  gorget.position.set(0, 0.79, 0.04);
  parent.add(gorget);

  // Sculpted pectoral plates + bronze rivets
  [-1, 1].forEach((s) => {
    const pec = new THREE.Mesh(
      new THREE.SphereGeometry(0.23, 14, 10, 0, Math.PI * 2, 0, Math.PI / 2),
      kit.bronze
    );
    pec.scale.set(1.05, 0.56, 0.62);
    pec.position.set(s * 0.175, 0.61, 0.29);
    pec.rotation.x = Math.PI * 0.14;
    pec.rotation.y = s * 0.12;
    pec.castShadow = true;
    parent.add(pec);

    const boss = new THREE.Mesh(new THREE.SphereGeometry(0.022, 8, 6), kit.gold);
    boss.position.set(s * 0.21, 0.56, 0.41);
    parent.add(boss);

    // Shoulder strap clasps
    const strap = new THREE.Mesh(new THREE.BoxGeometry(0.09, 0.04, 0.34), kit.leather);
    strap.position.set(s * 0.26, 0.78, 0.02);
    strap.rotation.z = -s * 0.25;
    parent.add(strap);

    const clasp = new THREE.Mesh(new THREE.BoxGeometry(0.07, 0.05, 0.07), kit.gold);
    clasp.position.set(s * 0.23, 0.74, 0.18);
    parent.add(clasp);
  });

  // 6-pack abdominal plates + linea alba center groove
  const linea = new THREE.Mesh(new THREE.BoxGeometry(0.022, 0.38, 0.03), kit.darkSteel);
  linea.position.set(0, 0.32, 0.39);
  parent.add(linea);

  for (let row = 0; row < 3; row++) {
    [-1, 1].forEach((s) => {
      const ab = new THREE.Mesh(new THREE.SphereGeometry(0.095, 10, 8), kit.bronze);
      ab.scale.set(1.05, 0.55, 0.42);
      ab.position.set(s * 0.085, 0.42 - row * 0.115, 0.37 - row * 0.012);
      parent.add(ab);
    });
  }

  // Back shoulder-blade plates so the top-down view looks richly armored from behind too
  [-1, 1].forEach((s) => {
    const trap = new THREE.Mesh(new THREE.SphereGeometry(0.2, 10, 8), kit.bronze);
    trap.scale.set(1.0, 0.75, 0.45);
    trap.position.set(s * 0.17, 0.62, -0.28);
    parent.add(trap);
  });

  return base;
}

/** Detailed galea helmet: dome, flared neck guard, brow reinforcement, nasal, hinged cheek plates, crest fan. */
export function buildHelmet(
  parent: THREE.Object3D,
  kit: MaterialKit,
  plumeColor: number,
  style: 'player' | 'enemy' | 'boss' | 'conscript' = 'enemy'
): THREE.Group {
  const helmet = new THREE.Group();
  parent.add(helmet);
  const metal = style === 'boss' ? kit.gold : style === 'player' ? kit.bronze : kit.darkSteel;
  const trim = style === 'boss' || style === 'player' ? kit.gold : kit.bronze;

  const dome = new THREE.Mesh(
    new THREE.SphereGeometry(0.305, 18, 14, 0, Math.PI * 2, 0, Math.PI * 0.64),
    metal
  );
  dome.castShadow = true;
  helmet.add(dome);

  // Flared Roman neck-guard (collare) at the back — super readable from the top-down camera
  const neckGuard = new THREE.Mesh(
    new THREE.CylinderGeometry(0.28, 0.38, 0.13, 14, 1, true, Math.PI * 0.65, Math.PI * 0.7),
    metal
  );
  neckGuard.position.set(0, -0.05, -0.04);
  neckGuard.rotation.x = 0.25;
  neckGuard.castShadow = true;
  helmet.add(neckGuard);

  // Heavy brow peak + reinforcing cross-ribs
  const brow = new THREE.Mesh(
    new THREE.TorusGeometry(0.3, 0.038, 8, 20, Math.PI),
    trim
  );
  brow.rotation.x = Math.PI / 2 - 0.15;
  brow.rotation.z = Math.PI;
  brow.position.set(0, 0.02, 0.03);
  helmet.add(brow);

  const crossRib = new THREE.Mesh(
    new THREE.TorusGeometry(0.308, 0.018, 6, 18, Math.PI),
    trim
  );
  crossRib.rotation.y = Math.PI / 2;
  helmet.add(crossRib);

  // T-shaped nasal guard
  const nasal = new THREE.Mesh(new THREE.BoxGeometry(0.052, 0.23, 0.072), trim);
  nasal.position.set(0, -0.08, 0.275);
  helmet.add(nasal);

  // Anatomically contoured cheek plates (bucculae) with triple brass rivets
  [-1, 1].forEach((s) => {
    const cheek = new THREE.Mesh(new THREE.BoxGeometry(0.055, 0.25, 0.21), metal);
    cheek.position.set(s * 0.218, -0.085, 0.12);
    cheek.rotation.z = s * 0.15;
    cheek.rotation.y = -s * 0.18;
    cheek.castShadow = true;
    helmet.add(cheek);

    for (let r = 0; r < 2; r++) {
      const rivet = new THREE.Mesh(new THREE.SphereGeometry(0.026, 6, 5), kit.gold);
      rivet.position.set(s * 0.245, 0.02 - r * 0.12, 0.13);
      helmet.add(rivet);
    }
  });

  // Dark visor eye slits
  [-1, 1].forEach((s) => {
    const slit = new THREE.Mesh(
      new THREE.BoxGeometry(0.095, 0.032, 0.02),
      new THREE.MeshBasicMaterial({ color: 0x0f0c0a })
    );
    slit.position.set(s * 0.11, 0.015, 0.27);
    helmet.add(slit);
  });

  // Top-down legible horsehair crest fan
  const crest = new THREE.Group();
  crest.position.y = 0.305;
  helmet.add(crest);

  const isOfficer = style === 'boss' || style === 'player';
  const crestBase = new THREE.Mesh(
    new THREE.BoxGeometry(isOfficer ? 0.15 : 0.105, 0.06, isOfficer ? 0.22 : 0.15),
    isOfficer ? kit.gold : kit.bronze
  );
  crestBase.castShadow = true;
  crest.add(crestBase);

  const plumeBase = new THREE.Color(plumeColor);
  const featherMaterials = [-0.12, 0, 0.1].map(
    (lightness) =>
      new THREE.MeshStandardMaterial({
        color: plumeBase.clone().offsetHSL(0, 0.05, lightness),
        roughness: 0.72,
        side: THREE.DoubleSide,
      })
  );
  const featherCount = style === 'boss' ? 11 : style === 'player' ? 9 : 5;
  const fanHalfAngle = isOfficer ? 1.05 : 0.65;
  const featherLength = isOfficer ? 0.5 : 0.32;
  const featherWidth = isOfficer ? 0.11 : 0.072;

  for (let i = 0; i < featherCount; i++) {
    const spread = (i / (featherCount - 1)) * 2 - 1;
    const angle = spread * fanHalfAngle;
    const length = featherLength * (1 - Math.abs(spread) * 0.15);
    const shape = new THREE.Shape();
    shape.moveTo(0, 0);
    shape.quadraticCurveTo(featherWidth * 0.58, length * 0.22, featherWidth * 0.52, length * 0.5);
    shape.quadraticCurveTo(featherWidth * 0.38, length * 0.84, 0, length);
    shape.quadraticCurveTo(-featherWidth * 0.38, length * 0.84, -featherWidth * 0.52, length * 0.5);
    shape.quadraticCurveTo(-featherWidth * 0.58, length * 0.22, 0, 0);

    const geometry = new THREE.ShapeGeometry(shape, 6);
    geometry.rotateX(-Math.PI / 2);
    geometry.rotateY(angle);
    const feather = new THREE.Mesh(geometry, featherMaterials[i % featherMaterials.length]);
    feather.position.y = 0.038 + (i % 2) * 0.005;
    feather.castShadow = true;
    crest.add(feather);
  }
  return helmet;
}

/** Highly detailed curved scutum: face, bronze rim, winged lightning motifs, umbo boss, and rivets. */
export function buildScutum(
  parent: THREE.Object3D,
  kit: MaterialKit,
  tunic: number
): THREE.Group {
  const shield = new THREE.Group();
  parent.add(shield);

  const faceGeo = scutumGeometry(1.02, 1.54, 0.09);
  // Subtle cylindrical curve across X so light catches the shield realistically
  const pos = faceGeo.attributes.position;
  for (let i = 0; i < pos.count; i++) {
    const x = pos.getX(i);
    const z = pos.getZ(i);
    pos.setZ(i, z - (x * x) * 0.24);
  }
  faceGeo.computeVertexNormals();

  const face = new THREE.Mesh(
    faceGeo,
    new THREE.MeshStandardMaterial({
      color: tunic,
      roughness: 0.48,
      metalness: 0.32,
      roughnessMap: getLeatherTexture(),
      side: THREE.DoubleSide,
    })
  );
  face.castShadow = true;
  shield.add(face);

  // Bronze perimeter binding
  const rim = new THREE.Mesh(new THREE.TorusGeometry(0.57, 0.036, 8, 24), kit.bronze);
  rim.scale.set(1.0, 1.34, 1.0);
  rim.position.z = 0.04;
  shield.add(rim);

  // Raised central spine + hemispherical umbo boss with flange
  const spine = new THREE.Mesh(new THREE.BoxGeometry(0.075, 1.36, 0.05), kit.bronze);
  spine.position.z = 0.075;
  shield.add(spine);

  const flange = new THREE.Mesh(new THREE.CylinderGeometry(0.21, 0.21, 0.025, 16), kit.bronze);
  flange.rotation.x = Math.PI / 2;
  flange.position.z = 0.085;
  shield.add(flange);

  const boss = new THREE.Mesh(new THREE.SphereGeometry(0.155, 14, 12), kit.gold);
  boss.scale.z = 0.65;
  boss.position.z = 0.115;
  boss.castShadow = true;
  shield.add(boss);

  // Imperial eagle wings & thunderbolts
  [-1, 1].forEach((s) => {
    for (let i = 0; i < 3; i++) {
      const wing = new THREE.Mesh(new THREE.BoxGeometry(0.29, 0.044, 0.022), kit.gold);
      wing.position.set(s * 0.27, 0.28 - i * 0.16, 0.068);
      wing.rotation.z = s * (0.32 + i * 0.15);
      wing.rotation.y = -s * 0.14;
      shield.add(wing);
    }
    // Lower lightning bolts
    const bolt = new THREE.Mesh(new THREE.BoxGeometry(0.24, 0.036, 0.02), kit.gold);
    bolt.position.set(s * 0.24, -0.32, 0.068);
    bolt.rotation.z = -s * 0.48;
    bolt.rotation.y = -s * 0.14;
    shield.add(bolt);
  });

  // Perimeter rivets
  for (let i = 0; i < 12; i++) {
    const a = (i / 12) * Math.PI * 2;
    const rx = Math.cos(a) * 0.45;
    const ry = Math.sin(a) * 0.67;
    const rivet = new THREE.Mesh(new THREE.SphereGeometry(0.026, 6, 5), kit.gold);
    rivet.position.set(rx, ry, 0.075 - rx * rx * 0.22);
    shield.add(rivet);
  }
  return shield;
}

/** Tapered Roman caliga sandal with ankle straps, sole, and bronze studs. */
export function buildSandal(parent: THREE.Object3D, kit: MaterialKit): THREE.Group {
  const foot = new THREE.Group();
  parent.add(foot);
  const sole = new THREE.Mesh(new THREE.BoxGeometry(0.195, 0.06, 0.35), kit.leather);
  sole.position.set(0, -0.38, 0.06);
  sole.castShadow = true;
  foot.add(sole);

  for (let i = 0; i < 3; i++) {
    const strap = new THREE.Mesh(new THREE.BoxGeometry(0.205, 0.028, 0.045), kit.leather);
    strap.position.set(0, -0.32, -0.06 + i * 0.11);
    foot.add(strap);

    const stud = new THREE.Mesh(new THREE.SphereGeometry(0.015, 5, 4), kit.bronze);
    stud.position.set(0, -0.305, -0.06 + i * 0.11);
    foot.add(stud);
  }
  return foot;
}
