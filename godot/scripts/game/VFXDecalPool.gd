extends Node3D

const FxScript = preload("res://scripts/game/Fx.gd")
const Layers = preload("res://scripts/game/ArenaLayers.gd")

## Round 36 — пул остаточных следов на песке.
##
## Каждая способность оставляет за собой читаемый след: траншею тарана, борозду
## рывка, руническое кольцо парирования, кратер булавы, сеть ретиария. След
## живёт 1.5–4.0 с и плавно гаснет, но **не создаёт нод каждый кадр**: пул из
## 30 плоских мешей берётся из запаса и возвращается в него, поэтому волна с
## десятком приёмов не роняет кадры и не копит узлы в дереве.
##
## Меши нормализованы: 1×1 в плоскости XZ с центром в нуле, поэтому масштаб ноды
## — это и есть размер следа, а поворот — его направление.
##
## Кровь и гарь (копоть от жаровен) выключаются вместе с настройкой «КРОВЬ ВКЛ».
## Пыль, борозды, трещины и кольца остаются всегда: это песок, а не кровь.

const MAX_ACTIVE := 30
## Виды следов, которые принадлежат «крови и гари», а не песку.
const GORE_KINDS := ["soot"]

var blood_enabled: bool = true
var active: Array = []
var _free: Array = []
var _mesh_cache: Dictionary = {}

## Приоритеты — как в `Fx.gd`: у плоских альфа-следов обязан быть
## детерминированный порядок, иначе песок «кипит» и следы мерцают.
## Высота теперь НЕ своя у каждого вида: у каждого СЛОТА пула своя ступень
## (`Layers.trace_y(slot)`), поэтому две траншеи, легшие друг на друга, тоже
## не мерцают — а раньше они делили одну высоту и спорили за буфер глубины.
const KIND_PRIO := {
	"groove": 0, "trench": 1, "line": 2, "cross": 3,
	"crater": 4, "smear": 5, "sickle": 6, "ring": 8, "net": 7,
	"print": 9, "soot": 10,
}
## Кольца — поверх всех следов: они читаются как вспышка, а не как борозда.
const PRIO_RING := 46
const DEFAULT_SIZE := {
	"groove": Vector2(0.34, 1.9), "trench": Vector2(1.15, 3.6),
	"line": Vector2(0.28, 3.0), "cross": Vector2(1.5, 1.5),
	"crater": Vector2(2.6, 2.6), "smear": Vector2(0.5, 1.2),
	"sickle": Vector2(4.4, 4.4),
	"ring": Vector2(3.2, 3.2), "net": Vector2(3.4, 3.4),
	"print": Vector2(0.26, 0.40), "soot": Vector2(1.1, 1.1),
}
const DEFAULT_COLOR := {
	"groove": Color("b98f52"), "trench": Color("8f6a3a"), "line": Color("a8845a"),
	"cross": Color("d9b26a"), "crater": Color("6b4a28"), "smear": Color("a87b46"),
	"sickle": Color("8f6a3a"),
	"ring": Color("59e0a8"), "net": Color("cfd8e6"), "print": Color("a8825a"),
	"soot": Color("241c18"),
}


func _ready() -> void:
	set_process(false)


## Опубликованные имена — чтобы HUD/тесты и вызовы читались:
##   `spawn("trench", pos, {"size": Vector2(1.2, 3.6), "life": 3.5})`
func spawn(kind: String, pos: Vector3, opts: Dictionary = {}) -> Node3D:
	var key: String = kind.to_lower()
	if key in GORE_KINDS and not blood_enabled:
		return null
	var slot: Dictionary = _take()
	var node: MeshInstance3D = slot["node"]
	var mat: StandardMaterial3D = slot["mat"]
	node.mesh = _mesh_for(key)
	var size: Vector2 = opts.get("size", DEFAULT_SIZE.get(key, Vector2(1.0, 1.0)))
	var extra: float = float(opts.get("scale", 1.0))
	size *= maxf(extra, 0.05)
	var yaw: float = float(opts.get("yaw", randf() * TAU))
	# высота — строго по номеру слота, без случайного разброса
	var y: float = Layers.trace_y(int(slot.get("rung", 0)))
	node.visible = true
	node.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, y, pos.z))
	node.scale = Vector3(maxf(size.x, 0.05), 1.0, maxf(size.y, 0.05))
	var col: Color = opts.get("color", DEFAULT_COLOR.get(key, Color("c8a468")))
	col.a = clampf(float(opts.get("alpha", 0.55)), 0.0, 1.0)
	mat.albedo_color = col
	var kind_rank: int = int(KIND_PRIO.get(key, 0))
	mat.render_priority = PRIO_RING if key == "ring" else Layers.PRIO_TRACE + kind_rank
	# у продолговатых следов мягкая кромка из общей точки, у колец и сетки —
	# честная геометрия, там текстура только размазала бы рисунок
	if key in ["groove", "trench", "line", "smear", "print", "soot"]:
		mat.albedo_texture = FxScript.soft_dot()
	else:
		mat.albedo_texture = null
	var life: float = clampf(float(opts.get("life", 2.5)), 0.35, 6.0)
	var hold: float = clampf(float(opts.get("hold", 0.55)), 0.0, 0.95)
	var grow: float = float(opts.get("grow", 0.0))
	var tw: Tween = create_tween()
	if grow > 0.0:
		tw.parallel().tween_property(node, "scale", node.scale * (1.0 + grow), life) \
			.set_ease(Tween.EASE_OUT)
	if hold > 0.0:
		tw.tween_interval(life * hold)
	tw.tween_property(mat, "albedo_color:a", 0.0, maxf(life * (1.0 - hold), 0.05)) \
		.set_ease(Tween.EASE_IN)
	tw.tween_callback(_release.bind(slot))
	slot["tween"] = tw
	slot["kind"] = key
	return node


