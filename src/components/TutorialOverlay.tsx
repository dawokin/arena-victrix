import React from 'react';
import { Check, GraduationCap, X } from 'lucide-react';
import { useT } from '../game/i18n';
import type { TutorialView } from '../game/tutorial';

/**
 * The training level's UI: a popup per mechanic (the world is frozen while it is open) and a
 * slim objective pill while you practise. Nothing here appears in normal play.
 */

interface TutorialOverlayProps {
  view: TutorialView;
  onDismiss: () => void;
  onSkip: () => void;
}

export const TutorialOverlay: React.FC<TutorialOverlayProps> = ({ view, onDismiss, onSkip }) => {
  const t = useT();
  const lines = view.text.split('\n').filter((l) => l.trim().length > 0);
  const pct = view.need > 0 ? Math.round((view.progress / view.need) * 100) : 0;
  const cleared = view.phase === 'clear';

  if (view.blocking) {
    return (
      <div className="fixed inset-0 z-[45] flex items-center justify-center bg-stone-950/60 p-3 backdrop-blur-[2px] compact:p-2">
        <div className="w-full max-w-md rounded-2xl border border-amber-400/50 bg-stone-950/95 p-5 shadow-2xl compact:max-w-xl compact:p-3">
          <div className="mb-2 flex items-center justify-between gap-3 compact:mb-1">
            <span className="flex items-center gap-1.5 text-[10px] font-extrabold uppercase tracking-imperial text-amber-400">
              <GraduationCap className="h-3.5 w-3.5" /> {t('tutorial.label')}
            </span>
            <span className="text-[10px] font-bold text-stone-400">
              {view.stepIndex + 1} / {view.total}
            </span>
          </div>
          <div className="mb-3 h-1 overflow-hidden rounded-full bg-stone-800 compact:mb-2">
            <div
              className="h-full bg-gradient-to-r from-amber-500 to-yellow-300 transition-all"
              style={{ width: `${((view.stepIndex + 1) / view.total) * 100}%` }}
            />
          </div>
          <h2 className="font-display mb-2 text-xl font-black tracking-imperial text-amber-50 compact:mb-1 compact:text-base">
            {view.title}
          </h2>
          <div className="space-y-1.5 text-sm leading-relaxed text-stone-200 compact:space-y-1 compact:text-[13px] compact:leading-snug">
            {lines.map((l, i) => (
              <p key={i}>{l}</p>
            ))}
          </div>
          {view.taskText && (
            <div className="mt-3 rounded-lg border border-amber-500/30 bg-amber-500/10 px-3 py-1.5 text-xs font-bold text-amber-200 compact:mt-2 compact:py-1">
              {t('tutorial.task')}: {view.taskText}
            </div>
          )}
          <div className="mt-4 flex items-center gap-2 compact:mt-2.5">
            <button
              onClick={onDismiss}
              className="flex-1 rounded-xl border border-amber-300/70 bg-gradient-to-r from-amber-600 to-yellow-500 px-4 py-2.5 font-display text-sm font-black tracking-imperial text-stone-950 active:scale-[0.98] compact:py-1.5"
            >
              {view.button}
            </button>
            <button
              onClick={onSkip}
              className="rounded-xl border border-stone-700 bg-stone-900 px-3 py-2.5 text-xs font-bold text-stone-400 hover:border-stone-500 hover:text-stone-200 compact:py-1.5"
            >
              {t('tutorial.skip')}
            </button>
          </div>
        </div>
      </div>
    );
  }

  // Practising: a slim objective pill under the top bar.
  return (
    <div
      className="pointer-events-none fixed inset-x-0 top-14 z-[44] flex justify-center px-2 compact:top-[52px]"
      style={{ paddingLeft: 'max(8px, env(safe-area-inset-left))', paddingRight: 'max(8px, env(safe-area-inset-right))' }}
    >
      <div
        className={`pointer-events-auto flex min-w-[220px] max-w-[min(520px,92vw)] items-center gap-2.5 rounded-xl border px-3 py-1.5 shadow-lg backdrop-blur ${
          cleared ? 'border-emerald-400/70 bg-emerald-950/85' : 'border-amber-400/50 bg-stone-950/85'
        }`}
      >
        <span
          className={`flex h-6 w-6 shrink-0 items-center justify-center rounded-full ${
            cleared ? 'bg-emerald-500 text-stone-950' : 'bg-amber-500/20 text-amber-300'
          }`}
        >
          {cleared ? <Check className="h-4 w-4" /> : <GraduationCap className="h-3.5 w-3.5" />}
        </span>
        <div className="min-w-0 flex-1">
          <div className="truncate text-[12px] font-bold leading-tight text-amber-50">
            {cleared ? t('tutorial.done') : view.taskText}
          </div>
          {!cleared && view.need > 1 && (
            <div className="mt-1 flex items-center gap-2">
              <div className="h-1.5 flex-1 overflow-hidden rounded-full bg-stone-800">
                <div className="h-full bg-gradient-to-r from-amber-500 to-yellow-300 transition-all" style={{ width: `${pct}%` }} />
              </div>
              <span className="text-[10px] font-extrabold text-amber-300">
                {Math.floor(view.progress)}/{view.need}
              </span>
            </div>
          )}
        </div>
        <button
          onClick={onSkip}
          aria-label={t('tutorial.skip')}
          className="flex h-6 w-6 shrink-0 items-center justify-center rounded-full border border-stone-700 text-stone-400 hover:border-stone-500 hover:text-stone-200"
        >
          <X className="h-3.5 w-3.5" />
        </button>
      </div>
    </div>
  );
};

export default TutorialOverlay;
