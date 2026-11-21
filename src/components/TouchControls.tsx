import React, { useCallback, useEffect, useRef, useState } from 'react';
import { Flame, Hand, Shield, Skull, Swords, Users, Wind, Zap } from 'lucide-react';
import { ABILITY_META } from '../game/catalog';
import { arenaAudio } from '../game/audio';
import { tr } from '../game/i18n';
import { HudSnapshot } from '../game/types';
import { StickVector, TouchAction, stickFromDrag, touchInput } from '../game/touchInput';
import { FanSlot, fanLayout, fitFanSizes } from '../game/fanLayout';

/**
 * On-screen controls for phones/tablets: a floating move stick (left), a floating aim stick
 * (right — push it to swing), and action buttons with cooldown dials. Everything talks to
 * `touchInput`; the engine reads it each tick, so this component holds no game logic.
 *
 * Multi-touch is handled with Pointer Events: every finger is tracked by its pointerId, so you
 * can steer, aim and hit a button at the same time.
 */

interface TouchControlsProps {
  hud: HudSnapshot;
  /** The "Auto-attack" setting and its toggle (a small button on the bottom row). */
  autoAttack: boolean;
  onToggleAutoAttack: () => void;
}

/** Pixel radius at which a stick counts as fully pushed (scales a bit with the screen). */
function stickRadius(): number {
  const h = typeof window === 'undefined' ? 400 : window.innerHeight;
  return Math.max(46, Math.min(72, h * 0.15));
}

interface FloatingStickProps {
  className: string;
  style?: React.CSSProperties;
  tint: string;
  /** 'move' draws the always-visible joystick pad (arrows) in its resting spot. */
  variant: 'move' | 'aim';
  onChange: (v: StickVector, active: boolean) => void;
}

/** The four arrow heads drawn on the resting joystick pad (as in the reference screenshot). */
const PadArrows: React.FC<{ color: string }> = ({ color }) => (
  <svg viewBox="0 0 100 100" className="absolute inset-0 h-full w-full">
    <g fill={color} opacity="0.85">
      <path d="M50 14 L62 30 L38 30 Z" />
      <path d="M50 86 L62 70 L38 70 Z" />
      <path d="M14 50 L30 38 L30 62 Z" />
      <path d="M86 50 L70 38 L70 62 Z" />
    </g>
    <circle cx="50" cy="50" r="9" fill={color} opacity="0.55" />
  </svg>
);

/**
 * A stick with a visible resting pad. The pad is where thumbs naturally land, but a touch
 * anywhere in the zone works: the stick re-centres under the finger and returns home on release.
 */
