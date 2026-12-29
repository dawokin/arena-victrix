extends RefCounted
## Round 46 — четыре уровня сложности. Один источник чисел для меню, забега,
## врагов и наград: `Run` читает выбор из сейва, `Arena` умножает на него
## здоровье и урон спавна, `Enemy` берёт из него темп, фланги и отход.
##
## Правило, которое нельзя ломать: сложность НИКОГДА не отключает избегание
## опасностей. Костёр жжёт врага только тогда, когда его туда затолкал игрок —
## на любом уровне, включая «Новобранца».
##
## `parry_hint` (round 47) — подсказка окна парирования: на двух нижних уровнях
## зелёный телеграф ярко вспыхивает ровно в тот момент, когда ПКМ засчитается
## парированием. На «Гладиаторе» и «Чемпионе» подсказки нет: там окно читается
## по самому телеграфу, как и задумано.
##
## `reward` — множитель ВСЕХ наград забега: денарии за убийства и волны,
## лавры за забег и контракт. Он применяется один раз, в `Run`, поэтому
## карточки, контракты и итог экрана не могут разойтись.

const LIST := [
	{
		"id": "recruit",
		"name": {"ru": "НОВОБРАНЕЦ", "en": "RECRUIT"},
		"latin": "Tiro",
		"blurb": {
			"ru": "Медленные враги, меньше здоровья и урона. Отход после удара выключен.",
			"en": "Slower foes with less health and damage. No step-back after a blow.",
		},
		"reward": 0.75,
		"hp": 0.80, "damage": 0.80, "speed": 0.90,
		"cooldown": 1.20, "telegraph": 1.15,
		"flank": 0.30, "ability": 0.60,
		"step_back": false, "dodge": 0.0,
		"parry_hint": true,
		"accent": "9c8a63",
	},
	{
		"id": "fighter",
		"name": {"ru": "БОЕЦ", "en": "FIGHTER"},
		"latin": "Gladiator",
		"blurb": {
			"ru": "Стандартный баланс: базовый ИИ, честные телеграфы.",
			"en": "The standard balance: the baseline AI and honest telegraphs.",
		},
		"reward": 1.00,
		"hp": 1.00, "damage": 1.00, "speed": 1.00,
		"cooldown": 1.00, "telegraph": 1.00,
		"flank": 1.00, "ability": 1.00,
		"step_back": false, "dodge": 0.10,
		"parry_hint": true,
		"accent": "e6c15c",
	},
	{
		"id": "gladiator",
		"name": {"ru": "ГЛАДИАТОР", "en": "GLADIATOR"},
		"latin": "Primus Palus",
		"blurb": {
			"ru": "Агрессивный ИИ: отход после удара, фланги, способности чаще.",
			"en": "Aggressive AI: steps back after a blow, takes the flanks, uses abilities.",
		},
		"reward": 1.35,
		"hp": 1.12, "damage": 1.15, "speed": 1.06,
		"cooldown": 0.88, "telegraph": 0.92,
		"flank": 1.45, "ability": 1.35,
		"step_back": true, "dodge": 0.28,
		"parry_hint": false,
		"accent": "e2864a",
	},
	{
		"id": "champion",
		"name": {"ru": "ЧЕМПИОН", "en": "CHAMPION"},
		"latin": "Amphitheatri Rex",
		"blurb": {
			"ru": "Больше здоровья и урона, быстрые телеграфы, уклонение и синергии.",
			"en": "More health and damage, fast telegraphs, dodges and full synergy.",
		},
		"reward": 1.75,
		"hp": 1.32, "damage": 1.30, "speed": 1.10,
		"cooldown": 0.78, "telegraph": 0.82,
		"flank": 1.85, "ability": 1.70,
		"step_back": true, "dodge": 0.45,
		"parry_hint": false,
		"accent": "d94a3d",
	},
]

const DEFAULT_ID := "fighter"
const SECTION := "difficulty"


static func ids() -> Array:
	var out: Array = []
	for row in LIST:
		out.append(str(row["id"]))
	return out


## Уровень по id; неизвестный id (старый сейв, опечатка) — «Боец».
static func get_level(id: String) -> Dictionary:
	for row in LIST:
		if str(row["id"]) == id:
			return row
	return LIST[1]


static func has(id: String) -> bool:
	return ids().has(id)


## Множитель наград: 0.75 / 1.0 / 1.35 / 1.75.
static func reward_of(id: String) -> float:
	return float(get_level(id)["reward"])


## Нужна ли вспышка-подсказка окна парирования на этом уровне.
static func parry_hint_of(id: String) -> bool:
	return bool(get_level(id).get("parry_hint", false))


## Подпись для меню: «×135%».
static func reward_label(id: String) -> String:
	return "×%d%%" % int(round(reward_of(id) * 100.0))


## Сложность из сейва, всегда валидная.
static func saved() -> String:
	var id := str(Save.get_setting(SECTION, DEFAULT_ID))
	return id if has(id) else DEFAULT_ID


static func save(id: String) -> void:
	Save.set_setting(SECTION, id if has(id) else DEFAULT_ID)
