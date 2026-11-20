import * as THREE from 'three';

/**
 * High-detail geometry library for the gladiators.
 * Everything is generated once (no heavy GLTF assets), but instead of boxes and
 * cylinders we build bevelled extrusions, lathed profiles and tapered blades.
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

/** Shared brass/iron noise texture used as a subtle roughness/normal modulator. */
let metalMap: THREE.Texture | null = null;
let metalMapAttempted = false;

/**
 * Shared brushed-metal roughness map. Generated once, and gracefully falls back
 * to a plain 1x1 DataTexture when no DOM exists (headless tests / SSR).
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
      ctx.fillStyle = '#c8c8c8';
      ctx.fillRect(0, 0, size, size);
      for (let i = 0; i < 1400; i++) {
        const x = Math.random() * size;
        const y = Math.random() * size;
        ctx.fillStyle = Math.random() > 0.5 ? 'rgba(255,255,255,0.12)' : 'rgba(30,30,30,0.1)';
        ctx.fillRect(x, y, 2, 1);
      }
      const tex = new THREE.CanvasTexture(c);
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

export function makeMaterialKit(tunicColor: number, plumeColor: number, boss = false): MaterialKit {
  const map = getMetalTexture();
  const steel = new THREE.MeshStandardMaterial({
    color: 0xdbe4ee, metalness: 0.86, roughness: 0.28, roughnessMap: map,
  });
  const darkSteel = new THREE.MeshStandardMaterial({
    color: 0x657283, metalness: 0.8, roughness: 0.38, roughnessMap: map,
  });
  const bronze = new THREE.MeshStandardMaterial({
    color: boss ? 0xe8b551 : 0xc08b3e, metalness: 0.82, roughness: 0.31, roughnessMap: map,
  });
  const gold = new THREE.MeshStandardMaterial({
    color: 0xf6c453, metalness: 0.9, roughness: 0.22,
    emissive: boss ? 0x4a2a00 : 0x000000, emissiveIntensity: 0.35,
  });
  const leather = new THREE.MeshStandardMaterial({ color: 0x59371f, roughness: 0.88, metalness: 0.05 });
  const wood = new THREE.MeshStandardMaterial({ color: 0x6b4423, roughness: 0.82, metalness: 0.02 });
  const skin = new THREE.MeshStandardMaterial({ color: 0xd5a377, roughness: 0.74, metalness: 0.02 });
  const cloth = new THREE.MeshStandardMaterial({
    color: tunicColor, roughness: 0.86, metalness: 0.03, side: THREE.DoubleSide,
  });
  const plume = new THREE.MeshStandardMaterial({ color: plumeColor, roughness: 0.72, metalness: 0.02 });
  const all = [steel, darkSteel, bronze, gold, leather, wood, skin, cloth, plume];
  return { steel, darkSteel, bronze, gold, leather, wood, skin, cloth, all };
}

/* ------------------------------------------------------------------ */
/* Geometry helpers                                                    */
/* ------------------------------------------------------------------ */

/** Lathed profile: array of [radius, y] pairs → smooth solid of revolution. */
export function lathe(points: [number, number][], segments = 14): THREE.LatheGeometry {
  return new THREE.LatheGeometry(points.map(([r, y]) => new THREE.Vector2(r, y)), segments);
}

/**
 * Tapered, double-edged blade with a raised central ridge and a real point.
 * Built as a custom BufferGeometry — much more convincing than a box.
 */
export function bladeGeometry(
  length: number,
  width: number,
  thickness: number,
  curved = 0
): THREE.BufferGeometry {
  const seg = 12;
  const verts: number[] = [];
  const idx: number[] = [];
  for (let i = 0; i <= seg; i++) {
    const t = i / seg;
    const z = t * length;
    // Leaf-shaped taper: wide at the base, pointed at the tip
    const w = width * (0.92 + Math.sin(t * Math.PI) * 0.14) * (1 - Math.pow(t, 3.2) * 0.96);
    const x = curved * t * t;
    const th = thickness * (1 - t * 0.55);
    // 4 corners: left edge, central ridge (front), right edge, central ridge (back)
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
  const r = w * 0.28;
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
    bevelThickness: 0.03,
    bevelSize: 0.035,
    bevelSegments: 2,
    curveSegments: 6,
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
    const strip = new THREE.Mesh(new THREE.BoxGeometry(stripWidth, stripHeight, 0.045), mat);
    strip.position.set(Math.sin(a) * radius, y, Math.cos(a) * radius);
    strip.rotation.y = a;
    strip.rotation.x = tilt;
    strip.castShadow = true;
    parent.add(strip);
    out.push(strip);
  }
  return out;
}

