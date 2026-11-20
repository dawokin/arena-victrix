import * as THREE from 'three';
import { FxManager, getSoftDot } from './fx';

let rayTex: THREE.CanvasTexture | null = null;
function getRayTexture(): THREE.CanvasTexture {
  if (rayTex) return rayTex;
  const c = document.createElement('canvas');
  c.width = 64;
  c.height = 256;
  const ctx = c.getContext('2d')!;
  const g = ctx.createLinearGradient(0, 0, 0, 256);
  g.addColorStop(0, 'rgba(255,236,196,0.0)');
  g.addColorStop(0.18, 'rgba(255,232,180,0.55)');
  g.addColorStop(0.62, 'rgba(255,214,150,0.22)');
  g.addColorStop(1, 'rgba(255,200,130,0.0)');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, 64, 256);
  // soft horizontal falloff so each shaft has feathered edges
  const side = ctx.createLinearGradient(0, 0, 64, 0);
  side.addColorStop(0, 'rgba(0,0,0,1)');
  side.addColorStop(0.35, 'rgba(0,0,0,0)');
  side.addColorStop(0.65, 'rgba(0,0,0,0)');
  side.addColorStop(1, 'rgba(0,0,0,1)');
  ctx.globalCompositeOperation = 'destination-out';
  ctx.fillStyle = side;
  ctx.fillRect(0, 0, 64, 256);
  rayTex = new THREE.CanvasTexture(c);
  rayTex.colorSpace = THREE.SRGBColorSpace;
  return rayTex;
}

export interface FireFx {
  update: (time: number, dt: number, fx?: FxManager) => void;
  dispose: () => void;
}

/**
 * Turns flat flame cones into real fire: an inner white-hot core, an additive
 * glow sprite, a flickering point light and rising embers.
 */
export function createFireFx(
  scene: THREE.Object3D,
  flames: THREE.Mesh[],
  opts: { color?: number; lightColor?: number; withLights?: boolean; emberColor?: number } = {}
): FireFx {
  const color = opts.color ?? 0xff7a1a;
  const lightColor = opts.lightColor ?? 0xff8a2a;
  const emberColor = opts.emberColor ?? 0xffa040;

  const cores: THREE.Mesh[] = [];
  const glows: THREE.Sprite[] = [];
  const lights: THREE.PointLight[] = [];
  const phases = flames.map(() => Math.random() * 10);

  const glowTex = getSoftDot(); // soft radial falloff for additive fire glow
  const spriteMatCache = new Map<number, THREE.SpriteMaterial>();

  flames.forEach((flame, i) => {
    const world = new THREE.Vector3();
    flame.getWorldPosition(world);

    const core = new THREE.Mesh(
      new THREE.ConeGeometry(0.42, 1.0, 8),
      new THREE.MeshBasicMaterial({
        color: 0xfff0b8,
        transparent: true,
        opacity: 0.5,
        blending: THREE.AdditiveBlending,
        depthWrite: false,
      })
    );
    core.position.copy(world);
    core.position.y = world.y - 0.25;
    scene.add(core);
    cores.push(core);

    let mat = spriteMatCache.get(0);
    if (!mat) {
      mat = new THREE.SpriteMaterial({
        map: glowTex,
        color,
        transparent: true,
        opacity: 0.26,
        blending: THREE.AdditiveBlending,
        depthWrite: false,
      });
      spriteMatCache.set(0, mat);
    }
    const glow = new THREE.Sprite(mat.clone());
    glow.material.color.setHex(color);
    glow.position.copy(world);
    glow.scale.setScalar(2.6);
    scene.add(glow);
    glows.push(glow);

    if (opts.withLights !== false && i % 2 === 0) {
      const light = new THREE.PointLight(lightColor, 2.4, 9);
      light.position.copy(world);
      light.position.y += 0.6;
      scene.add(light);
      lights.push(light);
    }
  });

  let emberTimer = 0;

  return {
    update: (time, dt, fx) => {
      flames.forEach((flame, i) => {
        const ph = phases[i];
        const flick = 0.86 + Math.sin(time * 13 + ph) * 0.1 + Math.sin(time * 27 + ph * 2.3) * 0.06;
        flame.scale.set(flick, 0.9 + Math.sin(time * 9 + ph) * 0.16, flick);
        flame.rotation.y += dt * 1.4;

        const core = cores[i];
        if (core) {
          core.scale.set(flick * 1.05, 0.85 + Math.sin(time * 17 + ph) * 0.2, flick * 1.05);
          (core.material as THREE.MeshBasicMaterial).opacity = 0.3 + flick * 0.22;
        }
        const glow = glows[i];
        if (glow) {
          glow.scale.setScalar(2.3 + flick * 0.6);
          (glow.material as THREE.SpriteMaterial).opacity = 0.16 + flick * 0.14;
        }
      });

      lights.forEach((l, i) => {
        l.intensity = 2.1 + Math.sin(time * 11 + (phases[i * 2] || 0)) * 0.55;
      });

      // Rising embers
      if (fx && flames.length) {
        emberTimer -= dt;
        if (emberTimer <= 0) {
          emberTimer = 0.06;
          const f = flames[Math.floor(Math.random() * flames.length)];
          const w = new THREE.Vector3();
          f.getWorldPosition(w);
          fx.spark(w.x, w.y + 0.6, w.z, emberColor, 1, 0.35);
        }
      }
    },
    dispose: () => {
      cores.forEach((c) => {
        c.geometry.dispose();
        (c.material as THREE.Material).dispose();
        scene.remove(c);
      });
      glows.forEach((g) => {
        (g.material as THREE.Material).dispose();
        scene.remove(g);
      });
      lights.forEach((l) => scene.remove(l));
      spriteMatCache.forEach((m) => m.dispose());
    },
  };
}

