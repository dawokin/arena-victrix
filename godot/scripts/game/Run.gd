extends RefCounted
## One arena run: player stats, modifiers from the barracks, boons and the contract.

const Upgrades = preload("res://scripts/data/Upgrades.gd")
const Locations = preload("res://scripts/data/Locations.gd")
const Arsenal = preload("res://scripts/data/Arsenal.gd")
const Boons = preload("res://scripts/data/Boons.gd")
const Contracts = preload("res://scripts/data/Contracts.gd")
const Talents = preload("res://scripts/data/TalentsData.gd")
const Difficulty = preload("res://scripts/data/Difficulty.gd")

const BASE_HP := 150.0
const BASE_SPEED := 6.4

var loc_id: String = "colosseum"
var loc: Dictionary = {}
var training: bool = false
## Round 46 — уровень сложности забега. `difficulty` — id, `diff` — строка
## таблицы `Difficulty.LIST`: темп врагов, их здоровье/урон и множитель наград.
var difficulty: String = Difficulty.DEFAULT_ID
var diff: Dictionary = {}

# weapon & abilities
var weapon_id: String = "gladius"
var abilities: Array[String] = []
var boons: Dictionary = {}
## Round 51 — модификаторы взятых способностей: id способности → слитые
## `mechanics` всех её модификаторов (радиус, лишний снаряд, огонь…).
var ability_mods: Dictionary = {}
## Round 24: drafted abilities can be taken again at the level-up draft and grow
## to rank III — the level-up is a build, not just a stack of stat cards.
const ABILITY_RANK_MAX := 3
var ability_rank: Dictionary = {}

# progression during the run
var level: int = 1
var xp: int = 0
var xp_to_next: int = 60
var denarii: int = 0
var glory: int = 0
var kills: int = 0
var backstabs: int = 0
var parries: int = 0
var throws: int = 0
var series: int = 0
var best_series: int = 0
var boss_kills: int = 0
var wave: int = 1
var elapsed: float = 0.0
var crowd: float = 0.25

# meta modifiers
var dmg_mult: float = 1.0
var hp_bonus: float = 0.0
var regen: float = 0.0
var speed_mult: float = 1.0
var cd_mult: float = 1.0
var crit_bonus: float = 0.0
var backstab_mult: float = 1.8
var ward: float = 0.0
var denarii_mult: float = 1.0
var xp_mult: float = 1.0
var rage_mult: float = 1.0
var berserk_bonus: float = 0.0
var lifesteal: float = 0.0
var block_bonus: float = 0.0
var attack_speed_mult: float = 1.0
var shove_cd_mult: float = 1.0
var ally_power: float = 1.0
var start_denarii: int = 0
var phoenix: bool = false
var phoenix_used: bool = false
var veteran_arms: bool = false

var contract: Dictionary = {}
var laurels_bonus: int = 0


func _init(location_id: String, is_training: bool = false) -> void:
	loc_id = location_id
	loc = Locations.get_loc(location_id)
	training = is_training
	# выбор приходит из сейва; обучение всегда идёт на «Бойце», чтобы шаги
	# полигона не зависели от того, что игрок поставил в меню
	difficulty = Difficulty.DEFAULT_ID if training else Difficulty.saved()
	diff = Difficulty.get_level(difficulty)
	_apply_barracks()
	if veteran_arms:
		weapon_id = "great_falx"
	denarii = start_denarii
	xp_to_next = xp_needed(1)
	contract = Contracts.roll()
	if training:
		contract = {}


func _apply_barracks() -> void:
	var might = Save.level_of("might")
	dmg_mult += 0.06 * float(might)
	backstab_mult += 0.10 * float(Save.level_of("sicarius"))
	crit_bonus += 0.02 * float(Save.level_of("fortuna"))
	rage_mult += 0.12 * float(Save.level_of("fury"))
	berserk_bonus += 0.6 * float(Save.level_of("wrath"))
	hp_bonus += 12.0 * float(Save.level_of("vitality"))
	ward += 0.025 * float(Save.level_of("ward"))
	regen += 0.25 * float(Save.level_of("recovery"))
	speed_mult += 0.03 * float(Save.level_of("swiftness"))
	cd_mult -= 0.03 * float(Save.level_of("alacrity"))
	shove_cd_mult -= 0.06 * float(Save.level_of("grip"))
	ally_power += 0.10 * float(Save.level_of("lanista"))
	denarii_mult += 0.12 * float(Save.level_of("greed"))
	xp_mult += 0.08 * float(Save.level_of("growth"))
	start_denarii += 25 * Save.level_of("purse")
	phoenix = Save.level_of("phoenix") > 0
	veteran_arms = Save.level_of("arms") > 0
	cd_mult = maxf(0.45, cd_mult)
	ward = clampf(ward, 0.0, 0.65)


