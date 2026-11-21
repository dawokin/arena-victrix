/**
 * Interactive tutorial: a scripted training level where every mechanic gets a short popup and a
 * hands-on task (hit the dummy, block a red swing, parry a green one, cast an ability …).
 *
 * Pure logic only (no Three.js): the engine feeds it gameplay events and applies the "setup"
 * commands it hands back (spawn dummies, grant an ability …). That keeps it easy to test.
 *
 * Writing rules for the texts: gamer tone, 1–3 short lines, one idea per popup. The main game
 * itself has NO hints at all — everything is taught here, once.
 */

export type Lang = 'en' | 'ru';
export interface Bi {
  en: string;
  ru: string;
}
/** Wording per platform: the touch version never mentions the keyboard or the mouse. */
export interface Variant {
  pc: Bi;
  touch: Bi;
}

export type TutorialEventType =
  | 'moved'
  | 'dummyHit'
  | 'blocked'
  | 'counter'
  | 'dash'
  | 'ability'
  | 'special'
  | 'thrown'
  | 'berserk'
  | 'summon'
  | 'weapon';

export interface TutorialEvent {
  type: TutorialEventType;
  /** e.g. the ability id for 'ability' events. */
  id?: string;
  /** How much to add to the task's progress (default 1; metres for 'moved'). */
  amount?: number;
}

/** Commands the engine carries out when a step starts. */
export type TutorialSetup =
  | 'clear'
  | 'center'
  | 'dummy'
  | 'dummies_ring'
  | 'dummies_line'
  | 'dummy_pair'
  | 'sparring_red'
  | 'sparring_green'
  | 'give_whirlwind'
  | 'give_pilum'
  | 'full_rage'
  | 'gold'
  | 'near_stands'
  | 'second_weapon';

export interface TutorialTask {
  text: Variant;
  need: number;
  event: TutorialEventType;
  /** Only events with this id count (omit = any). */
  eventId?: string;
}

export interface TutorialStep {
  id: string;
  title: Bi;
  teach: Variant;
  task?: TutorialTask;
  setup: TutorialSetup[];
  /** Label of the popup's main button (default "Got it"). */
  button?: Bi;
}

const same = (b: Bi): Variant => ({ pc: b, touch: b });

