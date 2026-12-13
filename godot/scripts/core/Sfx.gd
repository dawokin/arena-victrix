extends Node
## SFX manager for Arena Victrix: loads 13 dry OGG effects from
## res://assets/audio/sfx/ and plays them through a pool of 14 AudioStreamPlayers
## on the "SFX" bus with slight pitch randomization.

const SFX_DIR := "res://assets/audio/sfx"
const POOL_SIZE := 14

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

var _pool: Array[AudioStreamPlayer] = []
var _next: int = 0
var _cache: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_sfx_bus()
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.name = "SfxPlayer" + str(i)
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	_load_library()
	apply_volume()


func _ensure_sfx_bus() -> void:
	if AudioServer.get_bus_index("SFX") < 0:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, "SFX")
		AudioServer.set_bus_send(idx, "Master")


func apply_volume() -> void:
	var bus_idx := AudioServer.get_bus_index("SFX")
	if bus_idx < 0:
		return
	var v: float = clampf(float(Save.get_setting("volume", 80)) / 100.0, 0.0, 1.0)
	AudioServer.set_bus_volume_db(bus_idx, -80.0 if v <= 0.001 else linear_to_db(v))


func set_crowd(_level: float) -> void:
	pass


func _load_library() -> void:
	_cache.clear()
	for id in TRACKS:
		var path := "%s/%s.ogg" % [SFX_DIR, id]
		var stream: AudioStream = load(path)
		if stream != null:
			if stream is AudioStreamOggVorbis:
				(stream as AudioStreamOggVorbis).loop = false
			_cache[id] = stream


func play(sfx_name: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var key := sfx_name
	if not _cache.has(key) and ALIASES.has(key):
		key = str(ALIASES[key])
	var stream: Variant = _cache.get(key, null)
	if stream == null or _pool.is_empty():
		return
	var p := _pool[_next]
	_next = (_next + 1) % POOL_SIZE
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = clampf(pitch * randf_range(0.94, 1.06), 0.5, 2.0)
	p.play()