func max_hp() -> float:
	var hp = BASE_HP + hp_bonus
	return hp


func move_speed() -> float:
	return BASE_SPEED * speed_mult


func weapon() -> Dictionary:
	return Arsenal.get_weapon(weapon_id)


func special() -> Dictionary:
	return Arsenal.get_special(str(weapon()["special"]))


func stats() -> Dictionary:
	return {
		"kills": kills,
		"backstabs": backstabs,
		"parries": parries,
		"throws": throws,
		"best_series": best_series,
		"wave": wave,
		"denarii": denarii,
		"glory": glory,
		"elapsed": elapsed,
		"boss_kills": boss_kills,
	}


## Round 24: the first levels come fast (the draft is the hook), then the curve
## stretches out — 48 / 78 / 108 … instead of 55 / 90 / 125.
func xp_needed(for_level: int) -> int:
	return 48 + 30 * maxi(0, for_level - 1)


## Rank of a drafted ability: 1 (base) .. 3 (mastered).
func ability_rank_of(id: String) -> int:
	return clampi(int(ability_rank.get(id, 1)), 1, ABILITY_RANK_MAX)


## Damage / area / cooldown scaling for a rank, used by the ability itself.
func ability_rank_mult(id: String) -> float:
	return 1.0 + 0.30 * float(ability_rank_of(id) - 1)


func ability_rank_area(id: String) -> float:
	return 1.0 + 0.12 * float(ability_rank_of(id) - 1)


func ability_rank_cd(id: String) -> float:
	return maxf(0.72, 1.0 - 0.09 * float(ability_rank_of(id) - 1))


func add_xp(amount: int) -> bool:
	# Round 46: опыт — такая же награда, поэтому растёт с тем же множителем
	var gain = int(round(float(amount) * xp_mult * reward_mult()))
	xp += gain
	glory += gain
	var leveled = false
	while xp >= xp_to_next:
		xp -= xp_to_next
		level += 1
		xp_to_next = xp_needed(level)
		leveled = true
	return leveled


## Множитель наград выбранной сложности (×0.75 / ×1.0 / ×1.35 / ×1.75).
## Один множитель на весь забег: и денарии за убийства/волны, и лавры, и
## контракт идут через него, поэтому экран итога не расходится с кошельком.
func reward_mult() -> float:
	return float(diff.get("reward", 1.0))


func add_denarii(amount: int) -> void:
	var mult = denarii_mult * float(loc.get("denarii_mult", 1.0)) * reward_mult()
	denarii += int(round(float(amount) * mult))


func on_kill(denarii_reward: int, xp_reward: int, is_boss: bool) -> bool:
	kills += 1
	series += 1
	best_series = maxi(best_series, series)
	if is_boss:
		boss_kills += 1
	add_denarii(denarii_reward)
	crowd = clampf(crowd + 0.05, 0.0, 1.0)
	return add_xp(xp_reward)


func on_player_hit() -> void:
	series = 0
	crowd = clampf(crowd - 0.06, 0.0, 1.0)


func apply_boon(id: String) -> void:
	var def = Boons.get_boon(id)
	if def.is_empty():
		return
	var stacks = int(boons.get(id, 0))
	if stacks >= int(def["max"]):
		return
	# Round 51: модификатор имеет смысл только для уже взятой способности,
	# иначе карточка не должна ни применяться, ни считаться стаком.
	if str(def.get("kind", "")) == "modifier":
		var needs := str(def.get("ability", ""))
		if needs == "" or not abilities.has(needs):
			return
	boons[id] = stacks + 1
	match id:
		"berserk_plus":
			berserk_bonus += 2.0
		"phoenix":
			phoenix = true
		"parry_wave", "backstab_bleed", "ricochet", "brazier_burst":
			# Round 51: механики читаются через `has_boon()`; строка держит
			# их в явном списке, чтобы опечатка в id не прошла молча
			pass
		_:
			# Round 35: любая карта оружия просто подменяет id — десять
			# стволов арсенала больше не требуют правки этого match.
			if str(def.get("kind", "")) == "weapon":
				var wid := str(def.get("weapon", ""))
				if wid != "" and wid != weapon_id:
					weapon_id = wid
				return
			if str(def.get("kind", "")) == "modifier":
				var mod_for := str(def.get("ability", ""))
				if mod_for == "" or not abilities.has(mod_for):
					return
				_merge_ability_mod(mod_for, def.get("mechanics", {}))
				return
			if str(def.get("kind", "")) == "ability":
				var aid = str(def.get("ability", ""))
				if aid == "":
					return
				if abilities.has(aid):
					# the same card again = a rank: more damage, wider area, faster
					ability_rank[aid] = mini(int(ability_rank.get(aid, 1)) + 1, ABILITY_RANK_MAX)
				elif abilities.size() < 2:
					# Round 51 — СЛОТЫ НЕ МЕНЯЮТСЯ. Раньше третья способность выкидывала
					# первую (`abilities.remove_at(0)`); теперь E и F постоянны, а карточка
					# новой способности не попадает в пул, пока оба слота заняты
					# (`Boons.eligible`).
					abilities.append(aid)
					ability_rank[aid] = 1
