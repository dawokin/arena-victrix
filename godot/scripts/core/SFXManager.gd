extends Node
## SFXManager — единственный владелец звуковых эффектов Arena Victrix.
##
## * 13 сухих OGG из res://assets/audio/sfx/ грузятся напрямую в словарь
##   (никакой нарезки, никаких slices/): swing_light, swing_heavy, hit_slash,
##   hit_pierce, hit_blunt, net_grapple, shield_block, parry_perfect,
##   hit_backstab, berserk_dash, brazier_burn, crowd_cheer, ui_economy.
## * Пул из 16 голосов:
##     6 x AudioStreamPlayer       — интерфейс, настройки, экономика;
##     4 x AudioStreamPlayer       — «фронт»: собственные удары/замахи игрока,
##                                   всегда плоские, всегда на шине SFX;
##     6 x AudioStreamPlayer3D     — арена: чужие удары, щиты, сети, жаровни.
## * Каждый триггер слегка рандомизирует высоту тона: randf_range(0.94, 1.06).
## * Громкость шины SFX берётся из настройки «Звуки» (SaveManager: "volume")
##   и всегда проходит через linear_to_db(clamp(v, 0, 1)).
## * Все 13 потоков проигрываются с loop=false (см. tools/fix_sfx_imports.py).
##
## Публичный API:
##   SFXManager.play(id, db, pitch)            — плоский звук (UI/фолбэк)
##   SFXManager.play_ui(id, db, pitch)         — интерфейс, вне арены
##   SFXManager.play_front(id, db, pitch)      — свои удары игрока (плоский, SFX)
##   SFXManager.play_at(id, pos, db, pitch)    — 3D-позиция в арене
##   SFXManager.weapon_sw[a-z]+*(...)          — см. таблицы оружия ниже
##
## Отладка (временно включена, см. требования к диагностике):
##   [SFX] library ... / [SFX] play_* ... — каждая строка начинается с [SFX].
##   SFXManager.debug_log = false выключает поток логов, бюджет LOG_LIMIT строк.

const SFX_DIR := "res://assets/audio/sfx"

const TRACKS := [
	"swing_light",
	"swing_heavy",
	"hit_slash",
	"hit_pierce",
	"hit_blunt",
	"net_grapple",
	"shield_block",
	"parry_perfect",
	"hit_backstab",
	"berserk_dash",
	"brazier_burn",
	"crowd_cheer",
	"ui_economy",
]

## 6 (UI) + 4 (фронт игрока) + 6 (арена) = 16 голосов: окно 12–16 соблюдено.
const UI_VOICES := 6
const FRONT_VOICES := 4
const WORLD_VOICES := 6
const POOL_SIZE := UI_VOICES + FRONT_VOICES + WORLD_VOICES

const PITCH_LOW := 0.94
const PITCH_HIGH := 1.06

## Одинаковый звук в одном кадре (мультиудар) не должен складываться в кашу.
const DEBOUNCE_MS := 28

## Арена примерно 40 м в поперечнике, а камера стоит в ~20 м от бойца
## (высота 16.5 м, наклон 54°). При unit_size = 7 затухание съедало ~12 дБ,
## а фильтр расстояния (по умолчанию −24 дБ / 5 кГц) глушил удар в кашу.
## Отсюда: широкий unit_size, длинная дистанция и отключённый low-pass.
const WORLD_UNIT_SIZE := 18.0
const WORLD_MAX_DISTANCE := 120.0

## Отладочный поток [SFX] в консоль — временно включён (диагностика).
const LOG_LIMIT := 240

# ---- словари оружия ------------------------------------------------------
# Лёгкие/средние замахи: гладиус, фальката, хаста, тризубец.
const LIGHT_SWING_WEAPONS := [
	"gladius", "falcata", "hasta", "trident", "twin_blades", "sica",
	"sword", "dagger", "spear", "pike", "bow",
]
# Тяжёлые: лабрис, булава, кувалда, большая фалькс.
const HEAVY_SWING_WEAPONS := [
	"labrys", "mace", "war_hammer", "hammer", "maul", "axe",
	"great_falx", "greatsword",
]