export const TUTORIAL_STEPS: readonly TutorialStep[] = [
  {
    id: 'intro',
    title: { en: 'Welcome to the sand', ru: 'Добро пожаловать на песок' },
    teach: same({
      en: "Quick training, a couple of minutes.\nNobody can kill you here — poke around, mess up.\nNot needed? Skip it any time.",
      ru: 'Быстрый тренинг, пара минут.\nЗдесь тебя не убьют — пробуй, ломай, косячь.\nНе надо? Пропусти в любой момент.',
    }),
    setup: ['clear', 'center'],
    button: { en: "Let's go", ru: 'Погнали' },
  },
  {
    id: 'move',
    title: { en: 'Get moving', ru: 'Ноги в руки' },
    teach: {
      pc: {
        en: 'WASD — run.\nThe mouse decides where you look and where you hit.',
        ru: 'WASD — бег.\nМышка решает, куда ты смотришь и куда бьёшь.',
      },
      touch: {
        en: 'Left stick — run.\nYour gladiator looks where he runs.',
        ru: 'Левый стик — бег.\nГерой смотрит туда, куда бежит.',
      },
    },
    task: { text: same({ en: 'Run 12 meters', ru: 'Пробеги 12 метров' }), need: 12, event: 'moved' },
    setup: ['clear'],
  },
  {
    id: 'attack',
    title: { en: 'Hit first', ru: 'Бей первым' },
    teach: {
      pc: {
        en: 'Left mouse — strike. Hold it for a combo.\nHit an enemy in the back for ×1.8 damage.',
        ru: 'ЛКМ — удар. Зажми — серия.\nУдар в спину — ×1.8 урона. Заходи за врага.',
      },
      touch: {
        en: 'Sword button — strike. Hold it for a combo.\nIt turns you to the nearest enemy by itself.\nHit an enemy in the back for ×1.8 damage.',
        ru: 'Кнопка с мечом — удар. Зажми — серия.\nОна сама поворачивает к ближайшему врагу.\nУдар в спину — ×1.8 урона. Заходи за врага.',
      },
    },
    task: { text: same({ en: 'Hit the dummy 4 times', ru: 'Ударь манекен 4 раза' }), need: 4, event: 'dummyHit' },
    setup: ['clear', 'dummy'],
  },
  {
    id: 'block',
    title: { en: 'Your shield', ru: 'Щит — твой друг' },
    teach: {
      pc: {
        en: "Enemy weapon glows RED? Can't be parried — hide behind the shield.\nHold the right mouse button.\nRaise it at the last moment for a perfect parry: stun.",
        ru: 'Оружие врага горит КРАСНЫМ? Такой удар не отразить — прячься за щит.\nДержи правую кнопку мыши.\nПоднял в последний миг — идеальный парри и стан.',
      },
      touch: {
        en: "Enemy weapon glows RED? Can't be parried — hide behind the shield.\nHold the Block button.\nRaise it at the last moment for a perfect parry: stun.",
        ru: 'Оружие врага горит КРАСНЫМ? Такой удар не отразить — прячься за щит.\nДержи кнопку «Блок».\nПоднял в последний миг — идеальный парри и стан.',
      },
    },
    task: { text: same({ en: 'Block 3 hits', ru: 'Заблокируй 3 удара' }), need: 3, event: 'blocked' },
    setup: ['clear', 'sparring_red'],
  },
  {
    id: 'counter',
    title: { en: 'Green is a gift', ru: 'Зелёный — подарок' },
    teach: same({
      en: 'Weapon glows GREEN? That strike can be turned against him.\nBlock it: big counter, HP back and gold.',
      ru: 'Оружие светится ЗЕЛЁНЫМ? Этот удар можно обернуть против врага.\nЗаблокируй его: мощная контратака, лечение и золото.',
    }),
    task: { text: same({ en: 'Block 2 green strikes', ru: 'Заблокируй 2 зелёных удара' }), need: 2, event: 'counter' },
    setup: ['clear', 'sparring_green'],
  },
  {
    id: 'dash',
    title: { en: "Don't stand still", ru: 'Не стой столбом' },
    teach: {
      pc: {
        en: 'Shift — dash. It costs a charge, then recharges: no spam.\nWith a spear the dash is a lunge at the cursor.',
        ru: 'Shift — рывок. Тратит заряд, потом перезарядка — не спамь.\nС копьём рывок — выпад в сторону курсора.',
      },
      touch: {
        en: 'Dash button. It costs a charge, then recharges: no spam.\nWith a spear the dash is a lunge forward.',
        ru: 'Кнопка «Рывок». Тратит заряд, потом перезарядка — не спамь.\nС копьём рывок — выпад вперёд.',
      },
    },
    task: { text: same({ en: 'Dash away 3 times', ru: 'Увернись рывком 3 раза' }), need: 3, event: 'dash' },
    setup: ['clear', 'sparring_red'],
  },
  {
    id: 'ability_whirlwind',
    title: { en: 'Abilities: Whirlwind', ru: 'Способности: Вихрь' },
    teach: {
      pc: {
        en: 'You pick abilities (E and R) on level-up from a pool of 10.\nI gave you two to try. First: Whirlwind hits everyone around you.\nPress E.',
        ru: 'Способности (E и R) выбираешь при повышении уровня из 10 штук.\nСейчас дал две для пробы. Первая — Вихрь: бьёт всех вокруг.\nЖми E.',
      },
      touch: {
        en: 'You pick abilities on level-up from a pool of 10.\nI gave you two to try. First: Whirlwind hits everyone around you.\nTap its button, right above the sword.',
        ru: 'Способности выбираешь при повышении уровня из 10 штук.\nСейчас дал две для пробы. Первая — Вихрь: бьёт всех вокруг.\nЖми её кнопку — справа над мечом.',
      },
    },
    task: { text: same({ en: 'Spin up a Whirlwind in the crowd', ru: 'Закрути Вихрь в толпе' }), need: 1, event: 'ability', eventId: 'whirlwind' },
    setup: ['clear', 'give_whirlwind', 'give_pilum', 'dummies_ring'],
  },
  {
    id: 'ability_pilum',
    title: { en: 'Abilities: Pilum Volley', ru: 'Способности: Пилумы' },
    teach: {
      pc: {
        en: 'Second: Pilum Volley. Three javelins in a line, they pierce up to 3 enemies.\nAim at the row and press R.',
        ru: 'Вторая — Пилумы. Три копья по прямой, пробивают до 3 врагов.\nНаведи мышь на ряд и жми R.',
      },
      touch: {
        en: 'Second: Pilum Volley. Three javelins in a line, they pierce up to 3 enemies.\nPoint the right stick at the row and tap the button.',
        ru: 'Вторая — Пилумы. Три копья по прямой, пробивают до 3 врагов.\nНаведи правым стиком на ряд и жми кнопку.',
      },
    },
    task: { text: same({ en: 'Throw pila at the row', ru: 'Метни пилумы в ряд' }), need: 1, event: 'ability', eventId: 'pilum_volley' },
    setup: ['clear', 'dummies_line'],
  },
  {
    id: 'ability_more',
    title: { en: "There's more", ru: 'А ещё есть' },
    teach: same({
      en: 'Testudo armor, Chain Hook, Sand, Greek Fire, Thirst, War Cry, Seismic Leap, Rally.\nBuild a kit that suits you — you pick on every level-up.',
      ru: 'Черепаха (броня), Цепь, Песок, Греческий огонь, Жажда, Боевой клич, Прыжок, Сбор союзников.\nСобери набор под себя — выбор на каждом уровне.',
    }),
    setup: ['clear'],
  },
  {
    id: 'special',
    title: { en: 'Signature move', ru: 'Фирменный приём' },
    teach: {
      pc: {
        en: "Q — your weapon's special. With a shield it is a bash: throws enemies back.\nUpgrade it later to stun.",
        ru: 'Q — приём твоего оружия. Со щитом это удар щитом: отшвыривает врагов.\nПрокачай — начнёт оглушать.',
      },
      touch: {
        en: "The special button on the left — your weapon's signature move.\nWith a shield it is a bash: throws enemies back.\nUpgrade it later to stun.",
        ru: 'Кнопка приёма слева — фирменный удар оружия.\nСо щитом это удар щитом: отшвыривает врагов.\nПрокачай — начнёт оглушать.',
      },
    },
    task: { text: same({ en: 'Knock the dummy back', ru: 'Отшвырни манекен приёмом' }), need: 1, event: 'special' },
    setup: ['clear', 'dummy'],
  },
  {
    id: 'grab',
    title: { en: 'Grab and throw', ru: 'Хват и бросок' },
    teach: {
      pc: {
        en: 'G: tap — shove, hold — grab. Let go — throw.\nThrow enemies into each other and into traps.',
        ru: 'G: тап — толчок, удержание — хват. Отпустил — бросок.\nШвыряй врагов друг в друга и в ловушки.',
      },
      touch: {
        en: 'Grab button: tap — shove, hold — grab. Let go — throw.\nThrow enemies into each other and into traps.',
        ru: 'Кнопка «Хват»: тап — толчок, удержание — хват. Отпустил — бросок.\nШвыряй врагов друг в друга и в ловушки.',
      },
    },
    task: { text: same({ en: 'Lift and throw a dummy', ru: 'Подними и брось манекен' }), need: 1, event: 'thrown' },
    setup: ['clear', 'dummy_pair'],
  },
  {
    id: 'rage',
    title: { en: 'Rage', ru: 'Ярость' },
    teach: {
      pc: {
        en: 'Your hits fill the Rage bar. Full — hit F for Berserk: more damage and speed.\nThe shield drops, and exhaustion follows.',
        ru: 'Удары копят Ярость. Шкала полна — жми F: Берсерк, больше урона и скорости.\nЩит опускается, а после — усталость.',
      },
      touch: {
        en: 'Your hits fill the Rage bar. Full — tap the Rage button for Berserk: more damage and speed.\nThe shield drops, and exhaustion follows.',
        ru: 'Удары копят Ярость. Шкала полна — жми «Ярость»: Берсерк, больше урона и скорости.\nЩит опускается, а после — усталость.',
      },
    },
    task: { text: same({ en: 'Go Berserk', ru: 'Включи Берсерка' }), need: 1, event: 'berserk' },
    setup: ['clear', 'dummies_ring', 'full_rage'],
  },
  {
    id: 'crowd',
    title: { en: 'The crowd is yours', ru: 'Толпа на твоей стороне' },
    teach: {
      pc: {
        en: 'Spectators in the stands can fight for you — for gold.\nRun to the wall and press T.',
        ru: 'Зрители на трибунах могут драться за тебя — за золото.\nПодбеги к стене и жми T.',
      },
      touch: {
        en: 'Spectators in the stands can fight for you — for gold.\nRun to the wall and tap Summon.',
        ru: 'Зрители на трибунах могут драться за тебя — за золото.\nПодбеги к стене и жми «Призыв».',
      },
    },
    task: { text: same({ en: 'Recruit a spectator', ru: 'Призови бойца из толпы' }), need: 1, event: 'summon' },
    setup: ['clear', 'gold', 'near_stands'],
  },
  {
    id: 'weapons',
    title: { en: 'Arsenal', ru: 'Арсенал' },
    teach: {
      pc: {
        en: 'Keys 1–5 swap weapons. Each has its own style and special.\nI unlocked one more for you.',
        ru: 'Цифры 1–5 меняют оружие. У каждого свой стиль и свой приём.\nОткрыл тебе ещё одно.',
      },
      touch: {
        en: 'The Weapon button cycles through your arms. Each has its own style and special.\nI unlocked one more for you.',
        ru: 'Кнопка «Оружие» листает арсенал. У каждого свой стиль и свой приём.\nОткрыл тебе ещё одно.',
      },
    },
    task: { text: same({ en: 'Swap your weapon', ru: 'Смени оружие' }), need: 1, event: 'weapon' },
    setup: ['clear', 'second_weapon', 'dummy'],
  },
  {
    id: 'archers',
    title: { en: 'Archers', ru: 'Лучники' },
    teach: same({
      en: "A single arrow is usually red — dodge it.\nA volley always hides a green arrow: block it and it flies back at the archer.",
      ru: 'Одиночная стрела обычно красная — уворачивайся.\nВ залпе всегда есть зелёная: заблокируй — и она вернётся лучнику.',
    }),
    setup: ['clear'],
  },
  {
    id: 'bosses',
    title: { en: 'Bosses', ru: 'Боссы' },
    teach: {
      pc: {
        en: 'Every 5th wave a boss shows up — a different one on every arena: lightning, meteors, ice, sand.\nTheir special strikes are red: dodge.\nWhen a boss is nearly dead, get close and press X for a flashy execution.',
        ru: 'Каждую 5-ю волну выходит босс — на каждой арене свой: молнии, метеориты, лёд, песок.\nИх особые удары красные: уворачивайся.\nКогда босс почти убит — подойди и жми X: эффектное добивание.',
      },
      touch: {
        en: 'Every 5th wave a boss shows up — a different one on every arena: lightning, meteors, ice, sand.\nTheir special strikes are red: dodge.\nWhen a boss is nearly dead, a Finish button pops up — get close and tap it for a flashy execution.',
        ru: 'Каждую 5-ю волну выходит босс — на каждой арене свой: молнии, метеориты, лёд, песок.\nИх особые удары красные: уворачивайся.\nКогда босс почти убит, появляется кнопка «Добить» — подойди и жми: эффектное добивание.',
      },
    },
    setup: ['clear'],
  },
  {
    id: 'finale',
    title: { en: "You're ready", ru: 'Ты готов' },
    teach: same({
      en: 'Endless waves, gold for upgrades in the Barracks, five arenas to conquer.\nGood luck, gladiator!',
      ru: 'Бесконечные волны, золото на улучшения в Казармах, пять арен для покорения.\nУдачи, гладиатор!',
    }),
    setup: ['clear'],
    button: { en: 'To the menu', ru: 'В меню' },
  },
];

