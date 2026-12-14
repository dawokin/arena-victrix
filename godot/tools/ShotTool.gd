extends Node
## Renders a handful of reference screenshots on a real GPU/GL context and
## writes them to user://shots/. Run it with:
##   xvfb-run godot --path godot --rendering-driver opengl3 -- --shots
## Used by CI so the agent can look at the actual UI.

const SHOT_DIR := "user://shots"

var shots: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	print("=== Arena Victrix screenshot pass ===")
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	var watchdog := Timer.new()
	watchdog.one_shot = true
	watchdog.wait_time = 180.0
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


## TEMP diagnostic (round 12): the braziers show two long thin red slivers with
## a black underside. Walk every mesh, project its box, and print the ones that
## land as a thin horizontal sliver so the culprit has a name instead of a guess.
func _dump_slivers(stage: Node, tag: String) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for mi in stage.find_children("*", "MeshInstance3D", true, false):
		var inst: MeshInstance3D = mi
		if inst.mesh == null or not inst.is_visible_in_tree():
			continue
		var bb: AABB = inst.get_aabb()
		if bb.size == Vector3.ZERO:
			continue
		var gt: Transform3D = inst.global_transform
		var pts: Array[Vector2] = []
		var behind := false
		for k in 8:
			var w: Vector3 = gt * bb.get_endpoint(k)
			if cam.is_position_behind(w):
				behind = true
				break
			pts.append(cam.unproject_position(w))
		if behind or pts.size() != 8:
			continue
		var r := Rect2(pts[0], Vector2.ZERO)
		for p in pts:
			r = r.expand(p)
		if r.size.x > 28.0 and r.size.y < 26.0:
			print("SLIVER[%s] %s rect=%s world=%s size=%s" %
				[tag, str(inst.get_path()), str(r), str(gt.origin), str(bb.size)])


