extends Node
## Persistent meta progression: laurels, barracks power-ups, records and settings.
## Stored as a human-readable ConfigFile in `user://save_data.cfg`, so it survives
## restarts on Linux/Windows/Steam and can be inspected or hand-edited by players.
## Old JSON saves (`user://arena_victrix_save.json`) are migrated once, then kept
## as a backup.

const SAVE_PATH := "user://save_data.cfg"
const LEGACY_PATH := "user://arena_victrix_save.json"
const SAVE_VERSION := 3

## Keys copied verbatim into the [progress] section.
const PROGRESS_KEYS := ["laurels", "total_laurels", "runs", "best_wave",
	"best_kills", "bosses", "best_series"]
const Upgrades = preload("res://scripts/data/Upgrades.gd")
const Talents = preload("res://scripts/data/TalentsData.gd")

var laurels: int = 0
var total_laurels: int = 0
var levels: Dictionary = {}
## Talent id -> rank bought. Talents are the half of the barracks that changes
## rules instead of numbers, so they live in their own file section.
var talents: Dictionary = {}
var runs: int = 0
var best_wave: int = 0
var best_kills: int = 0
var bosses: int = 0
var best_series: int = 0
var locations: Dictionary = {}
var settings: Dictionary = {}
var loaded: bool = false


func _ready() -> void:
	reset_defaults()


func reset_defaults() -> void:
	laurels = 0
	total_laurels = 0
	runs = 0
	best_wave = 0
	best_kills = 0
	bosses = 0
	best_series = 0
	levels = {}
	for def in Upgrades.LIST:
		levels[def["id"]] = 0
	talents = {}
	for def in Talents.LIST:
		talents[def["id"]] = 0
	locations = {}
	settings = {
		"volume": 80,
		"music_volume": 70,
		"shake": false,
		"damage_numbers": true,
		"shadows": true,
		"post_fx": true,
		"blood": true,
		# Round 37: чернильный контур — эксперимент, поэтому по умолчанию ВЫКЛ.
		# Тумблер живёт в настройках главного меню и паузы и пишется сюда же.
		"ink_style_enabled": false,
		# Round 46: выбранная сложность забега (scripts/data/Difficulty.gd).
		# Ключ живёт в настройках, поэтому переживает перезапуск и читается
		# меню, забегом и HUD без отдельного поля прогресса.
		"difficulty": "fighter",
		"lang": "ru",
	}


func load_game() -> void:
	reset_defaults()
	loaded = true
	if not FileAccess.file_exists(SAVE_PATH):
		_migrate_legacy_json()
		save_game()
		return
	var cfg := ConfigFile.new()
	var err := cfg.load(SAVE_PATH)
	if err != OK:
		push_warning("Arena Victrix: could not read save file, using defaults.")
		return
	laurels = int(cfg.get_value("progress", "laurels", 0))
	total_laurels = int(cfg.get_value("progress", "total_laurels", laurels))
	runs = int(cfg.get_value("progress", "runs", 0))
	best_wave = int(cfg.get_value("progress", "best_wave", 0))
	best_kills = int(cfg.get_value("progress", "best_kills", 0))
	bosses = int(cfg.get_value("progress", "bosses", 0))
	best_series = int(cfg.get_value("progress", "best_series", 0))
	if total_laurels < laurels:
		total_laurels = laurels
	if cfg.has_section("levels"):
		for key in cfg.get_section_keys("levels"):
			if levels.has(str(key)):
				levels[str(key)] = int(cfg.get_value("levels", key, 0))
	if cfg.has_section("talents"):
		for key in cfg.get_section_keys("talents"):
			if talents.has(str(key)):
				talents[str(key)] = int(cfg.get_value("talents", key, 0))
	if cfg.has_section("locations"):
		for key in cfg.get_section_keys("locations"):
			var entry: Variant = cfg.get_value("locations", key, {})
			if typeof(entry) == TYPE_DICTIONARY:
				locations[str(key)] = {
					"best": int((entry as Dictionary).get("best", 0)),
					"conquered": bool((entry as Dictionary).get("conquered", false)),
				}
	if cfg.has_section("settings"):
		for key in cfg.get_section_keys("settings"):
			settings[str(key)] = cfg.get_value("settings", key, settings.get(str(key), null))


