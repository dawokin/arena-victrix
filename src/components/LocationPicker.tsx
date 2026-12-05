import React from 'react';
import { Check, Lock, Map, Skull, Sparkles, Trophy } from 'lucide-react';
import { getLang, tw, useT } from '../game/i18n';
import {
  isLocationConquered,
  isLocationUnlocked,
  LOCATIONS,
  LocationDef,
  LocationId,
} from '../game/locations';
import { MetaSave } from '../game/meta';
import { AFFIXES } from '../game/waves';

import colosseumArt from '../assets/locations/colosseum.jpg';
import carthageArt from '../assets/locations/carthage.jpg';
import germaniaArt from '../assets/locations/germania.jpg';
import danubeArt from '../assets/locations/danube.jpg';
import pompeiiArt from '../assets/locations/pompeii.jpg';

/** Painted key art per arena; the procedural SVG below is the offline fallback. */
const LOCATION_PHOTOS: Record<LocationId, string> = {
  colosseum: colosseumArt,
  carthage: carthageArt,
  germania: germaniaArt,
  danube: danubeArt,
  pompeii: pompeiiArt,
};

export const LOCATION_ART: Record<LocationId, string> = { ...LOCATION_PHOTOS };

/**
 * Procedural arena previews. Generated as inline SVG data URIs so the build
 * never depends on binary assets that may be missing in a fresh checkout.
 */
const SKY: Record<LocationId, [string, string, string]> = {
  colosseum: ['#2b1c12', '#c9863d', '#f4d6a0'],
  carthage: ['#3a2010', '#d98a38', '#f8cf8a'],
  germania: ['#0d1b2a', '#315c78', '#8fb8cc'],
  danube: ['#173247', '#5e94ad', '#d6ecf5'],
  pompeii: ['#1a0705', '#8f2a10', '#ff7a2a'],
};

export const LOCATION_ART_FALLBACK: Record<LocationId, string> = Object.fromEntries(
  (Object.keys(SKY) as LocationId[]).map((id) => {
    const [dark, mid, light] = SKY[id];
    const svg = `<svg xmlns='http://www.w3.org/2000/svg' width='640' height='360'>
      <defs><linearGradient id='s' x1='0' y1='0' x2='0' y2='1'>
        <stop offset='0' stop-color='${dark}'/><stop offset='0.55' stop-color='${mid}'/><stop offset='1' stop-color='${light}'/>
      </linearGradient><radialGradient id='g'><stop offset='0' stop-color='${light}' stop-opacity='0.55'/><stop offset='1' stop-color='${light}' stop-opacity='0'/></radialGradient></defs>
      <rect width='640' height='360' fill='url(#s)'/><circle cx='320' cy='140' r='150' fill='url(#g)'/>
      <path d='M0 250 Q160 205 320 245 T640 235 L640 360 L0 360Z' fill='${dark}' opacity='0.65'/>
      <path d='M0 285 Q180 260 340 290 T640 275' stroke='${light}' stroke-opacity='0.32' stroke-width='3' fill='none'/>
      <g fill='${dark}' opacity='0.8'>
        <rect x='42' y='195' width='46' height='72' rx='4'/><rect x='104' y='175' width='38' height='92' rx='4'/>
        <rect x='500' y='185' width='52' height='82' rx='4'/><rect x='566' y='168' width='34' height='100' rx='4'/>
      </g>
      <g stroke='${light}' stroke-opacity='0.25' stroke-width='2' fill='none'>
        <ellipse cx='320' cy='305' rx='230' ry='46'/><ellipse cx='320' cy='305' rx='160' ry='32'/>
      </g>
    </svg>`;
    return [id, `data:image/svg+xml;utf8,${encodeURIComponent(svg)}`];
  })
) as Record<LocationId, string>;

interface LocationPickerProps {
  meta: MetaSave;
  selected: LocationId;
  onSelect: (id: LocationId) => void;
}

