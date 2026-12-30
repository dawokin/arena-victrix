extends "res://scripts/game/Fighter.gd"
## Hostile gladiator AI (also used for summoned allies). Approach, circle,
## telegraphed windup (green = parryable, red = not), strike, recover, block.

const Enemies = preload("res://scripts/data/Enemies.gd")
const Talents = preload("res://scripts/data/TalentsData.gd")
const Difficulty = preload("res://scripts/data/Difficulty.gd")

var target = null
var arch_id: String = "pit_fighter"
var ally_ttl: float = 0.0
var ranged: bool = false
var telegraph: EnemyTelegraphComponent = null
var heat: ArmorHeatComponent = null
var telegraph_locked: bool = false
var strafe_dir: float = 1.0
var ai_t: float = 0.0
var block_timer: float = 0.0
var parryable: bool = true
var trait_speed: float = 1.0
var trait_damage: float = 1.0
var trait_hp: float = 1.0
var home: Vector3 = Vector3.ZERO
var preferred_range: float = 2.0
var block_skill: float = 0.0
var _spawn_t: float = 0.0
## Round 42 — учебный полигон: враг обязан бить ЗЕЛЁНЫМ ударом, чтобы шаг
## «блок и парирование» можно было пройти по-честному, а не по удаче.
var force_parryable: bool = false
## Round 20: the Glory Strike marker — a pulsing gold/crimson diamond over any
## foe that is broken enough to be executed.
var exec_marker: MeshInstance3D = null
var _exec_mat: StandardMaterial3D = null

## ---------------------------------------------------------------- Round 46
## Избегание опасных зон и отход после удара.
##
## Правило: враг НИКОГДА сам не заходит в костёр, жаровню или на колья — на
## любой сложности. Урон от огня он получает только тогда, когда его туда
## затолкали: толчок `G`, рывок, удар с отбросом или сеть. Поэтому избегание
## живёт в steering каждого кадра, а не в «умном» решении раз в секунду.
const HAZARD_GROUP := "hazards"
## Радиус, на котором включается сила отталкивания (метры от края зоны).
const HAZARD_AVOID_RADIUS := 2.6
## Сила отталкивания в долях скорости: 2.4 перебивает любой прямой заход.
const HAZARD_AVOID_WEIGHT := 2.4
## Жёсткий зазор: ближе этого к краю зоны враг не идёт ни при каких условиях.
const HAZARD_HARD_GAP := 0.45
## Выход из ворот: сколько секунд после спавна враг обходит жаровни по дуге.
const SPAWN_ROUTE_TIME := 1.4
## Отход после удара (только «Гладиатор» и выше).
const STEP_BACK_TIME := 0.45
const STEP_BACK_DIST := 3.25
const STEP_BACK_CHANCE := 0.78

## "fight" | "step_back" — режим ИИ. `state` остаётся боевым FSM Fighter'а:
## отход не трогает ни телеграф, ни хитбоксы, он живёт только в steering.
var ai_mode: String = "fight"
var step_back_t: float = 0.0
var step_back_pending: bool = false
var step_back_count: int = 0
var spawn_route_t: float = SPAWN_ROUTE_TIME
var _zones_cache: Array = []
var _zones_wait: int = 0


