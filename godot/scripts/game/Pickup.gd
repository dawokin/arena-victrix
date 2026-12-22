extends Node3D
## A drop on the sand: a denarius coin or a flask of healing.
##
## The «Рёв трибун» talent (and anything else that wants to reward the player)
## leaves one of these behind. It is picked up by walking over it — no button —
## so it never interrupts a fight, and it fades away on its own if ignored.

const LIFETIME := 18.0
## The pickup radius is generous: a coin is a reward, not a platforming test.
const PICK_RADIUS := 1.15
const BOB := 0.09

var arena = null
var kind: String = "coin"
var coin_value: int = 25
var heal_fraction: float = 0.20

var _t: float = 0.0
var _spent: bool = false
var _body: Node3D = null
var _glow: MeshInstance3D = null


func setup(drop_kind: String, value: int = 25, fraction: float = 0.20) -> void:
	kind = drop_kind
	coin_value = value
	heal_fraction = fraction
	_build()


func _build() -> void:
	_body = Node3D.new()
	_body.name = "DropBody"
	_body.position = Vector3(0.0, 0.34, 0.0)
	add_child(_body)
	if kind == "flask":
		_build_flask()
	else:
		_build_coin()
	_build_glow()


func _build_coin() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 0.20
	disc.bottom_radius = 0.20
	disc.height = 0.045
	disc.radial_segments = 18
	var mi := MeshInstance3D.new()
	mi.name = "Coin"
	mi.mesh = disc
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("e8c15a")
	mat.metallic = 0.85
	mat.roughness = 0.22
	mat.emission_enabled = true
	mat.emission = Color("f2b32a")
	mat.emission_energy_multiplier = 0.55
	mi.material_override = mat
	# stood on edge, so the spin reads as a spinning coin
	mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(mi)
	var boss := SphereMesh.new()
	boss.radius = 0.055
	boss.height = 0.11
	var mi_b := MeshInstance3D.new()
	mi_b.mesh = boss
	mi_b.material_override = mat
	mi_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(mi_b)


func _build_flask() -> void:
	var bulb := SphereMesh.new()
	bulb.radius = 0.17
	bulb.height = 0.34
	bulb.radial_segments = 14
	bulb.rings = 8
	var mi := MeshInstance3D.new()
	mi.name = "Flask"
	mi.mesh = bulb
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("c8382f")
	mat.roughness = 0.35
	mat.emission_enabled = true
	mat.emission = Color("ff4d3a")
	mat.emission_energy_multiplier = 0.9
	mi.material_override = mat
	mi.position = Vector3(0.0, 0.06, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(mi)
	var neck := CylinderMesh.new()
	neck.top_radius = 0.055
	neck.bottom_radius = 0.07
	neck.height = 0.16
	var mi_n := MeshInstance3D.new()
	mi_n.mesh = neck
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("e8dfc8")
	glass.roughness = 0.4
	mi_n.material_override = glass
	mi_n.position = Vector3(0.0, 0.27, 0.0)
	mi_n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(mi_n)


## A flat halo on the sand: unshaded, additive and just above the ground plane
## so the drop is readable from the 54° camera even inside a crowd of legs.
func _build_glow() -> void:
	_glow = MeshInstance3D.new()
	_glow.name = "DropHalo"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.26
	torus.outer_radius = 0.40
	torus.rings = 12
	torus.ring_segments = 4
	_glow.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var tint := Color("7dffa8")
	if kind != "flask":
		tint = Color("ffd24a")
	mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.75)
	_glow.material_override = mat
	# Round 37: ореол — на ступени AIM (70 мм), выше следов и опасных зон,
	# иначе он тонет в разметке и не читается сквозь ноги толпы
	_glow.position = Vector3(0.0, 0.070, 0.0)
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glow)


func _process(delta: float) -> void:
	if _spent:
		return
	_t += delta
	if _body != null:
		_body.rotation.y += delta * 3.4
		_body.position.y = 0.34 + sin(_t * 3.2) * BOB
	if _glow != null:
		var pulse: float = 0.75 + sin(_t * 4.0) * 0.18
		var mat: StandardMaterial3D = _glow.material_override as StandardMaterial3D
		if mat != null:
			mat.albedo_color.a = pulse
	if _t >= LIFETIME:
		_fade_out()
		return
	_check_pickup()


func _check_pickup() -> void:
	if arena == null or not is_instance_valid(arena):
		queue_free()
		return
	var player = arena.player
	if player == null or not is_instance_valid(player) or not bool(player.alive):
		return
	var d: float = Vector2(player.position.x - position.x, player.position.z - position.z).length()
	if d > PICK_RADIUS:
		return
	_collect(player)


func _collect(player) -> void:
	_spent = true
	if kind == "flask":
		player.heal(player.max_hp * heal_fraction)
		if arena != null:
			arena.fx_ring(position, 1.1, Color("7fd07f"))
			arena.fx_tag(position + Vector3(0.0, 2.2, 0.0), "+%d%% HP" % int(round(heal_fraction * 100.0)), Color("7fd07f"))
		SFXManager.play_at("ui_economy", position, -6.0, 1.16)
	else:
		if arena != null and arena.run != null:
			arena.run.add_denarii(coin_value)
		if arena != null:
			arena.fx_ring(position, 1.1, Color("fde047"))
			arena.fx_tag(position + Vector3(0.0, 2.2, 0.0), "+%d" % coin_value, Color("fde047"))
		SFXManager.play_at("ui_economy", position, -6.0, 1.02)
	if arena != null and arena.has_method("forget_pickup"):
		arena.forget_pickup(self)
	queue_free()


func _fade_out() -> void:
	_spent = true
	if arena != null and arena.has_method("forget_pickup"):
		arena.forget_pickup(self)
	queue_free()


func _exit_tree() -> void:
	if arena != null and is_instance_valid(arena) and arena.has_method("forget_pickup"):
		arena.forget_pickup(self)
