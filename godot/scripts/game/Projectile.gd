extends Node3D
## Simple straight-line projectile for javelins and arrows.

var arena = null
var source = null
var dir: Vector3 = Vector3.FORWARD
var speed: float = 24.0
var damage: float = 10.0
var life: float = 2.4
var hit_radius: float = 0.5
var tint: Color = Color.WHITE
var reflected: bool = false
var _mat: StandardMaterial3D = null


func setup(arena_ref, source_ref, origin: Vector3, direction: Vector3, dmg: float, color: Color, proj_speed: float = 24.0) -> void:
	arena = arena_ref
	source = source_ref
	position = origin
	dir = direction.normalized()
	damage = dmg
	tint = color
	speed = proj_speed
	var mesh = BoxMesh.new()
	mesh.size = Vector3(0.05, 0.05, 0.7)
	var mi = MeshInstance3D.new()
	mi.mesh = mesh
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.6
	mat.roughness = 0.4
	# a thrown spear has to be readable in the air: it glows in its own colour
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0
	mi.material_override = mat
	_mat = mat
	add_to_group("projectiles")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var look = origin + dir
	look_at(look, Vector3.UP)


## A perfect parry sends the missile home: new owner, reversed flight, double
## the damage and an emerald trail so the return is unmistakable.
func reflect(new_source) -> void:
	source = new_source
	dir = -dir
	damage *= 2.0
	reflected = true
	life = maxf(life, 1.8)
	tint = Color("5ef0c0")
	if _mat != null:
		_mat.albedo_color = tint
		_mat.emission = tint
		_mat.emission_energy_multiplier = 3.2
	look_at(position + dir, Vector3.UP)


func _process(delta: float) -> void:
	if arena == null:
		queue_free()
		return
	position += dir * speed * delta
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	var targets: Array = arena.hostiles_of(source)
	for t in targets:
		if t == null or not is_instance_valid(t):
			continue
		var flat = Vector2(t.position.x - position.x, t.position.z - position.z).length()
		if flat < hit_radius + float(t.radius):
			t.take_damage(damage, position, source, {"knock": 3.0})
			arena.fx_blood(position, dir)
			queue_free()
			return
	if Vector2(position.x, position.z).length() > arena.arena_radius() + 3.0:
		queue_free()
