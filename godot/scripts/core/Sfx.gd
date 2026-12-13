extends Node
## Fully procedural audio: every sound is synthesised at startup, so the project
## ships with no binary audio assets. Keeps the repo small and avoids licence issues.

const RATE := 22050
const POOL_SIZE := 14

var _pool: Array[AudioStreamPlayer] = []
var _next: int = 0
var _cache: Dictionary = {}
var _ambient: AudioStreamPlayer
var _crowd_level: float = 0.35


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL_SIZE:
		var p = AudioStreamPlayer.new()
		p.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
		add_child(p)
		_pool.append(p)
	_ambient = AudioStreamPlayer.new()
	_ambient.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	_ambient.volume_db = -80.0
	add_child(_ambient)
	_build_library()
	apply_volume()
	_ambient.stream = _cache.get("crowd", null)
	if _ambient.stream != null:
		_ambient.play()


func apply_volume() -> void:
	# the SFX slider owns the "volume" key (kept for save compatibility);
	# MusicManager owns the Music bus
	var v = float(Save.get_setting("volume", 80)) / 100.0
	v = clampf(v, 0.0, 1.0)
	var bus: int = AudioServer.get_bus_index("SFX")
	if bus < 0:
		bus = 0
	if v <= 0.001:
		AudioServer.set_bus_volume_db(bus, -80.0)
	else:
		AudioServer.set_bus_volume_db(bus, linear_to_db(v))


func set_crowd(level: float) -> void:
	_crowd_level = clampf(level, 0.0, 1.0)
	if _ambient == null:
		return
	var db = lerpf(-34.0, -12.0, _crowd_level)
	_ambient.volume_db = db


