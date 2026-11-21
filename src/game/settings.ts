import { detectMobileDevice } from './touchInput';
export interface GameSettings {
  volume: number; // 0..1
  screenShake: boolean;
  damageNumbers: boolean;
  shadows: boolean;
  /** Post-processing chain: bloom, split-tone grade, vignette, grain. */
  graphics: GraphicsQuality;
  /** Blood sprays and stains on the sand. */
  gore: boolean;
  /**
   * Touch controls: with auto-attack ON the weapon keeps swinging while the attack button or the
   * aim stick is held. OFF = one swing per tap, nothing attacks by itself.
   */
  touchAutoAttack: boolean;
}

const STORAGE_KEY = 'arena-victrix-settings-v1';

import type { GraphicsQuality } from './graphics';

export const DEFAULT_SETTINGS: GameSettings = {
  volume: 0.8,
  screenShake: true,
  damageNumbers: true,
  shadows: true,
  graphics: 'high',
  gore: true,
  touchAutoAttack: true,
};

/** Phones start on cheaper rendering (no shadow maps, no post-processing); players can raise it. */
export function defaultSettingsForDevice(): GameSettings {
  if (detectMobileDevice()) return { ...DEFAULT_SETTINGS, graphics: 'low', shadows: false };
  return { ...DEFAULT_SETTINGS };
}

export function loadSettings(): GameSettings {
  if (typeof window === 'undefined') return { ...DEFAULT_SETTINGS };
  try {
    const raw = window.localStorage.getItem(STORAGE_KEY);
    if (!raw) return defaultSettingsForDevice();
    const parsed = JSON.parse(raw) as Partial<GameSettings>;
    return {
      volume: Math.max(0, Math.min(1, Number(parsed.volume ?? DEFAULT_SETTINGS.volume))),
      screenShake: parsed.screenShake ?? DEFAULT_SETTINGS.screenShake,
      damageNumbers: parsed.damageNumbers ?? DEFAULT_SETTINGS.damageNumbers,
      shadows: parsed.shadows ?? DEFAULT_SETTINGS.shadows,
      graphics: parsed.graphics === 'low' ? 'low' : 'high',
      gore: parsed.gore ?? DEFAULT_SETTINGS.gore,
      touchAutoAttack: parsed.touchAutoAttack ?? DEFAULT_SETTINGS.touchAutoAttack,
    };
  } catch {
    return { ...DEFAULT_SETTINGS };
  }
}

export function saveSettings(settings: GameSettings): void {
  try {
    window.localStorage.setItem(STORAGE_KEY, JSON.stringify(settings));
  } catch {
    // Private mode or blocked storage: settings stay in memory for this session.
  }
}
