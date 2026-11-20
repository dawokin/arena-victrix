import React from 'react';
import {
  Coins,
  Flame,
  Hand,
  LogOut,
  Pause,
  Shield,
  Sparkles,
  Swords,
  Target,
  Trophy,
  Users,
  Volume2,
  VolumeX,
  Wifi,
  Wind,
  Zap,
} from 'lucide-react';
import { ABILITY_META, WEAPONS } from '../game/catalog';
import { localizeLabel, tr, tw, twText, useT } from '../game/i18n';
import { DuelState } from '../game/net';
import { AFFIXES, localizedWaveTitleSafe, toRoman } from '../game/waves';
import { getLang } from '../game/i18n';
import { getLocation } from '../game/locations';
import { FloatingLabel, HudSnapshot, WeaponId } from '../game/types';

export interface NetInfo {
  role: 'host' | 'guest';
  latency: number;
  code: string;
}

interface HudOverlayProps {
  hud: HudSnapshot;
  floatingLabels: FloatingLabel[];
  duel: DuelState | null;
  netInfo: NetInfo | null;
  onToggleMouseMode: () => void;
  onSelectWeapon: (id: WeaponId) => void;
  onTriggerAbility: (key: 'bash' | 'dash' | 'e' | 'r' | 'shove' | 'berserk' | 'summon') => void;
  onToggleMute: () => void;
  onPause: () => void;
  onExitToMenu: () => void;
}


function formatClock(sec: number): string {
  const m = Math.floor(sec / 60);
  const s = Math.floor(sec % 60);
  return `${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}`;
}

