extends Node
## Round 42 — режиссёр учебного полигона.
##
## Семь коротких шагов, по одному подобранному противнику на шаг. На каждом
## шаге: спавн манекена → подсказка сверху по центру с подсветкой клавиш →
## проверка РЕАЛЬНОГО события из боевого кода → следующий шаг.
##
## Режиссёр ничего не «нажимает» за игрока и не считает убийства: события
## приходят из `GladiatorController` (рывок, попадание, парирование, таран, Q)
## и из `Enemy` (промах по неуязвимому), а смерть противника — сигналом `died`.
##
## Кто вызывает: `Arena` создаёт режиссёра только при `run.training` и
## пересылает ему события через `tutorial_notify()`.

signal step_started(index: int, total: int, title: String)
signal step_completed(index: int, total: int)
signal finished()

const Steps = preload("res://scripts/game/TutorialSteps.gd")

## Насколько близко нужно подойти к кольцу, чтобы шаг движения считался пройденным.
const MARKER_RADIUS := 1.15
## Манекены-«бессмертные» держат полный пул, пока шаг не закрыт.
const DUMMY_HEAL := 0.0
## Задержка между подсказкой и следующим шагом: даёт увидеть «ПРОЙДЕНО».
const STEP_GAP := 0.55

var arena = null
var hud = null
var index: int = -1
var progress: int = 0
var completed: bool = false
var events: Array = []
var marker: Node3D = null
var marker_passed: bool = false
var dashed: bool = false
var parry_done: bool = false
var backstab_done: bool = false
var ability_used: bool = false
var kills: int = 0
var _hp_at_step: float = 0.0
var _spawned: Array = []
var _busy: float = 0.0
var _pulse: float = 0.0


func total() -> int:
	return Steps.count()


func current_step() -> Dictionary:
	return Steps.get_step(index)


func step_id() -> String:
	return Steps.id_of(index)


func begin() -> void:
	index = -1
	progress = 0
	completed = false
	events = []
	_advance()


# ------------------------------------------------------------------ события

## Единственный вход событий. `kind`: dash | hit | parry | ability |
## dodge | move_marker | kill. Всё, что не относится к текущему шагу, просто
## пишется в журнал — шаг нельзя закрыть «чужим» действием.
func notify(kind: String, info: Dictionary = {}) -> void:
	if completed or index < 0 or index >= total():
		return
	events.append({"step": index, "id": step_id(), "kind": kind, "info": info})
	match step_id():
		"move":
			if kind == "move_marker":
				marker_passed = true
				_paint()
			elif kind == "dash":
				dashed = true
			if marker_passed and dashed:
				_advance()
		"combo":
			if kind == "hit" and not bool(info.get("blocked", false)):
				_bump()
		"parry":
			if kind == "parry":
				_bump()
		"parry_backstab":
			# Round 47 — шаг закрывает только связка целиком: сначала парирование
			# (враг оглушён на 2.2 с), затем удар В СПИНУ по этому же оглушённому.
			# Фронтальный удар или удар по неоглушённому не считаются.
			if kind == "parry":
				if not parry_done:
					parry_done = true
					if arena != null:
						arena.fx_tag(_player_pos() + Vector3(0, 2.9, 0),
							Loc.t("tutorial.stun_tag"), Color("1cff85"))
				_paint()
			elif kind == "hit" and parry_done and bool(info.get("back", false)) 					and bool(info.get("stunned", false)):
				backstab_done = true
				if arena != null:
					arena.fx_tag(_player_pos() + Vector3(0, 2.6, 0), "BACKSTAB!",
						Color("f472b6"))
				_bump()
		"dodge":
			if kind == "dodge":
				_bump()
		"ability":
			if kind == "ability":
				ability_used = true
				_paint()
			elif kind == "kill":
				_bump()
		"duel":
			if kind == "kill":
				_bump()


func _bump() -> void:
	var st: Dictionary = current_step()
	var need: int = maxi(1, int(st.get("need", 1)))
	progress += 1
	if arena != null:
		SFXManager.play_front("ui_click", -8.0, 1.06)
	if progress >= need:
		_advance()
	else:
		_paint()


# -------------------------------------------------------------------- шаги

func _advance() -> void:
	step_completed.emit(index, total())
	_clear_step()
	index += 1
	if index >= total():
		_finish()
		return
	progress = 0
	marker_passed = false
	dashed = false
	parry_done = false
	backstab_done = false
	ability_used = false
	kills = 0
	_busy = STEP_GAP
	_hp_at_step = _player_hp()
	var st: Dictionary = current_step()
	_build_marker(st)
	_spawn_step(st)
	set_process(true)
	_paint()
	step_started.emit(index, total(), Loc.t(Steps.title_key(index)))


