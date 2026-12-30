extends Node
## Renders a handful of reference screenshots on a real GPU/GL context and
## writes them to user://shots/. Run it with:
##   xvfb-run godot --path godot --rendering-driver opengl3 -- --shots
## Used by CI so the agent can look at the actual UI.
##
## Round 50 — кадры стали сравниваемыми: в начале пасса ставится фиксированное
## зерно ГПСЧ, а CI гоняет этот режим с `--fixed-fps 30`, чтобы шаг времени не
## зависел от скорости софтверного GL. Без этого два прогона одного и того же
## кода давали разные фазы анимации толпы, и любой пиксельный диф шумел.
## Эталон и пороги — `tools/shot_diff.py`, кадры — `.ci/shots`.
const RNG_SEED := 424242

const SHOT_DIR := "user://shots"

var shots: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# детерминизм: толпа, частицы и мелкие «случайности» кадра должны совпадать
	# между прогонами, иначе визуальный диф ловит не регресс, а бросок кубика
	seed(RNG_SEED)
	print("=== Arena Victrix screenshot pass === seed=", RNG_SEED)
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	var watchdog := Timer.new()
	watchdog.one_shot = true
	# под `--fixed-fps 30` кадр на llvmpipe стоит дороже реального времени,
	# поэтому запас таймаута больше: пасс не должен падать от медленного рендера
	watchdog.wait_time = 600.0
	watchdog.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(watchdog)
	watchdog.timeout.connect(_on_watchdog)
	watchdog.start()
	_run()


func _on_watchdog() -> void:
	print("SHOTS WATCHDOG")
	get_tree().quit(2)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	shots += 1
	var path := SHOT_DIR + "/" + file_name + ".png"
	var err := img.save_png(path)
	print("  shot ", path, " ", img.get_width(), "x", img.get_height(), " err=", err)


func _count_meshes(node: Node) -> int:
	var total := 0
	for c in node.get_children():
		if c is MeshInstance3D:
			total += 1
		total += _count_meshes(c)
	return total


func _meshes(node: Node, out: Array) -> void:
	for c in node.get_children():
		if c is MeshInstance3D:
			out.append(c)
		_meshes(c, out)


func _report(stage: Node) -> void:
	var cam: Camera3D = stage.get("camera")
	var ply = stage.get("player")
	var dir = stage.get("director")
	print("REPORT meshes=", _count_meshes(stage))
	if cam != null:
		print("REPORT camera pos=", cam.global_position, " rot_deg=", cam.rotation_degrees, " fov=", cam.fov)
	if ply != null:
		print("REPORT player pos=", ply.global_position, " scale=", ply.scale, " visible=", ply.visible)
		var pm: Array = []
		_meshes(ply, pm)
		print("REPORT player mesh count=", pm.size())
		for m in pm:
			var mm: MeshInstance3D = m
			var box: AABB = mm.get_aabb()
			print("   player mesh ", mm.name, " local_size=", box.size, " scale=", mm.scale, " pos=", mm.position)
	if dir != null:
		print("REPORT director state=", dir.get("state"), " queue=", dir.get("spawn_queue").size() if dir.get("spawn_queue") != null else -1)
	var run = stage.get("run")
	if run != null:
		print("REPORT run wave=", run.get("wave"), " training=", run.get("training"), " loc=", str(run.get("loc")))
	var all_meshes: Array = []
	_meshes(stage, all_meshes)
	var biggest: Array = []
	for m in all_meshes:
		var mm2: MeshInstance3D = m
		var gs: Vector3 = mm2.global_transform.basis.get_scale()
		var aabb: AABB = mm2.get_aabb()
		biggest.append([aabb.size.x * gs.x * aabb.size.y * gs.y * aabb.size.z * gs.z, str(mm2.name), mm2.global_position, aabb.size, gs])
	biggest.sort_custom(func(a, b): return a[0] > b[0])
	var i := 0
	while i < 8 and i < biggest.size():
		print("   biggest ", biggest[i][1], " vol=", int(biggest[i][0]), " gpos=", biggest[i][2], " local_aabb=", biggest[i][3], " gscale=", biggest[i][4])
		i += 1