export const LocationPicker: React.FC<LocationPickerProps> = ({ meta, selected, onSelect }) => {
  const t = useT();
  const lang = getLang();
  const conqueredCount = LOCATIONS.filter((l) => isLocationConquered(l.id, meta)).length;
  const active = LOCATIONS.find((l) => l.id === selected) ?? LOCATIONS[0];

  return (
    <div className="rounded-2xl border border-stone-800 bg-stone-900/75 p-3 compact:p-1.5">
      <div className="mb-2 flex flex-wrap items-end justify-between gap-2 compact:mb-1 compact:flex-nowrap compact:items-center">
        <div>
          <div className="flex items-center gap-1.5 text-[10px] font-extrabold uppercase tracking-imperial text-amber-300">
            <Map className="h-3.5 w-3.5" /> {t('loc.title')}
          </div>
          <div className="text-[11px] text-stone-400 compact:hidden">{t('loc.subtitle')}</div>
        </div>
        <div className="flex items-center gap-1.5">
          <span className="rounded-full border border-emerald-400/60 bg-emerald-500/15 px-2.5 py-0.5 text-[10px] font-black text-emerald-200">
            {t('loc.demo')}
          </span>
          <span className="rounded-full border border-amber-400/40 bg-amber-500/10 px-2.5 py-0.5 text-[10px] font-black text-amber-200">
            {t('loc.campaign', { c: conqueredCount, t: LOCATIONS.length })}
          </span>
        </div>
      </div>

      {/* Campaign route */}
      <div className="flex gap-2 overflow-x-auto pb-1 compact:grid compact:grid-cols-5 compact:gap-1 compact:overflow-visible compact:pb-0">
        {LOCATIONS.map((loc, idx) => (
          <React.Fragment key={loc.id}>
            <LocationCard
              loc={loc}
              meta={meta}
              selected={loc.id === selected}
              onSelect={() => onSelect(loc.id)}
              lang={lang}
            />
            {idx < LOCATIONS.length - 1 && (
              <div className="flex shrink-0 items-center compact:hidden">
                <span
                  className={`h-0.5 w-3 rounded-full ${
                    isLocationConquered(loc.id, meta) ? 'bg-amber-400' : 'bg-stone-700'
                  }`}
                />
              </div>
            )}
          </React.Fragment>
        ))}
      </div>

      {/* Detail strip for the selected location */}
      <div
        className="mt-2 rounded-xl border px-3 py-2 compact:mt-1 compact:px-2 compact:py-1"
        style={{ borderColor: `${active.accent}55`, backgroundColor: `${active.accent}0f` }}
      >
        <div className="flex flex-wrap items-center justify-between gap-2">
          <div className="font-display text-base font-bold" style={{ color: active.accent }}>
            {active.name[lang]}{' '}
            <span className="text-[11px] font-normal uppercase tracking-widest text-stone-400">
              {active.region[lang]}
            </span>
          </div>
          <div className="flex flex-wrap gap-1">
            <Chip>{t('loc.difficulty', { d: active.difficulty.toFixed(2) })}</Chip>
            <Chip>{t('loc.laurels', { l: active.laurelMult.toFixed(1) })}</Chip>
            {active.signatureAffix && (
              <Chip color={AFFIXES[active.signatureAffix]?.color}>
                {t('loc.signature', {
                  a: tw('affix', active.signatureAffix, AFFIXES[active.signatureAffix]?.name ?? ''),
                })}
              </Chip>
            )}
          </div>
        </div>
        <p className="mt-1 text-[11px] leading-snug text-stone-300 compact:hidden">{active.description[lang]}</p>
        <p className="mt-0.5 flex items-start gap-1 text-[11px] leading-snug text-amber-100/90 compact:text-[10px] compact:leading-tight">
          <Sparkles className="mt-0.5 h-3 w-3 shrink-0 text-amber-300" />
          {active.gimmick[lang]}
        </p>
      </div>
    </div>
  );
};