## Механика из пула куплена (ударная волна, рикошет, кровь с удара в спину).
func has_boon(id: String) -> bool:
	return int(boons.get(id, 0)) > 0


## Слияние модификатора способности: числа складываются, вложенные словари
## сливаются, флаги перезаписываются.
func _merge_ability_mod(ability_id: String, mech: Dictionary) -> void:
	var cur: Dictionary = ability_mods.get(ability_id, {})
	for k in mech:
		var v = mech[k]
		if v is Dictionary:
			cur[k] = (cur.get(k, {}) as Dictionary).merged(v as Dictionary, true)
		elif typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
			cur[k] = float(cur.get(k, 0.0)) + float(v)
		else:
			cur[k] = v
	ability_mods[ability_id] = cur


## Множитель радиуса способности от модификаторов (1.0 — без них).
func ability_mod_radius(ability_id: String) -> float:
	var cur: Dictionary = ability_mods.get(ability_id, {})
	return 1.0 + float(cur.get("radius_mult", 0.0))


## Добавка к количеству снарядов (0 — без модификаторов).
func ability_mod_count(ability_id: String) -> int:
	var cur: Dictionary = ability_mods.get(ability_id, {})
	return int(cur.get("count_bonus", 0))


## Числовое значение модификатора (0.0 если нет).
func ability_mod_value(ability_id: String, key: String) -> float:
	var cur: Dictionary = ability_mods.get(ability_id, {})
	return float(cur.get(key, 0.0))


## Вложенная механика способности по ключу (`{}` если нет).
func ability_mod(ability_id: String, key: String) -> Dictionary:
	var cur: Dictionary = ability_mods.get(ability_id, {})
	var v = cur.get(key, {})
	return v as Dictionary if v is Dictionary else {}


func contract_progress() -> int:
	return Contracts.progress(contract, stats())


func contract_done() -> bool:
	return Contracts.is_done(contract, stats())


## «Ставка на кровь»: a finished crowd contract pays twice over. The multiplier
## is the only talent value the run itself needs, so it lives here.
func contract_multiplier() -> float:
	if not Save.has_talent("double_contract_rewards"):
		return 1.0
	var def: Dictionary = Talents.get_talent("double_contract_rewards")
	return Talents.value_at(def, "mult", Save.get_talent_level(str(def["id"])), 2.0)


func add_laurels_bonus(amount: int) -> void:
	laurels_bonus += maxi(0, amount)


func laurels_preview() -> int:
	var base = float(kills) * 1.0 + float(maxi(0, wave - 1)) * 9.0 + float(laurels_bonus)
	base *= float(loc.get("laurel_mult", 1.0))
	base *= 1.0 + crowd * 0.5
	base *= reward_mult()
	if training:
		base = 0.0
	return int(round(base))


func build_result(conquered: bool) -> Dictionary:
	var laurels = laurels_preview()
	var contract_ok = contract_done()
	var was_record = kills > Save.best_kills
	if contract_ok and not training:
		var mult := contract_multiplier()
		# Round 46: награда контракта — тоже награда забега, значит и множитель
		# сложности на неё распространяется
		laurels += int(round(float(contract.get("laurels", 0)) * mult * reward_mult()))
		if mult > 1.0:
			# the contract's own purse doubles with it, paid into the run's score
			add_denarii(int(round(float(contract.get("denarii", 0)) * mult)))
	Save.add_laurels(laurels)
	Save.record_run(loc_id, wave, kills, boss_kills, best_series, conquered)
	return {
		"loc_id": loc_id,
		"loc_name": Loc.l(loc["name"]),
		"wave": wave,
		"kills": kills,
		"backstabs": backstabs,
		"parries": parries,
		"best_series": best_series,
		"elapsed": elapsed,
		"denarii": denarii,
		"glory": glory,
		"laurels": laurels,
		"boss_kills": boss_kills,
		"contract_done": contract_ok,
		"contract_name": Loc.l(contract.get("name", {})),
		"conquered": conquered,
		"training": training,
		"difficulty": difficulty,
		"difficulty_name": Loc.l(diff.get("name", {})),
		"reward_mult": reward_mult(),
		"new_record": was_record,
	}
