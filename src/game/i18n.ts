import { stripKeyHints } from './keyHints';
import { touchInput } from './touchInput';
import { useSyncExternalStore } from 'react';
import { ruText as translateContent } from './ru';

export type Lang = 'en' | 'ru';

const STORAGE_KEY = 'arena-victrix-lang';

type Dict = Record<string, string>;

const EN: Dict = {
  // Menu / lobby
  'menu.badge': 'Flavian Amphitheater • Endless Waves',
  'menu.title': 'ARENA VICTRIX',
  'menu.tagline':
    'Hold RMB to block, answer GREEN strikes with a counter, carve backstabs, recruit the crowd for Denarii and spend Laurels on permanent power.',
  'menu.solo': 'Solo Campaign',
  'menu.solo.desc': 'Endless waves, bosses every 5th, full progression',
  'menu.coop': 'Co-op (2 players)',
  'menu.coop.desc': 'Share the sand, the Denarii and the blessings',
  'menu.duel': 'Duel 1v1',
  'menu.duel.desc': 'Best of 3 rounds, no waves, no mercy',
  'menu.host': 'Create room',
  'menu.join': 'Join room',
  'menu.code': 'Room code',
  'menu.code.placeholder': 'e.g. K7M2Q',
  'menu.connect': 'Connect',
  'menu.cancel': 'Cancel',
  'menu.waiting': 'Waiting for a partner…',
  'menu.waiting.hint': 'Share this code. Your friend picks "Join room" and types it in.',
  'menu.connecting': 'Connecting…',
  'menu.connected': 'Partner found — entering the arena',
  'menu.failed': 'Could not reach that room. Check the code or host a local room.',
  'menu.local': 'Local room (same device)',
  'menu.local.desc': 'Two browser tabs on one PC — great for testing co-op and duels',
  'menu.copy': 'Copy code',
  'menu.copied': 'Copied!',
  'menu.play': 'ENTER THE COLOSSEUM',
  'menu.barracks': 'BARRACKS',
  'menu.records': 'Colosseum Records',
  'menu.records.empty': 'No legend recorded yet. Your first run begins the chronicle.',
  'menu.bonuses': 'Barracks bonuses active',
  'menu.bonuses.empty': 'No permanent upgrades yet — Laurels are waiting to be spent.',
  'menu.language': 'Language',
  'menu.settings': 'Settings',
  'menu.back': 'Back',
  'menu.bestWave': 'Best wave',
  'menu.bestKills': 'Best kills',
  'menu.bestTime': 'Best time',
  'menu.bosses': 'Bosses',
  'menu.runs': 'Runs',
  'menu.laurels': 'Laurels',
  'menu.hintline':
    'LMB Strike • RMB Block • G Shove/Grab • T Summon • F Berserk • Q Bash • Shift Dash • ESC Pause',
  'menu.net.online': 'Online via PeerJS relay',
  'menu.net.local': 'Local relay (BroadcastChannel)',
  'menu.feature.block': 'Block & Counter',
  'menu.feature.block.desc': 'Hold RMB; parry GREEN for a burst',
  'menu.feature.backstab': 'Backstab',
  'menu.feature.backstab.desc': 'Exposed spine = ×1.8 damage',
  'menu.feature.berserk': 'Berserk [F]',
  'menu.feature.berserk.desc': 'Full Rage: no shield, all blood',
  'menu.feature.grab': 'Shove & Grab',
  'menu.feature.grab.desc': '[G] tap shoves, hold throws',

  // HUD
  'hud.health': 'HEALTH',
  'hud.glory': 'GLORY XP',
  'hud.crowd': 'Crowd',
  'hud.renown': 'Renown',
  'hud.streak': 'Streak',
  'hud.kills': 'Kills',
  'hud.backstabs': 'Backstabs',
  'hud.parries': 'Parries',
  'hud.tossed': 'Tossed',
  'hud.denarii': 'Denarii',
  'hud.allies': 'Allies',
  'hud.rallied': 'RALLIED',
  'hud.rage': 'RAGE [F]',
  'hud.rage.ready': 'READY — PRESS F',
  'hud.berserk': 'BERSERK',
  'hud.exhausted': 'EXHAUSTED',
  'hud.shieldDown': 'SHIELD DOWN • +40% DMG',
  'hud.wave': 'Wave',
  'hud.nextWaveIn': 'next wave in {s}s',
  'hud.bossAlive': 'slay the warlord to advance',
  'hud.alive': '{a} alive',
  'hud.left': '{l} left',
  'hud.cap': 'cap {c}',
  'hud.armory': 'Armory',
  'hud.rank': 'Rank {r}',
  'hud.level': 'LV',
  'hud.phoenix': 'Phoenix',
  'hud.laurelsIfFall': 'Laurels if you fall now',
  'hud.backstabReady': 'BACKSTAB READY — STRIKE THEIR SPINE!',
  'hud.holding': 'HOLDING:',
  'hud.holding.fighter': '— flick & release to THROW (breaks free in 3s)',
  'hud.holding.spec.in': '— release to place them here!',
  'hud.holding.spec.out': '— quick release: lands beside you • drag onto the sand to place',
  'hud.summonAt': '[T] / click stands: summon {name} — {cost}◎',
  'hud.summonNeed': '(need {n} more)',
  'hud.shoveAt': '[G] shove {name} • hold [G] to grab',
  'hud.grabCd': 'grab {s}s',
  'hud.affixes': 'Elite affixes in play',
  'hud.contract': 'Crowd Contract',
  'hud.contract.reward': 'Reward: {r}',
  'hud.controls': 'Controls Legend',
  'hud.shove': 'Shove',
  'hud.pause': 'Pause',
  'hud.exitMenu': 'MENU',
  'hud.roll': 'Roll',
  'hud.spearCharge': 'Spear Charge',
  'legend.roll': 'Side combat roll (invulnerable)',
  'legend.spearCharge': 'Piercing spear charge',
  'hud.block': 'Block',
  'hud.blocking': 'Blocking',
  'hud.bash': 'Bash',
  'hud.dash': 'Dash',
  'hud.summon': 'Summon',
  'hud.nearStands': 'Near stands',
  'hud.grab.mode': 'LMB: GRAB ON',
  'hud.attack.mode': 'LMB: ATTACK',
  'hud.grab.toggleHint': '[V] toggle • close range',
  'hud.partner': 'Partner',
  'hud.you': 'You',
  'hud.round': 'Round',
  'hud.wins': 'Wins',
  'hud.matchPoint': 'MATCH POINT',
  'hud.net.good': 'Link good',
  'hud.net.fair': 'Link fair',
  'hud.net.bad': 'Link poor',
  'hud.guestHint': 'You are the guest gladiator — host runs the simulation',

  // Legend rows
  'legend.move': 'Move gladiator',
  'legend.lmb': 'Weapon strike',
  'legend.rmb': 'Hold shield block (GREEN = counter)',
  'legend.perfect': 'Tap RMB on a hit: Perfect Parry',
  'hud.perfectParry': 'PERFECT PARRY!',
  'hud.executeReady': 'EXECUTE',
  'legend.gtap': 'Shove nearest (crash = slow)',
  'legend.ghold': 'Grab nearest & throw (cooldown)',
  'legend.t': 'Summon spectator (Denarii)',
  'legend.f': 'Berserk (full Rage)',
  'legend.q': 'Shield bash (shove / stun)',
  'legend.shift': 'Dash charge (ram & push)',
  'legend.er': 'Special abilities',
  'legend.v': 'Mouse grab mode',
  'legend.digits': 'Weapon / zoom',
  'legend.esc': 'Pause & settings',

  // Pause
  'pause.title': 'CATCH YOUR BREATH',
  'pause.badge': 'Arena paused',
  'pause.subtitle': 'The crowd waits. Hold RMB to block. An enemy weapon that glows GREEN can be parried for a massive counter — RED cannot.',
  'pause.options': 'Options',
  'pause.volume': 'Volume',
  'pause.shake': 'Screen shake',
  'pause.numbers': 'Damage numbers',
  'pause.shadows': 'Shadows (perf)',
  'pause.fullscreen': 'Fullscreen',
  'pause.resume': 'RESUME BATTLE',
  'pause.restart': 'Restart',
  'pause.muted': 'Muted',
  'pause.sound': 'Sound',
  'pause.personalBest': 'Personal best',
  'pause.language': 'Language',
  'pause.survived': 'Survived',
  'pause.netStatus': 'Multiplayer',
  'pause.net.host': 'You are hosting room {code}',
  'pause.net.guest': 'You are in room {code}',
  'pause.net.latency': 'Ping {ms} ms',
  'pause.net.leave': 'Leave room',
  'pause.net.left': 'Partner left',

  // Level up
  'level.badge': 'Gladiator level {l} reached',
  'level.title': 'CHOOSE YOUR IMPERIAL BLESSING',
  'level.subtitle': 'Pick a weapon, ability or combat upgrade to survive the escalating Colosseum.',
  'level.claim': 'Claim blessing →',
  'level.newWeapon': 'NEW WEAPON',
  'level.mastery': 'WEAPON MASTERY',

  // Barracks
  'barracks.badge': 'Taberna Lanistae',
  'barracks.title': 'BARRACKS OF GLORY',
  'barracks.subtitle':
    'Spend Laurels earned in the sand on permanent upgrades. They survive every death — the arena does not.',
  'barracks.affordable': '{n} upgrades affordable',
  'barracks.affordableNone': 'win a run to earn more',
  'barracks.career': 'Career',
  'barracks.invested': 'Invested',
  'barracks.maxCost': 'Max cost',
  'barracks.preview': 'Next threat preview',
  'barracks.enemies': 'Enemies',
  'barracks.maxAlive': 'max alive',
  'barracks.statScale': 'Stat scale',
  'barracks.elite': 'elite',
  'barracks.noAffixes': 'No affixes yet — enjoy it.',
  'barracks.maxed': 'MAXED',
  'barracks.cat.offense': 'Offense',
  'barracks.cat.defense': 'Defense',
  'barracks.cat.utility': 'Utility',
  'barracks.cat.economy': 'Economy',
  'barracks.cat.legend': 'Legendary',
  'barracks.all': 'All',

  // Game over
  'over.badge': 'Fallen in Glory',
  'over.title': 'THE CROWD SALUTES YOU',
  'over.fell': 'Fell on Wave {w} — {t} • survived {time} • Level {l} • {r} Renown',
  'over.banked': '+{n} Laurels banked',
  'over.spend': 'SPEND LAURELS IN THE BARRACKS',
  'over.again': 'Fight again',
  'over.stat.wave': 'Wave',
  'over.stat.slain': 'Slain',
  'over.stat.bosses': 'Bosses',
  'over.stat.backstabs': 'Backstabs',
  'over.stat.parries': 'Parries',
  'over.stat.contracts': 'Contracts',
  'over.stat.tossed': 'Crowd tossed',
  'over.stat.denarii': 'Denarii',
  'over.stat.level': 'Level',
  'over.stat.renown': 'Renown',
  'over.stat.wall': 'Wall slams',
  'over.stat.weapons': 'Weapons',
  'over.best': 'Best',

  // Duel
  'duel.victory': 'VICTORY — the crowd chants your name',
  'duel.defeat': 'DEFEAT — the sand remembers',
  'duel.score': 'Final score {a} : {b}',
  'duel.rematch': 'Rematch',

  // Waves / kinds
  'kind.skirmish': 'SKIRMISH',
  'kind.horde': 'HORDE',
  'kind.elite': 'ELITE PACK',
  'kind.assault': 'ASSAULT',
  'kind.boss': 'BOSS WAVE',

  // Campaign locations
  'loc.title': 'Campaign — choose your arena',
  'loc.subtitle': 'Survive the goal wave to conquer a location and unlock the next.',
  'loc.goal': 'Conquer: survive wave {w}',
  'loc.best': 'Best {b}/{g}',
  'loc.locked': 'Conquer {name} to unlock',
  'loc.conquered': 'Conquered',
  'loc.difficulty': 'Foes ×{d}',
  'loc.laurels': 'Laurels ×{l}',
  'loc.signature': 'Signature affix: {a}',
  'loc.selected': 'Selected',
  'loc.campaign': 'Campaign {c}/{t}',
  'loc.demo': 'DEMO • ALL ARENAS OPEN',
  'loc.tag.braziers': 'Braziers',
  'loc.tag.quicksand': 'Quicksand',
  'loc.tag.pillars': 'Columns',
  'loc.tag.bonfires': 'Bonfires',
  'loc.tag.storm': 'Lightning',
  'loc.tag.ice': 'Slick ice',
  'loc.tag.holes': 'Ice holes',
  'loc.tag.lava': 'Lava pools',
  'loc.tag.meteors': 'Meteors',
  'combo.title': 'RAMPAGE',
  'combo.bloodthirsty': 'BLOODTHIRSTY',
  'combo.rampage': 'RAMPAGE',
  'combo.savage': 'SAVAGE',
  'combo.unstoppable': 'UNSTOPPABLE',
  'combo.godlike': 'GODLIKE',
  'combo.kills': 'KILLS',
  'finisher.prompt': 'FINISH HIM — PRESS X',
  'hud.conquest': 'Conquest {w}/{g}',
  'hud.conquered': 'CONQUERED',
  // Shared UI / stats / pause extras
  'ui.on': 'ON',
  'ui.off': 'OFF',
  'ui.reward': 'Reward',
  'stat.dmg': 'DMG',
  'stat.hp': 'HP',
  'stat.regen': 'REGEN',
  'stat.denarii': 'DENARII',
  'stat.xp': 'XP',
  'stat.phoenix': 'Phoenix',
  'pause.postfx': 'Post FX (bloom)',
  'pause.gore': 'Blood & stains',
  'pause.stat.wave': 'Wave',
  'pause.stat.time': 'Arena time',
  'pause.stat.denarii': 'Denarii',
  'pause.stat.renown': 'Renown',
  'pause.stat.streak': 'Best streak',
  'pause.reward': 'Reward: {r}',
  'pause.quick.block': 'Shield block',
  'pause.quick.shovegrab': 'Shove / Grab',
  'pause.quick.summon': 'Summon spectator',
  'pause.quick.berserk': 'Berserk',
  'pause.quick.bashdash': 'Bash / Dash',
  'pause.quick.specialroll': 'Special / Roll',
  'pause.quick.specials': 'Specials',
  'barracks.runs': 'Runs',
  'barracks.bestWave': 'Best wave',
  'barracks.bestKills': 'Best kills',
  'barracks.bossesSlain': 'Bosses slain',
  'lobby.postfx': 'Post FX',
  'lobby.shadows': 'Shadows',
  'lobby.gore': 'Gore',
  'lobby.autoattack': 'Auto-attack',
  'pause.autoattack': 'Auto-attack',
  'menu.tutorial': 'Training',
  'menu.tutorial.desc': 'A guided level that teaches every mechanic. About 3 minutes.',
  'menu.tutorial.new': 'NEW',
  'tutorial.label': 'Training',
  'tutorial.task': 'Task',
  'tutorial.skip': 'Skip training',
  'tutorial.done': 'Done!',
};