## Сколько следов сейчас лежит на песке (для проверок и отладки).
func active_count() -> int:
	return active.size()


## Сколько живых следов конкретного вида: проверки читаются как «на песке есть
## траншея», а не как «какой-то узел существует».
func count_of(kind: String) -> int:
	var n := 0
	var k: String = kind.to_lower()
	for slot in active:
		var s: Dictionary = slot
		if str(s.get("kind", "")) == k:
			n += 1
	return n


func clear_all() -> void:
	var i := active.size() - 1
	while i >= 0:
		_release(active[i])
		i -= 1


# --------------------------------------------------------------- пул

func _take() -> Dictionary:
	if not _free.is_empty():
		var slot: Dictionary = _free.pop_back()
		active.append(slot)
		slot["rung"] = active.size() - 1
		return slot
	if active.size() >= MAX_ACTIVE:
		# самый старый след уступает место новому: пул не растёт, память не течёт
		var old: Dictionary = active.pop_front()
		_kill_tween(old)
		active.append(old)
		old["rung"] = active.size() - 1
		return old
	var mi := MeshInstance3D.new()
	mi.name = "SandTrace"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.visible = false
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1, 1, 1, 1)
	# плоский настил не пишет глубину: он не должен спорить с песком и с
	# соседними следами, порядок задаётся render_priority
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mi.material_override = mat
	add_child(mi)
	var slot := {"node": mi, "mat": mat, "tween": null, "kind": "", "rung": active.size()}
	active.append(slot)
	return slot


func _kill_tween(slot: Dictionary) -> void:
	var tw = slot.get("tween", null)
	if tw != null and is_instance_valid(tw):
		tw.kill()
	slot["tween"] = null


func _release(slot: Dictionary) -> void:
	_kill_tween(slot)
	var node = slot.get("node", null)
	if node != null and is_instance_valid(node):
		node.visible = false
	active.erase(slot)
	if not _free.has(slot):
		_free.append(slot)


# --------------------------------------------------------------- меши

func _mesh_for(kind: String) -> Mesh:
	if _mesh_cache.has(kind):
		return _mesh_cache[kind]
	var im := ImmediateMesh.new()
	match kind:
		"ring":
			_annulus(im, 0.80, 1.0, 44)
		"crater":
			_annulus(im, 0.30, 1.0, 36)
			_radial_cracks(im, 0.24, 1.0, 11)
		"sickle":
			# рваная дуга на 210°: борозда, которую оставляет зацеп крюка
			_annulus_arc(im, 0.78, 1.0, -105.0, 105.0, 40)
		"net":
			_net_weave(im, 7)
		"cross":
			_quad(im, 0.24, 1.0)
			_quad_rotated(im, 0.24, 0.85, PI * 0.5)
		"print":
			_quad(im, 0.74, 1.0)
		_:
			_quad(im, 1.0, 1.0)
	_mesh_cache[kind] = im
	return im


func _quad(im: ImmediateMesh, w: float, l: float) -> void:
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var hw := w * 0.5
	var hl := l * 0.5
	im.surface_set_uv(Vector2(0.0, 0.0))
	im.surface_add_vertex(Vector3(-hw, 0.0, -hl))
	im.surface_set_uv(Vector2(1.0, 0.0))
	im.surface_add_vertex(Vector3(hw, 0.0, -hl))
	im.surface_set_uv(Vector2(0.0, 1.0))
	im.surface_add_vertex(Vector3(-hw, 0.0, hl))
	im.surface_set_uv(Vector2(1.0, 1.0))
	im.surface_add_vertex(Vector3(hw, 0.0, hl))
	im.surface_end()


