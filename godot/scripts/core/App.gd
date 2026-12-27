extends Node
## Screen router. Owns the current Run and swaps screens with a short fade,
## so no scene files other than Boot.tscn are needed.

const RunScript = preload("res://scripts/game/Run.gd")
## Round 43 — служебные клавиши (F9 — контент-аудит). Живут в autoload, поэтому
## переживают смену экрана и работают на паузе.
const DevToolsScript = preload("res://scripts/dev/DevTools.gd")

var host: Node = null
var run: RunScript = null
var result: Dictionary = {}

var dev: DevToolsScript = null
var _overlay: CanvasLayer = null
var _fade: ColorRect = null
var _alpha: float = 0.0
var _target: float = 0.0
var _pending: String = ""
var _switching: bool = false


func boot(scene_root: Node) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	host = scene_root
	_overlay = CanvasLayer.new()
	_overlay.layer = 90
	add_child(_overlay)
	_fade = ColorRect.new()
	_fade.color = Color(0.0, 0.0, 0.0, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_fade)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# F9-аудит ставится раньше первого экрана: он не зависит от того, что
	# сейчас на экране, и не должен пропадать при смене сцены.
	dev = DevToolsScript.new()
	add_child(dev)
	show_lobby()


func _process(delta: float) -> void:
	if _fade == null:
		return
	if _switching:
		_alpha = move_toward(_alpha, _target, delta / 0.10)
		if _alpha >= 1.0 and _pending != "":
			var path = _pending
			_pending = ""
			_swap(path)
			_target = 0.0
		elif _alpha <= 0.0 and _pending == "":
			_switching = false
		_fade.color = Color(0.0, 0.0, 0.0, _alpha)


func go(path: String) -> void:
	if _switching:
		return
	_switching = true
	_pending = path
	_target = 1.0


func _swap(path: String) -> void:
	get_tree().paused = false
	if host == null:
		return
	for c in host.get_children():
		host.remove_child(c)
		c.queue_free()
	var scr: Variant = load(path)
	if scr == null:
		push_error("Arena Victrix: missing screen " + path)
		return
	var node: Node = null
	if scr is PackedScene:
		node = (scr as PackedScene).instantiate()
	elif scr is GDScript:
		node = (scr as GDScript).new()
	if node == null:
		push_error("Arena Victrix: cannot instantiate " + path)
		return
	host.add_child(node)


func show_lobby() -> void:
	run = null
	go("res://scripts/ui/LudusMenu.gd")


func show_barracks() -> void:
	run = null
	go("res://scripts/ui/BarracksUI.gd")


func start_run(loc_id: String, training: bool = false) -> void:
	run = RunScript.new(loc_id, training)
	result = {}
	go("res://scenes/ArenaMain.tscn")


func restart_run() -> void:
	if run != null:
		start_run(str(run.loc_id), bool(run.training))
	else:
		show_lobby()


func end_run(conquered: bool = false, _player_name: String = "") -> void:
	# Round 39: забег кончился — сессия коопа тоже. Иначе лобби вернулось бы к
	# живому сокету, из которого уже никто не ждёт бойцов.
	if NetworkManager.is_coop_mode:
		NetworkManager.leave_game()
	if run == null:
		show_lobby()
		return
	var finished: RunScript = run
	result = finished.build_result(conquered)
	run = null
	go("res://scripts/ui/GameOver.gd")


func quit_game() -> void:
	get_tree().quit()
