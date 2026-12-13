extends "res://scripts/game/Fighter.gd"
## The gladiator you control: mouse aim, three-hit chains, blocking with a parry
## window, dash, weapon special, drafted abilities, shove and berserk.

const Arsenal = preload("res://scripts/data/Arsenal.gd")

var run = null
var aim_point: Vector3 = Vector3.ZERO
var combo: int = 0
var combo_timer: float = 0.0
var dash_cd: float = 0.0
var special_cd: float = 0.0
var shield: PlayerShieldComponent = null
var ability_cd: Array = [0.0, 0.0]
var shove_cd: float = 0.0
var fury: float = 0.0
var guard_t: float = 0.0
var leech_t: float = 0.0
var hurt_flash_t: float = 0.0
var _regen_acc: float = 0.0
var _attack_pending: bool = false
## The player's own ground tell: the same arc-sector mesh the enemies get, in
## warm gold, so a swing always shows where it will land.
var swing_tell: AttackTelegraph = null


func _ready() -> void:
	shield = PlayerShieldComponent.new()
	shield.name = "Shield"
	add_child(shield)
	swing_tell = AttackTelegraph.new()
	swing_tell.name = "SwingTelegraph"
	add_child(swing_tell)
	_build_player_marker()


## The player has to read instantly against a crowd of identical gladiators:
## a gold ring on the sand plus a chevron floating over the helmet.
func _build_player_marker() -> void:
	var ring := MeshInstance3D.new()
	ring.name = "PlayerRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.66
	torus.outer_radius = 0.80
	ring.mesh = torus
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rmat.albedo_color = Color(0.898, 0.663, 0.235, 0.85)
	ring.material_override = rmat
	ring.position = Vector3(0, 0.045, 0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)

	var chevron := MeshInstance3D.new()
	chevron.name = "PlayerChevron"
	var prism := PrismMesh.new()
	prism.size = Vector3(0.34, 0.22, 0.12)
	chevron.mesh = prism
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.albedo_color = Color(0.917, 0.702, 0.031)
	chevron.material_override = cmat
	chevron.position = Vector3(0, 2.72, 0)
	chevron.rotation_degrees = Vector3(180.0, 0.0, 0.0)
	chevron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(chevron)


func configure(run_ref) -> void:
	run = run_ref
	var w: Dictionary = run.weapon()
	var cfg = {
		"faction": "player", "is_player": true,
		"name": "player",
		"hp": run.max_hp(), "damage": float(w["damage"]), "speed": run.move_speed(),
		"radius": 0.58, "range": float(w["range"]), "arc": float(w["arc"]),
		"windup": 0.1, "recover": 0.25, "cooldown": float(w["cooldown"]),
		"crit": float(w["crit"]) + run.crit_bonus, "backstab": run.backstab_mult,
		"ward": run.ward, "shield": bool(w["shield"]),
		"color": "7b2d2a", "trim": "d8b45a", "skin": "c9986a",
		"weapon": _weapon_kind(str(w["id"])), "weapon_len": float(w["blade"]),
		"yaw": 0.0, "scale": 1.0,
	}
	setup(cfg)
	attack_cd = float(w["cooldown"])
	crit_chance = float(w["crit"]) + run.crit_bonus
	backstab_mult = run.backstab_mult
	hit_sfx = true


var hit_sfx: bool = true


func _weapon_kind(id: String) -> String:
	if id == "hasta":
		return "trident"
	if id == "war_hammer":
		return "greatsword"
	if id == "great_falx":
		return "greatsword"
	if id == "twin_blades":
		return "dagger"
	return "sword"


func _is_parryable() -> bool:
	return false