func _finish() -> void:
	if completed:
		return
	completed = true
	_clear_step()
	set_process(false)
	if hud != null:
		hud.tutorial_show(total(), total(), Loc.t("tutorial.done.title"),
			Loc.t("tutorial.done.hint"), [], "")
	finished.emit()
	if arena != null:
		arena.finish_tutorial()


func _clear_step() -> void:
	for e in _spawned:
		if e != null and is_instance_valid(e):
			e.queue_free()
	_spawned = []
	if marker != null and is_instance_valid(marker):
		marker.queue_free()
	marker = null


## Кольцо на песке для шага движения: два тора и мягкий столб света.
func _build_marker(st: Dictionary) -> void:
	if not bool(st.get("marker", false)) or arena == null or arena.player == null:
		return
	var player = arena.player
	var fwd: Vector3 = player.forward()
	marker = Node3D.new()
	marker.name = "TutorialMarker"
	marker.position = player.position + fwd * 4.2
	arena.add_child(marker)
	var gold: Color = Color("f0b64b")
	var ring_a := MeshInstance3D.new()
	ring_a.name = "MarkerRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.02
	ring_a.mesh = torus
	ring_a.material_override = _glow(gold, 1.6)
	ring_a.position = Vector3(0, 0.06, 0)
	marker.add_child(ring_a)
	var ring_b := MeshInstance3D.new()
	ring_b.name = "MarkerInner"
	var torus_b := TorusMesh.new()
	torus_b.inner_radius = 0.34
	torus_b.outer_radius = 0.44
	ring_b.mesh = torus_b
	ring_b.material_override = _glow(Color("ffe9b0"), 1.2)
	ring_b.position = Vector3(0, 0.06, 0)
	marker.add_child(ring_b)
	var column := MeshInstance3D.new()
	column.name = "MarkerColumn"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.62
	cyl.bottom_radius = 0.62
	cyl.height = 2.4
	cyl.radial_segments = 16
	cyl.cap_top = false
	cyl.cap_bottom = false
	column.mesh = cyl
	column.material_override = _glow(Color(0.95, 0.72, 0.30, 0.22), 0.8)
	column.position = Vector3(0, 1.2, 0)
	marker.add_child(column)


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = Color(color.r, color.g, color.b)
	mat.emission_energy_multiplier = energy
	return mat


## Один подобранный противник на шаг (или группа для шага Q).
func _spawn_step(st: Dictionary) -> void:
	var arch := str(st.get("enemy", ""))
	if arch == "" or arena == null or arena.player == null:
		return
	var count: int = int(st.get("group", 0))
	if count <= 0:
		count = 1
	var before: int = arena.fighters.size()
	var i := 0
	while i < count:
		arena.spawn_enemy(arch, false, "", "enemy")
		i += 1
	var spawned: Array = arena.fighters.slice(before)
	var slot := 0
	for e in spawned:
		if e == null or not is_instance_valid(e):
			continue
		_setup_enemy(e, st, slot)
		slot += 1
		_spawned.append(e)
		if e.has_signal("died"):
			e.died.connect(_on_enemy_died.bind(e))


func _setup_enemy(e, st: Dictionary, slot: int) -> void:
	var player = arena.player
	var fwd: Vector3 = player.forward()
	var right: Vector3 = Vector3(fwd.z, 0.0, -fwd.x)
	var offset: Vector3 = fwd * 2.2
	if int(st.get("group", 0)) > 1:
		offset = fwd * 2.6 + right * (float(slot) - 1.0) * 1.15
	e.position = player.position + offset
	e.face_towards(player.position)
	e.spawn_invuln = 0.0
	e.spawn_grace = 0.0
	e.model.scale = Vector3.ONE * e.body_scale
	if bool(st.get("immortal", false)):
		e.max_hp = maxf(e.max_hp, 600.0)
		e.hp = e.max_hp
		e.damage = maxf(4.0, e.damage * 0.35)
	if bool(st.get("weaken", false)):
		e.max_hp = 26.0
		e.hp = 26.0
		e.damage = 2.0
	if bool(st.get("duel", false)):
		e.max_hp = minf(e.max_hp, 90.0)
		e.hp = e.max_hp
	if e.telegraph != null:
		e.force_parryable = bool(st.get("green", false))
	if bool(st.get("guard", false)):
		e.blocking = true
		e.block_timer = 999.0
	if bool(st.get("red", false)):
		e.parryable = false
		e.force_parryable = false
	e.attack_timer = 0.6
	e.refresh_health_bar()


