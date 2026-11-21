import React, { useMemo, useState } from 'react';
import {
  ArrowLeft,
  Coins,
  Cross,
  Crown,
  Dice5,
  Flame,
  Hand,
  Heart,
  Shield,
  Skull,
  Sparkles,
  Star,
  Swords,
  Timer,
  Trophy,
  Users,
  Wallet,
} from 'lucide-react';
import { tr, tw, twText, useT } from '../game/i18n';
import {
  MetaSave,
  POWER_UPS,
  PowerUpCategory,
  PowerUpDef,
  buyPowerUp,
  computeMetaStats,
  powerUpCost,
  totalMaxCost,
} from '../game/meta';
import { AFFIXES, getWaveAffixPool, getWaveConfig, toRoman } from '../game/waves';

const maxedOut = (def: PowerUpDef, meta?: MetaSave) =>
  meta ? (meta.levels[def.id] || 0) >= def.maxLevel : false;

interface PowerUpsScreenProps {
  meta: MetaSave;
  onMetaChange: (next: MetaSave) => void;
  onClose: () => void;
}

const ICONS: Record<string, React.ReactNode> = {
  sword: <Swords className="h-5 w-5" />,
  dagger: <Skull className="h-5 w-5" />,
  dice: <Dice5 className="h-5 w-5" />,
  flame: <Flame className="h-5 w-5" />,
  skull: <Flame className="h-5 w-5" />,
  heart: <Heart className="h-5 w-5" />,
  shield: <Shield className="h-5 w-5" />,
  cross: <Cross className="h-5 w-5" />,
  boot: <Sparkles className="h-5 w-5" />,
  clock: <Timer className="h-5 w-5" />,
  hand: <Hand className="h-5 w-5" />,
  users: <Users className="h-5 w-5" />,
  coins: <Coins className="h-5 w-5" />,
  star: <Star className="h-5 w-5" />,
  purse: <Wallet className="h-5 w-5" />,
  phoenix: <Flame className="h-5 w-5" />,
  trophy: <Trophy className="h-5 w-5" />,
};