const RU: Dict = {
  'menu.badge': 'Амфитеатр Флавиев • Бесконечные волны',
  'menu.title': 'ARENA VICTRIX',
  'menu.tagline':
    'Держите ПКМ для блока, отвечайте контратакой на ЗЕЛЁНЫЕ удары, бейте в спину, нанимайте толпу за денарии и вкладывайте лавры в постоянную силу.',
  'menu.solo': 'Одиночная кампания',
  'menu.solo.desc': 'Бесконечные волны, босс каждые 5 волн, полная прокачка',
  'menu.coop': 'Кооператив (2 игрока)',
  'menu.coop.desc': 'Общий песок, общие денарии и благословения',
  'menu.duel': 'Дуэль 1 на 1',
  'menu.duel.desc': 'До 3 раундов, без волн, без пощады',
  'menu.host': 'Создать комнату',
  'menu.join': 'Войти в комнату',
  'menu.code': 'Код комнаты',
  'menu.code.placeholder': 'напр. K7M2Q',
  'menu.connect': 'Подключиться',
  'menu.cancel': 'Отмена',
  'menu.waiting': 'Ждём напарника…',
  'menu.waiting.hint': 'Поделитесь кодом. Друг выбирает «Войти в комнату» и вводит его.',
  'menu.connecting': 'Подключение…',
  'menu.connected': 'Напарник найден — выходим на арену',
  'menu.failed': 'Не удалось войти в комнату. Проверьте код или создайте локальную.',
  'menu.local': 'Локальная комната (одно устройство)',
  'menu.local.desc': 'Две вкладки браузера на одном ПК — удобно тестировать кооп и дуэли',
  'menu.copy': 'Скопировать код',
  'menu.copied': 'Скопировано!',
  'menu.play': 'ВЫЙТИ НА АРЕНУ',
  'menu.barracks': 'КАЗАРМЫ',
  'menu.records': 'Летопись Колизея',
  'menu.records.empty': 'Записей пока нет. Первый забег начнёт летопись.',
  'menu.bonuses': 'Активные бонусы казарм',
  'menu.bonuses.empty': 'Постоянных улучшений нет — лавры ждут своего часа.',
  'menu.language': 'Язык',
  'menu.settings': 'Настройки',
  'menu.back': 'Назад',
  'menu.bestWave': 'Лучшая волна',
  'menu.bestKills': 'Лучшие убийства',
  'menu.bestTime': 'Лучшее время',
  'menu.bosses': 'Боссы',
  'menu.runs': 'Забеги',
  'menu.laurels': 'Лавры',
  'menu.hintline':
    'ЛКМ удар • ПКМ блок • G толчок/захват • T призыв • F берсерк • Q удар щитом • Shift рывок • ESC пауза',
  'menu.net.online': 'Онлайн через реле PeerJS',
  'menu.net.local': 'Локальный канал (вкладки браузера)',
  'menu.feature.block': 'Блок и контратака',
  'menu.feature.block.desc': 'Держите ПКМ; зелёный удар = взрывной ответ',
  'menu.feature.backstab': 'Удар в спину',
  'menu.feature.backstab.desc': 'Открытая спина = ×1.8 урона',
  'menu.feature.berserk': 'Берсерк [F]',
  'menu.feature.berserk.desc': 'Полная ярость: щит долой, кровь рекой',
  'menu.feature.grab': 'Толчок и захват',
  'menu.feature.grab.desc': '[G] тап — толчок, удержание — бросок',

  'hud.health': 'ЗДОРОВЬЕ',
  'hud.glory': 'ОПЫТ СЛАВЫ',
  'hud.crowd': 'Толпа',
  'hud.renown': 'Слава',
  'hud.streak': 'Серия',
  'hud.kills': 'Убийства',
  'hud.backstabs': 'В спину',
  'hud.parries': 'Парирования',
  'hud.tossed': 'Брошено',
  'hud.denarii': 'Денарии',
  'hud.allies': 'Союзники',
  'hud.rallied': 'ВОДУШЕВЛЕНЫ',
  'hud.rage': 'ЯРОСТЬ [F]',
  'hud.rage.ready': 'ГОТОВА — НАЖМИТЕ F',
  'hud.berserk': 'БЕРСЕРК',
  'hud.exhausted': 'ИСТОЩЕНИЕ',
  'hud.shieldDown': 'ЩИТ ОПУЩЕН • +40% УРОНА',
  'hud.wave': 'Волна',
  'hud.nextWaveIn': 'следующая волна через {s} с',
  'hud.bossAlive': 'убейте варлорда, чтобы пройти дальше',
  'hud.alive': '{a} в бою',
  'hud.left': '{l} осталось',
  'hud.cap': 'предел {c}',
  'hud.armory': 'Арсенал',
  'hud.rank': 'Ранг {r}',
  'hud.level': 'УР',
  'hud.phoenix': 'Феникс',
  'hud.laurelsIfFall': 'Лавров, если пасть сейчас',
  'hud.backstabReady': 'УДАР В СПИНУ ГОТОВ — БЕЙТЕ ПОЗВОНОЧНИК!',
  'hud.holding': 'ДЕРЖИМ:',
  'hud.holding.fighter': '— махните и отпустите, чтобы БРОСИТЬ (вырвется через 3 с)',
  'hud.holding.spec.in': '— отпустите, чтобы поставить сюда!',
  'hud.holding.spec.out': '— быстрый клик: прыгнет к вам • перетащите на песок',
  'hud.summonAt': '[T] / клик по трибуне: призвать {name} — {cost}◎',
  'hud.summonNeed': '(нужно ещё {n})',
  'hud.shoveAt': '[G] толкнуть {name} • удерживайте [G] для захвата',
  'hud.grabCd': 'захват {s} с',
  'hud.affixes': 'Активные аффиксы элиты',
  'hud.contract': 'Контракт толпы',
  'hud.contract.reward': 'Награда: {r}',
  'hud.controls': 'Управление',
  'hud.shove': 'Толчок',
  'hud.pause': 'Пауза',
  'hud.exitMenu': 'МЕНЮ',
  'hud.roll': 'Перекат',
  'hud.spearCharge': 'Копейный рывок',
  'legend.roll': 'Перекат в сторону (неуязвимость)',
  'legend.spearCharge': 'Пробивающий рывок с копьём',
  'hud.block': 'Блок',
  'hud.blocking': 'Блок',
  'hud.bash': 'Удар щитом',
  'hud.dash': 'Рывок',
  'hud.summon': 'Призыв',
  'hud.nearStands': 'У трибун',
  'hud.grab.mode': 'ЛКМ: ЗАХВАТ',
  'hud.attack.mode': 'ЛКМ: АТАКА',
  'hud.grab.toggleHint': '[V] режим • вблизи',
  'hud.partner': 'Напарник',
  'hud.you': 'Вы',
  'hud.round': 'Раунд',
  'hud.wins': 'Победы',
  'hud.matchPoint': 'МАТЧБОЛ',
  'hud.net.good': 'Связь отличная',
  'hud.net.fair': 'Связь средняя',
  'hud.net.bad': 'Связь слабая',
  'hud.guestHint': 'Вы гостевой гладиатор — симуляцию ведёт хост',

  'legend.move': 'Движение гладиатора',
  'legend.lmb': 'Удар оружием',
  'legend.rmb': 'Держать блок (ЗЕЛЁНЫЙ = контратака)',
  'legend.perfect': 'Тап ПКМ под удар: идеальное пари',
  'hud.perfectParry': 'ИДЕАЛЬНОЕ ПАРИ!',
  'hud.executeReady': 'ДОБИТЬ',
  'legend.gtap': 'Толкнуть ближайшего (удар = замедление)',
  'legend.ghold': 'Схватить и бросить (перезарядка)',
  'legend.t': 'Призвать зрителя (денарии)',
  'legend.f': 'Берсерк (полная ярость)',
  'legend.q': 'Удар щитом (толчок / стан)',
  'legend.shift': 'Рывок (таран и толчок)',
  'legend.er': 'Особые способности',
  'legend.v': 'Режим захвата мышью',
  'legend.digits': 'Оружие / зум',
  'legend.esc': 'Пауза и настройки',

  'pause.title': 'ПЕРЕДОХНЁМ',
  'pause.badge': 'Арена на паузе',
  'pause.subtitle': 'Толпа ждёт. Держите ПКМ для блока. Оружие врага, светящееся ЗЕЛЁНЫМ, можно парировать для мощной контратаки, КРАСНОЕ — нельзя.',
  'pause.options': 'Настройки',
  'pause.volume': 'Громкость',
  'pause.shake': 'Тряска камеры',
  'pause.numbers': 'Цифры урона',
  'pause.shadows': 'Тени (производительность)',
  'pause.fullscreen': 'Во весь экран',
  'pause.resume': 'ПРОДОЛЖИТЬ БОЙ',
  'pause.restart': 'Заново',
  'pause.muted': 'Без звука',
  'pause.sound': 'Звук',
  'pause.personalBest': 'Личный рекорд',
  'pause.language': 'Язык',
  'pause.survived': 'Продержались',
  'pause.netStatus': 'Мультиплеер',
  'pause.net.host': 'Вы хост комнаты {code}',
  'pause.net.guest': 'Вы в комнате {code}',
  'pause.net.latency': 'Пинг {ms} мс',
  'pause.net.leave': 'Покинуть комнату',
  'pause.net.left': 'Напарник вышел',

  'level.badge': 'Достигнут уровень гладиатора {l}',
  'level.title': 'ВЫБЕРИТЕ БЛАГОСЛОВЕНИЕ ЦЕЗАРЯ',
  'level.subtitle': 'Возьмите оружие, способность или улучшение, чтобы выдержать растущий Колизей.',
  'level.claim': 'Забрать благословение →',
  'level.newWeapon': 'НОВОЕ ОРУЖИЕ',
  'level.mastery': 'МАСТЕРСТВО ОРУЖИЯ',

  'barracks.badge': 'Таберна ланисты',
  'barracks.title': 'КАЗАРМЫ СЛАВЫ',
  'barracks.subtitle':
    'Тратьте лавры, заработанные на песке, на постоянные улучшения. Они переживут любую смерть — арена нет.',
  'barracks.affordable': 'Доступно улучшений: {n}',
  'barracks.affordableNone': 'выиграйте забег, чтобы заработать ещё',
  'barracks.career': 'Карьера',
  'barracks.invested': 'Вложено',
  'barracks.maxCost': 'Цена максимума',
  'barracks.preview': 'Прогноз угрозы',
  'barracks.enemies': 'Врагов',
  'barracks.maxAlive': 'предел живых',
  'barracks.statScale': 'Рост характеристик',
  'barracks.elite': 'элита',
  'barracks.noAffixes': 'Аффиксов пока нет — наслаждайтесь.',
  'barracks.maxed': 'МАКСИМУМ',
  'barracks.cat.offense': 'Атака',
  'barracks.cat.defense': 'Защита',
  'barracks.cat.utility': 'Утилиты',
  'barracks.cat.economy': 'Экономика',
  'barracks.cat.legend': 'Легендарные',
  'barracks.all': 'Все',

  'over.badge': 'Пал со славой',
  'over.title': 'ТОЛПА ПРИВЕТСТВУЕТ ТЕБЯ',
  'over.fell': 'Пал на волне {w} — {t} • продержался {time} • уровень {l} • славы {r}',
  'over.banked': '+{n} лавров зачислено',
  'over.spend': 'ПОТРАТИТЬ ЛАВРЫ В КАЗАРМАХ',
  'over.again': 'Ещё бой',
  'over.stat.wave': 'Волна',
  'over.stat.slain': 'Убито',
  'over.stat.bosses': 'Боссы',
  'over.stat.backstabs': 'В спину',
  'over.stat.parries': 'Парирования',
  'over.stat.contracts': 'Контракты',
  'over.stat.tossed': 'Брошено в арену',
  'over.stat.denarii': 'Денарии',
  'over.stat.level': 'Уровень',
  'over.stat.renown': 'Слава',
  'over.stat.wall': 'Удары о стену',
  'over.stat.weapons': 'Оружие',
  'over.best': 'Рекорд',

  'duel.victory': 'ПОБЕДА — толпа скандирует ваше имя',
  'duel.defeat': 'ПОРАЖЕНИЕ — песок всё помнит',
  'duel.score': 'Итоговый счёт {a} : {b}',
  'duel.rematch': 'Реванш',

  'kind.skirmish': 'СХВАТКА',
  'kind.horde': 'ОРДА',
  'kind.elite': 'ЭЛИТНЫЙ ОТРЯД',
  'kind.assault': 'ШТУРМ',
  'kind.boss': 'ВОЛНА БОССА',

  'loc.title': 'Кампания — выберите арену',
  'loc.subtitle': 'Переживите волну-цель, чтобы завоевать локацию и открыть следующую.',
  'loc.goal': 'Завоевание: переживите волну {w}',
  'loc.best': 'Рекорд {b}/{g}',
  'loc.locked': 'Завоюйте «{name}», чтобы открыть',
  'loc.conquered': 'Завоёвано',
  'loc.difficulty': 'Враги ×{d}',
  'loc.laurels': 'Лавры ×{l}',
  'loc.signature': 'Фирменный аффикс: {a}',
  'loc.selected': 'Выбрано',
  'loc.campaign': 'Кампания {c}/{t}',
  'loc.demo': 'ДЕМО • ВСЕ АРЕНЫ ОТКРЫТЫ',
  'loc.tag.braziers': 'Жаровни',
  'loc.tag.quicksand': 'Зыбучие пески',
  'loc.tag.pillars': 'Колонны',
  'loc.tag.bonfires': 'Костры',
  'loc.tag.storm': 'Молнии',
  'loc.tag.ice': 'Скользкий лёд',
  'loc.tag.holes': 'Полыньи',
  'loc.tag.lava': 'Лавовые озёра',
  'loc.tag.meteors': 'Метеоры',
  'combo.title': 'ЯРОСТЬ',
  'combo.bloodthirsty': 'КРОВОЖАДНЫЙ',
  'combo.rampage': 'БУЙСТВО',
  'combo.savage': 'СВИРЕПЫЙ',
  'combo.unstoppable': 'НЕУДЕРЖИМЫЙ',
  'combo.godlike': 'БОГОПОДОБНЫЙ',
  'combo.kills': 'УБИЙСТВ',
  'finisher.prompt': 'ДОБЕЙ! — НАЖМИ X',
  'hud.conquest': 'Завоевание {w}/{g}',
  'hud.conquered': 'ЗАВОЁВАН',
  'ui.on': 'ВКЛ',
  'ui.off': 'ВЫКЛ',
  'ui.reward': 'Награда',
  'stat.dmg': 'УРОН',
  'stat.hp': 'HP',
  'stat.regen': 'РЕГЕН',
  'stat.denarii': 'ДЕНАРИИ',
  'stat.xp': 'ОПЫТ',
  'stat.phoenix': 'Феникс',
  'pause.postfx': 'Постобработка (bloom)',
  'pause.gore': 'Кровь и следы',
  'pause.stat.wave': 'Волна',
  'pause.stat.time': 'Время арены',
  'pause.stat.denarii': 'Денарии',
  'pause.stat.renown': 'Слава',
  'pause.stat.streak': 'Лучшая серия',
  'pause.reward': 'Награда: {r}',
  'pause.quick.block': 'Блок щитом',
  'pause.quick.shovegrab': 'Толчок / захват',
  'pause.quick.summon': 'Призыв зрителя',
  'pause.quick.berserk': 'Берсерк',
  'pause.quick.bashdash': 'Удар щитом / рывок',
  'pause.quick.specialroll': 'Приём / перекат',
  'pause.quick.specials': 'Особые',
  'barracks.runs': 'Забеги',
  'barracks.bestWave': 'Лучшая волна',
  'barracks.bestKills': 'Лучшие убийства',
  'barracks.bossesSlain': 'Боссов повержено',
  'lobby.postfx': 'Постобработка',
  'lobby.shadows': 'Тени',
  'lobby.gore': 'Кровь',
  'lobby.autoattack': 'Авто-атака',
  'pause.autoattack': 'Авто-атака',
  'menu.tutorial': 'Обучение',
  'menu.tutorial.desc': 'Уровень-тренажёр: покажем все механики. Около 3 минут.',
  'menu.tutorial.new': 'НОВОЕ',
  'tutorial.label': 'Обучение',
  'tutorial.task': 'Задача',
  'tutorial.skip': 'Пропустить обучение',
  'tutorial.done': 'Готово!'
};

