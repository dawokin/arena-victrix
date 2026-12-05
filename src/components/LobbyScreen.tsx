import React, { useEffect, useState } from 'react';
import { Copy, Crown, Flame, Hand, Link2, Shield, Swords, Trophy, Users, Volume2, Wifi, GraduationCap } from 'lucide-react';
import { computeMetaStats, MetaSave } from '../game/meta';
import { ArenaRecords } from '../game/records';
import { GameSettings } from '../game/settings';
import { getLang, setLang, useT, tr } from '../game/i18n';
import { isValidRoomCode, makeRoomCode, NetMode, normalizeRoomCode, TransportKind } from '../game/net';
import { toRoman } from '../game/waves';
import { LocationId } from '../game/locations';
import { LocationPicker } from './LocationPicker';
import { useTouchEnabled } from './useTouchEnabled';
import { isTutorialDone } from '../game/tutorial';

export interface LobbyStartRequest {
  mode: 'solo' | NetMode;
  role: 'host' | 'guest';
  roomCode: string;
  transport: TransportKind;
}

interface LobbyScreenProps {
  records: ArenaRecords;
  meta: MetaSave;
  settings: GameSettings;
  onSettingsChange: (patch: Partial<GameSettings>) => void;
  onOpenBarracks: () => void;
  onStartSolo: () => void;
  onStartTutorial: () => void;
  onStartNet: (req: LobbyStartRequest) => void;
  netStatus: string | null;
  netError: string | null;
  selectedLocation: LocationId;
  onSelectLocation: (id: LocationId) => void;
}

function formatClock(sec: number): string {
  const m = Math.floor(sec / 60);
  const s = Math.floor(sec % 60);
  return `${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}`;
}

