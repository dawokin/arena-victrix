extends Node
## Persistent meta progression: laurels, barracks power-ups, records and settings.
## Stored as JSON in user:// so it survives restarts (and works on Linux/Windows/Steam).

const SAVE_PATH := "user://arena_victrix_save.json"
const SAVE_VERSION := 1
const Upgrades = preload("res://scripts/data/Upgrades.gd")

var laurels: int = 0
var total_laurels: int = 0
var levels: Dictionary = {}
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
	locations = {}
	settings = {
		"volume": 80,
		"music_volume": 70,
		"shake": true,
		"damage_numbers": true,
		"shadows": true,
		"post_fx": true,
		"blood": true,
		"lang": "ru",
	}


func load_game() -> void:
	reset_defaults()
	loaded = true
	if not FileAccess.file_exists(SAVE_PATH):
		save_game()
		return
	var f = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		push_warning("Arena Victrix: could not read save file, using defaults.")
		return
	var txt = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Arena Victrix: save file is corrupt, using defaults.")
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


func save_game() -> void:
	var d = {
		"version": SAVE_VERSION,
		"laurels": laurels,
		"total_laurels": total_laurels,
		"levels": levels,
		"runs": runs,
		"best_wave": best_wave,
		"best_kills": best_kills,
		"bosses": bosses,
		"best_series": best_series,
		"locations": locations,
		"settings": settings,
	}
	var f = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("Arena Victrix: could not write save file.")
		return
	f.store_string(JSON.stringify(d, "\t"))
	f.close()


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
		Sfx.play("deny")
		return false
	laurels -= cost_of(id)
	levels[id] = level_of(id) + 1
	Sfx.play("coin")
	save_game()
	return true


func add_laurels(amount: int) -> void:
	var gain = maxi(0, amount)
	laurels += gain
	total_laurels += gain


func total_invested() -> int:
	var sum = 0
	for def in Upgrades.LIST:
		var lid: String = def["id"]
		var lv = level_of(lid)
		var i = 0
		while i < lv:
			sum += Upgrades.cost(def, i)
			i += 1
	return sum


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