# Режущее: гладиус, фальката, лабрис.
const SLASH_WEAPONS := [
	"gladius", "falcata", "labrys", "twin_blades", "sica",
	"sword", "greatsword", "great_falx", "axe", "dagger",
]
# Колющее: хаста, тризубец (+ лук/пилум как метательное).
const PIERCE_WEAPONS := [
	"hasta", "trident", "spear", "pike", "bow", "pilum", "arrow",
]
# Дробящее: булава, кулак-цестус, кувалда.
const BLUNT_WEAPONS := [
	"mace", "cestus", "fist", "war_hammer", "hammer", "maul",
]

## Старые короткие id, которые ещё встречаются в коде и данных.
const ALIASES := {
	"swing": "swing_light",
	"hit": "hit_slash",
	"hurt": "hit_blunt",
	"death": "hit_backstab",
	"metal": "shield_block",
	"parry": "parry_perfect",
	"berserk": "berserk_dash",
	"boom": "brazier_burn",
	"bow": "hit_pierce",
	"horn": "crowd_cheer",
	"crowd": "crowd_cheer",
	"coin": "ui_economy",
	"levelup": "ui_economy",
	"click": "ui_economy",
	"deny": "shield_block",
}

## Полная карта триггеров: что, чем, где и на какой громкости.
## Используется отчётом (--audio-report), доками и смоук-тестом.
const TRIGGERS := [
	{"event": "attack_light", "sound": "swing_light", "owner": "GladiatorController", "space": "3d", "db": -4.0},
	{"event": "attack_heavy", "sound": "swing_heavy", "owner": "GladiatorController", "space": "3d", "db": -2.0},
	{"event": "attack_combo_finisher", "sound": "swing_heavy", "owner": "GladiatorController", "space": "3d", "db": -2.0},
	{"event": "attack_miss", "sound": "swing_light", "owner": "GladiatorController", "space": "3d", "db": -10.0},
	{"event": "hit_slash", "sound": "hit_slash", "owner": "GladiatorController", "space": "3d", "db": -2.0},
	{"event": "hit_pierce", "sound": "hit_pierce", "owner": "GladiatorController", "space": "3d", "db": -2.0},
	{"event": "hit_blunt", "sound": "hit_blunt", "owner": "GladiatorController", "space": "3d", "db": -2.0},
	{"event": "hit_backstab", "sound": "hit_backstab", "owner": "GladiatorController", "space": "3d", "db": -1.0},
	{"event": "hit_crit", "sound": "hit_backstab", "owner": "GladiatorController", "space": "3d", "db": -3.0},
	{"event": "block_absorbed", "sound": "shield_block", "owner": "GladiatorController", "space": "3d", "db": -4.0},
	{"event": "block_absorbed", "sound": "shield_block", "owner": "Enemy", "space": "3d", "db": -4.0},
	{"event": "parry_perfect", "sound": "parry_perfect", "owner": "GladiatorController", "space": "3d", "db": -2.0},
	{"event": "shove_grab", "sound": "net_grapple", "owner": "GladiatorController", "space": "3d", "db": -3.0},
	{"event": "net_throw", "sound": "net_grapple", "owner": "GladiatorController", "space": "3d", "db": -2.0},
	{"event": "dash", "sound": "berserk_dash", "owner": "GladiatorController", "space": "3d", "db": -6.0},
	{"event": "berserk", "sound": "berserk_dash", "owner": "GladiatorController", "space": "3d", "db": -2.0},
	{"event": "player_hurt", "sound": "hit_blunt", "owner": "GladiatorController", "space": "3d", "db": -4.0},  # фолбэк, когда у атакующего нет оружия
	{"event": "fighter_died", "sound": "hit_backstab", "owner": "Fighter", "space": "3d", "db": -3.0},
	{"event": "enemy_swing_light", "sound": "swing_light", "owner": "Enemy", "space": "3d", "db": -10.0},
	{"event": "enemy_swing_heavy", "sound": "swing_heavy", "owner": "Enemy", "space": "3d", "db": -9.0},
	{"event": "enemy_hit", "sound": "hit_pierce", "owner": "Enemy", "space": "3d", "db": -6.0},
	{"event": "enemy_ranged_shot", "sound": "hit_pierce", "owner": "Enemy", "space": "3d", "db": -6.0},
	{"event": "brazier_burn", "sound": "brazier_burn", "owner": "Arena", "space": "3d", "db": -5.0},
	{"event": "brazier_burn", "sound": "brazier_burn", "owner": "GladiatorController", "space": "3d", "db": -6.0},
	{"event": "wave_started", "sound": "crowd_cheer", "owner": "Arena", "space": "3d", "db": -10.0},
	{"event": "wave_cleared", "sound": "crowd_cheer", "owner": "Arena", "space": "3d", "db": -4.0},
	{"event": "boss_wave", "sound": "crowd_cheer", "owner": "WaveDirector", "space": "3d", "db": -4.0},
	{"event": "crowd_contract_approval", "sound": "crowd_cheer", "owner": "GladiatorController", "space": "3d", "db": -6.0},
	{"event": "run_conquered", "sound": "ui_economy", "owner": "Arena", "space": "2d", "db": -2.0},
	{"event": "laurels_gained", "sound": "ui_economy", "owner": "SaveManager", "space": "2d", "db": -8.0},
	{"event": "denarii_gained", "sound": "ui_economy", "owner": "WaveDirector", "space": "2d", "db": -10.0},
	{"event": "upgrade_purchase", "sound": "ui_economy", "owner": "BarracksUI", "space": "2d", "db": -4.0},
	{"event": "purchase_denied", "sound": "shield_block", "owner": "SaveManager", "space": "2d", "db": -6.0},
	{"event": "menu_click", "sound": "ui_economy", "owner": "SFXManager.hook_buttons", "space": "2d", "db": -12.0},
	{"event": "phoenix_revive", "sound": "ui_economy", "owner": "GladiatorController", "space": "3d", "db": -1.0},
]

