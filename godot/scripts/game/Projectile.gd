extends Node3D
## Simple straight-line projectile for javelins and arrows.

const Talents = preload("res://scripts/data/TalentsData.gd")

var arena = null
var source = null
var dir: Vector3 = Vector3.FORWARD
var speed: float = 24.0
var damage: float = 10.0
var life: float = 2.4
var hit_radius: float = 0.5
var tint: Color = Color.WHITE
var reflected: bool = false
## Round 47 — кто выпустил снаряд. Парирование возвращает его ТОЧНО в стрелка
## (по его текущей позиции), а не «примерно назад»; если стрелок уже мёртв —
## снаряд летит обратно по исходной линии.
var attacker_ref = null
## Насколько отражённый снаряд быстрее исходного (бриф: +25–35 %).
const REFLECT_SPEED_MULT := 1.30
## «Солнечный диск»: a reflected missile flies half again as fast and sets the
## target alight on impact.
var ignites: bool = false
## Round 51 — «рикошет»: сколько раз снаряд может отскочить в следующую цель.
var bounces: int = 0
## «Пилум с огнём»: поджог цели на попадании ({} — не поджигает).
var ignite = {}
## Кого снаряд уже задел: рикошет не бьёт одну и ту же цель дважды.
var _hit_ids: Array = []
var _mat: StandardMaterial3D = null


func setup(arena_ref, source_ref, origin: Vector3, direction: Vector3, dmg: float, color: Color, proj_speed: float = 24.0) -> void:
	arena = arena_ref
	source = source_ref
	attacker_ref = source_ref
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
##
## Round 47 — «домой» означает «точно в стрелка»: вектор считается по его
## ТЕКУЩЕЙ позиции (он мог сдвинуться, пока снаряд летел), скорость растёт на
## 30 %, а владелец меняется так, чтобы снаряд бил врагов. Если стрелок к
## моменту парирования мёртв, снаряд честно летит назад по исходной линии.
func reflect(new_source) -> void:
	var aim := _attacker_aim()
	source = new_source
	damage *= 2.0
	speed *= REFLECT_SPEED_MULT
	if aim == Vector3.INF:
		dir = -dir
	elif (aim - position).length_squared() > 0.0001:
		dir = (aim - position).normalized()
	reflected = true
	life = maxf(life, 1.8)
	# «Солнечный диск»: the sun disc talent turns the comeback into a fast,
	# burning dart instead of a slow lob back down the lane
	if Save.has_talent("reflect_fire"):
		var def: Dictionary = Talents.get_talent("reflect_fire")
		var lv: int = Save.get_talent_level("reflect_fire")
		speed *= Talents.value_at(def, "speed_mult", lv, 1.5)
		ignites = true
		tint = Color("ffb347")
	else:
		tint = Color("5ef0c0")
	if _mat != null:
		_mat.albedo_color = tint
		_mat.emission = tint
		_mat.emission_energy_multiplier = 3.2
	look_at(position + dir, Vector3.UP)


## Текущая точка прицеливания — грудь стрелка; `Vector3.INF`, если его нет.
func _attacker_aim() -> Vector3:
	if attacker_ref == null or not is_instance_valid(attacker_ref):
		return Vector3.INF
	if attacker_ref.has_method("is_alive") and not bool(attacker_ref.is_alive()):
		return Vector3.INF
	return (attacker_ref as Node3D).position + Vector3(0.0, 1.05, 0.0)


## Первое тело на отрезке пути. Отражённый снаряд летит быстрее (до 60 м/с),
## поэтому проверка идёт по ОТРЕЗКУ кадра, а не по точке: иначе на скорости он
## проскакивал бы сквозь бойца, вставшего на линии.
func _first_target(from: Vector3, to: Vector3):
	if arena == null:
		return null
	var best = null
	var best_k := 1.0001
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var ab := b - a
	var seg2 := ab.length_squared()
	for t in arena.hostiles_of(source):
		if t == null or not is_instance_valid(t):
			continue
		var c := Vector2(t.position.x, t.position.z)
		var k := 0.0
		if seg2 > 0.000001:
			k = clampf((c - a).dot(ab) / seg2, 0.0, 1.0)
		var closest := a + ab * k
		if closest.distance_to(c) <= hit_radius + float(t.radius) and k <= best_k:
			best_k = k
			best = t
	return best


## Ищет следующую цель рядом и разворачивает снаряд в неё. Возвращает false,
## если рядом никого нет — тогда снаряд гаснет как обычно.
func _bounce_off(prev) -> bool:
	if arena == null or prev == null or not is_instance_valid(prev):
		return false
	var best = null
	var best_d := 7.0
	for t in arena.hostiles_of(source):
		if t == null or not is_instance_valid(t) or not t.is_alive():
			continue
		if _hit_ids.has(int(t.get_instance_id())):
			continue
		var d: float = position.distance_to(t.position)
		if d < best_d:
			best_d = d
			best = t
	if best == null:
		return false
	var to: Vector3 = best.position - position
	to.y = 0.0
	if to.length_squared() < 0.0004:
		return false
	bounces -= 1
	dir = to.normalized()
	position += dir * 0.25
	life = maxf(life, 1.4)
	if arena != null:
		arena.fx_sparks(position, dir, tint)
	return true


func _process(delta: float) -> void:
	if arena == null:
		queue_free()
		return
	var from: Vector3 = position
	position += dir * speed * delta
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	var victim = _first_target(from, position)
	if victim != null:
		# Round 42: у снаряда нет FSM удара, поэтому парирование стрелы не
		# подчиняется правилу «только WINDUP/STRIKE»
		var res: Dictionary = victim.take_damage(damage, position, source,
			{"knock": 3.0, "projectile": true})
		if bool(res.get("parried", false)):
			# Round 47 — щит принял снаряд на окно парирования: тот уходит
			# обратно в стрелка, а любой враг на линии честно ловит его первым
			reflect(victim)
			if arena != null:
				arena.fx_sparks(position, dir, tint)
			return
		if ignites and victim.has_method("apply_burn") and bool(victim.get("alive")):
			var def: Dictionary = Talents.get_talent("reflect_fire")
			var lv: int = Save.get_talent_level("reflect_fire")
			victim.apply_burn(Talents.value_at(def, "burn_dps", lv, 9.0), Talents.value_at(def, "burn_time", lv, 3.0))
			arena.fx_brazier_embers(position)
		if ignite.size() > 0 and victim.has_method("apply_burn") and bool(victim.get("alive")):
			victim.apply_burn(float(ignite.get("dps", 5.0)), float(ignite.get("sec", 2.5)))
		arena.fx_blood(position, dir)
		_hit_ids.append(int(victim.get_instance_id()))
		# Round 51 — РИКОШЕТ: копьё не гаснет на первом теле, а уходит в
		# следующего врага рядом. Тот же снаряд, та же скорость — только новая
		# цель, поэтому «второй пилум» не требует второй системы частиц.
		if bounces > 0 and _bounce_off(victim):
			return
		queue_free()
		return
	if Vector2(position.x, position.z).length() > arena.arena_radius() + 3.0:
		queue_free()
