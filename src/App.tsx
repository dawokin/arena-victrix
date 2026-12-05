import { useEffect, useRef, useState } from 'react';
import { HudOverlay } from './components/HudOverlay';
import { LevelUpModal } from './components/LevelUpModal';
import { LobbyScreen, LobbyStartRequest } from './components/LobbyScreen';
import { PauseOverlay } from './components/PauseOverlay';
import { PowerUpsScreen } from './components/PowerUpsScreen';
import { GameOverScreen } from './components/GameOverScreen';
import { TouchControls } from './components/TouchControls';
import { FitScreen } from './components/FitScreen';
import { TutorialOverlay } from './components/TutorialOverlay';
import { ColosseumEngine } from './game/engine';
import { getLang } from './game/i18n';
import { LocationId, loadSelectedLocation } from './game/locations';
import { loadMeta, MetaSave } from './game/meta';
import { ClientInput, NetMessage, NetSession, NetStatus, WorldSnapshot } from './game/net';
import { ArenaRecords, loadRecords, recordArenaRun } from './game/records';
import { RemoteArena } from './game/remoteArena';
import { GameSettings, loadSettings, saveSettings } from './game/settings';
import { FloatingLabel, HudSnapshot } from './game/types';
import { detectTouchDevice, touchInput } from './game/touchInput';

const INITIAL_HUD: HudSnapshot = {
  phase: 'title',
  elapsedTime: 0,
  threatTier: 1,
  threatTitle: 'Novice Blood',
  nextTierTime: 32,
  unlockedEnemyAbilities: [],
  crowdFavor: 20,
  hp: 150,
  maxHp: 150,
  xp: 0,
  xpToNext: 130,
  level: 1,
  kills: 0,
  greenCounters: 0,
  wallSlams: 0,
  backstabs: 0,
  brazierSlams: 0,
  spectatorsTossed: 0,
  renown: 0,
  killStreak: 0,
  renownMultiplier: 1,
  combo: { tierId: null, tierIndex: -1, color: '#fbbf24', glow: 'rgba(251,191,36,0.5)', decay: 0, toNext: 0, flash: 0 },
  slowmoActive: false,
  contractsCompleted: 0,
  challenge: null,
  backstabReady: false,
  denarii: 30,
  rage: 0,
  rageMax: 100,
  berserkActive: false,
  berserkTimer: 0,
  berserkDuration: 8,
  exhausted: false,
  grabCooldown: 0,
  grabCooldownMax: 6.5,
  shoveCooldown: 0,
  shoveCooldownMax: 2.4,
  grabPrompt: null,
  summonPrompt: null,
  rallyActive: false,
  summonDiscountActive: false,
  wave: {
    wave: 0,
    title: 'First Blood',
    kind: 'skirmish',
    duration: 42,
    timeLeft: 42,
    budgetLeft: 0,
    alive: 0,
    maxAlive: 5,
    unlockedAffixes: [],
  },
  boss: null,
  bossKills: 0,
  reviveCharges: 0,
  runLaurels: 0,
  regenPerSec: 0,
  locationId: 'colosseum',
  locationGoal: 8,
  locationConquered: false,
  activeEnemies: 0,
  activeConscripts: 0,
  mouseMode: 'attack',
  grabbing: null,
  hoverTarget: null,
  equippedWeapon: 'gladius',
  weaponCombat: {
    grip: 'shield',
    specialName: 'Shield Bash',
    specialShort: 'Bash',
    specialId: 'shield_bash',
    mobility: 'roll',
    guardName: 'Scutum Block',
  },
  unlockedWeapons: ['gladius'],
  weaponRanks: { gladius: 1, trident: 1, twin_blades: 1, war_hammer: 1, great_falx: 1 },
  blocking: false,
  warCryActive: false,
  shieldBashTier: 0,
  dashTier: 0,
  dashCharges: 1,
  dashMaxCharges: 1,
  cooldowns: {
    attack: 0,
    attackMax: 0.36,
    bash: 0,
    bashMax: 3.6,
    dash: 0,
    dashMax: 2.6,
    abilityE: 0,
    abilityEMax: 1,
    abilityR: 0,
    abilityRMax: 1,
  },
  abilitySlots: { e: null, r: null },
  muted: false,
  pendingLevelChoices: [],
  recentBanner: null,
};