## Round 35 — карта звуков оружия и спецударов лежит в данных, а не в коде:
## `res://assets/audio/sfx_mapping.json`. Её читает `_load_mapping()`, а если
## файла нет (обрезанная сборка) — остаются таблицы констант выше, поэтому
## звук никогда не пропадает целиком.
const MAPPING_PATH := "res://assets/audio/sfx_mapping.json"

var mapping_ok: bool = false
var mapping_source: String = ""
var _map_weapons: Dictionary = {}
var _map_specials: Dictionary = {}

var _ui_pool: Array[AudioStreamPlayer] = []
var _front_pool: Array[AudioStreamPlayer] = []
var _world_pool: Array[AudioStreamPlayer3D] = []
var _world_root: Node3D = null
var _ui_next: int = 0
var _front_next: int = 0
var _world_next: int = 0
var _cache: Dictionary = {}
var _recent: Dictionary = {}

## Диагностика: `true` — каждая строка в консоли начинается с [SFX].
var debug_log: bool = true
var _log_count: int = 0
var _log_muted: bool = false
var _last_missing: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensure_buses()
	_build_pool()
	_load_library()
	_load_mapping()
	apply_volume()
	report_library()


# --------------------------------------------------------------- диагностика

## Одна строка [SFX] в консоль. После LOG_LIMIT строк поток замолкает и
## печатает единственное предупреждение — консоль остаётся читаемой.
func _log(msg: String) -> void:
	if not debug_log:
		return
	if _log_count >= LOG_LIMIT:
		if not _log_muted:
			_log_muted = true
			print("[SFX] logging stopped after %d lines (SFXManager.debug_log = false to silence)" % LOG_LIMIT)
		return
	_log_count += 1
	print("[SFX] " + msg)


