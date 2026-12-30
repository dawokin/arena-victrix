extends Node3D
## Lightweight VFX: floating damage numbers, tags, blood quads, rings, dust.
## Everything is pooled-by-array and freed when its life runs out.

const MAX_ITEMS := 320

var items: Array = []
## `enabled` — мир: пыль, кольца, искры, дуги, следы. `numbers` — только цифры
## урона. Раньше это был один флаг, и выключение цифр гасило весь бой.
var enabled: bool = true
var numbers: bool = true
## Призраки рывка живут отдельно от пула `items`: у них своя жизнь и своя копия
## модели, а не плоский эффект.
var ghosts: Array = []
## Blood decals are not pooled with `items`: they lie on the sand for a while
## instead of fading in a fraction of a second.
const MAX_DECALS := 40
const DECAL_LIFE := 16.0
var decals: Array = []
## Round 20: battle traces that outlive the fight — drag grooves and dents in
## the sand. Long-lived and capped, so a long wave still runs at frame rate.
const MAX_SCARS := 26
const SCAR_LIFE := 24.0
var scars: Array = []
## Round 24 — the decal LADDER. Everything that lies on the sand is alpha
## blended, and alpha surfaces do not write depth: without an explicit order
## two overlapping decals are drawn in whatever order the renderer likes and the
## sand "boils". One band per layer, 2 mm apart, each with its own
## `render_priority` so the sort is deterministic.
##
## Round 37 — the ladder moved to `ArenaLayers.gd`, which is now the single
## source of truth for every flat layer of the arena (markings, traces, hazards,
## contact shadows, markers, auras, telegraphs). The values here are the FX
## bands copied from it: blood and scars above the trace pool (0.020…0.0258),
## below the hazard zones (0.030). `SmokeTest` compares both tables and fails on
## drift, so they cannot diverge silently.
const Y_BLOOD := 0.0272
const Y_SCAR := 0.0278
const Y_GLOW := 0.0280
const Y_NET := 0.0284
const Y_SHADOW := 0.0325
const Y_ARC := 0.035
const Y_TELEGRAPH := 0.055
const Y_RING := 0.090
const PRIO_BLOOD := 10
const PRIO_SCAR := 11
const PRIO_GLOW := 13
const PRIO_NET := 14
const PRIO_SHADOW := 24
const PRIO_ARC := 30
const PRIO_TELEGRAPH := 40
const PRIO_RING := 50


func _process(delta: float) -> void:
	_tick_decals(delta)
	_tick_scars(delta)
	var i = items.size() - 1
	while i >= 0:
		var it: Dictionary = items[i]
		var node = it.get("node", null)
		if node == null or not is_instance_valid(node):
			items.remove_at(i)
			i -= 1
			continue
		var life = float(it["life"]) - delta
		it["life"] = life
		var max_life = maxf(float(it["max"]), 0.001)
		var kind = str(it["kind"])
		if kind == "label":
			node.position.y += float(it["rise"]) * delta
			node.modulate.a = clampf(life / max_life, 0.0, 1.0)
		elif kind == "ring":
			var t = 1.0 - clampf(life / max_life, 0.0, 1.0)
			var sc = lerpf(0.2, 1.0, ease(t, 0.35))
			var flat: float = float(it.get("flat", 0.35))
			node.scale = Vector3(sc, flat * sc, sc)
			var mat: StandardMaterial3D = it.get("mat", null)
			if mat != null:
				var c: Color = it["color"]
				c.a = clampf(life / max_life, 0.0, 1.0) * 0.75
				mat.albedo_color = c
		elif kind == "ember":
			node.position += it["vel"] * delta
			var emat: StandardMaterial3D = it.get("mat", null)
			if emat != null:
				var ec: Color = it["color"]
				ec.a = clampf(life / max_life, 0.0, 1.0)
				emat.albedo_color = ec
		elif kind == "flat":
			# Round 35: шлейфы, лучи, трещины и сети — плоские разовые эффекты.
			# Они не летят и не падают: живут свою жизнь и гаснут, а «grow»
			# позволяет кольцу разойтись по песку.
			var g: float = float(it.get("grow", 0.0))
			if g > 0.0:
				var kt: float = 1.0 - clampf(life / max_life, 0.0, 1.0)
				node.scale = Vector3.ONE * lerpf(1.0, 1.0 + g, ease(kt, 0.4))
			var fmat: StandardMaterial3D = it.get("mat", null)
			if fmat != null:
				var fc: Color = it["color"]
				fc.a = clampf(life / max_life, 0.0, 1.0) * float(it.get("alpha", 1.0))
				fmat.albedo_color = fc
		elif kind == "quad":
			node.position += it["vel"] * delta
			it["vel"] = (it["vel"] as Vector3) + Vector3(0, -14.0 * delta, 0)
			var mat2: StandardMaterial3D = it.get("mat", null)
			if mat2 != null:
				var c2: Color = it["color"]
				c2.a = clampf(life / max_life, 0.0, 1.0)
				mat2.albedo_color = c2
		if life <= 0.0:
			node.queue_free()
			items.remove_at(i)
		i -= 1