func _quad_rotated(im: ImmediateMesh, w: float, l: float, yaw: float) -> void:
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var hw := w * 0.5
	var hl := l * 0.5
	var b := Basis(Vector3.UP, yaw)
	var corners := [
		Vector3(-hw, 0.0, -hl), Vector3(hw, 0.0, -hl),
		Vector3(-hw, 0.0, hl), Vector3(hw, 0.0, hl),
	]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]
	var i := 0
	while i < 4:
		im.surface_set_uv(uvs[i])
		im.surface_add_vertex(b * corners[i])
		i += 1
	im.surface_end()


## Кольцо-аннулус: от внутреннего радиуса к внешнему, с плавной яркостью от
## кромки к центру полосы (vertex color), поэтому руническое кольцо читается
## как светящаяся полоса, а не как залитый блин.
func _annulus(im: ImmediateMesh, inner: float, outer: float, segments: int) -> void:
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var i := 0
	while i <= segments:
		var a := TAU * float(i) / float(segments)
		var dir := Vector3(cos(a), 0.0, sin(a))
		im.surface_set_color(Color(1, 1, 1, 1))
		im.surface_add_vertex(dir * inner)
		im.surface_set_color(Color(1, 1, 1, 0.35))
		im.surface_add_vertex(dir * outer)
		i += 1
	im.surface_end()


## Дуга-аннулус: та же полоса, но не на полный круг — полукруглая борозда.
func _annulus_arc(im: ImmediateMesh, inner: float, outer: float,
		from_deg: float, to_deg: float, segments: int) -> void:
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var i := 0
	while i <= segments:
		var k := float(i) / float(segments)
		var a := deg_to_rad(lerpf(from_deg, to_deg, k))
		var dir := Vector3(sin(a), 0.0, cos(a))
		# мягкие концы дуги: крайние сегменты почти прозрачны
		var edge: float = clampf(minf(k, 1.0 - k) * 6.0, 0.15, 1.0)
		im.surface_set_color(Color(1, 1, 1, edge))
		im.surface_add_vertex(dir * inner)
		im.surface_set_color(Color(1, 1, 1, edge * 0.45))
		im.surface_add_vertex(dir * outer)
		i += 1
	im.surface_end()


func _radial_cracks(im: ImmediateMesh, inner: float, outer: float, count: int) -> void:
	var i := 0
	while i < count:
		var a := TAU * float(i) / float(count) + randf_range(-0.08, 0.08)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var w := 0.045
		var r0 := inner * randf_range(0.9, 1.15)
		var r1 := outer * randf_range(0.85, 1.0)
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		im.surface_set_color(Color(0.05, 0.03, 0.02, 1.0))
		im.surface_add_vertex(dir * r0 - side * w)
		im.surface_add_vertex(dir * r0 + side * w)
		im.surface_set_color(Color(0.05, 0.03, 0.02, 0.15))
		im.surface_add_vertex(dir * r1 - side * w * 0.4)
		im.surface_add_vertex(dir * r1 + side * w * 0.4)
		im.surface_end()
		i += 1


## Сеть ретиария, лежащая на песке: ромбическая ячейка из верёвок, а не
## сплошное полотно. Линии обрезаются по квадрату 1×1, поэтому масштаб ноды
## остаётся честным размером сети.
func _net_weave(im: ImmediateMesh, strands: int) -> void:
	var n := maxi(strands, 3)
	var i := 0
	while i <= n:
		var t: float = -0.5 + 1.0 / float(n) * float(i)
		_net_line(im, t, 1.0)
		_net_line(im, t, -1.0)
		i += 1


## Отрезок прямой `y = offset + slope·x` внутри квадрата [-0.5, 0.5]².
func _net_line(im: ImmediateMesh, offset: float, slope: float) -> void:
	var pts: Array = []
	for x in [-0.5, 0.5]:
		var y: float = offset + slope * float(x)
		if absf(y) <= 0.5:
			pts.append(Vector3(float(x), 0.0, y))
	for y2 in [-0.5, 0.5]:
		var x2: float = (float(y2) - offset) / slope
		if absf(x2) <= 0.5:
			pts.append(Vector3(x2, 0.0, float(y2)))
	if pts.size() >= 2:
		_strip(im, pts[0], pts[1], 0.0055, Color(0.85, 0.88, 0.92, 0.92))


func _strip(im: ImmediateMesh, a: Vector3, b: Vector3, w: float, color: Color) -> void:
	var dir: Vector3 = (b - a)
	if dir.length_squared() < 0.0001:
		return
	var side := Vector3(-dir.z, 0.0, dir.x).normalized() * w
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	im.surface_set_color(color)
	im.surface_add_vertex(a + side)
	im.surface_add_vertex(a - side)
	im.surface_add_vertex(b + side)
	im.surface_add_vertex(b - side)
	im.surface_end()
