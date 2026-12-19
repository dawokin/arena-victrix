extends RefCounted
## Talent registry: the barracks' second half.
##
## Upgrades raise numbers; talents change rules. Every entry here hooks a real
## combat event (a perfect parry, a backstab, the third blow of a chain, a death
## in a brazier) and the effect is resolved in the script that owns that event —
## so a talent can be read, tested and balanced on its own.
##
## Schools (`category`) are the four gladiator archetypes. A *keystone* is the
## signature talent of its school: it is drawn in a gold frame and it only opens
## once the school has been studied (`requires` talents bought in it).

const SCHOOLS := [
	{
		"id": "murmillo", "latin": "Schola Murmillonis", "accent": "d8b45a",
		"name": {"ru": "Школа Мурмиллона", "en": "School of the Murmillo"},
		"tagline": {
			"ru": "Щит, сталь и ответный удар: парирование как оружие.",
			"en": "Shield, steel and the answer: the parry as a weapon.",
		},
	},
	{
		"id": "sicarius", "latin": "Schola Sicarii", "accent": "f472b6",
		"name": {"ru": "Школа Сикария", "en": "School of the Sicarius"},
		"tagline": {
			"ru": "Спина, кровь и песок: убийство без честного круга.",
			"en": "Back, blood and sand: a kill without a fair circle.",
		},
	},
	{
		"id": "berserker", "latin": "Schola Furoris", "accent": "ef4444",
		"name": {"ru": "Школа Берсерка", "en": "School of the Berserker"},
		"tagline": {
			"ru": "Ярость, которая не кончается, пока стоит тело.",
			"en": "A rage that lasts as long as the body does.",
		},
	},
	{
		"id": "lanista", "latin": "Schola Lanistae", "accent": "c084fc",
		"name": {"ru": "Школа Ланисты", "en": "School of the Lanista"},
		"tagline": {
			"ru": "Толпа, огонь и зрелище: арена кормит того, кто её понял.",
			"en": "Crowd, fire and spectacle: the arena feeds whoever understands it.",
		},
	},
]

