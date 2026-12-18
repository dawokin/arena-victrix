extends Node3D
## Lightweight VFX: floating damage numbers, tags, blood quads, rings, dust.
## Everything is pooled-by-array and freed when its life runs out.

const MAX_ITEMS := 320

var items: Array = []
var enabled: bool = true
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
const Y_BLOOD := 0.004
const Y_SCAR := 0.008
const Y_SHADOW := 0.017
const Y_ARC := 0.023
const Y_TELEGRAPH := 0.029
const Y_RING := 0.090
const PRIO_BLOOD := 10
const PRIO_SCAR := 11
const PRIO_SHADOW := 20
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
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.rotation_degrees = Vector3(-90.0, randf() * 360.0, 0.0)
	mat.render_priority = PRIO_BLOOD
	mi.position = Vector3(
		pos.x + randf_range(-0.35, 0.35),
		Y_BLOOD + randf() * 0.002,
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
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.26, 0.18, 0.10, 0.5)
	mat.albedo_texture = soft_dot()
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
		Y_SCAR + randf() * 0.002,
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
		items.append({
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


## One-shot GPU sparks at the point of contact: bronze on bronze, with a hot
## gold core. Freed as soon as the last particle dies.
func sparks(pos: Vector3, dir: Vector3, color: Color = Color("ffd27a")) -> void:
	if not enabled:
		return
	var p = GPUParticles3D.new()
	p.name = "Sparks"
	p.one_shot = true
	p.amount = 16
	p.lifetime = 0.34
	p.explosiveness = 1.0
	p.position = pos
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm = ParticleProcessMaterial.new()
	pm.direction = dir.normalized() if dir.length_squared() > 0.001 else Vector3.UP
	pm.spread = 78.0
	pm.initial_velocity_min = 3.2
	pm.initial_velocity_max = 8.0
	pm.gravity = Vector3(0, -11.0, 0)
	pm.scale_min = 0.4
	pm.scale_max = 1.05
	pm.color = color
	pm.damping_min = 1.0
	pm.damping_max = 3.0
	p.process_material = pm
	var quad = QuadMesh.new()
	quad.size = Vector2(0.055, 0.055)
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = soft_dot()
	quad.material = mat
	p.draw_pass_1 = quad
	add_child(p)
	p.emitting = true
	p.finished.connect(func() -> void:
		if is_instance_valid(p):
			p.queue_free())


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
	if not enabled or value <= 0.5:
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


func ring(pos: Vector3, radius: float, color: Color) -> void:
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
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var c = color
	c.a = 0.75
	mat.albedo_color = c
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.2
	mat.render_priority = PRIO_RING
	mi.material_override = mat
	mi.position = Vector3(pos.x, Y_RING, pos.z)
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
