class_name WeaponTrail3D
extends MeshInstance3D
## Лёгкий процедурный шлейф (ribbon trail) для оружия в Godot 4.3+.
##
## Использование:
##   1. Добавьте два Node3D/Marker3D на модель оружия: base_point (у гарды) и tip_point (остриё).
##   2. Добавьте WeaponTrail3D как дочерний узел сцены (или корня арены, чтобы не тянуть Transform).
##   3. Включайте `emitting = true` только в фазе STRIKE, выключайте в RECOVERY.
##   4. Меняйте цвет через `set_preset_normal()`, `set_preset_crit()`, `set_preset_parry()`.

const COLOR_NORMAL := Color(1.0, 0.84, 0.35, 0.85)  ## Золотой — обычный удар
const COLOR_CRIT := Color(1.0, 0.42, 0.08, 0.95)    ## Оранжевый — крит / поджог
const COLOR_PARRY := Color(0.25, 1.0, 0.45, 0.95)   ## Зелёный — парируемая атака врага

@export var base_point: Node3D
@export var tip_point: Node3D
@export var emitting: bool = false
@export var lifetime: float = 0.22
@export var max_points: int = 24
@export var min_sample_distance: float = 0.04
@export var trail_color: Color = COLOR_NORMAL:
	set(value):
		trail_color = value
		_update_material_color()

var _mesh: ImmediateMesh
var _material: StandardMaterial3D
var _samples: Array[Dictionary] = []  # {base: Vector3, tip: Vector3, age: float}


func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_mesh = ImmediateMesh.new()
	mesh = _mesh

	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.vertex_color_use_as_albedo = true
	_material.no_depth_test = false
	_material.albedo_color = Color.WHITE
	material_override = _material


func _process(delta: float) -> void:
	# Состариваем существующие сегменты и удаляем истёкшие
	for i in range(_samples.size() - 1, -1, -1):
		_samples[i]["age"] += delta
		if _samples[i]["age"] >= lifetime:
			_samples.remove_at(i)

	# Добавляем новую пару точек, если шлейф активен
	if emitting and base_point != null and tip_point != null:
		var b: Vector3 = base_point.global_position
		var t: Vector3 = tip_point.global_position
		var should_add: bool = _samples.is_empty()
		if not should_add:
			var last: Dictionary = _samples[_samples.size() - 1]
			should_add = b.distance_to(last["base"]) >= min_sample_distance or t.distance_to(last["tip"]) >= min_sample_distance
		if should_add:
			_samples.append({"base": b, "tip": t, "age": 0.0})
			if _samples.size() > max_points:
				_samples.pop_front()

	_rebuild_mesh()


func clear_trail() -> void:
	_samples.clear()
	if _mesh != null:
		_mesh.clear_surfaces()


func set_preset_normal() -> void:
	trail_color = COLOR_NORMAL


func set_preset_crit() -> void:
	trail_color = COLOR_CRIT


func set_preset_parry() -> void:
	trail_color = COLOR_PARRY


func _update_material_color() -> void:
	# Цвет применяется к вершинам в _rebuild_mesh(), чтобы корректно затухала прозрачность.
	pass


func _rebuild_mesh() -> void:
	_mesh.clear_surfaces()
	if _samples.size() < 2:
		return

	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _material)
	for i in range(_samples.size()):
		var s: Dictionary = _samples[i]
		var life_t: float = clampf(1.0 - (float(s["age"]) / maxf(lifetime, 0.001)), 0.0, 1.0)
		var base_col := Color(trail_color.r, trail_color.g, trail_color.b, trail_color.a * life_t * 0.25)
		var tip_col := Color(trail_color.r, trail_color.g, trail_color.b, trail_color.a * life_t)

		_mesh.surface_set_color(base_col)
		_mesh.surface_add_vertex(s["base"])
		_mesh.surface_set_color(tip_col)
		_mesh.surface_add_vertex(s["tip"])
	_mesh.surface_end()