const FloatingStick: React.FC<FloatingStickProps> = ({ className, style, tint, variant, onChange }) => {
  const zoneRef = useRef<HTMLDivElement | null>(null);
  const baseRef = useRef<HTMLDivElement | null>(null);
  const knobRef = useRef<HTMLDivElement | null>(null);
  const pointer = useRef<{ id: number; ox: number; oy: number } | null>(null);
  const [shown, setShown] = useState(false);

  const place = useCallback((ox: number, oy: number) => {
    const zone = zoneRef.current;
    const base = baseRef.current;
    if (!zone || !base) return;
    const rect = zone.getBoundingClientRect();
    base.style.left = `${ox - rect.left}px`;
    base.style.top = `${oy - rect.top}px`;
  }, []);

  const release = useCallback(() => {
    pointer.current = null;
    setShown(false);
    if (knobRef.current) knobRef.current.style.transform = 'translate(-50%, -50%)';
    onChange({ x: 0, z: 0, magnitude: 0 }, false);
  }, [onChange]);

  // A stick must never stay "held" when it unmounts or the app goes to the background.
  useEffect(() => {
    const onHide = () => release();
    document.addEventListener('visibilitychange', onHide);
    window.addEventListener('blur', onHide);
    return () => {
      document.removeEventListener('visibilitychange', onHide);
      window.removeEventListener('blur', onHide);
      onChange({ x: 0, z: 0, magnitude: 0 }, false);
    };
  }, [release, onChange]);

  const onDown = (e: React.PointerEvent<HTMLDivElement>): void => {
    if (pointer.current) return;
    e.preventDefault();
    arenaAudio.unlock();
    (e.currentTarget as HTMLDivElement).setPointerCapture(e.pointerId);
    pointer.current = { id: e.pointerId, ox: e.clientX, oy: e.clientY };
    setShown(true);
    requestAnimationFrame(() => place(e.clientX, e.clientY));
    onChange({ x: 0, z: 0, magnitude: 0 }, true);
  };

  const onMove = (e: React.PointerEvent<HTMLDivElement>): void => {
    const p = pointer.current;
    if (!p || p.id !== e.pointerId) return;
    e.preventDefault();
    const radius = stickRadius();
    const dx = e.clientX - p.ox;
    const dy = e.clientY - p.oy;
    const v = stickFromDrag(dx, dy, radius);
    const len = Math.hypot(dx, dy) || 1;
    const clamped = Math.min(len, radius);
    if (knobRef.current) {
      knobRef.current.style.transform = `translate(calc(-50% + ${(dx / len) * clamped}px), calc(-50% + ${(dy / len) * clamped}px))`;
    }
    onChange(v, true);
  };

  const onUp = (e: React.PointerEvent<HTMLDivElement>): void => {
    const p = pointer.current;
    if (!p || p.id !== e.pointerId) return;
    release();
  };

  const radius = stickRadius();
  return (
    <div
      ref={zoneRef}
      className={className}
      style={{ touchAction: 'none', ...style }}
      onPointerDown={onDown}
      onPointerMove={onMove}
      onPointerUp={onUp}
      onPointerCancel={onUp}
      onContextMenu={(e) => e.preventDefault()}
    >
      {/* Active stick under the finger */}
      <div
        ref={baseRef}
        className="pointer-events-none absolute rounded-full"
        style={{
          width: radius * 2,
          height: radius * 2,
          transform: 'translate(-50%, -50%)',
          border: `2px solid ${tint}`,
          background: `radial-gradient(circle, ${tint}30 0%, ${tint}14 70%)`,
          opacity: shown ? 1 : 0,
          transition: 'opacity 90ms',
        }}
      >
        <div
          ref={knobRef}
          className="absolute left-1/2 top-1/2 rounded-full"
          style={{
            width: radius * 0.85,
            height: radius * 0.85,
            transform: 'translate(-50%, -50%)',
            background: `radial-gradient(circle at 35% 30%, ${tint}ee, ${tint}88)`,
            boxShadow: `0 0 14px ${tint}77`,
          }}
        />
      </div>

      {/* Resting pad: always visible so a new player sees where the stick lives. */}
      {!shown && variant === 'move' && (
        <div
          className="pointer-events-none absolute rounded-full"
          style={{
            left: 14,
            bottom: 14,
            width: radius * 2,
            height: radius * 2,
            border: `2px solid ${tint}88`,
            background: `radial-gradient(circle, ${tint}30 0%, ${tint}12 75%)`,
            boxShadow: `inset 0 0 18px ${tint}22`,
          }}
        >
          <PadArrows color={tint} />
        </div>
      )}
      {!shown && variant === 'aim' && (
        <div
          className="pointer-events-none absolute rounded-full"
          style={{
            right: 10,
            bottom: 14,
            width: radius * 1.5,
            height: radius * 1.5,
            border: `1.5px dashed ${tint}66`,
            background: `${tint}0d`,
          }}
        />
      )}
    </div>
  );
};

interface TouchButtonProps {
  label: string;
  icon?: React.ReactNode;
  color: string;
  size: string;
  style?: React.CSSProperties;
  /** Seconds left / total — draws a dial that empties as the cooldown runs out. */
  cooldown?: number;
  cooldownMax?: number;
  /** Glows when the action is ready/active. */
  glow?: boolean;
  disabled?: boolean;
  /** Clickable but shown dim (a toggle that is switched off). */
  off?: boolean;
  badge?: string;
  onDown?: () => void;
  onUp?: () => void;
}

