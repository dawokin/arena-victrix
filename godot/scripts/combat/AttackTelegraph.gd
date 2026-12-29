class_name AttackTelegraph
extends Node3D
## The ground "tell" of an attack, drawn as real geometry instead of a flat quad.
##
## `MeshKit` builds a fan on the sand plane (y = 0.03):
##
##   slash  (sword, axe, falx)   → arc sector, 90°–140°, with an inner cut-out
##   thrust (spear, trident)     → narrow spike with a rounded point and a spine
##   slam   (boss shock)         → full ring with a bright outer lip
##
## The mesh carries vertex colours: a soft translucent fill (alpha 0.15–0.25) and
## a brighter thin rim along the outer edge. The material is unshaded alpha with
## `vertex_color_use_as_albedo`, so the whole tell can be dimmed, ramped and
## flashed by writing `albedo_color` — no shader code, no uniform juggling.
##
## Life cycle used by `EnemyTelegraphComponent` and `GladiatorController`:
##   configure(data) → windup() → set_progress(t) … → strike() → fade_out()

## Height above the sand: high enough to beat z-fighting, low enough to read as
## paint on the floor.
## Round 37 — the height comes from the shared ladder (`ArenaLayers.TELEGRAPH_Y`,
## 55 mm): the tell must sit above every trace, hazard and marker on the sand,
## because a player reads it in a split second and a groove must never hide it.
const GROUND_Y := 0.055
const RENDER_PRIORITY := 40
## Во сколько раз вспышка поднимает яркость настила: 1.0 = обычный телеграф.
const HINT_GAIN := 1.7
## Скорость затухания вспышки (полный накал гаснет за ~0.4 с).
const HINT_DECAY := 2.6
## Alpha of the flat fill and of the rim band, straight into the vertex colours.
const FILL_ALPHA := 0.20
const RIM_ALPHA := 0.85
## How long the tell lingers after the blow has landed.
const FADE_TIME := 0.15
## The rig faces +Z (`Fighter.forward()`), the meshes are authored towards -Z.
const MESH_YAW := PI
## How many parents to climb while looking for the node that carries `yaw`.
## In practice it is the fighter root (the player's tell) or one level further
## (`EnemyTelegraphComponent` owns the enemy's tell).
const FACING_SEARCH_DEPTH := 4

enum Kind { ARC, WEDGE, RING }

var zone: MeshInstance3D = null
var kind: Kind = Kind.ARC
var progress: float = 0.0
var active: bool = false
## Shape parameters of the attack currently shown, kept for the smoke test.
var radius: float = 2.6
var arc_deg: float = 95.0
var length: float = 3.0
var width: float = 1.5
var vertex_count: int = 0

var _mat: StandardMaterial3D = null
var _tween: Tween = null
## Round 47 — вспышка окна парирования. `hint` гаснет сам за ~0.38 с, поэтому
## подсказка читается как удар света, а не как постоянная яркость.
var hint: float = 0.0
## The node that owns the facing. `Fighter` keeps its yaw on the root and bakes
## it into `model.rotation.y`, so a tell parked under the root would stay glued
## to world +Z no matter where the fighter turned. Found on the first frame.
var _facing: Node3D = null


func _ready() -> void:
	_ensure()
	_sync_facing()


func _process(delta: float) -> void:
	_sync_facing()
	if hint > 0.0:
		hint = maxf(0.0, hint - delta * HINT_DECAY)
		set_progress(progress)


## Turns the fan with the fighter: the tell has to sit where the blow will land.
func _sync_facing() -> void:
	if _facing == null:
		_facing = _find_facing()
	if _facing == null:
		return
	rotation.y = float(_facing.get("yaw"))


func _find_facing() -> Node3D:
	var node: Node = get_parent()
	var depth := 0
	while node != null and depth < FACING_SEARCH_DEPTH:
		if "yaw" in node:
			return node as Node3D
		node = node.get_parent()
		depth += 1
	return null


func _ensure() -> void:
	if zone != null:
		return
	zone = MeshInstance3D.new()
	zone.name = "TelegraphSector"
	zone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	zone.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	zone.position = Vector3(0.0, GROUND_Y, 0.0)
	zone.rotation.y = MESH_YAW
	zone.visible = false
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.vertex_color_use_as_albedo = true
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	_mat.disable_receive_shadows = true
	# плоский настил: глубину не пишет, порядок задаёт render_priority
	_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_mat.render_priority = RENDER_PRIORITY
	zone.material_override = _mat
	add_child(zone)