/** A muscle cuirass: chest sphere + sculpted pectoral/ab plates in bronze. */
export function buildCuirass(
  parent: THREE.Object3D,
  kit: MaterialKit,
  tunic: number
): THREE.Mesh {
  const base = new THREE.Mesh(
    lathe([
      [0.18, 0.0], [0.33, 0.07], [0.40, 0.22], [0.42, 0.44],
      [0.39, 0.62], [0.33, 0.76], [0.22, 0.82], [0.16, 0.84],
    ], 16),
    new THREE.MeshStandardMaterial({ color: tunic, roughness: 0.52, metalness: 0.38 })
  );
  base.castShadow = true;
  parent.add(base);

  // Pectoral plates
  [-1, 1].forEach((s) => {
    const pec = new THREE.Mesh(new THREE.SphereGeometry(0.22, 12, 8, 0, Math.PI * 2, 0, Math.PI / 2), kit.bronze);
    pec.scale.set(1, 0.55, 0.6);
    pec.position.set(s * 0.17, 0.62, 0.3);
    pec.rotation.x = Math.PI * 0.12;
    pec.castShadow = true;
    parent.add(pec);
  });

  // Abdominal ridges
  for (let i = 0; i < 3; i++) {
    const ridge = new THREE.Mesh(new THREE.TorusGeometry(0.27 - i * 0.018, 0.018, 5, 14, Math.PI), kit.bronze);
    ridge.position.set(0, 0.38 - i * 0.12, 0.16);
    ridge.rotation.x = Math.PI / 2;
    ridge.rotation.z = Math.PI;
    parent.add(ridge);
  }
  return base;
}

/** Detailed galea helmet: dome, brow, nasal guard, cheek plates, crest box + horsehair. */
export function buildHelmet(
  parent: THREE.Object3D,
  kit: MaterialKit,
  plumeColor: number,
  style: 'player' | 'enemy' | 'boss' | 'conscript' = 'enemy'
): THREE.Group {
  const helmet = new THREE.Group();
  parent.add(helmet);
  const metal = style === 'boss' ? kit.gold : style === 'player' ? kit.bronze : kit.darkSteel;

  const dome = new THREE.Mesh(
    new THREE.SphereGeometry(0.3, 16, 12, 0, Math.PI * 2, 0, Math.PI * 0.62), metal
  );
  dome.castShadow = true;
  helmet.add(dome);

  const brow = new THREE.Mesh(
    new THREE.TorusGeometry(0.295, 0.035, 6, 18, Math.PI), metal
  );
  brow.rotation.x = Math.PI / 2;
  brow.rotation.z = Math.PI;
  brow.position.set(0, 0.02, 0.02);
  helmet.add(brow);

  // Visor opening + nasal guard
  const nasal = new THREE.Mesh(new THREE.BoxGeometry(0.055, 0.22, 0.07), metal);
  nasal.position.set(0, -0.08, 0.27);
  helmet.add(nasal);

  [-1, 1].forEach((s) => {
    const cheek = new THREE.Mesh(
      new THREE.BoxGeometry(0.055, 0.24, 0.2), metal
    );
    cheek.position.set(s * 0.215, -0.08, 0.12);
    cheek.rotation.z = s * 0.14;
    cheek.castShadow = true;
    helmet.add(cheek);
    // Hinge rivets
    const rivet = new THREE.Mesh(new THREE.SphereGeometry(0.03, 6, 5), kit.gold);
    rivet.position.set(s * 0.245, 0.02, 0.11);
    helmet.add(rivet);
  });

  // Eye slits (dark recess)
  [-1, 1].forEach((s) => {
    const slit = new THREE.Mesh(
      new THREE.BoxGeometry(0.09, 0.032, 0.02),
      new THREE.MeshBasicMaterial({ color: 0x14100d })
    );
    slit.position.set(s * 0.11, 0.015, 0.265);
    helmet.add(slit);
  });

  // A low-mounted fan remains visible from the game's steep top-down camera.
  // The old upright cone tufts disappeared in the overhead silhouette.
  const crest = new THREE.Group();
  crest.position.y = 0.3;
  helmet.add(crest);

  const isOfficer = style === 'boss' || style === 'player';
  const crestBase = new THREE.Mesh(
    new THREE.BoxGeometry(isOfficer ? 0.14 : 0.1, 0.055, isOfficer ? 0.2 : 0.14),
    isOfficer ? kit.gold : kit.bronze
  );
  crestBase.castShadow = true;
  crest.add(crestBase);

  const plumeBase = new THREE.Color(plumeColor);
  const featherMaterials = [-0.1, 0, 0.08].map((lightness) => new THREE.MeshStandardMaterial({
    color: plumeBase.clone().offsetHSL(0, 0, lightness),
    roughness: 0.78,
    side: THREE.DoubleSide,
  }));
  const featherCount = style === 'boss' ? 9 : style === 'player' ? 7 : 5;
  const fanHalfAngle = isOfficer ? 0.95 : 0.62;
  const featherLength = isOfficer ? 0.46 : 0.3;
  const featherWidth = isOfficer ? 0.105 : 0.07;

  for (let i = 0; i < featherCount; i++) {
    const spread = i / (featherCount - 1) * 2 - 1;
    const angle = spread * fanHalfAngle;
    const length = featherLength * (1 - Math.abs(spread) * 0.16);
    const shape = new THREE.Shape();
    shape.moveTo(0, 0);
    shape.quadraticCurveTo(featherWidth * 0.55, length * 0.2, featherWidth * 0.5, length * 0.48);
    shape.quadraticCurveTo(featherWidth * 0.38, length * 0.82, 0, length);
    shape.quadraticCurveTo(-featherWidth * 0.38, length * 0.82, -featherWidth * 0.5, length * 0.48);
    shape.quadraticCurveTo(-featherWidth * 0.55, length * 0.2, 0, 0);

    const geometry = new THREE.ShapeGeometry(shape, 6);
    geometry.rotateX(-Math.PI / 2);
    geometry.rotateY(angle);
    const feather = new THREE.Mesh(geometry, featherMaterials[i % featherMaterials.length]);
    feather.position.y = 0.035 + (i % 2) * 0.004;
    feather.castShadow = true;
    crest.add(feather);
  }
  return helmet;
}