func configure(arch: Dictionary, wave: int, loc: Dictionary, side: String, elite_v: bool, trait_key: String, hp_scale: float, dmg_scale: float) -> void:
	var trait_speed_v = 1.0
	var trait_dmg_v = 1.0
	var trait_hp_v = 1.0
	var scale_v = 1.0
	var trait_def: Dictionary = {}
	if trait_key != "":
		trait_def = Enemies.get_trait(trait_key)
		if not trait_def.is_empty():
			trait_speed_v = float(trait_def.get("speed", 1.0))
			trait_dmg_v = float(trait_def.get("damage", 1.0))
			trait_hp_v = float(trait_def.get("hp", 1.0))
			scale_v = float(trait_def.get("scale", 1.0))
	trait_speed = trait_speed_v
	trait_damage = trait_dmg_v
	trait_hp = trait_hp_v
	var hp = float(arch["hp"]) * hp_scale * trait_hp_v * (1.25 if elite_v else 1.0)
	var dmg = float(arch["damage"]) * dmg_scale * trait_dmg_v * (1.15 if elite_v else 1.0)
	ranged = bool(arch["ranged"])
	preferred_range = float(arch["range"])
	block_skill = 0.55 if bool(arch["shield"]) else 0.12
	if side == "ally":
		hp *= 0.7
		dmg *= 0.75
	var colors = _side_colors(arch, side)
	# Round 46: темп врага берётся из выбранной сложности — быстрее/медленнее,
	# короче телеграф, чаще удары. Множители на здоровье и урон приезжают
	# снаружи (`Arena.spawn_enemy` умножает hp_scale/dmg_scale), поэтому здесь
	# их нет: один множитель живёт в одном месте.
	var lvl: Dictionary = _level()
	var speed_k: float = float(lvl.get("speed", 1.0))
	var tele_k: float = float(lvl.get("telegraph", 1.0))
	var cd_k: float = float(lvl.get("cooldown", 1.0))
	var cfg = {
		"faction": side,
		"is_ally": side == "ally",
		"name": Loc.l(arch["name"]),
		"hp": maxf(10.0, hp),
		"damage": maxf(1.0, dmg),
		"speed": float(arch["speed"]) * trait_speed_v * speed_k * (0.9 if side == "ally" else 1.0),
		"radius": float(arch["radius"]) * scale_v,
		"range": float(arch["range"]),
		"arc": float(arch["arc"]),
		"windup": float(arch["windup"]) * tele_k,
		"recover": float(arch["recover"]),
		"cooldown": float(arch["cooldown"]) * cd_k,
		"crit": 0.05,
		"backstab": 1.5,
		"ward": 0.1 if bool(arch["shield"]) else 0.0,
		"shield": bool(arch["shield"]),
		"color": colors[0],
		"trim": colors[1],
		"skin": colors[2],
		"weapon": str(arch["weapon"]),
		"weapon_len": float(arch["weapon_len"]),
		# Round 41: роль задаёт силуэт — шлем, панцирь, плечи, обмотки, колчан
		"kit": str(arch.get("kit", "legionary")),
		"scale": scale_v,
		"elite": elite_v,
		"trait_key": trait_key,
		"boss": str(arch["id"]) == "champion",
		"yaw": randf() * TAU,
	}
	setup(cfg)
	# every wave / elite / trait modifier is already folded into the cfg hp;
	# from here the fighter starts at a full pool and the bar is told about it
	hp = max_hp
	spawn_grace = 0.6
	spawn_invuln = 0.25
	refresh_health_bar()
	arch_id = str(arch["id"])
	home = position
	_setup_combat_components()
	strafe_dir = 1.0 if randf() < 0.5 else -1.0
	_spawn_t = 0.35
	model.scale = Vector3.ZERO
	block_timer = 0.0
	# выход из ворот: пока идёт разворот, враг обходит жаровни по дуге, а не
	# режет арену по прямой через огонь
	spawn_route_t = SPAWN_ROUTE_TIME
	ai_mode = "fight"
	step_back_t = 0.0
	step_back_pending = false
	step_back_count = 0
	_zones_wait = 0


func _side_colors(arch: Dictionary, side: String) -> Array:
	var body = str(arch["color"])
	var trim = str(arch["trim"])
	var skin = "c9986a"
	if side == "ally":
		body = "2f4f8a"
		trim = "9fc0ff"
		skin = "c9986a"
	return [body, trim, skin]


func _is_parryable() -> bool:
	# Round 42: мёртвый враг не бывает «зелёным» — иначе клинок трупа ещё
	# полсекунды зовёт игрока в парирование, которого уже нет
	if not combat_active():
		return false
	if telegraph != null and telegraph.attack != null:
		return telegraph.attack.is_parryable()
	return parryable


## Round 42 — что враг гасит на смерти: телеграф (вместе с слотом атаки и
## наземным индикатором), маркер казни, «залипание» направления и таймеры.
func _on_dead_combat_shutdown() -> void:
	target = null
	block_timer = 0.0
	telegraph_locked = false
	ai_t = 0.0
	if telegraph != null:
		telegraph.shutdown()
	if exec_marker != null:
		exec_marker.visible = false
	if heat != null:
		heat.add_heat(-heat.current_heat)