const LIST := [
	# ------------------------------------------------------------- murmillo
	{
		"id": "parry_shockwave", "icon": "counterattack",
		"name": {"ru": "Ответный раскат", "en": "Answering Shockwave"},
		"latin_subtitle": "Impetus repulsus",
		"category": "murmillo", "cost": 90, "cost_growth": 1.7, "max_level": 2,
		"is_keystone": true, "requires": 1, "accent": "d8b45a",
		"effect": {
			"ru": "Идеальное парирование выпускает волну: 1.2 с оглушения в радиусе 3,4 м и 20 урона. Ур. II — 4,2 м, 34 урона.",
			"en": "A perfect parry throws a shockwave: 1.2s stun in 3.4m for 20 damage. Rank II — 4.2m, 34 damage.",
		},
		"mechanics": {"stun": 1.2, "radius": 3.4, "radius_step": 0.8, "damage": 20.0, "damage_step": 14.0},
	},
	{
		"id": "reflect_fire", "icon": "throw",
		"name": {"ru": "Солнечный диск", "en": "Sun Disc"},
		"latin_subtitle": "Discus solis",
		"category": "murmillo", "cost": 120, "cost_growth": 1.0, "max_level": 1,
		"is_keystone": false, "requires": 0, "accent": "f0b64b",
		"effect": {
			"ru": "Отражённые щитом снаряды летят на 50% быстрее и поджигают цель: 9 урона в секунду, 3 с.",
			"en": "Shield-reflected missiles fly 50% faster and set the target alight: 9 damage per second for 3s.",
		},
		"mechanics": {"speed_mult": 1.5, "burn_dps": 9.0, "burn_time": 3.0},
	},
	# -------------------------------------------------------------- sicarius
	{
		"id": "backstab_dash_reset", "icon": "dash",
		"name": {"ru": "Призрак песка", "en": "Sand Ghost"},
		"latin_subtitle": "Umbra harenae",
		"category": "sicarius", "cost": 110, "cost_growth": 1.0, "max_level": 1,
		"is_keystone": true, "requires": 1, "accent": "f472b6",
		"effect": {
			"ru": "Удар в спину мгновенно сбрасывает перезарядку рывка (Shift) и возвращает 15 ярости.",
			"en": "A backstab instantly resets the dash cooldown (Shift) and returns 15 fury.",
		},
		"mechanics": {"fury": 15.0},
	},
	{
		"id": "combo_bleed", "icon": "attack",
		"name": {"ru": "Кровавый вихрь", "en": "Blood Whirl"},
		"latin_subtitle": "Vertex cruentus",
		"category": "sicarius", "cost": 100, "cost_growth": 1.6, "max_level": 3,
		"is_keystone": false, "requires": 0, "accent": "e0553f",
		"effect": {
			"ru": "Каждый 3-й удар серии ЛКМ накладывает кровотечение: 5 урона в секунду на 5 с. +2 урона/с за уровень.",
			"en": "Every 3rd blow of the LMB chain causes bleeding: 5 damage per second for 5s. +2 per rank.",
		},
		"mechanics": {"bleed_dps": 5.0, "bleed_step": 2.0, "bleed_time": 5.0},
	},
	# ------------------------------------------------------------- berserker
	{
		"id": "execute_berserk_extend", "icon": "berserk",
		"name": {"ru": "Второе дыхание", "en": "Second Wind"},
		"latin_subtitle": "Spiritus secundus",
		"category": "berserker", "cost": 130, "cost_growth": 1.0, "max_level": 1,
		"is_keystone": false, "requires": 0, "accent": "fb923c",
		"effect": {
			"ru": "Казнь продлевает активный Берсерк на 1,5 с и лечит 15% максимума HP.",
			"en": "An execution extends an active Berserk by 1.5s and heals 15% of max HP.",
		},
		"mechanics": {"extend": 1.5, "heal": 0.15},
	},
	{
		"id": "berserk_thorns", "icon": "block",
		"name": {"ru": "Холодная ярость", "en": "Cold Fury"},
		"latin_subtitle": "Ira frigida",
		"category": "berserker", "cost": 140, "cost_growth": 1.55, "max_level": 3,
		"is_keystone": true, "requires": 1, "accent": "ef4444",
		"effect": {
			"ru": "В Берсерке блок не ломается даже тяжёлым ударом, а заблокированный удар возвращает 25% урона атакующему (+15% за уровень).",
			"en": "In Berserk the guard never breaks, even to a heavy blow, and a blocked hit returns 25% of its damage (+15% per rank).",
		},
		"mechanics": {"reflect": 0.25, "reflect_step": 0.15},
	},
	# --------------------------------------------------------------- lanista
	{
		"id": "brazier_explosion", "icon": "special",
		"name": {"ru": "Пироман Колизея", "en": "Pyromancer of the Colosseum"},
		"latin_subtitle": "Ignis Colossei",
		"category": "lanista", "cost": 95, "cost_growth": 1.0, "max_level": 1,
		"is_keystone": false, "requires": 0, "accent": "ff7a2a",
		"effect": {
			"ru": "Враг, погибший в жаровне, взрывается искрами: 26 урона и поджог соседей в радиусе 3 м (9 урона/с, 3 с).",
			"en": "An enemy killed by a brazier bursts into sparks: 26 damage and ignition within 3m (9 damage/s for 3s).",
		},
		"mechanics": {"radius": 3.0, "damage": 26.0, "burn_dps": 9.0, "burn_time": 3.0},
	},
	{
		"id": "crowd_drops", "icon": "denarii",
		"name": {"ru": "Рёв трибун", "en": "Roar of the Stands"},
		"latin_subtitle": "Favor populi",
		"category": "lanista", "cost": 120, "cost_growth": 1.0, "max_level": 1,
		"is_keystone": false, "requires": 0, "accent": "fde047",
		"effect": {
			"ru": "При одобрении толпы выше 70% криты и казни с шансом 25% роняют на песок монету денариев (25 д.) или флягу лечения (20% HP).",
			"en": "Above 70% crowd approval, crits and executions have a 25% chance to drop a denarius coin (25) or a healing flask (20% HP).",
		},
		"mechanics": {"crowd_gate": 0.70, "chance": 0.25, "coin": 25, "flask": 0.20},
	},
	{
		"id": "double_contract_rewards", "icon": "laurels",
		"name": {"ru": "Ставка на кровь", "en": "Bet on Blood"},
		"latin_subtitle": "Sponsio sanguinis",
		"category": "lanista", "cost": 150, "cost_growth": 1.0, "max_level": 1,
		"is_keystone": false, "requires": 0, "accent": "a3e635",
		"effect": {
			"ru": "Выполненный Контракт толпы платит вдвое: и денарии, и лавры удваиваются.",
			"en": "A completed crowd contract pays twice over: both its denarii and its laurels are doubled.",
		},
		"mechanics": {"mult": 2.0},
	},
	{
		"id": "phoenix_revive", "icon": "revive",
		"name": {"ru": "Аватара Марса", "en": "Avatar of Mars"},
		"latin_subtitle": "Avatar Martis",
		"category": "lanista", "cost": 340, "cost_growth": 1.0, "max_level": 1,
		"is_keystone": true, "legend": true, "requires": 3, "accent": "fb923c",
		"effect": {
			"ru": "Один раз за забег смерть взрывает волну песка (5,5 м), возвращает 40% HP и включает Берсерк на 5 с.",
			"en": "Once per run, death bursts a wave of sand (5.5m), restores 40% HP and ignites Berserk for 5s.",
		},
		"mechanics": {"radius": 5.5, "damage": 40.0, "hp": 0.40, "berserk": 5.0},
	},
]

