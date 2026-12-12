extends Node3D
## Base gladiator: a body built from primitives, procedural animation, damage,
## knockback, blocking, bleeding and death. Player and Enemy extend this.

signal died(fighter)

var arena = null
var faction: String = "enemy"
var is_player: bool = false
var is_ally: bool = false
var display_name: String = ""

var max_hp: float = 100.0
var hp: float = 100.0
var damage: float = 10.0
var move_speed: float = 5.0
var radius: float = 0.55
var attack_range: float = 2.2
var attack_arc: float = 100.0
var attack_windup: float = 0.6
var attack_recover: float = 0.7
var attack_cd: float = 1.5
var crit_chance: float = 0.05
var backstab_mult: float = 1.8
var armor_ward: float = 0.0
var body_scale: float = 1.0
var shield_capable: bool = false

var vel: Vector3 = Vector3.ZERO
var desired_vel: Vector3 = Vector3.ZERO
var knock_vel: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var state: String = "idle"
var state_t: float = 0.0
var attack_timer: float = 0.0
var stun_t: float = 0.0
var slow_t: float = 0.0
var slow_factor: float = 1.0
var bleed_t: float = 0.0
var bleed_dps: float = 0.0
var invuln_t: float = 0.0
var blocking: bool = false
var block_time: float = 0.0
var berserk_t: float = 0.0
var alive: bool = true
var death_t: float = 0.0
var elite: bool = false
var trait_id: String = ""
var is_boss: bool = false

var model: Node3D
var torso: MeshInstance3D
var head: MeshInstance3D
var leg_l: Node3D
var leg_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var weapon_node: Node3D
var shield_node: Node3D
var weapon_mat: StandardMaterial3D
var bar_root: Node3D
var bar_fill: MeshInstance3D
var bar_width: float = 1.25
var ring_node: Node3D
var flash_mats: Array = []
var flash_t: float = 0.0

var _run_phase: float = 0.0
var _base_colors: Array = []
var _fade_t: float = 0.0


func setup(cfg: Dictionary) -> void:
	faction = str(cfg.get("faction", "enemy"))
	is_player = bool(cfg.get("is_player", false))
	is_ally = bool(cfg.get("is_ally", false))
	display_name = str(cfg.get("name", ""))
	max_hp = float(cfg.get("hp", 100.0))
	hp = max_hp
	damage = float(cfg.get("damage", 10.0))
	move_speed = float(cfg.get("speed", 5.0))
	radius = float(cfg.get("radius", 0.55))
	attack_range = float(cfg.get("range", 2.2))
	attack_arc = float(cfg.get("arc", 100.0))
	attack_windup = float(cfg.get("windup", 0.6))
	attack_recover = float(cfg.get("recover", 0.7))
	attack_cd = float(cfg.get("cooldown", 1.5))
	crit_chance = float(cfg.get("crit", 0.05))
	backstab_mult = float(cfg.get("backstab", 1.8))
	armor_ward = float(cfg.get("ward", 0.0))
	shield_capable = bool(cfg.get("shield", false))
	body_scale = float(cfg.get("scale", 1.0))
	trait_id = str(cfg.get("trait", ""))
	elite = bool(cfg.get("elite", false))
	is_boss = bool(cfg.get("boss", false))
	yaw = float(cfg.get("yaw", 0.0))
	_build_body(cfg)
	_update_bar()


func _process(delta: float) -> void:
	if not alive:
		_death_tick(delta)
		return
	_tick_timers(delta)
	_think(delta)
	_move(delta)
	_animate(delta)
	_update_bar()