## Итог загрузки: сколько потоков легло, какие пути не открылись, что с шиной.
func report_library() -> void:
	var bus_idx: int = AudioServer.get_bus_index("SFX")
	var bus_db: float = AudioServer.get_bus_volume_db(bus_idx) if bus_idx >= 0 else -80.0
	var route: String = str(AudioServer.get_bus_send(bus_idx)) if bus_idx >= 0 else "?"
	print("[SFX] library %d/%d streams, missing=%s" % [_cache.size(), TRACKS.size(), str(_last_missing)])
	print("[SFX] bus 'SFX' -> %s, %.2f dB (slider %.0f%%), muted=%s" % [
		route, bus_db, volume_percent(), str(AudioServer.is_bus_mute(bus_idx)) if bus_idx >= 0 else "?",
	])
	print("[SFX] pool: %d ui + %d front + %d world, unit_size=%.1f, max_distance=%.1f" % [
		_ui_pool.size(), _front_pool.size(), _world_pool.size(), WORLD_UNIT_SIZE, WORLD_MAX_DISTANCE,
	])


# ------------------------------------------------------------------ шины

func ensure_buses() -> void:
	if AudioServer.get_bus_index("SFX") < 0:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, "SFX")
		AudioServer.set_bus_send(idx, "Master")
	if AudioServer.get_bus_index("Music") < 0:
		AudioServer.add_bus()
		var m := AudioServer.bus_count - 1
		AudioServer.set_bus_name(m, "Music")
		AudioServer.set_bus_send(m, "Master")


## Громкость шины SFX = ползунок «Звуки» в настройках (SaveManager: "volume").
## Старые сохранения держали ползунок как долю 0..1: `0.8` читалось как 0.8 %
## и шина уходила в −42 дБ (удары «не звучат», музыка при этом жила, потому что
## MusicManager такую долю уже санировал). Теперь правило одно на оба микшера.
func apply_volume() -> void:
	var bus_idx := AudioServer.get_bus_index("SFX")
	if bus_idx < 0:
		_log("apply_volume: bus 'SFX' not found, volumes left untouched")
		return
	var percent: float = sanitise_volume(Save.get_setting("volume", 80))
	var v: float = clampf(percent / 100.0, 0.0, 1.0)
	AudioServer.set_bus_volume_db(bus_idx, -80.0 if v <= 0.001 else linear_to_db(v))
	_log("apply_volume: slider %.0f%% -> %.2f dB" % [percent, AudioServer.get_bus_volume_db(bus_idx)])


## Доля 0..1 из старых сохранений читается как проценты; 0 — это 0.
static func sanitise_volume(raw: Variant) -> float:
	var v := float(raw)
	if v > 0.0 and v <= 1.001:
		v *= 100.0
	return clampf(v, 0.0, 100.0)


func volume_percent() -> float:
	return sanitise_volume(Save.get_setting("volume", 80))


func bus_volume_db() -> float:
	var idx := AudioServer.get_bus_index("SFX")
	return AudioServer.get_bus_volume_db(idx) if idx >= 0 else -80.0


func set_crowd(_level: float) -> void:
	pass


# ------------------------------------------------------------- загрузка

func _build_pool() -> void:
	for i in UI_VOICES:
		var p := AudioStreamPlayer.new()
		p.name = "UiVoice" + str(i)
		p.bus = "SFX"
		add_child(p)
		_ui_pool.append(p)
	# «фронт»: собственные удары игрока. Плоские голоса — их не съедает
	# расстояние до камеры (объектив стоит в ~20 м от бойца).
	for i in FRONT_VOICES:
		var f := AudioStreamPlayer.new()
		f.name = "FrontVoice" + str(i)
		f.bus = "SFX"
		add_child(f)
		_front_pool.append(f)
	_world_root = Node3D.new()
	_world_root.name = "WorldVoices"
	add_child(_world_root)
	for i in WORLD_VOICES:
		var w := AudioStreamPlayer3D.new()
		w.name = "WorldVoice" + str(i)
		w.bus = "SFX"
		w.unit_size = WORLD_UNIT_SIZE
		w.max_distance = WORLD_MAX_DISTANCE
		w.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		# фильтр расстояния по умолчанию глушит дальний звук на −24 дБ с 5 кГц:
		# удар превращался в шорох. Нам нужна только громкость, не тембр.
		w.attenuation_filter_db = 0.0
		_world_root.add_child(w)
		_world_pool.append(w)