const TouchButton: React.FC<TouchButtonProps> = ({
  label,
  icon,
  color,
  size,
  style,
  cooldown = 0,
  cooldownMax = 1,
  glow,
  disabled,
  off,
  badge,
  onDown,
  onUp,
}) => {
  const [pressed, setPressed] = useState(false);
  const ptr = useRef<number | null>(null);
  const frac = cooldownMax > 0 ? Math.max(0, Math.min(1, cooldown / cooldownMax)) : 0;
  const cooling = cooldown > 0.05;

  const down = (e: React.PointerEvent<HTMLButtonElement>): void => {
    if (disabled || ptr.current !== null) return;
    e.preventDefault();
    e.stopPropagation();
    arenaAudio.unlock();
    (e.currentTarget as HTMLButtonElement).setPointerCapture(e.pointerId);
    ptr.current = e.pointerId;
    setPressed(true);
    onDown?.();
  };
  const up = (e: React.PointerEvent<HTMLButtonElement>): void => {
    if (ptr.current !== e.pointerId) return;
    e.preventDefault();
    ptr.current = null;
    setPressed(false);
    onUp?.();
  };

  // If the button disappears mid-press (phase change) make sure a held action is released.
  useEffect(
    () => () => {
      if (ptr.current !== null) onUp?.();
    },
    // eslint-disable-next-line react-hooks/exhaustive-deps
    []
  );

  return (
    <button
      type="button"
      aria-label={label}
      onPointerDown={down}
      onPointerUp={up}
      onPointerCancel={up}
      onContextMenu={(e) => e.preventDefault()}
      className="absolute flex select-none flex-col items-center justify-center rounded-full"
      style={{
        width: size,
        height: size,
        touchAction: 'none',
        border: `2px solid ${disabled ? '#57534e' : off ? '#78716c' : color}`,
        background: pressed ? `${color}66` : 'rgba(12,10,8,0.62)',
        color: disabled || off ? '#a8a29e' : '#fef3c7',
        boxShadow: glow ? `0 0 16px ${color}aa, inset 0 0 10px ${color}55` : '0 2px 10px rgba(0,0,0,0.5)',
        transform: pressed ? 'scale(0.93)' : 'scale(1)',
        transition: 'transform 60ms, background 60ms',
        opacity: disabled ? 0.55 : off ? 0.75 : 1,
        WebkitTapHighlightColor: 'transparent',
        ...style,
      }}
    >
      {/* cooldown dial */}
      {cooling && (
        <span
          className="pointer-events-none absolute inset-0 rounded-full"
          style={{ background: `conic-gradient(rgba(0,0,0,0.72) ${frac * 360}deg, transparent 0deg)` }}
        />
      )}
      <span className="pointer-events-none relative flex flex-col items-center leading-none">
        {icon}
        <span className="mt-0.5 text-[9px] font-extrabold uppercase tracking-wide">{label}</span>
      </span>
      {cooling && (
        <span className="pointer-events-none absolute text-[13px] font-black text-white drop-shadow">
          {cooldown >= 10 ? Math.ceil(cooldown) : cooldown.toFixed(1)}
        </span>
      )}
      {badge && (
        <span className="pointer-events-none absolute -right-0.5 -top-0.5 rounded-full bg-amber-500 px-1 text-[10px] font-black text-stone-950">
          {badge}
        </span>
      )}
    </button>
  );
};

/** Current viewport size, kept up to date on rotation / resize. */
function useViewport(): { w: number; h: number } {
  const read = () => ({ w: window.innerWidth, h: window.innerHeight });
  const [vp, setVp] = useState(read);
  useEffect(() => {
    const on = () => setVp(read());
    window.addEventListener('resize', on);
    window.addEventListener('orientationchange', on);
    return () => {
      window.removeEventListener('resize', on);
      window.removeEventListener('orientationchange', on);
    };
  }, []);
  return vp;
}

