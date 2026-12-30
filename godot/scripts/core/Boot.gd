extends Node
## Entry point. Loads the save file, then hands control to the App router.
## `--smoke` (after `--`) runs the headless integration test instead of waiting
## for a human to press buttons; `--audit` runs the content audit (round 43) and
## exits with code 1 if the tables are inconsistent; `--bench` (round 50) меряет
## производительность, память и загрузку и падает на выходе за бюджеты.

const SmokeTest = preload("res://tools/SmokeTest.gd")
const ShotTool = preload("res://tools/ShotTool.gd")
const AuditTool = preload("res://tools/AuditTool.gd")
const BenchTool = preload("res://tools/BenchTool.gd")


func _ready() -> void:
	Save.load_game()
	App.boot(self)
	var args = OS.get_cmdline_user_args()
	if args.has("--smoke") or OS.get_cmdline_args().has("--smoke"):
		var runner: Node = SmokeTest.new()
		# Parent it to the autoload, not to this scene: App._swap() clears the
		# whole screen host, which would take the test runner with it.
		App.add_child(runner)
	elif args.has("--shots") or OS.get_cmdline_args().has("--shots"):
		var shooter: Node = ShotTool.new()
		App.add_child(shooter)
	elif args.has("--audit") or OS.get_cmdline_args().has("--audit"):
		var auditor: Node = AuditTool.new()
		App.add_child(auditor)
	elif args.has("--bench") or OS.get_cmdline_args().has("--bench"):
		var bencher: Node = BenchTool.new()
		App.add_child(bencher)
