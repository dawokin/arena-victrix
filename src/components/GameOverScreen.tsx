import React from 'react';
import { Crown, Flame, LogOut, Skull, Swords, Target, Trophy } from 'lucide-react';
import { tr, useT } from '../game/i18n';
import { MetaSave } from '../game/meta';
import { DuelState } from '../game/net';
import { ArenaRecords } from '../game/records';
import { localizedWaveTitle } from '../game/i18n';
import { toRoman } from '../game/waves';
import { getLang } from '../game/i18n';
import { getLocation } from '../game/locations';
import { LOCATION_ART } from './LocationPicker';
import { HudSnapshot } from '../game/types';

interface GameOverScreenProps {
  hud: HudSnapshot;
  records: ArenaRecords;
  meta: MetaSave;
  duel: DuelState | null;
  isGuest: boolean;
  onOpenBarracks: () => void;
  onStart: () => void;
  onLeave: () => void;
  onExitToMenu: () => void;
}

function formatClock(sec: number): string {
  const m = Math.floor(sec / 60);
  const s = Math.floor(sec % 60);
  return `${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}`;
}

export const GameOverScreen: React.FC<GameOverScreenProps> = ({
  hud,
  records,
  meta,
  duel,
  isGuest,
  onOpenBarracks,
  onStart,
  onLeave,
  onExitToMenu,
}) => {
  const t = useT();
  const isDuel = Boolean(duel);
  const duelWon = duel ? duel.winsHost >= duel.winsGuest : false;

  return (
    <div className="fixed inset-0 z-30 flex items-center justify-center bg-stone-950/82 p-4 backdrop-blur-sm compact:p-2">
      <div
        className={`w-full max-w-2xl rounded-2xl border bg-stone-950/95 p-6 shadow-2xl compact:max-w-3xl compact:p-3 ${
          isDuel && duelWon ? 'border-amber-400/50' : 'border-rose-500/40'
        }`}
      >
        <div className="mb-3 flex flex-wrap items-center justify-between gap-2 compact:mb-1">
          <span
            className={`inline-flex items-center gap-2 rounded-full border px-3 py-1 text-xs font-extrabold uppercase tracking-imperial ${
              isDuel && duelWon
                ? 'border-amber-400/50 bg-amber-500/15 text-amber-200'
                : 'border-rose-400/40 bg-rose-500/15 text-rose-300'
            }`}
          >
            {isDuel ? <Swords className="h-3.5 w-3.5" /> : <Skull className="h-3.5 w-3.5" />}
            {isDuel ? (duelWon ? tr('Duel won') : tr('Duel lost')) : t('over.badge')}
          </span>
          {!isDuel && (
            <span className="inline-flex items-center gap-2 rounded-full border border-amber-400/50 bg-amber-500/15 px-3 py-1 text-xs font-black text-amber-200">
              <Trophy className="h-3.5 w-3.5" />
              {t('over.banked', { n: hud.runLaurels.toLocaleString() })}
            </span>
          )}
        </div>

        {!isDuel && (
          <div className="relative mb-3 h-20 overflow-hidden rounded-xl border border-stone-800 compact:mb-1 compact:h-10">
            <img
              src={LOCATION_ART[getLocation(hud.locationId).id]}
              alt=""
              className="absolute inset-0 h-full w-full object-cover opacity-70"
              draggable={false}
            />
            <div className="absolute inset-0 bg-gradient-to-r from-stone-950/95 via-stone-950/60 to-transparent" />
            <div className="relative flex h-full flex-col justify-center px-4">
              <div
                className="font-display text-lg font-black tracking-imperial"
                style={{ color: getLocation(hud.locationId).accent }}
              >
                {getLocation(hud.locationId).name[getLang()]}
              </div>
              <div className="text-[11px] font-bold text-stone-300">
                {hud.locationConquered
                  ? t('loc.conquered')
                  : t('loc.goal', { w: hud.locationGoal })}{' '}
                • {t('loc.laurels', { l: getLocation(hud.locationId).laurelMult.toFixed(1) })}
              </div>
            </div>
          </div>
        )}

        <h2 className="font-display mb-1 text-3xl font-black tracking-imperial text-amber-50 compact:text-xl">
          {isDuel ? (duelWon ? t('duel.victory') : t('duel.defeat')) : t('over.title')}
        </h2>
        <p className="mb-4 text-xs text-stone-400 compact:mb-1.5">
          {isDuel && duel
            ? t('duel.score', { a: duel.winsHost, b: duel.winsGuest })
            : t('over.fell', {
                w: toRoman(Math.max(1, hud.wave.wave)),
                t: localizedWaveTitle(Math.max(1, hud.wave.wave), hud.wave.title),
                time: formatClock(hud.elapsedTime),
                l: hud.level,
                r: hud.renown.toLocaleString(),
              })}
        </p>

        <div className="mb-4 grid grid-cols-2 gap-2.5 text-left sm:grid-cols-4 compact:mb-1.5 compact:grid-cols-4 compact:gap-1">
          <Stat label={isDuel ? t('over.stat.level') : t('over.stat.wave')} value={isDuel ? `${hud.level}` : toRoman(Math.max(1, hud.wave.wave))} color="text-rose-300" />
          <Stat label={t('over.stat.slain')} value={`${hud.kills}`} color="text-amber-300" />
          <Stat label={t('over.stat.bosses')} value={`${hud.bossKills}`} color="text-orange-300" />
          <Stat label={t('over.stat.backstabs')} value={`${hud.backstabs}`} color="text-pink-300" />
          <Stat label={t('over.stat.parries')} value={`${hud.greenCounters}`} color="text-emerald-400" />
          <Stat label={t('over.stat.contracts')} value={`${hud.contractsCompleted}`} color="text-yellow-300" />
          <Stat label={t('over.stat.tossed')} value={`${hud.spectatorsTossed}`} color="text-purple-300" />
          <Stat label={t('over.stat.denarii')} value={`${hud.denarii}`} color="text-amber-200" />
        </div>

        {!isDuel && (
          <div className="mb-4 flex flex-wrap items-center justify-between gap-2 rounded-xl border border-amber-500/25 bg-amber-500/10 px-3 py-2 text-[11px] text-amber-200 compact:mb-1.5 compact:py-1">
            <span className="flex items-center gap-1.5">
              <Flame className="h-3.5 w-3.5" />
              <strong className="font-display tracking-imperial">{t('menu.laurels')}:</strong>{' '}
              {meta.laurels.toLocaleString()}
            </span>
            <span className="text-stone-400">
              {t('over.best')}: {t('menu.bestWave')} {toRoman(Math.max(1, meta.bestWave))} •{' '}
              {records.bestKills} {t('over.stat.slain').toLowerCase()} • {meta.bossesSlain}{' '}
              {t('menu.bosses').toLowerCase()} • {records.runs} {t('menu.runs').toLowerCase()}
            </span>
          </div>
        )}

        <div className="flex flex-col gap-2 sm:flex-row compact:flex-row compact:gap-1.5">
          {!isDuel && (
            <button
              onClick={onOpenBarracks}
              className="flex flex-1 items-center justify-center gap-2 rounded-xl border border-amber-300/70 bg-gradient-to-r from-amber-600 via-amber-500 to-yellow-500 py-3 font-display text-sm font-black tracking-imperial text-stone-950 shadow-lg transition hover:brightness-110 compact:py-1.5 compact:text-xs"
            >
              <Crown className="h-4 w-4" /> {t('over.spend')}
            </button>
          )}
          <button
            onClick={onExitToMenu}
            className="flex items-center justify-center gap-2 rounded-xl border border-stone-600 bg-stone-900 px-5 py-3 text-sm font-bold text-amber-200 transition hover:border-amber-400 compact:px-3 compact:py-1.5 compact:text-xs"
          >
            <LogOut className="h-4 w-4" /> {tr('Exit to menu')}
          </button>
          <button
            onClick={onStart}
            className="flex items-center justify-center gap-2 rounded-xl border border-stone-600 bg-stone-900 px-5 py-3 text-sm font-bold text-stone-200 transition hover:border-amber-400 hover:text-amber-200 compact:px-3 compact:py-1.5 compact:text-xs"
          >
            <Target className="h-4 w-4" /> {isDuel ? t('duel.rematch') : t('over.again')}
          </button>
          <button
            onClick={onLeave}
            className="flex items-center justify-center gap-2 rounded-xl border border-stone-700 bg-stone-950 px-5 py-3 text-sm font-bold text-stone-400 transition hover:border-amber-400 hover:text-amber-200 compact:px-3 compact:py-1.5 compact:text-xs"
          >
            <LogOut className="h-4 w-4" /> {isGuest ? t('pause.net.leave') : t('menu.back')}
          </button>
        </div>
      </div>
    </div>
  );
};

const Stat: React.FC<{ label: string; value: string; color: string }> = ({ label, value, color }) => (
  <div className="rounded-xl border border-stone-800 bg-stone-900/80 p-2.5 compact:p-1.5">
    <div className="text-[10px] font-bold uppercase tracking-wider text-stone-400">{label}</div>
    <div className={`font-display text-xl font-black ${color}`}>{value}</div>
  </div>
);
