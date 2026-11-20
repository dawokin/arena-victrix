import * as THREE from 'three';
import { EffectComposer } from 'three/examples/jsm/postprocessing/EffectComposer.js';
import { OutputPass } from 'three/examples/jsm/postprocessing/OutputPass.js';
import { RenderPass } from 'three/examples/jsm/postprocessing/RenderPass.js';
import { ShaderPass } from 'three/examples/jsm/postprocessing/ShaderPass.js';
import { UnrealBloomPass } from 'three/examples/jsm/postprocessing/UnrealBloomPass.js';

export type GraphicsQuality = 'high' | 'low';

/** Per-location colour grade. All bloom values are deliberately conservative. */
export interface GradePreset {
  tint: THREE.Color;
  tintStrength: number;
  bloomStrength: number;
  bloomThreshold: number;
  bloomRadius: number;
  vignette: number;
  grain: number;
  saturation: number;
  contrast: number;
  scanline: number;
}

/**
 * Sanity limits. UnrealBloomPass thresholds operate in LINEAR HDR space, where
 * sunlit sand easily exceeds 1.0. A low threshold blooms the entire floor into
 * a white haze — this cap guarantees bloom only affects emissive highlights.
 */
export const MIN_BLOOM_THRESHOLD = 0.8;
export const MAX_BLOOM_STRENGTH = 0.5;

export const DEFAULT_GRADE: GradePreset = {
  tint: new THREE.Color(0xffb066),
  tintStrength: 0.035,
  bloomStrength: 0.22,
  bloomThreshold: 1.28,
  bloomRadius: 0.42,
  vignette: 0.95,
  grain: 0.025,
  saturation: 1.04,
  contrast: 1.03,
  scanline: 0,
};

/** Pure helper: merge a location preset with defaults and enforce safe limits. */
export function resolveGrade(g: Partial<GradePreset> = {}): GradePreset {
  const merged = { ...DEFAULT_GRADE, ...g };
  return {
    ...merged,
    bloomStrength: Math.max(0, Math.min(MAX_BLOOM_STRENGTH, merged.bloomStrength)),
    bloomThreshold: Math.max(MIN_BLOOM_THRESHOLD, merged.bloomThreshold),
    bloomRadius: Math.max(0, Math.min(1, merged.bloomRadius)),
    tintStrength: Math.max(0, Math.min(0.08, merged.tintStrength)),
    grain: Math.max(0, Math.min(0.08, merged.grain)),
    saturation: Math.max(0.7, Math.min(1.4, merged.saturation)),
    contrast: Math.max(0.9, Math.min(1.4, merged.contrast)),
  };
}

/** Pure helper: impact flares may never blow the scene out. */
export function bloomForImpact(base: number, punch: number): number {
  return Math.min(MAX_BLOOM_STRENGTH, Math.max(0, base) + Math.max(0, punch) * 0.1);
}

const GradeShader = {
  uniforms: {
    tDiffuse: { value: null as THREE.Texture | null },
    uTime: { value: 0 },
    uTint: { value: new THREE.Color(0xffb066) },
    uTintStrength: { value: 0.035 },
    uVignette: { value: 0.95 },
    uGrain: { value: 0.025 },
    uSaturation: { value: 1.04 },
    uContrast: { value: 1.03 },
    uHurt: { value: 0 },
  },
  vertexShader: /* glsl */ `
    varying vec2 vUv;
    void main() {
      vUv = uv;
      gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
    }
  `,
  fragmentShader: /* glsl */ `
    uniform sampler2D tDiffuse;
    uniform float uTime;
    uniform vec3 uTint;
    uniform float uTintStrength;
    uniform float uVignette;
    uniform float uGrain;
    uniform float uSaturation;
    uniform float uContrast;
    uniform float uHurt;
    varying vec2 vUv;

    float hash(vec2 p) {
      return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
    }

    void main() {
      vec2 uv = vUv;
      if (uHurt > 0.001) {
        vec2 c = uv - 0.5;
        uv = 0.5 + c * (1.0 - uHurt * 0.018 * (1.0 - length(c)));
      }
      vec4 tex = texture2D(tDiffuse, clamp(uv, 0.0005, 0.9995));
      vec3 col = tex.rgb;

      float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));

      // Gentle highlight shoulder: stops sunlit sand / additive FX from
      // clipping to flat white, while keeping midtones untouched.
      float shoulder = max(0.0, lum - 0.82);
      col *= 1.0 / (1.0 + shoulder * 1.25);

      // Subtle damage tint (never a full-screen wash).
      col = mix(col, vec3(lum * 1.08, lum * 0.48, lum * 0.42), uHurt * 0.28);

      lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
      col = mix(vec3(lum), col, uSaturation);
      col = (col - 0.5) * uContrast + 0.5;

      col = mix(col, col * uTint * 1.12, uTintStrength * smoothstep(0.3, 1.0, lum));
      col = mix(col, col * vec3(0.9, 0.95, 1.04), uTintStrength * 0.5 * (1.0 - smoothstep(0.0, 0.4, lum)));

      // Lift deep shadows so a dark location never becomes a black screen.
      float shadowLift = 1.0 - smoothstep(0.015, 0.14, lum);
      col += vec3(0.052, 0.056, 0.064) * shadowLift;

      vec2 d = (vUv - 0.5) * vec2(1.02, 1.0);
      float vig = smoothstep(1.02, 0.34, length(d) * min(uVignette, 0.95));
      col *= mix(1.0, vig, 0.46);

      float g = hash(vUv * vec2(1024.0, 768.0) + fract(uTime) * 91.7) - 0.5;
      col += g * uGrain;

      // Hard safety ceiling: no pixel may be pushed into pure-white bloom.
      col = min(col, vec3(1.12));
      gl_FragColor = vec4(max(col, 0.0), tex.a);
    }
  `,
};

