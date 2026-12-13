extends Node
## Global music director for Arena Victrix.
##
## The soundtrack lives in `res://assets/audio/music/`. Nothing is hard-coded:
## the folder is scanned at startup and every `.ogg` is classified by its file
## name into a game state (and, when the name mentions a biome, into a location
## cluster). Drop new tracks in and they are picked up on the next run — no code
## change, no registration step.
##
## Two AudioStreamPlayers on the `Music` bus crossfade over FADE seconds, so a
## state change (menu → combat, combat → boss) never clicks. Victory/defeat
## jingles are forced to `loop = false`; every bed is forced to `loop = true`,
## which also covers `.ogg` files whose import settings still say otherwise.
##
## Works on Web/HTML5 (Yandex Games): the AudioContext can only start after a
## user gesture, so on web the first requested state is queued until the first
## click/key press.

const MUSIC_DIR := "res://assets/audio/music"
const FADE := 1.25           # crossfade seconds (1.0 - 1.5 as specified)
const BED_DB := -7.0         # beds sit under the SFX
const JINGLE_DB := -4.0
const SILENT_DB := -60.0
const DUCK_DB := -9.0

const MENU := "MENU"
const LUDUS := "LUDUS"
const INTERMISSION := "INTERMISSION"
const SHOP := "SHOP"
const COMBAT := "COMBAT"
const BOSS := "BOSS"
const VICTORY := "VICTORY"
const DEFEAT := "DEFEAT"

## States that are one-shots: never looped, never restarted by a re-request.
const JINGLES := ["VICTORY", "DEFEAT"]

## Filename keywords per state, checked top-down (first hit wins, so BOSS is
## tested before COMBAT and VICTORY before MENU).
const STATE_KEYWORDS := [
	[BOSS, ["boss", "tyrant", "colossus", "warlord", "chief", "jarl", "wrath", "epic", "champion"]],
	[VICTORY, ["victory", "win", "triumph", "fanfare", "glory", "побед"]],
	[DEFEAT, ["defeat", "loss", "lose", "death", "tragic", "lament", "requiem", "пораж"]],
	[SHOP, ["shop", "draft", "upgrade", "boon", "лавк", "выбор"]],
	[INTERMISSION, ["intermission", "rest", "calm", "ambient", "peace", "prep", "reprieve", "передыш"]],
	[MENU, ["menu", "ludus", "main", "lobby", "title", "home", "меню", "лудус"]],
	[COMBAT, ["combat", "battle", "fight", "arena", "clash", "wave", "brawl", "бой"]],
]

## Filename keywords per location, used to prefer a thematic track for an arena.
const LOCATION_KEYWORDS := {
	"colosseum": ["colosseum", "rome", "roman", "spqr", "coliseum"],
	"carthage": ["carthage", "desert", "dune", "sand", "punic"],
	"germania": ["germania", "storm", "forest", "thunder", "german"],
	"frost": ["frost", "ice", "snow", "winter"],
	"ash": ["ash", "ember", "cinder", "volcano", "lava"],
}

var _players: Array[AudioStreamPlayer] = []
var _active: int = 0
var _volume_tween: Tween = null

var _library: Dictionary = {}        # state -> {"*": [paths], loc -> [paths]}
var _last_track: Dictionary = {}     # state -> path of the previously played track
var _state: String = ""
var _track: String = ""
var _music_volume: float = 70.0
var _sfx_volume: float = 80.0
var _ducked: bool = false
var _music_bus: int = -1
var _sfx_bus: int = -1
var _unlocked: bool = true
var _pending: Dictionary = {}
var _override: Dictionary = {}       # tests only


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.name = "Music" + str(i)
		p.bus = "Music"
		p.volume_db = SILENT_DB
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_players.append(p)
	_music_volume = float(Save.get_setting("music_volume", 70))
	_sfx_volume = float(Save.get_setting("volume", 80))
	apply_volumes()
	scan_library()
	if OS.has_feature("web"):
		_unlocked = false
	# the lobby is the first screen, so start there; combat/menu states take over
	call_deferred("play_state", MENU, {"silent_ok": true})


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch:
		unlock_audio()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		unlock_audio()


## Web/HTML5: the audio context only starts on a user gesture. The first
## requested state waits for it instead of being dropped.
func unlock_audio() -> void:
	if _unlocked:
		return
	_unlocked = true
	if not _pending.is_empty():
		var state: String = str(_pending.get("state", MENU))
		var opts: Dictionary = _pending.get("opts", {})
		_pending = {}
		play_state(state, opts)


func is_unlocked() -> bool:
	return _unlocked


