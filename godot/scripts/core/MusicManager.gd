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

## Манифест саундтрека. Каталог в PCK (экспорт, web, Android) не отдаёт сырые
## .ogg — DirAccess видит только ремапы, а иногда и вовсе ничего. Без этого
## списка библиотека в собранной игре пустая: play_state молча ничего не играет,
## и арена остаётся без музыки. Манифест сверяется с папкой в смоук-тесте.
const MANIFEST := [
	"Arena Defeat Stinger.ogg",
	"Arena Victory Fanfare.ogg",
	"Arena Victrix Boss.ogg",
	"Arena Victrix Combat (Phase 2 Remix - Take 2) 2.ogg",
	"Arena Victrix Combat.ogg",
	"Arena Victrix Prelude.ogg",
	"Barbarian Warlord Boss.ogg",
	"Boss Intro Stinger.ogg",
	"Desert Warlord Boss.ogg",
	"Exotic Beast Hunt.ogg",
	"Final Colossus Boss.ogg",
	"Imperial Palace Duel.ogg",
	"Noble Roman Hero.ogg",
	"Nocturnal Ancient Ruins.ogg",
	"Nordic Frost Boss.ogg",
	"Roman Catacombs.ogg",
	"Roman Naval Battle.ogg",
	"Tavern Mud-Pit Brawl.ogg",
	"Training Courtyard.ogg",
]

const FADE := 1.25           # crossfade seconds (1.0 - 1.5 as specified)
const BED_DB := -7.0         # beds sit under the SFX
const JINGLE_DB := -4.0
const SILENT_DB := -60.0
const DUCK_DB := -9.0

## Перечисление для тех, кто предпочитает `MusicManager.State.MENU` строкам.
enum State { MENU, LUDUS, INTERMISSION, SHOP, COMBAT, BOSS, VICTORY, DEFEAT, STINGER }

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
## Short cues played over a bed (boss entrance). Kept out of the rotation.
const STINGER := "STINGER"

## Explicit mapping for the shipped soundtrack. Keys are normalised file names
## (lowercase, no extension, single spaces). Checked before the keywords below,
## so a title that reads like another state ("Roman Naval Battle") still lands
## where it belongs.
const EXPLICIT := {
	"arena victrix prelude": MENU,
	"noble roman hero": MENU,
	"training courtyard": LUDUS,
	"tavern mud-pit brawl": COMBAT,
	"arena victrix combat": COMBAT,
	"arena victrix combat (phase 2 remix - take 2) 2": COMBAT,
	"roman naval battle": COMBAT,
	"imperial palace duel": COMBAT,
	"exotic beast hunt": COMBAT,
	"arena victrix boss": BOSS,
	"boss intro stinger": STINGER,
	"barbarian warlord boss": BOSS,
	"desert warlord boss": BOSS,
	"nordic frost boss": BOSS,
	"final colossus boss": BOSS,
	"nocturnal ancient ruins": INTERMISSION,
	"roman catacombs": INTERMISSION,
	"arena victory fanfare": VICTORY,
	"arena defeat stinger": DEFEAT,
}

## Explicit biome per track (empty = plays anywhere, "colosseum" etc. = only
## inside that arena, falling back to the global pool when it is empty).
const EXPLICIT_LOCATION := {
	"noble roman hero": "colosseum",
	"arena victrix combat (phase 2 remix - take 2) 2": "colosseum",
	"roman naval battle": "colosseum",
	"imperial palace duel": "colosseum",
	"roman catacombs": "colosseum",
	"final colossus boss": "colosseum",
	"exotic beast hunt": "carthage",
	"desert warlord boss": "carthage",
	"barbarian warlord boss": "germania",
	"nordic frost boss": "frost",
}

## Filename keywords per state, checked top-down (first hit wins, so BOSS is
## tested before COMBAT and VICTORY before MENU). Matching is word-based, so
## "colosseum" can never trip the "loss" keyword.
const STATE_KEYWORDS := [
	[BOSS, ["boss", "tyrant", "colossus", "warlord", "chief", "jarl", "wrath", "epic", "champion"]],
	[STINGER, ["intro", "stinger", "fanfare short", "cue"]],
	[VICTORY, ["victory", "win", "triumph", "fanfare", "glory", "побед"]],
	[DEFEAT, ["defeat", "loss", "lose", "death", "tragic", "lament", "requiem", "пораж"]],
	[SHOP, ["shop", "draft", "upgrade", "boon", "лавк", "выбор"]],
	[INTERMISSION, ["intermission", "rest", "calm", "ambient", "peace", "prep", "reprieve", "ruins", "catacombs", "передыш"]],
	[MENU, ["menu", "main", "lobby", "title", "home", "prelude", "hero", "меню"]],
	[LUDUS, ["ludus", "training", "courtyard", "barracks", "hub", "лудус", "трениров"]],
	[COMBAT, ["combat", "battle", "fight", "arena", "clash", "wave", "brawl", "duel", "hunt", "бой"]],
]

