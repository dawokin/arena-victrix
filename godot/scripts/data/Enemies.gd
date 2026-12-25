extends RefCounted
## Enemy archetypes. Stats are per-wave-1 values; WaveDirector scales them.

const LIST := [
	{
		"id": "pit_fighter",
		"name": {"ru": "Вольный боец", "en": "Pit Fighter"},
		"hp": 52.0, "damage": 9.0, "speed": 4.9, "range": 2.3, "arc": 105.0,
		"windup": 0.62, "recover": 0.75, "cooldown": 1.55, "radius": 0.55,
		"xp": 10, "denarii": 4, "shield": false, "ranged": false, "weight": 1.0,
		"color": "8a6b4a", "trim": "d9c8a8", "weapon": "sword", "weapon_len": 0.95, "kit": "brawler",
	},
	{
		"id": "skirmisher",
		"name": {"ru": "Пустынный налётчик", "en": "Desert Skirmisher"},
		"hp": 40.0, "damage": 7.0, "speed": 5.9, "range": 2.0, "arc": 110.0,
		"windup": 0.46, "recover": 0.6, "cooldown": 1.15, "radius": 0.5,
		"xp": 9, "denarii": 4, "shield": false, "ranged": false, "weight": 1.0,
		"color": "a4652f", "trim": "e7c48a", "weapon": "dagger", "weapon_len": 0.6, "kit": "desert",
	},
	{
		"id": "murmillo",
		"name": {"ru": "Мурмиллон", "en": "Murmillo"},
		"hp": 96.0, "damage": 13.0, "speed": 4.2, "range": 2.4, "arc": 120.0,
		"windup": 0.8, "recover": 0.95, "cooldown": 2.0, "radius": 0.62,
		"xp": 16, "denarii": 7, "shield": true, "ranged": false, "weight": 1.0,
		"color": "4b5a71", "trim": "c8d3e4", "weapon": "sword", "weapon_len": 1.0, "kit": "murmillo",
	},
	{
		"id": "retiarius",
		"name": {"ru": "Ретиарий", "en": "Retiarius"},
		"hp": 64.0, "damage": 10.0, "speed": 5.1, "range": 3.4, "arc": 60.0,
		"windup": 0.66, "recover": 0.8, "cooldown": 1.7, "radius": 0.55,
		"xp": 13, "denarii": 6, "shield": false, "ranged": false, "weight": 1.0,
		"color": "6b7f6a", "trim": "d6e2cf", "weapon": "trident", "weapon_len": 2.1, "kit": "retiarius",
	},
	{
		"id": "sagittarius",
		"name": {"ru": "Сагиттарий", "en": "Sagittarius"},
		"hp": 42.0, "damage": 8.0, "speed": 4.7, "range": 11.0, "arc": 20.0,
		"windup": 0.85, "recover": 0.7, "cooldown": 2.4, "radius": 0.5,
		"xp": 12, "denarii": 5, "shield": false, "ranged": true, "weight": 1.0,
		"color": "7a5f86", "trim": "e0d2ea", "weapon": "bow", "weapon_len": 0.8, "kit": "sagittarius",
	},
	{
		"id": "champion",
		"name": {"ru": "Чемпион арены", "en": "Arena Champion"},
		"hp": 300.0, "damage": 17.0, "speed": 4.6, "range": 2.9, "arc": 170.0,
		"windup": 0.75, "recover": 0.85, "cooldown": 1.6, "radius": 0.78,
		"xp": 90, "denarii": 40, "shield": true, "ranged": false, "weight": 0.0,
		"color": "71262c", "trim": "ffd98a", "weapon": "greatsword", "weapon_len": 1.5, "kit": "champion",
	},
]

const TRAITS := [
	{
		"id": "swift", "name": {"ru": "Стремительный", "en": "Swift"},
		"desc": {"ru": "+28% скорости движения", "en": "+28% movement speed"},
		"color": "38bdf8", "speed": 1.28, "hp": 1.0, "damage": 1.0, "scale": 1.0,
	},
	{
		"id": "brutal", "name": {"ru": "Свирепый", "en": "Brutal"},
		"desc": {"ru": "+40% урона", "en": "+40% damage"},
		"color": "fb7185", "speed": 1.0, "hp": 1.0, "damage": 1.4, "scale": 1.0,
	},
	{
		"id": "titan", "name": {"ru": "Титан", "en": "Titan"},
		"desc": {"ru": "+80% HP и размер", "en": "+80% HP and size"},
		"color": "f97316", "speed": 0.95, "hp": 1.8, "damage": 1.0, "scale": 1.25,
	},
	{
		"id": "vampiric", "name": {"ru": "Вампир", "en": "Vampiric"},
		"desc": {"ru": "Лечится на 25% нанесённого урона", "en": "Heals for 25% of damage dealt"},
		"color": "a855f7", "speed": 1.0, "hp": 1.0, "damage": 1.0, "scale": 1.0,
	},
	{
		"id": "burning", "name": {"ru": "Горящий", "en": "Burning"},
		"desc": {"ru": "Поджигает при касании", "en": "Sets you alight on touch"},
		"color": "ff6b1a", "speed": 1.05, "hp": 1.0, "damage": 1.0, "scale": 1.0,
	},
	{
		"id": "aegis", "name": {"ru": "Эгида", "en": "Aegis"},
		"desc": {"ru": "Башенный щит: фронтальный урон снижен", "en": "Tower shield: frontal damage reduced"},
		"color": "94a3b8", "speed": 0.95, "hp": 1.2, "damage": 1.0, "scale": 1.05,
	},
]


static func get_arch(id: String) -> Dictionary:
	for a in LIST:
		if str(a["id"]) == id:
			return a
	return LIST[0]


static func get_trait(id: String) -> Dictionary:
	for t in TRAITS:
		if str(t["id"]) == id:
			return t
	return {}


static func name_of(arch: Dictionary) -> String:
	return Loc.l(arch["name"])