## A dark splat painted on the sand. Cheap by design: one flat quad with the
## soft-dot alpha ramp, no decal projector and no extra pass over the floor.
func blood_decal(pos: Vector3, reach: float = 0.55) -> void:
	if not enabled:
		return
	var quad = QuadMesh.new()
	quad.size = Vector2(reach * 2.0, reach * 2.0)
	var mi = MeshInstance3D.new()
	mi.mesh = quad
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.34, 0.05, 0.04, 0.55)
	mat.albedo_texture = soft_dot()
	# плоский настил не пишет глубину: он не спорит ни с песком, ни с соседями
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.rotation_degrees = Vector3(-90.0, randf() * 360.0, 0.0)
	mat.render_priority = PRIO_BLOOD
	# высота фиксированная: случайный разброс снова сталкивал кляксы друг с другом
	mi.position = Vector3(
		pos.x + randf_range(-0.35, 0.35),
		Y_BLOOD,
		pos.z + randf_range(-0.35, 0.35))
	add_child(mi)
	decals.append({"node": mi, "life": DECAL_LIFE, "mat": mat})
	while decals.size() > MAX_DECALS:
		var old: Dictionary = decals.pop_front()
		var old_node = old.get("node", null)
		if old_node != null and is_instance_valid(old_node):
			old_node.queue_free()


## A long dark groove dragged through the sand: the trace a shield charge or a
## body thrown across the floor leaves behind.
func scar(pos: Vector3, dir: Vector3) -> void:
	if not enabled:
		return
	var quad = QuadMesh.new()
	quad.size = Vector2(randf_range(0.9, 1.5), randf_range(0.16, 0.26))
	var mi = MeshInstance3D.new()
	mi.mesh = quad
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.26, 0.18, 0.10, 0.5)
	mat.albedo_texture = soft_dot()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.001:
		flat = Vector3.FORWARD
	flat = flat.normalized()
	var yaw: float = atan2(-flat.z, flat.x)
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI / 2.0)
	mat.render_priority = PRIO_SCAR
	var spot := Vector3(
		pos.x + randf_range(-0.3, 0.3),
		Y_SCAR,
		pos.z + randf_range(-0.3, 0.3))
	mi.transform = Transform3D(b, spot)
	add_child(mi)
	scars.append({"node": mi, "life": SCAR_LIFE, "mat": mat})
	while scars.size() > MAX_SCARS:
		var old: Dictionary = scars.pop_front()
		var old_node = old.get("node", null)
		if old_node != null and is_instance_valid(old_node):
			old_node.queue_free()


func _tick_scars(delta: float) -> void:
	var i = scars.size() - 1
	while i >= 0:
		var d: Dictionary = scars[i]
		var node = d.get("node", null)
		if node == null or not is_instance_valid(node):
			scars.remove_at(i)
			i -= 1
			continue
		d["life"] = float(d["life"]) - delta
		if float(d["life"]) <= 0.0:
			node.queue_free()
			scars.remove_at(i)
		elif float(d["life"]) < 5.0:
			var mat: StandardMaterial3D = d.get("mat", null)
			if mat != null:
				mat.albedo_color = Color(0.26, 0.18, 0.10, 0.5 * clampf(float(d["life"]) / 5.0, 0.0, 1.0))
		i -= 1