func _tick_timers(delta: float) -> void:
	attack_timer = maxf(0.0, attack_timer - delta)
	invuln_t = maxf(0.0, invuln_t - delta)
	state_t += delta
	if stun_t > 0.0:
		stun_t = maxf(0.0, stun_t - delta)
		if stun_t <= 0.0 and state == "stagger":
			_set_state("idle")
	if slow_t > 0.0:
		slow_t = maxf(0.0, slow_t - delta)
		if slow_t <= 0.0:
			slow_factor = 1.0
	if bleed_t > 0.0:
		bleed_t = maxf(0.0, bleed_t - delta)
		_apply_bleed(delta)
	if berserk_t > 0.0:
		berserk_t = maxf(0.0, berserk_t - delta)
	if flash_t > 0.0:
		flash_t = maxf(0.0, flash_t - delta)
		if flash_t <= 0.0:
			_clear_flash()
	if blocking:
		block_time += delta
	# state machine fallbacks
	if state == "windup":
		if state_t >= attack_windup:
			_set_state("strike")
			_on_strike()
	elif state == "strike":
		if state_t >= 0.16:
			_set_state("recover")
	elif state == "recover":
		if state_t >= attack_recover:
			_set_state("idle")
			attack_timer = attack_cd
	elif state == "dash":
		if state_t >= 0.22:
			_set_state("idle")


func _apply_bleed(delta: float) -> void:
	var dmg := bleed_dps * delta
	hp -= dmg
	if hp <= 0.0:
		hp = 0.0
		die()
	elif not is_player and hp < max_hp:
		pass


func _move(delta: float) -> void:
	if stun_t > 0.0:
		desired_vel = Vector3.ZERO
	var speed_mul := slow_factor
	if berserk_t > 0.0:
		speed_mul *= 1.22
	var walk := desired_vel * speed_mul
	var total := walk + knock_vel
	position += total * delta
	position.y = 0.0
	knock_vel = knock_vel.move_toward(Vector3.ZERO, 24.0 * delta)
	if arena != null and arena.has_method("clamp_position"):
		position = arena.clamp_position(position, radius)


func _animate(delta: float) -> void:
	if model == null:
		return
	var speed_now := Vector2(desired_vel.x, desired_vel.z).length()
	var moving := clampf(speed_now / maxf(move_speed, 0.1), 0.0, 1.0)
	_run_phase += delta * (7.0 + moving * 5.0)
	var stride := sin(_run_phase) * moving * 0.62
	leg_l.rotation.x = stride
	leg_r.rotation.x = -stride
	model.position.y = absf(sin(_run_phase)) * 0.04 * moving
	model.rotation.y = yaw
	var arm_swing := -0.25 + sin(_run_phase) * 0.22 * moving
	var twist := 0.0
	var lean := 0.0
	if state == "windup":
		var k := clampf(state_t / maxf(attack_windup, 0.01), 0.0, 1.0)
		arm_swing = lerpf(-0.25, -2.5, ease(k, 0.35))
		twist = lerpf(0.0, 0.55, k)
		lean = -0.05
	elif state == "strike":
		var k := clampf(state_t / 0.16, 0.0, 1.0)
		arm_swing = lerpf(-2.5, 1.25, ease(k, 0.15))
		twist = lerpf(0.55, -0.45, k)
		lean = 0.12
	elif state == "recover":
		var k := clampf(state_t / maxf(attack_recover, 0.01), 0.0, 1.0)
		arm_swing = lerpf(1.25, -0.25, k)
		twist = lerpf(-0.45, 0.0, k)
	elif state == "stagger":
		twist = sin(state_t * 26.0) * 0.25
		arm_swing = -0.9
		lean = -0.22
	elif state == "dash":
		lean = 0.35
		arm_swing = -0.8
	arm_r.rotation.x = arm_swing
	arm_r.rotation.z = -0.15 + twist * 0.2
	model.rotation.z = twist * 0.22
	torso.rotation.x = lean
	if blocking:
		arm_l.rotation.x = -1.45
		arm_l.rotation.y = 0.55
		model.position.y -= 0.05
		model.rotation.z = -0.08
	else:
		arm_l.rotation.x = -0.1 + sin(_run_phase + PI) * 0.3 * moving
		arm_l.rotation.y = 0.0
	if berserk_t > 0.0:
		model.rotation.z += sin(Time.get_ticks_msec() * 0.02) * 0.05
	if state == "windup":
		var parryable := _is_parryable()
		_set_weapon_glow(Color("6bff9c") if parryable else Color("ff5a4a"), 0.9)
	else:
		_set_weapon_glow(Color("000000"), 0.0)