func _on_enemy_died(_who, e) -> void:
	if completed or e == null:
		return
	if not _spawned.has(e):
		return
	var st: Dictionary = current_step()
	if bool(st.get("duel", false)):
		notify("kill", {"enemy": e})
		return
	if step_id() == "ability":
		# каждое тело группы — один шаг прогресса: шаг закрывают двое из трёх
		kills += 1
		notify("kill", {"enemy": e})


# ------------------------------------------------------------------ каждый кадр

func _process(delta: float) -> void:
	if completed or index < 0 or index >= total():
		set_process(false)
		return
	_pulse += delta
	if _busy > 0.0:
		_busy = maxf(0.0, _busy - delta)
	_keep_marker()
	_keep_dummies()
	if arena == null or arena.player == null:
		return
	match step_id():
		"move":
			if not marker_passed and marker != null and is_instance_valid(marker):
				var a: Vector3 = arena.player.position
				var b: Vector3 = marker.position
				if Vector2(a.x - b.x, a.z - b.z).length() <= MARKER_RADIUS:
					notify("move_marker", {})
		"dodge":
			# оступился — шаг не засчитан: лечим и повторяем
			if _player_hp() < _hp_at_step - 0.5:
				_hp_at_step = _player_hp()
				arena.banner(Loc.t("tutorial.retry"))


func _keep_marker() -> void:
	if marker == null or not is_instance_valid(marker):
		return
	var t: float = _pulse
	marker.rotation.y = t * 0.8
	var s: float = 1.0 + sin(t * 3.0) * 0.06
	marker.scale = Vector3(s, 1.0, s)


## Манекены обязаны дожить до конца шага: их пул подкачивается, телеграф
## держится в нужном цвете, а для шага парирования удар повторяется.
func _keep_dummies() -> void:
	var st: Dictionary = current_step()
	for e in _spawned:
		if e == null or not is_instance_valid(e) or not e.alive:
			continue
		if bool(st.get("immortal", false)):
			e.hp = e.max_hp
		if bool(st.get("green", false)):
			e.force_parryable = true
		if bool(st.get("red", false)):
			e.parryable = false
			e.force_parryable = false
		if bool(st.get("guard", false)) and not parry_done:
			e.blocking = true
			e.block_timer = 999.0
		if step_id() == "parry" or step_id() == "dodge" or step_id() == "parry_backstab":
			# предсказуемый ритм: удар не реже, чем раз в 1.6 с
			if e.attack_timer > 1.6 and e.state == "idle":
				e.attack_timer = 1.6


func _drop_guard() -> void:
	for e in _spawned:
		if e == null or not is_instance_valid(e):
			continue
		# после тарана гард сломан до конца шага: цель больше не «залипает» в блок
		e.block_skill = 0.0
		e.blocking = false
		e.block_timer = 0.0
		# после тарана цель стоит спиной к игроку не сразу: она оглушена
		e.stun_t = maxf(e.stun_t, 2.0)
		e._set_state("stagger")


# ------------------------------------------------------------------- подсказки

func _paint() -> void:
	if hud == null or current_step().is_empty():
		return
	var st: Dictionary = current_step()
	var hint := Loc.t(Steps.hint_key(index))
	if step_id() == "parry_backstab" and parry_done and not backstab_done:
		hint = Loc.t("tutorial.step.4.after")
	if step_id() == "ability" and ability_used and kills <= 0:
		hint = Loc.t("tutorial.step.6.after")
	var prog := "%d / %d" % [mini(progress, int(st.get("need", 1))), int(st.get("need", 1))]
	var keys: Array = st.get("keys", [])
	hud.tutorial_show(index + 1, total(), Loc.t(Steps.title_key(index)), hint, keys, prog)


func _player_hp() -> float:
	if arena == null or arena.player == null:
		return 0.0
	return float(arena.player.hp)


func _player_pos() -> Vector3:
	if arena == null or arena.player == null:
		return Vector3.ZERO
	return arena.player.position


## Сводка для автотеста: шаг, прогресс, сколько событий пришло.
func snapshot() -> Dictionary:
	return {
		"index": index, "total": total(), "id": step_id(),
		"progress": progress, "completed": completed,
		"events": events.size(), "spawned": _spawned.size(),
		"marker": marker != null and is_instance_valid(marker),
	}