func _load_library() -> void:
	_cache.clear()
	_last_missing.clear()
	for id in TRACKS:
		var path := "%s/%s.ogg" % [SFX_DIR, id]
		var stream: AudioStream = load(path)
		if stream == null:
			_last_missing.append(path)
			push_warning("SFXManager: missing stream " + path)
			continue
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = false
		_cache[id] = stream


func has_sound(id: String) -> bool:
	return _cache.has(_resolve(id))


func sound_ids() -> Array:
	return _cache.keys()


# -------------------------------------------------------------- словари

## Лёгкий или тяжёлый замах по id оружия.
func swing_sound(weapon_id: String) -> String:
	var w := weapon_id.to_lower()
	if w in HEAVY_SWING_WEAPONS:
		return "swing_heavy"
	return "swing_light"


## Звук попадания по типу урона оружия атакующего.
func hit_sound(weapon_id: String) -> String:
	var w := weapon_id.to_lower()
	if w in PIERCE_WEAPONS:
		return "hit_pierce"
	if w in BLUNT_WEAPONS:
		return "hit_blunt"
	if w in SLASH_WEAPONS:
		return "hit_slash"
	return "hit_slash"


## Игрок атакует: тяжёлое оружие и третий удар серии звучат тяжело.
func swing_for_player(weapon_id: String, combo: int = 0) -> String:
	if combo >= 3:
		return "swing_heavy"
	return swing_sound(weapon_id)


# ------------------------------------------------------ карта звуков (JSON)