const DICTS: Record<Lang, Dict> = { en: EN, ru: RU };

let currentLang: Lang = (() => {
  if (typeof window === 'undefined') return 'en';
  try {
    const stored = window.localStorage.getItem(STORAGE_KEY);
    if (stored === 'ru' || stored === 'en') return stored;
  } catch {
    /* storage blocked */
  }
  return typeof navigator !== 'undefined' && navigator.language?.toLowerCase().startsWith('ru')
    ? 'ru'
    : 'en';
})();

const listeners = new Set<() => void>();

export function getLang(): Lang {
  return currentLang;
}

export function setLang(lang: Lang): void {
  currentLang = lang;
  try {
    window.localStorage.setItem(STORAGE_KEY, lang);
  } catch {
    /* storage blocked */
  }
  listeners.forEach((l) => l());
}

export function subscribeLang(cb: () => void): () => void {
  listeners.add(cb);
  return () => listeners.delete(cb);
}

export function useLang(): Lang {
  return useSyncExternalStore(
    subscribeLang,
    () => currentLang,
    () => currentLang
  );
}

export function translate(key: string, vars?: Record<string, string | number>): string {
  let out = DICTS[currentLang][key] ?? EN[key] ?? key;
  if (vars) {
    for (const [k, v] of Object.entries(vars)) {
      out = out.replace(new RegExp(`\\{${k}\\}`, 'g'), String(v));
    }
  }
  return touchInput.enabled ? stripKeyHints(out) : out;
}