## Embers drifting up off a brazier: three motes per call so the fires breathe
## without a real particle system on every brazier in the ring.
func embers(pos: Vector3) -> void:
	if not enabled:
		return
	var i = 0
	while i < 3:
		var quad = QuadMesh.new()
		quad.size = Vector2(0.08, 0.08)
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		var mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_texture = soft_dot()
		# two embers and one soft grey wisp of smoke above the coals
		var smoke: bool = i == 2
		var warm := Color(1.0, 0.58 + randf() * 0.2, 0.22, 0.85)
		if smoke:
			quad.size = Vector2(0.5, 0.5)
			warm = Color(0.42, 0.36, 0.31, 0.35)
		mat.albedo_color = warm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = pos + Vector3(randf_range(-0.35, 0.35), randf_range(-0.2, 0.4), randf_range(-0.35, 0.35))
		add_child(mi)
		var life := 1.0 + randf() * 0.6
		_push({
			"node": mi, "life": life, "max": life, "kind": "ember",
			"vel": Vector3(randf_range(-0.25, 0.25), 0.85 + randf() * 0.45, randf_range(-0.25, 0.25)),
			"color": warm, "mat": mat,
		})
		i += 1


func _tick_decals(delta: float) -> void:
	var i = decals.size() - 1
	while i >= 0:
		var d: Dictionary = decals[i]
		var node = d.get("node", null)
		if node == null or not is_instance_valid(node):
			decals.remove_at(i)
			i -= 1
			continue
		d["life"] = float(d["life"]) - delta
		if float(d["life"]) <= 0.0:
			node.queue_free()
			decals.remove_at(i)
		elif float(d["life"]) < 3.0:
			var mat: StandardMaterial3D = d.get("mat", null)
			if mat != null:
				mat.albedo_color = Color(0.34, 0.05, 0.04, 0.55 * clampf(float(d["life"]) / 3.0, 0.0, 1.0))
		i -= 1


## Round 51 — ПУЛ ИСКР. «Стена копий» бьёт шесть раз за полсекунды по всему
## конусу, и каждое попадание создавало новый `GPUParticles3D` с материалом,
## мешем и сигналом: полсотни систем за один такт вешали кадр на секунды.
## Теперь искры — ограниченный пул, который перезапускается на месте.
const SPARK_POOL := 24
var _sparks: Array = []


## Свободная искра из пула (или новая, пока пул не полон).
func _take_spark() -> GPUParticles3D:
	var now: int = Time.get_ticks_msec()
	for p_v in _sparks:
		var p: GPUParticles3D = p_v
		if is_instance_valid(p) and int(p.get_meta("busy_until", 0)) <= now:
			return p
	if _sparks.size() < SPARK_POOL:
		var fresh := _build_spark()
		_sparks.append(fresh)
		return fresh
	# пул полон и все заняты: забираем самый старый, а не создаём новый
	var oldest: GPUParticles3D = null
	var oldest_t := 0x7FFFFFFF
	for p_v in _sparks:
		var p: GPUParticles3D = p_v
		if not is_instance_valid(p):
			continue
		var until: int = int(p.get_meta("busy_until", 0))
		if until < oldest_t:
			oldest_t = until
			oldest = p
	return oldest if oldest != null else _build_spark()


func _build_spark() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Sparks"
	p.one_shot = true
	p.amount = 16
	p.lifetime = 0.34
	p.explosiveness = 1.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	var pm = ParticleProcessMaterial.new()
	pm.spread = 78.0
	pm.initial_velocity_min = 3.2
	pm.initial_velocity_max = 8.0
	pm.gravity = Vector3(0, -11.0, 0)
	pm.scale_min = 0.4
	pm.scale_max = 1.05
	pm.damping_min = 1.0
	pm.damping_max = 3.0
	p.process_material = pm
	var quad = QuadMesh.new()
	quad.size = Vector2(0.055, 0.055)
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = soft_dot()
	quad.material = mat
	p.draw_pass_1 = quad
	p.set_meta("mat", mat)
	p.set_meta("busy_until", 0)
	add_child(p)
	return p


## One-shot GPU sparks at the point of contact: bronze on bronze, with a hot
## gold core. The node is reused, never rebuilt.
func sparks(pos: Vector3, dir: Vector3, color: Color = Color("ffd27a")) -> void:
	if not enabled:
		return
	var p: GPUParticles3D = _take_spark()
	if p == null or not is_instance_valid(p):
		return
	var pm := p.process_material as ParticleProcessMaterial
	if pm != null:
		pm.direction = dir.normalized() if dir.length_squared() > 0.001 else Vector3.UP
		pm.color = color
	var mat_v = p.get_meta("mat", null)
	if mat_v is StandardMaterial3D:
		(mat_v as StandardMaterial3D).albedo_color = color
	p.global_position = pos
	p.set_meta("busy_until", Time.get_ticks_msec() + int((p.lifetime + 0.05) * 1000.0))
	p.restart()
	p.emitting = true