## Читает `assets/audio/sfx_mapping.json`. Формат:
##   { "weapons": { "<id оружия>": {"swing": "<id звука>", "hit": "...",
##                                 "heavy": "..."} },
##     "specials": { "<id спецудара>": {"cast": "...", "hit": "...",
##                                      "db": -2.0} } }
## Любой промах в файле не ломает игру: битый JSON — предупреждение в лог и
## работающие таблицы констант.
func _load_mapping() -> void:
	_map_weapons = {}
	_map_specials = {}
	mapping_ok = false
	mapping_source = MAPPING_PATH
	var parsed: Variant = null
	# 1) как ресурс: так файл находится и в экспортированной сборке
	if ResourceLoader.exists(MAPPING_PATH):
		var res: Resource = load(MAPPING_PATH)
		if res is JSON:
			parsed = (res as JSON).data
	# 2) как текст: редактор и `godot --path` видят исходник напрямую
	if parsed == null and FileAccess.file_exists(MAPPING_PATH):
		parsed = JSON.parse_string(FileAccess.get_file_as_string(MAPPING_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		_log("mapping: %s is missing or not valid JSON, using the built-in tables" % MAPPING_PATH)
		return
	var root: Dictionary = parsed
	var weapons: Variant = root.get("weapons", {})
	if typeof(weapons) == TYPE_DICTIONARY:
		for id in (weapons as Dictionary).keys():
			var entry: Variant = (weapons as Dictionary)[id]
			if typeof(entry) == TYPE_DICTIONARY:
				_map_weapons[str(id).to_lower()] = entry
	var specials: Variant = root.get("specials", {})
	if typeof(specials) == TYPE_DICTIONARY:
		for id in (specials as Dictionary).keys():
			var entry2: Variant = (specials as Dictionary)[id]
			if typeof(entry2) == TYPE_DICTIONARY:
				_map_specials[str(id).to_lower()] = entry2
	# каждая запись обязана указывать на реально загруженный поток
	var bad: Array = []
	for wid in _map_weapons.keys():
		for slot in ["swing", "hit"]:
			var snd := str((_map_weapons[wid] as Dictionary).get(slot, ""))
			if snd == "" or not _cache.has(_resolve(snd)):
				bad.append("%s.%s=%s" % [wid, slot, snd])
	for sid in _map_specials.keys():
		for slot2 in ["cast", "hit"]:
			var snd2 := str((_map_specials[sid] as Dictionary).get(slot2, ""))
			if snd2 == "" or not _cache.has(_resolve(snd2)):
				bad.append("%s.%s=%s" % [sid, slot2, snd2])
	mapping_ok = bad.is_empty()
	_log("mapping: %s -> %d weapons, %d specials%s" %
		["json", _map_weapons.size(), _map_specials.size(),
		"" if mapping_ok else (", unresolved: " + str(bad))])


## Звук замаха конкретного оружия по карте (с фолбэком на таблицы).
func mapped_swing(weapon_id: String, combo: int = 0) -> String:
	var w := weapon_id.to_lower()
	if combo >= 3:
		var heavy_entry: Dictionary = _map_weapons.get(w, {})
		var hv := str(heavy_entry.get("heavy", "swing_heavy"))
		if _cache.has(_resolve(hv)):
			return hv
		return "swing_heavy"
	if _map_weapons.has(w):
		var snd := str((_map_weapons[w] as Dictionary).get("swing", ""))
		if snd != "" and _cache.has(_resolve(snd)):
			return snd
	return swing_sound(w)


## Звук попадания конкретного оружия по карте.
func mapped_hit(weapon_id: String) -> String:
	var w := weapon_id.to_lower()
	if _map_weapons.has(w):
		var snd := str((_map_weapons[w] as Dictionary).get("hit", ""))
		if snd != "" and _cache.has(_resolve(snd)):
			return snd
	return hit_sound(w)


## Спецудар: `slot` — "cast" (замах/бросок) или "hit" (контакт).
func mapped_special(special_id: String, slot: String) -> String:
	var sid := special_id.to_lower()
	if _map_specials.has(sid):
		var snd := str((_map_specials[sid] as Dictionary).get(slot, ""))
		if snd != "" and _cache.has(_resolve(snd)):
			return snd
	return "swing_heavy" if slot == "cast" else "hit_slash"


## Громкость спецудара из карты (по умолчанию −2 дБ).
func mapped_special_db(special_id: String) -> float:
	var sid := special_id.to_lower()
	if _map_specials.has(sid):
		return float((_map_specials[sid] as Dictionary).get("db", -2.0))
	return -2.0


# ---------------------------------------------------- публичный API раунда 35

## Замах оружия игрока. Плоский фронт-голос: свои удары не глушит камера.
func play_weapon_swing(weapon_id: String, combo: int = 0, volume_db: float = -4.0,
		pitch: float = 1.0) -> void:
	play_front(mapped_swing(weapon_id, combo), volume_db if combo < 3 else -2.0, pitch)


## Попадание оружием игрока.
func play_weapon_hit(weapon_id: String, volume_db: float = -2.0, pitch: float = 1.0) -> void:
	play_front(mapped_hit(weapon_id), volume_db, pitch)


## Спецудар: замах (`slot = "cast"`) или контакт (`slot = "hit"`).
func play_ability(special_id: String, slot: String = "hit", volume_db: float = 0.0,
		pitch: float = 1.0) -> void:
	var db: float = mapped_special_db(special_id) if volume_db == 0.0 else volume_db
	play_front(mapped_special(special_id, slot), db, pitch)


func play_weapon_swing_at(weapon_id: String, pos: Vector3, volume_db: float = -4.0,
		pitch: float = 1.0, combo: int = 0) -> void:
	play_at(mapped_swing(weapon_id, combo), pos, volume_db, pitch)


func play_weapon_hit_at(weapon_id: String, pos: Vector3, volume_db: float = -2.0,
		pitch: float = 1.0) -> void:
	play_at(mapped_hit(weapon_id), pos, volume_db, pitch)


# ------------------------------------------------------------ проигрывание

func _resolve(id: String) -> String:
	var key := id.to_lower()
	if _cache.has(key):
		return key
	if ALIASES.has(key):
		return str(ALIASES[key])
	return key


func _debounced(key: String, place: Vector3) -> bool:
	var now := Time.get_ticks_msec()
	var bucket := Vector2i(int(round(place.x * 2.0)), int(round(place.z * 2.0)))
	var stamp := "%s@%d:%d" % [key, bucket.x, bucket.y]
	var last := int(_recent.get(stamp, -100000))
	_recent[stamp] = now
	if _recent.size() > 96:
		_recent.clear()
	return now - last < DEBOUNCE_MS


func _next_world_voice() -> AudioStreamPlayer3D:
	for i in WORLD_VOICES:
		var idx := (_world_next + i) % WORLD_VOICES
		if not _world_pool[idx].playing:
			_world_next = (idx + 1) % WORLD_VOICES
			return _world_pool[idx]
	var fallback := _world_pool[_world_next]
	_world_next = (_world_next + 1) % WORLD_VOICES
	return fallback


func _roll_pitch(pitch: float) -> float:
	return clampf(pitch * randf_range(PITCH_LOW, PITCH_HIGH), 0.4, 2.5)


## Плоский (не позиционный) звук — интерфейс, фолбэк.
func play(id: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	play_ui(id, volume_db, pitch)


func play_ui(id: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var key := _resolve(id)
	var stream: Variant = _cache.get(key, null)
	if stream == null or _ui_pool.is_empty():
		_log("play_ui %s: DROPPED (stream=%s, pool=%d)" % [id, str(stream != null), _ui_pool.size()])
		return
	if _debounced(key, Vector3.ZERO):
		_log("play_ui %s: debounced" % key)
		return
	var p := _ui_pool[_ui_next]
	_ui_next = (_ui_next + 1) % UI_VOICES
	p.stream = stream as AudioStream
	p.volume_db = volume_db
	p.pitch_scale = _roll_pitch(pitch)
	p.play()
	_log("play_ui %s @ %.1f dB (ui voice %d of %d)" % [key, volume_db, _ui_next, UI_VOICES])


## «Фронт»: собственные удары и замахи игрока. Плоский голос на шине SFX —
## расстояние до камеры (объектив в ~20 м) и её наклон 54° на него не влияют.
## Именно эти звуки игрок обязан слышать в момент контакта.
func play_front(id: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var key := _resolve(id)
	var stream: Variant = _cache.get(key, null)
	if stream == null:
		_log("play_front %s: DROPPED (no stream)" % id)
		play_at(id, Vector3.ZERO, volume_db, pitch)
		return
	if _front_pool.is_empty():
		play_ui(id, volume_db, pitch)
		return
	if _debounced(key, Vector3.ZERO):
		_log("play_front %s: debounced" % key)
		return
	var p := _front_pool[_front_next]
	_front_next = (_front_next + 1) % FRONT_VOICES
	p.stream = stream as AudioStream
	p.volume_db = volume_db
	p.pitch_scale = _roll_pitch(pitch)
	p.play()
	_log("play_front %s @ %.1f dB (front voice %d of %d)" % [key, volume_db, _front_next, FRONT_VOICES])


## Позиционный звук: голос ставится в точку арены и затухает по расстоянию.
func play_at(id: String, position: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var key := _resolve(id)
	var stream: Variant = _cache.get(key, null)
	if stream == null or _world_pool.is_empty():
		_log("play_at %s: fallback to ui (stream=%s, world_pool=%d)" % [id, str(stream != null), _world_pool.size()])
		play_ui(id, volume_db, pitch)
		return
	if _debounced(key, position):
		_log("play_at %s @ %s: debounced" % [key, str(position.snapped(Vector3(0.1, 0.1, 0.1)))])
		return
	var w := _next_world_voice()
	w.stream = stream as AudioStream
	w.global_position = position
	w.volume_db = volume_db
	w.pitch_scale = _roll_pitch(pitch)
	w.play()
	_log("play_at %s @ %s %.1f dB (world voice playing=%s)" % [
		key, str(position.snapped(Vector3(0.1, 0.1, 0.1))), volume_db, str(w.playing),
	])


## Замах игрока/врага в точке бойца.
func weapon_swing_at(weapon_id: String, position: Vector3, volume_db: float = -4.0, pitch: float = 1.0, combo: int = 0) -> void:
	play_at(swing_for_player(weapon_id, combo), position, volume_db, pitch)


## Попадание по врагу: тип урона определяется оружием атакующего.
func weapon_hit_at(weapon_id: String, position: Vector3, volume_db: float = -2.0, pitch: float = 1.0) -> void:
	play_at(hit_sound(weapon_id), position, volume_db, pitch)


func weapon_swing(weapon_id: String, volume_db: float = -4.0, pitch: float = 1.0, combo: int = 0) -> void:
	play_ui(swing_for_player(weapon_id, combo), volume_db, pitch)


func weapon_hit(weapon_id: String, volume_db: float = -2.0, pitch: float = 1.0) -> void:
	play_ui(hit_sound(weapon_id), volume_db, pitch)


func ui_click(volume_db: float = -12.0) -> void:
	play_ui("ui_economy", volume_db, 1.0)


## Развешивает «клик» на все кнопки поддерева (меню, казарма, пауза).
func hook_buttons(root: Node, volume_db: float = -12.0) -> int:
	if root == null:
		return 0
	var hooked := 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is BaseButton:
			var cb := Callable(self, "ui_click").bind(volume_db)
			if not (node as BaseButton).pressed.is_connected(cb):
				(node as BaseButton).pressed.connect(cb)
				hooked += 1
		for child in node.get_children():
			stack.append(child)
	return hooked


# ------------------------------------------------------------------ отчёт

func trigger_report() -> Array:
	return TRIGGERS.duplicate(true)


func trigger_sounds() -> Array:
	var out: Array = []
	for row in TRIGGERS:
		var s := str(row["sound"])
		if not out.has(s):
			out.append(s)
	return out


func report_lines() -> Array:
	var lines: Array = []
	for row in TRIGGERS:
		lines.append("%-24s %-14s %-22s %-3s %6.1f dB" % [
			str(row["event"]), str(row["sound"]), str(row["owner"]), str(row["space"]), float(row["db"]),
		])
	return lines


# ------------------------------------------------------------------ отладка

func debug_ui_pool() -> Array[AudioStreamPlayer]:
	return _ui_pool


func debug_front_pool() -> Array[AudioStreamPlayer]:
	return _front_pool


func debug_world_pool() -> Array[AudioStreamPlayer3D]:
	return _world_pool


func debug_streams() -> Dictionary:
	return _cache


func debug_missing() -> Array:
	return _last_missing.duplicate()


## Линейное усиление модели INVERSE_DISTANCE на расстоянии d: unit_size/(unit+d).
## Помогает проверить, что удар с арены вообще долетает до слушателя-камеры.
func attenuation_gain(distance: float) -> float:
	if distance >= WORLD_MAX_DISTANCE:
		return 0.0
	return clampf(WORLD_UNIT_SIZE / (WORLD_UNIT_SIZE + maxf(distance, 0.0)), 0.0, 1.0)


## Сколько дБ останется от триггера на этом расстоянии (для отчёта и тестов).
func effective_db(distance: float, trigger_db: float = -2.0) -> float:
	var gain := attenuation_gain(distance)
	if gain <= 0.0001:
		return -80.0
	return trigger_db + linear_to_db(gain)
