extends RefCounted
## Barracks power-ups: permanent upgrades bought with laurels between runs.

const LIST := [
	{
		"id": "might", "name": {"ru": "Мощь", "en": "Might"}, "latin": "Vis",
		"category": "offense", "max_level": 8, "base_cost": 30, "cost_growth": 1.45,
		"effect": {"ru": "Урон +6%", "en": "Damage +6%"}, "accent": "fb7185",
	},
	{
		"id": "sicarius", "name": {"ru": "Сикарий", "en": "Sicarius"}, "latin": "Magister a tergo",
		"category": "offense", "max_level": 5, "base_cost": 55, "cost_growth": 1.5,
		"effect": {"ru": "Множитель удара в спину +0.10x", "en": "Backstab multiplier +0.10x"},
		"accent": "f472b6",
	},
	{
		"id": "fortuna", "name": {"ru": "Фортуна", "en": "Fortuna"}, "latin": "Fortuna audax",
		"category": "offense", "max_level": 5, "base_cost": 50, "cost_growth": 1.5,
		"effect": {"ru": "Шанс крита +2%", "en": "Crit chance +2%"}, "accent": "fbbf24",
	},
	{
		"id": "fury", "name": {"ru": "Ярость", "en": "Fury"}, "latin": "Ira",
		"category": "offense", "max_level": 5, "base_cost": 40, "cost_growth": 1.45,
		"effect": {"ru": "Набор ярости +12%", "en": "Fury gain +12%"}, "accent": "ef4444",
	},
	{
		"id": "wrath", "name": {"ru": "Гнев", "en": "Wrath"}, "latin": "Furor",
		"category": "offense", "max_level": 5, "base_cost": 60, "cost_growth": 1.5,
		"effect": {"ru": "Длительность берсерка +0.6 с", "en": "Berserk duration +0.6s"},
		"accent": "f97316",
	},
	{
		"id": "vitality", "name": {"ru": "Живучесть", "en": "Vitality"}, "latin": "Vigor",
		"category": "defense", "max_level": 8, "base_cost": 28, "cost_growth": 1.4,
		"effect": {"ru": "Максимум HP +12", "en": "Max health +12"}, "accent": "4ade80",
	},
	{
		"id": "ward", "name": {"ru": "Оберег", "en": "Ward"}, "latin": "Praesidium",
		"category": "defense", "max_level": 6, "base_cost": 45, "cost_growth": 1.5,
		"effect": {"ru": "Получаемый урон −2,5%", "en": "Damage taken −2.5%"}, "accent": "60a5fa",
	},
	{
		"id": "recovery", "name": {"ru": "Восстановление", "en": "Recovery"}, "latin": "Recuperatio",
		"category": "defense", "max_level": 6, "base_cost": 42, "cost_growth": 1.5,
		"effect": {"ru": "Регенерация HP +0,25/с", "en": "Health regen +0.25/s"}, "accent": "34d399",
	},
	{
		"id": "swiftness", "name": {"ru": "Проворство", "en": "Swiftness"}, "latin": "Celeritas",
		"category": "utility", "max_level": 6, "base_cost": 32, "cost_growth": 1.45,
		"effect": {"ru": "Скорость движения +3%", "en": "Move speed +3%"}, "accent": "38bdf8",
	},
	{
		"id": "alacrity", "name": {"ru": "Расторопность", "en": "Alacrity"}, "latin": "Alacritas",
		"category": "utility", "max_level": 6, "base_cost": 48, "cost_growth": 1.5,
		"effect": {"ru": "Все перезарядки −3%", "en": "All cooldowns −3%"}, "accent": "a78bfa",
	},
	{
		"id": "grip", "name": {"ru": "Железная хватка", "en": "Iron Grip"}, "latin": "Manus ferrea",
		"category": "utility", "max_level": 5, "base_cost": 44, "cost_growth": 1.45,
		"effect": {"ru": "Толчок −6% КД, дальность захвата +0,2 м", "en": "Shove −6% CD, grapple range +0.2m"},
		"accent": "facc15",
	},
	{
		"id": "lanista", "name": {"ru": "Ланиста", "en": "Lanista"}, "latin": "Doctrina",
		"category": "utility", "max_level": 5, "base_cost": 58, "cost_growth": 1.5,
		"effect": {"ru": "Сила призванных союзников +10%", "en": "Summoned ally power +10%"},
		"accent": "c084fc",
	},
	{
		"id": "greed", "name": {"ru": "Алчность", "en": "Greed"}, "latin": "Avaritia",
		"category": "economy", "max_level": 6, "base_cost": 40, "cost_growth": 1.5,
		"effect": {"ru": "Получаемые денарии +12%", "en": "Denarii gained +12%"}, "accent": "fbbf24",
	},
	{
		"id": "growth", "name": {"ru": "Рост", "en": "Growth"}, "latin": "Incrementum",
		"category": "economy", "max_level": 6, "base_cost": 46, "cost_growth": 1.5,
		"effect": {"ru": "Получаемый опыт славы +8%", "en": "Glory XP gained +8%"}, "accent": "a3e635",
	},
	{
		"id": "purse", "name": {"ru": "Тугой кошелёк", "en": "Deep Purse"}, "latin": "Crumena",
		"category": "economy", "max_level": 4, "base_cost": 70, "cost_growth": 1.6,
		"effect": {"ru": "Стартовые денарии +25", "en": "Starting denarii +25"}, "accent": "fde047",
	},
	{
		"id": "phoenix", "name": {"ru": "Феникс", "en": "Phoenix"}, "latin": "Alter spiritus",
		"category": "legend", "max_level": 1, "base_cost": 340, "cost_growth": 1.0,
		"effect": {
			"ru": "Одно воскрешение за забег с 40% HP и ударной волной",
			"en": "Revive once per run at 40% HP with a shockwave",
		},
		"accent": "fb923c",
	},
	{
		"id": "arms", "name": {"ru": "Оружие ветерана", "en": "Veteran's Arms"}, "latin": "Arma veterani",
		"category": "legend", "max_level": 1, "base_cost": 260, "cost_growth": 1.0,
		"effect": {
			"ru": "Начинать каждый забег с уже открытой дакийской фалькс",
			"en": "Start every run with the Dacian Great Falx already unlocked",
		},
		"accent": "f8fafc",
	},
]

const CATEGORIES := ["offense", "defense", "utility", "economy", "legend"]


static func get_def(id: String) -> Dictionary:
	for d in LIST:
		if str(d["id"]) == id:
			return d
	return {}


static func cost(def: Dictionary, level: int) -> int:
	if def.is_empty():
		return 0
	var base := float(def["base_cost"])
	var growth := float(def["cost_growth"])
	return int(round(base * pow(growth, float(level))))


static func accent_of(def: Dictionary) -> Color:
	if def.is_empty():
		return Color.WHITE
	return Color(str(def["accent"]))


static func in_category(cat: String) -> Array:
	var out: Array = []
	for d in LIST:
		if str(d["category"]) == cat:
			out.append(d)
	return out