## Filename keywords per location, used to prefer a thematic track for an arena.
const LOCATION_KEYWORDS := {
	"colosseum": ["colosseum", "coliseum", "rome", "roman", "spqr", "palace", "imperial"],
	"carthage": ["carthage", "desert", "dune", "sand", "punic", "beast"],
	"germania": ["germania", "storm", "forest", "thunder", "barbarian", "german"],
	"frost": ["frost", "ice", "snow", "nordic", "winter"],
	"ash": ["ash", "ember", "cinder", "volcano", "lava", "colossus"],
}

var _players: Array[AudioStreamPlayer] = []
var _stinger_player: AudioStreamPlayer = null
var _stingers: Array = []
var _active: int = 0
## One tween per player. The old single `_volume_tween` was killed by the very
## next call, so starting a track and then fading the outgoing one cancelled the
## incoming fade and left the new bed stuck at -60 dB: audible silence.
var _volume_tweens: Dictionary = {}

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
var _manifest_used: bool = false
## Диагностика: `[MUSIC] ...` на каждую смену трека (временно, как просили).
var debug_log: bool = true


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
	_stinger_player = AudioStreamPlayer.new()
	_stinger_player.name = "MusicStinger"
	_stinger_player.bus = "Music"
	_stinger_player.volume_db = SILENT_DB
	_stinger_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_stinger_player)
	_music_volume = sanitise_volume(Save.get_setting("music_volume", 70))
	_sfx_volume = sanitise_volume(Save.get_setting("volume", 80))
	apply_volumes()
	scan_library()
	if OS.has_feature("web"):
		_unlocked = false
	# the lobby is the first screen, so start there; combat/menu states take over.
	# `force` so a boot that lands on the very same state still gets a bed.
	call_deferred("play_state", MENU, {"silent_ok": true, "force": true})
	var guard := get_tree().create_timer(FADE + 1.0)
	guard.timeout.connect(ensure_audible)
	report_library()


func _log(msg: String) -> void:
	if debug_log:
		print("[MUSIC] " + msg)


## Что легло в библиотеку и на какой громкости играют шина и голоса.
func report_library() -> void:
	var states: Array = _library.keys()
	states.sort()
	var counts: Array = []
	for s in states:
		counts.append("%s=%d" % [str(s), (counts_for(s) as Array).size()])
	print("[MUSIC] library states=%s stingers=%d source=%s" % [
		str(counts), _stingers.size(), "manifest" if _manifest_used else "disk",
	])
	print("[MUSIC] bus 'Music' %.2f dB, bed %.1f dB, fade %.2f s, state=%s track=%s" % [
		AudioServer.get_bus_volume_db(_music_bus) if _music_bus >= 0 else -80.0,
		BED_DB, FADE, _state, _track.get_file(),
	])


## Сколько треков лежит в состоянии (учитывая локальные бакеты).
func counts_for(state: String) -> Array:
	var out: Array = []
	if not _library.has(state):
		return out
	var bucket: Dictionary = _library[state]
	for key in bucket.keys():
		for p in bucket[key]:
			if not out.has(p):
				out.append(p)
	return out


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch:
		unlock_audio()
		ensure_audible()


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
	if _music_bus >= 0:
		AudioServer.set_bus_volume_db(_music_bus, -80.0 if mv <= 0.001 else linear_to_db(mv))
	# шиной SFX владеет SFXManager: он читает тот же ползунок «Звуки»
	var sfx := get_node_or_null("/root/SFXManager")
	if sfx != null and sfx.has_method("apply_volume"):
		sfx.apply_volume()
	elif _sfx_bus >= 0:
		var sv: float = clampf(_sfx_volume / 100.0, 0.0, 1.0)
		AudioServer.set_bus_volume_db(_sfx_bus, -80.0 if sv <= 0.001 else linear_to_db(sv))