/* ------------------------------------------------------------------ */
/* Runtime                                                              */
/* ------------------------------------------------------------------ */

export type TutorialPhase = 'teach' | 'task' | 'clear';

/** What the UI needs to draw. */
export interface TutorialView {
  stepIndex: number;
  total: number;
  phase: TutorialPhase;
  title: string;
  /** Popup body (teach phase). */
  text: string;
  /** Short objective (task / clear phases); empty for info-only steps. */
  taskText: string;
  progress: number;
  need: number;
  /** True while a popup is showing: the simulation is frozen. */
  blocking: boolean;
  button: string;
  touch: boolean;
}

/** Seconds the "done!" flash stays before the next step begins. */
export const CLEAR_DELAY = 1.3;

export function pickText(v: Variant, touch: boolean, lang: Lang): string {
  return (touch ? v.touch : v.pc)[lang];
}

export class TutorialController {
  stepIndex = 0;
  phase: TutorialPhase = 'teach';
  progress = 0;
  finished = false;
  private clearTimer = 0;
  private pending: TutorialSetup[];

  constructor(
    readonly touch: boolean,
    private readonly steps: readonly TutorialStep[] = TUTORIAL_STEPS
  ) {
    this.pending = [...this.steps[0].setup];
  }

  get step(): TutorialStep {
    return this.steps[Math.min(this.stepIndex, this.steps.length - 1)];
  }

