extends Node
## Localisation. Russian is the primary language; English is a full translation.
## Missing keys fall back to the key itself so nothing is ever blank.

const STR := {
	# Round 37 — типы карточек: бейдж поверх рамки называет награду одним словом
	"card.weapon": ["ОРУЖИЕ", "WEAPON"],
	"card.offense": ["АТАКА", "ATTACK"],
	"card.defense": ["ЗАЩИТА", "DEFENSE"],
	"card.utility": ["УТИЛИТА", "UTILITY"],
	"card.economy": ["ЭКОНОМИКА", "ECONOMY"],
	"card.legend": ["ЛЕГЕНДА", "LEGEND"],
	"app.title": ["ARENA VICTRIX", "ARENA VICTRIX"],
	"app.subtitle": ["АМФИТЕАТР ФЛАВИЕВ · БЕСКОНЕЧНЫЕ ВОЛНЫ", "FLAVIAN AMPHITHEATRE · ENDLESS WAVES"],
	"menu.barracks": ["КАЗАРМЫ", "BARRACKS"],
	"menu.laurels_short": ["ЛАВРЫ", "LAURELS"],
	"menu.play": ["ВЫЙТИ НА АРЕНУ", "ENTER THE ARENA"],
	"menu.arena.pick": ["КАМПАНИЯ — ВЫБЕРИТЕ АРЕНУ", "CAMPAIGN — PICK YOUR ARENA"],
	"menu.arena.pick.sub": [
		"Переживите волну-цель, чтобы завоевать локацию и открыть следующую.",
		"Survive the goal wave to conquer a location and unlock the next one.",
	],
	"menu.demo": ["ДЕМО · ВСЕ АРЕНЫ ОТКРЫТЫ", "DEMO · ALL ARENAS UNLOCKED"],
	"menu.campaign_count": ["Кампания %s/%s", "Campaign %s/%s"],
	"menu.record": ["Рекорд %s/%s", "Record %s/%s"],
	"menu.conquered": ["Завоёвано", "Conquered"],
	"menu.locked": ["ЗАКРЫТО", "LOCKED"],
	"menu.locked.hint": ["Пройдите предыдущую арену", "Clear the previous arena"],
	"menu.goal": ["ЦЕЛЬ · ВОЛНА %s", "GOAL · WAVE %s"],
	"menu.difficulty": ["Сложность", "Difficulty"],
	"menu.selected": ["ВЫБРАНО", "SELECTED"],
	"menu.enemies": ["ВРАГИ · %s", "FOES · %s"],
	"menu.laurels": ["ЛАВРЫ · %s", "LAURELS · %s"],
	"menu.chronicle": ["ЛЕТОПИСЬ КОЛИЗЕЯ", "CHRONICLE OF THE COLOSSEUM"],
	"menu.chronicle.empty": [
		"Записей пока нет. Первый забег начнёт летопись.",
		"No entries yet. Your first run starts the chronicle.",
	],
	"menu.chronicle.entry": [
		"Волна %s · %s убийств · %s",
		"Wave %s · %s kills · %s",
	],
	"menu.bonuses": ["АКТИВНЫЕ БОНУСЫ КАЗАРМ", "ACTIVE BARRACKS BONUSES"],
	"menu.bonuses.empty": [
		"Постоянных улучшений нет — лавры ждут своего часа.",
		"No permanent upgrades yet — the laurels await their hour.",
	],
	"menu.settings": ["НАСТРОЙКИ", "SETTINGS"],
	# Round 44 — окно авторов сторонних ассетов (scripts/data/Credits.gd)
	"menu.credits": ["АВТОРЫ", "CREDITS"],
	"credits.title": ["АВТОРЫ АССЕТОВ", "ASSET CREDITS"],
	"credits.subtitle": [
		"Модели и иконки, которых не было бы без этих людей.",
		"Models and icons that would not exist without these people.",
	],
	"credits.by": ["Автор: %s", "By %s"],
	"credits.source": ["Источник: %s", "Source: %s"],
	"credits.open": ["ОТКРЫТЬ", "OPEN"],
	"credits.license": [
		"Чужие ассеты остаются собственностью авторов: условия использования смотрите на странице пака перед публикацией сборки.",
		"Third-party assets stay the property of their authors: read the pack page for the terms before shipping a build.",
	],
	"credits.close": ["ЗАКРЫТЬ", "CLOSE"],
	"menu.volume": ["Громкость", "Volume"],
	"menu.music_volume": ["Музыка", "Music"],
	"menu.sfx_volume": ["Звуки", "SFX"],
	"menu.postfx": ["ПОСТООБРАБОТКА", "POST FX"],
	"menu.ink": ["ЧЕРНИЛЬНЫЙ КОНТУР", "INK OUTLINE"],
	"menu.shadows": ["ТЕНИ", "SHADOWS"],
	"menu.blood": ["КРОВЬ", "BLOOD"],
	"menu.on": ["ВКЛ", "ON"],
	"menu.off": ["ВЫКЛ", "OFF"],
	"menu.select_arena": ["Сначала выберите арену", "Pick an arena first"],
	"mode.solo.title": ["Одиночная кампания", "Solo campaign"],
	"mode.solo.desc": [
		"Бесконечные волны, босс каждые 5 волн, полная прокачка",
		"Endless waves, a boss every 5 waves, full progression",
	],
	"mode.coop.title": ["Кооператив (2 игрока)", "Co-op (2 players)"],
	"mode.coop.desc": [
		"Общий песок, общие денарии и благословения",
		"Shared sand, shared denarii and blessings",
	],
	"mode.duel.title": ["Дуэль 1 на 1", "Duel 1v1"],
	"mode.duel.desc": ["До 3 раундов без волн, без пощады", "Up to 3 rounds, no waves, no mercy"],
	"mode.training.title": ["Обучение", "Training"],
	"mode.training.desc": [
		"Уровень-тренажёр, объясняет все механики. Около 3 минут",
		"A practice arena that teaches every mechanic. About 3 minutes",
	],
	"mode.solo.tag": ["8 волн · 3 арены", "8 waves · 3 arenas"],
	"mode.coop.tag": ["Общий песок · общие лавры", "Shared sand · shared laurels"],
	"mode.duel.tag": ["До 3 раундов · без волн", "Up to 3 rounds · no waves"],
	"mode.training.tag": ["Около 3 минут · без наград", "About 3 minutes · no rewards"],
	"mode.soon": ["СКОРО", "SOON"],
	# Round 38 — панель кооператива: хост, гость, адрес и статусы
	"coop.title": ["КООПЕРАТИВ · 2 ИГРОКА", "CO-OP · 2 PLAYERS"],
	"coop.subtitle": [
		"Один песок на двоих: хост ведёт волны, гость сражается рядом. LAN, ZeroTier или Radmin VPN.",
		"One sand for two: the host runs the waves, the guest fights beside him. LAN, ZeroTier or Radmin VPN.",
	],
	"coop.host": ["СОЗДАТЬ СЕРВЕР (ХОСТ)", "HOST A GAME"],
	"coop.join": ["ПОДКЛЮЧИТЬСЯ", "JOIN"],
	"coop.start": ["НАЧАТЬ БОЙ", "START THE FIGHT"],
	"coop.back": ["НАЗАД", "BACK"],
	"coop.ip.hint": ["192.168.x.x / VPN IP", "192.168.x.x / VPN IP"],
	"coop.ip.label": ["IP ХОСТА", "HOST IP"],
	"coop.port": ["порт %d", "port %d"],
	"coop.status.idle": ["Выберите роль: поднимите сервер или подключитесь к напарнику.", "Pick a role: host a game or join your partner."],
	"coop.status.hosting": ["Ожидание напарника…", "Waiting for a partner…"],
	"coop.status.hosting_ready": ["Напарник подключился. Можно начинать бой.", "Your partner is here. You can start the fight."],
	"coop.status.joining": ["Подключение…", "Connecting…"],
	"coop.status.joined": ["Подключено. Ждём, когда хост начнёт бой.", "Connected. Waiting for the host to start."],
	"coop.status.error": ["Ошибка: %s", "Error: %s"],
	"coop.status.bye": ["Хост закрыл игру.", "The host closed the game."],
	"coop.players": ["Игроки: %d / %d", "Players: %d / %d"],
	"coop.copy": ["АДРЕС СКОПИРОВАН", "ADDRESS COPIED"],
	"coop.need_players": ["Нужен второй игрок", "A second player is required"],
	"mode.new": ["НОВОЕ", "NEW"],
	"mech.block.title": ["Блок и контратака", "Block & counter"],
	"mech.block.desc": ["Тап ПКМ: щит вскидывается на 0.4 с и опускается сам. Зелёный удар в это окно = взрывной ответ", "Tap RMB: the shield snaps up for 0.4 s and drops by itself. A GREEN strike inside that window = explosive riposte"],
	"mech.backstab.title": ["Удар в спину", "Backstab"],
	"mech.backstab.desc": ["Открытая спина +%s урона", "Open back +%s damage"],
	"mech.berserk.title": ["Берсерк [F]", "Berserk [F]"],
	"mech.berserk.desc": ["Полная ярость: щит долой, кровь рекой", "Full fury: shield down, blood flowing"],
	"mech.push.title": ["Толчок и захват", "Shove & grapple"],
	"mech.push.desc": ["[G] тап — толчок, удержание — бросок", "[G] tap to shove, hold to throw"],
	"menu.hints": [
		"ЛКМ удар · ПКМ щит (тап 0.4 с) · G толчок/захват · Q вихрь · F берсерк · Shift рывок · Esc пауза",
		"LMB attack · RMB block · G shove/grapple · Q special · F berserk · Shift dash · Esc pause",
	],
	"barracks.kicker": ["ТАВЕРНА ЛАНИСТЫ", "THE LANISTA'S TAVERN"],
	"barracks.title": ["КАЗАРМЫ СЛАВЫ", "BARRACKS OF GLORY"],
	"barracks.desc": [
		"Тратьте лавры, заработанные на песке, на постоянные улучшения. Они переживут любую смерть — арена нет.",
		"Spend laurels earned in the sand on permanent upgrades. They outlive every death — the arena does not.",
	],
	"barracks.laurels": ["ЛАВРЫ", "LAURELS"],
	"barracks.laurels.hint": ["выиграйте забег, чтобы заработать ещё", "win a run to earn more"],
	"barracks.back": ["Назад", "Back"],
	"barracks.career": ["КАРЬЕРА", "CAREER"],
	"barracks.runs": ["ЗАБЕГИ", "RUNS"],
	"barracks.best_wave": ["ЛУЧШАЯ ВОЛНА", "BEST WAVE"],
	"barracks.best_kills": ["ЛУЧШИЕ УБИЙСТВА", "BEST KILLS"],
	"barracks.bosses": ["БОССОВ ПОВЕРЖЕНО", "BOSSES SLAIN"],
	"barracks.invested": ["ВЛОЖЕНО", "INVESTED"],
	"barracks.progress": ["ПРОГРЕСС КАЗАРМ", "BARRACKS PROGRESS"],
	"barracks.levels": ["Уровней", "Levels"],
	"barracks.capacity": ["Вместимость", "Capacity"],
	"barracks.progress.hint": ["Уровень за уровнем — и волна VIII уже не стена.", "Level by level, wave VIII stops being a wall."],
	"barracks.goal": ["ЦЕНА МАКСИМУМА", "PRICE OF MAXIMUM"],
	"barracks.threat": ["ПРОГНОЗ УГРОЗЫ", "THREAT FORECAST"],
	"barracks.threat.enemies": ["Врагов: %s + предел живучести %s", "Foes: %s + durability cap %s"],
	"barracks.threat.scale": ["Рост характеристик +%s%% · элита %s%%", "Stat growth +%s%% · elite %s%%"],
	"barracks.threat.forecast": ["Волна %s — %s", "Wave %s — %s"],
	"barracks.filter.all": ["ВСЕ", "ALL"],
	"barracks.filter.offense": ["АТАКА", "ATTACK"],
	"barracks.filter.defense": ["ЗАЩИТА", "DEFENSE"],
	"barracks.filter.utility": ["УТИЛИТЫ", "UTILITY"],
	"barracks.filter.economy": ["ЭКОНОМИКА", "ECONOMY"],
	"barracks.filter.legend": ["ЛЕГЕНДАРНЫЕ", "LEGENDARY"],
	"barracks.max": ["МАКСИМУМ", "MAXED"],
	"barracks.level": ["Ур. %s", "Lv. %s"],
	"barracks.not_enough": ["Не хватает лавров", "Not enough laurels"],
	"barracks.view.upgrades": ["УЛУЧШЕНИЯ", "UPGRADES"],
	"barracks.view.talents": ["ТАЛАНТЫ", "TALENTS"],
	"barracks.talents.kicker": ["ШКОЛЫ АРЕНЫ", "SCHOOLS OF THE SAND"],
	"barracks.talents.desc": [
		"Таланты не прибавляют проценты — они меняют правила: парирование бьёт волной, удар в спину возвращает рывок, жаровня взрывается.",
		"Talents do not add percentages — they change the rules: a parry throws a shockwave, a backstab returns the dash, a brazier explodes.",
	],
	"barracks.talents.keystone": ["КЛЮЧЕВОЙ", "KEYSTONE"],
	"barracks.talents.legend": ["ЛЕГЕНДА", "LEGEND"],
	"barracks.talents.locked1": ["Сначала изучи %s талант школы", "Study %s school talent first"],
	"barracks.talents.locked2": ["Сначала изучи %s таланта школы", "Study %s school talents first"],
	"barracks.talents.locked5": ["Сначала изучи %s талантов школы", "Study %s school talents first"],
	"barracks.talents.studied": ["Изучено талантов", "Talents studied"],
	"barracks.talents.empty": ["В этой школе ещё ничего не изучено", "Nothing studied in this school yet"],
	"barracks.talents.hint": [
		"Ключевой талант открывается после первого таланта школы; легендарный — после трёх.",
		"A keystone opens after the school's first talent; the legendary one after three.",
	],
	"hud.wave": ["ВОЛНА", "WAVE"],
	"hud.health": ["ЗДОРОВЬЕ", "HEALTH"],
	"hud.glory": ["ОПЫТ СЛАВЫ", "GLORY XP"],
	"hud.denarii": ["денарии", "denarii"],
	"hud.allies": ["Союзники", "Allies"],
	"hud.fury": ["ЯРОСТЬ", "FURY"],
	"hud.crowd": ["Толпа", "Crowd"],
	"hud.glory_stat": ["Слава", "Glory"],
	"hud.kills": ["Убийства", "Kills"],
	"hud.backstabs": ["В спину", "Backstabs"],
	"hud.parries": ["Парирование", "Parries"],
	"hud.throws": ["Брошено", "Throws"],
	"hud.series": ["Серия", "Series"],
	"hud.laurels_if_fall": ["Лавры, если пасть сейчас", "Laurels if you fall now"],
	"hud.arsenal": ["АРСЕНАЛ (%s)", "ARSENAL (%s)"],
	"hud.rank": ["РАНГ %s", "RANK %s"],
	"hud.controls": ["УПРАВЛЕНИЕ", "CONTROLS"],
	"hud.device.keyboard": ["КЛАВИАТУРА", "KEYBOARD"],
	"hud.device.pad": ["ГЕЙМПАД", "GAMEPAD"],
	"hud.slot_locked": ["ещё не выбрано", "not drafted yet"],
	"hud.cooldown": ["Откат: %s с", "Cooldown: %s s"],
	"hud.charge": ["Заряд ярости: %s%%", "Fury charge: %s%%"],
	"hud.pause": ["Пауза", "Pause"],
	"hud.menu": ["Меню", "Menu"],
	"hud.contract": ["КОНТРАКТ ТОЛПЫ", "CROWD CONTRACT"],
	"hud.next_wave": ["СХВАТКА — СЛЕДУЮЩАЯ ВОЛНА ЧЕРЕЗ %s С", "FIGHT — NEXT WAVE IN %s S"],
	"hud.wave_in_progress": ["СХВАТКА — ОСТАЛОСЬ ВРАГОВ: %s", "FIGHT — FOES REMAINING: %s"],
	"hud.attack": ["АТАКА", "ATTACK"],
	"hud.attack.hint": ["ЛКМ — все режимы", "LMB — all modes"],
	"hud.summon": ["ПРИЗЫВ [Q]", "SUMMON [Q]"],
	"hud.special": ["СПЕЦУДАР [Q]", "SPECIAL [Q]"],
	"hud.berserk": ["БЕРСЕРК [F]", "BERSERK [F]"],
	"hud.parry": ["ЩИТ [ПКМ]", "SHIELD [RMB]"],
	"hud.shove": ["ТОЛЧОК [G]", "SHOVE [G]"],
	"hud.ready": ["ГОТОВО", "READY"],
	"hud.locked": ["ЗАКРЫТО", "LOCKED"],
	"hud.killstreak": ["СЕРИЯ %s", "SERIES %s"],
	"hud.crowd.roar": ["ТОЛПА РЕВЁТ", "THE CROWD ROARS"],
	"hud.arena_time": ["ВРЕМЯ АРЕНЫ", "ARENA TIME"],
	"hud.conquest": ["Завоевание %s/%s", "Conquest %s/%s"],
	"pause.kicker": ["АРЕНА НА ПАУЗЕ", "ARENA PAUSED"],
	"pause.title": ["ПЕРЕДОХНЁМ", "TAKE A BREATH"],
	"pause.desc": [
		"Толпа ждёт. Тапните ПКМ: щит вскинется на 0.4 с и опустится сам. Оружие врага светится ЗЕЛЁНЫМ — удар в окно щита даёт мощную контратаку. КРАСНОЕ — нельзя.",
		"The crowd is waiting. Hold RMB to block. A GREEN weapon flash can be parried for a heavy riposte. RED cannot.",
	],
	"pause.wave": ["ВОЛНА", "WAVE"],
	"pause.time": ["ВРЕМЯ АРЕНЫ", "ARENA TIME"],
	"pause.denarii": ["ДЕНАРИИ", "DENARII"],
	"pause.series": ["ЛУЧШАЯ СЕРИЯ", "BEST SERIES"],
	"pause.settings": ["НАСТРОЙКИ", "SETTINGS"],
	"pause.shake": ["Тряска камеры", "Camera shake"],
	"pause.damage_numbers": ["Цифры урона", "Damage numbers"],
	"pause.fullscreen": ["Во весь экран", "Fullscreen"],
	"pause.postfx": ["Постобработка", "Post-processing"],
	"pause.ink": ["Чернильный контур", "Ink outline"],
	"pause.ink.tip": [
		"Комикс-обводка кадра в духе Borderlands: тёмный контур по краям и штриховка в тенях. По умолчанию выключена — путь без постобработки остаётся прежним.",
		"Borderlands-style comic outline: a dark rim on every edge plus hatching in the shadows. Off by default — the no-post-processing path stays untouched.",
	],
	"pause.blood": ["Кровь и следы", "Blood & trails"],
	"pause.shadows": ["Тени", "Shadows"],
	"pause.volume": ["Громкость", "Volume"],
	"pause.music_volume": ["Музыка", "Music"],
	"pause.sfx_volume": ["Звуки", "SFX"],
	"pause.continue": ["ПРОДОЛЖИТЬ БОЙ", "RESUME FIGHT"],
	"pause.to_menu": ["В ГЛАВНОЕ\nМЕНЮ", "MAIN\nMENU"],
	"pause.record": [
		"Личный рекорд %s убийств · %s продержались · %s Слава",
		"Personal record %s kills · lasted %s · %s Glory",
	],
	"pause.language": ["ЯЗЫК", "LANGUAGE"],
	"over.kicker": ["АРЕНА ЗАПОМНИТ", "THE ARENA REMEMBERS"],
	"over.title": ["ВЫ ПАЛИ", "YOU HAVE FALLEN"],
	"over.killed_by": ["Убит: %s", "Slain by: %s"],
	"over.wave": ["ВОЛНА", "WAVE"],
	"over.kills": ["УБИЙСТВА", "KILLS"],
	"over.time": ["ВРЕМЯ", "TIME"],
	"over.series": ["СЕРИЯ", "SERIES"],
	"over.laurels": ["ЛАВРЫ", "LAURELS"],
	"over.glory": ["СЛАВА", "GLORY"],
	"over.contract_done": ["КОНТРАКТ ВЫПОЛНЕН", "CONTRACT COMPLETE"],
	"over.contract_failed": ["КОНТРАКТ ПРОВАЛЕН", "CONTRACT FAILED"],
	"over.retry": ["ЕЩЁ РАЗ", "AGAIN"],
	"over.barracks": ["В КАЗАРМЫ", "BARRACKS"],
	"over.menu": ["В МЕНЮ", "MENU"],
	"over.new_record": ["НОВЫЙ РЕКОРД", "NEW RECORD"],
	"over.victory": ["АРЕНА ЗАВОЕВАНА", "ARENA CONQUERED"],
	"level.kicker": ["СЛАВА РАСТЁТ", "GLORY GROWS"],
	"level.title": ["УРОВЕНЬ %s", "LEVEL %s"],
	"level.desc": [
		"Выберите одно усиление. Оно действует до конца забега.",
		"Choose one boon. It lasts until the end of this run.",
	],
	"level.choose": ["ВЗЯТЬ", "TAKE"],
	"level.max": ["Все усиления собраны", "All boons collected"],
	"combat.backstab": ["В СПИНУ", "BACKSTAB"],
	"combat.parry": ["ПАРИРОВАНИЕ", "PARRY"],
	"combat.crit": ["КРИТ", "CRIT"],
	"combat.blocked": ["БЛОК", "BLOCKED"],
	"combat.counter": ["КОНТРАТАКА", "COUNTER"],
	"combat.counter_ready": ["КОНТРАТАКА ГОТОВА", "COUNTER READY"],
	"combat.execution": ["КАЗНЬ", "EXECUTION"],
	"combat.brazier": ["В ЖАРОВНЮ", "INTO THE BRAZIER"],
	"combat.bowling": ["СНОС", "BOWLED OVER"],
	"combat.crush": ["СОКРУШАЮЩИЙ УДАР", "CRUSHING BLOW"],
	"combat.special": ["ВИХРЬ", "WHIRLWIND"],
	"combat.shield_tap": ["ЩИТ", "SHIELD"],
	"combat.phoenix": ["ФЕНИКС", "PHOENIX"],
	"talents.proc.shockwave": ["РАСКАТ", "SHOCKWAVE"],
	"talents.proc.sand_ghost": ["ПРИЗРАК ПЕСКА", "SAND GHOST"],
	"talents.proc.bleed": ["КРОВОТЕЧЕНИЕ", "BLEEDING"],
	"talents.proc.second_wind": ["ВТОРОЕ ДЫХАНИЕ", "SECOND WIND"],
	"talents.proc.thorns": ["ХОЛОДНАЯ ЯРОСТЬ", "COLD FURY"],
	"talents.proc.pyromancer": ["ПИРОМАН", "PYROMANCER"],
	"talents.proc.mars": ["АВАТАРА МАРСА", "AVATAR OF MARS"],
	"wave.set": ["ВОЛНА %s · %s", "WAVE %s · %s"],
	"wave.boss": ["ЧЕМПИОН АРЕНЫ", "CHAMPION OF THE ARENA"],
	"wave.clear": ["ВОЛНА ПРОЙДЕНА", "WAVE CLEARED"],
	"wave.bonus": ["+%s лавров", "+%s laurels"],
	"contract.kicker": ["КИНЖАЛ В ТЕМНОТЕ", "DAGGER IN THE DARK"],
	"contract.kicker2": ["ЖАЖДА КРОВИ", "BLOODLUST"],
	"contract.kicker3": ["ХЛЕБА И ЗРЕЛИЩ", "BREAD AND CIRCUSES"],
	"contract.kicker4": ["СТАЛЬНОЙ ВАЛ", "IRON WALL"],
	# Round 42 — учебный полигон: семь шагов, у каждого своя подсказка
	"tutorial.title": ["УЧЕБНЫЙ ПОЛИГОН", "TRAINING GROUND"],
	"tutorial.kicker": ["ШАГ %d ИЗ %d", "STEP %d OF %d"],
	"tutorial.progress": ["ПОЛИГОН · ШАГ %d ИЗ %d", "TRAINING · STEP %d OF %d"],
	"tutorial.step.1.title": ["Движение и рывок", "Movement and dash"],
	"tutorial.step.1.hint": [
		"WASD — идти. Пройди сквозь золотое кольцо на песке, затем нажми Shift и уйди рывком.",
		"WASD walks. Walk through the gold ring on the sand, then press Shift and dash away.",
	],
	"tutorial.step.2.title": ["Серия ударов", "Strike chain"],
	"tutorial.step.2.hint": [
		"ЛКМ — удар. Нанеси три удара подряд: третий в связке тяжелее.",
		"LMB strikes. Land three blows in a row: the third link of the chain is heavier.",
	],
	"tutorial.step.3.title": ["Блок и парирование", "Block and parry"],
	"tutorial.step.3.hint": [
		"Держи ПКМ, подними щит и встреть ЗЕЛЁНЫЙ удар в замахе — нужно два парирования.",
		"Hold RMB, raise the shield and meet the GREEN strike mid-swing — two parries needed.",
	],
	"tutorial.step.4.title": ["Парирование и удар в спину", "Parry and backstab"],
	"tutorial.step.4.hint": [
		"ПКМ — щит. Отбей ЗЕЛЁНЫЙ удар: враг оглушён на пару секунд. Пока он стоит, обойди сзади и бей ЛКМ в спину.",
		"RMB raises the shield. Parry the GREEN strike: the enemy is stunned for a couple of seconds. While he stands, circle behind and strike the back with LMB.",
	],
	"tutorial.step.4.after": [
		"Враг оглушён и стоит. Обойди его сзади и бей ЛКМ в спину.",
		"He is stunned and standing. Get behind him and strike the back with LMB.",
	],
	"tutorial.stun_tag": ["ОГЛУШЁН", "STUNNED"],
	"tutorial.step.5.title": ["Уклонение от красного", "Dodging the red"],
	"tutorial.step.5.hint": [
		"КРАСНЫЙ телеграф не парируется. Уйди из него рывком Shift, не получив урона.",
		"The RED telegraph cannot be parried. Leave it with a Shift dash without taking a hit.",
	],
	"tutorial.step.6.title": ["Спецспособность", "Special ability"],
	"tutorial.step.6.hint": [
		"Q — вихрь по конусу. Собери трёх слабых бойцов и уложи их одним ударом.",
		"Q is the cone whirl. Gather three weak fighters and drop them in one swing.",
	],
	"tutorial.step.6.after": [
		"Способность ушла в песок. Дождись отката и добей группу — Q.",
		"The ability hit the sand. Wait for the cooldown and finish the group with Q.",
	],
	"tutorial.step.7.title": ["Финальная дуэль", "Final duel"],
	"tutorial.step.7.hint": [
		"Всё сразу: блок, парирование, таран, Q. Уложи мурмиллона и вернись в лудус.",
		"Everything at once: block, parry, bash, Q. Put the murmillo down and return to the ludus.",
	],
	"tutorial.done.title": ["Полигон пройден", "Training complete"],
	"tutorial.done.hint": [
		"Все механики в руках. Возвращаемся в лудус — и на песок.",
		"Every mechanic is in your hands. Back to the ludus — and then to the sand.",
	],
	"tutorial.retry": ["ПРОПУСТИЛ УДАР — ЕЩЁ РАЗ", "HIT TAKEN — AGAIN"],
	"training.done": ["ТРЕНИРОВКА ЗАВЕРШЕНА", "TRAINING COMPLETE"],
	"common.close": ["Закрыть", "Close"],
	"common.yes": ["Да", "Yes"],
	"common.no": ["Нет", "No"],
	"common.soon": ["Появится позже", "Coming later"],
	"common.level": ["Уровень %s", "Level %s"],
	"common.max": ["максимум", "max"],
	"common.empty": ["—", "—"],
}

var lang: String = "ru"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	lang = str(Save.get_setting("lang", "ru"))
	if lang != "en":
		lang = "ru"


func t(key: String) -> String:
	var row: Variant = STR.get(key, null)
	if row == null:
		return key
	var arr: Array = row
	if lang == "en":
		return str(arr[1])
	return str(arr[0])


func tf(key: String, args: Array) -> String:
	var s = t(key)
	if args.is_empty():
		return s
	return s % args


## Picks the current language out of an inline {"ru": ..., "en": ...} dictionary.
## Used by gameplay data so weapons/upgrades live next to their numbers.
func l(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return str(value)
	var d: Dictionary = value
	return str(d.get(lang, d.get("ru", "")))


func set_lang(new_lang: String) -> void:
	lang = "en" if new_lang == "en" else "ru"
	Save.set_setting("lang", lang)


func toggle_lang() -> void:
	set_lang("en" if lang == "ru" else "ru")
