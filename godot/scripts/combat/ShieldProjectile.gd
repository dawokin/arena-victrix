class_name ShieldProjectile
extends Node3D
## The thrown scutum: a spinning disc that flies straight, hits the first
## fighter in its path and — on an overheated target — detonates the armour.

signal hit_fighter(fighter: Node3D)
signal flew_out()

const SPEED := 22.0
const LIFETIME := 1.6
const RADIUS := 0.42

var velocity: Vector3 = Vector3.ZERO
var damage: float = 26.0
var owner_fighter: Node3D = null
var arena: Node = null

var _t: float = 0.0
var _spent: bool = false
var _disc: MeshInstance3D = null


func _ready() -> void:
	_build_disc()


func _build_disc() -> void:
	_disc = MeshInstance3D.new()
	_disc.name = "ShieldDisc"
	var cyl := CylinderMesh.new()
	cyl.top_radius = RADIUS
	cyl.bottom_radius = RADIUS
	cyl.height = 0.08
	cyl.radial_segments = 20
	_disc.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("c9a15a")
	mat.metallic = 0.75
	mat.roughness = 0.32
	mat.emission_enabled = true
	mat.emission = Color("e5a93c")
	mat.emission_energy_multiplier = 1.1
	_disc.material_override = mat
	_disc.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	add_child(_disc)


func _process(delta: float) -> void:
	if _spent:
		return
	_t += delta
	position += velocity * delta
	if _disc != null:
		_disc.rotate_object_local(Vector3.UP, delta * 18.0)
	if _t > LIFETIME:
		_spent = true
		flew_out.emit()
		queue_free()
		return
	_check_hits()


func _check_hits() -> void:
	if arena == null:
		return
	var fighters: Array = arena.fighters if "fighters" in arena else []
	for f in fighters:
		if f == null or not is_instance_valid(f) or f == owner_fighter:
			continue
		if not bool(f.alive):
			continue
		if str(f.get("team")) == str(owner_fighter.get("team")) if owner_fighter != null else false:
			continue
		var d: Vector3 = f.global_position - global_position
		d.y = 0.0
		if d.length() > RADIUS + float(f.get("radius")):
			continue
		_impact(f)
		return


func _impact(target: Node3D) -> void:
	_spent = true
	hit_fighter.emit(target)
	var heat: ArmorHeatComponent = target.get_node_or_null("ArmorHeat") as ArmorHeatComponent
	var burst := false
	if heat != null and heat.is_overheated:
		burst = heat.overload()
	if burst:
		if arena != null and arena.has_method("shield_burst"):
			arena.shield_burst(target.global_position, heat.overload_radius, heat.overload_damage,
				heat.overload_stagger, target)
	else:
		if target.has_method("take_damage"):
			target.take_damage(damage, global_position, owner_fighter,
				{"knock": 5.0, "stun": 0.4, "ignore_block": false})
		if arena != null and arena.has_method("fx_ring"):
			arena.fx_ring(target.global_position, 1.2, Color("e5a93c"))
	queue_free()