const LocationCard: React.FC<{
  loc: LocationDef;
  meta: MetaSave;
  selected: boolean;
  onSelect: () => void;
  lang: 'en' | 'ru';
}> = ({ loc, meta, selected, onSelect, lang }) => {
  const t = useT();
  const unlocked = isLocationUnlocked(loc.id, meta);
  const conquered = isLocationConquered(loc.id, meta);
  const best = meta.locations?.[loc.id] ?? 0;
  const prev = loc.order > 0 ? LOCATIONS[loc.order - 1] : null;

  return (
    <button
      onClick={unlocked ? onSelect : undefined}
      disabled={!unlocked}
      title={unlocked ? loc.gimmick[lang] : t('loc.locked', { name: prev?.name[lang] ?? '' })}
      className={`group relative h-36 w-44 shrink-0 overflow-hidden rounded-xl border text-left transition duration-150 compact:h-[76px] compact:w-full compact:min-w-0 ${
        selected
          ? 'scale-[1.02] border-transparent'
          : unlocked
          ? 'border-stone-700 hover:-translate-y-0.5 hover:border-stone-500'
          : 'cursor-not-allowed border-stone-800'
      }`}
      style={selected ? { boxShadow: `0 0 0 2px ${loc.accent}, 0 10px 28px rgba(0,0,0,0.5)` } : undefined}
    >
      <img
        src={LOCATION_ART[loc.id]}
        alt={loc.name[lang]}
        onError={(e) => {
          const img = e.currentTarget;
          if (!img.dataset.fbk) {
            img.dataset.fbk = '1';
            img.src = LOCATION_ART_FALLBACK[loc.id];
          }
        }}
        className={`absolute inset-0 h-full w-full object-cover transition duration-300 ${
          unlocked ? 'group-hover:scale-105' : 'grayscale'
        } ${unlocked ? '' : 'opacity-40'}`}
        draggable={false}
      />
      <div className="absolute inset-0 bg-gradient-to-t from-stone-950 via-stone-950/55 to-transparent" />

      <div className="absolute left-2 top-2 flex items-center gap-1">
        <span className="rounded bg-stone-950/80 px-1.5 py-0.5 font-display text-[10px] font-black text-amber-200">
          {['I', 'II', 'III', 'IV', 'V'][loc.order] ?? loc.order + 1}
        </span>
        {conquered && (
          <span
            title={t('loc.conquered')}
            className="flex items-center gap-0.5 rounded bg-amber-400 px-1 py-0.5 text-[9px] font-black uppercase text-stone-950"
          >
            <Trophy className="h-3 w-3" />
          </span>
        )}
      </div>
      {selected && (
        <span
          className="absolute right-2 top-2 flex h-5 w-5 items-center justify-center rounded-full text-stone-950"
          style={{ backgroundColor: loc.accent }}
        >
          <Check className="h-3 w-3" />
        </span>
      )}

      {!unlocked && (
        <div className="absolute inset-0 flex flex-col items-center justify-center gap-1 px-3 text-center">
          <Lock className="h-5 w-5 text-stone-300" />
          <span className="text-[10px] font-bold leading-tight text-stone-300">
            {t('loc.locked', { name: prev?.name[lang] ?? '' })}
          </span>
        </div>
      )}

      <div className="absolute inset-x-0 bottom-0 space-y-1 p-2 compact:space-y-0.5 compact:p-1">
        <div className="font-display text-sm font-bold leading-tight text-amber-50 [display:-webkit-box] [-webkit-box-orient:vertical] [-webkit-line-clamp:2] overflow-hidden compact:text-[10px] compact:[-webkit-line-clamp:1]">{loc.name[lang]}</div>
        <div className="flex flex-wrap gap-1 compact:hidden">
          {loc.tags.slice(0, 2).map((tag) => (
            <span key={tag} className="rounded bg-stone-950/70 px-1 py-px text-[9px] font-bold text-stone-300">
              {t(`loc.tag.${tag}`)}
            </span>
          ))}
          {loc.event && <Skull className="h-3 w-3 text-rose-400" />}
        </div>
        <div className="flex items-center gap-1.5">
          <div className="h-1 flex-1 overflow-hidden rounded-full bg-stone-800">
            <div
              className="h-full rounded-full"
              style={{
                width: `${Math.min(100, (best / loc.goalWave) * 100)}%`,
                backgroundColor: conquered ? '#fbbf24' : loc.accent,
              }}
            />
          </div>
          <span className="text-[9px] font-bold text-stone-300">
            {t('loc.best', { b: Math.min(best, loc.goalWave), g: loc.goalWave })}
          </span>
        </div>
      </div>
    </button>
  );
};

const Chip: React.FC<{ children: React.ReactNode; color?: string }> = ({ children, color }) => (
  <span
    className="rounded border px-1.5 py-0.5 text-[10px] font-bold"
    style={{ borderColor: `${color ?? '#a8a29e'}55`, color: color ?? '#d6d3d1' }}
  >
    {children}
  </span>
);