  /** True while a popup is open (the world freezes until the player taps "Got it"). */
  get blocking(): boolean {
    return !this.finished && this.phase === 'teach';
  }

  /** Setup commands queued by a newly started step (returned once). */
  consumeSetups(): TutorialSetup[] {
    const out = this.pending;
    this.pending = [];
    return out;
  }

  /** The player closed the popup. */
  dismiss(): void {
    if (this.finished || this.phase !== 'teach') return;
    if (this.step.task) {
      this.phase = 'task';
      this.progress = 0;
    } else {
      this.advance();
    }
  }

  skip(): void {
    this.finished = true;
    this.pending = [];
  }

  /** Feed a gameplay event; only the current task's event counts. */
  emit(ev: TutorialEvent): void {
    if (this.finished || this.phase !== 'task') return;
    const task = this.step.task;
    if (!task || ev.type !== task.event) return;
    if (task.eventId !== undefined && ev.id !== task.eventId) return;
    this.progress = Math.min(task.need, this.progress + (ev.amount ?? 1));
    if (this.progress >= task.need) {
      this.phase = 'clear';
      this.clearTimer = CLEAR_DELAY;
    }
  }

  update(dt: number): void {
    if (this.finished || this.phase !== 'clear') return;
    this.clearTimer -= dt;
    if (this.clearTimer <= 0) this.advance();
  }

