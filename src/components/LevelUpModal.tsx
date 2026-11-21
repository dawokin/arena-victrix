import React from 'react';
import { Crown, Flame, Shield, Sparkles, Swords, Users, Wind } from 'lucide-react';
import { WEAPONS } from '../game/catalog';
import { tr, useT } from '../game/i18n';
import { UpgradeOption } from '../game/types';

interface LevelUpModalProps {
  level: number;
  choices: UpgradeOption[];
  onPick: (optionId: string) => void;
}

export const LevelUpModal: React.FC<LevelUpModalProps> = ({ level, choices, onPick }) => {
  const t = useT();
  return (
    <div className="fixed inset-0 z-30 flex items-center justify-center bg-stone-950/75 p-4 backdrop-blur-sm compact:p-2">
      <div className="w-full max-w-4xl rounded-2xl border border-amber-400/40 bg-gradient-to-b from-stone-900 to-stone-950 p-6 shadow-2xl compact:p-3">
        <div className="mb-5 text-center compact:mb-1.5">
          <div className="mb-1 compact:hidden inline-flex items-center gap-2 rounded-full border border-amber-400/40 bg-amber-500/15 px-3 py-1 text-xs font-extrabold uppercase tracking-widest text-amber-300">
            <Crown className="h-3.5 w-3.5" />
            {t('level.badge', { l: level })}
          </div>
          <h2 className="font-display text-2xl font-black tracking-imperial text-amber-50 compact:text-base">
            {t('level.title')}
          </h2>
          <p className="text-xs text-stone-400 compact:hidden">
            {t('level.subtitle')}
          </p>
        </div>

        <div className="grid grid-cols-1 gap-4 md:grid-cols-3 compact:grid-cols-3 compact:gap-2">
          {choices.map((opt) => {
            const wepStats = opt.weaponId ? WEAPONS[opt.weaponId] : null;
            return (
              <button
                key={opt.id}
                onClick={() => onPick(opt.id)}
                className="group flex flex-col justify-between rounded-xl border border-stone-700/90 bg-stone-900/90 p-4 text-left transition hover:-translate-y-1 hover:border-amber-400 hover:bg-stone-800/95 hover:shadow-[0_10px_30px_rgba(245,158,11,0.2)] compact:p-2"
              >
                <div>
                  <div className="mb-3 flex items-center justify-between compact:mb-1">
                    <span
                      className="rounded-md px-2 py-0.5 text-[10px] font-black uppercase tracking-wider text-stone-950"
                      style={{ backgroundColor: opt.accentColor }}
                    >
                      {tr(opt.badge)}
                    </span>
                    <CategoryIcon category={opt.category} />
                  </div>

                  <div className="text-[10px] font-bold uppercase tracking-wider text-amber-400/90">
                    {tr(opt.subtitle)}
                  </div>
                  <h3 className="mb-2 text-lg font-extrabold text-amber-50 group-hover:text-amber-300 compact:mb-1 compact:text-sm">
                    {tr(opt.title)}
                  </h3>
                  <p className="text-xs leading-relaxed text-stone-300 compact:text-[11px] compact:leading-snug">{tr(opt.description)}</p>

                  {wepStats && opt.id.startsWith('unlock_weapon_') && (
                    <div className="mt-3 grid grid-cols-2 gap-1.5 rounded-lg border border-stone-800 bg-stone-950/70 p-2 text-[10px] text-stone-300 compact:mt-1.5 compact:p-1">
                      <div>
                        {tr('Damage')}: <strong className="text-amber-200">{wepStats.damage}</strong>
                      </div>
                      <div>
                        {tr('Reach')}: <strong className="text-sky-300">{wepStats.range}m</strong>
                      </div>
                      <div>
                        {tr('Arc')}: <strong className="text-stone-100">{wepStats.arcDeg}°</strong>
                      </div>
                      <div>
                        {tr('Shove')}: <strong className="text-orange-300">{wepStats.shoveForce}</strong>
                      </div>
                    </div>
                  )}
                </div>

                <div className="mt-4 border-t border-stone-800 pt-2.5 text-center text-xs font-extrabold uppercase tracking-wider text-amber-300 group-hover:text-amber-200 compact:mt-1.5 compact:pt-1 compact:text-[10px]">
                  Claim Blessing →
                </div>
              </button>
            );
          })}
        </div>
      </div>
    </div>
  );
};

const CategoryIcon: React.FC<{ category: UpgradeOption['category'] }> = ({ category }) => {
  if (category === 'weapon') return <Swords className="h-5 w-5 text-amber-300" />;
  if (category === 'shield_bash' || category === 'counter')
    return <Shield className="h-5 w-5 text-emerald-400" />;
  if (category === 'dash') return <Wind className="h-5 w-5 text-orange-300" />;
  if (category === 'conscript') return <Users className="h-5 w-5 text-fuchsia-300" />;
  if (category === 'berserk') return <Flame className="h-5 w-5 text-rose-400" />;
  return <Sparkles className="h-5 w-5 text-purple-300" />;
};