## Round 30 — the enemy's head follows whoever he is about to kill. The body
## turns at 8 rad/s, so the head does most of the tracking from a distance and
## the micro-turns in `ProceduralAnimator` run on top of it when he waits.
func anim_look() -> float:
	var focus = target
	if focus == null or not is_instance_valid(focus):
		if arena != null and arena.player != null and is_instance_valid(arena.player):
			focus = arena.player
	if focus == null or not is_instance_valid(focus):
		return 0.0
	var to: Vector3 = focus.position - position
	to.y = 0.0
	if to.length_squared() < 0.04:
		return 0.0
	return wrapf(atan2(to.x, to.z) - yaw, -PI, PI)


func anim_micro_look() -> bool:
	return true


func _think(delta: float) -> void:
	if not combat_active():
		desired_vel = Vector3.ZERO
		return
	_update_exec_marker(delta)
	if _spawn_t > 0.0:
		_spawn_t = maxf(0.0, _spawn_t - delta)
		var k = clampf(1.0 - _spawn_t / 0.35, 0.0, 1.0)
		model.scale = Vector3.ONE * body_scale * ease(k, 0.4)
		if _spawn_t > 0.0:
			return
	ai_t += delta
	if is_ally and ally_ttl > 0.0:
		ally_ttl -= delta
		if ally_ttl <= 0.0:
			die()
			return
	block_timer = maxf(0.0, block_timer - delta)
	if block_timer <= 0.0:
		blocking = false
	if arena == null:
		return
	target = arena.pick_target(self)
	if target == null or not is_instance_valid(target):
		desired_vel = Vector3.ZERO
		return
	if stun_t > 0.0:
		desired_vel = Vector3.ZERO
		return
	if state == "windup" or state == "strike" or state == "recover":
		desired_vel = Vector3.ZERO
		if not telegraph_locked:
			turn_towards(target.position, delta, 5.0)
		return

	var to_target: Vector3 = target.position - position
	to_target.y = 0.0
	var dist = to_target.length()
	var dir = to_target.normalized() if dist > 0.001 else Vector3.FORWARD

	# ---- Round 46: отход после удара (STEP_BACK) --------------------------
	# Выполняется вместо обычного боя: враг пятится, держа игрока в поле зрения,
	# и выходит из режима по таймеру или набрав дистанцию. Телеграф и хитбоксы
	# при этом молчат — это шаг, а не атака.
	if ai_mode == "step_back":
		step_back_t = maxf(0.0, step_back_t - delta)
		turn_towards(target.position, delta, 3.0)
		var away: Vector3 = -dir
		var step_vel: Vector3 = away * move_speed * 0.9
		step_vel = _forbid_hazard_entry(step_vel, 1.0) + _hazard_force() * 0.5
		desired_vel = step_vel
		if step_back_t <= 0.0 or dist >= step_back_dist():
			ai_mode = "fight"
			attack_timer = maxf(attack_timer, 0.18)
		return
	if step_back_pending and state == "idle" and dist < step_back_dist() - 0.45:
		step_back_pending = false
		ai_mode = "step_back"
		step_back_t = STEP_BACK_TIME
		step_back_count += 1
		return
	turn_towards(target.position, delta, 8.0)

	var reach = attack_range
	var move = Vector3.ZERO
	if ranged:
		var ideal = minf(9.5, attack_range - 1.5)
		if dist < ideal - 1.2:
			move = -dir
		elif dist > ideal + 1.2:
			move = dir
		else:
			move = Vector3(-dir.z, 0, dir.x) * strafe_dir * 0.7
		if attack_timer <= 0.0 and dist < attack_range + 1.0 and arena.can_attack(self):
			begin_attack()
	else:
		if dist > reach - 0.15:
			move = dir
			if dist < reach + 0.9:
				move += Vector3(-dir.z, 0, dir.x) * strafe_dir * 0.5
		else:
			move = Vector3(-dir.z, 0, dir.x) * strafe_dir
			if attack_timer <= 0.0 and arena.can_attack(self):
				begin_attack()
		if dist < 1.2:
			move += -dir * 0.5
	# ---- Round 46: фланги и уклонение по сложности ------------------------
	# «Гладиатор» и «Чемпион» быстрее меняют сторону и охотнее уходят вбок, а
	# на замахе игрока подшагивают с линии удара (`dodge`).
	var lvl: Dictionary = _level()
	var flank: float = float(lvl.get("flank", 1.0))
	if ai_t > 2.4 / maxf(0.3, flank):
		ai_t = 0.0
		if randf() < 0.35 * flank:
			strafe_dir = -strafe_dir
	if not ranged:
		var lateral := Vector3(-dir.z, 0.0, dir.x) * strafe_dir
		move += lateral * 0.35 * maxf(0.0, flank - 1.0)
	var dodge: float = float(lvl.get("dodge", 0.0))
	if dodge > 0.0 and target != null and float(target.get("state_t")) < 0.5 \
			and str(target.get("state")) == "windup" and dist < attack_range + 0.6:
		move += Vector3(-dir.z, 0.0, dir.x) * strafe_dir * dodge * 1.6
	if move.length_squared() < 0.0001:
		desired_vel = Vector3.ZERO
	else:
		# ---- Round 46: опасные зоны -------------------------------------
		# 1) сила отталкивания от каждого костра/кольев,
		# 2) жёсткий запрет идти внутрь зоны (составляющая гасится, обход
		#    добавляется по касательной),
		# 3) на выходе из ворот — повышенный вес и дуга вокруг ближней зоны.
		if spawn_route_t > 0.0:
			spawn_route_t = maxf(0.0, spawn_route_t - delta)
		var route_k: float = 1.6 if spawn_route_t > 0.0 else 1.0
		move += _hazard_force() * route_k
		move = _forbid_hazard_entry(move, route_k)
		if move.length_squared() < 0.0001:
			desired_vel = Vector3.ZERO
		else:
			desired_vel = move.normalized() * move_speed * (0.92 if spawn_route_t > 0.0 else 1.0)
	if blocking:
		desired_vel = Vector3.ZERO


