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


func _report(stage: Node) -> void:
	var cam: Camera3D = stage.get("camera")
	var ply = stage.get("player")
	print("REPORT meshes=", _count_meshes(stage), " fighters=", stage.get("fighters").size() if stage.get("fighters") != null else -1)
	if cam != null:
		print("REPORT camera pos=", cam.global_position, " rot_deg=", cam.rotation_degrees, " fov=", cam.fov)
	if ply != null:
		print("REPORT player pos=", ply.global_position, " scale=", ply.scale, " visible=", ply.visible)
	for c in stage.get_children():
		if c is Node3D:
			print("REPORT node3d ", c.name, " ", (c as Node3D).global_position, " children=", c.get_child_count())


func _run() -> void:
	await _wait(1.2)
	await _shot("01-lobby")

	App.show_barracks()
	await _wait(0.8)
	await _shot("02-barracks")

	App.start_run("colosseum", false)
	await _wait(6.5)
	await _shot("03-arena")

	var stage = App.host.get_child(0) if App.host != null and App.host.get_child_count() > 0 else null
	if stage != null:
		_report(stage)

	var arena = stage
	if arena != null and arena.has_method("open_pause"):
		arena.open_pause()
		await _wait(0.4)
		await _shot("04-pause")
		arena.resume()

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