export const TouchControls: React.FC<TouchControlsProps> = ({ hud, autoAttack, onToggleAutoAttack }) => {
  const playing = hud.phase === 'playing';
  const vp = useViewport();

  // Letting go of everything the moment the fight is not live avoids a stuck stick on resume.
  useEffect(() => {
    if (!playing) touchInput.reset();
  }, [playing]);

  const setMove = useCallback((v: StickVector) => touchInput.setMove(v), []);
  const setAim = useCallback((v: StickVector, active: boolean) => touchInput.setAim(v, active), []);
  const tap = (a: TouchAction) => () => touchInput.press(a);

  if (!playing) return null;

  const eId = hud.abilitySlots.e;
  const rId = hud.abilitySlots.r;
  const eMeta = eId ? ABILITY_META[eId] : null;
  const rMeta = rId ? ABILITY_META[rId] : null;
  const cd = hud.cooldowns;
  const rageReady = hud.rage >= hud.rageMax && !hud.berserkActive && !hud.exhausted;

  // The combat fan around the ATTACK button (see fanLayout.ts):
  //   inner arc  — block, dash, strike (the first ability);
  //   outer arc  — grab, bash, summon, [second ability], rage;
  //   bottom row — auto-attack toggle, weapon swap, finisher (boss only).
  const innerIds = ['block', 'dash', 'strike'];
  const outerIds = ['grab', 'bash', 'summon', ...(rMeta ? ['ability2'] : []), 'rage'];
  const rowIds = ['auto', ...(hud.unlockedWeapons.length > 1 ? ['weapon'] : []), ...(hud.finisher ? ['finish'] : [])];
  const sizes = fitFanSizes(vp.w, vp.h, innerIds, outerIds, rowIds);
  const layout = fanLayout(sizes, innerIds, outerIds, rowIds);
  const slot = (id: string): FanSlot => {
    const all = [...layout.inner, ...layout.outer, ...layout.row];
    return all.find((x) => x.id === id) as FanSlot;
  };
  const at = (id: string): { size: string; style: React.CSSProperties } => {
    const sl = slot(id);
    return { size: `${sl.size}px`, style: { right: sl.right, bottom: sl.bottom } };
  };

  const block = at('block');
  const dash = at('dash');
  const strike = at('strike');
  const grab = at('grab');
  const bash = at('bash');
  const summon = at('summon');
  const rage = at('rage');
  const auto = at('auto');

  return (
    <div
      className="fixed inset-0 z-[40]"
      style={{ touchAction: 'none', pointerEvents: 'none' }}
      onContextMenu={(e) => e.preventDefault()}
    >
      {/* Left half: the joystick (a visible pad; touch anywhere here to steer). Nothing else lives on the left. */}
      <FloatingStick
        className="pointer-events-auto absolute bottom-0 left-0"
        style={{ width: '38%', height: '76%' }}
        tint="#f5d28a"
        variant="move"
        onChange={setMove}
      />
      {/* Between the joystick and the fan: manual aim */}
      <FloatingStick
        className="pointer-events-auto absolute bottom-0"
        style={{ left: '40%', right: layout.width + 4, height: '76%' }}
        tint="#f87171"
        variant="aim"
        onChange={setAim}
      />

      {/* The fan is anchored to the bottom-right corner (inside the safe area). */}
      <div
        className="pointer-events-none absolute"
        style={{ right: 'env(safe-area-inset-right)', bottom: 'env(safe-area-inset-bottom)', width: layout.width, height: layout.height }}
      >
        <div className="pointer-events-auto">
          {/* ATTACK — big, in the corner (hold = keep swinging when auto-attack is on) */}
          <TouchButton
            label={tr('Attack')}
            icon={<Swords className="h-8 w-8" />}
            color="#f87171"
            size={`${layout.attack.size}px`}
            style={{ right: layout.attack.right, bottom: layout.attack.bottom }}
            onDown={() => touchInput.setHeld('attack', true)}
            onUp={() => touchInput.setHeld('attack', false)}
          />

          {/* INNER ARC: block · dash · strike */}
          <TouchButton
            label={tr('Block')}
            icon={<Shield className="h-5 w-5" />}
            color="#60a5fa"
            size={block.size}
            style={block.style}
            glow={hud.blocking}
            onDown={() => touchInput.setHeld('block', true)}
            onUp={() => touchInput.setHeld('block', false)}
          />
          <TouchButton
            label={tr('Dash')}
            icon={<Wind className="h-5 w-5" />}
            color="#38bdf8"
            size={dash.size}
            style={dash.style}
            cooldown={hud.dashCharges > 0 ? 0 : cd.dash}
            cooldownMax={cd.dashMax}
            badge={hud.dashMaxCharges > 1 ? String(hud.dashCharges) : undefined}
            onDown={tap('dash')}
          />
          {eMeta ? (
            <TouchButton
              label={tr(eMeta.shortLabel)}
              icon={<Zap className="h-5 w-5" />}
              color={eMeta.color}
              size={strike.size}
              style={strike.style}
              cooldown={cd.abilityE}
              cooldownMax={cd.abilityEMax}
              glow={cd.abilityE <= 0.05}
              onDown={tap('ability_e')}
            />
          ) : (
            <TouchButton label={tr('Strike')} color="#57534e" size={strike.size} style={strike.style} disabled />
          )}

          {/* OUTER ARC: grab · bash · summon · (second ability) · rage */}
          <TouchButton
            label={tr('Grab')}
            icon={<Hand className="h-4 w-4" />}
            color="#f59e0b"
            size={grab.size}
            style={grab.style}
            cooldown={hud.grabCooldown}
            cooldownMax={hud.grabCooldownMax}
            glow={Boolean(hud.grabbing)}
            onDown={() => touchInput.setHeld('grab', true)}
            onUp={() => touchInput.setHeld('grab', false)}
          />
          <TouchButton
            label={hud.weaponCombat.specialShort || tr('Bash')}
            icon={<Swords className="h-4 w-4" />}
            color="#fbbf24"
            size={bash.size}
            style={bash.style}
            cooldown={cd.bash}
            cooldownMax={cd.bashMax}
            onDown={tap('special')}
          />
          <TouchButton
            label={tr('Summon')}
            icon={<Users className="h-4 w-4" />}
            color="#d946ef"
            size={summon.size}
            style={summon.style}
            glow={Boolean(hud.summonPrompt?.affordable)}
            disabled={!hud.summonPrompt}
            onDown={tap('summon')}
          />
          {rMeta && (
            <TouchButton
              label={tr(rMeta.shortLabel)}
              icon={<Zap className="h-4 w-4" />}
              color={rMeta.color}
              size={at('ability2').size}
              style={at('ability2').style}
              cooldown={cd.abilityR}
              cooldownMax={cd.abilityRMax}
              glow={cd.abilityR <= 0.05}
              onDown={tap('ability_r')}
            />
          )}
          <TouchButton
            label={tr('Rage')}
            icon={<Flame className="h-4 w-4" />}
            color="#ef4444"
            size={rage.size}
            style={rage.style}
            glow={rageReady || hud.berserkActive}
            disabled={!rageReady}
            onDown={tap('berserk')}
          />

          {/* BOTTOM ROW: a small, isolated auto-attack toggle (away from the fighting buttons) */}
          <TouchButton
            label="AUTO"
            color="#f59e0b"
            size={auto.size}
            style={auto.style}
            glow={autoAttack}
            off={!autoAttack}
            onDown={onToggleAutoAttack}
          />
          {hud.unlockedWeapons.length > 1 && (
            <TouchButton
              label={tr('Weapon')}
              icon={<Swords className="h-4 w-4" />}
              color="#a8a29e"
              size={at('weapon').size}
              style={at('weapon').style}
              onDown={tap('weapon_next')}
            />
          )}
          {/* The Finish button exists only while a weakened boss can be (almost) finished:
              it shows up as you close in, and lights up once the execution is in reach. */}
          {hud.finisher && (
            <TouchButton
              label={tr('Finish')}
              icon={<Skull className="h-4 w-4" />}
              color="#fde047"
              size={at('finish').size}
              style={at('finish').style}
              glow={hud.finisher.inRange}
              off={!hud.finisher.inRange}
              onDown={tap('finisher')}
            />
          )}
        </div>
      </div>
    </div>
  );
};

export default TouchControls;