func _think(delta: float) -> void:
	dash_cd = maxf(0.0, dash_cd - delta)
	special_cd = maxf(0.0, special_cd - delta)
	shove_cd = maxf(0.0, shove_cd - delta)
	guard_t = maxf(0.0, guard_t - delta)
	leech_t = maxf(0.0, leech_t - delta)
	combo_timer = maxf(0.0, combo_timer - delta)
	ability_cd[0] = maxf(0.0, float(ability_cd[0]) - delta)
	ability_cd[1] = maxf(0.0, float(ability_cd[1]) - delta)
	if combo_timer <= 0.0:
		combo = 0
	if arena == null:
		return
	if bool(arena.input_locked):
		desired_vel = Vector3.ZERO
		return
	aim_point = arena.mouse_ground_point()
	turn_towards(aim_point, delta, 16.0)

	var move = Vector3.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move.z -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move.z += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move.x += 1.0
	if move.length_squared() > 0.0:
		move = move.normalized()
	desired_vel = move * move_speed

	var blocking_now = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if blocking_now != blocking:
		blocking = blocking_now
		block_time = 0.0
		if shield != null:
			if blocking_now:
				shield.start_block()
			else:
				shield.stop_block()

	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not blocking:
		_try_attack()
	if Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_SPACE):
		_try_dash(move)
	if Input.is_key_pressed(KEY_Q):
		_try_special()
	if Input.is_key_pressed(KEY_E):
		_try_ability(0)
	if Input.is_key_pressed(KEY_R):
		_try_ability(1)
	if Input.is_key_pressed(KEY_F):
		_try_berserk()
	if Input.is_key_pressed(KEY_G):
		_try_shove()

	# regeneration from the barracks
	if run.regen > 0.0 and hp < max_hp:
		_regen_acc += run.regen * delta
		if _regen_acc >= 0.5:
			heal(_regen_acc)
			_regen_acc = 0.0


func _try_attack() -> void:
	if state == "windup" or state == "strike" or state == "recover" or state == "dash" or state == "stagger":
		return
	if attack_timer > 0.0:
		return
	var w: Dictionary = run.weapon()
	combo += 1
	if combo > 3:
		combo = 1
	combo_timer = 1.1
	attack_windup = clampf(float(w["cooldown"]) * 0.22, 0.05, 0.16)
	attack_recover = maxf(0.08, float(w["cooldown"]) * 0.55 / run.attack_speed_mult)
	if swing_tell != null:
		var arc_now: float = float(w["arc"]) * (1.25 if combo == 3 else 1.0)
		var reach_now: float = float(w["range"]) + (0.2 if combo == 3 else 0.0)
		swing_tell.show_arc(reach_now, arc_now, Color("f0b64b"))
		swing_tell.set_progress(0.85)
	_set_state("windup")
	state_t = 0.0
	var wid := str(w.get("id", "gladius"))
	var heavy := wid in ["war_hammer", "great_falx", "mace", "labrys", "axe"] or combo == 3
	Sfx.play("swing_heavy" if heavy else "swing_light", -6.0)


func _on_strike() -> void:
	if run == null or arena == null:
		return
	var w: Dictionary = run.weapon()
	var reach = float(w["range"])
	var arc = float(w["arc"])
	if combo == 3:
		arc = minf(360.0, arc * 1.25)
		reach += 0.2
	var dmg = float(w["damage"]) * run.dmg_mult
	if combo == 3:
		dmg *= 1.5
	if berserk_t > 0.0:
		dmg *= 1.3
	var knock = float(w.get("shove", 4.0))
	if combo == 3:
		knock *= 1.6
	var hit_any = false
	for e in arena.hostiles_of(self):
		if e == null or not is_instance_valid(e):
			continue
		if not in_arc(e, arc, reach):
			continue
		_hit_enemy(e, dmg, knock, 0.0)
		hit_any = true
	if swing_tell != null:
		swing_tell.strike()
	if not hit_any:
		var wid := str(w.get("id", "gladius"))
		var heavy := wid in ["war_hammer", "great_falx", "mace", "labrys", "axe"] or combo == 3
		Sfx.play("swing_heavy" if heavy else "swing_light", -12.0, 1.1)
	if combo == 3:
		arena.fx_ring(position, reach * 0.9, Color("f0b64b"))


