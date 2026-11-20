import React, { useCallback, useEffect, useRef, useState } from 'react';
import { Flame, Hand, Shield, Skull, Swords, Users, Wind, Zap } from 'lucide-react';
import { ABILITY_META } from '../game/catalog';
import { arenaAudio } from '../game/audio';
import { tr } from '../game/i18n';
import { HudSnapshot } from '../game/types';
import { StickVector, TouchAction, stickFromDrag, touchInput } from '../game/touchInput';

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
  onChange: (v: StickVector, active: boolean) => void;
}

/** A stick that appears wherever the thumb lands inside its zone. */
const FloatingStick: React.FC<FloatingStickProps> = ({ className, style, tint, onChange }) => {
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
    // Place the base after the state flush so the element exists.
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
      <div
        ref={baseRef}
        className="pointer-events-none absolute rounded-full"
        style={{
          width: radius * 2,
          height: radius * 2,
          transform: 'translate(-50%, -50%)',
          border: `2px solid ${tint}`,
          background: `radial-gradient(circle, ${tint}22 0%, ${tint}0d 70%)`,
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
      {/* A faint hint where the stick will appear, so a new player finds it. */}
      {!shown && (
        <div
          className="pointer-events-none absolute rounded-full"
          style={{
            left: '50%',
            bottom: '18%',
            width: radius * 1.6,
            height: radius * 1.6,
            transform: 'translateX(-50%)',
            border: `1.5px dashed ${tint}55`,
            background: `${tint}0a`,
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
        border: `2px solid ${disabled ? '#57534e' : color}`,
        background: pressed ? `${color}66` : 'rgba(12,10,8,0.62)',
        color: disabled ? '#78716c' : '#fef3c7',
        boxShadow: glow ? `0 0 16px ${color}aa, inset 0 0 10px ${color}55` : '0 2px 10px rgba(0,0,0,0.5)',
        transform: pressed ? 'scale(0.93)' : 'scale(1)',
        transition: 'transform 60ms, background 60ms',
        opacity: disabled ? 0.55 : 1,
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

export const TouchControls: React.FC<TouchControlsProps> = ({ hud }) => {
  const playing = hud.phase === 'playing';

  // Letting go of everything the moment the fight is not live avoids a stuck stick on resume.
  useEffect(() => {
    if (!playing) touchInput.reset();
  }, [playing]);

  const setMove = useCallback((v: StickVector) => touchInput.setMove(v), []);
  const setAim = useCallback((v: StickVector, active: boolean) => touchInput.setAim(v, active), []);
  const tap = (a: TouchAction) => () => touchInput.press(a);

  if (!playing) return null;

  const S = 'clamp(50px, 14vh, 70px)'; // primary button
  const s = 'clamp(40px, 11vh, 54px)'; // secondary button
  const gap = 10;
  const eId = hud.abilitySlots.e;
  const rId = hud.abilitySlots.r;
  const eMeta = eId ? ABILITY_META[eId] : null;
  const rMeta = rId ? ABILITY_META[rId] : null;
  const cd = hud.cooldowns;
  const rageReady = hud.rage >= hud.rageMax && !hud.berserkActive && !hud.exhausted;

  // The primary 2×2 grid hugs the bottom-right corner; the aim stick owns the space to its left.
  const gridRight = 14;
  const gridBottom = 14;

  return (
    <div
      className="fixed inset-0 z-[40]"
      style={{ touchAction: 'none', pointerEvents: 'none', paddingBottom: 'env(safe-area-inset-bottom)' }}
      onContextMenu={(e) => e.preventDefault()}
    >
      {/* Left half: move stick */}
      <FloatingStick
        className="pointer-events-auto absolute bottom-0 left-0"
        style={{ width: '40%', height: '72%' }}
        tint="#f5d28a"
        onChange={setMove}
      />
      {/* Right: aim / attack stick (leaves room for the buttons) */}
      <FloatingStick
        className="pointer-events-auto absolute bottom-0"
        style={{ left: '42%', right: `calc(2 * ${S} + ${gridRight + gap * 2}px)`, height: '72%' }}
        tint="#f87171"
        onChange={setAim}
      />

      {/* Primary buttons (2×2) */}
      <div className="pointer-events-none absolute" style={{ right: gridRight, bottom: gridBottom, width: `calc(2 * ${S} + ${gap}px)`, height: `calc(2 * ${S} + ${gap}px)` }}>
        <div className="pointer-events-auto">
          <TouchButton
            label={tr('Block')}
            icon={<Shield className="h-5 w-5" />}
            color="#60a5fa"
            size={S}
            style={{ right: 0, bottom: 0 }}
            glow={hud.blocking}
            onDown={() => touchInput.setHeld('block', true)}
            onUp={() => touchInput.setHeld('block', false)}
          />
          <TouchButton
            label={tr('Dash')}
            icon={<Wind className="h-5 w-5" />}
            color="#38bdf8"
            size={S}
            style={{ right: `calc(${S} + ${gap}px)`, bottom: 0 }}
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
              size={S}
              style={{ right: 0, bottom: `calc(${S} + ${gap}px)` }}
              cooldown={cd.abilityE}
              cooldownMax={cd.abilityEMax}
              glow={cd.abilityE <= 0.05}
              onDown={tap('ability_e')}
            />
          ) : (
            <TouchButton label="E" color="#57534e" size={S} disabled style={{ right: 0, bottom: `calc(${S} + ${gap}px)` }} />
          )}
          {rMeta ? (
            <TouchButton
              label={tr(rMeta.shortLabel)}
              icon={<Zap className="h-5 w-5" />}
              color={rMeta.color}
              size={S}
              style={{ right: `calc(${S} + ${gap}px)`, bottom: `calc(${S} + ${gap}px)` }}
              cooldown={cd.abilityR}
              cooldownMax={cd.abilityRMax}
              glow={cd.abilityR <= 0.05}
              onDown={tap('ability_r')}
            />
          ) : (
            <TouchButton label="R" color="#57534e" size={S} disabled style={{ right: `calc(${S} + ${gap}px)`, bottom: `calc(${S} + ${gap}px)` }} />
          )}
        </div>
      </div>

      {/* Secondary column along the right edge */}
      <div className="pointer-events-none absolute" style={{ right: 12, top: '22%', width: s, height: `calc(5 * (${s} + 8px))` }}>
        <div className="pointer-events-auto">
          <TouchButton
            label={hud.weaponCombat.specialShort || tr('Special')}
            icon={<Swords className="h-4 w-4" />}
            color="#fbbf24"
            size={s}
            style={{ right: 0, top: 0 }}
            cooldown={cd.bash}
            cooldownMax={cd.bashMax}
            onDown={tap('special')}
          />
          <TouchButton
            label={tr('Grab')}
            icon={<Hand className="h-4 w-4" />}
            color="#f59e0b"
            size={s}
            style={{ right: 0, top: `calc(${s} + 8px)` }}
            cooldown={hud.grabCooldown}
            cooldownMax={hud.grabCooldownMax}
            glow={Boolean(hud.grabbing)}
            onDown={() => touchInput.setHeld('grab', true)}
            onUp={() => touchInput.setHeld('grab', false)}
          />
          <TouchButton
            label={tr('Rage')}
            icon={<Flame className="h-4 w-4" />}
            color="#ef4444"
            size={s}
            style={{ right: 0, top: `calc(2 * (${s} + 8px))` }}
            glow={rageReady || hud.berserkActive}
            disabled={!rageReady}
            onDown={tap('berserk')}
          />
          <TouchButton
            label={tr('Summon')}
            icon={<Users className="h-4 w-4" />}
            color="#d946ef"
            size={s}
            style={{ right: 0, top: `calc(3 * (${s} + 8px))` }}
            glow={Boolean(hud.summonPrompt?.affordable)}
            disabled={!hud.summonPrompt}
            onDown={tap('summon')}
          />
          {hud.boss ? (
            <TouchButton
              label={tr('Finish')}
              icon={<Skull className="h-4 w-4" />}
              color="#fde047"
              size={s}
              style={{ right: 0, top: `calc(4 * (${s} + 8px))` }}
              onDown={tap('finisher')}
            />
          ) : hud.unlockedWeapons.length > 1 ? (
            <TouchButton
              label={tr('Weapon')}
              icon={<Swords className="h-4 w-4" />}
              color="#a8a29e"
              size={s}
              style={{ right: 0, top: `calc(4 * (${s} + 8px))` }}
              onDown={tap('weapon_next')}
            />
          ) : null}
        </div>
      </div>
    </div>
  );
};

export default TouchControls;