func _death_tick(delta: float) -> void:
	death_t += delta
	var k := clampf(death_t / 0.45, 0.0, 1.0)
	model.rotation.x = -PI * 0.47 * ease(k, 0.6)
	model.position.y = -0.25 * k
	_fade_t += delta
	if _fade_t > 5.0:
		queue_free()


func _think(_delta: float) -> void:
	desired_vel = Vector3.ZERO


func _on_strike() -> void:
	pass


func _is_parryable() -> bool:
	return true


# ---------------------------------------------------------------- combat

func forward() -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw))


func face_towards(point: Vector3) -> void:
	var d := point - position
	d.y = 0.0
	if d.length_squared() < 0.0001:
		return
	yaw = atan2(d.x, d.z)


func turn_towards(point: Vector3, delta: float, speed: float = 9.0) -> void:
	var d := point - position
	d.y = 0.0
	if d.length_squared() < 0.0001:
		return
	var target := atan2(d.x, d.z)
	yaw = lerp_angle(yaw, target, clampf(speed * delta, 0.0, 1.0))


func in_arc(target: Node3D, arc_deg: float, reach: float) -> bool:
	if target == null:
		return false
	var d := target.position - position
	d.y = 0.0
	var dist := d.length()
	var extra := 0.0
	if "radius" in target:
		extra = float(target.get("radius"))
	if dist > reach + extra:
		return false
	if arc_deg >= 359.0:
		return true
	var dir := d.normalized()
	var ang := rad_to_deg(forward().angle_to(dir))
	return ang <= arc_deg * 0.5


func take_damage(amount: float, from_pos: Vector3, attacker = null, opts: Dictionary = {}) -> Dictionary:
	var res := {"damage": 0.0, "blocked": false, "parried": false}
	if not alive or invuln_t > 0.0:
		return res
	var dmg := amount
	var dir := from_pos - position
	dir.y = 0.0
	var frontal := false
	if dir.length_squared() > 0.0001:
		frontal = forward().dot(dir.normalized()) > 0.1
	if blocking and frontal and not bool(opts.get("ignore_block", false)):
		if _check_parry(attacker):
			res["parried"] = true
			if attacker != null and attacker.has_method("on_parried"):
				attacker.on_parried(self)
			_spawn_parry_fx()
			return res
		dmg *= 1.0 - block_reduction()
		res["blocked"] = true
	dmg *= 1.0 - clampf(armor_ward, 0.0, 0.8)
	hp -= dmg
	res["damage"] = dmg
	flash_t = 0.09
	_apply_flash()
	var knock := float(opts.get("knock", 0.0))
	if knock > 0.0 and dir.length_squared() > 0.0001:
		knock_vel += dir.normalized() * -knock
	var stun := float(opts.get("stun", 0.0))
	if stun > 0.0:
		stun(stun)
	if arena != null and arena.has_method("on_fighter_damaged"):
		arena.on_fighter_damaged(self, dmg, from_pos, res)
	if hp <= 0.0:
		hp = 0.0
		die()
	return res


func _check_parry(_attacker) -> bool:
	return false


func block_reduction() -> float:
	return 0.55 if shield_capable else 0.35


func _spawn_parry_fx() -> void:
	if arena != null and arena.has_method("fx_parry"):
		arena.fx_parry(position + Vector3(0, 1.2, 0))


func on_parried(_by) -> void:
	stun(0.9)


func stun(seconds: float) -> void:
	if seconds <= 0.0:
		return
	stun_t = maxf(stun_t, seconds)
	blocking = false
	_set_state("stagger")
	state_t = 0.0


func slow(seconds: float, factor: float) -> void:
	slow_t = maxf(slow_t, seconds)
	slow_factor = minf(slow_factor, clamped_factor(factor))


