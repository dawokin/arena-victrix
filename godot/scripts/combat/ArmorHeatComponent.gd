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
## Round 51 — пары «меш → его собственная копия материала». Копия обязана быть
## у каждого бойца своя: общий ресурс красит всех сразу, и тогда один горящий
## враг делает оранжевыми всю арену.
var _meshes: Array[MeshInstance3D] = []
var _ring: MeshInstance3D = null
var _ring_mat: StandardMaterial3D = null
var _t: float = 0.0


func _ready() -> void:
	owner_fighter = get_parent() as Node3D
	_build_ring()
	set_process(true)


## Привязка материалов тела «как есть»: используется, когда вызывающий уже
## держит собственные копии (пак-модели копируют материалы на инстанс).
func bind_materials(materials: Array) -> void:
	_materials.clear()
	_base_colors.clear()
	_meshes.clear()
	for m in materials:
		if m is StandardMaterial3D:
			var mat: StandardMaterial3D = m
			_materials.append(mat)
			_base_colors.append(mat.albedo_color)


## Round 51 — привязка по МЕШАМ: каждый материал тела копируется и вешается на
## свой меш. Без копии нагрев пишет в общий ресурс, и один горящий боец красит
## оранжевым всех — включая тех, кто огня не касался.
func bind_meshes(meshes: Array) -> void:
	_materials.clear()
	_base_colors.clear()
	_meshes.clear()
	for m_v in meshes:
		var mi: MeshInstance3D = m_v as MeshInstance3D
		if mi == null or not is_instance_valid(mi):
			continue
		var src = mi.material_override
		if not (src is StandardMaterial3D):
			continue
		var mine: StandardMaterial3D = (src as StandardMaterial3D).duplicate()
		mi.material_override = mine
		_meshes.append(mi)
		_materials.append(mine)
		_base_colors.append(mine.albedo_color)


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


## Round 51 — остывание больше не выключается перегревом. Раньше при
## `is_overheated` нагрев замирал на 100 и тело светилось оранжевым до конца
## боя: враг, толкнутый в жаровню, оставался «горящим» навсегда. Перегретый
## доспех остывает медленнее (иначе пропадает смысл взрыва от щита), но
## остывает — и свечение гаснет само.
const OVERHEAT_COOL_FACTOR := 0.35


func _process(delta: float) -> void:
	if owner_fighter != null and not is_instance_valid(owner_fighter):
		owner_fighter = null
	if current_heat > 0.0:
		var rate: float = cooling_rate * (OVERHEAT_COOL_FACTOR if is_overheated else 1.0)
		add_heat(-rate * delta)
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


## Тело умерло (или сцена уходит): свечение доспеха снимается сразу, иначе
## рэгдолл остаётся оранжевым, а материал — с эмиссией.
func reset_heat() -> void:
	current_heat = 0.0
	is_overheated = false
	_apply_visual()
	if _ring != null:
		_ring.visible = false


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
		if k <= 0.005:
			# ноль — это НОЛЬ: исходный альбедо и выключенная эмиссия, а не
			# «почти погасло». Иначе оранжевый остаётся навсегда.
			mat.albedo_color = base
			mat.emission_enabled = false
			mat.emission_energy_multiplier = 0.0
			continue
		mat.albedo_color = base.lerp(hot, k * 0.75)
		mat.emission_enabled = true
		mat.emission = hot
		mat.emission_energy_multiplier = 1.6 * k * k