func _hit_enemy(e, base_dmg: float, knock: float, stun_time: float) -> void:
	var to_me = position - e.position
	to_me.y = 0.0
	var back = false
	if to_me.length_squared() > 0.0001:
		back = e.forward().dot(to_me.normalized()) < -0.35
	var dmg = base_dmg
	var crit = false
	if randf() < crit_chance:
		dmg *= 1.75
		crit = true
	if back:
		dmg *= backstab_mult
		run.backstabs += 1
		arena.fx_tag(e.position + Vector3(0, 2.5, 0), Loc.t("combat.backstab"), Color("f472b6"))
	elif crit:
		arena.fx_tag(e.position + Vector3(0, 2.5, 0), Loc.t("combat.crit"), Color("fbbf24"))
	var res: Dictionary = e.take_damage(dmg, position, self, {"knock": knock, "stun": stun_time})
	var dealt = float(res.get("damage", 0.0))
	if bool(res.get("blocked", false)):
		Sfx.play("shield_block", -4.0)
		arena.fx_parry(e.position + Vector3(0, 1.2, 0))
	elif back:
		Sfx.play("hit_backstab", -1.0)
	else:
		var wid := str(run.weapon().get("id", "gladius")) if run != null else "gladius"
		if wid in ["hasta", "trident", "spear", "pike"]:
			Sfx.play("hit_pierce", -2.0)
		elif wid in ["war_hammer", "mace", "hammer"]:
			Sfx.play("hit_blunt", -2.0)
		else:
			Sfx.play("hit_slash", -2.0)
	if dealt > 0.0:
		add_fury(dealt * 0.55 * run.rage_mult)
		if run.lifesteal > 0.0 or leech_t > 0.0:
			var pct = run.lifesteal
			if leech_t > 0.0:
				pct += 0.30
			heal(dealt * pct)


func _try_dash(move: Vector3) -> void:
	if dash_cd > 0.0 or state == "dash":
		return
	if state == "stagger":
		return
	var dir = move
	if dir.length_squared() < 0.01:
		var to_aim = aim_point - position
		to_aim.y = 0.0
		dir = to_aim.normalized()
	if dir.length_squared() < 0.01:
		return
	dash_cd = 1.1
	invuln_t = 0.34
	_set_state("dash")
	state_t = 0.0
	knock_vel += dir * 15.0
	desired_vel = Vector3.ZERO
	arena.fx_dust(position)


func _try_special() -> void:
	if run == null:
		return
	if shield != null and shield.is_charged() and arena != null:
		shield.consume_charge()
		arena.fire_shield(self, forward(), 26.0 * run.dmg_mult)
		Sfx.play("swing", -4.0, 0.7)
		return
	if special_cd > 0.0:
		return
	if state == "windup" or state == "strike" or state == "recover" or state == "stagger":
		return
	var sp: Dictionary = run.special()
	special_cd = float(sp["cooldown"]) * run.cd_mult
	var dmg = float(sp["damage"]) * run.dmg_mult
	if berserk_t > 0.0:
		dmg *= 1.3
	var arc = float(sp["arc"])
	var reach = float(sp["range"])
	var stun_t = float(sp["stun"])
	var knock = float(sp["knock"])
	for e in arena.hostiles_of(self):
		if e != null and is_instance_valid(e) and in_arc(e, arc, reach):
			_hit_enemy(e, dmg, knock, stun_t)
	if swing_tell != null:
		swing_tell.show_arc(reach, arc, Color("ffd98a"))
		swing_tell.set_progress(0.95)
	_set_state("windup")
	attack_windup = 0.14
	attack_recover = 0.3
	combo = 0
	arena.fx_ring(position, reach * 0.8, Color("ffd98a"))
	arena.fx_shake(0.25)
	Sfx.play("boom", -8.0, 1.3)