## A spot between a fighter and the player: open sand where the tell reads
## instead of being buried under the bodies.
## Pushes the rest of the wave to the far sand, so a portrait is about the body
## in frame and not about the crowd chewing on it.
func _clear_stage(arena, keep) -> void:
	if arena == null or keep == null:
		return
	var i := 0
	for f in arena.fighters:
		if f == null or not is_instance_valid(f) or f == keep:
			continue
		i += 1
		f.global_position = Vector3(13.0 + float(i) * 0.9, 0.0, 13.0 + float(i) * 0.5)


func _tell_spot(from_node: Node3D, to_node: Node3D, ahead: float) -> Vector3:
	var d: Vector3 = to_node.position - from_node.position
	d.y = 0.0
	if d.length_squared() < 0.0001:
		return Vector3(from_node.position.x, 0.0, from_node.position.z)
	return from_node.position + d.normalized() * ahead + Vector3(0.0, 0.0, 0.0)


func _run() -> void:
	await _wait(1.2)
	await _shot("01-lobby")

	App.show_barracks()
	await _wait(0.8)
	await _shot("02-barracks")

	# the talent register: gold keystones and one crimson legendary on the same
	# screen as the numbers, so the frame shows both registers of the barracks
	var barracks_screen = App.host.get_child(0) if App.host != null and App.host.get_child_count() > 0 else null
	if barracks_screen != null and barracks_screen.has_method("open_talents"):
		barracks_screen.open_talents()
		await _wait(0.7)
		await _shot("02b-talents")

	App.start_run("colosseum", false)
	await _wait(6.5)
	await _shot("03-arena")

	# telegraph: the enemy tells only — emerald arc (parryable) and a crimson
	# wedge (a crush). The player has no floor sector any more: his read is the
	# blade ribbon, so the shot shows the ribbon and the two enemy colours.
	var tt_arena = App.host.get_child(0) if App.host != null and App.host.get_child_count() > 0 else null
	if tt_arena != null and tt_arena.player != null:
		Tokens.reset_pool()
		for existing in tt_arena.fighters:
			if existing != null and existing.has_method("telegraph_state") and existing.telegraph != null:
				existing.telegraph.cancel()
		# the tells sit on live enemies, facing their own yaw, so the frame reads
		# like a real wind-up: emerald arc on one, crimson wedge on another
		var foes: Array = tt_arena.hostiles_of(tt_arena.player)
		var arc_pos := Vector3(0.9, 0.0, 0.7)
		var arc_yaw := 0.0
		var wedge_pos := Vector3(-2.7, 0.0, 1.0)
		var wedge_yaw := 0.0
		if foes.size() >= 1 and foes[0] != null:
			arc_pos = _tell_spot(foes[0], tt_arena.player, 1.3)
			arc_yaw = foes[0].yaw
		if foes.size() >= 2 and foes[1] != null:
			wedge_pos = _tell_spot(foes[1], tt_arena.player, 1.3)
			wedge_yaw = foes[1].yaw
		var mine := AttackTelegraph.new()
		mine.name = "ShotParryTell"
		tt_arena.add_child(mine)
		mine.global_position = arc_pos
		mine.rotation.y = arc_yaw
		mine.show_arc(2.4, 105.0, AttackData.PARRYABLE_COLOR)
		mine.set_progress(0.92)
		var thrust := AttackTelegraph.new()
		thrust.name = "ShotThrustTell"
		tt_arena.add_child(thrust)
		thrust.global_position = wedge_pos
		thrust.rotation.y = wedge_yaw
		thrust.show_wedge(3.0, 0.9, AttackData.UNPARRYABLE_COLOR)
		thrust.set_progress(0.9)
		# the gladiator's own read is the ribbon: let the real animator sweep the
		# arm through the strike phase, so the smear is built from blade motion
		var ply = tt_arena.player
		ply.trail_tint = Color("7dffa8")
		ply._set_state("strike")
		ply.state_t = 0.0
		# headless runs at a handful of frames per second, so a real-time sweep
		# would sample the blade once: step the arm by hand to build the fan
		var arm_basis: Basis = Basis.IDENTITY
		if ply.weapon_node != null:
			arm_basis = ply.weapon_node.basis
		var step := 0
		while step < 8:
			ply._update_trail(0.006)
			# WeaponTrail3D сэмплирует сам в `_process`: в headless кадры редкие,
			# поэтому ленту двигаем вручную — иначе веер соберётся из одной точки
			ply.trail_step(0.006)
			if ply.weapon_node != null:
				ply.weapon_node.rotate_y(deg_to_rad(-10.0))
			step += 1
		await _wait(0.03)
		print("telegraph shot: parry arc verts=", mine.vertex_count,
			" progress=", mine.progress,
			" wedge verts=", thrust.vertex_count, " kind=", thrust.kind,
			" trail points=", ply.trail_point_count())
		await _shot("08-telegraph")
		mine.hide_zone()
		thrust.queue_free()
		if ply.weapon_node != null:
			ply.weapon_node.basis = arm_basis
		ply.clear_trail()
		ply._set_state("idle")
		ply.trail_tint = Color(0, 0, 0, 0)

	var stage = App.host.get_child(0) if App.host != null and App.host.get_child_count() > 0 else null
	if stage != null:
		_report(stage)

	var arena = stage
	if arena != null and arena.has_method("open_pause"):
		arena.open_pause()
		await _wait(0.4)
		await _shot("04-pause")
		arena.resume()

	# close-up: the rig, weapons and shields from a player-eye 3/4 angle
	if arena != null and arena.player != null:
		var ply = arena.player
		# a portrait wants a quiet stage: the gladiator takes the empty quarter
		# of the arena, the rest of the wave is pushed to the far sand
		ply.global_position = Vector3(0.0, 0.0, -10.0)
		ply.yaw = 0.0
		_clear_stage(arena, ply)
		await _wait(0.8)
		var fwd: Vector3 = ply.forward()
		var side: Vector3 = Vector3(fwd.z, 0.0, -fwd.x)
		ply.model.scale = Vector3.ONE * ply.body_scale
		if arena.fighters.size() > 1:
			var foe = arena.fighters[1]
			foe.position = ply.position - side * 1.35 + fwd * 0.55
			foe.face_towards(ply.position)
			foe._spawn_t = 0.0
			foe.model.scale = Vector3.ONE * foe.body_scale
		if arena.hud != null:
			arena.hud.visible = false
		var cam := Camera3D.new()
		arena.add_child(cam)
		# Round 40: портрет скелета. Ближе и ниже, чем общий план: в кадр обязаны
		# попасть стыки (локоть, колено, кисть, стопа), а не две фигурки на песке.
		cam.fov = 42.0
		cam.global_position = ply.position + fwd * 3.5 + side * 1.15 + Vector3(0, 1.55, 0)
		cam.look_at(ply.position + Vector3(0, 1.02, 0), Vector3.UP)
		cam.current = true
		await _wait(0.5)
		await _shot("06-rig")
		# round 31: the guard itself, from the sword side. The scutum hangs on
		# the shield side; the gladius rises out of the fist outside its rim and
		# never crosses the board — the check that proves it is in SmokeTest, this
		# is the frame a human can look at.
		ply.set_process(false)
		ply._set_state("idle")
		ply.attack_buffered = false
		var hold31 := 0
		while hold31 < 48:
			ply._animate(0.016)
			hold31 += 1
		cam.global_position = ply.position + fwd * 4.2 - side * 2.6 + Vector3(0, 1.75, 0)
		cam.look_at(ply.position + Vector3(0, 1.02, 0), Vector3.UP)
		await _wait(0.3)
		ply._clear_flash()
		await _shot("10-stance")
		ply.set_process(true)
		# round 32: the tap block, caught at the top of the raise. The board is
		# thrown out ahead of the chest, the sword hand is already behind the hip
		# for the answer, and the rim burns gold — the four-tenths-of-a-second
		# window a player is meant to time, frozen for the docs.
		ply.set_process(false)
		ply._set_state("idle")
		ply.attack_buffered = false
		ply.invuln_t = 5.0
		ply.flash_t = 0.0
		ply._clear_flash()
		ply.blocking = true
		if ply.shield != null:
			ply.shield.blocking = true
			ply.shield.raise_t = ply.shield.RAISE_TIME
			ply.shield.cooldown_t = ply.shield.RECOVER_TIME
		ply.animator.shield_raised()
		if ply.shield_glint != null:
			ply.shield_glint.visible = true
		if ply.glint_mat != null:
			ply.glint_mat.albedo_color = Color(1.0, 0.92, 0.55, 1.0)
		var hold32 := 0
		while hold32 < 26:
			ply._animate(0.016)
			hold32 += 1
		# the sparring partner would stand between the lens and the board: the
		# frame is about the gold rim, so he is sent to the far sand
		if arena.fighters.size() > 1:
			var spare = arena.fighters[1]
			if spare != null and is_instance_valid(spare):
				spare.position = ply.position + fwd * 9.0 - side * 7.0
		# the camera moves to the SHIELD side and to the FRONT of the model's own
		# basis: the scutum is what this frame is about, and its glowing rim is on
		# the convex face, so a lens behind the man would shoot the back of a board
		var mf32: Vector3 = ply.model.global_transform.basis.z.normalized()
		var ms32: Vector3 = ply.model.global_transform.basis.x.normalized()
		cam.global_position = ply.position + mf32 * 3.0 + ms32 * 2.6 + Vector3(0, 1.70, 0)
		cam.look_at(ply.position + Vector3(0, 1.14, 0), Vector3.UP)
		# the pulse is a live 7 Hz sine; freeze it at its bright beat for the still
		if ply.glint_mat != null:
			ply.glint_mat.albedo_color = Color(1.0, 0.95, 0.62, 1.0)
		print("11-block glint: visible=%s alpha=%.2f" %
			[str(ply.shield_glint != null and ply.shield_glint.visible),
			ply.glint_mat.albedo_color.a if ply.glint_mat != null else -1.0])
		await _wait(0.3)
		ply._clear_flash()
		await _shot("11-block")
		if ply.shield_glint != null:
			ply.shield_glint.visible = false
		if ply.shield != null:
			ply.shield.blocking = false
			ply.shield.raise_t = 0.0
		ply.blocking = false
		ply.set_process(true)
		# round 27: the charge caught at the punch — the board driven out, the
		# blade cutting from behind it, the shoulder behind both. The body is
		# stepped by hand so the frame lands on the beat and not wherever the
		# frame clock happens to be.
		ply.set_process(false)
		# untouchable while the frame is posed: a frozen body cannot shake off
		# the hit flash, and a red gladiator reads as a bug, not as a charge
		ply.invuln_t = 5.0
		ply.flash_t = 0.0
		ply._clear_flash()
		ply._set_state("bash")
		var charge_t := 0.0
		while charge_t < 0.19:
			ply.state_t = charge_t
			ply._animate(0.016)
			charge_t += 0.016
		# hold the beat: the board is on a spring, so it needs a few frames at
		# full reach before the frame is worth looking at
		var hold := 0
		while hold < 4:
			ply.state_t = 0.19
			ply._animate(0.016)
			hold += 1
		# the charge keeps the portrait camera, one step closer and lower: the
		# arena camera is still lerping to a body that was just teleported
		cam.fov = 34.0
		var f27 := Vector3(sin(ply.yaw), 0.0, cos(ply.yaw))
		var s27 := Vector3(cos(ply.yaw), 0.0, -sin(ply.yaw))
		cam.global_position = ply.global_position + f27 * 3.4 + s27 * 1.5 + Vector3(0, 1.7, 0)
		cam.look_at(ply.global_position + Vector3(0, 1.05, 0), Vector3.UP)
		await _wait(0.35)
		ply._clear_flash()
		await _shot("09-bash")
		ply.set_process(true)
		ply._set_state("idle")
		cam.queue_free()
		if arena.camera != null:
			arena.camera.make_current()
		if arena.hud != null:
			arena.hud.visible = true
		await _wait(0.2)

	# ragdoll: kill a fighter in front of the camera and watch the corpse settle
	if arena != null and arena.player != null and arena.fighters.size() > 1:
		arena.spawn_enemy("pit_fighter", false, "", "enemy")
		var victim = arena.fighters[arena.fighters.size() - 1]
		if victim != null:
			victim.position = arena.player.position + arena.player.forward() * 2.6 \
				+ Vector3(0.9, 0, 0)
			victim.face_towards(arena.player.position)
			victim._spawn_t = 0.0
			victim.invuln_t = 0.0
			victim.model.scale = Vector3.ONE * victim.body_scale
			await _wait(0.2)
			victim.take_damage(9999.0, arena.player.position - arena.player.forward() * 1.4,
				arena.player, {"knock": 9.0})
			await _wait(2.6)
			var corpses := 0
			var centre := Vector3.ZERO
			var counted := 0
			for ch in arena.get_children():
				if str(ch.name).begins_with("Ragdoll"):
					corpses += 1
					for b in ch.get_children():
						if b is RigidBody3D:
							centre += b.global_position
							counted += 1
			if counted > 0:
				centre /= float(counted)
			print("  ragdoll check: corpse_root=", victim.ragdoll != null,
				" roots=", corpses, " bodies=", counted, " centre=", centre,
				" victim_pos=", victim.position)
			var cam3 := Camera3D.new()
			arena.add_child(cam3)
			cam3.fov = 50.0
			var look: Vector3 = centre + Vector3(0, 0.2, 0)
			var dir_out: Vector3 = (victim.position - arena.player.position)
			dir_out.y = 0.0
			if dir_out.length() < 0.2:
				dir_out = Vector3(0, 0, 1)
			dir_out = dir_out.normalized()
			cam3.global_position = look + dir_out * 4.0 + Vector3(2.0, 2.9, 0)
			cam3.look_at(look, Vector3.UP)
			cam3.current = true
			if arena.hud != null:
				arena.hud.visible = false
			await _shot("07-ragdoll")
			cam3.queue_free()
			if arena.camera != null:
				arena.camera.make_current()
			if arena.hud != null:
				arena.hud.visible = true
			await _wait(0.2)

	# Round 41: роли врагов в один ряд. Шесть архетипов, шесть силуэтов — шлем,
	# панцирь, плечи, обмотки, колчан и сеть должны различаться с одного взгляда.
	if arena != null:
		var roles41 := ["pit_fighter", "skirmisher", "murmillo", "retiarius",
			"sagittarius", "champion"]
		_clear_stage(arena, null)
		for r41 in roles41:
			arena.spawn_enemy(str(r41), false, "", "enemy")
		var news41: Array = arena.fighters.slice(maxi(0, arena.fighters.size() - roles41.size()))
		var idx41 := 0
		for e41 in news41:
			var f41 = e41
			if f41 == null or not is_instance_valid(f41):
				continue
			var x41: float = (float(idx41) - 2.5) * 1.62
			f41.global_position = Vector3(x41, 0.0, 2.0)
			f41.face_towards(Vector3(x41, 0.0, 24.0))
			f41.model.scale = Vector3.ONE * f41.body_scale
			f41._spawn_t = 0.0
			f41.set_process(false)
			f41._set_state("idle")
			f41._animate(0.016)
			idx41 += 1
		# всё, что не в ряду, на кадр не попадает: прячем модели, а не тела,
		# иначе бой продолжится в пустоте и сломает следующие кадры
		var hidden41: Array = []
		for f42 in arena.fighters:
			if news41.has(f42):
				continue
			if f42 != null and is_instance_valid(f42) and f42.model != null:
				hidden41.append(f42.model)
				f42.model.visible = false
		var cam41 := Camera3D.new()
		arena.add_child(cam41)
		cam41.fov = 42.0
		cam41.global_position = Vector3(0.0, 1.55, 9.2)
		cam41.look_at(Vector3(0.0, 1.00, 2.0), Vector3.UP)
		cam41.current = true
		if arena.hud != null:
			arena.hud.visible = false
		await _wait(0.5)
		await _shot("12-roles")
		for m41 in hidden41:
			if m41 != null and is_instance_valid(m41):
				m41.visible = true
		cam41.queue_free()
		if arena.camera != null:
			arena.camera.make_current()
		if arena.hud != null:
			arena.hud.visible = true
		await _wait(0.2)

	# fixed overhead camera: shows the arena layout regardless of the game camera
	if arena != null and arena.camera != null:
		var top := Camera3D.new()
		arena.add_child(top)
		top.global_position = Vector3(0.0, 62.0, 0.01)
		top.fov = 60.0
		top.look_at(Vector3.ZERO, Vector3.UP)
		top.make_current()
		await _wait(0.3)
		await _shot("05-overhead")
		arena.camera.make_current()
		await _wait(0.2)

	print("=== shots: ", shots, " === fps=", Engine.get_frames_per_second())
	get_tree().quit(0)
