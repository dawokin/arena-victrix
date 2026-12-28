extends Control
## End of a run: what the arena remembers.

const Ui = preload("res://scripts/ui/Ui.gd")
const Waves = preload("res://scripts/data/Waves.gd")

var result: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Ui.theme()
	result = App.result
	var won := bool(result.get("conquered", false))
	Music.play_state("VICTORY" if won else "DEFEAT", {"force": true})
	_build()
	SFXManager.hook_buttons(self, -12.0)


func _build() -> void:
	var bg = ColorRect.new()
	bg.color = Color("080706")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	if result.is_empty():
		var center = CenterContainer.new()
		center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(center)
		var btn = Ui.primary_button(Loc.t("over.menu"), 18)
		btn.pressed.connect(_to_menu)
		center.add_child(btn)
		return

	var won = bool(result.get("conquered", false))
	var training = bool(result.get("training", false))

	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel = Ui.panel(26)
	panel.custom_minimum_size = Vector2(720, 0)
	center.add_child(panel)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)

	var kick = Ui.kicker(Loc.t("over.kicker"))
	kick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(kick)
	var title = Ui.big_title(Loc.t("over.victory") if won else Loc.t("over.title"), 48)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var sub = Ui.label("%s · %s %s" % [str(result.get("loc_name", "")), Loc.t("over.wave"), Waves.roman(int(result.get("wave", 1)))], 13, Ui.MUTED)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	# Round 46 — с какой сложностью шёл забег и что она дала по награде
	var diff_name := str(result.get("difficulty_name", ""))
	if diff_name != "":
		var dline = Ui.label("%s · ×%d%%" % [diff_name.to_upper(),
			int(round(float(result.get("reward_mult", 1.0)) * 100.0))], 11, Ui.GOLD_DIM)
		dline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(dline)
	if training:
		var tr = Ui.label(Loc.t("training.done"), 12, Ui.GREEN)
		tr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(tr)
	v.add_child(Ui.hline())

	var grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	var stats = [
		[Loc.t("over.kills"), str(int(result.get("kills", 0))) ],
		[Loc.t("over.time"), Ui.clock(float(result.get("elapsed", 0.0)))],
		[Loc.t("over.series"), str(int(result.get("best_series", 0)))],
		[Loc.t("over.glory"), str(int(result.get("glory", 0)))],
		[Loc.t("over.laurels"), "+%d" % int(result.get("laurels", 0))],
		[Loc.t("hud.backstabs"), str(int(result.get("backstabs", 0)))],
	]
	for st in stats:
		var arr: Array = st
		var cell = VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_child(Ui.label(str(arr[0]), 10, Ui.MUTED))
		cell.add_child(Ui.label(str(arr[1]), 22, Ui.GOLD if str(arr[1]).begins_with("+") else Ui.TEXT))
		grid.add_child(cell)

	v.add_child(Ui.hline())
	if not training and not result.get("contract_name", "").is_empty():
		var ok = bool(result.get("contract_done", false))
		var row = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.add_child(Ui.label(Loc.t("over.contract_done") if ok else Loc.t("over.contract_failed"), 12, Ui.GREEN if ok else Ui.RED))
		row.add_child(Ui.stretch(true, false))
		row.add_child(Ui.label(str(result.get("contract_name", "")), 12, Ui.MUTED))
		v.add_child(row)

	var buttons = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	var again = Ui.primary_button(Loc.t("over.retry"), 18)
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	again.custom_minimum_size = Vector2(0, 52)
	again.pressed.connect(_retry)
	buttons.add_child(again)
	var bar = Ui.button(Loc.t("over.barracks"), 13)
	bar.custom_minimum_size = Vector2(150, 52)
	bar.pressed.connect(_to_barracks)
	buttons.add_child(bar)
	var menu = Ui.button(Loc.t("over.menu"), 13)
	menu.custom_minimum_size = Vector2(130, 52)
	menu.pressed.connect(_to_menu)
	buttons.add_child(menu)
	v.add_child(buttons)

	var record = Ui.label(Loc.tf("pause.record", [Save.best_kills, _best_time(), Waves.roman(maxi(1, Save.best_wave))]), 10, Ui.GOLD_DIM)
	record.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(record)


func _best_time() -> String:
	return Ui.clock(float(result.get("elapsed", 0.0)))


func _retry() -> void:
	SFXManager.play_ui("ui_economy", -8.0)
	App.start_run(str(result.get("loc_id", "colosseum")), bool(result.get("training", false)))


func _to_barracks() -> void:
	SFXManager.play_ui("ui_economy", -8.0)
	App.show_barracks()


func _to_menu() -> void:
	SFXManager.play_ui("ui_economy", -8.0)
	App.show_lobby()