/** React-friendly translator that re-renders on language switch. */
export function useT(): (key: string, vars?: Record<string, string | number>) => string {
  const lang = useLang();
  return (key, vars) => {
    void lang;
    return translate(key, vars);
  };
}

/* ------------------------------------------------------------------ */
/* In-game content: weapons, abilities, upgrades, contracts, affixes   */
/* ------------------------------------------------------------------ */

interface RuText {
  name?: string;
  title?: string;
  desc?: string;
  advantage?: string;
  subtitle?: string;
}

const RU_WEAPONS: Record<string, RuText> = {
  gladius: {
    name: 'Легионерский гладиус',
    title: 'Gladius Hispaniensis',
    desc: 'Сбалансированный короткий меч для чётких парирований и связок из трёх ударов.',
    advantage: 'Единственное оружие со скутумом: блок щитом и удар щитом.',
  },
  trident: {
    name: 'Копьё-хаста',
    title: 'Hasta Longa',
    desc: 'Длинное двуручное колющее копьё с листовидным клинком и бронзовым подтоком.',
    advantage: 'Дальность 4,8 м; SHIFT — пробивающий копейный рывок через всю линию врагов.',
  },
  twin_blades: {
    name: 'Парные сики димахера',
    title: 'Sicae Geminae',
    desc: 'Два изогнутых клинка с молниеносной скоростью атаки.',
    advantage: 'Самая быстрая атака (0.23 с), 30% крита и +15% скорости.',
  },
  war_hammer: {
    name: 'Гигантский маллеус',
    title: 'Malleus Ferreus',
    desc: 'Сокрушительная боевая кувалда, отправляющая гладиаторов в полёт к стенам.',
    advantage: 'Огромный урон (42) и толчок, вызывающий удары о стену.',
  },
  great_falx: {
    name: 'Дакийская фалькс',
    title: 'Falx Supina',
    desc: 'Широкий двуручный серп, кромсающий круги врагов и их щиты.',
    advantage: 'Размашистая дуга 230° и глубокое кровотечение (8 ед/с, 3 с).',
  },
};