export interface GraphicsPipeline {
  readonly composer: EffectComposer;
  setQuality: (q: GraphicsQuality) => void;
  setGrade: (g: Partial<GradePreset>) => void;
  setHurt: (amount: number) => void;
  punch: (amount: number) => void;
  resize: (w: number, h: number) => void;
  render: (dt: number) => void;
  dispose: () => void;
}

/** Render → MSAA → restrained bloom → filmic grade → output (ACES). */
export function createGraphicsPipeline(
  renderer: THREE.WebGLRenderer,
  scene: THREE.Scene,
  camera: THREE.Camera,
  quality: GraphicsQuality
): GraphicsPipeline {
  const size = renderer.getSize(new THREE.Vector2());
  const w = Math.max(2, size.x);
  const h = Math.max(2, size.y);

  const target = new THREE.WebGLRenderTarget(w, h, {
    type: THREE.HalfFloatType,
    samples: 4,
    colorSpace: THREE.LinearSRGBColorSpace,
  });
  const composer = new EffectComposer(renderer, target);
  composer.addPass(new RenderPass(scene, camera));

  const initial = resolveGrade();
  const bloom = new UnrealBloomPass(
    new THREE.Vector2(w, h),
    initial.bloomStrength,
    initial.bloomThreshold,
    initial.bloomRadius
  );
  composer.addPass(bloom);

  const grade = new ShaderPass(GradeShader);
  composer.addPass(grade);
  composer.addPass(new OutputPass());

  let active = quality === 'high';
  let time = 0;
  let hurt = 0;
  let punchAmount = 0;
  let baseBloom = initial.bloomStrength;

  return {
    composer,
    setQuality: (q) => {
      active = q === 'high';
    },
    setGrade: (g) => {
      const merged = resolveGrade(g);
      baseBloom = merged.bloomStrength;
      bloom.strength = merged.bloomStrength;
      bloom.threshold = merged.bloomThreshold;
      bloom.radius = merged.bloomRadius;
      const u = grade.uniforms;
      (u.uTint.value as THREE.Color).copy(merged.tint);
      u.uTintStrength.value = merged.tintStrength;
      u.uVignette.value = merged.vignette;
      u.uGrain.value = merged.grain;
      u.uSaturation.value = merged.saturation;
      u.uContrast.value = merged.contrast;
    },
    setHurt: (amount) => {
      hurt = Math.max(0, Math.min(0.7, amount));
    },
    punch: (amount) => {
      punchAmount = Math.max(punchAmount, Math.min(1, amount));
    },
    resize: (nw, nh) => {
      const ww = Math.max(2, nw);
      const hh = Math.max(2, nh);
      composer.setSize(ww, hh);
      bloom.setSize(ww, hh);
    },
    render: (dt) => {
      time += dt;
      hurt = Math.max(0, hurt - dt * 3.2);
      punchAmount = Math.max(0, punchAmount - dt * 5.0);
      grade.uniforms.uTime.value = time;
      grade.uniforms.uHurt.value = hurt;
      bloom.strength = bloomForImpact(baseBloom, punchAmount);
      if (active) composer.render(dt);
      else renderer.render(scene, camera);
    },
    dispose: () => {
      composer.dispose?.();
      target.dispose();
      bloom.dispose?.();
      grade.dispose?.();
    },
  };
}

/**
 * Cinematic grade per location. Thresholds stay high because the sand is lit
 * in linear HDR; only fire, sparks and emissive effects should bloom.
 */
export const GRADE_PRESETS: Record<string, Partial<GradePreset>> = {
  colosseum: {
    tint: new THREE.Color(0xffb066),
    tintStrength: 0.03,
    bloomStrength: 0.22,
    bloomThreshold: 1.3,
    bloomRadius: 0.4,
    saturation: 1.04,
    contrast: 1.03,
    vignette: 0.95,
    grain: 0.022,
  },
  carthage: {
    tint: new THREE.Color(0xff9a4a),
    tintStrength: 0.04,
    bloomStrength: 0.25,
    bloomThreshold: 1.2,
    bloomRadius: 0.44,
    saturation: 1.08,
    contrast: 1.05,
    vignette: 1.0,
    grain: 0.028,
  },
  germania: {
    tint: new THREE.Color(0x7fb0ff),
    tintStrength: 0.045,
    bloomStrength: 0.34,
    bloomThreshold: 0.95,
    bloomRadius: 0.5,
    saturation: 0.98,
    contrast: 1.1,
    vignette: 1.1,
    grain: 0.03,
  },
  danube: {
    tint: new THREE.Color(0xbfe4ff),
    tintStrength: 0.04,
    bloomStrength: 0.24,
    bloomThreshold: 1.15,
    bloomRadius: 0.42,
    saturation: 0.94,
    contrast: 1.04,
    vignette: 0.98,
    grain: 0.024,
  },
  pompeii: {
    tint: new THREE.Color(0xff5a2a),
    tintStrength: 0.05,
    bloomStrength: 0.4,
    bloomThreshold: 0.82,
    bloomRadius: 0.5,
    saturation: 1.1,
    contrast: 1.08,
    vignette: 1.08,
    grain: 0.032,
  },
};