## TEMP: the longest triangle edge in every mesh under the colosseum/rigs. A
## merged crowd or stand mesh that swallowed a stray vertex shows up here as a
## multi-metre edge, which is exactly the shape of the flying red sliver.
func _dump_stretch(stage: Node, tag: String) -> void:
	var rows: Array = []
	for mi in stage.find_children("*", "MeshInstance3D", true, false):
		var inst: MeshInstance3D = mi
		if inst.mesh == null or not (inst.mesh is ArrayMesh):
			continue
		var arrs: Array = (inst.mesh as ArrayMesh).surface_get_arrays(0)
		if arrs.size() == 0:
			continue
		var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrs[Mesh.ARRAY_INDEX] if arrs[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var tri: int = idx.size() / 3 if idx.size() > 0 else verts.size() / 3
		var worst := 0.0
		var worst_pair := ""
		var t := 0
		while t < tri:
			var ia: int = idx[t * 3] if idx.size() > 0 else t * 3
			var ib: int = idx[t * 3 + 1] if idx.size() > 0 else t * 3 + 1
			var ic: int = idx[t * 3 + 2] if idx.size() > 0 else t * 3 + 2
			if ia >= verts.size() or ib >= verts.size() or ic >= verts.size():
				t += 1
				continue
			var va: Vector3 = verts[ia]
			var vb: Vector3 = verts[ib]
			var vc: Vector3 = verts[ic]
			for pair in [[va, vb], [vb, vc], [va, vc]]:
				var dd: float = (pair[0] as Vector3).distance_to(pair[1] as Vector3)
				if dd > worst:
					worst = dd
					worst_pair = "%s -> %s" % [str(pair[0]), str(pair[1])]
			t += 1
		if worst > 2.5:
			rows.append("%s edge=%.2f %s" % [str(inst.get_path()), worst, worst_pair])
	rows.sort()
	for r in rows:
		print("STRETCH[%s] %s" % [tag, r])


## TEMP: which mesh owns a given pixel, and which meshes are flat red boards?
func _probe(stage: Node, pixels: Array, tag: String) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for px in pixels:
		var target: Vector2 = px
		var hits: Array = []
		for mi in stage.find_children("*", "MeshInstance3D", true, false):
			var inst: MeshInstance3D = mi
			if inst.mesh == null or not inst.is_visible_in_tree():
				continue
			var bb: AABB = inst.get_aabb()
			var gt: Transform3D = inst.global_transform
			var r := Rect2()
			var first := true
			var ok := true
			for k in 8:
				var w: Vector3 = gt * bb.get_endpoint(k)
				if cam.is_position_behind(w):
					ok = false
					break
				var p: Vector2 = cam.unproject_position(w)
				if first:
					r = Rect2(p, Vector2.ZERO)
					first = false
				else:
					r = r.expand(p)
			if not ok or first:
				continue
			if r.has_point(target):
				hits.append("%s dist=%.1f aabb=%s" % [str(inst.get_path()),
					cam.global_position.distance_to(gt.origin), str(bb.size)])
		hits.sort()
		print("PROBE[%s] %s -> %d hits" % [tag, str(target), hits.size()])
		var shown := 0
		for h in hits:
			if shown >= 10:
				break
			print("   ", h)
			shown += 1


## TEMP: every tall/flat object whose albedo is red, so a stray board has a name.
func _dump_red(stage: Node, tag: String) -> void:
	for mi in stage.find_children("*", "MeshInstance3D", true, false):
		var inst: MeshInstance3D = mi
		if inst.mesh == null:
			continue
		var mo: Material = inst.material_override
		if mo == null and inst.mesh.get_surface_count() > 0:
			mo = inst.mesh.surface_get_material(0)
		if not (mo is StandardMaterial3D):
			continue
		var c: Color = (mo as StandardMaterial3D).albedo_color
		if c.r > 0.45 and c.g < 0.30 and c.b < 0.30 and inst.get_aabb().size.x > 0.6:
			print("RED[%s] %s pos=%s aabb=%s col=%s" % [tag, str(inst.get_path()),
				str(inst.global_position), str(inst.get_aabb().size), c.to_html(false)])


func _run() -> void:
	await _wait(1.2)
	await _shot("01-lobby")

	App.show_barracks()
	await _wait(0.8)
	await _shot("02-barracks")

	App.start_run("colosseum", false)
	await _wait(6.5)
	await _shot("03-arena")

	# telegraph: both ground shapes in one frame — the player's slash fan and a
	# thrust wedge. Driven directly, so no AI or attack token can steal them.
	var tt_arena = App.host.get_child(0) if App.host != null and App.host.get_child_count() > 0 else null
	if tt_arena != null and tt_arena.player != null:
		Tokens.reset_pool()
		for existing in tt_arena.fighters:
			if existing != null and existing.has_method("telegraph_state") and existing.telegraph != null:
				existing.telegraph.cancel()
		var mine: AttackTelegraph = tt_arena.player.swing_tell
		if mine != null:
			mine.show_arc(3.4, 122.0, Color("f0b64b"))
			mine.set_progress(0.95)
		var thrust := AttackTelegraph.new()
		thrust.name = "ShotThrustTell"
		tt_arena.add_child(thrust)
		thrust.global_position = Vector3(-3.1, 0.0, 1.4)
		thrust.rotation.y = 0.9
		thrust.show_wedge(3.8, 1.0, Color("d9534a"))
		thrust.set_progress(0.9)
		await _wait(0.15)
		print("telegraph shot: arc verts=", mine.vertex_count if mine != null else -1,
			" progress=", mine.progress if mine != null else -1.0,
			" wedge verts=", thrust.vertex_count, " kind=", thrust.kind)
		await _shot("08-telegraph")
		if mine != null:
			mine.hide_zone()
		thrust.queue_free()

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
		ply.position = Vector3(0, 0, 0)
		await _wait(0.8)
		var fwd: Vector3 = ply.forward()
		var side: Vector3 = Vector3(fwd.z, 0.0, -fwd.x)
		ply.model.scale = Vector3.ONE * ply.body_scale
		if arena.fighters.size() > 1:
			var foe = arena.fighters[1]
			foe.position = ply.position - side * 1.9 + fwd * 0.6
			foe.face_towards(ply.position)
			foe._spawn_t = 0.0
			foe.model.scale = Vector3.ONE * foe.body_scale
		if arena.hud != null:
			arena.hud.visible = false
		var cam := Camera3D.new()
		arena.add_child(cam)
		cam.fov = 38.0
		cam.global_position = ply.position + fwd * 5.4 + side * 2.0 + Vector3(0, 2.6, 0)
		cam.look_at(ply.position + Vector3(0, 1.05, 0), Vector3.UP)
		cam.current = true
		await _wait(0.5)
		await RenderingServer.frame_post_draw
		_dump_slivers(arena, "06")
		_probe(arena, [Vector2(770.0, 158.0), Vector2(1000.0, 158.0), Vector2(1100.0, 470.0)], "06")
		_dump_stretch(arena, "06")
		_dump_red(arena, "06")
		await _shot("06-rig")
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

	print("=== shots: ", shots, " ===")
	get_tree().quit(0)