const RU_ABILITIES: Record<string, RuText> = {
  pilum_volley: {
    name: 'Залп пилумов',
    desc: 'Бросает 3 пробивающих копья к курсору, отбрасывая врагов.',
  },
  whirlwind: {
    name: 'Вихрь клинков',
    desc: 'Круговой шквал 360°, режущий и расталкивающий всех вокруг.',
  },
  war_cry: {
    name: 'Боевой клич Цезаря',
    desc: 'Рёв-шоквейв: отбрасывает врагов, +30% к скорости атаки и +25% к урону на 6 с, +40 ярости.',
  },
  seismic_leap: {
    name: 'Сейсмический удар',
    desc: 'Прыжок к курсору и удар о землю, разбрасывающий врагов.',
  },
  rally_conscripts: {
    name: 'Клич ланисты',
    desc:
      'Лечит призванных союзников на 35% и воодушевляет их на 8 с. Без союзников — призыв вдвое дешевле.',
  },
  testudo: {
    name: 'Строй «Черепаха»',
    desc: 'На 3,5 с: на 60% меньше урона и иммунитет к оглушению, но скорость на 30% ниже.',
  },
  sand_blast: {
    name: 'Горсть песка',
    desc: 'Конус песка: враги впереди оглушены на 0,9 с и замедлены на 3 с.',
  },
  chain_hook: {
    name: 'Цепь ретиария',
    desc: 'Цепь по линии курсора: первый враг притянут к вам, ранен и оглушён на 0,9 с.',
  },
  bloodthirst: {
    name: 'Жажда гладиатора',
    desc: 'Лечит 6% здоровья и даёт +22% вампиризма от ударов на 5 с.',
  },
  greek_fire: {
    name: 'Сосуд греческого огня',
    desc: 'Бросок к курсору: взрыв на 40 урона и поджог врагов. Вам не вредит.',
  },
};