## Имя состояния по значению enum State (для отчётов и тестов).
func state_name(state: int) -> String:
	match state:
		State.MENU:
			return MENU
		State.LUDUS:
			return LUDUS
		State.INTERMISSION:
			return INTERMISSION
		State.SHOP:
			return SHOP
		State.COMBAT:
			return COMBAT
		State.BOSS:
			return BOSS
		State.VICTORY:
			return VICTORY
		State.DEFEAT:
			return DEFEAT
		State.STINGER:
			return STINGER
	return MENU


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
	_stingers = []
	_manifest_used = false
	if not _override.is_empty():
		_library = _override.duplicate(true)
		return _library
	var files: PackedStringArray = []
	if DirAccess.dir_exists_absolute(MUSIC_DIR):
		files = DirAccess.get_files_at(MUSIC_DIR)
	# Имя файла в каталоге: в редакторе это «X.ogg» (+ «X.ogg.import»), в
	# собранной игре — только ремап «X.ogg.remap». Снимаем оба суффикса.
	var names: Array = []
	for raw in files:
		var f := str(raw)
		if f.ends_with(".remap"):
			f = f.substr(0, f.length() - 6)
		if f.ends_with(".import"):
			f = f.substr(0, f.length() - 7)
		if not f.to_lower().ends_with(".ogg"):
			continue
		if not names.has(f):
			names.append(f)
	if names.is_empty():
		# каталог недоступен (PCK, web, урезанная сборка) — берём манифест:
		# load() сам разрешит путь через ремап импортированного ресурса.
		_manifest_used = true
		names = MANIFEST.duplicate()
	for raw_name in names:
		var f := str(raw_name)
		var path := MUSIC_DIR + "/" + f
		var state := classify(f)
		if state == "":
			continue
		if state == STINGER:
			_stingers.append(path)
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
		var from_state: String = MENU if state == LUDUS else INTERMISSION
		if not _has_key(state) and _has_key(from_state):
			_library[state] = _library[from_state]
	return _library


func _has_key(state: String) -> bool:
	if not _library.has(state):
		return false
	return not (_library[state] as Dictionary).is_empty()


## Filename -> state. Public so the smoke test can assert the mapping and so
## `tools/FixMusicImports.gd` can reuse it.
static func classify(file_name: String) -> String:
	var key := normalise(file_name)
	if EXPLICIT.has(key):
		return str(EXPLICIT[key])
	var words := key.split(" ", false)
	for entry in STATE_KEYWORDS:
		var state: String = entry[0]
		for kw in entry[1]:
			if _words_match(words, key, str(kw)):
				return state
	return ""


## Filename -> location id ("" when the name carries no biome).
static func location_of(file_name: String) -> String:
	var key := normalise(file_name)
	if EXPLICIT_LOCATION.has(key):
		return str(EXPLICIT_LOCATION[key])
	var words := key.split(" ", false)
	for loc in LOCATION_KEYWORDS.keys():
		for kw in LOCATION_KEYWORDS[loc]:
			if _words_match(words, key, str(kw)):
				return str(loc)
	return ""


## Lowercase, drop the extension, and turn every non letter/digit into a single
## space, so "Arena_Victrix-Combat (Take 2).ogg" reads as "arena victrix combat
## take 2".
static func normalise(file_name: String) -> String:
	var n := file_name.to_lower()
	var dot := n.rfind(".ogg")
	if dot > 0:
		n = n.substr(0, dot)
	var out := ""
	for i in n.length():
		var c := n[i]
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or (c >= "а" and c <= "я") or c == "ё":
			out += c
		else:
			out += " "
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out.strip_edges()


## A keyword matches a whole word, a word that starts with it ("bossfight"),
## or — for keywords of 5+ letters — any word that contains it.
static func _words_match(words: PackedStringArray, key: String, keyword: String) -> bool:
	var kw_words := keyword.split(" ", false)
	if kw_words.size() > 1:
		return key.contains(keyword)
	for w in words:
		if w == keyword or w.begins_with(keyword):
			return true
		if keyword.length() >= 5 and w.contains(keyword):
			return true
	return false


func library() -> Dictionary:
	return _library


func states_with_music() -> Array:
	var out: Array = []
	for state in _library.keys():
		if _has_tracks(str(state)):
			out.append(str(state))
	return out


func _has_tracks(state: String) -> bool:
	if state == STINGER or not _library.has(state):
		return false
	var bucket: Dictionary = _library[state]
	for key in bucket.keys():
		var list: Array = bucket[key]
		if list.size() > 0:
			return true
	return false