func play(name: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var stream: Variant = _cache.get(name, null)
	if stream == null:
		return
	var p = _pool[_next]
	_next = (_next + 1) % POOL_SIZE
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = clampf(pitch, 0.5, 2.0)
	p.play()


# ---------------------------------------------------------------- synthesis

func _wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var data = PackedByteArray()
	var n = samples.size()
	data.resize(n * 2)
	for i in n:
		var s = clampf(samples[i], -1.0, 1.0)
		data.encode_s16(i * 2, int(round(s * 30000.0)))
	var w = AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = n
	return w


func _noise_fill(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	for i in buf.size():
		buf[i] = rng.randf_range(-1.0, 1.0)


func _burst(dur: float, decay: float, lowpass: float, amp: float) -> PackedFloat32Array:
	var n = int(RATE * dur)
	var buf = PackedFloat32Array()
	buf.resize(n)
	var rng = RandomNumberGenerator.new()
	rng.seed = 1337 + int(dur * 1000.0)
	_noise_fill(buf, rng)
	var prev = 0.0
	for i in n:
		var t = float(i) / RATE
		var env = exp(-t / decay)
		var attack = minf(1.0, t / 0.004)
		prev = lerpf(prev, buf[i], lowpass)
		buf[i] = prev * env * attack * amp
	return buf


func _tone(dur: float, f0: float, f1: float, decay: float, amp: float, kind: int = 0) -> PackedFloat32Array:
	var n = int(RATE * dur)
	var buf = PackedFloat32Array()
	buf.resize(n)
	var phase = 0.0
	for i in n:
		var t = float(i) / RATE
		var k = t / maxf(dur, 0.0001)
		var f = lerpf(f0, f1, k)
		phase += TAU * f / RATE
		var s = sin(phase)
		if kind == 1:
			s = signf(s) * 0.7
		elif kind == 2:
			s = (fmod(phase, TAU) / TAU) * 2.0 - 1.0
		var env = exp(-t / decay) * minf(1.0, t / 0.003)
		buf[i] = s * env * amp
	return buf


func _mix(a: PackedFloat32Array, b: PackedFloat32Array, offset: int = 0, gain: float = 1.0) -> PackedFloat32Array:
	var n = maxi(a.size(), b.size() + offset)
	var out = PackedFloat32Array()
	out.resize(n)
	for i in n:
		var v = 0.0
		if i < a.size():
			v += a[i]
		if i - offset >= 0 and i - offset < b.size():
			v += b[i - offset] * gain
		out[i] = v
	return out


func _seq(parts: Array) -> PackedFloat32Array:
	## parts: Array of PackedFloat32Array played one after another.
	var total = 0
	for p in parts:
		total += (p as PackedFloat32Array).size()
	var out = PackedFloat32Array()
	out.resize(total)
	var at = 0
	for p in parts:
		var arr: PackedFloat32Array = p
		for i in arr.size():
			out[at + i] = arr[i]
		at += arr.size()
	return out


func _build_library() -> void:
	# Melee swing: filtered noise whoosh.
	_cache["swing"] = _wav(_burst(0.16, 0.05, 0.18, 0.55))
	# Flesh hit: thud + short noise.
	var thud = _mix(_tone(0.2, 130.0, 55.0, 0.07, 0.7), _burst(0.09, 0.03, 0.3, 0.5))
	_cache["hit"] = _wav(thud)
	# Metal on shield.
	var metal = _mix(_tone(0.32, 1750.0, 1620.0, 0.09, 0.3),
			_mix(_tone(0.28, 2650.0, 2500.0, 0.07, 0.22), _burst(0.05, 0.02, 0.5, 0.35)))
	_cache["metal"] = _wav(metal)
	# Parry: brighter, longer ring.
	var parry = _mix(_tone(0.55, 2400.0, 2200.0, 0.13, 0.3),
			_mix(_tone(0.5, 3300.0, 3100.0, 0.1, 0.2), _burst(0.06, 0.02, 0.6, 0.4)))
	_cache["parry"] = _wav(parry)
	# Player hurt grunt.
	var hurt = _mix(_tone(0.22, 210.0, 120.0, 0.08, 0.4, 2), _burst(0.12, 0.04, 0.25, 0.35))
	_cache["hurt"] = _wav(hurt)
	# Death rattle.
	var death = _mix(_tone(0.62, 240.0, 52.0, 0.2, 0.42, 2), _burst(0.3, 0.1, 0.15, 0.25), int(RATE * 0.05))
	_cache["death"] = _wav(death)
	# Bow release.
	_cache["bow"] = _wav(_mix(_tone(0.16, 780.0, 260.0, 0.05, 0.35), _burst(0.04, 0.02, 0.5, 0.3)))
	# Explosion.
	_cache["boom"] = _wav(_mix(_tone(0.55, 90.0, 40.0, 0.16, 0.55), _burst(0.45, 0.14, 0.12, 0.65)))
	# Level up: rising arpeggio.
	var a1 = _tone(0.11, 523.0, 523.0, 0.09, 0.32)
	var a2 = _tone(0.11, 659.0, 659.0, 0.09, 0.32)
	var a3 = _tone(0.11, 784.0, 784.0, 0.09, 0.32)
	var a4 = _tone(0.3, 1046.0, 1046.0, 0.2, 0.3)
	_cache["levelup"] = _wav(_seq([a1, a2, a3, a4]))
	# Coins.
	var c1 = _tone(0.09, 1568.0, 1568.0, 0.05, 0.22)
	var c2 = _tone(0.18, 2093.0, 2093.0, 0.09, 0.18)
	_cache["coin"] = _wav(_seq([c1, c2]))
	# UI click.
	_cache["click"] = _wav(_tone(0.05, 1150.0, 900.0, 0.015, 0.22))
	# Denied.
	_cache["deny"] = _wav(_tone(0.13, 165.0, 140.0, 0.06, 0.3, 1))
	# Berserk roar.
	var roar = _mix(_tone(0.9, 120.0, 78.0, 0.45, 0.35, 2), _burst(0.9, 0.4, 0.08, 0.5))
	_cache["berserk"] = _wav(roar)
	# Wave horn.
	var horn = _mix(_tone(0.75, 174.0, 172.0, 0.5, 0.3, 2), _tone(0.75, 261.0, 259.0, 0.5, 0.18, 2))
	_cache["horn"] = _wav(horn)
	# Crowd ambience: 4 s looping filtered noise with slow swells.
	var n = int(RATE * 4.0)
	var crowd = PackedFloat32Array()
	crowd.resize(n)
	var rng = RandomNumberGenerator.new()
	rng.seed = 90210
	var lp = 0.0
	var lp2 = 0.0
	for i in n:
		var t = float(i) / RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.06)
		lp2 = lerpf(lp2, lp, 0.15)
		var swell = 0.55 + 0.45 * sin(t * 1.7) * sin(t * 0.63 + 1.2)
		crowd[i] = lp2 * swell * 1.6
	_cache["crowd"] = _wav(crowd, true)