## One-time import of the round-1..5 JSON save. Leaves the old file untouched.
func _migrate_legacy_json() -> void:
	if not FileAccess.file_exists(LEGACY_PATH):
		return
	var f := FileAccess.open(LEGACY_PATH, FileAccess.READ)
	if f == null:
		return
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	laurels = int(d.get("laurels", 0))
	total_laurels = int(d.get("total_laurels", laurels))
	runs = int(d.get("runs", 0))
	best_wave = int(d.get("best_wave", 0))
	best_kills = int(d.get("best_kills", 0))
	bosses = int(d.get("bosses", 0))
	best_series = int(d.get("best_series", 0))
	var saved_levels: Variant = d.get("levels", {})
	if typeof(saved_levels) == TYPE_DICTIONARY:
		var sd: Dictionary = saved_levels
		for k in sd.keys():
			if levels.has(str(k)):
				levels[str(k)] = int(sd[k])
	var saved_locs: Variant = d.get("locations", {})
	if typeof(saved_locs) == TYPE_DICTIONARY:
		var sl: Dictionary = saved_locs
		for k in sl.keys():
			var entry: Variant = sl[k]
			if typeof(entry) == TYPE_DICTIONARY:
				locations[str(k)] = {
					"best": int((entry as Dictionary).get("best", 0)),
					"conquered": bool((entry as Dictionary).get("conquered", false)),
				}
	var saved_settings: Variant = d.get("settings", {})
	if typeof(saved_settings) == TYPE_DICTIONARY:
		var ss: Dictionary = saved_settings
		for k in ss.keys():
			settings[str(k)] = ss[k]
	print("Arena Victrix: migrated legacy JSON save to ", SAVE_PATH)


func save_game() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", SAVE_VERSION)
	cfg.set_value("meta", "saved_at", int(Time.get_unix_time_from_system()))
	for key in PROGRESS_KEYS:
		cfg.set_value("progress", key, _progress_value(str(key)))
	for lid in levels.keys():
		cfg.set_value("levels", str(lid), int(levels[lid]))
	for tid in talents.keys():
		cfg.set_value("talents", str(tid), int(talents[tid]))
	for loc_id in locations.keys():
		cfg.set_value("locations", str(loc_id), locations[loc_id])
	for key in settings.keys():
		cfg.set_value("settings", str(key), settings[key])
	var err := cfg.save(SAVE_PATH)
	if err != OK:
		push_warning("Arena Victrix: could not write save file (%d)." % err)


func _progress_value(key: String) -> int:
	match key:
		"laurels": return laurels
		"total_laurels": return total_laurels
		"runs": return runs
		"best_wave": return best_wave
		"best_kills": return best_kills
		"bosses": return bosses
		"best_series": return best_series
	return 0


# ---------------------------------------------------------------- progression

func level_of(id: String) -> int:
	return int(levels.get(id, 0))


func cost_of(id: String) -> int:
	var def = Upgrades.get_def(id)
	if def.is_empty():
		return 0
	return Upgrades.cost(def, level_of(id))


func maxed(id: String) -> bool:
	var def = Upgrades.get_def(id)
	if def.is_empty():
		return true
	return level_of(id) >= int(def["max_level"])


func can_buy(id: String) -> bool:
	if maxed(id):
		return false
	return laurels >= cost_of(id)


func buy(id: String) -> bool:
	if not can_buy(id):
		# отказ в покупке: глухой удар по щиту
		SFXManager.play_ui("shield_block", -6.0, 0.92)
		return false
	laurels -= cost_of(id)
	levels[id] = level_of(id) + 1
	# покупка усиления в казарме: звонкая экономика
	SFXManager.play_ui("ui_economy", -4.0, 1.04)
	save_game()
	return true


func add_laurels(amount: int) -> void:
	var gain = maxi(0, amount)
	laurels += gain
	total_laurels += gain
	if gain > 0:
		# получение лавров
		SFXManager.play_ui("ui_economy", -8.0, 1.08)


func total_invested() -> int:
	var sum = 0
	for def in Upgrades.LIST:
		var lid: String = def["id"]
		var lv = level_of(lid)
		var i = 0
		while i < lv:
			sum += Upgrades.cost(def, i)
			i += 1
	return sum + talent_invested()