export const PowerUpsScreen: React.FC<PowerUpsScreenProps> = ({ meta, onMetaChange, onClose }) => {
  const t = useT();
  const [filter, setFilter] = useState<PowerUpCategory | 'all'>('all');
  const [flash, setFlash] = useState<string | null>(null);
  const stats = useMemo(() => computeMetaStats(meta), [meta]);

  const visible = POWER_UPS.filter((p) => filter === 'all' || p.category === filter);
  const affordableCount = POWER_UPS.filter(
    (p) => (meta.levels[p.id] || 0) < p.maxLevel && meta.laurels >= powerUpCost(p, meta.levels[p.id] || 0)
  ).length;

  const handleBuy = (def: PowerUpDef) => {
    const { save, ok } = buyPowerUp(meta, def.id);
    if (ok) {
      onMetaChange(save);
      setFlash(def.id);
      window.setTimeout(() => setFlash(null), 450);
    } else if (!maxedOut(def, meta)) {
      setFlash('denied');
      window.setTimeout(() => setFlash(null), 350);
    }
  };

  const previewWave = Math.max(meta.bestWave, 6);
  const previewCfg = getWaveConfig(previewWave);

  return (
    <div className="fixed inset-0 z-50 flex flex-col bg-stone-950/94 backdrop-blur-md">
      {/* Header */}
      <div className="relative shrink-0 border-b border-amber-500/25 bg-gradient-to-b from-stone-900 to-stone-950 px-5 py-4 compact:px-2.5 compact:py-1.5">
        <div className="pointer-events-none absolute inset-0 opacity-[0.07] sheen" />
        <div className="relative flex flex-wrap items-center justify-between gap-3 compact:flex-nowrap compact:gap-2">
          <div>
            <div className="flex items-center gap-2 text-[11px] font-bold uppercase tracking-imperial text-amber-400/90 compact:hidden">
              <Crown className="h-3.5 w-3.5" /> {t('barracks.badge')}
            </div>
            <h1 className="font-display text-3xl font-black tracking-imperial text-amber-50 compact:text-lg">
              {t('barracks.title')}
            </h1>
            <p className="max-w-xl text-sm text-stone-400 compact:hidden">
              {t('barracks.subtitle')}
            </p>
          </div>

          <div className="flex items-center gap-3">
            <div className="rounded-xl border border-amber-400/40 bg-amber-500/10 px-4 py-2 text-center compact:px-2 compact:py-0.5">
              <div className="text-[10px] font-bold uppercase tracking-widest text-amber-300/80">{t('menu.laurels')}</div>
              <div className="font-display text-2xl font-black text-amber-200 compact:text-base">
                {meta.laurels.toLocaleString()}
              </div>
              <div className="text-[10px] text-stone-400">
                {affordableCount > 0 ? t('barracks.affordable', { n: affordableCount }) : t('barracks.affordableNone')}
              </div>
            </div>
            <button
              onClick={onClose}
              className="flex items-center gap-2 rounded-xl border border-stone-700 bg-stone-900 px-4 py-3 text-sm font-bold text-stone-200 transition hover:border-amber-400 hover:text-amber-200 compact:px-2.5 compact:py-1.5 compact:text-xs"
            >
              <ArrowLeft className="h-4 w-4" /> {t('menu.back')}
            </button>
          </div>
        </div>
      </div>

      {/* Body */}
      <div className="flex min-h-0 flex-1 flex-col gap-4 overflow-hidden p-4 lg:flex-row compact:flex-row compact:gap-2 compact:overflow-visible compact:p-2">
        {/* Left rail: career + wave intel */}
        <div className="flex w-full shrink-0 flex-col gap-3 lg:w-72 compact:w-32 compact:gap-1.5">
          <div className="rounded-xl border border-stone-800 bg-stone-900/70 p-3 compact:hidden">
            <div className="mb-2 text-[10px] font-extrabold uppercase tracking-imperial text-amber-300">
              {t('barracks.career')}
            </div>
            <div className="grid grid-cols-2 gap-2 text-center">
              <CareerStat label={t('barracks.runs')} value={`${meta.runs}`} />
              <CareerStat label={t('barracks.bestWave')} value={toRoman(Math.max(1, meta.bestWave))} />
              <CareerStat label={t('barracks.bestKills')} value={`${meta.bestKills}`} />
              <CareerStat label={t('barracks.bossesSlain')} value={`${meta.bossesSlain}`} />
              <CareerStat label={t('barracks.invested')} value={`${stats.investedLevels}`} />
              <CareerStat label={t('barracks.maxCost')} value={`${totalMaxCost().toLocaleString()}`} />
            </div>
            <div className="mt-2 h-1.5 overflow-hidden rounded-full bg-stone-800">
              <div
                className="h-full rounded-full bg-gradient-to-r from-amber-500 to-yellow-300 transition-all duration-500"
                style={{
                  width: `${Math.min(100, (stats.investedLevels / POWER_UPS.reduce((s, p) => s + p.maxLevel, 0)) * 100)}%`,
                }}
              />
            </div>
          </div>

          <div className="rounded-xl border border-rose-900/50 bg-rose-950/25 p-3 compact:hidden">
            <div className="mb-1.5 text-[10px] font-extrabold uppercase tracking-imperial text-rose-300">
              {t('barracks.preview')}
            </div>
            <div className="font-display text-lg font-bold text-rose-100">
              {t('pause.stat.wave')} {toRoman(previewWave)} — {tr(previewCfg.title)}
            </div>
            <div className="mt-1 space-y-0.5 text-[11px] text-stone-300">
              <div>
                {t('barracks.enemies')}: <strong className="text-rose-200">{previewCfg.budget}</strong> • {t('barracks.maxAlive')}{' '}
                <strong className="text-rose-200">{previewCfg.maxAlive}</strong>
              </div>
              <div>
                {t('barracks.statScale')}: <strong className="text-rose-200">×{previewCfg.statScale.toFixed(2)}</strong> • {t('barracks.elite')}{' '}
                <strong className="text-rose-200">{Math.round(previewCfg.eliteChance * 100)}%</strong>
              </div>
            </div>
            <div className="mt-2 flex flex-wrap gap-1">
              {getWaveAffixPool(previewWave).length === 0 && (
                <span className="text-[11px] text-stone-500">{t('barracks.noAffixes')}</span>
              )}
              {getWaveAffixPool(previewWave).map((id) => (
                <span
                  key={id}
                  title={twText('affix', id, 'desc', AFFIXES[id].description)}
                  className="rounded border px-1.5 py-0.5 text-[10px] font-bold"
                  style={{ borderColor: `${AFFIXES[id].color}66`, color: AFFIXES[id].color }}
                >
                  {tw('affix', id, AFFIXES[id].name)}
                </span>
              ))}
            </div>
          </div>

          <div className="flex flex-wrap gap-1.5 compact:flex-col compact:gap-1">
            {(['all', 'offense', 'defense', 'utility', 'economy', 'legend'] as const).map((cat) => (
              <button
                key={cat}
                onClick={() => setFilter(cat)}
                className={`rounded-lg border px-2.5 py-1 text-[11px] font-bold uppercase tracking-wide transition compact:py-1.5 ${
                  filter === cat
                    ? 'border-amber-400 bg-amber-500/20 text-amber-100'
                    : 'border-stone-800 bg-stone-900/70 text-stone-400 hover:border-stone-600 hover:text-stone-200'
                }`}
              >
                {cat === 'all' ? t('barracks.all') : t(`barracks.cat.${cat}`)}
              </button>
            ))}
          </div>
        </div>

        {/* Power-up grid */}
        <div className="min-h-0 flex-1 overflow-y-auto pr-1 compact:overflow-visible compact:pr-0">
          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 xl:grid-cols-3 compact:grid-cols-3 compact:gap-1.5">
            {visible.map((def) => {
              const level = meta.levels[def.id] || 0;
              const maxed = level >= def.maxLevel;
              const cost = powerUpCost(def, level);
              const affordable = !maxed && meta.laurels >= cost;
              return (
                <button
                  key={def.id}
                  onClick={() => handleBuy(def)}
                  disabled={maxed || !affordable}
                  className={`group relative overflow-hidden rounded-xl border p-3 text-left transition duration-150 compact:p-1.5 ${
                    maxed
                      ? 'border-amber-400/60 bg-amber-500/10'
                      : affordable
                      ? 'border-stone-700 bg-stone-900/85 hover:-translate-y-0.5 hover:border-amber-400 hover:bg-stone-800/90 hover:shadow-[0_10px_28px_rgba(245,158,11,0.18)]'
                      : 'border-stone-800 bg-stone-950/70 opacity-70'
                  } ${flash === def.id ? 'scale-[1.03] border-amber-300' : ''}`}
                >
                  <span
                    className="absolute inset-y-0 left-0 w-1"
                    style={{ backgroundColor: def.accent, opacity: maxed ? 1 : 0.55 }}
                  />
                  <div className="flex items-start justify-between gap-2">
                    <div className="flex items-center gap-2">
                      <span
                        className="flex h-9 w-9 items-center justify-center rounded-lg border compact:h-6 compact:w-6"
                        style={{ borderColor: `${def.accent}55`, color: def.accent, backgroundColor: `${def.accent}14` }}
                      >
                        {ICONS[def.icon] ?? <Star className="h-5 w-5" />}
                      </span>
                      <div>
                        <div className="font-display text-base font-bold leading-tight text-amber-50 compact:text-xs">
                          {tr(def.name)}
                        </div>
                        <div className="text-[10px] uppercase tracking-widest text-stone-500 compact:hidden">{tr(def.latin)}</div>
                      </div>
                    </div>
                    <span
                      className="rounded px-1.5 py-0.5 text-[9px] font-black uppercase tracking-wider compact:hidden"
                      style={{ backgroundColor: `${def.accent}22`, color: def.accent }}
                    >
                      {t(`barracks.cat.${def.category}`)}
                    </span>
                  </div>

                  <div className="mt-2 text-[11px] leading-snug text-stone-300 compact:mt-1 compact:text-[10px] compact:leading-tight">
                    <span className="font-bold text-stone-100">{tr(def.effectLabel)}</span>{' '}
                    <span style={{ color: def.accent }}>{tr(def.effectPerLevel)}</span>
                  </div>

                  <div className="mt-2.5 flex items-center justify-between gap-2 compact:mt-1">
                    <div className="flex gap-1">
                      {Array.from({ length: def.maxLevel }).map((_, i) => (
                        <span
                          key={i}
                          className="h-1.5 w-4 rounded-full transition-colors compact:w-2.5"
                          style={{
                            backgroundColor: i < level ? def.accent : 'rgba(120,113,108,0.35)',
                          }}
                        />
                      ))}
                    </div>
                    <span
                      className={`flex items-center gap-1 rounded-md px-2 py-0.5 text-[11px] font-black ${
                        maxed
                          ? 'bg-amber-400/20 text-amber-200'
                          : affordable
                          ? 'bg-stone-800 text-amber-200 group-hover:bg-amber-400 group-hover:text-stone-950'
                          : 'bg-stone-900 text-stone-500'
                      }`}
                    >
                      {maxed ? t('barracks.maxed') : <><Trophy className="h-3 w-3" /> {cost.toLocaleString()}</>}
                    </span>
                  </div>
                </button>
              );
            })}
          </div>
        </div>
      </div>
    </div>
  );
};

const CareerStat: React.FC<{ label: string; value: string }> = ({ label, value }) => (
  <div className="rounded-lg border border-stone-800 bg-stone-950/60 px-2 py-1.5">
    <div className="text-[9px] font-bold uppercase tracking-widest text-stone-500">{label}</div>
    <div className="font-display text-sm font-bold text-amber-100">{value}</div>
  </div>
);
