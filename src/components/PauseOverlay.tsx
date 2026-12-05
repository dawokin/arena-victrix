import React from 'react';
import {
  Globe,
  LogOut,
  Maximize2,
  Play,
  RotateCcw,
  Settings2,
  Shield,
  Target,
  Trophy,
  Users,
  Volume2,
  VolumeX,
} from 'lucide-react';
import { useTouchEnabled } from './useTouchEnabled';
import { setLang, tr, tw, twText, useT } from '../game/i18n';
import { ArenaRecords } from '../game/records';
import { GameSettings } from '../game/settings';
import { HudSnapshot } from '../game/types';

interface PauseOverlayProps {
  hud: HudSnapshot;
  records: ArenaRecords;
  settings: GameSettings;
  lang: 'en' | 'ru';
  netCode: string | null;
  netMode: 'solo' | 'coop' | 'duel';
  latency: number;
  onSettingsChange: (patch: Partial<GameSettings>) => void;
  onResume: () => void;
  onRestart: () => void;
  onToggleMute: () => void;
  onLeaveNet: () => void;
  onExitToMenu: () => void;
}

function toggleFullscreen(): void {
  if (typeof document === 'undefined') return;
  if (document.fullscreenElement) {
    document.exitFullscreen().catch(() => {});
  } else {
    document.documentElement.requestFullscreen().catch(() => {});
  }
}

function formatClock(sec: number): string {
  const m = Math.floor(sec / 60);
  const s = Math.floor(sec % 60);
  return `${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}`;
}