export const LobbyScreen: React.FC<LobbyScreenProps> = ({
  records,
  meta,
  settings,
  onSettingsChange,
  onOpenBarracks,
  onStartSolo,
  onStartTutorial,
  onStartNet,
  netStatus,
  netError,
  selectedLocation,
  onSelectLocation,
}) => {
  const t = useT();
  const lang = getLang();
  const touchOn = useTouchEnabled();
  const tutorialDone = isTutorialDone();
  const stats = computeMetaStats(meta);
  const [mode, setMode] = useState<'solo' | NetMode>('solo');
  const [panel, setPanel] = useState<'host' | 'join'>('host');
  const [transport, setTransport] = useState<TransportKind>('peer');
  const [code, setCode] = useState(() => makeRoomCode());
  const [joinCode, setJoinCode] = useState('');
  const [, setCopied] = useState(false);

  useEffect(() => {
    if (mode === 'solo') return;
    setCode((prev) => prev || makeRoomCode());
  }, [mode]);

  const copyCode = async () => {
    try {
      await navigator.clipboard.writeText(code);
      setCopied(true);
      window.setTimeout(() => setCopied(false), 1400);
    } catch {
      setCopied(false);
    }
  };

  const statusText =
    netStatus === 'waiting'
      ? t('menu.waiting')
      : netStatus === 'connecting' || netStatus === 'creating'
      ? t('menu.connecting')
      : netStatus === 'connected'
      ? t('menu.connected')
      : netStatus === 'error'
      ? netError || t('menu.failed')
      : null;

  return (
    <div className="fixed inset-0 z-20 overflow-y-auto bg-gradient-to-b from-stone-950/55 via-stone-950/70 to-stone-950/92 backdrop-blur-[3px]">
      <div className="mx-auto flex min-h-full w-full max-w-6xl flex-col gap-4 p-4 lg:p-6 compact:max-w-none compact:gap-1.5 compact:p-2 compact:lg:p-2">
        {/* Header strip */}
        <div className="flex flex-wrap items-end justify-between gap-3 compact:flex-nowrap compact:items-center compact:gap-2">
          <div>
            <div className="flex items-center gap-2 text-[11px] font-bold uppercase tracking-imperial text-amber-400/90 compact:hidden">
              <Crown className="h-3.5 w-3.5" /> {t('menu.badge')}
            </div>
            <h1 className="font-display text-5xl font-black leading-none tracking-imperial text-amber-50 sm:text-6xl compact:text-xl compact:sm:text-xl">
              ARENA VICTRIX
            </h1>
          </div>
          <div className="flex items-center gap-2">
            <LangSwitch lang={lang} />
            <button
              onClick={onOpenBarracks}
              className="flex items-center gap-2 rounded-xl border border-amber-400/50 bg-stone-900/85 px-4 py-2.5 font-display text-sm font-bold tracking-imperial text-amber-200 transition hover:border-amber-300 hover:bg-stone-800 compact:px-2.5 compact:py-1.5 compact:text-xs"
            >
              <Crown className="h-4 w-4" /> {t('menu.barracks')}
              <span className="rounded bg-amber-400/20 px-1.5 py-0.5 text-[11px] font-black">
                {meta.laurels.toLocaleString()}
              </span>
            </button>
          </div>
        </div>

        <div className="grid min-w-0 flex-1 grid-cols-1 gap-4 xl:grid-cols-[minmax(0,1.35fr)_minmax(0,1fr)] compact:grid-cols-[minmax(0,1.5fr)_minmax(0,1fr)] compact:gap-2">
          {/* Mode select */}
          <div className="flex min-w-0 flex-col gap-3 compact:gap-1.5">
            <div className="grid grid-cols-1 gap-3 sm:grid-cols-4 compact:grid-cols-4 compact:gap-1.5">
              <ModeCard
                active={mode === 'solo'}
                onClick={() => setMode('solo')}
                icon={<Swords className="h-5 w-5" />}
                title={t('menu.solo')}
                desc={t('menu.solo.desc')}
                accent="#f59e0b"
              />
              <ModeCard
                active={mode === 'coop'}
                onClick={() => setMode('coop')}
                icon={<Users className="h-5 w-5" />}
                title={t('menu.coop')}
                desc={t('menu.coop.desc')}
                accent="#22d3ee"
              />
              <ModeCard
                active={mode === 'duel'}
                onClick={() => setMode('duel')}
                icon={<Flame className="h-5 w-5" />}
                title={t('menu.duel')}
                desc={t('menu.duel.desc')}
                accent="#fb7185"
              />
              <ModeCard
                active={false}
                onClick={onStartTutorial}
                icon={<GraduationCap className="h-5 w-5" />}
                title={t('menu.tutorial')}
                desc={t('menu.tutorial.desc')}
                accent="#34d399"
                badge={tutorialDone ? undefined : t('menu.tutorial.new')}
              />
            </div>

            <LocationPicker meta={meta} selected={selectedLocation} onSelect={onSelectLocation} />

            <div className="grid grid-cols-2 gap-2.5 text-xs sm:grid-cols-4 compact:hidden">
              <FeaturePill
                icon={<Shield className="h-4 w-4 text-emerald-400" />}
                title={t('menu.feature.block')}
                desc={t('menu.feature.block.desc')}
              />
              <FeaturePill
                icon={<Swords className="h-4 w-4 text-pink-300" />}
                title={t('menu.feature.backstab')}
                desc={t('menu.feature.backstab.desc')}
              />
              <FeaturePill
                icon={<Flame className="h-4 w-4 text-rose-400" />}
                title={t('menu.feature.berserk')}
                desc={t('menu.feature.berserk.desc')}
              />
              <FeaturePill
                icon={<Hand className="h-4 w-4 text-purple-300" />}
                title={t('menu.feature.grab')}
                desc={t('menu.feature.grab.desc')}
              />
            </div>

            {mode === 'solo' ? (
              <button
                onClick={onStartSolo}
                className="mt-auto rounded-xl border border-amber-300/70 bg-gradient-to-r from-amber-600 via-amber-500 to-yellow-500 px-8 py-4 font-display text-lg font-black tracking-imperial text-stone-950 shadow-[0_0_30px_rgba(245,158,11,0.4)] transition hover:scale-[1.01] hover:brightness-110 active:scale-[0.99] compact:py-2.5 compact:text-base"
              >
                {t('menu.play')}
              </button>
            ) : (
              <div className="mt-auto rounded-2xl border border-stone-700/80 bg-stone-900/80 p-4 compact:p-2">
                <div className="mb-3 flex gap-1.5 compact:mb-1.5">
                  {(['host', 'join'] as const).map((p) => (
                    <button
                      key={p}
                      onClick={() => setPanel(p)}
                      className={`flex-1 rounded-lg border px-3 py-2 text-xs font-bold uppercase tracking-wider transition ${
                        panel === p
                          ? 'border-amber-400 bg-amber-500/20 text-amber-100'
                          : 'border-stone-700 bg-stone-950/60 text-stone-400 hover:text-stone-200'
                      }`}
                    >
                      {p === 'host' ? t('menu.host') : t('menu.join')}
                    </button>
                  ))}
                </div>

                <label className="mb-1 block text-[11px] font-bold uppercase tracking-widest text-stone-400">
                  {t('menu.code')}
                </label>

                {panel === 'host' ? (
                  <div className="flex flex-wrap items-center gap-2">
                    <div className="font-display flex-1 rounded-xl border border-amber-400/40 bg-stone-950 px-4 py-3 text-center text-2xl font-black tracking-[0.35em] text-amber-200 compact:py-1 compact:text-lg">
                      {code}
                    </div>
                    <button
                      onClick={copyCode}
                      title={t('menu.copy')}
                      className="rounded-xl border border-stone-700 bg-stone-900 p-3 text-stone-300 transition hover:border-amber-400 hover:text-amber-200"
                    >
                      <Copy className="h-4 w-4" />
                    </button>
                    <button
                      onClick={() => setCode(makeRoomCode())}
                      title={tr("New code")}
                      className="rounded-xl border border-stone-700 bg-stone-900 p-3 text-stone-300 transition hover:border-amber-400 hover:text-amber-200"
                    >
                      <Link2 className="h-4 w-4" />
                    </button>
                  </div>
                ) : (
                  <input
                    value={joinCode}
                    onChange={(e) => setJoinCode(normalizeRoomCode(e.target.value))}
                    placeholder={t('menu.code.placeholder')}
                    maxLength={8}
                    className="font-display w-full rounded-xl border border-stone-700 bg-stone-950 px-4 py-3 text-center text-2xl font-black tracking-[0.35em] text-amber-100 outline-none transition placeholder:text-stone-600 focus:border-amber-400 compact:py-1 compact:text-lg"
                  />
                )}

                <div className="mt-3 flex flex-wrap items-center gap-3 text-[11px] text-stone-400 compact:mt-1.5">
                  <label className="flex cursor-pointer items-center gap-2">
                    <input
                      type="checkbox"
                      checked={transport === 'local'}
                      onChange={(e) => setTransport(e.target.checked ? 'local' : 'peer')}
                      className="h-3.5 w-3.5 accent-amber-400"
                    />
                    <span className="flex items-center gap-1">
                      <Wifi className="h-3 w-3" /> {t('menu.local')}
                    </span>
                  </label>
                  <span className="text-stone-500">
                    {transport === 'local' ? t('menu.net.local') : t('menu.net.online')}
                  </span>
                </div>

                {panel === 'host' && (
                  <p className="mt-2 text-[11px] text-stone-400 compact:hidden">{t('menu.waiting.hint')}</p>
                )}

                {statusText && (
                  <div
                    className={`mt-3 rounded-lg border px-3 py-2 text-[11px] font-bold ${
                      netStatus === 'error'
                        ? 'border-rose-500/50 bg-rose-950/40 text-rose-200'
                        : netStatus === 'connected'
                        ? 'border-emerald-500/50 bg-emerald-950/40 text-emerald-200'
                        : 'border-amber-500/40 bg-amber-950/30 text-amber-200'
                    }`}
                  >
                    {statusText}
                  </div>
                )}

                <button
                  disabled={panel === 'join' && !isValidRoomCode(joinCode)}
                  onClick={() => {
                    if (mode !== 'coop' && mode !== 'duel') return;
                    if (panel === 'host') {
                      onStartNet({ mode, role: 'host', roomCode: code, transport });
                    } else {
                      onStartNet({ mode, role: 'guest', roomCode: joinCode, transport });
                    }
                  }}
                  className="mt-3 w-full rounded-xl border border-amber-300/70 bg-gradient-to-r from-amber-600 via-amber-500 to-yellow-500 py-3.5 font-display text-base font-black tracking-imperial text-stone-950 shadow-lg transition hover:brightness-110 disabled:cursor-not-allowed disabled:border-stone-700 disabled:from-stone-800 disabled:via-stone-800 disabled:to-stone-700 disabled:text-stone-500"
                >
                  {panel === 'host' ? t('menu.host') : t('menu.connect')}
                </button>
              </div>
            )}

            <div className="text-center text-[10px] text-stone-500 compact:hidden">{t('menu.hintline')}</div>
          </div>

          {/* Right rail: records + bonuses + volume */}
          <div className="flex min-w-0 flex-col gap-3 compact:gap-1.5">
            <div className="rounded-2xl border border-stone-800 bg-stone-900/75 p-4 compact:p-2">
              <div className="mb-2 flex items-center gap-1.5 text-[10px] font-extrabold uppercase tracking-imperial text-amber-300 compact:mb-1">
                <Trophy className="h-3.5 w-3.5" /> {t('menu.records')}
              </div>
              {records.runs === 0 ? (
                <div className="text-xs text-stone-400">{t('menu.records.empty')}</div>
              ) : (
                <div className="grid grid-cols-2 gap-2 compact:grid-cols-3 compact:gap-1">
                  <Record label={t('menu.bestWave')} value={toRoman(Math.max(1, meta.bestWave))} />
                  <Record label={t('menu.bestKills')} value={`${records.bestKills}`} />
                  <Record label={t('menu.bestTime')} value={formatClock(records.bestTime)} />
                  <Record label={t('menu.bosses')} value={`${meta.bossesSlain}`} />
                  <Record label={t('menu.runs')} value={`${records.runs}`} />
                  <Record label={t('menu.laurels')} value={meta.totalLaurels.toLocaleString()} />
                </div>
              )}
            </div>

            <div className="rounded-2xl border border-amber-500/25 bg-amber-500/[0.06] p-4 compact:hidden">
              <div className="mb-2 flex items-center gap-1.5 text-[10px] font-extrabold uppercase tracking-imperial text-amber-300">
                <Crown className="h-3.5 w-3.5" /> {t('menu.bonuses')}
              </div>
              {stats.investedLevels === 0 ? (
                <div className="text-xs text-stone-400">{t('menu.bonuses.empty')}</div>
              ) : (
                <div className="flex flex-wrap gap-x-3 gap-y-1 text-[11px] text-stone-300">
                  <span>
                    {t('stat.dmg')} <strong className="text-rose-300">×{stats.damageMult.toFixed(2)}</strong>
                  </span>
                  <span>
                    {t('stat.hp')} <strong className="text-emerald-300">+{stats.maxHpBonus}</strong>
                  </span>
                  <span>
                    {t('stat.regen')} <strong className="text-emerald-300">+{stats.regenPerSec.toFixed(2)}/s</strong>
                  </span>
                  <span>
                    {t('stat.denarii')} <strong className="text-amber-300">×{stats.denariiMult.toFixed(2)}</strong>
                  </span>
                  <span>
                    {t('stat.xp')} <strong className="text-lime-300">×{stats.xpMult.toFixed(2)}</strong>
                  </span>
                  {stats.reviveCharges > 0 && <span className="text-orange-300">{t('stat.phoenix')}</span>}
                </div>
              )}
            </div>

            <div className="rounded-2xl border border-stone-800 bg-stone-900/75 p-4 compact:p-2">
              <div className="mb-2 flex items-center justify-between compact:mb-1">
                <span className="flex items-center gap-1.5 text-[10px] font-extrabold uppercase tracking-imperial text-amber-300">
                  <Volume2 className="h-3.5 w-3.5" /> {t('menu.settings')}
                </span>
                <span className="font-mono text-[11px] text-stone-400">
                  {Math.round(settings.volume * 100)}%
                </span>
              </div>
              <input
                type="range"
                min={0}
                max={100}
                value={Math.round(settings.volume * 100)}
                onChange={(e) => onSettingsChange({ volume: Number(e.target.value) / 100 })}
                className="w-full accent-amber-400"
              />
              <div className="mt-2 grid grid-cols-3 gap-1.5 compact:mt-1 compact:grid-cols-2 compact:gap-1">
                <MiniToggle
                  label={t('lobby.postfx')}
                  on={settings.graphics === 'high'}
                  onClick={() => onSettingsChange({ graphics: settings.graphics === 'high' ? 'low' : 'high' })}
                />
                <MiniToggle
                  label={t('lobby.shadows')}
                  on={settings.shadows}
                  onClick={() => onSettingsChange({ shadows: !settings.shadows })}
                />
                <MiniToggle
                  label={t('lobby.gore')}
                  on={settings.gore}
                  onClick={() => onSettingsChange({ gore: !settings.gore })}
                />
                {touchOn && (
                  <MiniToggle
                    label={t('lobby.autoattack')}
                    on={settings.touchAutoAttack}
                    onClick={() => onSettingsChange({ touchAutoAttack: !settings.touchAutoAttack })}
                  />
                )}
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
};

const LangSwitch: React.FC<{ lang: string }> = ({ lang }) => (
  <div className="flex overflow-hidden rounded-xl border border-stone-700 bg-stone-900/85">
    {(['en', 'ru'] as const).map((l) => (
      <button
        key={l}
        onClick={() => setLang(l)}
        className={`px-3 py-2 text-xs font-black uppercase tracking-wider transition ${
          lang === l ? 'bg-amber-400 text-stone-950' : 'text-stone-400 hover:text-amber-200'
        }`}
      >
        {l === 'en' ? 'EN' : 'RU'}
      </button>
    ))}
  </div>
);

const ModeCard: React.FC<{
  active: boolean;
  onClick: () => void;
  icon: React.ReactNode;
  title: string;
  desc: string;
  accent: string;
  badge?: string;
}> = ({ active, onClick, icon, title, desc, accent, badge }) => (
  <button
    onClick={onClick}
    className={`group relative overflow-hidden rounded-2xl border p-4 text-left transition duration-150 compact:p-2 ${
      active
        ? 'border-transparent bg-stone-800/90 shadow-[0_10px_30px_rgba(0,0,0,0.45)]'
        : 'border-stone-800 bg-stone-900/70 hover:-translate-y-0.5 hover:border-stone-600'
    }`}
    style={active ? { boxShadow: `inset 0 0 0 2px ${accent}` } : undefined}
  >
    {badge && (
      <span className="absolute right-2 top-2 rounded-full bg-emerald-500 px-1.5 py-0.5 text-[9px] font-black text-stone-950 compact:right-1 compact:top-1">
        {badge}
      </span>
    )}
    <span
      className="mb-2 flex h-9 w-9 items-center justify-center rounded-lg compact:mb-1 compact:h-6 compact:w-6"
      style={{ backgroundColor: `${accent}1f`, color: accent }}
    >
      {icon}
    </span>
    <div className="font-display text-base font-bold leading-tight text-amber-50 compact:text-xs">{title}</div>
    <div className="mt-1 text-[11px] leading-snug text-stone-400 compact:hidden">{desc}</div>
    {active && (
      <span
        className="absolute right-3 top-3 h-2 w-2 rounded-full"
        style={{ backgroundColor: accent, boxShadow: `0 0 10px ${accent}` }}
      />
    )}
  </button>
);

const FeaturePill: React.FC<{ icon: React.ReactNode; title: string; desc: string }> = ({
  icon,
  title,
  desc,
}) => (
  <div className="rounded-xl border border-stone-800 bg-stone-900/70 p-2.5 transition hover:border-amber-500/40">
    <div className="mb-1 flex items-center gap-1.5 font-bold text-amber-100">
      {icon}
      <span>{title}</span>
    </div>
    <div className="text-[11px] leading-snug text-stone-400">{desc}</div>
  </div>
);

const MiniToggle: React.FC<{ label: string; on: boolean; onClick: () => void }> = ({
  label,
  on,
  onClick,
}) => {
  const t = useT();
  return (
  <button
    onClick={onClick}
    className={`rounded-lg border px-2 py-1 text-[10px] font-bold uppercase tracking-wide transition ${
      on
        ? 'border-amber-400/70 bg-amber-500/15 text-amber-100'
        : 'border-stone-800 bg-stone-950/60 text-stone-500'
    }`}
  >
    {label}
    <span className={`ml-1 ${on ? 'text-amber-300' : 'text-stone-600'}`}>{on ? t('ui.on') : t('ui.off')}</span>
  </button>
  );
};

const Record: React.FC<{ label: string; value: string }> = ({ label, value }) => (
  <div className="rounded-lg border border-stone-800 bg-stone-950/60 px-2.5 py-1.5">
    <div className="text-[9px] font-bold uppercase tracking-widest text-stone-500">{label}</div>
    <div className="font-display text-sm font-bold text-amber-100">{value}</div>
  </div>
);