## A short spray of blood droplets in the direction of the blow.
func blood_burst(pos: Vector3, dir: Vector3) -> void:
	if not enabled:
		return
	var p = GPUParticles3D.new()
	p.name = "BloodBurst"
	p.one_shot = true
	p.amount = 18
	p.lifetime = 0.42
	p.explosiveness = 1.0
	p.position = pos
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm = ParticleProcessMaterial.new()
	pm.direction = dir.normalized() if dir.length_squared() > 0.001 else Vector3.UP
	pm.spread = 46.0
	pm.initial_velocity_min = 2.2
	pm.initial_velocity_max = 5.6
	pm.gravity = Vector3(0, -16.0, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	pm.color = Color(0.42, 0.06, 0.05)
	p.process_material = pm
	var quad = QuadMesh.new()
	quad.size = Vector2(0.075, 0.075)
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.42, 0.06, 0.05)
	mat.albedo_texture = soft_dot()
	quad.material = mat
	p.draw_pass_1 = quad
	add_child(p)
	p.emitting = true
	p.finished.connect(func() -> void:
		if is_instance_valid(p):
			p.queue_free())


func _push(item: Dictionary) -> void:
	if items.size() >= MAX_ITEMS:
		return
	items.append(item)


func number(pos: Vector3, value: float, color: Color, big: bool = false) -> void:
	if not enabled or not numbers or value <= 0.5:
		return
	var l = Label3D.new()
	l.text = str(int(round(value)))
	l.font_size = 72 if big else 56
	l.pixel_size = 0.0075 if big else 0.006
	l.outline_size = 14
	l.outline_modulate = Color(0.03, 0.02, 0.02, 0.9)
	l.modulate = color
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = pos
	l.rotation_degrees = Vector3(-58, 0, 0)
	add_child(l)
	_push({
		"node": l, "kind": "label", "life": 0.85, "max": 0.85, "rise": 2.1,
	})


## Кольцо на высоте: удар кулаком в воздухе живёт вокруг кисти, а не на песке.
func ring_at(pos: Vector3, radius: float, color: Color) -> void:
	ring(pos, radius, color, maxf(0.05, pos.y - 0.05))


func tag(pos: Vector3, text: String, color: Color) -> void:
	if not enabled:
		return
	var l = Label3D.new()
	l.text = text
	l.font_size = 32
	l.pixel_size = 0.0058
	l.outline_size = 12
	l.outline_modulate = Color(0.03, 0.02, 0.02, 0.9)
	l.modulate = color
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = pos
	add_child(l)
	_push({"node": l, "kind": "label", "life": 1.1, "max": 1.1, "rise": 1.1})


func ring(pos: Vector3, radius: float, color: Color, y_off: float = 0.0) -> void:
	if not enabled:
		return
	var torus = TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.0
	torus.rings = 24
	torus.ring_segments = 4
	var mi = MeshInstance3D.new()
	mi.mesh = torus
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var c = color
	c.a = 0.75
	mat.albedo_color = c
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.2
	mat.render_priority = PRIO_RING
	mi.material_override = mat
	mi.position = Vector3(pos.x, Y_RING + y_off, pos.z)
	mi.scale = Vector3(radius, radius * 0.35, radius)
	add_child(mi)
	_push({"node": mi, "kind": "ring", "life": 0.5, "max": 0.5, "mat": mat, "color": color, "flat": 0.35})


func blood(pos: Vector3, dir: Vector3, amount: int = 7) -> void:
	if not enabled:
		return
	var i = 0
	while i < amount:
		var quad = QuadMesh.new()
		quad.size = Vector2(randf_range(0.05, 0.11), randf_range(0.05, 0.11))
		var mi = MeshInstance3D.new()
		mi.mesh = quad
		var mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_color = Color("a01c1c")
		mat.albedo_texture = soft_dot()
		mi.material_override = mat
		mi.position = pos + Vector3(randf_range(-0.15, 0.15), randf_range(-0.1, 0.25), randf_range(-0.15, 0.15))
		add_child(mi)
		var v = dir * randf_range(1.5, 4.5) + Vector3(randf_range(-1.6, 1.6), randf_range(1.5, 4.0), randf_range(-1.6, 1.6))
		_push({"node": mi, "kind": "quad", "life": randf_range(0.35, 0.6), "max": 0.6, "vel": v, "mat": mat, "color": Color("a01c1c")})
		i += 1