func next_upgrade_goal() -> int:
	## Cheapest still-purchasable upgrade cost, used for the "price of maximum" stat.
	var best = -1
	for def in Upgrades.LIST:
		var lid: String = def["id"]
		if maxed(lid):
			continue
		var c = cost_of(lid)
		if best < 0 or c < best:
			best = c
	if best < 0:
		return 0
	return best


func power_level() -> int:
	var sum = 0
	for def in Upgrades.LIST:
		sum += level_of(def["id"])
	return sum


# ---------------------------------------------------------------- talents

## Talents are the rule-changing half of the barracks: every entry of
## `TalentsData.LIST` owns one combat event, and the scripts that resolve that
## event ask `has_talent()` before they bend the rules.

func talent_level_of(id: String) -> int:
	return int(talents.get(id, 0))


## Same value under the name the combat scripts use.
func get_talent_level(id: String) -> int:
	return talent_level_of(id)


func has_talent(id: String) -> bool:
	return talent_level_of(id) > 0


func talent_cost(id: String) -> int:
	var def := Talents.get_talent(id)
	if def.is_empty():
		return 0
	return Talents.cost(def, talent_level_of(id))


func talent_maxed(id: String) -> bool:
	var def := Talents.get_talent(id)
	if def.is_empty():
		return true
	return talent_level_of(id) >= Talents.max_level_of(def)


## How many distinct talents of a school the player has studied.
func talents_in_school(cat: String) -> int:
	var n = 0
	for def in Talents.in_school(cat):
		if talent_level_of(str(def["id"])) > 0:
			n += 1
	return n


## A keystone stays shut until its school has been studied enough.
func talent_gate_ok(id: String) -> bool:
	var def := Talents.get_talent(id)
	if def.is_empty():
		return false
	return Talents.gate_ok(def, talents_in_school(str(def["category"])))


func can_buy_talent(id: String) -> bool:
	if talent_maxed(id):
		return false
	if not talent_gate_ok(id):
		return false
	return laurels >= talent_cost(id)


func buy_talent(id: String) -> bool:
	if not can_buy_talent(id):
		# отказ: глухой удар по щиту, как и у улучшений
		SFXManager.play_ui("shield_block", -6.0, 0.92)
		return false
	laurels -= talent_cost(id)
	talents[id] = talent_level_of(id) + 1
	SFXManager.play_ui("ui_economy", -4.0, 1.04)
	save_game()
	return true


## Total ranks bought across every school (the collection meter).
func talent_ranks() -> int:
	var sum = 0
	for def in Talents.LIST:
		sum += talent_level_of(str(def["id"]))
	return sum


func talent_owned() -> int:
	var n = 0
	for def in Talents.LIST:
		if talent_level_of(str(def["id"])) > 0:
			n += 1
	return n


## What was paid for the talents already owned — folded into "invested".
func talent_invested() -> int:
	var sum = 0
	for def in Talents.LIST:
		var lv = talent_level_of(str(def["id"]))
		var i = 0
		while i < lv:
			sum += Talents.cost(def, i)
			i += 1
	return sum


# ---------------------------------------------------------------- records

func best_for(loc_id: String) -> int:
	var entry: Variant = locations.get(loc_id, null)
	if typeof(entry) == TYPE_DICTIONARY:
		return int((entry as Dictionary).get("best", 0))
	return 0


func is_conquered(loc_id: String) -> bool:
	var entry: Variant = locations.get(loc_id, null)
	if typeof(entry) == TYPE_DICTIONARY:
		return bool((entry as Dictionary).get("conquered", false))
	return false


func conquered_count() -> int:
	var n = 0
	for k in locations.keys():
		if is_conquered(str(k)):
			n += 1
	return n


func record_run(loc_id: String, wave: int, kills: int, boss_kills: int, series: int, conquered: bool) -> void:
	runs += 1
	best_wave = maxi(best_wave, wave)
	best_kills = maxi(best_kills, kills)
	best_series = maxi(best_series, series)
	bosses += boss_kills
	var prev = best_for(loc_id)
	var was_conquered = is_conquered(loc_id)
	locations[loc_id] = {
		"best": maxi(prev, wave),
		"conquered": was_conquered or conquered,
	}
	save_game()


# ---------------------------------------------------------------- settings

func get_setting(key: String, fallback: Variant = null) -> Variant:
	return settings.get(key, fallback)


func set_setting(key: String, value: Variant, persist: bool = true) -> void:
	settings[key] = value
	if persist:
		save_game()