export const PauseOverlay: React.FC<PauseOverlayProps> = ({
  hud,
  records,
  settings,
  lang,
  netCode,
  netMode,
  latency,
  onSettingsChange,
  onResume,
  onRestart,
  onToggleMute,
  onLeaveNet,
  onExitToMenu,
}) => {
  const t = useT();
  const touchOn = useTouchEnabled();
  return (
    <div className="fixed inset-0 z-40 flex items-center justify-center overflow-y-auto bg-stone-950/80 p-4 backdrop-blur-sm compact:p-2">
      <div className="my-auto w-full max-w-xl rounded-2xl border border-amber-400/40 bg-stone-950/95 p-5 shadow-2xl sm:p-6 compact:max-w-3xl compact:p-3 compact:sm:p-3">
        <div className="mb-4 text-center compact:mb-1.5">
          <div className="mb-2 inline-flex items-center gap-2 rounded-full border border-amber-400/40 bg-amber-500/15 px-3 py-1 text-[11px] font-extrabold uppercase tracking-widest text-amber-300">
            <Shield className="h-3.5 w-3.5" />
            {t('pause.badge')}
          </div>
          <h2 className="font-display text-2xl font-black tracking-imperial text-amber-50 sm:text-3xl compact:text-lg compact:sm:text-lg">
            {t('pause.title')}
          </h2>
          <p className="mx-auto mt-1 max-w-md text-xs leading-relaxed text-stone-400 compact:hidden">
            {t('pause.subtitle')}
          </p>
        </div>

        <div className="mb-4 grid grid-cols-2 gap-2 sm:grid-cols-4 compact:mb-1.5 compact:grid-cols-4 compact:gap-1">
          <PauseStat label={`${t('pause.stat.wave')} ${hud.wave.wave || 1}`} value={tr(hud.wave.title)} tone="text-rose-300" />
          <PauseStat label={t('pause.stat.time')} value={formatClock(hud.elapsedTime)} tone="text-amber-200" />
          <PauseStat label={t('pause.stat.denarii')} value={`${hud.denarii}`} tone="text-amber-300" />
          <PauseStat label={t('pause.stat.streak')} value={`${Math.max(records.bestStreak, hud.killStreak)}`} tone="text-orange-300" />
        </div>

        {/* Options */}
        <div className="mb-4 rounded-xl border border-stone-800 bg-stone-900/80 p-3 compact:mb-1.5 compact:p-1.5">
          <div className="mb-2 flex items-center justify-between compact:mb-1">
            <span className="flex items-center gap-1.5 text-[10px] font-extrabold uppercase tracking-widest text-amber-300">
              <Settings2 className="h-3.5 w-3.5" /> {t('pause.options')}
            </span>
            <button
              onClick={toggleFullscreen}
              className="flex items-center gap-1 rounded-md border border-stone-700 bg-stone-800 px-2 py-0.5 text-[10px] font-bold text-stone-200 transition hover:border-amber-400"
            >
              <Maximize2 className="h-3 w-3" /> {t('pause.fullscreen')}
            </button>
          </div>
          <label className="mb-2 flex items-center gap-3 text-[11px] text-stone-300 compact:mb-1">
            <span className="w-24 shrink-0 font-bold">{t('pause.volume')}</span>
            <input
              type="range"
              min={0}
              max={100}
              value={Math.round(settings.volume * 100)}
              onChange={(e) => onSettingsChange({ volume: Number(e.target.value) / 100 })}
              className="min-w-0 flex-1 accent-amber-400"
            />
            <span className="w-9 shrink-0 text-right font-mono">{Math.round(settings.volume * 100)}%</span>
          </label>
          <div className="grid grid-cols-2 gap-1.5 sm:grid-cols-3 compact:grid-cols-3 compact:gap-1">
            <OptionToggle label={t('pause.shake')} checked={settings.screenShake} onChange={(v) => onSettingsChange({ screenShake: v })} on={t('ui.on')} off={t('ui.off')} />
            <OptionToggle label={t('pause.numbers')} checked={settings.damageNumbers} onChange={(v) => onSettingsChange({ damageNumbers: v })} on={t('ui.on')} off={t('ui.off')} />
            <OptionToggle label={t('pause.shadows')} checked={settings.shadows} onChange={(v) => onSettingsChange({ shadows: v })} on={t('ui.on')} off={t('ui.off')} />
            <OptionToggle label={t('pause.postfx')} checked={settings.graphics === 'high'} onChange={(v) => onSettingsChange({ graphics: v ? 'high' : 'low' })} on={t('ui.on')} off={t('ui.off')} />
            <OptionToggle label={t('pause.gore')} checked={settings.gore} onChange={(v) => onSettingsChange({ gore: v })} on={t('ui.on')} off={t('ui.off')} />
            {touchOn && (
              <OptionToggle label={t('pause.autoattack')} checked={settings.touchAutoAttack} onChange={(v) => onSettingsChange({ touchAutoAttack: v })} on={t('ui.on')} off={t('ui.off')} />
            )}
          </div>
        </div>

        {hud.challenge && (
          <div className="mb-4 rounded-xl border border-stone-800 bg-stone-900/80 p-3 compact:hidden">
            <div className="mb-1 flex items-center justify-between gap-2 text-xs">
              <span className="flex min-w-0 items-center gap-1.5 font-bold text-amber-200">
                <Target className="h-3.5 w-3.5 shrink-0" />
                <span className="truncate">{tw('contract', hud.challenge.id, hud.challenge.title)}</span>
              </span>
              <span className="shrink-0 font-mono text-[11px] text-stone-300">
                {hud.challenge.progress}/{hud.challenge.target}
              </span>
            </div>
            <div className="h-1.5 w-full overflow-hidden rounded-full bg-stone-800">
              <div
                className="h-full rounded-full"
                style={{
                  width: `${Math.min(100, (hud.challenge.progress / Math.max(1, hud.challenge.target)) * 100)}%`,
                  backgroundColor: hud.challenge.accentColor,
                }}
              />
            </div>
            <div className="mt-1 text-[11px] leading-snug text-stone-400">
              {twText('contract', hud.challenge.id, 'desc', hud.challenge.description)} — {t('pause.reward', { r: tr(hud.challenge.rewardLabel) })}
            </div>
          </div>
        )}

        {/* Multiplayer status */}
        {netMode !== 'solo' && netCode && (
          <div className="mb-4 flex flex-wrap items-center justify-between gap-2 rounded-xl border border-cyan-500/30 bg-cyan-950/25 px-3 py-2 text-[11px] text-cyan-100 compact:mb-1.5 compact:py-1">
            <span className="flex min-w-0 items-center gap-1.5 font-bold">
              <Users className="h-3.5 w-3.5 shrink-0" />
              <span className="truncate">{netMode === 'duel' ? t('menu.duel') : t('menu.coop')} • {t('menu.code')}</span>
              <strong className="font-display tracking-[0.25em] text-amber-200">{netCode}</strong>
            </span>
            <span className="flex shrink-0 items-center gap-2">
              <span className={latency < 90 ? 'text-emerald-300' : latency < 180 ? 'text-amber-300' : 'text-rose-300'}>
                {t('pause.net.latency', { ms: latency })}
              </span>
              <button
                onClick={onLeaveNet}
                className="rounded-md border border-stone-700 bg-stone-900 px-2 py-0.5 font-bold text-stone-300 transition hover:border-rose-400 hover:text-rose-300"
              >
                {t('pause.net.leave')}
              </button>
            </span>
          </div>
        )}

        <div className="mb-4 flex items-center justify-between rounded-xl border border-stone-800 bg-stone-900/70 px-3 py-2 compact:mb-1.5 compact:py-1">
          <span className="flex items-center gap-1.5 text-[11px] font-bold uppercase tracking-widest text-stone-400">
            <Globe className="h-3.5 w-3.5" /> {t('pause.language')}
          </span>
          <div className="flex overflow-hidden rounded-lg border border-stone-700">
            {(['en', 'ru'] as const).map((l) => (
              <button
                key={l}
                onClick={() => setLang(l)}
                className={`px-3 py-1 text-[11px] font-black uppercase transition ${
                  lang === l ? 'bg-amber-400 text-stone-950' : 'bg-stone-900 text-stone-400 hover:text-amber-200'
                }`}
              >
                {l}
              </button>
            ))}
          </div>
        </div>

        <div className="mb-5 grid grid-cols-2 gap-2 text-[11px] text-stone-300 sm:grid-cols-3 compact:hidden">
          <QuickKey keys="RMB" text={t('pause.quick.block')} />
          <QuickKey keys="G" text={t('pause.quick.shovegrab')} />
          <QuickKey keys="T" text={t('pause.quick.summon')} />
          <QuickKey keys="F" text={t('pause.quick.berserk')} />
          <QuickKey keys="Q / ⇧" text={t(hud.weaponCombat.grip === 'shield' ? 'pause.quick.bashdash' : 'pause.quick.specialroll')} />
          <QuickKey keys="E / R" text={t('pause.quick.specials')} />
        </div>

        <div className="grid grid-cols-2 gap-2 sm:grid-cols-4 compact:grid-cols-4 compact:gap-1.5">
          <button
            onClick={onResume}
            className="col-span-2 flex items-center justify-center gap-2 rounded-xl border border-amber-300/70 bg-gradient-to-r from-amber-600 via-amber-500 to-yellow-500 px-5 py-3 text-sm font-black tracking-wider text-stone-950 shadow-lg transition hover:brightness-110"
          >
            <Play className="h-4 w-4 fill-current" /> {t('pause.resume')}
          </button>
          <button
            onClick={onExitToMenu}
            className="flex items-center justify-center gap-2 rounded-xl border border-amber-400/60 bg-stone-900 px-3 py-3 text-sm font-bold text-amber-200 transition hover:bg-stone-800"
          >
            <LogOut className="h-4 w-4" /> {tr('Exit to menu')}
          </button>
          <div className="flex gap-2">
            <button
              onClick={onRestart}
              title={t('pause.restart')}
              className="flex flex-1 items-center justify-center gap-2 rounded-xl border border-rose-500/50 bg-stone-900 px-3 py-3 text-sm font-bold text-rose-300 transition hover:bg-stone-800"
            >
              <RotateCcw className="h-4 w-4" />
            </button>
            <button
              onClick={onToggleMute}
              title={t(hud.muted ? 'pause.sound' : 'pause.muted')}
              className="flex flex-1 items-center justify-center gap-2 rounded-xl border border-stone-700 bg-stone-900 px-3 py-3 text-sm font-bold text-stone-300 transition hover:bg-stone-800"
            >
              {hud.muted ? <VolumeX className="h-4 w-4" /> : <Volume2 className="h-4 w-4" />}
            </button>
          </div>
        </div>

        <div className="mt-3 flex flex-wrap items-center justify-center gap-x-1.5 gap-y-0.5 text-center text-[10px] text-stone-500 compact:hidden">
          <Trophy className="h-3 w-3" />
          <span>{t('pause.personalBest')}: {records.bestKills} {tr('kills')} • {formatClock(records.bestTime)} {tr('survived')} • {records.bestRenown} {t('pause.stat.renown')}</span>
        </div>
      </div>
    </div>
  );
};

