extends Node
## SFXManager — единственный владелец звуковых эффектов Arena Victrix.
##
## * 13 сухих OGG из res://assets/audio/sfx/ грузятся напрямую в словарь
##   (никакой нарезки, никаких slices/): swing_light, swing_heavy, hit_slash,
##   hit_pierce, hit_blunt, net_grapple, shield_block, parry_perfect,
##   hit_backstab, berserk_dash, brazier_burn, crowd_cheer, ui_economy.
## * Пул из 14 голосов: 6 x AudioStreamPlayer (интерфейс, настройки, экономика)
##   и 8 x AudioStreamPlayer3D (арена: удары, щиты, сети, жаровни).
## * Каждый триггер слегка рандомизирует высоту тона: randf_range(0.94, 1.06).
## * Громкость шины SFX берётся из настройки «Звуки» (SaveManager: "volume").
## * Все 13 потоков проигрываются с loop=false (см. tools/fix_sfx_imports.py).
##
## Публичный API:
##   SFXManager.play(id, db, pitch)            — плоский звук (UI/фолбэк)
##   SFXManager.play_ui(id, db, pitch)         — интерфейс, вне арены
##   SFXManager.play_at(id, pos, db, pitch)    — 3D-позиция в арене
##   SFXManager.weapon_sw[a-z]+*(...)          — см. таблицы оружия ниже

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

## 6 + 8 = 14 голосов: требование 12–16 выполнено.
const UI_VOICES := 6
const WORLD_VOICES := 8
const POOL_SIZE := UI_VOICES + WORLD_VOICES

const PITCH_LOW := 0.94
const PITCH_HIGH := 1.06

## Одинаковый звук в одном кадре (мультиудар) не должен складываться в кашу.
const DEBOUNCE_MS := 28

## Арена примерно 40 м в поперечнике: слышно по всему полю, но с затуханием.
const WORLD_UNIT_SIZE := 7.0
const WORLD_MAX_DISTANCE := 48.0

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

var _ui_pool: Array[AudioStreamPlayer] = []
var _world_pool: Array[AudioStreamPlayer3D] = []
var _world_root: Node3D = null
var _ui_next: int = 0
var _world_next: int = 0
var _cache: Dictionary = {}
var _recent: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensure_buses()
	_build_pool()
	_load_library()
	apply_volume()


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
func apply_volume() -> void:
	var bus_idx := AudioServer.get_bus_index("SFX")
	if bus_idx < 0:
		return
	var v: float = clampf(float(Save.get_setting("volume", 80)) / 100.0, 0.0, 1.0)
	AudioServer.set_bus_volume_db(bus_idx, -80.0 if v <= 0.001 else linear_to_db(v))


func volume_percent() -> float:
	return clampf(float(Save.get_setting("volume", 80)), 0.0, 100.0)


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
		_world_root.add_child(w)
		_world_pool.append(w)


func _load_library() -> void:
	_cache.clear()
	for id in TRACKS:
		var path := "%s/%s.ogg" % [SFX_DIR, id]
		var stream: AudioStream = load(path)
		if stream == null:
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
		return
	if _debounced(key, Vector3.ZERO):
		return
	var p := _ui_pool[_ui_next]
	_ui_next = (_ui_next + 1) % UI_VOICES
	p.stream = stream as AudioStream
	p.volume_db = volume_db
	p.pitch_scale = _roll_pitch(pitch)
	p.play()


## Позиционный звук: голос ставится в точку арены и затухает по расстоянию.
func play_at(id: String, position: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var key := _resolve(id)
	var stream: Variant = _cache.get(key, null)
	if stream == null or _world_pool.is_empty():
		play_ui(id, volume_db, pitch)
		return
	if _debounced(key, position):
		return
	var w := _next_world_voice()
	w.stream = stream as AudioStream
	w.global_position = position
	w.volume_db = volume_db
	w.pitch_scale = _roll_pitch(pitch)
	w.play()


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


func debug_world_pool() -> Array[AudioStreamPlayer3D]:
	return _world_pool


func debug_streams() -> Dictionary:
	return _cache