func _try_ability(slot: int) -> void:
	if run == null or slot >= run.abilities.size():
		return
	if float(ability_cd[slot]) > 0.0:
		return
	var id = str(run.abilities[slot])
	var ab: Dictionary = Arsenal.get_ability(id)
	if ab.is_empty():
		return
	var cd = float(ab["cooldown"]) * run.cd_mult
	ability_cd[slot] = cd
	var kind = str(ab["kind"])
	var dmg = float(ab.get("damage", 0.0)) * run.dmg_mult
	match kind:
		"burst":
			arena.damage_area(position, float(ab["radius"]), dmg, self, float(ab["knock"]), 0.0)
			arena.fx_ring(position, float(ab["radius"]), Color("ffd98a"))
			arena.fx_shake(0.35)
			Sfx.play("brazier_burn", -6.0, 1.1)
		"buff":
			arena.damage_area(position, float(ab["radius"]), dmg, self, float(ab["knock"]), 0.3)
			add_fury(40.0)
			arena.add_buff(6.0, 1.3, 1.25)
			arena.fx_ring(position, float(ab["radius"]), Color("ff8a5a"))
			arena.banner(Loc.t("hud.crowd.roar"))
			Sfx.play("crowd_cheer", -4.0, 1.0)
		"leap":
			var target_pos: Vector3 = arena.clamp_position(aim_point, radius + 0.2)
			var dist = position.distance_to(target_pos)
			if dist > float(ab["leap"]):
				target_pos = position + (target_pos - position).normalized() * float(ab["leap"])
			invuln_t = 0.4
			position = target_pos
			arena.damage_area(position, float(ab["radius"]), dmg, self, float(ab["knock"]), float(ab["stun"]))
			arena.fx_ring(position, float(ab["radius"]), Color("ffb066"))
			arena.fx_shake(0.6)
			Sfx.play("hit_blunt", -2.0, 0.9)
		"proj":
			var count = int(ab["count"])
			var to = aim_point - position
			to.y = 0.0
			var base_dir = to.normalized()
			var i = 0
			while i < count:
				var spread = (float(i) - float(count - 1) * 0.5) * 0.16
				var dir = base_dir.rotated(Vector3.UP, spread)
				arena.spawn_projectile(position + Vector3(0, 1.2, 0), dir, dmg, self, Color("d8c9a8"))
				i += 1
			Sfx.play("hit_pierce", -4.0, 0.95)
		"guard":
			guard_t = float(ab["duration"])
			arena.fx_ring(position, 1.6, Color("6ea8fe"))
			Sfx.play("shield_block", -4.0, 0.9)
		"heal":
			heal(max_hp * float(ab["heal"]))
			leech_t = float(ab["duration"])
			arena.fx_ring(position, 1.4, Color("7fd07f"))
			Sfx.play("ui_economy", -8.0, 1.1)
		"cone":
			for e in arena.hostiles_of(self):
				if e != null and is_instance_valid(e) and in_arc(e, float(ab["arc"]), float(ab["range"])):
					_hit_enemy(e, dmg, 3.0, float(ab["stun"]))
					e.slow(3.0, 0.6)
			arena.fx_ring(position, float(ab["range"]) * 0.7, Color("d6c08a"))
			Sfx.play("net_grapple", -2.0, 1.0)
		"bomb":
			arena.explode(aim_point, float(ab["radius"]), dmg, self, float(ab["burn"]))
			Sfx.play("brazier_burn", -2.0, 0.95)
		"summon":
			arena.summon_allies(int(ab["count"]), float(ab["duration"]), run.ally_power)
			Sfx.play("crowd_cheer", -6.0, 1.05)
		_:
			pass
	arena.fx_shake(0.2)


func _try_berserk() -> void:
	if berserk_t > 0.0 or fury < 100.0:
		return
	fury = 0.0
	berserk_t = 6.0 + run.berserk_bonus
	arena.fx_ring(position, 3.0, Color("e0553f"))
	arena.fx_shake(0.5)
	arena.banner(Loc.t("hud.berserk"))
	Sfx.play("berserk_dash", -2.0, 1.0)