# ------------------------------------------------------------------ shape ---

## Picks the shape that matches the attack data and rebuilds the mesh.
func configure(data: AttackData) -> void:
	if data == null:
		return
	match data.shape_type:
		AttackData.ShapeType.STRIP:
			kind = Kind.WEDGE
		AttackData.ShapeType.CIRCLE:
			kind = Kind.RING
		_:
			kind = Kind.ARC
	radius = data.shape_radius
	arc_deg = data.shape_angle_deg
	length = data.shape_length
	width = data.shape_width
	rebuild(data.color())


## Plain sector in an arbitrary accent colour (the player's own swings).
func show_arc(reach: float, degrees: float, color: Color) -> void:
	kind = Kind.ARC
	radius = maxf(0.6, reach)
	arc_deg = clampf(degrees, 15.0, 360.0)
	rebuild(color)
	windup()


func show_wedge(reach: float, spread: float, color: Color) -> void:
	kind = Kind.WEDGE
	length = maxf(0.8, reach)
	width = maxf(0.4, spread)
	rebuild(color)
	windup()


## Rebuilds the mesh for the current `kind` in `color`.
func rebuild(color: Color) -> void:
	_ensure()
	_sync_facing()
	var fill := Color(color.r, color.g, color.b, FILL_ALPHA)
	var rim := Color(
		minf(1.0, color.r * 1.25 + 0.10),
		minf(1.0, color.g * 1.25 + 0.10),
		minf(1.0, color.b * 1.25 + 0.10),
		RIM_ALPHA
	)
	var mesh: ArrayMesh = null
	match kind:
		Kind.WEDGE:
			mesh = MeshKit.spear_wedge(length, maxf(0.25, width * 0.5), 0.28, fill, rim)
		Kind.RING:
			mesh = MeshKit.arc_sector(maxf(0.4, radius * 0.12), radius, 360.0, 56, fill, rim, 0.28)
		_:
			mesh = MeshKit.arc_sector(maxf(0.35, radius * 0.18), radius, arc_deg, 34, fill, rim, 0.20)
	zone.mesh = mesh
	vertex_count = 0
	var arrays: Array = mesh.surface_get_arrays(0)
	if arrays.size() > 0 and arrays[Mesh.ARRAY_VERTEX] != null:
		vertex_count = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	set_progress(0.0)


# ------------------------------------------------------------------ state ---

## Called at the start of the wind-up: the tell appears, faint at first.
func windup() -> void:
	_ensure()
	_sync_facing()
	_kill_tween()
	active = true
	zone.visible = true
	set_progress(0.0)


## Ramps the whole tell from "hint" to "about to land". Fed by the wind-up
## progress of the component that owns it.
func set_progress(value: float) -> void:
	progress = clampf(value, 0.0, 1.0)
	if _mat == null:
		return
	var gain: float = lerpf(0.45, 1.0, progress)
	# вспышка поднимает и цвет (emission-подобный пересвет), и плотность настила
	var hot: float = 1.0 + hint * HINT_GAIN
	_mat.albedo_color = Color(hot, hot, hot, clampf(gain + hint * 0.25, 0.0, 1.0))


## The blow has landed: one hot frame, then a quick fade.
func strike() -> void:
	_ensure()
	_kill_tween()
	active = true
	zone.visible = true
	# вспышка подсказки не имеет права спорить с горячим кадром удара
	hint = 0.0
	_mat.albedo_color = Color(1.35, 1.35, 1.35, 1.0)
	fade_out(FADE_TIME)


## Fades the tell to nothing and hides it. Default matches the brief: 0.15 s.
func fade_out(duration: float = FADE_TIME) -> void:
	_ensure()
	_kill_tween()
	if not zone.visible:
		return
	var start: Color = _mat.albedo_color
	_tween = create_tween()
	_tween.tween_method(func(a: float) -> void:
		_mat.albedo_color = Color(start.r, start.g, start.b, a), start.a, 0.0, maxf(0.01, duration)
	)
	_tween.tween_callback(func() -> void:
		zone.visible = false
		active = false
	)


## Round 47 — окно парирования открылось: один горячий кадр на настиле.
func flash_hint(strength: float = 1.0) -> void:
	hint = clampf(strength, 0.0, 1.0)
	set_progress(progress)


## Instant hide (stagger, cancel, death).
func hide_zone() -> void:
	_ensure()
	_kill_tween()
	hint = 0.0
	zone.visible = false
	active = false
	set_progress(0.0)


func is_showing() -> bool:
	return zone != null and zone.visible


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
