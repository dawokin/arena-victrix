extends Node
## Round 48 — отладочный слой арены по **F3** (плагин Debug Draw 3D `1.4.5`).
##
## Что рисуется, пока слой включён:
##   * опасные зоны арены (`hazards` + узлы группы `hazards`) — цилиндр зоны;
##   * слоты атак: шар над каждым врагом (красный — токен есть, серый — нет)
##     и жёлтая линия до его цели;
##   * сектор спины: два луча под ±полуугол вокруг оси «назад» у каждого врага,
##     ровно по тому же порогу скалярного произведения, что и в ударе;
##   * хитбокс текущего удара игрока — голубая сфера по дальности.
##
## Всё живёт за `OS.is_debug_build()`: в релизной сборке слой не включается
## вообще, а сам скрипт грузится только если GDExtension на месте
## (`ClassDB.class_exists("DebugDraw3D")`), поэтому платформа без библиотеки
## просто остаётся без отладки, но не падает.
##
## Скрипт не тянет за собой `DebugDraw3D` на этапе парсинга: его грузит арена
## через `load()` и только когда класс зарегистрирован.

## Порог «я в спине» — тот же, что у удара (`GladiatorController.BACKSTAB_DOT`).
const BACKSTAB_DOT := -0.35

const COLOR_ZONE := Color(1.0, 0.27, 0.0, 0.9)
const COLOR_TOKEN := Color(1.0, 0.1, 0.1, 0.9)
const COLOR_NO_TOKEN := Color(0.6, 0.6, 0.6, 0.7)
const COLOR_TARGET := Color(1.0, 0.9, 0.1, 0.9)
const COLOR_BACK := Color(0.98, 0.35, 0.75, 0.8)
const COLOR_HITBOX := Color(0.2, 0.95, 1.0, 0.8)

var arena: Node3D = null
var enabled: bool = false
## Сколько кадров слой уже прожил — по нему автотест видит, что `_process` идёт.
var frames: int = 0
## Сколько примитивов нарисовано в последнем кадре (для автотеста).
var drawn: int = 0

var _tokens: Node = null


func _ready() -> void:
	name = "DebugOverlay"
	set_process(false)


## Класс GDExtension зарегистрирован? Если нет, слой не создаётся.
static func available() -> bool:
	return ClassDB.class_exists("DebugDraw3D")


func bind(scene: Node3D) -> void:
	arena = scene
	_tokens = get_node_or_null("/root/Tokens")


func set_enabled(value: bool) -> void:
	enabled = value
	set_process(value)
	drawn = 0
	if not value:
		_clear()


func toggle() -> bool:
	set_enabled(not enabled)
	return enabled


func _clear() -> void:
	# у Debug Draw 3D нет накопления между кадрами: слой просто перестаёт
	# звать рисование, и следующий кадр уже чистый
	drawn = 0


func _process(_delta: float) -> void:
	frames += 1
	if not enabled:
		return
	if not OS.is_debug_build():
		# релизная сборка: тихо выключаемся, даже если кто-то включил флаг
		set_enabled(false)
		return
	if arena == null or not is_instance_valid(arena):
		return
	_draw_scene()


func _draw_scene() -> void:
	drawn = 0
	_draw_hazards()
	_draw_tokens()
	_draw_backstab()
	_draw_hitbox()


func _draw_hazards() -> void:
	var zones: Array = []
	for h in arena.get("hazards"):
		if typeof(h) == TYPE_DICTIONARY and h.has("pos"):
			zones.append([Vector3(h["pos"]), float(h.get("radius", 1.0))])
	# узлы-зоны (они же цель ИИ) — на случай, если словарь уже отработал
	for node in get_tree().get_nodes_in_group("hazards"):
		var n3 := node as Node3D
		if n3 == null:
			continue
		var r_v: Variant = n3.get("radius")
		zones.append([n3.global_position, 1.0 if r_v == null else float(r_v)])
	for z in zones:
		var pos: Vector3 = z[0]
		var rad: float = z[1]
		# цилиндр плагина в 1.4.5 ждёт свой набор аргументов, а «пятно» зоны на
		# песке рисуется тем же способом, что и в README плагина: плоский бокс
		DebugDraw3D.draw_box(pos + Vector3.UP * 0.03, Quaternion.IDENTITY,
			Vector3(rad * 2.0, 0.06, rad * 2.0), COLOR_ZONE)
		drawn += 1


func _draw_tokens() -> void:
	for f in arena.get("fighters"):
		# мёртвый боец может быть уже освобождён: проверка ДО приведения типа,
		# иначе `as Node3D` бросает «trying to cast a freed object»
		if f == null or not is_instance_valid(f):
			continue
		var e := f as Node3D
		if e == null:
			continue
		if str(e.get("faction")) != "enemy":
			continue
		if e.has_method("is_alive") and not bool(e.is_alive()):
			continue
		var has_token: bool = _tokens != null and _tokens.has_method("has_token") \
			and bool(_tokens.call("has_token", e))
		var head := e.global_position + Vector3.UP * 2.2
		# слот атаки: кубик над головой — красный, если токен есть
		DebugDraw3D.draw_box(head, Quaternion.IDENTITY, Vector3(0.24, 0.24, 0.24),
			COLOR_TOKEN if has_token else COLOR_NO_TOKEN)
		drawn += 1
		var target := e.get("target") as Node3D
		if target != null and is_instance_valid(target):
			DebugDraw3D.draw_line(e.global_position + Vector3.UP * 0.4,
				target.global_position + Vector3.UP * 1.0, COLOR_TARGET)
			drawn += 1


## Сектор спины: угол между «лицом» врага и направлением на него. Порог общий с
## ударом (`BACKSTAB_DOT`), поэтому лучи показывают ровно ту зону, где удар
## засчитается в спину.
func _draw_backstab() -> void:
	var half := acos(clampf(-BACKSTAB_DOT, -1.0, 1.0))
	for f in arena.get("fighters"):
		if f == null or not is_instance_valid(f):
			continue
		var e := f as Node3D
		if e == null:
			continue
		if str(e.get("faction")) != "enemy":
			continue
		if e.has_method("is_alive") and not bool(e.is_alive()):
			continue
		var face: Vector3 = Vector3.FORWARD
		if e.has_method("forward"):
			face = e.call("forward")
		face.y = 0.0
		if face.length_squared() < 0.0001:
			continue
		face = face.normalized()
		var back := -face
		var reach := 2.4
		for side in [-1.0, 1.0]:
			var dir := back.rotated(Vector3.UP, half * float(side))
			DebugDraw3D.draw_line(e.global_position + Vector3.UP * 0.05,
				e.global_position + dir * reach + Vector3.UP * 0.05, COLOR_BACK)
			drawn += 1


func _draw_hitbox() -> void:
	var p: Variant = arena.get("player")
	if p == null or not is_instance_valid(p):
		return
	var reach_v: Variant = p.get("attack_range")
	var reach: float = 2.0 if reach_v == null else float(reach_v)
	var mid: Vector3 = (p as Node3D).global_position + Vector3.UP * 1.1
	DebugDraw3D.draw_box(mid, Quaternion.IDENTITY,
		Vector3(maxf(reach, 0.4) * 2.0, 0.9, maxf(reach, 0.4) * 2.0), COLOR_HITBOX)
	drawn += 1
