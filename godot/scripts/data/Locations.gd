extends RefCounted
## The three arenas of the campaign. Each one reskins the whole amphitheatre
## (sky, fog, sand, stone) and adds a signature hazard.

const DEMO_ALL_OPEN := true

const LIST := [
	{
		"id": "colosseum",
		"order": 0,
		"name": {"ru": "Колизей", "en": "The Colosseum"},
		"region": {"ru": "Рим", "en": "Rome"},
		"description": {
			"ru": "Амфитеатр Флавиев на закате. Пятьдесят тысяч голосов и один песок.",
			"en": "The Flavian Amphitheatre at golden hour. Fifty thousand voices, one sand.",
		},
		"gimmick": {
			"ru": "Шипастые жаровни обжигают всех, кого в них толкнули. Полные трибуны для найма.",
			"en": "Spiked braziers burn anyone shoved into them. Full stands to recruit from.",
		},
		"goal_wave": 8,
		"difficulty": 1.0,
		"elite_bonus": 0.0,
		"laurel_mult": 1.0,
		"denarii_mult": 1.0,
		"conquest_laurels": 150,
		"accent": "f0b64b",
		"env": {
			"sky": "221a12",
			"fog": "33251a",
			"fog_density": 0.0055,
			"sun_color": "ffe2b0",
			"sun_energy": 2.1,
			"ground": "c9ab77",
			"ground_dark": "b0905c",
			"wall": "9c8663",
			"tier": "6d5c44",
			"crowd": 1.0,
		},
		"hazards": [
			{"kind": "fire", "count": 4, "radius": 1.15, "dps": 22.0, "ring": 0.58},
		],
	},
	{
		"id": "carthage",
		"order": 1,
		"name": {"ru": "Руины Карфагена", "en": "Ruins of Carthage"},
		"region": {"ru": "Африка Проконсульская", "en": "Africa Proconsularis"},
		"description": {
			"ru": "Мёртвый город на закате. Пустынные налётчики бьются среди разбитых колонн.",
			"en": "A dead city at sunset. Desert raiders fight fast among broken columns.",
		},
		"gimmick": {
			"ru": "Зыбучие пески замедляют всех внутри — толкайте туда врагов. Колонны гасят любой таран.",
			"en": "Quicksand slows everyone inside — shove foes into it. Columns stop any charge cold.",
		},
		"goal_wave": 9,
		"difficulty": 1.18,
		"elite_bonus": 0.05,
		"laurel_mult": 1.3,
		"denarii_mult": 1.15,
		"conquest_laurels": 260,
		"accent": "fb923c",
		"env": {
			"sky": "2b1636",
			"fog": "8a5a32",
			"fog_density": 0.0075,
			"sun_color": "ff9a4a",
			"sun_energy": 2.3,
			"ground": "c08a5a",
			"ground_dark": "a2713f",
			"wall": "7d6a4f",
			"tier": "584a36",
			"crowd": 1.0,
		},
		"hazards": [
			{"kind": "slow", "count": 3, "radius": 3.0, "slow": 0.45, "ring": 0.62},
			{"kind": "solid", "count": 5, "radius": 0.85, "ring": 0.52},
		],
	},
	{
		"id": "germania",
		"order": 2,
		"name": {"ru": "Тевтобургская поляна", "en": "Teutoburg Clearing"},
		"region": {"ru": "Германия", "en": "Germania"},
		"description": {
			"ru": "Лесная поляна под грозовым небом. Здесь Рим потерял три легиона.",
			"en": "A forest clearing under a storm sky. Rome lost three legions here.",
		},
		"gimmick": {
			"ru": "Костры племён жгут всех, кто подойдёт. Частокол не даёт прорваться напрямую.",
			"en": "Tribe bonfires burn anyone who comes close. The stake wall blocks straight lines.",
		},
		"goal_wave": 10,
		"difficulty": 1.32,
		"elite_bonus": 0.1,
		"laurel_mult": 1.6,
		"denarii_mult": 1.3,
		"conquest_laurels": 380,
		"accent": "8ecae6",
		"env": {
			"sky": "141b25",
			"fog": "39465a",
			"fog_density": 0.0085,
			"sun_color": "bcd0ff",
			"sun_energy": 1.75,
			"ground": "77704f",
			"ground_dark": "5d5740",
			"wall": "4d4636",
			"tier": "37322a",
			"crowd": 1.0,
		},
		"hazards": [
			{"kind": "fire", "count": 5, "radius": 1.35, "dps": 26.0, "ring": 0.66},
			{"kind": "solid", "count": 6, "radius": 0.7, "ring": 0.48},
		],
	},
]


static func get_loc(id: String) -> Dictionary:
	for l in LIST:
		if str(l["id"]) == id:
			return l
	return LIST[0]


static func is_unlocked(id: String) -> bool:
	if DEMO_ALL_OPEN:
		return true
	var loc := get_loc(id)
	var idx := int(loc["order"])
	if idx == 0:
		return true
	var prev := LIST[idx - 1]
	return Save.is_conquered(str(prev["id"]))


static func accent_of(loc: Dictionary) -> Color:
	return Color(str(loc["accent"]))


static func env_color(loc: Dictionary, key: String) -> Color:
	var env: Dictionary = loc["env"]
	return Color(str(env.get(key, "ffffff")))