## Radial alpha ramp used by every soft particle: a hard-edged quad on pale
## sand reads as a bright rectangle, a soft dot reads as dust.
static var _soft_tex: Texture2D = null


static func soft_dot() -> Texture2D:
	if _soft_tex != null:
		return _soft_tex
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	_soft_tex = tex
	return tex


func dust(pos: Vector3) -> void:
	if not enabled:
		return
	var i = 0
	while i < 5:
		var quad = QuadMesh.new()
		quad.size = Vector2(0.3, 0.3)
		var mi = MeshInstance3D.new()
		mi.mesh = quad
		var mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_color = Color(0.86, 0.78, 0.62, 0.34)
		mat.albedo_texture = soft_dot()
		mi.material_override = mat
		mi.position = pos + Vector3(randf_range(-0.3, 0.3), 0.15, randf_range(-0.3, 0.3))
		add_child(mi)
		var v = Vector3(randf_range(-1.0, 1.0), randf_range(0.4, 1.4), randf_range(-1.0, 1.0))
		_push({"node": mi, "kind": "quad", "life": 0.45, "max": 0.45, "vel": v, "mat": mat, "color": Color(0.86, 0.78, 0.62, 0.34)})
		i += 1


func boom(pos: Vector3, radius: float, color: Color) -> void:
	ring(pos, radius, color)
	blood(pos + Vector3(0, 0.6, 0), Vector3.UP, 10)
	dust(pos)


## Round 35 — ДУГОВОЙ ШЛЕЙФ. Плоская лента по песку: сектор кольца от `from_deg`
## до `from_deg + arc_deg`. Так рисуются крюк фалькаты, кольцо лабриса и след
## сети — «багрово-золотая» дуга, которую видно и в 60°-камере, и с земли.
## Round 36 — призрак рывка. Копия модели бойца в той позе, в которой он был
## кадр назад, залитая полупрозрачным золотисто-пыльным материалом: силуэт
## стоит на траектории 0.25–0.35 с и растворяется. Копия удаляется сама, а её
## материал — один на всех, поэтому три призрака стоят одного шейдера.
func ghost(source: Node3D, color: Color = Color("e6c88a"), life: float = 0.3,
		alpha: float = 0.42) -> Node3D:
	if not enabled or source == null or not is_instance_valid(source):
		return null
	var dup: Node3D = source.duplicate() as Node3D
	if dup == null:
		return null
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	mat.albedo_color = Color(color.r, color.g, color.b, clampf(alpha, 0.0, 1.0))
	mat.render_priority = 60
	var stack: Array = [dup]
	var painted := 0
	while not stack.is_empty():
		var n = stack.pop_back()
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			painted += 1
		for c in n.get_children():
			stack.append(c)
	if painted == 0:
		dup.queue_free()
		return null
	add_child(dup)
	dup.global_transform = source.global_transform
	ghosts.append({"node": dup, "life": life})
	var tw := create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, maxf(life, 0.05)).set_ease(Tween.EASE_IN)
	tw.tween_callback(_drop_ghost.bind(dup))
	return dup


func _drop_ghost(node: Node3D) -> void:
	var i := ghosts.size() - 1
	while i >= 0:
		var g: Dictionary = ghosts[i]
		if g.get("node", null) == node:
			ghosts.remove_at(i)
			i -= 1
			continue
		i -= 1
	if node != null and is_instance_valid(node):
		node.queue_free()