const RU_UPGRADES: Record<string, RuText> = {
  bash_tier_1: {
    title: 'Оглушающий удар щитом',
    desc: 'Удар щитом [Q] оглушает врагов на 1.6 с, прерывая их замахи.',
  },
  bash_tier_2: {
    title: 'Череподробящий эгис',
    desc: 'Оглушение 2.4 с, конус отбрасывания шире на 35%, щиты врагов ломаются.',
  },
  bash_tier_3: {
    title: 'Землетрясающий обод',
    desc: 'Удар щитом порождает сейсмическую волну: +45% отбрасывания, стан 2.8 с, −25% перезарядки.',
  },
  dash_tier_1: {
    title: 'Таран быка',
    desc: 'Рывок [Shift] наносит +75% урона, толкает сильнее на 50% и даёт +1 заряд.',
  },
  dash_tier_2: {
    title: 'Неудержимый таран',
    desc: 'Сбитые рывком враги оглушаются на 1.1 с и врезаются в соседей, нанося урон по цепи.',
  },
  dash_tier_3: {
    title: 'Пылающий след',
    desc: 'Третий заряд рывка, −25% времени восстановления, подожжённые враги на пути.',
  },
  counter_tier_1: {
    title: 'Мастер изумрудного ответа',
    desc: 'Зелёная контратака: +45% урона, +10 HP и оглушение на 2.0 с.',
  },
  counter_tier_2: {
    title: 'Громовая волна парирования',
    desc: 'Контратака выпускает изумрудную волну 5.5 м, раскидывающую всех вокруг.',
  },
  counter_tier_3: {
    title: 'Контратака непобеждённого',
    desc: 'Критический взрыв (+80%) и мгновенная перезарядка удара щитом и рывка.',
  },
  passive_vampiric: {
    title: 'Кровавая слава',
    desc: '+10 HP за каждое убийство и 6% вампиризма от урона в ближнем бою.',
  },
  passive_titan: {
    title: 'Колосс Рима',
    desc: '+35 к максимуму HP (сразу лечит), +15% урона и +20% силы толчка.',
  },
  passive_wind: {
    title: 'Рефлексы бегуна по песку',
    desc: '+12% скорости движения и −15% перезарядки всех способностей.',
  },
  passive_ambusher: {
    title: 'Тихий песчаный убийца',
    desc: 'Удар в спину растёт с ×1.8 до ×2.15, +8% скорости, +5 HP за добивание.',
  },
  conscript_training: {
    title: 'Муштра ланисты',
    desc: 'Призванные зрители сражаются с +35% HP и +35% урона.',
  },
  conscript_patron: {
    title: 'Патрон плебса',
    desc: 'Призыв зрителей на 25% дешевле. Сразу выдаёт 25 денариев.',
  },
  conscript_blood_pact: {
    title: 'Кровавый пакт',
    desc: 'Убийства союзников лечат вас на 10 HP и платят полную цену. Союзники получают 10% вампиризма.',
  },
  conscript_discipline: {
    title: 'Железная дисциплина',
    desc: 'Союзники прибывают со щитом, +25% HP и невосприимчивостью к оглушению.',
  },
  berserk_blood: {
    title: 'Кровь берсерка',
    desc: '+30% к набору ярости и +2 с к длительности берсерка.',
  },
  berserk_pack: {
    title: 'Неистовая стая',
    desc: 'Вход в берсерк воодушевляет всех союзников на всё его время (+45% урона, +30% скорости).',
  },
  berserk_wrath: {
    title: 'Непрекращающийся гнев',
    desc: 'Убийства в берсерке продлевают его на 1 с (до +4 с) и возвращают 10 ярости в конце.',
  },
  grapple_iron_grip: {
    title: 'Железная хватка',
    desc: 'Толчок и захват перезаряжаются на 25% быстрее, брошенные тела наносят +50% урона.',
  },
};

const RU_CONTRACTS: Record<string, RuText> = {
  contract_backstab: {
    title: 'Кинжал в темноте',
    desc: 'Бейте гладиаторов в спину ради двойного урона.',
  },
  contract_wall: { title: 'В камень', desc: 'Швыряйте гладиаторов в стену Колизея.' },
  contract_parry: {
    title: 'Изумрудная выучка',
    desc: 'Блокируйте ЗЕЛЁНЫЕ атаки и проводите контратаки.',
  },
  contract_brazier: { title: 'Огненное испытание', desc: 'Толкните гладиатора в горящую жаровню.' },
  contract_toss: {
    title: 'Хлеба и зрелищ',
    desc: 'Схватите зрителя и швырните его на арену.',
  },
  contract_kills: { title: 'Толпа жаждет', desc: 'Убивайте гладиаторов на песке.' },
};

const RU_AFFIXES: Record<string, RuText> = {
  swift: { name: 'Стремительный', desc: '+28% скорости, плотнее манёвры.' },
  brutal: { name: 'Свирепый', desc: '+40% урона каждым ударом.' },
  aegis: { name: 'Эгида', desc: 'Башенный щит: урон в лоб сильно снижен.' },
  vampiric: { name: 'Вампир', desc: 'Лечится на 25% от нанесённого урона.' },
  frenzied: { name: 'Неистовый', desc: '+40% скорости атаки, чаще зелёные удары.' },
  titan: { name: 'Титан', desc: '+80% HP, крупнее, почти не сдвинуть.' },
  unstoppable: { name: 'Неудержимый', desc: 'Станы и удары щитом почти не действуют.' },
  burning: { name: 'Пылающий', desc: 'Объят огнём: касание поджигает вас.' },
};