func clamped_factor(value: float) -> float:
	return clampf(value, 0.15, 1.0)


func apply_bleed(dps: float, seconds: float) -> void:
	bleed_dps = maxf(bleed_dps, dps)
	bleed_t = maxf(bleed_t, seconds)


func heal(amount: float) -> void:
	if not alive:
		return
	hp = minf(max_hp, hp + amount)
	_update_bar()


func set_blocking(value: bool) -> void:
	if not alive:
		blocking = false
		return
	if value and blocking:
		return
	blocking = value
	block_time = 0.0
	if value:
		_set_state("block")
		state_t = 0.0


func _set_state(next: String) -> void:
	state = next
	state_t = 0.0


func die() -> void:
	if not alive:
		return
	alive = false
	blocking = false
	death_t = 0.0
	_fade_t = 0.0
	state = "dead"
	bar_root.visible = false
	Sfx.play("death", -3.0, randf_range(0.9, 1.1))
	died.emit(self)
	if arena != null and arena.has_method("on_fighter_died"):
		arena.on_fighter_died(self)


func is_alive() -> bool:
	return alive


func hp_fraction() -> float:
	if max_hp <= 0.0:
		return 0.0
	return clampf(hp / max_hp, 0.0, 1.0)


# ---------------------------------------------------------------- visuals