## Столб искр и пыли: активация берсерка, удар о землю. Пять квадов летят
## вверх с разбросом и гаснут — дешевле, чем настоящая система частиц на
## каждую способность, и так же читаемо.
func column(pos: Vector3, radius: float = 0.9, color: Color = Color("ff7a3a"),
		life: float = 0.9, count: int = 10) -> void:
	if not enabled:
		return
	var i := 0
	while i < count:
		var a := TAU * float(i) / float(maxi(count, 1)) + randf_range(-0.2, 0.2)
		var off := Vector3(cos(a), 0.0, sin(a)) * radius * randf_range(0.25, 0.85)
		var quad = QuadMesh.new()
		var hot: bool = i % 3 != 2
		quad.size = Vector2(0.16, 0.16) if hot else Vector2(0.34, 0.34)
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if hot else BaseMaterial3D.BLEND_MODE_MIX
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_texture = soft_dot()
		var c := color if hot else Color(0.45, 0.36, 0.28, 0.35)
		mat.albedo_color = c
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = pos + off + Vector3(0, randf_range(0.05, 0.5), 0)
		add_child(mi)
		var lf: float = life * randf_range(0.65, 1.15)
		_push({
			"node": mi, "life": lf, "max": lf, "kind": "ember",
			"vel": Vector3(off.x * 0.6, randf_range(1.4, 3.2), off.z * 0.6),
			"color": c, "mat": mat,
		})
		i += 1


## «Лепестки трибун»: медленные искры падают сверху и гаснут. Дёшево — те же
## `ember`-квады, только с отрицательной вертикальной скоростью.
func petals(pos: Vector3, radius: float = 2.2, color: Color = Color("ffd27a"),
		life: float = 2.5, count: int = 9) -> void:
	if not enabled:
		return
	var i := 0
	while i < count:
		var a := randf() * TAU
		var r := radius * sqrt(randf())
		var quad = QuadMesh.new()
		quad.size = Vector2(0.14, 0.14)
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_color = color
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(pos.x + cos(a) * r, randf_range(4.5, 7.5),
			pos.z + sin(a) * r)
		add_child(mi)
		var lf: float = life * randf_range(0.8, 1.1)
		_push({
			"node": mi, "life": lf, "max": lf, "kind": "ember",
			"vel": Vector3(cos(a) * 0.25, -randf_range(1.1, 1.8), sin(a) * 0.25),
			"color": color, "mat": mat,
		})
		i += 1


## Пыльный отпечаток падения: кольцо и облако в точке, куда впечатали тело.
func landing(pos: Vector3, radius: float = 1.1, color: Color = Color("c8a468")) -> void:
	if not enabled:
		return
	ring(Vector3(pos.x, 0.0, pos.z), radius, color)
	dust(Vector3(pos.x, 0.0, pos.z))
	var i := 0
	while i < 4:
		var quad = QuadMesh.new()
		quad.size = Vector2(0.5, 0.5)
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_texture = soft_dot()
		mat.albedo_color = Color(0.62, 0.50, 0.34, 0.30)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := TAU * float(i) / 4.0
		mi.position = Vector3(pos.x, 0.12, pos.z) + Vector3(cos(a), 0.0, sin(a)) * radius * 0.35
		add_child(mi)
		var lf := 0.9
		_push({
			"node": mi, "life": lf, "max": lf, "kind": "ember",
			"vel": Vector3(cos(a) * 1.1, 0.5, sin(a) * 1.1),
			"color": mat.albedo_color, "mat": mat,
		})
		i += 1


func ribbon_arc(pos: Vector3, radius: float, arc_deg: float, color: Color,
		life: float = 0.32, width: float = 0.55, from_deg: float = 0.0) -> void:
	if not enabled:
		return
	var steps := maxi(6, int(absf(arc_deg) / 6.0))
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var i := 0
	while i <= steps:
		var a: float = deg_to_rad(from_deg + arc_deg * float(i) / float(steps))
		var dir := Vector3(sin(a), 0.0, cos(a))
		var inner: float = maxf(0.05, radius - width)
		im.surface_set_color(Color(color.r, color.g, color.b, 0.15))
		im.surface_add_vertex(dir * inner)
		im.surface_set_color(Color(color.r * 1.15, color.g * 1.05, color.b, 0.9))
		im.surface_add_vertex(dir * radius)
		i += 1
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.6
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.render_priority = PRIO_ARC
	mi.material_override = mat
	mi.position = Vector3(pos.x, Y_ARC, pos.z)
	add_child(mi)
	_push({"node": mi, "kind": "flat", "life": life, "max": life, "mat": mat,
		"color": color, "alpha": 0.9, "grow": 0.0})