func _try_shove() -> void:
	if shove_cd > 0.0:
		return
	shove_cd = 3.0 * run.shove_cd_mult
	var reach = 2.4
	var dir = forward()
	var pushed = false
	for e in arena.hostiles_of(self):
		if e == null or not is_instance_valid(e):
			continue
		if not in_arc(e, 120.0, reach):
			continue
		var res: Dictionary = e.take_damage(4.0 * run.dmg_mult, position, self, {"knock": 16.0, "stun": 0.5})
		if float(res.get("damage", 0.0)) > 0.0:
			pushed = true
			run.throws += 1
			var from_center: float = Vector2(e.position.x, e.position.z).length()
			if from_center > arena.arena_radius() - 2.2:
				e.take_damage(14.0 * run.dmg_mult, e.position + dir, self, {"ignore_block": true})
				arena.fx_tag(e.position + Vector3(0, 2.4, 0), "СТЕНА", Color("f0b64b"))
	if pushed:
		Sfx.play("hit", -6.0, 0.8)
		arena.fx_dust(position + dir * 1.2)


func add_fury(amount: float) -> void:
	fury = clampf(fury + amount, 0.0, 100.0)


func _check_parry(attacker) -> bool:
	if not blocking:
		return false
	var incoming: AttackData = null
	if attacker != null and attacker.has_method("current_attack"):
		incoming = attacker.current_attack()
	var outcome := "hit"
	if shield != null:
		if incoming == null:
			incoming = AttackPresets.light(0.4, 0.0)
		outcome = shield.resolve_hit(attacker, incoming)
	else:
		# legacy path: the 0.24 s hold rule
		if block_time <= 0.24:
			outcome = "parry"
	if outcome != "parry":
		return false
	run.parries += 1
	if attacker != null and attacker.has_method("take_damage"):
		var counter = float(run.weapon()["damage"]) * run.dmg_mult * 0.8
		attacker.take_damage(counter, position, self, {"ignore_block": true, "stun": 1.2})
	arena.fx_ring(position + forward() * 0.8, 1.5, Color("00ffcc"))
	arena.fx_tag(position + Vector3(0, 2.6, 0), Loc.t("combat.parry"), Color("00ffcc"))
	arena.fx_shake(0.3)
	Sfx.play("parry_perfect", -2.0, 1.0)
	add_fury(12.0)
	return true


func block_reduction() -> float:
	var base = 0.62 if shield_capable else 0.38
	if run != null:
		base += run.block_bonus
	return clampf(base, 0.0, 0.9)


func take_damage(amount: float, from_pos: Vector3, attacker = null, opts: Dictionary = {}) -> Dictionary:
	if guard_t > 0.0:
		amount *= 0.4
	var res: Dictionary = super.take_damage(amount, from_pos, attacker, opts)
	if float(res.get("damage", 0.0)) > 0.0:
		if run != null:
			run.on_player_hit()
		arena.fx_shake(0.35)
		hurt_flash_t = 0.35
		Sfx.play("hurt", -4.0, randf_range(0.9, 1.1))
	return res


func die() -> void:
	if run != null and run.phoenix and not run.phoenix_used:
		run.phoenix_used = true
		hp = max_hp * 0.4
		alive = true
		state = "idle"
		blocking = false
		stun_t = 0.0
		invuln_t = 2.0
		_update_bar()
		arena.damage_area(position, 5.5, 40.0 * run.dmg_mult, self, 18.0, 1.2)
		arena.fx_ring(position, 5.5, Color("ffd98a"))
		arena.fx_shake(0.8)
		arena.banner("ФЕНИКС")
		Sfx.play("levelup", 0.0, 0.9)
		return
	super.die()


func _update_bar() -> void:
	pass