# ============================================================== bus / volume

func _ensure_buses() -> void:
	_music_bus = AudioServer.get_bus_index("Music")
	if _music_bus < 0:
		AudioServer.add_bus()
		_music_bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_music_bus, "Music")
		AudioServer.set_bus_send(_music_bus, "Master")
	_sfx_bus = AudioServer.get_bus_index("SFX")
	if _sfx_bus < 0:
		AudioServer.add_bus()
		_sfx_bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_sfx_bus, "SFX")
		AudioServer.set_bus_send(_sfx_bus, "Master")


func apply_volumes() -> void:
	var mv: float = clampf(_music_volume / 100.0, 0.0, 1.0)
	var sv: float = clampf(_sfx_volume / 100.0, 0.0, 1.0)
	if _music_bus >= 0:
		AudioServer.set_bus_volume_db(_music_bus, -80.0 if mv <= 0.001 else linear_to_db(mv))
	if _sfx_bus >= 0:
		AudioServer.set_bus_volume_db(_sfx_bus, -80.0 if sv <= 0.001 else linear_to_db(sv))


func set_music_volume(value: float, persist: bool = false) -> void:
	_music_volume = clampf(value, 0.0, 100.0)
	Save.set_setting("music_volume", _music_volume, persist)
	apply_volumes()


func set_sfx_volume(value: float, persist: bool = false) -> void:
	_sfx_volume = clampf(value, 0.0, 100.0)
	Save.set_setting("volume", _sfx_volume, persist)
	apply_volumes()


func music_volume() -> float:
	return _music_volume


func sfx_volume() -> float:
	return _sfx_volume


## Pause menu: drop the beds a little instead of stopping them.
func set_ducked(on: bool) -> void:
	_ducked = on
	if _players.is_empty() or _players[_active].stream == null:
		return
	var target: float = BED_DB + (DUCK_DB if on else 0.0)
	var tree := get_tree()
	if tree != null and tree.paused:
		# the pause menu is exactly when the tree is paused: tweens would not run
		_players[_active].volume_db = target
	else:
		_tween_volume(_players[_active], target, 0.35)


# ================================================================== library

## Reads every .ogg in MUSIC_DIR and groups it by state (and by location when
## the name carries a biome keyword). Returns {state: {key: [paths]}}.
func scan_library() -> Dictionary:
	_library = {}
	if not _override.is_empty():
		_library = _override.duplicate(true)
		return _library
	var files: PackedStringArray = []
	if DirAccess.dir_exists_absolute(MUSIC_DIR):
		files = DirAccess.get_files_at(MUSIC_DIR)
	for raw in files:
		var f := str(raw)
		if f.ends_with(".import"):
			f = f.substr(0, f.length() - 7)
		if not f.to_lower().ends_with(".ogg"):
			continue
		var path := MUSIC_DIR + "/" + f
		var state := classify(f)
		if state == "":
			continue
		if not _library.has(state):
			_library[state] = {}
		var bucket: Dictionary = _library[state]
		var loc := location_of(f)
		var key := loc if loc != "" else "*"
		if not bucket.has(key):
			bucket[key] = []
		(bucket[key] as Array).append(path)
	# every state falls back to the generic bucket of its closest cousin
	for state in [LUDUS, SHOP]:
		if not _library.has(state) and _library.has(MENU if state == LUDUS else INTERMISSION):
			_library[state] = _library[MENU if state == LUDUS else INTERMISSION]
	return _library


## Filename -> state. Public so the smoke test can assert the mapping.
static func classify(file_name: String) -> String:
	var n := file_name.to_lower()
	for entry in STATE_KEYWORDS:
		var state: String = entry[0]
		for kw in entry[1]:
			if n.contains(str(kw)):
				return state
	return ""


## Filename -> location id ("" when the name carries no biome).
static func location_of(file_name: String) -> String:
	var n := file_name.to_lower()
	for loc in LOCATION_KEYWORDS.keys():
		for kw in LOCATION_KEYWORDS[loc]:
			if n.contains(str(kw)):
				return str(loc)
	return ""


func library() -> Dictionary:
	return _library


func states_with_music() -> Array:
	var out: Array = []
	for state in _library.keys():
		if _has_tracks(str(state)):
			out.append(str(state))
	return out


func _has_tracks(state: String) -> bool:
	if not _library.has(state):
		return false
	var bucket: Dictionary = _library[state]
	for key in bucket.keys():
		var list: Array = bucket[key]
		if list.size() > 0:
			return true
	return false