func _mesh_of(mesh: Mesh, color: Color, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	mat.metallic = 0.05
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	flash_mats.append(mat)
	_base_colors.append(color)
	return mi


func _capsule(radius_v: float, height_v: float, color: Color, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var m := CapsuleMesh.new()
	m.radius = radius_v
	m.height = height_v
	m.radial_segments = 10
	m.rings = 4
	return _mesh_of(m, color, pos, parent)


func _box(size: Vector3, color: Color, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _mesh_of(m, color, pos, parent)


func _sphere(radius_v: float, color: Color, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = radius_v
	m.height = radius_v * 2.0
	m.radial_segments = 12
	m.rings = 6
	return _mesh_of(m, color, pos, parent)


func _build_body(cfg: Dictionary) -> void:
	var body_color := Color(str(cfg.get("color", "8a6b4a")))
	var trim := Color(str(cfg.get("trim", "d9c8a8")))
	var skin := Color(str(cfg.get("skin", "c08d5f")))
	var weapon_kind := str(cfg.get("weapon", "sword"))
	var weapon_len := float(cfg.get("weapon_len", 0.95))

	model = Node3D.new()
	model.scale = Vector3.ONE * body_scale
	add_child(model)

	# legs
	leg_l = Node3D.new()
	leg_l.position = Vector3(0.15, 0.86, 0.0)
	model.add_child(leg_l)
	_capsule(0.105, 0.8, body_color.darkened(0.25), Vector3(0, -0.42, 0), leg_l)
	leg_r = Node3D.new()
	leg_r.position = Vector3(-0.15, 0.86, 0.0)
	model.add_child(leg_r)
	_capsule(0.105, 0.8, body_color.darkened(0.25), Vector3(0, -0.42, 0), leg_r)

	# hips + tunic
	var hips := _box(Vector3(0.42, 0.26, 0.3), body_color.darkened(0.15), Vector3(0, 0.95, 0), model)
	hips.rotation.x = 0.0
	# torso
	torso = _capsule(0.24, 0.72, body_color, Vector3(0, 1.3, 0), model)
	# belt
	_box(Vector3(0.44, 0.09, 0.34), trim.darkened(0.3), Vector3(0, 1.02, 0), model)
	# shoulder plates
	_box(Vector3(0.18, 0.1, 0.24), trim, Vector3(0.28, 1.55, 0), model)
	_box(Vector3(0.18, 0.1, 0.24), trim, Vector3(-0.28, 1.55, 0), model)
	# head
	head = _sphere(0.16, skin, Vector3(0, 1.75, 0), model)
	var helmet := _sphere(0.17, trim.darkened(0.1), Vector3(0, 1.79, 0), model)
	helmet.scale = Vector3(1.0, 0.85, 1.0)
	if is_player:
		_box(Vector3(0.06, 0.2, 0.3), Color("c0392b"), Vector3(0, 1.95, -0.02), model)
		_box(Vector3(0.04, 0.14, 0.42), Color("e0553f"), Vector3(0, 2.02, -0.06), model)

	# arms
	arm_l = Node3D.new()
	arm_l.position = Vector3(0.31, 1.5, 0.0)
	model.add_child(arm_l)
	_capsule(0.085, 0.62, skin, Vector3(0, -0.3, 0), arm_l)
	arm_r = Node3D.new()
	arm_r.position = Vector3(-0.31, 1.5, 0.0)
	model.add_child(arm_r)
	_capsule(0.085, 0.62, skin, Vector3(0, -0.3, 0), arm_r)

	# shield (left hand)
	shield_node = Node3D.new()
	shield_node.position = Vector3(0.02, -0.52, 0.12)
	arm_l.add_child(shield_node)
	if shield_capable or is_player:
		var shield_mesh := _box(Vector3(0.07, 0.46, 0.34), trim.darkened(0.15), Vector3(0, 0, 0.05), shield_node)
		shield_mesh.rotation.x = 0.1
		_sphere(0.06, Color("e0c070"), Vector3(0.06, 0, 0.06), shield_node)
	else:
		shield_node.visible = false

	# weapon (right hand)
	weapon_node = Node3D.new()
	weapon_node.position = Vector3(0, -0.56, 0.05)
	arm_r.add_child(weapon_node)
	_build_weapon(weapon_kind, weapon_len, trim)

	# hit ring used for elites / bosses
	ring_node = Node3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.62
	ring.outer_radius = 0.72
	ring.rings = 16
	ring.ring_segments = 6
	var rm := MeshInstance3D.new()
	rm.mesh = ring
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color("ff5a4a")
	rmat.emission_enabled = true
	rmat.emission = Color("ff5a4a")
	rmat.emission_energy_multiplier = 1.4
	rm.material_override = rmat
	rm.position = Vector3(0, 0.05, 0)
	rm.scale = Vector3(1, 0.6, 1)
	ring_node.add_child(rm)
	ring_node.visible = elite or is_boss
	if is_boss:
		rmat.albedo_color = Color("ffcc4d")
		rmat.emission = Color("ffcc4d")
	add_child(ring_node)

	_build_health_bar()


func _build_weapon(kind: String, length_v: float, trim: Color) -> void:
	weapon_mat = StandardMaterial3D.new()
	weapon_mat.albedo_color = Color("cfd8e6")
	weapon_mat.metallic = 0.75
	weapon_mat.roughness = 0.32
	weapon_mat.emission_enabled = true
	weapon_mat.emission = Color(0, 0, 0)
	weapon_mat.emission_energy_multiplier = 0.0
	flash_mats.append(weapon_mat)
	_base_colors.append(Color("cfd8e6"))

	var blade: MeshInstance3D
	if kind == "trident":
		var shaft := CylinderMesh.new()
		shaft.top_radius = 0.03
		shaft.bottom_radius = 0.03
		shaft.height = length_v
		blade = _mesh_of(shaft, Color("b08a58"), Vector3(0, 0, length_v * 0.5), weapon_node)
		blade.rotation.x = PI * 0.5
		for i in 3:
			var prong := _box(Vector3(0.02, 0.02, 0.34), Color("d8dee9"), Vector3((float(i) - 1.0) * 0.09, 0, length_v + 0.12), weapon_node)
			prong.material_override = weapon_mat
	elif kind == "bow":
		var arc_mesh := TorusMesh.new()
		arc_mesh.inner_radius = 0.24
		arc_mesh.outer_radius = 0.28
		arc_mesh.rings = 12
		arc_mesh.ring_segments = 4
		blade = _mesh_of(arc_mesh, Color("8a6a44"), Vector3(0, 0, 0.15), weapon_node)
		blade.rotation.y = PI * 0.5
		blade.scale = Vector3(1, 1.4, 1)
	elif kind == "dagger":
		var dm := BoxMesh.new()
		dm.size = Vector3(0.05, 0.05, length_v)
		blade = _mesh_of(dm, Color("cfd8e6"), Vector3(0, 0, length_v * 0.5), weapon_node)
		blade.material_override = weapon_mat
		_box(Vector3(0.03, 0.03, 0.16), trim.darkened(0.2), Vector3(0, 0, 0.02), weapon_node)
	elif kind == "greatsword":
		var gm := BoxMesh.new()
		gm.size = Vector3(0.1, 0.03, length_v)
		blade = _mesh_of(gm, Color("d8dee9"), Vector3(0, 0, length_v * 0.5), weapon_node)
		blade.material_override = weapon_mat
		_box(Vector3(0.26, 0.05, 0.06), trim.darkened(0.2), Vector3(0, 0, 0.02), weapon_node)
	else:
		var sm := BoxMesh.new()
		sm.size = Vector3(0.07, 0.04, length_v)
		blade = _mesh_of(sm, Color("cfd8e6"), Vector3(0, 0, length_v * 0.5), weapon_node)
		blade.material_override = weapon_mat
		_box(Vector3(0.2, 0.05, 0.05), trim.darkened(0.2), Vector3(0, 0, 0.02), weapon_node)
	if blade != null:
		blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _set_weapon_glow(color: Color, energy: float) -> void:
	if weapon_mat == null:
		return
	weapon_mat.emission = color
	weapon_mat.emission_energy_multiplier = energy


func _build_health_bar() -> void:
	bar_root = Node3D.new()
	bar_root.position = Vector3(0, 2.25 + (0.35 if is_boss else 0.0), 0)
	add_child(bar_root)
	bar_width = 1.45 if is_boss else 1.15
	var bg := QuadMesh.new()
	bg.size = Vector2(bar_width + 0.06, 0.16)
	var bgm := MeshInstance3D.new()
	bgm.mesh = bg
	var bgmat := StandardMaterial3D.new()
	bgmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bgmat.albedo_color = Color(0.05, 0.04, 0.03, 0.85)
	bgmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bgmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bgm.material_override = bgmat
	bar_root.add_child(bgm)

	var fq := QuadMesh.new()
	fq.size = Vector2(bar_width, 0.1)
	bar_fill = MeshInstance3D.new()
	bar_fill.mesh = fq
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color("7fd07f") if (is_ally or is_player) else Color("e0553f")
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	if is_boss:
		fmat.albedo_color = Color("ffcc4d")
	bar_fill.material_override = fmat
	bar_fill.position = Vector3(0, 0, 0.01)
	bar_root.add_child(bar_fill)
	bar_root.visible = not is_player


func _update_bar() -> void:
	if bar_fill == null:
		return
	var frac := hp_fraction()
	bar_fill.scale.x = maxf(frac, 0.001)
	bar_fill.position.x = -bar_width * 0.5 * (1.0 - frac)
	if bar_fill.material_override is StandardMaterial3D:
		var mat: StandardMaterial3D = bar_fill.material_override
		if is_boss:
			mat.albedo_color = Color("ffcc4d")
		elif frac < 0.34:
			mat.albedo_color = Color("ff7a5a")
		else:
			mat.albedo_color = Color("7fd07f") if (is_ally or is_player) else Color("e0553f")


func _apply_flash() -> void:
	for i in flash_mats.size():
		var mat: StandardMaterial3D = flash_mats[i]
		mat.albedo_color = Color(1.0, 0.82, 0.72)


func _clear_flash() -> void:
	for i in flash_mats.size():
		var mat: StandardMaterial3D = flash_mats[i]
		if i < _base_colors.size():
			mat.albedo_color = _base_colors[i]


func flash() -> void:
	flash_t = 0.09
	_apply_flash()