const EMBERS = Array.from({ length: 18 }, (_, i) => ({
  left: (i * 61) % 100,
  delay: (i * 1.37) % 9,
  duration: 7 + ((i * 2.3) % 7),
  size: 2 + (i % 3),
}));

export function App() {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const guestContainerRef = useRef<HTMLDivElement | null>(null);
  const engineRef = useRef<ColosseumEngine | null>(null);
  const arenaRef = useRef<RemoteArena | null>(null);
  const sessionRef = useRef<NetSession | null>(null);

  const [view, setView] = useState<'menu' | 'host' | 'guest'>('menu');
  const [hud, setHud] = useState<HudSnapshot>(INITIAL_HUD);
  const [guestHud, setGuestHud] = useState<HudSnapshot>(INITIAL_HUD);
  const [guestDuel, setGuestDuel] = useState<WorldSnapshot['duel']>(null);
  const [floatingLabels, setFloatingLabels] = useState<FloatingLabel[]>([]);
  const [records, setRecords] = useState<ArenaRecords>(() => loadRecords());
  const [meta, setMeta] = useState<MetaSave>(() => loadMeta());
  const [settings, setSettings] = useState<GameSettings>(() => loadSettings());
  const [showBarracks, setShowBarracks] = useState(false);
  const [hurtKey, setHurtKey] = useState(0);
  const [netStatus, setNetStatus] = useState<string | null>(null);
  const [netError, setNetError] = useState<string | null>(null);
  const [latency, setLatency] = useState(0);
  const [selectedLocation, setSelectedLocation] = useState<LocationId>(() => loadSelectedLocation());

  const runStreakRef = useRef(0);
  const savedRunRef = useRef(false);
  const prevHpRef = useRef(hud.hp);
  const pendingModeRef = useRef<LobbyStartRequest | null>(null);

  const activeHud = view === 'guest' ? guestHud : hud;

  // The "Auto-attack" option is read by the engine and the co-op client through touchInput.
  touchInput.autoAttack = settings.touchAutoAttack;

  // Phones & tablets (the Android build) get the on-screen sticks and buttons.
  const [touchUi, setTouchUi] = useState(() => touchInput.enabled);
  useEffect(() => {
    touchInput.setEnabled(detectTouchDevice());
    // "Compact" layout: phones, and any window too small for the desktop menus. It switches the
    // `compact:` Tailwind variant on (tighter menus); FitScreen then scales whatever is left.
    const small = [window.matchMedia('(max-height: 640px)'), window.matchMedia('(max-width: 900px)')];
    const sync = () => {
      setTouchUi(touchInput.enabled);
      const root = document.documentElement;
      root.classList.toggle('touch-ui', touchInput.enabled);
      root.classList.toggle('compact-ui', touchInput.enabled || small.some((m) => m.matches));
    };
    sync();
    const off = touchInput.subscribe(sync);
    for (const m of small) m.addEventListener('change', sync);
    return () => {
      off();
      for (const m of small) m.removeEventListener('change', sync);
      document.documentElement.classList.remove('touch-ui', 'compact-ui');
    };
  }, []);

  const updateSettings = (patch: Partial<GameSettings>) => {
    setSettings((prev) => {
      const next = { ...prev, ...patch };
      saveSettings(next);
      engineRef.current?.applySettings(next);
      return next;
    });
  };

  const pushLabel = (lbl: FloatingLabel) => {
    setFloatingLabels((prev) => [...prev.slice(-18), lbl]);
    window.setTimeout(() => {
      setFloatingLabels((prev) => prev.filter((item) => item.id !== lbl.id));
    }, 950);
  };

  /* ---------------- Engine (host / solo) ---------------- */
  useEffect(() => {
    const el = containerRef.current;
    if (!el) return;
    const engine = new ColosseumEngine(el, {
      onHudUpdate: (snap) => setHud(snap),
      onFloatingLabel: pushLabel,
    });
    engineRef.current = engine;
    engine.applySettings(loadSettings());
    return () => {
      engine.dispose();
      engineRef.current = null;
    };
  }, []);

  /* ---------------- Run bookkeeping ---------------- */
  useEffect(() => {
    if (activeHud.hp < prevHpRef.current && activeHud.phase === 'playing') setHurtKey((k) => k + 1);
    prevHpRef.current = activeHud.hp;

    if (activeHud.killStreak > runStreakRef.current) runStreakRef.current = activeHud.killStreak;
    if (activeHud.phase === 'playing' && activeHud.elapsedTime < 0.25) {
      runStreakRef.current = 0;
      savedRunRef.current = false;
    }
    if (activeHud.phase === 'game_over' && !savedRunRef.current) {
      savedRunRef.current = true;
      setRecords(
        recordArenaRun({
          time: activeHud.elapsedTime,
          kills: activeHud.kills,
          level: activeHud.level,
          renown: activeHud.renown,
          streak: Math.max(runStreakRef.current, activeHud.killStreak),
          contracts: activeHud.contractsCompleted,
        })
      );
      setMeta(loadMeta());
    }
  }, [
    activeHud.hp,
    activeHud.phase,
    activeHud.elapsedTime,
    activeHud.killStreak,
    activeHud.kills,
    activeHud.level,
    activeHud.renown,
    activeHud.contractsCompleted,
  ]);

  /* ---------------- Multiplayer session ---------------- */
  const startNet = (req: LobbyStartRequest) => {
    if (req.mode !== 'coop' && req.mode !== 'duel') return;
    const previousSession = sessionRef.current;
    sessionRef.current = null;
    previousSession?.close();
    const netMode = req.mode;
    pendingModeRef.current = req;
    setNetError(null);
    const session = new NetSession(req.roomCode, req.role, netMode, req.transport, {
      onStatus: (status: NetStatus, detail?: string) => {
        if (sessionRef.current !== session) return;
        setNetStatus(status);
        if (status === 'error') setNetError(detail ?? null);
        if (status === 'connected') {
          if (req.role === 'host') {
            sessionRef.current = session;
            setView('host');
            engineRef.current?.startHostedGame(netMode, session);
          } else {
            sessionRef.current = session;
            setView('guest');
          }
        }
        if (status === 'closed') {
          sessionRef.current = null;
          arenaRef.current?.dispose();
          arenaRef.current = null;
          engineRef.current?.leaveNet();
          engineRef.current?.returnToTitle();
          setView('menu');
          setNetStatus(null);
          setNetError(null);
          setGuestDuel(null);
        }
      },
      onMessage: (msg: NetMessage) => {
        if (req.role === 'host') {
          engineRef.current?.handleNetMessage(msg);
        } else if (msg.kind === 'snapshot') {
          arenaRef.current?.applySnapshot(msg.snap);
          setGuestDuel(msg.snap.duel);
        }
      },
      onLatency: (ms) => setLatency(ms),
    });
    sessionRef.current = session;
    session.start();
  };

  const leaveNet = () => {
    const session = sessionRef.current;
    sessionRef.current = null;
    session?.close();
    arenaRef.current?.dispose();
    arenaRef.current = null;
    engineRef.current?.leaveNet();
    engineRef.current?.returnToTitle();
    setView('menu');
    setNetStatus(null);
    setNetError(null);
    setGuestDuel(null);
  };

  /** Exit the run cleanly: close any net session, reset the engine to title, show the lobby. */
  const exitToMenu = () => {
    leaveNet();
    setNetStatus(null);
    setNetError(null);
    setGuestDuel(null);
    setShowBarracks(false);
  };

  /* ---------------- Guest arena lifecycle ---------------- */
  useEffect(() => {
    if (view !== 'guest') return;
    const el = guestContainerRef.current;
    const session = sessionRef.current;
    const req = pendingModeRef.current;
    if (!el || !session || !req) return;
    if (req.mode !== 'coop' && req.mode !== 'duel') return;

    const arena = new RemoteArena(el, req.mode, {
      onHud: (h) => setGuestHud(h),
      onLabel: pushLabel,
      onInput: (input: ClientInput) => session.send({ kind: 'input', input }),
    }, loadSettings());
    arenaRef.current = arena;

    const onKey = (e: KeyboardEvent) => {
      if (e.code === 'Escape') leaveNet();
    };
    window.addEventListener('keydown', onKey);
    return () => {
      window.removeEventListener('keydown', onKey);
      arena.dispose();
      arenaRef.current = null;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [view]);

  const cursorClass =
    activeHud.phase !== 'playing'
      ? 'cursor-default'
      : activeHud.grabbing
      ? 'cursor-grabbing'
      : activeHud.mouseMode === 'grab' || activeHud.hoverTarget
      ? 'cursor-grab'
      : 'cursor-crosshair';

  return (
    <div className={`relative h-screen w-screen overflow-hidden bg-stone-950 ${cursorClass}`}>
      {/* Host / solo canvas (stays mounted as the living menu backdrop) */}
      <div
        ref={containerRef}
        className={`h-full w-full ${view === 'guest' ? 'pointer-events-none opacity-0' : ''}`}
      />

      {/* Guest canvas */}
      {view === 'guest' && (
        <div ref={guestContainerRef} className="absolute inset-0 h-full w-full" />
      )}

      {/* Ambient embers */}
      <div className="pointer-events-none fixed inset-0 z-[4] overflow-hidden">
        {EMBERS.map((e, i) => (
          <span
            key={i}
            className="ember absolute bottom-0 rounded-full bg-orange-400/50 blur-[1px]"
            style={{
              left: `${e.left}%`,
              width: e.size,
              height: e.size,
              animationDelay: `${e.delay}s`,
              animationDuration: `${e.duration}s`,
            }}
          />
        ))}
      </div>

      {/* Damage vignette */}
      {activeHud.phase === 'playing' && hurtKey > 0 && (
        <div
          key={hurtKey}
          className="animate-hurt pointer-events-none fixed inset-0 z-[6]"
          style={{
            background:
              'radial-gradient(ellipse at center, rgba(0,0,0,0) 45%, rgba(153,27,27,0.55) 100%)',
          }}
        />
      )}

      {/* Berserk vignette */}
      {activeHud.phase === 'playing' && activeHud.berserkActive && (
        <div
          className="animate-pulse pointer-events-none fixed inset-0 z-[5]"
          style={{
            background:
              'radial-gradient(ellipse at center, rgba(0,0,0,0) 52%, rgba(185,28,28,0.42) 100%)',
          }}
        />
      )}

      {/* Rampage flow glow — the screen edges heat up with the combo tier */}
      {activeHud.phase === 'playing' && activeHud.combo.tierIndex >= 1 && (
        <div
          className="pointer-events-none fixed inset-0 z-[5]"
          style={{
            background: `radial-gradient(ellipse at center, rgba(0,0,0,0) 58%, ${activeHud.combo.glow} 125%)`,
            opacity: Math.min(0.9, 0.28 + activeHud.combo.tierIndex * 0.16 + activeHud.combo.flash * 0.2),
            transition: 'opacity 160ms linear',
          }}
        />
      )}

      {/* Slow-motion finisher: cinematic letterbox + cool desaturation wash */}
      {activeHud.phase === 'playing' && activeHud.slowmoActive && (
        <div className="pointer-events-none fixed inset-0 z-[7]">
          <div className="absolute inset-x-0 top-0 h-[7vh] bg-gradient-to-b from-black/85 to-transparent" />
          <div className="absolute inset-x-0 bottom-0 h-[7vh] bg-gradient-to-t from-black/85 to-transparent" />
          <div className="absolute inset-0" style={{ boxShadow: 'inset 0 0 180px rgba(10,12,20,0.55)' }} />
        </div>
      )}

      {view === 'guest' ? (
        <HudOverlay
          hud={{ ...guestHud, phase: 'playing' }}
          floatingLabels={floatingLabels}
          duel={guestDuel}
          netInfo={{ role: 'guest', latency, code: sessionRef.current?.roomCode ?? '' }}
          onToggleMouseMode={() => undefined}
          onSelectWeapon={() => undefined}
          onTriggerAbility={() => undefined}
          onToggleMute={() => undefined}
          onPause={leaveNet}
          onExitToMenu={exitToMenu}
        />
      ) : (
        activeHud.phase !== 'title' && (
          <HudOverlay
            hud={activeHud}
            floatingLabels={floatingLabels}
            duel={null}
            netInfo={
              engineRef.current && engineRef.current.getNetMode() !== 'solo'
                ? {
                    role: 'host',
                    latency,
                    code: sessionRef.current?.roomCode ?? '',
                  }
                : null
            }
            onToggleMouseMode={() => engineRef.current?.toggleMouseMode()}
            onSelectWeapon={(id) => engineRef.current?.selectWeapon(id)}
            onTriggerAbility={(key) => engineRef.current?.triggerAbilityFromHud(key)}
            onToggleMute={() => engineRef.current?.toggleMute()}
            onPause={() => engineRef.current?.pauseGame()}
            onExitToMenu={exitToMenu}
          />
        )
      )}

      {activeHud.tutorial && view === 'host' && (
        <TutorialOverlay
          view={activeHud.tutorial}
          onDismiss={() => engineRef.current?.tutorialDismiss()}
          onSkip={() => engineRef.current?.tutorialSkip()}
        />
      )}

      {touchUi && (view === 'guest' || activeHud.phase === 'playing') && (
        <TouchControls
          hud={view === 'guest' ? { ...guestHud, phase: 'playing', finisher: null } : activeHud}
          autoAttack={settings.touchAutoAttack}
          onToggleAutoAttack={() => updateSettings({ touchAutoAttack: !settings.touchAutoAttack })}
        />
      )}

      {activeHud.phase === 'level_up' && (
        <FitScreen zIndex={30}>
        <LevelUpModal
          level={activeHud.level}
          choices={activeHud.pendingLevelChoices}
          onPick={(optId) => {
            if (view === 'guest') sessionRef.current?.send({ kind: 'choice', optionId: optId });
            else engineRef.current?.pickUpgrade(optId);
          }}
        />
        </FitScreen>
      )}

      {activeHud.phase === 'paused' && view === 'host' && (
        <FitScreen zIndex={40}>
        <PauseOverlay
          hud={activeHud}
          records={records}
          settings={settings}
          lang={getLang()}
          netCode={sessionRef.current?.roomCode ?? null}
          netMode={engineRef.current?.getNetMode() ?? 'solo'}
          latency={latency}
          onSettingsChange={updateSettings}
          onResume={() => engineRef.current?.resumeGame()}
          onRestart={() => engineRef.current?.startNewGame()}
          onToggleMute={() => engineRef.current?.toggleMute()}
          onLeaveNet={leaveNet}
          onExitToMenu={exitToMenu}
        />
        </FitScreen>
      )}

      {(view === 'menu' || activeHud.phase === 'title') && view !== 'guest' && (
        <FitScreen zIndex={20}>
        <LobbyScreen
          records={records}
          meta={meta}
          settings={settings}
          onSettingsChange={updateSettings}
          onOpenBarracks={() => setShowBarracks(true)}
          onStartSolo={() => {
            setView('host');
            engineRef.current?.startNewGame();
          }}
          onStartTutorial={() => {
            setView('host');
            engineRef.current?.startTutorial();
          }}
          onStartNet={startNet}
          netStatus={netStatus}
          netError={netError}
          selectedLocation={selectedLocation}
          onSelectLocation={(id) => {
            if (engineRef.current?.setLocation(id)) setSelectedLocation(id);
          }}
        />
        </FitScreen>
      )}

      {activeHud.phase === 'game_over' && (
        <FitScreen zIndex={30}>
        <GameOverScreen
          hud={activeHud}
          records={records}
          meta={meta}
          duel={guestDuel}
          isGuest={view === 'guest'}
          onOpenBarracks={() => setShowBarracks(true)}
          onStart={() => {
            if (view === 'guest') leaveNet();
            else engineRef.current?.startNewGame();
          }}
          onLeave={leaveNet}
          onExitToMenu={exitToMenu}
        />
        </FitScreen>
      )}

      {showBarracks && (
        <FitScreen zIndex={50}>
        <PowerUpsScreen
          meta={meta}
          onMetaChange={(next) => {
            setMeta(next);
            engineRef.current?.refreshMeta();
          }}
          onClose={() => setShowBarracks(false)}
        />
        </FitScreen>
      )}
    </div>
  );
}

export default App;