export const HudOverlay: React.FC<HudOverlayProps> = ({
  hud,
  floatingLabels,
  onToggleMouseMode,
  onSelectWeapon,
  onTriggerAbility,
  onToggleMute,
  onPause,
  onExitToMenu,
  duel,
  netInfo,
}) => {
  const t = useT();
  const hpPct = Math.max(0, Math.min(100, (hud.hp / Math.max(1, hud.maxHp)) * 100));
  const xpPct = Math.max(0, Math.min(100, (hud.xp / Math.max(1, hud.xpToNext)) * 100));
  const activeWeapon = WEAPONS[hud.equippedWeapon];
  const grip = hud.weaponCombat.grip;
  const hasShield = grip === 'shield';
  const isSpear = hud.weaponCombat.mobility === 'spear_charge';

  return (
    <div className="pointer-events-none fixed inset-0 z-10 overflow-hidden">
      {/* Floating World-Space Combat Text */}
      {floatingLabels.map((lbl) => (
        <div
          key={lbl.id}
          className={`animate-float-up pointer-events-none absolute font-extrabold tracking-wide drop-shadow-[0_2px_4px_rgba(0,0,0,0.95)] ${
            lbl.large ? 'text-lg' : 'text-sm'
          } whitespace-nowrap`}
          style={{
            left: lbl.screenX + ((lbl.id * 17) % 21) - 10,
            top: lbl.screenY + ((lbl.id * 11) % 13) - 6,
            color: lbl.color,
          }}
        >
          {localizeLabel(lbl.text)}
        </div>
      ))}

      {/* RAMPAGE combo meter — the escalating "one more kill" hook */}
      {hud.phase === 'playing' && hud.killStreak >= 2 && (
        <RampageMeter
          streak={hud.killStreak}
          mult={hud.renownMultiplier}
          combo={hud.combo}
          rankName={hud.combo.tierId ? t(`combo.${hud.combo.tierId}`) : t('combo.title')}
          killsLabel={t('combo.kills')}
        />
      )}

      {/* Hover Grab Hint Tag */}
      {hud.phase === 'playing' && hud.hoverTarget && !hud.grabbing && (
        <div
          className="pointer-events-none absolute -translate-x-1/2 -translate-y-full max-w-[260px] truncate whitespace-nowrap rounded-full border border-amber-400/70 bg-stone-950/95 px-2.5 py-1 text-[11px] font-bold text-amber-200 shadow-lg"
          style={{ left: hud.hoverTarget.screenX, top: hud.hoverTarget.screenY - 6 }}
        >
          {tr(
            hud.hoverTarget.targetType === 'spectator'
              ? !hud.hoverTarget.inRange
                ? `${hud.hoverTarget.label} — move closer (${hud.hoverTarget.distance.toFixed(1)}m)`
                : hud.hoverTarget.affordable
                ? `${hud.hoverTarget.label} — ${hud.hoverTarget.cost}◎ • Click: lands beside you • Drag: place`
                : `${hud.hoverTarget.label} — need ${hud.hoverTarget.cost}◎ (you have ${hud.denarii})`
              : hud.hoverTarget.inRange
              ? `${hud.hoverTarget.label} — [G] shove • hold [G] / Alt+Click: grab`
              : `${hud.hoverTarget.label} — too far to grab (${hud.hoverTarget.distance.toFixed(1)}m)`
          )}
        </div>
      )}

      {/* TOP-LEFT: Player Vitals, Threat Clock, Weapons */}
      <div className="pointer-events-auto absolute top-3 left-3 flex max-h-[calc(100vh-110px)] w-[min(320px,28vw)] min-w-[248px] flex-col gap-2 overflow-y-auto pr-0.5">
        <div className="rounded-xl border border-amber-500/30 bg-stone-950/80 p-3 shadow-2xl backdrop-blur-md">
          {/* Level + Wave + Timer */}
          <div className="mb-2 flex items-center justify-between gap-2">
            <div className="flex min-w-0 items-center gap-2">
              <span className="flex h-8 w-8 flex-col items-center justify-center rounded-lg border border-amber-400/60 bg-amber-500/20 text-[9px] font-black leading-none text-amber-300">
                LV
                <span className="text-xs">{hud.level}</span>
              </span>
              <div className="min-w-0">
                <div className="truncate font-display text-xs font-bold uppercase tracking-imperial text-amber-100">
                  {duel
                    ? `${t('hud.round')} ${duel.round} • ${t('hud.wins')} ${duel.winsHost}:${duel.winsGuest}`
                    : `${t('hud.wave')} ${toRoman(Math.max(1, hud.wave.wave))} • ${localizedWaveTitleSafe(
                        Math.max(1, hud.wave.wave),
                        tr(hud.wave.title)
                      )}`}
                </div>
                <div className="truncate text-[11px] text-stone-400">
                  {duel ? (
                    <span className={duel.winsHost === 1 || duel.winsGuest === 1 ? 'text-amber-300' : ''}>
                      {duel.winsHost === 1 || duel.winsGuest === 1 ? t('hud.matchPoint') : t('menu.duel.desc')}
                    </span>
                  ) : (
                    <>
                      {formatClock(hud.elapsedTime)} • {t('hud.alive', { a: hud.wave.alive })} •{' '}
                      {t('hud.left', { l: hud.wave.budgetLeft })} • {t('hud.cap', { c: hud.wave.maxAlive })}
                    </>
                  )}
                </div>
              </div>
            </div>
            <button
              onClick={onToggleMute}
              title={hud.muted ? 'Unmute Audio' : 'Mute Audio'}
              className="rounded-lg border border-stone-700 bg-stone-900/80 p-1.5 text-stone-300 hover:border-amber-500/50 hover:text-amber-300"
            >
              {hud.muted ? <VolumeX className="h-4 w-4" /> : <Volume2 className="h-4 w-4" />}
            </button>
          </div>

          {/* Wave timer */}
          <div className="mb-1.5">
            <div className="mb-0.5 flex justify-between text-[10px] font-bold text-stone-400">
              <span className="uppercase tracking-widest text-amber-300/90">
                {t(`kind.${hud.wave.kind}`)} —{' '}
                {hud.boss
                  ? t('hud.bossAlive')
                  : t('hud.nextWaveIn', { s: Math.ceil(hud.wave.timeLeft) })}
              </span>
              {!duel && (
                <span
                  className="flex items-center gap-1 rounded px-1.5 py-px font-black"
                  style={{
                    color: getLocation(hud.locationId).accent,
                    backgroundColor: `${getLocation(hud.locationId).accent}1a`,
                  }}
                  title={getLocation(hud.locationId).gimmick[getLang()]}
                >
                  {getLocation(hud.locationId).name[getLang()]} •{' '}
                  {hud.locationConquered
                    ? t('hud.conquered')
                    : t('hud.conquest', {
                        w: Math.min(Math.max(0, hud.wave.wave - 1), hud.locationGoal),
                        g: hud.locationGoal,
                      })}
                </span>
              )}
              {netInfo && (
                <span
                  className={`flex items-center gap-1 ${
                    netInfo.latency < 90
                      ? 'text-emerald-300'
                      : netInfo.latency < 180
                      ? 'text-amber-300'
                      : 'text-rose-300'
                  }`}
                  title={`${t('menu.code')}: ${netInfo.code}`}
                >
                  <Wifi className="h-3 w-3" />
                  {tr(netInfo.role === 'host' ? 'HOST' : 'GUEST')} {netInfo.latency}ms
                </span>
              )}
              {hud.reviveCharges > 0 && (
                <span className="flex items-center gap-1 text-orange-300">
                  <Flame className="h-3 w-3" /> {t('hud.phoenix')} ×{hud.reviveCharges}
                </span>
              )}
            </div>
            <div className="h-1 w-full overflow-hidden rounded-full bg-stone-900">
              <div
                className={`h-full rounded-full transition-all duration-200 ${
                  hud.wave.kind === 'boss' ? 'bg-rose-500' : 'bg-amber-500/80'
                }`}
                style={{ width: `${(hud.wave.timeLeft / Math.max(1, hud.wave.duration)) * 100}%` }}
              />
            </div>
          </div>

          {/* HP Bar */}
          <div className="mb-1.5">
            <div className="mb-0.5 flex justify-between text-[11px] font-bold">
              <span className="text-rose-300">
                {t('hud.health')}
                {hud.regenPerSec > 0 && (
                  <span className="ml-1 text-emerald-400">+{hud.regenPerSec.toFixed(2)}/s</span>
                )}
              </span>
              <span className="text-amber-100">
                {hud.hp} / {hud.maxHp}
              </span>
            </div>
            <div className="h-3 w-full overflow-hidden rounded-full border border-stone-700 bg-stone-900">
              <div
                className="h-full bg-gradient-to-r from-rose-600 via-red-500 to-amber-500 transition-all duration-150"
                style={{ width: `${hpPct}%` }}
              />
            </div>
          </div>

          {/* XP / Glory Bar */}
          <div className="mb-2">
            <div className="mb-0.5 flex justify-between text-[10px] font-semibold text-stone-400">
              <span>{t('hud.glory')}</span>
              <span>
                {hud.xp} / {hud.xpToNext}
              </span>
            </div>
            <div className="h-1.5 w-full overflow-hidden rounded-full bg-stone-900">
              <div
                className="h-full bg-gradient-to-r from-amber-400 to-yellow-300 transition-all duration-150"
                style={{ width: `${xpPct}%` }}
              />
            </div>
          </div>

          {/* Denarii & Allies — wrap instead of colliding on narrow panels */}
          <div className="mb-1.5 flex flex-wrap items-center justify-between gap-x-3 gap-y-0.5 text-[10px]">
            <span className="flex shrink-0 items-center gap-1 font-extrabold text-amber-300">
              <Coins className="h-3 w-3" /> {hud.denarii} {t('hud.denarii')}
              {hud.summonDiscountActive && (
                <span className="rounded bg-emerald-500/20 px-1 text-[9px] text-emerald-300">-50%</span>
              )}
            </span>
            <span className="flex shrink-0 items-center gap-1 text-stone-400">
              <Users className="h-3 w-3 text-purple-300" />
              {t('hud.allies')} <strong className="text-purple-200">{hud.activeConscripts}</strong>
              {hud.rallyActive && <span className="text-fuchsia-300">• {t('hud.rallied')}</span>}
            </span>
          </div>

          {/* Rage / Berserk */}
          <div className="mb-2">
            <div className="mb-0.5 flex items-center justify-between gap-2 text-[10px] font-bold">
              <span className={`shrink-0 ${hud.berserkActive ? 'animate-pulse text-rose-300' : 'text-rose-400'}`}>
                {hud.berserkActive
                  ? `${t('hud.berserk')} ${hud.berserkTimer.toFixed(1)}s`
                  : hud.exhausted
                  ? t('hud.exhausted')
                  : t('hud.rage')}
              </span>
              <span className={`truncate text-right ${hud.rage >= hud.rageMax && !hud.berserkActive ? 'text-rose-300' : 'text-stone-400'}`}>
                {hud.berserkActive
                  ? t('hud.shieldDown')
                  : hud.rage >= hud.rageMax
                  ? t('hud.rage.ready')
                  : `${Math.round(hud.rage)} / ${hud.rageMax}`}
              </span>
            </div>
            <div className="h-1.5 w-full overflow-hidden rounded-full bg-stone-900">
              <div
                className={`h-full transition-all duration-150 ${
                  hud.berserkActive
                    ? 'bg-gradient-to-r from-rose-500 to-orange-400'
                    : hud.rage >= hud.rageMax
                    ? 'animate-pulse bg-gradient-to-r from-rose-600 to-rose-400'
                    : 'bg-gradient-to-r from-rose-900 to-rose-500'
                }`}
                style={{
                  width: `${
                    hud.berserkActive
                      ? (hud.berserkTimer / Math.max(0.1, hud.berserkDuration)) * 100
                      : (hud.rage / Math.max(1, hud.rageMax)) * 100
                  }%`,
                }}
              />
            </div>
          </div>

          {/* Compact stat grid: fixed columns, truncated labels, no collisions */}
          <div className="grid grid-cols-2 gap-x-3 gap-y-0.5 border-t border-stone-800/90 pt-1.5 text-[10px]">
            <span className="truncate whitespace-nowrap text-amber-300">
              <Flame className="mr-0.5 inline h-3 w-3 text-orange-400" />
              {t('hud.crowd')} {hud.crowdFavor}%
            </span>
            <span className="truncate whitespace-nowrap text-yellow-200">
              <Trophy className="mr-0.5 inline h-3 w-3 text-yellow-400" />
              {hud.renown.toLocaleString()} {t('hud.renown')}
            </span>
            <span className="truncate whitespace-nowrap text-stone-300">
              {t('hud.kills')} <strong className="text-white">{hud.kills}</strong>
            </span>
            <span className="truncate whitespace-nowrap text-pink-300">
              {t('hud.backstabs')} <strong>{hud.backstabs}</strong>
            </span>
            <span className="truncate whitespace-nowrap text-emerald-400">
              {t('hud.parries')} <strong>{hud.greenCounters}</strong>
            </span>
            <span className="truncate whitespace-nowrap text-purple-300">
              {t('hud.tossed')} <strong>{hud.spectatorsTossed}</strong>
            </span>
            <span className="truncate whitespace-nowrap text-orange-300">
              ×{hud.renownMultiplier} • {hud.killStreak} {t('hud.streak')}
            </span>
            <span className="truncate whitespace-nowrap text-amber-200/90" title={t('hud.laurelsIfFall')}>
              {t('hud.laurelsIfFall')}: <strong className="text-amber-300">{hud.runLaurels.toLocaleString()}</strong>
            </span>
          </div>
        </div>

        {/* Unlocked Weapon Switcher */}
        <div className="rounded-xl border border-amber-500/25 bg-stone-950/75 px-2.5 py-2 backdrop-blur-md">
          <div className="mb-1 flex items-center justify-between text-[10px] font-bold uppercase tracking-wider text-stone-400">
            <span>{t("hud.armory")} ({tw("weapon", activeWeapon.id, activeWeapon.name)})</span>
            <span className="text-amber-300/90">{t("hud.rank", { r: hud.weaponRanks[hud.equippedWeapon] || 1 })}</span>
          </div>
          <div className="flex flex-wrap gap-1.5">
            {hud.unlockedWeapons.map((wId, idx) => {
              const def = WEAPONS[wId];
              const active = hud.equippedWeapon === wId;
              return (
                <button
                  key={wId}
                  title={`${twText('weapon', wId, 'desc', def.description)}\n${twText(
                    'weapon',
                    wId,
                    'advantage',
                    def.advantage
                  )}`}
                  onClick={() => onSelectWeapon(wId)}
                  className={`flex items-center gap-1 rounded-lg border px-2 py-1 text-[11px] font-bold transition ${
                    active
                      ? 'border-amber-400 bg-amber-500/25 text-amber-100 shadow-sm'
                      : 'border-stone-700/80 bg-stone-900/70 text-stone-400 hover:border-stone-500 hover:text-stone-200'
                  }`}
                >
                  <span className="rounded bg-stone-800 px-1 text-[10px] text-amber-300">
                    {idx + 1}
                  </span>
                  <span className="max-w-[92px] truncate">{tw('weapon', wId, def.name)}</span>
                </button>
              );
            })}
          </div>
        </div>
      </div>

      {/* TOP-RIGHT: Simple Control Legend + Pause */}
      <div className="pointer-events-auto absolute top-3 right-3 max-h-[calc(100vh-110px)] w-[min(256px,24vw)] min-w-[208px] overflow-y-auto rounded-xl border border-amber-500/30 bg-stone-950/85 p-3 shadow-2xl backdrop-blur-md">
        <div className="mb-2 flex items-center justify-between border-b border-stone-800 pb-1">
          <span className="text-[11px] font-extrabold uppercase tracking-widest text-amber-300">
            {t('hud.controls')}
          </span>
          <button
            onClick={onPause}
            title={`${t('hud.pause')} (ESC / P)`}
            className="flex items-center gap-1 rounded-md border border-stone-700 bg-stone-900 px-1.5 py-0.5 text-[10px] font-bold text-amber-200 transition hover:border-amber-400 hover:bg-stone-800"
          >
            <Pause className="h-3 w-3" /> {t('hud.pause')}
          </button>
          <button
            onClick={onExitToMenu}
            title={t('hud.exitMenu')}
            className="flex items-center gap-1 rounded-md border border-rose-500/40 bg-rose-950/40 px-1.5 py-0.5 text-[10px] font-bold text-rose-200 transition hover:border-rose-400 hover:bg-rose-900/50"
          >
            <LogOut className="h-3 w-3" /> {t('hud.exitMenu')}
          </button>
        </div>
        <div data-kbd-only className="space-y-1 text-[11px] text-stone-200">
          <LegendRow keys="W A S D" label={t('legend.move')} />
          <LegendRow keys="LMB" label={t('legend.lmb')} />
          <LegendRow
            keys="RMB"
            label={hasShield ? t('legend.rmb') : tr(hud.weaponCombat.guardName)}
            accent="text-emerald-400"
          />
          <LegendRow keys="RMB tap" label={t('legend.perfect')} accent="text-amber-300" />
          <LegendRow keys="G tap" label={t('legend.gtap')} accent="text-amber-300" />
          <LegendRow keys="G hold" label={t('legend.ghold')} accent="text-purple-300" />
          <LegendRow keys="T / Click" label={t('legend.t')} accent="text-fuchsia-300" />
          <LegendRow keys="F" label={t('legend.f')} accent="text-rose-300" />
          <LegendRow keys="Q" label={tr(hud.weaponCombat.specialName)} accent="text-sky-300" />
          <LegendRow keys="SHIFT" label={t(isSpear ? 'legend.spearCharge' : 'legend.roll')} />
          <LegendRow keys="E / R" label={t('legend.er')} />
          <LegendRow keys="V / Alt+LMB" label={t('legend.v')} />
          <LegendRow keys="1–5 / Wheel" label={t('legend.digits')} />
          <LegendRow keys="ESC / P" label={t('legend.esc')} />
        </div>

        {hud.challenge && (
          <div className="mt-2 border-t border-stone-800/90 pt-2">
            <div className="mb-1 flex items-center justify-between gap-1">
              <span className="flex items-center gap-1 text-[10px] font-extrabold uppercase tracking-wider text-amber-300">
                <Target className="h-3 w-3" /> {t('hud.contract')}
              </span>
              <span className="font-mono text-[10px] text-stone-300">
                {hud.challenge.progress}/{hud.challenge.target}
              </span>
            </div>
            <div className="text-[11px] font-bold text-amber-100">
              {tw('contract', hud.challenge.id, hud.challenge.title)}
            </div>
            <div className="text-[10px] leading-snug text-stone-400">
              {twText('contract', hud.challenge.id, 'desc', hud.challenge.description)}
            </div>
            <div className="mt-1 h-1.5 w-full overflow-hidden rounded-full bg-stone-800">
              <div
                className="h-full rounded-full transition-all"
                style={{
                  width: `${Math.min(100, (hud.challenge.progress / Math.max(1, hud.challenge.target)) * 100)}%`,
                  backgroundColor: hud.challenge.accentColor,
                }}
              />
            </div>
            <div className="mt-1 text-[9px] text-stone-400">
              {t("hud.contract.reward", { r: tr(hud.challenge.rewardLabel) })}
            </div>
          </div>
        )}

        {/* Affixes already unlocked by the wave director */}
        {hud.wave.unlockedAffixes.length > 0 && (
          <div className="mt-2 border-t border-stone-800/90 pt-2">
            <div className="mb-1 text-[10px] font-extrabold uppercase tracking-wider text-rose-300">
              {t("hud.affixes")}
            </div>
            <div className="flex flex-wrap gap-1">
              {hud.wave.unlockedAffixes.map((id) => (
                <span
                  key={id}
                  className="rounded border px-1.5 py-px text-[9px] font-bold uppercase tracking-wide"
                  style={{
                    borderColor: `${AFFIXES[id]?.color ?? '#a8a29e'}66`,
                    color: AFFIXES[id]?.color ?? '#a8a29e',
                  }}
                >
                  {tw("affix", id, AFFIXES[id]?.name ?? id)}
                </span>
              ))}
            </div>
          </div>
        )}
      </div>

      {/* BOSS HEALTH BAR */}
      {hud.boss && (
        <div className="pointer-events-none absolute left-1/2 top-20 w-[min(460px,40vw)] min-w-[280px] -translate-x-1/2 lg:top-3">
          <div className="rounded-xl border border-rose-500/50 bg-stone-950/85 px-3 py-2 shadow-2xl backdrop-blur-md">
            <div className="mb-1 flex items-end justify-between gap-3">
              <div>
                <div className="font-display text-sm font-black uppercase tracking-imperial text-rose-200">
                  {tr(hud.boss.name)}
                </div>
                <div className="flex flex-wrap gap-1">
                  {hud.boss.affixes.map((a) => (
                    <span
                      key={a}
                      className="rounded bg-stone-800 px-1.5 py-px text-[9px] font-bold uppercase tracking-wide text-amber-200"
                    >
                      {a}
                    </span>
                  ))}
                </div>
              </div>
              <div className="text-right font-mono text-[11px] text-stone-300">
                {hud.boss.hp} / {hud.boss.maxHp}
              </div>
            </div>
            <div className="h-2.5 w-full overflow-hidden rounded-full border border-rose-900/60 bg-stone-900">
              <div
                className="h-full rounded-full bg-gradient-to-r from-rose-700 via-rose-500 to-orange-400 transition-all duration-150"
                style={{ width: `${Math.max(0, (hud.boss.hp / Math.max(1, hud.boss.maxHp)) * 100)}%` }}
              />
            </div>
            {hud.boss.finisherArmed && (
              <div className="mt-1.5 animate-pulse rounded-lg border border-amber-300/80 bg-amber-500/20 px-2 py-1 text-center text-[11px] font-black uppercase tracking-widest text-amber-200">
                {t('finisher.prompt')}
              </div>
            )}
          </div>
        </div>
      )}

      {/* TOP-CENTER: Arena Escalation / Event Banner */}
      {hud.recentBanner && (
        <div
          key={hud.recentBanner.id}
          className={`animate-banner pointer-events-none absolute left-1/2 max-w-[min(520px,40vw)] -translate-x-1/2 ${
          hud.boss ? 'top-28' : 'top-4'
        }`}
        >
          <div
            className={`rounded-xl border px-5 py-2 text-center shadow-2xl backdrop-blur-md ${
              hud.recentBanner.tone === 'emerald'
                ? 'border-emerald-400/70 bg-emerald-950/90 text-emerald-100'
                : hud.recentBanner.tone === 'crimson'
                ? 'border-rose-400/70 bg-rose-950/90 text-rose-100'
                : hud.recentBanner.tone === 'cyan'
                ? 'border-purple-400/70 bg-purple-950/90 text-purple-100'
                : 'border-amber-400/70 bg-stone-950/90 text-amber-100'
            }`}
          >
            <div className="truncate text-xs font-black uppercase tracking-widest">{hud.recentBanner.title}</div>
            <div className="truncate text-[11px] opacity-90">{hud.recentBanner.subtitle}</div>
          </div>
        </div>
      )}

      {/* Single bottom-centre message stack.
           One column with fixed gaps: nothing can overlap the hotbar or each other. */}
      {(hud.phase === 'playing' || hud.grabbing) &&
        (hud.backstabReady || hud.grabbing || hud.summonPrompt || hud.grabPrompt) && (
          <div className="pointer-events-none absolute bottom-[92px] left-1/2 z-20 flex w-[min(560px,60vw)] min-w-[240px] -translate-x-1/2 flex-col items-center gap-1.5">
            {hud.backstabReady && !hud.grabbing && (
              <div className="max-w-full animate-pulse truncate whitespace-nowrap rounded-full border border-pink-400/80 bg-pink-950/95 px-3 py-1 text-[11px] font-black text-pink-200 shadow-lg">
                <Swords className="mr-1 inline h-3.5 w-3.5" />
                {t('hud.backstabReady')}
              </div>
            )}

            {hud.grabbing && (
              <div className="max-w-full truncate whitespace-nowrap rounded-full border border-amber-400 bg-stone-950/95 px-3 py-1 text-[11px] font-bold text-amber-200 shadow-lg">
                <span className="text-amber-400">{t('hud.holding')}</span> {tr(hud.grabbing.label)}{' '}
                {hud.grabbing.targetType === 'spectator'
                  ? hud.grabbing.overArena
                    ? t('hud.holding.spec.in')
                    : t('hud.holding.spec.out')
                  : t('hud.holding.fighter')}
              </div>
            )}

            {!hud.grabbing && hud.summonPrompt && (
              <div
                className={`max-w-full truncate whitespace-nowrap rounded-full border px-3 py-1 text-[11px] font-bold shadow-lg ${
                  hud.summonPrompt.affordable
                    ? 'border-fuchsia-400/70 bg-fuchsia-950/95 text-fuchsia-100'
                    : 'border-stone-600 bg-stone-950/95 text-stone-400'
                }`}
              >
                {t('hud.summonAt', { name: tr(hud.summonPrompt.roleName), cost: hud.summonPrompt.cost })}
                {hud.summonPrompt.affordable
                  ? ''
                  : t('hud.summonNeed', { n: hud.summonPrompt.cost - hud.denarii })}
              </div>
            )}

            {!hud.grabbing && hud.grabPrompt && (
              <div className="max-w-full truncate whitespace-nowrap rounded-full border border-amber-400/60 bg-stone-950/95 px-3 py-1 text-[11px] font-bold text-amber-200 shadow-lg">
                {t('hud.shoveAt', { name: tr(hud.grabPrompt) })}
                {hud.grabCooldown > 0.05 ? t('hud.grabCd', { s: hud.grabCooldown.toFixed(1) }) : ''}
              </div>
            )}
          </div>
        )}

      {/* BOTTOM-CENTER: Mouse Grab GUI Control + Combat Ability Hotbar */}
      <div data-kbd-only className="pointer-events-auto absolute bottom-3 left-1/2 flex max-w-[96vw] -translate-x-1/2 items-end gap-2.5 overflow-x-auto pb-0.5">
        {/* GUI Control: Mouse Grab Toggle */}
        <button
          onClick={onToggleMouseMode}
          className={`flex h-16 flex-col items-center justify-center rounded-xl border px-3.5 transition ${
            hud.mouseMode === 'grab'
              ? 'border-amber-400 bg-amber-500/25 text-amber-200 shadow-[0_0_20px_rgba(245,158,11,0.35)]'
              : 'border-stone-700 bg-stone-950/85 text-stone-300 hover:border-amber-500/50'
          }`}
        >
          <Hand className="mb-1 h-5 w-5" />
          <span className="text-[10px] font-extrabold uppercase tracking-wider">
            {hud.mouseMode === 'grab' ? t('hud.grab.mode') : t('hud.attack.mode')}
          </span>
          <span className="text-[9px] text-stone-400">{t("hud.grab.toggleHint")}</span>
        </button>

        {/* GUI Control: Summon nearest spectator */}
        <button
          onClick={() => onTriggerAbility('summon')}
          disabled={!hud.summonPrompt}
          title={tr("Summon Spectator") + " (T)"}
          className={`flex h-16 flex-col items-center justify-center rounded-xl border px-3 transition ${
            hud.summonPrompt && hud.summonPrompt.affordable
              ? 'border-fuchsia-400 bg-fuchsia-500/20 text-fuchsia-100 hover:bg-fuchsia-500/30'
              : 'border-stone-700 bg-stone-950/85 text-stone-500'
          }`}
        >
          <Users className="mb-1 h-5 w-5" />
          <span className="text-[10px] font-extrabold uppercase tracking-wider">{t("hud.summon")} [T]</span>
          <span className="text-[9px]">
            {hud.summonPrompt
              ? `${tr(hud.summonPrompt.roleName).split(' ').slice(-1)[0]} ${hud.summonPrompt.cost}◎`
              : t('hud.nearStands')}
          </span>
        </button>

        {/* Action Hotbar */}
        <div className="flex items-center gap-2 rounded-2xl border border-amber-500/30 bg-stone-950/85 p-2 shadow-2xl backdrop-blur-md">
          {/* Primary Weapon */}
          <AbilitySlot
            hotkey="LMB"
            label={tr(activeWeapon.name).split(' ').slice(-1)[0]}
            cooldown={hud.cooldowns.attack}
            maxCooldown={hud.cooldowns.attackMax}
            active={false}
            icon={<Swords className="h-5 w-5 text-amber-200" />}
            subtext={`${activeWeapon.damage} ${tr('Damage')}`}
          />

          {/* Guard — Scutum Block for one-handed, weapon guard for two-handed/dual */}
          <AbilitySlot
            hotkey="RMB"
            label={tr(hasShield ? 'Scutum Block' : hud.weaponCombat.guardName)}
            cooldown={0}
            maxCooldown={1}
            active={hud.blocking}
            highlightEmerald
            icon={hasShield
              ? <Shield className="h-5 w-5 text-emerald-400" />
              : <Swords className="h-5 w-5 text-emerald-400" />}
            subtext={tr(hasShield ? 'Hold / Green' : 'Weapon Parry')}
          />

          {/* Q: weapon-specific special */}
          <AbilitySlot
            hotkey="Q"
            label={tr(hud.weaponCombat.specialShort)}
            cooldown={hud.cooldowns.bash}
            maxCooldown={hud.cooldowns.bashMax}
            active={false}
            onClick={() => onTriggerAbility('bash')}
            icon={hasShield
              ? <Shield className="h-5 w-5 text-sky-300" />
              : <Swords className="h-5 w-5 text-sky-300" />}
            subtext={tr(hasShield ? (hud.shieldBashTier > 0 ? `Stun T${hud.shieldBashTier}` : 'Knockback') : hud.weaponCombat.specialName)}
          />

          {/* SHIFT: side roll or spear charge */}
          <AbilitySlot
            hotkey="SHIFT"
            label={`${t(isSpear ? 'hud.spearCharge' : 'hud.roll')} (${hud.dashCharges}/${hud.dashMaxCharges})`}
            cooldown={hud.dashCharges > 0 ? 0 : hud.cooldowns.dash}
            maxCooldown={hud.cooldowns.dashMax}
            active={false}
            onClick={() => onTriggerAbility('dash')}
            icon={<Wind className="h-5 w-5 text-amber-300" />}
            subtext={isSpear
              ? tr('Pierce Line')
              : tr(hud.dashTier > 0 ? `Roll T${hud.dashTier}` : 'Invulnerable')}
          />

          {/* Shove / Grab */}
          <AbilitySlot
            hotkey="G"
            label={t("hud.shove")}
            cooldown={hud.shoveCooldown}
            maxCooldown={hud.shoveCooldownMax}
            active={Boolean(hud.grabbing && hud.grabbing.targetType === 'fighter')}
            onClick={() => onTriggerAbility('shove')}
            icon={<Hand className="h-5 w-5 text-amber-300" />}
            subtext={hud.grabCooldown > 0.05 ? t("hud.grabCd", { s: hud.grabCooldown.toFixed(0) }) : t("legend.gtap")}
          />

          {/* Berserk */}
          <AbilitySlot
            hotkey="F"
            label={t("hud.berserk")}
            cooldown={0}
            maxCooldown={1}
            active={hud.berserkActive}
            highlightRose
            onClick={() => onTriggerAbility('berserk')}
            icon={<Flame className={`h-5 w-5 ${hud.rage >= hud.rageMax ? 'text-rose-400' : 'text-rose-700'}`} />}
            subtext={
              hud.berserkActive
                ? `${hud.berserkTimer.toFixed(1)}s`
                : hud.rage >= hud.rageMax
                ? tr('READY!')
                : `${Math.round((hud.rage / Math.max(1, hud.rageMax)) * 100)}%`
            }
          />

          {/* Slot E */}
          {hud.abilitySlots.e ? (
            <AbilitySlot
              hotkey="E"
              label={tr(ABILITY_META[hud.abilitySlots.e].shortLabel)}
              cooldown={hud.cooldowns.abilityE}
              maxCooldown={hud.cooldowns.abilityEMax}
              active={false}
              onClick={() => onTriggerAbility('e')}
              icon={<Zap className="h-5 w-5 text-cyan-300" />}
              subtext={tr('Ready')}
            />
          ) : (
            <LockedSlot hotkey="E" />
          )}

          {/* Slot R */}
          {hud.abilitySlots.r ? (
            <AbilitySlot
              hotkey="R"
              label={tr(ABILITY_META[hud.abilitySlots.r].shortLabel)}
              cooldown={hud.cooldowns.abilityR}
              maxCooldown={hud.cooldowns.abilityRMax}
              active={hud.warCryActive && hud.abilitySlots.r === 'war_cry'}
              onClick={() => onTriggerAbility('r')}
              icon={<Sparkles className="h-5 w-5 text-yellow-300" />}
              subtext={tr('Special')}
            />
          ) : (
            <LockedSlot hotkey="R" />
          )}
        </div>
      </div>
    </div>
  );
};