## ------------------------------------------------------------ Round 46: зоны

## Уровень сложности текущего забега. Вне арены (юнит-тесты, туториал до старта)
## возвращается «Боец»: ИИ обязан работать и без `run`.
func _level() -> Dictionary:
	if arena != null and arena.run != null:
		var d = arena.run.get("diff")
		if d is Dictionary and not (d as Dictionary).is_empty():
			return d as Dictionary
	return Difficulty.get_level(Difficulty.DEFAULT_ID)


## Опасные зоны: узлы группы `hazards` (костры, жаровни, колья). Кэш на 0.4 с,
## потому что группа читается каждым врагом каждый кадр, а состав зон за волну
## не меняется.
func _zones() -> Array:
	if _zones_wait > 0 and not _zones_cache.is_empty():
		_zones_wait -= 1
		return _zones_cache
	var tree := get_tree()
	if tree == null:
		return _zones_cache
	var fresh: Array = []
	for z in tree.get_nodes_in_group(HAZARD_GROUP):
		if z != null and is_instance_valid(z):
			fresh.append(z)
	# пустой кэш не должен «залипнуть»: пока зон нет, группа переспрашивается
	_zones_wait = 24 if not fresh.is_empty() else 1
	_zones_cache = fresh
	return _zones_cache


## Сила отталкивания от опасных зон: квадратично растёт к центру и работает
## на любой сложности. Сумма, а не выбор одной зоны: между двумя жаровнями
## враг уходит по равнодействующей, а не дрожит между двумя «ближайшими».
func _hazard_force() -> Vector3:
	var out := Vector3.ZERO
	var me := Vector2(position.x, position.z)
	for z in _zones():
		var zone := z as Node3D
		if zone == null:
			continue
		var rad: float = float(zone.get_meta("radius", 1.15)) + radius + HAZARD_AVOID_RADIUS
		var d: Vector2 = me - Vector2(zone.position.x, zone.position.z)
		var dist: float = d.length()
		if dist >= rad or dist < 0.001:
			continue
		var k: float = 1.0 - dist / rad
		out += Vector3(d.x, 0.0, d.y).normalized() * HAZARD_AVOID_WEIGHT * k * k
	return out


