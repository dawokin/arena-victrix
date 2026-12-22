extends RefCounted
## In-run level-up boons. Three are offered each level; the player picks one.

const LIST := [
	{
		"id": "might", "kind": "stat", "max": 5, "accent": "fb7185",
		"title": {"ru": "Мощь", "en": "Might"},
		"desc": {"ru": "+12% урона до конца забега", "en": "+12% damage until the run ends"},
	},
	{
		"id": "vigor", "kind": "stat", "max": 5, "accent": "4ade80",
		"title": {"ru": "Живучесть", "en": "Vigor"},
		"desc": {"ru": "+20 к максимуму HP и лечение на 20", "en": "+20 max HP and heal for 20"},
	},
	{
		"id": "swift", "kind": "stat", "max": 4, "accent": "38bdf8",
		"title": {"ru": "Проворство", "en": "Swiftness"},
		"desc": {"ru": "+6% скорости движения", "en": "+6% move speed"},
	},
	{
		"id": "ferocity", "kind": "stat", "max": 4, "accent": "f97316",
		"title": {"ru": "Свирепость", "en": "Ferocity"},
		"desc": {"ru": "+8% скорости атаки", "en": "+8% attack speed"},
	},
	{
		"id": "precision", "kind": "stat", "max": 4, "accent": "fbbf24",
		"title": {"ru": "Точность", "en": "Precision"},
		"desc": {"ru": "+6% шанса критического удара", "en": "+6% critical chance"},
	},
	{
		"id": "leech", "kind": "stat", "max": 3, "accent": "a855f7",
		"title": {"ru": "Кровопийца", "en": "Bloodletter"},
		"desc": {"ru": "+4% вампиризма", "en": "+4% lifesteal"},
	},
	{
		"id": "rage", "kind": "stat", "max": 3, "accent": "ef4444",
		"title": {"ru": "Иступление", "en": "Frenzy"},
		"desc": {"ru": "+20% набора ярости", "en": "+20% fury gain"},
	},
	{
		"id": "focus", "kind": "stat", "max": 3, "accent": "a78bfa",
		"title": {"ru": "Сосредоточение", "en": "Focus"},
		"desc": {"ru": "−6% ко всем перезарядкам", "en": "−6% to all cooldowns"},
	},
	{
		"id": "ward", "kind": "stat", "max": 4, "accent": "60a5fa",
		"title": {"ru": "Оберег", "en": "Ward"},
		"desc": {"ru": "−6% получаемого урона", "en": "−6% damage taken"},
	},
	{
		"id": "greed", "kind": "stat", "max": 3, "accent": "fde047",
		"title": {"ru": "Алчность", "en": "Greed"},
		"desc": {"ru": "+20% денариев", "en": "+20% denarii"},
	},
	{
		"id": "growth", "kind": "stat", "max": 3, "accent": "a3e635",
		"title": {"ru": "Рост", "en": "Growth"},
		"desc": {"ru": "+15% опыта славы", "en": "+15% glory XP"},
	},
	{
		"id": "trickster", "kind": "stat", "max": 3, "accent": "f472b6",
		"title": {"ru": "Сикарий", "en": "Sicarius"},
		"desc": {"ru": "Множитель удара в спину +0.2x", "en": "Backstab multiplier +0.2x"},
	},
	{
		"id": "bulwark", "kind": "stat", "max": 2, "accent": "94a3b8",
		"title": {"ru": "Скутум", "en": "Scutum"},
		"desc": {"ru": "Блок поглощает ещё 10% урона", "en": "Block absorbs 10% more damage"},
	},
	{
		"id": "berserk_plus", "kind": "stat", "max": 3, "accent": "fb923c",
		"title": {"ru": "Бешенство", "en": "Rampage"},
		"desc": {"ru": "Берсерк длится на 2 с дольше", "en": "Berserk lasts 2s longer"},
	},
	{
		"id": "phoenix", "kind": "special", "max": 1, "accent": "f8fafc",
		"title": {"ru": "Феникс", "en": "Phoenix"},
		"desc": {"ru": "Одно воскрешение за забег на 40% HP", "en": "One revive per run at 40% HP"},
	},
	{
		"id": "weapon_hasta", "kind": "weapon", "weapon": "hasta", "max": 1, "accent": "c9b28c",
		"title": {"ru": "Копьё-хаста", "en": "Hasta Spear"},
		"desc": {"ru": "Длинное копьё: дальность 4,1 м, пробивающий рывок", "en": "Long spear: 4.1m reach, piercing dash"},
	},
	{
		"id": "weapon_twin", "kind": "weapon", "weapon": "twin_blades", "max": 1, "accent": "e2c9ff",
		"title": {"ru": "Парные сики", "en": "Twin Sicae"},
		"desc": {"ru": "Самые быстрые удары и 24% крита", "en": "Fastest strikes and 24% crit"},
	},
	{
		"id": "weapon_hammer", "kind": "weapon", "weapon": "war_hammer", "max": 1, "accent": "9aa3ad",
		"title": {"ru": "Маллеус", "en": "Malleus"},
		"desc": {"ru": "34 урона и толчок до самой стены", "en": "34 damage and a shove into the wall"},
	},
	{
		"id": "weapon_falx", "kind": "weapon", "weapon": "great_falx", "max": 1, "accent": "d8b06a",
		"title": {"ru": "Дакийская фалькс", "en": "Dacian Falx"},
		"desc": {"ru": "Дуга 220° и сильное кровотечение", "en": "A 220° arc and heavy bleeding"},
	},
	{
		"id": "weapon_falcata", "kind": "weapon", "weapon": "falcata", "max": 1, "accent": "e8b04a",
		"title": {"ru": "Фальката", "en": "Falcata"},
		"desc": {"ru": "Агрессивный низкий хват: крюк рвёт щиты и подтягивает врагов", "en": "An aggressive low grip: the hook pierces shields and drags foes in"},
	},
	{
		"id": "weapon_trident", "kind": "weapon", "weapon": "trident", "max": 1, "accent": "cfe0ff",
		"title": {"ru": "Трезубец", "en": "Trident"},
		"desc": {"ru": "Двуручный хват, три зубца и сеть, что приковывает на 2 с", "en": "Two-handed, three prongs and a net that pins for 2s"},
	},
	{
		"id": "weapon_labrys", "kind": "weapon", "weapon": "labrys", "max": 1, "accent": "d96a4a",
		"title": {"ru": "Лабрис", "en": "Labrys"},
		"desc": {"ru": "Двуручный топор: широкий разворот и вихрь палача на 360°", "en": "A two-handed axe: wide sweeps and a 360° hangman's whirl"},
	},
	{
		"id": "weapon_mace", "kind": "weapon", "weapon": "mace", "max": 1, "accent": "b7a05a",
		"title": {"ru": "Булава", "en": "Mace"},
		"desc": {"ru": "Тяжёлый хват у пятки: удар о песок оглушает всех в 3 м", "en": "A heavy end-grip: the sand-slam stuns everyone within 3m"},
	},
	{
		"id": "weapon_cestus", "kind": "weapon", "weapon": "cestus", "max": 1, "accent": "ffd2b0",
		"title": {"ru": "Цестус", "en": "Cestus"},
		"desc": {"ru": "Кулачный бой: самый быстрый темп и апперкот, что подбрасывает", "en": "Fist fighting: the fastest tempo and an uppercut that launches"},
	},
	{
		"id": "ability_whirlwind", "kind": "ability", "ability": "whirlwind", "max": 3, "accent": "f0b64b",
		"title": {"ru": "Вихрь клинков", "en": "Whirlwind"},
		"desc": {"ru": "Способность [E]: круговой шквал", "en": "Ability [E]: a circular storm"},
	},
	{
		"id": "ability_war_cry", "kind": "ability", "ability": "war_cry", "max": 3, "accent": "ef4444",
		"title": {"ru": "Боевой клич", "en": "War Cry"},
		"desc": {"ru": "Способность [E]: +30% урона на 6 с", "en": "Ability [E]: +30% damage for 6s"},
	},
	{
		"id": "ability_slam", "kind": "ability", "ability": "seismic_slam", "max": 3, "accent": "fb923c",
		"title": {"ru": "Сейсмический удар", "en": "Seismic Slam"},
		"desc": {"ru": "Способность [E]: прыжок и удар о землю", "en": "Ability [E]: leap and ground slam"},
	},
	{
		"id": "ability_pilum", "kind": "ability", "ability": "pilum_volley", "max": 3, "accent": "c9b28c",
		"title": {"ru": "Залп пилумов", "en": "Pilum Volley"},
		"desc": {"ru": "Способность [E]: три пробивающих копья", "en": "Ability [E]: three piercing javelins"},
	},
	{
		"id": "ability_testudo", "kind": "ability", "ability": "testudo", "max": 3, "accent": "60a5fa",
		"title": {"ru": "Строй «Черепаха»", "en": "Testudo"},
		"desc": {"ru": "Способность [E]: −60% урона на 3,5 с", "en": "Ability [E]: −60% damage for 3.5s"},
	},
	{
		"id": "ability_blood", "kind": "ability", "ability": "bloodthirst", "max": 3, "accent": "e0553f",
		"title": {"ru": "Жажда гладиатора", "en": "Gladiator's Thirst"},
		"desc": {"ru": "Способность [E]: лечение и вампиризм", "en": "Ability [E]: heal and lifesteal"},
	},
	{
		"id": "ability_sand", "kind": "ability", "ability": "sand_blast", "max": 3, "accent": "d6c08a",
		"title": {"ru": "Горсть песка", "en": "Fistful of Sand"},
		"desc": {"ru": "Способность [E]: конус оглушения", "en": "Ability [E]: stunning cone"},
	},
	{
		"id": "ability_fire", "kind": "ability", "ability": "greek_fire", "max": 3, "accent": "ff6b1a",
		"title": {"ru": "Греческий огонь", "en": "Greek Fire"},
		"desc": {"ru": "Способность [E]: взрыв и поджог", "en": "Ability [E]: blast and burn"},
	},
	{
		"id": "ability_rally", "kind": "ability", "ability": "rally_conscripts", "max": 3, "accent": "c084fc",
		"title": {"ru": "Клич ланисты", "en": "Lanista's Rally"},
		"desc": {"ru": "Способность [E]: призыв двух союзников", "en": "Ability [E]: summon two allies"},
	},
]


static func get_boon(id: String) -> Dictionary:
	for b in LIST:
		if str(b["id"]) == id:
			return b
	return {}


static func eligible(counts: Dictionary, weapon_id: String, abilities: Array) -> Array:
	var out: Array = []
	for b in LIST:
		var id = str(b["id"])
		var stacks = int(counts.get(id, 0))
		if stacks >= int(b["max"]):
			continue
		if str(b["kind"]) == "weapon" and str(b["weapon"]) == weapon_id:
			continue
		out.append(b)
	return out


static func roll(counts: Dictionary, weapon_id: String, abilities: Array, amount: int = 3) -> Array:
	var pool = eligible(counts, weapon_id, abilities)
	var picked: Array = []
	var i = 0
	while i < amount and pool.size() > 0:
		var idx = randi() % pool.size()
		picked.append(pool[idx])
		pool.remove_at(idx)
		i += 1
	return picked
