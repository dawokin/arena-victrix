extends RefCounted
## Wave pacing: titles, difficulty scaling, elite affixes and enemy composition.

const Enemies = preload("res://scripts/data/Enemies.gd")

const TITLES := [
	{"ru": "Первая кровь", "en": "First Blood"},
	{"ru": "Песок пробуждается", "en": "The Sand Awakens"},
	{"ru": "Рог ланисты", "en": "Horn of the Lanista"},
	{"ru": "Быстрые клинки", "en": "Swift Blades"},
	{"ru": "Железная дисциплина", "en": "Iron Discipline"},
	{"ru": "Толпа ревёт", "en": "The Crowd Roars"},
	{"ru": "Кровавые игрища", "en": "Brutal Games"},
	{"ru": "Эгида Рима", "en": "Aegis of Rome"},
	{"ru": "Кровь на мраморе", "en": "Blood on the Marble"},
	{"ru": "Безумный легион", "en": "Frenzied Legion"},
	{"ru": "Титан ямы", "en": "Titan of the Pit"},
	{"ru": "Неудержимый прилив", "en": "Unstoppable Tide"},
	{"ru": "Горящие пески", "en": "Burning Sands"},
	{"ru": "Гнев императора", "en": "Emperor's Wrath"},
	{"ru": "Последний легион", "en": "The Last Legion"},
	{"ru": "Вечная мясорубка", "en": "Eternal Gauntlet"},
]

const ROMAN := ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII",
	"XIII", "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX"]


static func roman(value: int) -> String:
	if value >= 1 and value <= ROMAN.size():
		return ROMAN[value - 1]
	return str(value)


static func title(wave: int) -> String:
	var idx = (wave - 1) % TITLES.size()
	return Loc.l(TITLES[idx])


static func is_boss(wave: int) -> bool:
	return wave > 0 and wave % 5 == 0


static func hp_scale(wave: int) -> float:
	return 1.0 + 0.11 * float(maxi(0, wave - 1))


static func damage_scale(wave: int) -> float:
	return 1.0 + 0.065 * float(maxi(0, wave - 1))


static func elite_chance(wave: int, loc: Dictionary) -> float:
	var bonus = float(loc.get("elite_bonus", 0.0))
	return clampf(0.10 + 0.045 * float(wave - 6) + bonus, 0.0, 0.6)


static func affixes(wave: int) -> Array:
	var pool: Array = []
	if wave < 6:
		return pool
	var all: Array = []
	for t in Enemies.TRAITS:
		all.append(str(t["id"]))
	var count = 1
	if wave >= 11:
		count = 2
	if wave >= 16:
		count = 3
	var pool_copy = all.duplicate()
	var out: Array = []
	var i = 0
	while i < count and pool_copy.size() > 0:
		var pick = randi() % pool_copy.size()
		out.append(pool_copy[pick])
		pool_copy.remove_at(pick)
		i += 1
	pool = out
	return pool


## Round 23: a horde, not a queue. Every wave fields one more pair of bodies
## than the old `3 + wave`, and the cap rose from 15 to 20, so the sand is
## crowded by wave 6 and stays that way.
static func total_enemies(wave: int) -> int:
	if wave <= 1:
		return 5
	return mini(4 + wave, 20)


## Round 20: a squad has roles, not just a head count.
##   fodder   — light retiarii/pit fighters, the food for executions and shield
##              charge scatter;
##   heavies  — armoured murmillones that shrug off steel but crack to a green
##              parry or a shoulder into a brazier;
##   throwers — sagittarii whose glowing spears can be parried back at double
##              damage.
## Locations still bias the line-up, but never more than one slot in four.
static func composition(wave: int, loc: Dictionary) -> Array:
	var total = total_enemies(wave)
	var bias: Array = []
	if loc.has("bias"):
		bias = loc["bias"]
	var counts = {}
	if is_boss(wave):
		counts["champion"] = 1
		total = maxi(2, total - 5)
	var fodder_pool: Array = ["pit_fighter"]
	if wave >= 2:
		fodder_pool.append("skirmisher")
	var heavy := 0
	if wave >= 2:
		heavy = maxi(1, int(round(float(total) * 0.2)))
	var throwers := 0
	if wave >= 4:
		throwers = maxi(1, int(round(float(total) * 0.15)))
	var fodder: int = maxi(1, int(ceil(float(total) * 0.5)))
	if fodder + heavy + throwers > total:
		fodder = maxi(1, total - heavy - throwers)
	if heavy > 0:
		counts["murmillo"] = int(counts.get("murmillo", 0)) + heavy
	if throwers > 0:
		counts["sagittarius"] = int(counts.get("sagittarius", 0)) + throwers
	var i = 0
	while i < fodder:
		var t = str(fodder_pool[i % fodder_pool.size()])
		counts[t] = int(counts.get(t, 0)) + 1
		i += 1
	var rest: int = maxi(0, total - fodder - heavy - throwers)
	i = 0
	while i < rest:
		var t = str(fodder_pool[i % fodder_pool.size()])
		if wave >= 5 and i % 2 == 0:
			t = "retiarius"
		if bias.size() > 0 and i % 4 == 3:
			t = str(bias[i % bias.size()])
		counts[t] = int(counts.get(t, 0)) + 1
		i += 1
	var out: Array = []
	for key in counts.keys():
		out.append({"type": str(key), "count": int(counts[key])})
	return out


static func summary(wave: int, loc: Dictionary) -> Dictionary:
	return {
		"wave": wave,
		"title": title(wave),
		"boss": is_boss(wave),
		"enemies": total_enemies(wave),
		"hp_scale": hp_scale(wave),
		"damage_scale": damage_scale(wave),
		"elite": elite_chance(wave, loc),
		"affixes": affixes(wave),
	}