## Жёсткий запрет входа: если враг ближе `radius + тело + HARD_GAP`, любая
## составляющая движения внутрь зоны гасится, а вместо неё добавляется обход по
## касательной. Поэтому даже «прямой» заход на игрока за жаровней оборачивается
## дугой, а не пробежкой сквозь огонь.
func _forbid_hazard_entry(move: Vector3, weight: float = 1.0) -> Vector3:
	if move.length_squared() < 0.0001:
		return move
	for z in _zones():
		var zone := z as Node3D
		if zone == null:
			continue
		var need: float = float(zone.get_meta("radius", 1.15)) + radius + HAZARD_HARD_GAP
		var d: Vector3 = position - zone.position
		d.y = 0.0
		if d.length() >= need or d.length() < 0.001:
			continue
		var inward: Vector3 = -d.normalized()
		var along: float = move.dot(inward)
		if along <= 0.0:
			continue
		move -= inward * along
		# обход: по касательной в ту сторону, куда враг и так смещался (strafe)
		var tangent := Vector3(-inward.z, 0.0, inward.x) * strafe_dir
		move += tangent * along * 0.85 * weight
	return move


## Отход разрешён только на «Гладиаторе» и выше и только врагам: союзники
## держат строй, а «Новобранец»/«Боец» стоят на месте после удара.
func step_back_allowed() -> bool:
	if is_ally or not bool(_level().get("step_back", false)):
		return false
	return true


## Дистанция отхода: 3.0–3.5 м по таблице забега, с поправкой на радиус тела.
func step_back_dist() -> float:
	return STEP_BACK_DIST


func is_step_back() -> bool:
	return ai_mode == "step_back"


## Executable = hurt below a quarter or stunned by a parry. The marker is the
## invitation the brief asks for: it has to read from across the sand.
func _update_exec_marker(delta: float) -> void:
	if is_player or not alive:
		return
	var hurt: bool = hp / maxf(1.0, max_hp) <= 0.25
	var stunned: bool = stun_t >= 0.5
	if not hurt and not stunned:
		if exec_marker != null:
			exec_marker.visible = false
		return
	if exec_marker == null:
		_build_exec_marker()
	if exec_marker == null:
		return
	exec_marker.visible = true
	var t: float = float(Time.get_ticks_msec()) * 0.001
	exec_marker.position.y = 2.78 + sin(t * 5.0) * 0.10
	exec_marker.rotation.y += delta * 3.0
	var s: float = 1.0 + sin(t * 7.0) * 0.14
	exec_marker.scale = Vector3(s, s, s)
	if _exec_mat != null:
		_exec_mat.albedo_color = Color("ff3b2f") if hurt else Color("ffd166")