const LegendRow: React.FC<{ keys: string; label: string; accent?: string }> = ({
  keys,
  label,
  accent,
}) => (
  <div className="flex items-center justify-between gap-2">
    <kbd className="rounded border border-stone-700 bg-stone-900 px-1.5 py-0.5 font-mono text-[10px] font-bold text-amber-300">
      {keys}
    </kbd>
    <span className={`text-right ${accent || 'text-stone-300'}`}>{label}</span>
  </div>
);

const AbilitySlot: React.FC<{
  hotkey: string;
  label: string;
  cooldown: number;
  maxCooldown: number;
  active: boolean;
  highlightEmerald?: boolean;
  highlightRose?: boolean;
  icon: React.ReactNode;
  subtext: string;
  onClick?: () => void;
}> = ({ hotkey, label, cooldown, maxCooldown, active, highlightEmerald, highlightRose, icon, subtext, onClick }) => {
  const onCd = cooldown > 0.05;
  const pct = onCd ? Math.min(100, (cooldown / Math.max(0.1, maxCooldown)) * 100) : 0;

  return (
    <button
      onClick={onClick}
      className={`relative flex h-14 w-16 flex-col items-center justify-between overflow-hidden rounded-xl border p-1.5 transition ${
        active
          ? highlightEmerald
            ? 'border-emerald-400 bg-emerald-500/25 shadow-[0_0_16px_rgba(34,197,94,0.45)]'
            : highlightRose
            ? 'border-rose-400 bg-rose-500/25 shadow-[0_0_16px_rgba(244,63,94,0.5)]'
            : 'border-amber-400 bg-amber-500/25'
          : 'border-stone-700/80 bg-stone-900/90 hover:border-amber-500/50'
      }`}
    >
      {onCd && (
        <div
          className="pointer-events-none absolute inset-x-0 bottom-0 bg-stone-950/80"
          style={{ height: `${pct}%` }}
        />
      )}
      <div className="relative z-10 flex w-full items-center justify-between text-[9px] font-bold text-stone-400">
        <span className="rounded bg-stone-800 px-1 text-amber-300">{hotkey}</span>
        {onCd && <span className="text-amber-200">{cooldown.toFixed(1)}s</span>}
      </div>
      <div className="relative z-10">{icon}</div>
      <div className="relative z-10 w-full truncate text-center text-[9px] font-bold text-stone-200">
        {onCd ? label : subtext}
      </div>
    </button>
  );
};