## ЛУЧ-ШЛЕЙФ копья: светящаяся лента от пятки ладони до кончика острия,
## выставленная в плоскости удара. Копьё не крутится, поэтому его след — линия.
func beam(from: Vector3, to: Vector3, color: Color, life: float = 0.26,
		width: float = 0.16) -> void:
	if not enabled:
		return
	var axis: Vector3 = to - from
	if axis.length() < 0.05:
		return
	var dir: Vector3 = axis.normalized()
	var side: Vector3 = dir.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized() * width
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var p0: Vector3 = from
	var p1: Vector3 = to
	im.surface_set_color(Color(color.r, color.g, color.b, 0.0))
	im.surface_add_vertex(p0 - side)
	im.surface_add_vertex(p0 + side)
	im.surface_set_color(Color(color.r * 1.2, color.g * 1.1, color.b, 0.95))
	im.surface_add_vertex(p1 - side * 0.35)
	im.surface_add_vertex(p1 + side * 0.35)
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0
	mat.render_priority = PRIO_ARC
	mi.material_override = mat
	# вершины уже в мировых координатах: узел ставим в ноль, чтобы луч не удвоился
	mi.top_level = true
	mi.global_position = Vector3.ZERO
	add_child(mi)
	_push({"node": mi, "kind": "flat", "life": life, "max": life, "mat": mat,
		"color": color, "alpha": 1.0, "grow": 0.0})


## ТРЕЩИНЫ под ударом булавы: тёмные радиальные лучи по песку.
func cracks(pos: Vector3, radius: float, color: Color = Color(0.10, 0.07, 0.05, 0.85)) -> void:
	if not enabled:
		return
	var spokes := 9
	var i := 0
	while i < spokes:
		var a: float = TAU * float(i) / float(spokes) + randf_range(-0.12, 0.12)
		var len_v: float = radius * randf_range(0.6, 1.0)
		var dir := Vector3(sin(a), 0.0, cos(a))
		var side := Vector3(cos(a), 0.0, -sin(a)) * 0.05
		var im := ImmediateMesh.new()
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		im.surface_set_color(Color(color.r, color.g, color.b, color.a))
		im.surface_add_vertex(dir * 0.25 - side)
		im.surface_add_vertex(dir * 0.25 + side)
		im.surface_set_color(Color(color.r, color.g, color.b, 0.0))
		im.surface_add_vertex(dir * len_v - side * 0.3)
		im.surface_add_vertex(dir * len_v + side * 0.3)
		im.surface_end()
		var mi := MeshInstance3D.new()
		mi.mesh = im
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo = true
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.render_priority = PRIO_GLOW
		mi.material_override = mat
		mi.position = Vector3(pos.x, Y_GLOW, pos.z)
		add_child(mi)
		_push({"node": mi, "kind": "flat", "life": 2.6, "max": 2.6, "mat": mat,
			"color": color, "alpha": 1.0, "grow": 0.0})
		i += 1


## СЕТЬ ретиария: решётка на песке, которая медленно гаснет.
func net(pos: Vector3, radius: float, color: Color = Color(0.82, 0.86, 0.9, 0.9),
		life: float = 2.0) -> void:
	if not enabled:
		return
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var cells := 7
	var i := 0
	while i <= cells:
		var t: float = float(i) / float(cells) * 2.0 - 1.0
		var edge: float = t * radius
		# горизонтальная и вертикальная нити — по два треугольника
		_add_quad(im, Vector3(edge - 0.03, 0.0, -radius), Vector3(edge + 0.03, 0.0, radius), color)
		_add_quad(im, Vector3(-radius, 0.0, edge - 0.03), Vector3(radius, 0.0, edge + 0.03), color)
		i += 1
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.render_priority = PRIO_NET
	mi.material_override = mat
	mi.position = Vector3(pos.x, Y_NET, pos.z)
	add_child(mi)
	_push({"node": mi, "kind": "flat", "life": life, "max": life, "mat": mat,
		"color": color, "alpha": 1.0, "grow": 0.0})


func _add_quad(im: ImmediateMesh, a: Vector3, b: Vector3, color: Color) -> void:
	im.surface_set_color(color)
	im.surface_add_vertex(Vector3(a.x, 0.0, a.z))
	im.surface_add_vertex(Vector3(b.x, 0.0, a.z))
	im.surface_add_vertex(Vector3(a.x, 0.0, b.z))
	im.surface_add_vertex(Vector3(b.x, 0.0, a.z))
	im.surface_add_vertex(Vector3(b.x, 0.0, b.z))
	im.surface_add_vertex(Vector3(a.x, 0.0, b.z))
