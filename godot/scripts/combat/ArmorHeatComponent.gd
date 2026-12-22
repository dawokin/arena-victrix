class_name ArmorHeatComponent
extends Node3D
## Armour heat: bronze glows hotter with every hit, and overheated armour is a
## bomb waiting for a shield.
##
## `current_heat` runs 0…100 and cools down passively. Heat is shown on the
## body materials (albedo warms, emission rises) and, once `is_overheated` is
## true, an emissive ring marks the fighter as primed. A shield hit in that
## state calls `overload()`: AoE damage plus a stagger for everyone nearby.

signal heat_changed(current: float, max_value: float)
signal overheated_changed(overheated: bool)
signal overloaded(centre: Vector3, radius: float)

const MAX_HEAT := 100.0
const RING_COLOR := Color(1.0, 0.45, 0.08)

var current_heat: float = 0.0
var cooling_rate: float = 6.0
var heat_per_damage: float = 1.9
var is_overheated: bool = false
var overload_radius: float = 4.2
var overload_damage: float = 34.0
var overload_stagger: float = 2.2

var owner_fighter: Node3D = null
var _materials: Array[StandardMaterial3D] = []
var _base_colors: Array[Color] = []
var _ring: MeshInstance3D = null
var _ring_mat: StandardMaterial3D = null
var _t: float = 0.0


func _ready() -> void:
	owner_fighter = get_parent() as Node3D
	_build_ring()
	set_process(true)


func bind_materials(materials: Array) -> void:
	_materials.clear()
	_base_colors.clear()
	for m in materials:
		if m is StandardMaterial3D:
			var mat: StandardMaterial3D = m
			_materials.append(mat)
			_base_colors.append(mat.albedo_color)


func _build_ring() -> void:
	_ring = MeshInstance3D.new()
	_ring.name = "OverheatRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.62
	torus.outer_radius = 0.78
	_ring.mesh = torus
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring_mat.albedo_color = Color(RING_COLOR.r, RING_COLOR.g, RING_COLOR.b, 0.9)
	# Round 37: кольцо перегрева — плоский настил на ступени MARKER, глубину не
	# пишет, поэтому не мерцает на песке и под ногами
	_ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_ring_mat.render_priority = 30
	_ring.material_override = _ring_mat
	_ring.position = Vector3(0.0, 0.035, 0.0)
	_ring.visible = false
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)


func _process(delta: float) -> void:
	if current_heat > 0.0 and not is_overheated:
		add_heat(-cooling_rate * delta)
	_t += delta
	if is_overheated and _ring != null and _ring.visible:
		var s: float = 1.0 + sin(_t * 7.0) * 0.08
		_ring.scale = Vector3(s, 1.0, s)
		_ring.rotate_y(delta * 2.2)
		if _ring_mat != null:
			_ring_mat.albedo_color.a = 0.65 + 0.3 * (sin(_t * 9.0) * 0.5 + 0.5)


## Adds (or removes, with a negative value) heat and refreshes the visuals.
func add_heat(amount: float) -> void:
	if amount == 0.0:
		return
	current_heat = clampf(current_heat + amount, 0.0, MAX_HEAT)
	_apply_visual()
	heat_changed.emit(current_heat, MAX_HEAT)
	var was := is_overheated
	is_overheated = current_heat >= MAX_HEAT - 0.001
	if is_overheated != was:
		overheated_changed.emit(is_overheated)
		if _ring != null:
			_ring.visible = is_overheated


func apply_damage_heat(damage: float) -> void:
	add_heat(damage * heat_per_damage)


func heat_fraction() -> float:
	return current_heat / MAX_HEAT


## Called by a shield hit while overheated: the armour bursts.
func overload() -> bool:
	if not is_overheated:
		return false
	var centre: Vector3 = global_position
	is_overheated = false
	current_heat = 0.0
	_apply_visual()
	if _ring != null:
		_ring.visible = false
	overheated_changed.emit(false)
	overloaded.emit(centre, overload_radius)
	return true


func _apply_visual() -> void:
	var k: float = heat_fraction()
	for i in _materials.size():
		var mat: StandardMaterial3D = _materials[i]
		var base: Color = _base_colors[i] if i < _base_colors.size() else Color.WHITE
		var hot := Color(1.0, 0.42, 0.08)
		mat.albedo_color = base.lerp(hot, k * 0.75)
		mat.emission_enabled = k > 0.02
		mat.emission = hot
		mat.emission_energy_multiplier = 1.6 * k * k
