extends RefCounted
## In-run level-up boons. Three are offered each level; the player picks one.

## Round 51 — ПУЛ НАГРАД ПЕРЕПИСАН.
##
## Что ушло: карточки вида «+12% урона», «+6% скорости», «+20% денариев». Они
## не меняли, КАК игрок дерётся, — только длину полосок, и потому драфт читался
## как бухгалтерия. Осталось три вида наград, каждая меняет бой:
##
##   weapon   — другое оружие: другой хват, другая дальность, другой Q;
##   ability  — способность в свободный слот (E, затем F). Если оба слота
##              заняты, эти карточки в пул НЕ попадают (см. `eligible`);
##   modifier — улучшение уже выбранной способности: шире радиус, лишний
##              снаряд, огонь, короче откат;
##   special  — механика, которая работает сама: ударная волна от парирования,
##              кровь с удара в спину, рикошет.
const LIST := [
	# ---- механики: меняют правила боя, а не цифры ----------------------
	{
		"id": "parry_wave", "kind": "special", "max": 1, "accent": "7dd3fc",
		"title": {"ru": "Ударная волна", "en": "Shockwave Parry"},
		"desc": {
			"ru": "Идеальное парирование бьёт волной: всех врагов в 2,6 м отбрасывает и ранит.",
			"en": "A perfect parry detonates a wave: every foe within 2.6 m is thrown back and hurt.",
		},
	},
	{
		"id": "backstab_bleed", "kind": "special", "max": 1, "accent": "f472b6",
		"title": {"ru": "Кровавый след", "en": "Blood Trail"},
		"desc": {
			"ru": "Удар в спину оставляет кровотечение: 6 урона в секунду ещё 4 с.",
			"en": "A backstab opens a bleed: 6 damage a second for another 4 s.",
		},
	},
	{
		"id": "ricochet", "kind": "special", "max": 1, "accent": "fde047",
		"title": {"ru": "Рикошет", "en": "Ricochet"},
		"desc": {
			"ru": "Пилум не гаснет на первой цели: он отскакивает в следующего врага рядом.",
			"en": "A pilum does not die on the first body: it caroms into the next foe nearby.",
		},
	},
	{
		"id": "brazier_burst", "kind": "special", "max": 1, "accent": "ff7a24",
		"title": {"ru": "Взрыв жаровни", "en": "Brazier Burst"},
		"desc": {
			"ru": "Враг, влетевший в жаровню от толчка, взрывается и поджигает соседей.",
			"en": "A foe shoved into a brazier bursts and sets its neighbours alight.",
		},
	},
	{
		"id": "berserk_plus", "kind": "special", "max": 3, "accent": "fb923c",
		"title": {"ru": "Бешенство", "en": "Rampage"},
		"desc": {"ru": "Берсерк длится на 2 с дольше", "en": "Berserk lasts 2 s longer"},
	},
	{
		"id": "phoenix", "kind": "special", "max": 1, "accent": "f8fafc",
		"title": {"ru": "Феникс", "en": "Phoenix"},
		"desc": {"ru": "Одно воскрешение за забег на 40% HP", "en": "One revive per run at 40% HP"},
	},
	# ---- модификаторы способностей: только для выбранных слотов --------
	{
		"id": "mod_whirl_radius", "kind": "modifier", "ability": "whirlwind", "max": 2, "accent": "f0b64b",
		"title": {"ru": "Широкий вихрь", "en": "Wide Whirl"},
		"desc": {"ru": "Вихрь клинков: радиус шире на 35%", "en": "Whirlwind: 35% wider radius"},
		"mechanics": {"radius_mult": 0.35},
	},
	{
		"id": "mod_whirl_fire", "kind": "modifier", "ability": "whirlwind", "max": 1, "accent": "ff6b1a",
		"title": {"ru": "Огненный вихрь", "en": "Fire Whirl"},
		"desc": {"ru": "Вихрь клинков поджигает всех, кого задел", "en": "Whirlwind sets everyone it touches alight"},
		"mechanics": {"burn": {"dps": 7.0, "sec": 3.0}},
	},
	{
		"id": "mod_pilum_count", "kind": "modifier", "ability": "pilum_volley", "max": 2, "accent": "c9b28c",
		"title": {"ru": "Второй пилум", "en": "Second Pilum"},
		"desc": {"ru": "Залп пилумов: ещё одно копьё в веере", "en": "Pilum volley: one more javelin in the fan"},
		"mechanics": {"count_bonus": 1},
	},
	{
		"id": "mod_pilum_burn", "kind": "modifier", "ability": "pilum_volley", "max": 1, "accent": "ff6b1a",
		"title": {"ru": "Пилум с огнём", "en": "Fire Pilum"},
		"desc": {"ru": "Залп пилумов: копья рикошетят и поджигают", "en": "Pilum volley: javelins ricochet and set alight"},
		"mechanics": {"ricochet": 1, "burn": {"dps": 5.0, "sec": 2.5}},
	},
	{
		"id": "mod_slam_wave", "kind": "modifier", "ability": "seismic_slam", "max": 1, "accent": "fb923c",
		"title": {"ru": "Ударная волна прыжка", "en": "Slam Shockwave"},
		"desc": {"ru": "Сейсмический удар: радиус шире на 40% и сильно отбрасывает", "en": "Seismic slam: 40% wider and throws hard"},
		"mechanics": {"radius_mult": 0.40, "knock_mult": 0.6},
	},
	{
		"id": "mod_fire_burn", "kind": "modifier", "ability": "greek_fire", "max": 2, "accent": "ff6b1a",
		"title": {"ru": "Долгий греческий огонь", "en": "Long Greek Fire"},
		"desc": {"ru": "Греческий огонь: горит дольше и жжёт сильнее", "en": "Greek fire: burns longer and hotter"},
		"mechanics": {"burn_mult": 0.5},
	},
	{
		"id": "mod_sand_reach", "kind": "modifier", "ability": "sand_blast", "max": 1, "accent": "d6c08a",
		"title": {"ru": "Широкая горсть", "en": "Wide Fistful"},
		"desc": {"ru": "Горсть песка: конус шире на 30%, оглушение дольше", "en": "Fistful of sand: 30% wider cone, longer stun"},
		"mechanics": {"radius_mult": 0.30, "stun_bonus": 0.4},
	},
	{
		"id": "mod_testudo_thorns", "kind": "modifier", "ability": "testudo", "max": 1, "accent": "60a5fa",
		"title": {"ru": "Строй-ёж", "en": "Hedgehog Testudo"},
		"desc": {"ru": "Строй «Черепаха»: длится дольше и вдвое снижает получаемый урон", "en": "Testudo: lasts longer and halves incoming damage"},
		"mechanics": {"radius_mult": 0.20, "guard_bonus": 0.15},
	},
	# ---- оружие: другой стиль боя --------------------------------------
	{
		"id": "weapon_hasta", "kind": "weapon", "weapon": "hasta", "max": 1, "accent": "c9b28c",
		"title": {"ru": "Копьё-хаста", "en": "Hasta Spear"},
		"desc": {"ru": "Длинное копьё: дальность 4,1 м, пробивающий рывок", "en": "Long spear: 4.1 m reach, piercing dash"},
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
		"desc": {"ru": "Двуручный хват, три зубца и сеть, что приковывает на 2 с", "en": "Two-handed, three prongs and a net that pins for 2 s"},
	},
	{
		"id": "weapon_labrys", "kind": "weapon", "weapon": "labrys", "max": 1, "accent": "d96a4a",
		"title": {"ru": "Лабрис", "en": "Labrys"},
		"desc": {"ru": "Двуручный топор: широкий разворот и вихрь палача на 360°", "en": "A two-handed axe: wide sweeps and a 360° hangman's whirl"},
	},
	{
		"id": "weapon_mace", "kind": "weapon", "weapon": "mace", "max": 1, "accent": "b7a05a",
		"title": {"ru": "Булава", "en": "Mace"},
		"desc": {"ru": "Тяжёлый хват у пятки: удар о песок оглушает всех в 3 м", "en": "A heavy end-grip: the sand-slam stuns everyone within 3 m"},
	},
	{
		"id": "weapon_cestus", "kind": "weapon", "weapon": "cestus", "max": 1, "accent": "ffd2b0",
		"title": {"ru": "Цестус", "en": "Cestus"},
		"desc": {"ru": "Кулачный бой: самый быстрый темп и апперкот, что подбрасывает", "en": "Fist fighting: the fastest tempo and an uppercut that launches"},
	},
	# ---- способности: только в свободный слот --------------------------
	{
		"id": "ability_whirlwind", "kind": "ability", "ability": "whirlwind", "max": 3, "accent": "f0b64b",
		"title": {"ru": "Вихрь клинков", "en": "Whirlwind"},
		"desc": {"ru": "Способность [E]: круговой шквал", "en": "Ability [E]: a circular storm"},
	},
	{
		"id": "ability_war_cry", "kind": "ability", "ability": "war_cry", "max": 3, "accent": "ef4444",
		"title": {"ru": "Боевой клич", "en": "War Cry"},
		"desc": {"ru": "Способность [E]: +30% урона на 6 с", "en": "Ability [E]: +30% damage for 6 s"},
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
		"desc": {"ru": "Способность [E]: −60% урона на 3,5 с", "en": "Ability [E]: −60% damage for 3.5 s"},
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


## Сколько слотов способностей занято: E — первый, F — второй.
const ABILITY_SLOTS := 2


## Есть ли в массиве способностей свободный слот.
static func has_free_slot(abilities: Array) -> bool:
	return abilities.size() < ABILITY_SLOTS


static func get_boon(id: String) -> Dictionary:
	for b in LIST:
		if str(b["id"]) == id:
			return b
	return {}


static func eligible(counts: Dictionary, weapon_id: String, abilities: Array) -> Array:
	var out: Array = []
	var slots_free: bool = has_free_slot(abilities)
	for b in LIST:
		var id = str(b["id"])
		var stacks = int(counts.get(id, 0))
		if stacks >= int(b["max"]):
			continue
		var kind := str(b["kind"])
		if kind == "weapon" and str(b["weapon"]) == weapon_id:
			continue
		# Round 51 — СЛОТЫ E И F НЕ МЕНЯЮТСЯ. Пока есть свободный слот, в пуле
		# лежат способности; как только оба заняты — новые способности исчезают
		# из драфта совсем (замены больше нет), а вместо них приходят
		# модификаторы уже выбранных.
		if kind == "ability":
			var owned_ability := str(b.get("ability", ""))
			if not abilities.has(owned_ability):
				# новая способность — только в свободный слот; если и E, и F
				# заняты, карточка не появляется и ничего не «заменяет»
				if not slots_free:
					continue
			# уже взятая способность может упасть снова: это ранг, а не замена
		if kind == "modifier":
			var owned := str(b.get("ability", ""))
			if owned == "" or not abilities.has(owned):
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