const PauseStat: React.FC<{ label: string; value: string; tone: string }> = ({ label, value, tone }) => (
  <div className="rounded-xl border border-stone-800 bg-stone-900/80 p-2.5 text-center">
    <div className="truncate text-[9px] font-bold uppercase tracking-wider text-stone-500">{label}</div>
    <div className={`truncate text-base font-black ${tone}`}>{value}</div>
  </div>
);

const OptionToggle: React.FC<{ label: string; checked: boolean; onChange: (v: boolean) => void; on: string; off: string }> = ({
  label,
  checked,
  onChange,
  on,
  off,
}) => (
  <button
    onClick={() => onChange(!checked)}
    className={`flex items-center justify-between gap-1.5 rounded-lg border px-2.5 py-1.5 text-[11px] font-bold transition ${
      checked ? 'border-amber-400/70 bg-amber-500/15 text-amber-100' : 'border-stone-700 bg-stone-900 text-stone-400'
    }`}
  >
    <span className="truncate">{label}</span>
    <span className={`shrink-0 rounded px-1.5 text-[9px] ${checked ? 'bg-amber-400 text-stone-950' : 'bg-stone-700 text-stone-300'}`}>
      {checked ? on : off}
    </span>
  </button>
);

const QuickKey: React.FC<{ keys: string; text: string }> = ({ keys, text }) => (
  <div className="flex items-center gap-1.5 rounded-lg border border-stone-800 bg-stone-900/70 px-2 py-1.5">
    <kbd className="shrink-0 rounded border border-stone-700 bg-stone-800 px-1 py-0.5 font-mono text-[9px] font-bold text-amber-300">
      {keys}
    </kbd>
    <span className="truncate text-[10px]">{text}</span>
  </div>
);