### Best track for a state, preferring the requested location, never repeating
## the previously played track when an alternative exists. `avoid` lets callers
## (and the smoke test) chain picks without touching playback state.
func pick_track(state: String, loc: String = "", avoid: String = "") -> Variant:
	if not _has_tracks(state):
		return ""
	var bucket: Dictionary = _library[state]
	var pool: Array = []
	if loc != "" and bucket.has(loc):
		pool = (bucket[loc] as Array).duplicate()
	# the location's own tracks lead, the global ones still fill the rotation
	if bucket.has("*"):
		for p in bucket["*"]:
			if not pool.has(p):
				pool.append(p)
	if pool.is_empty():
		for key in bucket.keys():
			pool.append_array(bucket[key])
	if pool.is_empty():
		return ""
	if pool.size() > 1:
		var previous: String = avoid
		if previous == "":
			previous = str(_last_track.get(state, ""))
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
		_log("play_state %s ignored: boss bed still holds (pass force to override)" % state)
		return
	if _state == BOSS and state == INTERMISSION and not force:
		_log("play_state %s ignored: boss bed still holds" % state)
		return
	if state == _state and not force and not _players.is_empty() and _players[_active].playing:
		_log("play_state %s: already playing %s" % [state, _track.get_file()])
		return
	var path: Variant = pick_track(state, loc)
	if path == null or (path is String and str(path) == ""):
		# no track on disk for this state: keep whatever is playing but record
		# the intent, so dropping files in later "just works" on the next run
		_log("play_state %s (loc=%s): NO TRACK for this state — library has %d states, source=%s" % [
			state, loc, _library.size(), "manifest" if _manifest_used else "disk",
		])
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
		_log("_start_track %s: stream failed to load (%s)" % [state, str(entry)])
		return
	set_loop(stream, not JINGLES.has(state))
	var target_db: float = JINGLE_DB if JINGLES.has(state) else BED_DB + (DUCK_DB if _ducked else 0.0)
	var incoming: AudioStreamPlayer = _players[1 - _active]
	var outgoing: AudioStreamPlayer = _players[_active]
	incoming.stream = stream
	incoming.volume_db = SILENT_DB
	incoming.play()
	_tween_volume(incoming, target_db, FADE)
	_log("state=%s track=%s bus_db=%.2f bed_target=%.1f played=%s loop=%s" % [
		state, str(entry).get_file(), AudioServer.get_bus_volume_db(_music_bus) if _music_bus >= 0 else -80.0,
		target_db, str(incoming.playing), str(stream is AudioStreamOggVorbis and (stream as AudioStreamOggVorbis).loop),
	])
	# сторож кроссфейда: если твин убит (смена сцены, пауза, второй трек в том
	# же кадре) голос остаётся у −60 дБ — играет, но не слышен. Поднимаем вручную.
	var watchdog := get_tree().create_timer(FADE + 0.15)
	watchdog.timeout.connect(func():
		if incoming == _players[_active] and incoming.playing and incoming.volume_db <= SILENT_DB + 3.0:
			incoming.volume_db = target_db
			_log("watchdog: %s lifted %.1f -> %.1f dB" % [state, SILENT_DB, target_db]))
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
	if player == null:
		return
	var previous: Tween = _volume_tweens.get(player, null)
	if previous != null and previous.is_valid():
		previous.kill()
	var tw := create_tween()
	tw.set_ease(Tween.EASE_IN_OUT)
	tw.set_process_mode(Tween.TWEEN_PROCESS_IDLE)
	tw.tween_property(player, "volume_db", target_db, seconds)
	_volume_tweens[player] = tw


## A bed that should be audible but is not (a stalled tween, a paused tree, an
## old save with the slider at 0.7 %) is restarted instead of staying silent.
func ensure_audible() -> bool:
	if _state == "" or _music_volume <= 0.5:
		return false
	if _players.is_empty():
		return false
	var p: AudioStreamPlayer = _players[_active]
	if p.stream == null:
		return false
	if p.playing and p.volume_db > SILENT_DB + 6.0:
		return false
	if not p.playing:
		p.play()
	p.volume_db = JINGLE_DB if JINGLES.has(_state) else BED_DB
	_log("ensure_audible: %s restarted at %.1f dB" % [_state, p.volume_db])
	return true


## Older saves kept the slider as a 0..1 fraction; 0.7 read as 0.7 % and the
## whole soundtrack was inaudible. Anything in (0, 1] is treated as a fraction.
static func sanitise_volume(raw: Variant) -> float:
	var v := float(raw)
	if v > 0.0 and v <= 1.001:
		v *= 100.0
	return clampf(v, 0.0, 100.0)


## Short one-shot cue over the bed (boss entrance). Never loops, and it does
## not disturb the crossfade pair.
func play_stinger(kind: String = "") -> bool:
	if _stingers.is_empty():
		return false
	var path := ""
	if kind == "":
		path = str(_stingers[0])
	else:
		for p in _stingers:
			if str(p).to_lower().contains(kind.to_lower()):
				path = str(p)
				break
		if path == "":
			path = str(_stingers[0])
	var stream: AudioStream = load(path)
	if stream == null:
		return false
	set_loop(stream, false)
	_stinger_player.stream = stream
	_stinger_player.volume_db = JINGLE_DB
	_stinger_player.play()
	return true


func stingers() -> Array:
	return _stingers.duplicate()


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


func debug_manifest_used() -> bool:
	return _manifest_used


func debug_bed_db() -> float:
	return BED_DB


func debug_silent_db() -> float:
	return SILENT_DB


func debug_fade() -> float:
	return FADE