## Best track for a state, preferring the requested location, never repeating
## the previous track when an alternative exists.
func pick_track(state: String, loc: String = "") -> Variant:
	if not _has_tracks(state):
		return ""
	var bucket: Dictionary = _library[state]
	var pool: Array = []
	if loc != "" and bucket.has(loc):
		pool = (bucket[loc] as Array).duplicate()
	if pool.is_empty() and bucket.has("*"):
		pool = (bucket["*"] as Array).duplicate()
	if pool.is_empty():
		for key in bucket.keys():
			pool.append_array(bucket[key])
	if pool.is_empty():
		return ""
	if pool.size() > 1:
		var previous := str(_last_track.get(state, ""))
		var filtered: Array = []
		for p in pool:
			if str(p) != previous:
				filtered.append(p)
		if not filtered.is_empty():
			pool = filtered
	return pool[randi() % pool.size()]


func track_for(state: String, loc: String = "") -> Variant:
	return pick_track(state, loc)


# =================================================================== playing

func current_state() -> String:
	return _state


func current_track() -> String:
	return _track


## Switches the soundtrack. `opts`: {loc: String, force: bool}.
func play_state(state: String, opts: Dictionary = {}) -> void:
	if state == LUDUS:
		state = MENU
	if state == SHOP:
		opts = opts.duplicate()
		if not opts.has("loc"):
			opts["loc"] = ""
	if not _unlocked:
		_pending = {"state": state, "opts": opts}
		return
	var force := bool(opts.get("force", false))
	var loc := str(opts.get("loc", ""))
	# a boss theme is only interrupted by a jingle or a force
	if _state == BOSS and state == COMBAT and not force:
		return
	if _state == BOSS and state == INTERMISSION and not force:
		return
	if state == _state and not force:
		return
	var path: Variant = pick_track(state, loc)
	if path == null or (path is String and str(path) == ""):
		# no track on disk for this state: keep whatever is playing but record
		# the intent, so dropping files in later "just works" on the next run
		_state = state
		return
	if path is String and str(path) == _track and not force:
		_state = state
		return
	_last_track[state] = path
	_state = state
	_track = str(path) if not (path is AudioStream) else "stream:" + str(state)
	_start_track(path, state)


func _start_track(entry: Variant, state: String) -> void:
	var stream: AudioStream = null
	if entry is AudioStream:
		stream = entry as AudioStream
	else:
		stream = load(str(entry))
	if stream == null:
		return
	set_loop(stream, not JINGLES.has(state))
	var incoming: AudioStreamPlayer = _players[1 - _active]
	var outgoing: AudioStreamPlayer = _players[_active]
	incoming.stream = stream
	incoming.volume_db = SILENT_DB
	incoming.play()
	_tween_volume(incoming, JINGLE_DB if JINGLES.has(state) else BED_DB + (DUCK_DB if _ducked else 0.0), FADE)
	if outgoing.playing:
		_tween_volume(outgoing, SILENT_DB, FADE)
		var stopper := get_tree().create_timer(FADE + 0.05)
		stopper.timeout.connect(func():
			if outgoing != _players[_active] and outgoing.volume_db <= SILENT_DB + 1.0:
				outgoing.stop())
	_active = 1 - _active


## Import settings may say `loop=false`; the director decides. Beds loop,
## jingles don't.
static func set_loop(stream: AudioStream, loop: bool) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = loop
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = loop
	elif stream is AudioStreamWAV:
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED


func _tween_volume(player: AudioStreamPlayer, target_db: float, seconds: float) -> void:
	if _volume_tween != null and _volume_tween.is_valid():
		_volume_tween.kill()
	_volume_tween = create_tween()
	_volume_tween.set_parallel(true)
	_volume_tween.set_ease(Tween.EASE_IN_OUT)
	_volume_tween.tween_property(player, "volume_db", target_db, seconds)
	_volume_tween.set_process_mode(Tween.TWEEN_PROCESS_IDLE)
	for other in _players:
		if other != player and other.playing and other.volume_db > SILENT_DB + 1.0:
			_volume_tween.tween_property(other, "volume_db", SILENT_DB, seconds)


func stop_music() -> void:
	for p in _players:
		p.stop()
		p.volume_db = SILENT_DB
	_state = ""
	_track = ""


# ===================================================================== tests

## Used only by the headless smoke test: inject a fake library so the crossfade
## machinery can be exercised without shipping audio files.
func override_catalog(cat: Dictionary) -> void:
	_override = cat.duplicate(true)
	scan_library()


func debug_active_player() -> AudioStreamPlayer:
	return _players[_active]


func debug_players() -> Array:
	return _players