const RU_ROLES: Record<string, RuText> = {
  pleb: { name: 'Доброволец из граждан', desc: 'Дёшев и рьян. Хрупок, но числом берут.' },
  senator: { name: 'Сенатор', desc: 'Слабый меч, громкий рот: враги липнут к нему (+25 к благосклонности).' },
  veteran: { name: 'Ветеран легиона', desc: 'Отставной легионер со скутумом. Надёжный фронт.' },
  praetorian: { name: 'Преторианец', desc: 'Телохранитель императора. Тяжёлый доспех, сокрушительные удары.' },
  champion: { name: 'Чемпион-рударий', desc: 'Отпущенный на волю чемпион. Редкий, смертоносный, дорогой.' },
};

const RU_ENEMIES: Record<string, RuText> = {
  pit_fighter: { name: 'Боец ямы' },
  skirmisher: { name: 'Ловкий застрельщик' },
  murmillo: { name: 'Бронированный мурмиллон' },
  retiarius: { name: 'Ретиарий с трезубцем' },
  champion: { name: 'Имперский чемпион' },
  conscript_pleb: { name: 'Призванный гражданин' },
  conscript_veteran: { name: 'Ветеран арены' },
  conscript_senator: { name: 'Бронированный сенатор' },
  conscript_praetorian: { name: 'Преторианец' },
  conscript_champion: { name: 'Чемпион арены' },
  player: { name: 'Гладиатор' },
};

const RU_WAVE_TITLES = [
  'Первая кровь',
  'Песок просыпается',
  'Рог ланисты',
  'Быстрые клинки',
  'Железная дисциплина',
  'Толпа ревёт',
  'Жестокие игры',
  'Эгида Рима',
  'Кровь на мраморе',
  'Неистовый легион',
  'Титан ямы',
  'Неудержимый прилив',
  'Пылающие пески',
  'Гнев императора',
  'Последний легион',
  'Вечная арена',
];

export function tw(kind: 'weapon' | 'ability' | 'upgrade' | 'contract' | 'affix' | 'role' | 'enemy', id: string, fallback: string): string {
  if (currentLang !== 'ru') return fallback;
  const table =
    kind === 'weapon'
      ? RU_WEAPONS
      : kind === 'ability'
      ? RU_ABILITIES
      : kind === 'upgrade'
      ? RU_UPGRADES
      : kind === 'contract'
      ? RU_CONTRACTS
      : kind === 'affix'
      ? RU_AFFIXES
      : kind === 'role'
      ? RU_ROLES
      : RU_ENEMIES;
  return table[id]?.name ?? table[id]?.title ?? translateContent(fallback);
}

export function twText(
  kind: 'weapon' | 'ability' | 'upgrade' | 'contract' | 'affix' | 'role',
  id: string,
  field: 'desc' | 'advantage' | 'title' | 'subtitle',
  fallback: string
): string {
  if (currentLang !== 'ru') return fallback;
  const table =
    kind === 'weapon'
      ? RU_WEAPONS
      : kind === 'ability'
      ? RU_ABILITIES
      : kind === 'upgrade'
      ? RU_UPGRADES
      : kind === 'contract'
      ? RU_CONTRACTS
      : kind === 'affix'
      ? RU_AFFIXES
      : RU_ROLES;
  const entry = table[id] as Record<string, string | undefined> | undefined;
  return entry?.[field] ?? translateContent(fallback);
}

export function localizedWaveTitle(wave: number, fallback: string): string {
  if (currentLang !== 'ru') return fallback;
  if (wave >= 1 && wave <= RU_WAVE_TITLES.length) return RU_WAVE_TITLES[wave - 1];
  return `Вечная арена ${wave - RU_WAVE_TITLES.length}`;
}

/** Combat popups & banners are produced in English inside the engine and localised here. */
const LABEL_PATTERNS: [RegExp, (m: RegExpMatchArray) => string][] = [
  [/^BACKSTAB!$/, () => 'В СПИНУ!'],
  [/^SUCKED IN!$/, () => 'ЗАТЯНУЛО!'],
  [/^PILLAR SMASH! -(\d+)$/, (m) => `УДАР О КОЛОННУ! -${m[1]}`],
  [/^ICE PLUNGE! -(\d+)$/, (m) => `ПОЛЫНЬЯ! -${m[1]}`],
  [/^FREEZING -(\d+)$/, (m) => `ОБМОРОЖЕНИЕ -${m[1]}`],
  [/^LAVA -(\d+)$/, (m) => `ЛАВА -${m[1]}`],
  [/^AMBUSH ×([\d.]+)$/, (m) => `ЗАСАДА ×${m[1]}`],
  [/^CRIT!$/, () => 'КРИТ!'],
  [/^SHOVE!$/, () => 'ТОЛЧОК!'],
  [/^ALLY HURLED!$/, () => 'СОЮЗНИК Брошен!'],
  [/^WALL SLAM! -(\d+)$/, (m) => `УДАР О СТЕНУ! -${m[1]}`],
  [/^BRAZIER BURN! -(\d+)$/, (m) => `ОЖОГ О ЖАРОВНЮ! -${m[1]}`],
  [/^BODY SLAM!$/, () => 'ПРИЗЕМЛЕНИЕ!'],
  [/^BODY DROP!$/, () => 'ПАДЕНИЕ ТЕЛА!'],
  [/^SHOVE CRASH!$/, () => 'ЦЕПНОЙ УДАР!'],
  [/^CRASH -(\d+) • SLOWED$/, (m) => `ТАРАН -${m[1]} • ЗАМЕДЛЕН`],
  [/^DASH RAM!$/, () => 'ТАРАН РЫВКОМ!'],
  [/^WHIRL!$/, () => 'ВИХРЬ!'],
  [/^SEISMIC SLAM!$/, () => 'СЕЙСМОУДАР!'],
  [/^SKEWER!$/, () => 'ПРОНЗЁН!'],
  [/^BLOCKED \(-(\d+)\)$/, (m) => `БЛОК (-${m[1]})`],
  [/^NET DEFLECTED!$/, () => 'СЕТЬ ОТБИТА!'],
  [/^SNARED!$/, () => 'В СЕТИ!'],
  [/^BURNING -(\d+)$/, (m) => `ГОРЕНИЕ -${m[1]}`],
  [/^PHOENIX!$/, () => 'ФЕНИКС!'],
  [/^EXHAUSTED\.\.\.$/, () => 'ИСТОЩЕНИЕ...'],
  [/^BASH STUN!$/, () => 'ОГЛУШЁН УДАРОМ!'],
  [/^BASH SHOVE!$/, () => 'ОТБРОШЕН УДАРОМ!'],
  [/^COUNTER! -(\d+)$/, (m) => `КОНТРАТАКА! -${m[1]}`],
  [/^PARRY \+(\d+) HP$/, (m) => `ПАРИРОВАНИЕ +${m[1]} HP`],
  [/^FOR ROME! \+40 RAGE$/, () => 'ЗА РИМ! +40 ЯРОСТИ'],
  [/^ARENA FURY \+50 RAGE!$/, () => 'ЯРОСТЬ АРЕНЫ +50!'],
  [/^COIN PURSE \+(\d+) DENARII$/, (m) => `КОШЕЛЬ +${m[1]} ДЕНАРИЕВ`],
  [/^GOLDEN LAUREL!$/, () => 'ЗОЛОТОЙ ЛАВР!'],
  [/^CROWD ROAST \+35 HP!$/, () => 'ДАР ТОЛПЫ +35 HP!'],
  [/^BREAK FREE!$/, () => 'ВЫРВАЛСЯ!'],
  [/^BROKE FREE!$/, () => 'ВЫРВАЛСЯ!'],
  [/^NO ONE TO SHOVE$/, () => 'НЕКОГО ТОЛКАТЬ'],
  [/^NO SPECTATORS IN REACH — HUG THE WALL$/, () => 'ЗРИТЕЛЕЙ НЕТ РЯДОМ — ИДИТЕ К СТЕНЕ'],
  [/^TOO FAR TO GRAB \(([\d.]+)m\)$/, (m) => `ДАЛЕКО ДЛЯ ЗАХВАТА (${m[1]} м)`],
  [/^MOVE CLOSER TO THE STANDS \(([\d.]+)m\)$/, (m) => `БЛИЖЕ К ТРИБУНАМ (${m[1]} м)`],
  [/^GRAB RECHARGING ([\d.]+)s$/, (m) => `ЗАХВАТ ПЕРЕЗАРЯЖАЕТСЯ ${m[1]} с`],
  [/^NEED (\d+) DENARII \(YOU HAVE (\d+)\)$/, (m) => `НУЖНО ${m[1]} ДЕНАРИЕВ (У ВАС ${m[2]})`],
  [/^NEED (\d+) DENARII FOR (.+)$/, (m) => `НУЖНО ${m[1]} ДЕНАРИЕВ НА «${m[2]}»`],
  [/^(.+) JOINS! -(\d+) DENARII$/, (m) => `${m[1]} ВСТУПАЕТ В БОЙ! -${m[2]} ДЕН.`],
  [/^RAGE (\d+) \/ (\d+)$/, (m) => `ЯРОСТЬ ${m[1]} / ${m[2]}`],
  [/^\+(\d+) HP$/, (m) => `+${m[1]} HP`],
  [/^\+(\d+) DENARII • \+(\d+) RENOWN( ×([\d.]+))?$/, (m) =>
    `+${m[1]} ДЕН. • +${m[2]} СЛАВЫ${m[4] ? ` ×${m[4]}` : ''}`,
  ],
  [/^\+(\d+) RENOWN( ×([\d.]+))?$/, (m) => `+${m[1]} СЛАВЫ${m[3] ? ` ×${m[3]}` : ''}`],
  [/^BACKSTABBED! -(\d+)$/, (m) => `УДАР В СПИНУ! -${m[1]}`],
  [/^-\d+$/, (m) => m[0]],
];

