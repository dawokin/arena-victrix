export interface ArenaRecords {
  bestTime: number;
  bestKills: number;
  bestLevel: number;
  bestRenown: number;
  bestStreak: number;
  runs: number;
}

export interface ArenaRunResult {
  time: number;
  kills: number;
  level: number;
  renown: number;
  streak: number;
  contracts: number;
}

const STORAGE_KEY = 'arena-victrix-records-v1';

const EMPTY_RECORDS: ArenaRecords = {
  bestTime: 0,
  bestKills: 0,
  bestLevel: 1,
  bestRenown: 0,
  bestStreak: 0,
  runs: 0,
};

export function loadRecords(): ArenaRecords {
  if (typeof window === 'undefined') return { ...EMPTY_RECORDS };
  try {
    const raw = window.localStorage.getItem(STORAGE_KEY);
    if (!raw) return { ...EMPTY_RECORDS };
    const parsed = JSON.parse(raw) as Partial<ArenaRecords>;
    return {
      bestTime: Number(parsed.bestTime) || 0,
      bestKills: Number(parsed.bestKills) || 0,
      bestLevel: Math.max(1, Number(parsed.bestLevel) || 1),
      bestRenown: Number(parsed.bestRenown) || 0,
      bestStreak: Number(parsed.bestStreak) || 0,
      runs: Number(parsed.runs) || 0,
    };
  } catch {
    return { ...EMPTY_RECORDS };
  }
}

export function recordArenaRun(run: ArenaRunResult): ArenaRecords {
  const previous = loadRecords();
  const next: ArenaRecords = {
    bestTime: Math.max(previous.bestTime, Math.round(run.time)),
    bestKills: Math.max(previous.bestKills, Math.round(run.kills)),
    bestLevel: Math.max(previous.bestLevel, Math.round(run.level)),
    bestRenown: Math.max(previous.bestRenown, Math.round(run.renown)),
    bestStreak: Math.max(previous.bestStreak, Math.round(run.streak)),
    runs: previous.runs + 1,
  };
  try {
    window.localStorage.setItem(STORAGE_KEY, JSON.stringify(next));
  } catch {
    // Storage can be unavailable in private modes; records remain in memory for this run.
  }
  return next;
}