func _build_exec_marker() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "ExecMarker"
	var prism := PrismMesh.new()
	prism.size = Vector3(0.30, 0.34, 0.10)
	mi.mesh = prism
	_exec_mat = StandardMaterial3D.new()
	_exec_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_exec_mat.albedo_color = Color("ffd166")
	_exec_mat.emission_enabled = true
	_exec_mat.emission = Color("ffb347")
	_exec_mat.emission_energy_multiplier = 2.4
	mi.material_override = _exec_mat
	mi.position = Vector3(0, 2.78, 0)
	mi.rotation_degrees = Vector3(180.0, 0.0, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	exec_marker = mi


func begin_attack() -> void:
	# Round 42 — мёртвый не начинает удар, даже если таймер успел дозреть
	if not combat_active():
		return
	parryable = force_parryable or randf() < 0.52
	blocking = false
	if telegraph != null:
		var data: AttackData = AttackPresets.for_enemy(parryable, attack_windup, damage, is_boss)
		if data.shape_type == AttackData.ShapeType.CONE and ranged:
			data.shape_type = AttackData.ShapeType.STRIP
		if not telegraph.begin(data):
			# no attack token free: back off for a moment instead of stacking tell
			attack_timer = 0.4
		return
	_set_state("windup")
	state_t = 0.0
	if not ranged:
		# тяжёлое оружие боссов (greatsword/mace) звучит тяжело, остальное — легко
		SFXManager.weapon_swing_at(weapon_kind, position, -9.0 if is_boss else -10.0, 1.0, 3 if is_boss else 0)


func _setup_combat_components() -> void:
	telegraph = EnemyTelegraphComponent.new()
	telegraph.name = "Telegraph"
	add_child(telegraph)
	# Round 47 — вспышка окна парирования только на двух нижних уровнях:
	# «Новобранец» и «Боец» получают подсказку, «Гладиатор» и «Чемпион» — нет.
	telegraph.set_parry_hint(bool(_level().get("parry_hint", true)))
	heat = ArmorHeatComponent.new()
	heat.name = "ArmorHeat"
	add_child(heat)
	# Round 51: нагрев доспеха работает на КОПИЯХ материалов своего тела.
	# Раньше сюда шли общие материалы, и оранжевое свечение от огня оставалось
	# на всех бойцах сразу и навсегда.
	heat.bind_meshes(_body_meshes())
	telegraph_driven = true


## Меши тела, чьи материалы принадлежат этому бойцу (вспышка урона их знает).
func _body_meshes() -> Array:
	var out: Array = []
	if model == null:
		return out
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or not is_instance_valid(mi):
			continue
		if mi.material_override != null and flash_mats.has(mi.material_override):
			out.append(mi)
	return out


# ---- hooks the telegraph component calls back into

func execute_telegraph_attack() -> void:
	# Round 42 — последний рубеж: удар телеграфа не выполняется, если тело уже
	# мертво, даже когда компонент успел дойти до ACTIVE в том же кадре
	if not combat_active():
		if telegraph != null:
			telegraph.shutdown()
		return
	if not ranged:
		SFXManager.weapon_swing_at(weapon_kind, position, -9.0 if is_boss else -10.0, 1.0, 3 if is_boss else 0)
	_on_strike()


func telegraph_state(next: String) -> void:
	if state == next:
		return
	_set_state(next)
	if next == "idle":
		attack_timer = attack_cd
		# Round 46 — отход после удара. Сложность «Гладиатор» и выше: враг
		# закончил RECOVERY и вместо того, чтобы стоять вплотную под ответным
		# ударом, делает короткий отскок. «Новобранец» и «Боец» этого не делают.
		if step_back_allowed() and randf() < STEP_BACK_CHANCE:
			step_back_pending = true


func telegraph_lock_on(value: bool) -> void:
	telegraph_locked = value


## A parry landed: the attack is cancelled and the fighter reels.
## Round 47 — парирование оглушает. В учебном полигоне стан длиннее (2.2 с),
## потому что шаг «Парирование → Удар в спину» требует обойти врага сзади,
## пока он стоит: в кампании хватает 1.1 с, там награда — контр-удар.
func parry_stun_time() -> float:
	if arena != null and arena.run != null and bool(arena.run.get("training")):
		return 2.2
	return 1.1


func on_parried(_data = null) -> void:
	if telegraph != null:
		telegraph.interrupt()
	telegraph_locked = false
	blocking = false
	stun_t = maxf(stun_t, parry_stun_time())
	set_status_vfx("stun", parry_stun_time())
	_set_state("stagger")
	if telegraph != null and telegraph.attack != null:
		attack_timer = maxf(attack_timer, telegraph.attack.recovery_duration)


func current_attack() -> AttackData:
	if telegraph != null and telegraph.attack != null:
		return telegraph.attack
	return null


## «Пироман Колизея»: an enemy who burns to death in a brazier bursts into
## sparks and sets his own line alight before the body even hits the sand.
func die(hit_dir: Vector3 = Vector3.ZERO, hit_force: float = 0.0) -> void:
	# Round 42: `alive` здесь — единственный критерий. hp к этому моменту уже
	# ноль (так приходит удар), и проверять `combat_active()` было бы ошибкой:
	# «Пироман Колизея» взрывается ровно один раз, пока тело ещё числится живым.
	if alive and str(faction) == "enemy" and not is_ally and last_hit_brazier \
			and arena != null and Save.has_talent("brazier_explosion"):
		var def: Dictionary = Talents.get_talent("brazier_explosion")
		var lv: int = Save.get_talent_level("brazier_explosion")
		var radius_v: float = Talents.value_at(def, "radius", lv, 3.0)
		var dmg: float = Talents.value_at(def, "damage", lv, 26.0)
		var burn: float = Talents.value_at(def, "burn_dps", lv, 9.0)
		var burn_t: float = Talents.value_at(def, "burn_time", lv, 3.0)
		var caught: int = arena.brazier_explosion(position, radius_v, dmg, self, burn, burn_t)
		arena.fx_tag(position + Vector3(0.0, 2.8, 0.0), Loc.t("talents.proc.pyromancer"), Color("ff9a4d"))
		if caught > 0:
			arena.fx_ring(position, radius_v, Color("ff7a2a"))
	super.die(hit_dir, hit_force)


func _on_strike() -> void:
	# Round 42 — «мёртвый не бьёт». Удар, доехавший после смерти, не наносит
	# урона и не запускает ни проекции, ни звук.
	if not combat_active():
		return
	if arena == null:
		return
	if target == null or not is_instance_valid(target):
		return
	var dmg = damage * buff_damage()
	if ranged:
		var to: Vector3 = target.position - position
		to.y = 0.0
		arena.spawn_projectile(position + Vector3(0, 1.3, 0), to.normalized(), dmg, self, Color("e6d5a8"))
		SFXManager.play_at("hit_pierce", position + Vector3(0, 1.3, 0), -6.0, 1.06)
		return
	if in_arc(target, attack_arc, attack_range):
		# Round 42 — промах по неуязвимому (рывок) засчитывается полигону как
		# уклонение: шаг «уйди от красного телеграфа» проверяет факт промаха
		if arena != null and float(target.get("invuln_t")) > 0.0:
			arena.tutorial_notify("dodge", {"enemy": self, "kind": attack_kind_name()})
		var knock = 3.0 if not is_boss else 7.0
		target.take_damage(dmg, position, self, {"knock": knock, "stun": 0.15 if not is_boss else 0.5})
		if is_boss:
			# the champion's blow staggers longer than a rank-and-file one; the
			# frame itself stays still (camera shake is opt-in)
			target.stun(0.55)
			if arena != null:
				arena.fx_tag(target.position + Vector3(0, 2.5, 0),
					Loc.t("combat.crush"), Color("ff6a3d"))


func buff_damage() -> float:
	if is_ally and arena != null and arena.run != null:
		return float(arena.run.ally_power)
	return 1.0


func take_damage(amount: float, from_pos: Vector3, attacker = null, opts: Dictionary = {}) -> Dictionary:
	var res: Dictionary = super.take_damage(amount, from_pos, attacker, opts)
	# Round 38: на чужой машине тело врага только рисуется — реакция на удар
	# (блок, телеграф, вампиризм) остаётся работой владельца, иначе клиент
	# начнёт спорить с сервером за одно и то же состояние
	if bool(res.get("remote", false)):
		return res
	var landed: float = float(res.get("damage", 0.0))
	var blocked: bool = bool(res.get("blocked", false))
	if blocked:
		SFXManager.play_at("shield_block", position + Vector3(0, 1.1, 0), -4.0, 0.96)
	if landed > 0.0 and not blocked:
		if heat != null:
			heat.apply_damage_heat(landed)
		if telegraph != null and telegraph.is_busy():
			if float(opts.get("stun", 0.0)) >= 0.5 or float(opts.get("stagger", 0.0)) > 0.0:
				telegraph.interrupt()
		if randf() < block_skill * 0.5 and state != "windup":
			blocking = true
			block_timer = 0.7
		if trait_id == "vampiric" and attacker != null and is_instance_valid(attacker):
			if attacker.has_method("take_damage"):
				attacker.take_damage(landed * 0.25, position, self, {"ignore_block": true})
	return res


func block_reduction() -> float:
	if trait_id == "aegis":
		return 0.75
	return 0.6 if shield_capable else 0.25


## Имя вида удара для событий полигона: зелёный (парируемый) или красный.
func attack_kind_name() -> String:
	return "green" if _is_parryable() else "red"