  private advance(): void {
    this.stepIndex += 1;
    if (this.stepIndex >= this.steps.length) {
      this.stepIndex = this.steps.length - 1;
      this.finished = true;
      return;
    }
    this.phase = 'teach';
    this.progress = 0;
    this.pending.push(...this.step.setup);
  }

  view(lang: Lang): TutorialView {
    const s = this.step;
    return {
      stepIndex: this.stepIndex,
      total: this.steps.length,
      phase: this.phase,
      title: s.title[lang],
      text: pickText(s.teach, this.touch, lang),
      taskText: s.task ? pickText(s.task.text, this.touch, lang) : '',
      progress: this.progress,
      need: s.task?.need ?? 0,
      blocking: this.blocking,
      button: (s.button ?? { en: 'Got it', ru: 'Понял' })[lang],
      touch: this.touch,
    };
  }
}

/* ------------------------------------------------------------------ */
/* "Seen it" flag                                                       */
/* ------------------------------------------------------------------ */

const DONE_KEY = 'arena-victrix.tutorial.done';

export function isTutorialDone(): boolean {
  try {
    return typeof window !== 'undefined' && window.localStorage.getItem(DONE_KEY) === '1';
  } catch {
    return false;
  }
}

export function markTutorialDone(): void {
  try {
    if (typeof window !== 'undefined') window.localStorage.setItem(DONE_KEY, '1');
  } catch {
    // storage may be unavailable (private mode) — the tutorial is just offered again
  }
}
