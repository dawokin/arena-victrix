/**
 * Touch controls for phones and tablets (the Android build).
 *
 * The on-screen widgets (src/components/TouchControls.tsx) write into this module; the game
 * engine and the co-op client read from it every tick. Keeping the state here, free of React
 * and Three.js, means both the host and the guest share one implementation and it is testable.
 *
 * Layout (landscape, twin-stick):
 *  - LEFT stick  = move (analog).
 *  - RIGHT stick = aim; holding it past ATTACK_THRESHOLD swings continuously, so "aim" and
 *    "attack" are one gesture. When it is released the gladiator simply faces where he walks.
 *  - Buttons     = block (hold), dash, abilities E/R, weapon special, grab/shove (hold), rage…
 *
 * The camera never rotates, so screen-up is world −Z and screen-right is world +X.
 */

export type TouchAction =
  | 'dash'
  | 'ability_e'
  | 'ability_r'
  | 'special'
  | 'shove'
  | 'berserk'
  | 'finisher'
  | 'summon'
  | 'weapon_next';

export type TouchHeld = 'block' | 'grab' | 'attack';

/** Fraction of the stick radius that is ignored (thumb jitter). */
export const STICK_DEADZONE = 0.14;
/** The aim stick must be pushed this far (0..1) before it swings the weapon. */
export const ATTACK_THRESHOLD = 0.35;
/** How far ahead of the gladiator (world units) the aim point sits while aiming. */
export const AIM_DISTANCE = 8;
/** With no aim stick, an attack turns toward the nearest enemy within this distance. */
export const AIM_ASSIST_RANGE = 9;
/** Queued button presses older than this (ms) are dropped (e.g. tapped while paused). */
export const ACTION_TTL_MS = 350;

export interface StickVector {
  /** Unit direction in world space (x = right, z = down the screen); 0,0 inside the deadzone. */
  x: number;
  z: number;
  /** 0..1 after the deadzone is removed. */
  magnitude: number;
}

const ZERO_STICK: StickVector = { x: 0, z: 0, magnitude: 0 };

/**
 * Turns a drag offset (pixels from the stick's centre) into a direction + strength.
 * `radius` is the distance at which the stick is fully pushed.
 */
export function stickFromDrag(dx: number, dy: number, radius: number, deadzone = STICK_DEADZONE): StickVector {
  const len = Math.hypot(dx, dy);
  if (radius <= 0 || len < 1e-6) return { ...ZERO_STICK };
  const raw = Math.min(1, len / radius);
  if (raw <= deadzone) return { ...ZERO_STICK };
  const magnitude = (raw - deadzone) / (1 - deadzone);
  return { x: dx / len, z: dy / len, magnitude };
}

/** True when the aim stick is pushed far enough to attack. */
export function isAttackAim(magnitude: number): boolean {
  return magnitude >= ATTACK_THRESHOLD;
}

/** Unit direction (world x/z) to the nearest target within `range`, or null when none is close. */
export function nearestTargetDir(
  px: number,
  pz: number,
  targets: readonly { x: number; z: number }[],
  range: number = AIM_ASSIST_RANGE
): { x: number; z: number } | null {
  let best: { x: number; z: number; d: number } | null = null;
  for (const t of targets) {
    const dx = t.x - px;
    const dz = t.z - pz;
    const d = Math.hypot(dx, dz);
    if (d > range || d < 1e-6) continue;
    if (!best || d < best.d) best = { x: dx / d, z: dz / d, d };
  }
  return best ? { x: best.x, z: best.z } : null;
}

export interface TouchAttackInput {
  /** Setting: keep swinging while the button / aim stick is held. */
  autoAttack: boolean;
  /** Attack button is down this tick. */
  attackHeld: boolean;
  /** Attack button was down on the previous tick. */
  prevAttackHeld: boolean;
  /** Aim stick is pushed past the attack threshold. */
  stickAttacking: boolean;
}

/**
 * What the attack controls mean this tick:
 *  - `swingNow`: a fresh tap on the attack button → exactly one swing (always, in either mode);
 *  - `hold`: keep swinging every time the cooldown allows — ONLY with auto-attack on.
 * With auto-attack off nothing swings unless the player taps the button.
 */