export interface GodRays {
  update: (time: number, dt: number) => void;
  dispose: () => void;
}

/**
 * Shafts of sunlight falling through the velarium opening — six feathered
 * additive quads that sway and brighten as the "sun" drifts.
 */
export function createGodRays(
  scene: THREE.Object3D,
  opts: { count?: number; color?: number; topY?: number; height?: number; spread?: number } = {}
): GodRays {
  const count = opts.count ?? 3;
  const color = opts.color ?? 0xffe0a8;
  const topY = opts.topY ?? 17;
  const height = opts.height ?? 17;
  const spread = opts.spread ?? 15;
  const tex = getRayTexture();

  const group = new THREE.Group();
  const mats: THREE.MeshBasicMaterial[] = [];
  for (let i = 0; i < count; i++) {
    const mat = new THREE.MeshBasicMaterial({
      map: tex,
      color,
      transparent: true,
      opacity: 0.08,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
      side: THREE.DoubleSide,
      fog: false,
    });
    mats.push(mat);
    const w = 2.4 + Math.random() * 3.2;
    const shaft = new THREE.Mesh(new THREE.PlaneGeometry(w, height), mat);
    const a = (i / count) * Math.PI * 2 + Math.random() * 0.5;
    const r = 4 + Math.random() * spread;
    shaft.position.set(Math.cos(a) * r, topY - height / 2, Math.sin(a) * r);
    shaft.rotation.y = -a;
    shaft.rotation.z = (Math.random() - 0.5) * 0.16;
    shaft.userData.phase = Math.random() * 6.28;
    shaft.userData.baseOpacity = 0.035 + Math.random() * 0.045;
    group.add(shaft);
  }
  scene.add(group);

  return {
    update: (time) => {
      group.rotation.y = time * 0.008;
      group.children.forEach((shaft, i) => {
        const ph = shaft.userData.phase as number;
        const base = shaft.userData.baseOpacity as number;
        (mats[i].opacity as number) = base + Math.sin(time * 0.7 + ph) * base * 0.3;
        shaft.rotation.z = Math.sin(time * 0.35 + ph) * 0.06;
      });
    },
    dispose: () => {
      group.children.forEach((c) => {
        const m = c as THREE.Mesh;
        m.geometry.dispose();
      });
      mats.forEach((m) => m.dispose());
      scene.remove(group);
    },
  };
}

/**
 * A rim light glued to a hero so they always separate from the background —
 * essential on the night and volcanic arenas where the key light is dim.
 */
export function createHeroLight(scene: THREE.Object3D, color: number, intensity: number, distance = 12) {
  const light = new THREE.PointLight(color, intensity, distance);
  light.position.set(0, 4.2, 0);
  scene.add(light);
  return {
    light,
    follow: (x: number, y: number, z: number, pulse = 0) => {
      light.position.set(x, y + 4.2, z);
      light.intensity = intensity * (1 + pulse);
    },
    setColor: (c: number) => light.color.setHex(c),
    dispose: () => scene.remove(light),
  };
}