/** Highly detailed scutum: curved face, rim, boss, wing motifs and rivets. */
export function buildScutum(
  parent: THREE.Object3D,
  kit: MaterialKit,
  tunic: number
): THREE.Group {
  const shield = new THREE.Group();
  parent.add(shield);

  const face = new THREE.Mesh(
    scutumGeometry(1.0, 1.5, 0.09),
    new THREE.MeshStandardMaterial({ color: tunic, roughness: 0.55, metalness: 0.28, side: THREE.DoubleSide })
  );
  face.castShadow = true;
  shield.add(face);

  // Bronze edge binding
  const rim = new THREE.Mesh(
    new THREE.TorusGeometry(0.56, 0.035, 6, 22), kit.bronze
  );
  rim.scale.set(1, 1.32, 1);
  rim.position.z = 0.055;
  shield.add(rim);

  // Umbo (shield boss) + central spine
  const boss = new THREE.Mesh(new THREE.SphereGeometry(0.16, 12, 10), kit.gold);
  boss.scale.z = 0.6;
  boss.position.z = 0.11;
  boss.castShadow = true;
  shield.add(boss);
  const spine = new THREE.Mesh(new THREE.BoxGeometry(0.07, 1.34, 0.045), kit.bronze);
  spine.position.z = 0.075;
  shield.add(spine);

  // Wing / laurel motifs
  [-1, 1].forEach((s) => {
    for (let i = 0; i < 3; i++) {
      const wing = new THREE.Mesh(new THREE.BoxGeometry(0.28, 0.045, 0.02), kit.gold);
      wing.position.set(s * 0.28, 0.28 - i * 0.16, 0.075);
      wing.rotation.z = s * (0.3 + i * 0.16);
      shield.add(wing);
    }
  });

  // Rivets around the rim
  for (let i = 0; i < 10; i++) {
    const a = (i / 10) * Math.PI * 2;
    const rivet = new THREE.Mesh(new THREE.SphereGeometry(0.028, 6, 5), kit.gold);
    rivet.position.set(Math.cos(a) * 0.45, Math.sin(a) * 0.66, 0.075);
    shield.add(rivet);
  }
  return shield;
}

/** Tapered sandal with straps and a segmented sole. */
export function buildSandal(parent: THREE.Object3D, kit: MaterialKit): THREE.Group {
  const foot = new THREE.Group();
  parent.add(foot);
  const sole = new THREE.Mesh(
    new THREE.BoxGeometry(0.19, 0.06, 0.34), kit.leather
  );
  sole.position.set(0, -0.38, 0.06);
  sole.castShadow = true;
  foot.add(sole);
  for (let i = 0; i < 3; i++) {
    const strap = new THREE.Mesh(new THREE.BoxGeometry(0.2, 0.025, 0.045), kit.leather);
    strap.position.set(0, -0.32, -0.06 + i * 0.11);
    foot.add(strap);
  }
  return foot;
}