const LockedSlot: React.FC<{ hotkey: string }> = ({ hotkey }) => (
  <div className="flex h-14 w-14 flex-col items-center justify-center rounded-xl border border-dashed border-stone-800 bg-stone-950/60 text-stone-600">
    <span className="text-[10px] font-bold">{hotkey}</span>
    <span className="text-[9px]">{tr('Lv Up')}</span>
  </div>
);

const RampageMeter: React.FC<{
  streak: number;
  mult: number;
  combo: HudSnapshot['combo'];
  rankName: string;
  killsLabel: string;
}> = ({ streak, mult, combo, rankName, killsLabel }) => {
  const scale = 1 + combo.flash * 0.14;
  const fade = Math.max(0.35, Math.min(1, combo.decay * 1.6));
  const big = combo.tierIndex >= 3;
  return (
    <div
      className="pointer-events-none absolute left-1/2 top-[15%] z-20 flex -translate-x-1/2 flex-col items-center"
      style={{ opacity: fade, transform: `translateX(-50%) scale(${scale})`, transition: 'opacity 120ms linear' }}
    >
      <div
        className="font-display text-[13px] font-black uppercase tracking-[0.35em]"
        style={{ color: combo.color, textShadow: `0 0 14px ${combo.glow}, 0 2px 4px rgba(0,0,0,0.9)` }}
      >
        {rankName}
      </div>
      <div className="relative flex items-end justify-center leading-none">
        <span
          className={`font-display font-black tabular-nums ${big ? 'text-6xl' : 'text-5xl'}`}
          style={{ color: '#fff', textShadow: `0 0 20px ${combo.glow}, 0 3px 6px rgba(0,0,0,0.95)` }}
        >
          {streak}
        </span>
        <span
          className="mb-1 ml-1 font-display text-xl font-black"
          style={{ color: combo.color, textShadow: `0 0 10px ${combo.glow}` }}
        >
          ×{mult}
        </span>
      </div>
      <div className="mt-0.5 text-[9px] font-bold uppercase tracking-[0.3em] text-stone-300">{killsLabel}</div>
      {/* Decay window — urgency bar that drains between kills */}
      <div className="mt-1 h-1.5 w-40 overflow-hidden rounded-full bg-stone-950/80 ring-1 ring-black/40">
        <div
          className="h-full rounded-full"
          style={{ width: `${combo.decay * 100}%`, backgroundColor: combo.color, boxShadow: `0 0 8px ${combo.glow}`, transition: 'width 90ms linear' }}
        />
      </div>
      {/* Progress toward the next tier */}
      {combo.toNext < 1 && (
        <div className="mt-0.5 h-0.5 w-28 overflow-hidden rounded-full bg-stone-800/70">
          <div className="h-full rounded-full bg-white/70" style={{ width: `${combo.toNext * 100}%` }} />
        </div>
      )}
    </div>
  );
};
