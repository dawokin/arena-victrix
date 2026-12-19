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
			"ru": "Идеальное парирование перестаёт быть защитой: от щита идёт волна, песок встаёт дыбом, и всё живое в радиусе 3,4 м замирает на 1,2 с, получая 20 урона. Ур. II — волна шире (4,2 м) и злее (34 урона).",
			"en": "A perfect parry stops being a defence: the shield throws a wave, the sand stands up, and everything within 3.4m freezes for 1.2s and takes 20 damage. Rank II — wider (4.2m) and angrier (34 damage).",
		},
		"flavor": {
			"ru": "Парирование — это не «нет». Это «теперь моя очередь».",
			"en": "A parry is not a no. It is a now-it-is-my-turn.",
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
			"ru": "Отбитый щитом снаряд возвращается к хозяину вдвое злее: летит на 50% быстрее и поджигает — 9 урона в секунду, 3 с. Всё, что метнули в тебя, горит вместе с метнувшим.",
			"en": "A missile turned aside by the shield comes back at its owner twice as mean: 50% faster and on fire — 9 damage per second for 3s. Whatever was thrown at you burns with the one who threw it.",
		},
		"flavor": {
			"ru": "Щит ловит солнце и отдаёт его обратно.",
			"en": "The shield catches the sun and hands it back.",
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
			"ru": "Удар в спину обрывает счёт: рывок (Shift) готов снова, и 15 ярости возвращаются в руку. Один шаг из-за спины — и ты уже в другом конце круга.",
			"en": "A blow to the back stops the tally: the dash (Shift) is ready again and 15 fury returns to your hand. One step from behind a man and you are across the ring.",
		},
		"flavor": {
			"ru": "Песок не выдаёт шагов. Он их помнит.",
			"en": "The sand never gives a step away. It remembers them all.",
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
			"ru": "Третий удар серии ЛКМ не просто режет — он вскрывает: 5 урона в секунду целых 5 с. Каждый ранг углубляет рану (+2 урона в секунду).",
			"en": "The third blow of the LMB chain does not cut, it opens: 5 damage per second for 5s. Every rank deepens the wound (+2 damage per second).",
		},
		"flavor": {
			"ru": "Кровь идёт за клинком, как тень за идущим.",
			"en": "Blood follows the blade like a shadow follows a walker.",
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
			"ru": "Казнь не остужает ярость, а подливает масла: активный Берсерк продлевается на 1,5 с, а тело возвращает 15% здоровья. Чужая смерть — твой вдох.",
			"en": "An execution does not cool the fury, it feeds it: an active Berserk is extended by 1.5s and the body gives back 15% of its health. Another man's death is your breath.",
		},
		"flavor": {
			"ru": "Ярость кончается только с телом — и то не сразу.",
			"en": "Rage ends only with the body — and even then, not at once.",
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
			"ru": "В Берсерке щит не ломается даже под тяжёлым ударом, а каждый заблокированный удар возвращает 25% урона тому, кто бил (+15% за ранг). Считай удары — платить будет он.",
			"en": "In Berserk the shield does not break, not even under a heavy blow, and every blocked hit returns 25% of its damage to the man who swung (+15% per rank). Count the blows — he pays for them.",
		},
		"flavor": {
			"ru": "Холодный гнев бьёт точнее горячего.",
			"en": "Cold wrath strikes straighter than hot.",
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
			"ru": "Враг, погибший в жаровне, уносит соседей с собой: искры бьют на 3 м — 26 урона и поджог (9 урона в секунду, 3 с). Огонь арены работает на того, кто его понял.",
			"en": "A foe who dies in a brazier takes his neighbours with him: sparks burst over 3m for 26 damage and set them alight (9 damage per second for 3s). The arena's fire works for whoever understands it.",
		},
		"flavor": {
			"ru": "Огонь не различает своих. Поэтому своих и не подставляй.",
			"en": "Fire does not tell friend from foe. So do not put a friend in front of it.",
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
			"ru": "Когда трибуны ревут громче 70%, криты и казни роняют на песок подарок: с шансом 25% — монета денариев (25) или фляга лечения (20% HP). Толпа платит за зрелище, а не за осторожность.",
			"en": "When the stands roar louder than 70%, crits and executions drop a gift on the sand: a 25% chance of a denarius coin (25) or a healing flask (20% HP). The crowd pays for a spectacle, not for caution.",
		},
		"flavor": {
			"ru": "Толпа любит тех, кто падает красиво. И платит тем, кто встаёт.",
			"en": "The crowd loves those who fall beautifully. It pays those who get up.",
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
			"ru": "Контракт толпы, доведённый до конца, платит вдвое (×2): и денарии, и лавры удваиваются. Ланиста помнит тех, кто не оставляет долгов.",
			"en": "A crowd contract carried to the end pays twice over (×2): both its denarii and its laurels are doubled. A lanista remembers the men who leave no debts.",
		},
		"flavor": {
			"ru": "Ставка сделана до боя. Остальное — формальности.",
			"en": "The bet is placed before the fight. The rest is paperwork.",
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
			"ru": "Один раз за забег смерть не берёт тебя: волна песка бьёт на 5,5 м, возвращается 40% здоровья, и Берсерк вспыхивает на 5 с. Марс не отдаёт своего чемпиона первому же удару.",
			"en": "Once per run death does not take you: a wave of sand bursts over 5.5m, 40% of your health comes back and Berserk flares for 5s. Mars does not hand his champion over to the first good blow.",
		},
		"flavor": {
			"ru": "Смерть — это просто ещё одна волна песка.",
			"en": "Death is just another wave of sand.",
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