export function localizeLabel(text: string): string {
  if (currentLang !== 'ru') return text;
  const content = translateContent(text);
  if (content !== text) return content;
  for (const [re, fn] of LABEL_PATTERNS) {
    const m = text.match(re);
    if (m) return fn(m);
  }
  return text;
}

const BANNER_PATTERNS: [RegExp, (m: RegExpMatchArray) => [string, string]][] = [
  [/^WAVE ([IVXLCDM]+) — (.+)$/, (m) => [`ВОЛНА ${m[1]} — ${localizedWaveTitleTitle(m[2])}`, '']],
  [/^WAVE ([IVXLCDM]+) SURVIVED$/, (m) => [`ВОЛНА ${m[1]} ПРОЙДЕНА`, '']],
  [/^(.+) ENTERS THE ARENA$/, (m) => [`${m[1]} ВЫХОДИТ НА АРЕНУ`, '']],
  [/^(.+) HAS FALLEN$/, (m) => [`${m[1]} ПОВЕРЖЕН`, '']],
  [/^THREAT TIER (\d+): (.+)$/, (m) => [`УРОВЕНЬ УГРОЗЫ ${m[1]}: ${m[2]}`, '']],
  [/^BERSERK!$/, () => ['БЕРСЕРК!', '']],
  [/^BERSERK FADES$/, () => ['БЕРСЕРК УГАС', '']],
  [/^PHOENIX RISES!$/, () => ['ФЕНИКС ВОССТАЁТ!', '']],
  [/^CROWD CONTRACT COMPLETE!$/, () => ['КОНТРАКТ ТОЛПЫ ВЫПОЛНЕН!', '']],
  [/^THE GAMES BEGIN!$/, () => ['ИГРЫ НАЧИНАЮТСЯ!', '']],
  [/^(\d+) GLADIATOR STREAK!$/, (m) => [`СЕРИЯ ИЗ ${m[1]} ГЛАДИАТОРОВ!`, '']],
  [/^CROWD FAVOR GIFT!$/, () => ['ДАР БЛАГОСКЛОННОСТИ ТОЛПЫ!', '']],
  [/^THE CROWD ROARS!$/, () => ['ТОЛПА РЕВЁТ!', '']],
  [/^(\d+) (ALLY|ALLIES) RALLIED!$/, (m) => [`ВОДУШЕВЛЕНО СОЮЗНИКОВ: ${m[1]}`, '']],
  [/^SPECTATOR TOSSED TO ARENA!$/, () => ['ЗРИТЕЛЬ БРОШЕН НА АРЕНУ!', '']],
];

function localizedWaveTitleTitle(enTitle: string): string {
  const idx = EN_WAVE_TITLE_INDEX[enTitle];
  if (idx === undefined) return enTitle;
  return RU_WAVE_TITLES[idx] ?? enTitle;
}

const EN_WAVE_TITLE_INDEX: Record<string, number> = {
  'First Blood': 0,
  'The Sand Awakens': 1,
  'Horn of the Lanista': 2,
  'Swift Blades': 3,
  'Iron Discipline': 4,
  'The Crowd Roars': 5,
  'Brutal Games': 6,
  'Aegis of Rome': 7,
  'Blood on the Marble': 8,
  'Frenzied Legion': 9,
  'Titan of the Pit': 10,
  'Unstoppable Tide': 11,
  'Burning Sands': 12,
  'Emperor’s Wrath': 13,
  'The Last Legion': 14,
  'Eternal Gauntlet': 15,
};

export function localizeBanner(title: string, subtitle: string): [string, string] {
  if (currentLang !== 'ru') return [title, subtitle];
  // Subtitles are sentences from the engine/catalogue: translate them too.
  const localSubtitle = translateContent(subtitle);
  for (const [re, fn] of BANNER_PATTERNS) {
    const m = title.match(re);
    if (m) {
      const [t] = fn(m);
      return [t, localSubtitle];
    }
  }
  return [translateContent(title), localSubtitle];
}

/** Generic content translator for options, abilities, power-ups and banners. */
export function tr(text: string): string {
  const out = getLang() === 'ru' ? translateContent(text) : text;
  // The Android build never shows keyboard hints ("[Q]", "[F]" …).
  return touchInput.enabled ? stripKeyHints(out) : out;
}