## The four schools in draw order.
static func school_ids() -> Array:
	var out: Array = []
	for s in SCHOOLS:
		out.append(str(s["id"]))
	return out


static func school_of(id: String) -> Dictionary:
	for s in SCHOOLS:
		if str(s["id"]) == id:
			return s
	return {}


static func get_talent(id: String) -> Dictionary:
	for t in LIST:
		if str(t["id"]) == id:
			return t
	return {}


static func ids() -> Array:
	var out: Array = []
	for t in LIST:
		out.append(str(t["id"]))
	return out


static func in_school(cat: String) -> Array:
	var out: Array = []
	for t in LIST:
		if str(t["category"]) == cat:
			out.append(t)
	return out


static func keystones() -> Array:
	var out: Array = []
	for t in LIST:
		if bool(t.get("is_keystone", false)):
			out.append(t)
	return out


## Price of the next level: the base cost grows with every rank bought.
static func cost(def: Dictionary, level: int) -> int:
	if def.is_empty():
		return 0
	var base = float(def.get("cost", 100))
	var growth = float(def.get("cost_growth", 1.5))
	return int(round(base * pow(growth, float(level))))


static func accent_of(def: Dictionary) -> Color:
	if def.is_empty():
		return Color.WHITE
	return Color(str(def.get("accent", "d8b45a")))


## Mechanic value with the rank folded in: `mechanics.field` grows by `field_step`
## per rank bought beyond the first.
static func value_at(def: Dictionary, field: String, level: int, default: float = 0.0) -> float:
	var m: Dictionary = def.get("mechanics", {})
	var base := float(m.get(field, default))
	var step_field := field + "_step"
	if m.has(step_field):
		base += float(m[step_field]) * float(maxi(0, level - 1))
	return base


static func max_level_of(def: Dictionary) -> int:
	return int(def.get("max_level", 1))


## Rule of the school: a keystone opens only after `requires` talents of that
## school are already owned. `owned_in_school` is passed in so the data stays
## free of the save file.
static func gate_ok(def: Dictionary, owned_in_school: int) -> bool:
	if def.is_empty():
		return false
	return owned_in_school >= int(def.get("requires", 0))