export function touchAttackIntent(i: TouchAttackInput): { swingNow: boolean; hold: boolean } {
  return {
    swingNow: i.attackHeld && !i.prevAttackHeld,
    hold: i.autoAttack && (i.attackHeld || i.stickAttacking),
  };
}

/** Walking speed factor for an analog stick: gentle pushes walk slowly, never below a creep. */
export function walkFactor(magnitude: number): number {
  if (magnitude <= 0) return 0;
  return Math.max(0.4, Math.min(1, magnitude));
}

interface QueuedAction {
  action: TouchAction;
  at: number;
}

type Listener = () => void;

export class TouchInput {
  /** True once the touch UI is active (a touch device, or forced for testing). */
  enabled = false;
  move: StickVector = { ...ZERO_STICK };
  aim: StickVector & { active: boolean } = { ...ZERO_STICK, active: false };
  held: Record<TouchHeld, boolean> = { block: false, grab: false, attack: false };
  /** Mirrors the "Auto-attack" setting (set by the app) so the engine and the co-op client agree. */
  autoAttack = true;

  private queue: QueuedAction[] = [];
  private listeners = new Set<Listener>();

  setEnabled(on: boolean): void {
    if (this.enabled === on) return;
    this.enabled = on;
    if (!on) this.reset();
    for (const l of this.listeners) l();
  }

  /** Subscribe to enable/disable changes (used by React's useSyncExternalStore). */
  subscribe(l: Listener): () => void {
    this.listeners.add(l);
    return () => this.listeners.delete(l);
  }

  setMove(v: StickVector): void {
    this.move = { x: v.x, z: v.z, magnitude: v.magnitude };
  }

  setAim(v: StickVector, active: boolean): void {
    this.aim = { x: v.x, z: v.z, magnitude: v.magnitude, active };
  }

  setHeld(which: TouchHeld, down: boolean): void {
    this.held[which] = down;
  }

  /** A one-shot button press (dash, ability, …). */
  press(action: TouchAction, now: number = performance.now()): void {
    this.queue.push({ action, at: now });
    if (this.queue.length > 24) this.queue.shift();
  }

  /** Returns and clears the fresh presses; stale ones (older than ACTION_TTL_MS) are discarded. */
  drain(now: number = performance.now()): TouchAction[] {
    const out = this.queue.filter((q) => now - q.at <= ACTION_TTL_MS).map((q) => q.action);
    this.queue = [];
    return out;
  }

  /** Releases every control (finger lifted / app backgrounded / menu opened). */
  reset(): void {
    this.move = { ...ZERO_STICK };
    this.aim = { ...ZERO_STICK, active: false };
    this.held = { block: false, grab: false, attack: false };
    this.queue = [];
  }

  /** True while the player is steering with the left stick. */
  get moving(): boolean {
    return this.enabled && this.move.magnitude > 0;
  }

  /** True while the right stick is pushed far enough to swing. */
  get attacking(): boolean {
    return this.enabled && this.aim.active && isAttackAim(this.aim.magnitude);
  }
}

/** The one shared instance (engine, co-op client and the React overlay all use it). */
export const touchInput = new TouchInput();

/* ------------------------------------------------------------------ */
/* Device detection                                                     */
/* ------------------------------------------------------------------ */

/** A phone/tablet whose primary pointer is a finger. Can be forced with ?touch=1 / ?touch=0. */
export function detectTouchDevice(): boolean {
  if (typeof window === 'undefined') return false;
  try {
    const forced = new URLSearchParams(window.location.search).get('touch');
    if (forced === '1') return true;
    if (forced === '0') return false;
  } catch {
    // ignore malformed URLs
  }
  const cap = (window as unknown as { Capacitor?: { isNativePlatform?: () => boolean } }).Capacitor;
  if (cap?.isNativePlatform?.()) return true;
  const coarse = typeof window.matchMedia === 'function' && window.matchMedia('(pointer: coarse)').matches;
  const noHover = typeof window.matchMedia === 'function' && window.matchMedia('(hover: none)').matches;
  return coarse && noHover && (navigator.maxTouchPoints ?? 0) > 0;
}

/** Small screens get cheaper rendering by default. */
export function detectMobileDevice(): boolean {
  return detectTouchDevice();
}
