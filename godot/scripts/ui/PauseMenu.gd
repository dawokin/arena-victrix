extends CanvasLayer
## Pause overlay: run stats, settings, contract and the way out.

const Ui = preload("res://scripts/ui/Ui.gd")
const ControlsPanelScene = preload("res://scripts/ui/ControlsPanel.gd")
const Waves = preload("res://scripts/data/Waves.gd")

var arena = null
var root: Control
var volume_slider: HSlider
var toggle_buttons: Dictionary = {}
var stat_labels: Dictionary = {}
## Панель настроек и её родитель: панель управления показывается поверх, не
## растягивая и без того высокую колонку паузы.
var main_panel: Control = null
var center_ref: CenterContainer = null
var controls_overlay: Control = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	Music.set_ducked(true)
	root = Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = Ui.theme()

	var dim = ColorRect.new()
	dim.color = Color(0.02, 0.015, 0.01, 0.62)
	root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel = Ui.panel(22)
	panel.custom_minimum_size = Vector2(680, 0)
	center.add_child(panel)
	main_panel = panel
	center_ref = center
	var v = Ui.vbox(10)
	panel.add_child(v)

	var head = Ui.vbox(2)
	var kick = Ui.kicker(Loc.t("pause.kicker"))
	kick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(kick)
	var title = Ui.big_title(Loc.t("pause.title"), 38)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(title)
	var desc = Ui.wrapped(Loc.t("pause.desc"), 12, Ui.MUTED)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(desc)
	v.add_child(head)
	v.add_child(_gold_rule())
	v.add_child(_build_stats())
	v.add_child(_build_settings())
	v.add_child(_build_contract())
	v.add_child(_gold_rule(0.7))
	v.add_child(_build_footer())
	v.add_child(_build_buttons())
	SFXManager.hook_buttons(self, -12.0)
	_refresh_stats()


## Four stat tiles: the number is the hero of each cell, the caption sits above
## it behind a hairline strip in the run accent.
func _build_stats() -> Control:
	var row = Ui.hbox(8)
	var specs = [
		["wave", Loc.t("pause.wave")],
		["time", Loc.t("pause.time")],
		["denarii", Loc.t("pause.denarii")],
		["series", Loc.t("pause.series")],
	]
	for spec in specs:
		var arr: Array = spec
		var tile = Ui.card(9, Color(0.32, 0.25, 0.14, 0.75))
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var style = Ui.sb(Color(0.075, 0.062, 0.045, 0.92), Color(0.30, 0.24, 0.15, 0.9), 1, 6)
		style.content_margin_left = 10
		style.content_margin_right = 10
		style.content_margin_top = 7
		style.content_margin_bottom = 7
		tile.add_theme_stylebox_override("panel", style)
		var cell = Ui.vbox(1)
		tile.add_child(cell)
		var cap = Ui.vbox(0)
		cap.add_child(Ui.label(str(arr[1]).to_upper(), 9, Ui.MUTED))
		var strip = ColorRect.new()
		strip.color = Color(0.86, 0.64, 0.22, 0.55)
		strip.custom_minimum_size = Vector2(18, 2)
		cap.add_child(strip)
		cell.add_child(cap)
		var val = Ui.label("—", 22, Ui.GOLD)
		cell.add_child(val)
		stat_labels[str(arr[0])] = val
		row.add_child(tile)
	return row


## A hairline with a diamond in the middle: the same divider the lobby uses.
func _gold_rule(strength: float = 1.0) -> Control:
	var c = Control.new()
	c.custom_minimum_size = Vector2(0, 10)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line = ColorRect.new()
	line.color = Color(0.72, 0.52, 0.20, 0.42 * strength)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.anchor_left = 0.0
	line.anchor_right = 1.0
	line.anchor_top = 0.5
	line.anchor_bottom = 0.5
	line.offset_bottom = 1.0
	c.add_child(line)
	var dia = ColorRect.new()
	dia.color = Color(0.92, 0.72, 0.32, 0.75 * strength)
	dia.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dia.anchor_left = 0.5
	dia.anchor_right = 0.5
	dia.anchor_top = 0.5
	dia.anchor_bottom = 0.5
	dia.offset_left = -3.0
	dia.offset_right = 3.0
	dia.offset_top = -3.0
	dia.offset_bottom = 3.0
	dia.pivot_offset = Vector2(3, 3)
	dia.rotation_degrees = 45.0
	c.add_child(dia)
	return c


func _build_settings() -> Control:
	var box = Ui.panel(12)
	var v = Ui.vbox(7)
	box.add_child(v)
	var head = Ui.hbox(8)
	head.add_child(Ui.kicker(Loc.t("pause.settings")))
	head.add_child(Ui.stretch(true, false))
	var keys_btn = Ui.button(Loc.t("pause.controls.open"), 11)
	keys_btn.custom_minimum_size = Vector2(110, 28)
	keys_btn.tooltip_text = Loc.t("pause.controls.hint")
	keys_btn.pressed.connect(_open_controls)
	head.add_child(keys_btn)
	var fs = Ui.button(Loc.t("pause.fullscreen"), 11)
	fs.custom_minimum_size = Vector2(150, 28)
	fs.pressed.connect(_toggle_fullscreen)
	head.add_child(fs)
	v.add_child(head)

	var music_row = Ui.hbox(10)
	music_row.add_child(Ui.label(Loc.t("pause.music_volume"), 12, Ui.MUTED))
	var music_slider = HSlider.new()
	music_slider.min_value = 0.0
	music_slider.max_value = 100.0
	music_slider.step = 1.0
	music_slider.value = float(Music.music_volume())
	music_slider.custom_minimum_size = Vector2(0, 18)
	music_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	music_row.add_child(music_slider)
	var music_val = Ui.label("%d%%" % int(music_slider.value), 12, Ui.GOLD)
	music_row.add_child(music_val)
	music_slider.value_changed.connect(func(v2: float):
		music_val.text = "%d%%" % int(v2)
		Music.set_music_volume(v2, false))
	v.add_child(music_row)

	var vol_row = Ui.hbox(10)
	vol_row.add_child(Ui.label(Loc.t("pause.sfx_volume"), 12, Ui.MUTED))
	volume_slider = HSlider.new()
	volume_slider.min_value = 0.0
	volume_slider.max_value = 100.0
	volume_slider.step = 1.0
	volume_slider.value = float(Music.sfx_volume())
	volume_slider.custom_minimum_size = Vector2(0, 18)
	volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	volume_slider.value_changed.connect(_on_volume)
	vol_row.add_child(volume_slider)
	var vol_val = Ui.label("%d%%" % int(volume_slider.value), 12, Ui.GOLD)
	vol_row.add_child(vol_val)
	volume_slider.value_changed.connect(func(v): vol_val.text = "%d%%" % int(v))
	v.add_child(vol_row)

	var grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	v.add_child(grid)
	var toggles = [
		["shake", Loc.t("pause.shake")],
		["damage_numbers", Loc.t("pause.damage_numbers")],
		["shadows", Loc.t("pause.shadows")],
		["post_fx", Loc.t("pause.postfx")],
		["ink_style_enabled", Loc.t("pause.ink")],
		["blood", Loc.t("pause.blood")],
	]
	for spec in toggles:
		var arr: Array = spec
		var key = str(arr[0])
		var b = Ui.button("", 11)
		b.custom_minimum_size = Vector2(0, 30)
		b.pressed.connect(_on_toggle.bind(key))
		grid.add_child(b)
		toggle_buttons[key] = b
	_refresh_toggles()
	# под сеткой — одна строка о том, что делает чернильный контур: тумблер
	# эксперимента не должен требовать догадок
	v.add_child(Ui.wrapped(Loc.t("pause.ink.tip"), 9, Ui.MUTED))

	var lang_row = Ui.hbox(8)
	lang_row.add_child(Ui.label(Loc.t("pause.language"), 12, Ui.MUTED))
	lang_row.add_child(Ui.stretch(true, false))
	var en = Ui.button("EN", 11)
	en.custom_minimum_size = Vector2(52, 28)
	en.pressed.connect(_set_lang.bind("en"))
	lang_row.add_child(en)
	var ru = Ui.button("РУ", 11)
	ru.custom_minimum_size = Vector2(52, 28)
	ru.pressed.connect(_set_lang.bind("ru"))
	lang_row.add_child(ru)
	v.add_child(lang_row)
	return box


func _build_contract() -> Control:
	var box = Ui.card(10)
	var v = Ui.vbox(3)
	box.add_child(v)
	v.add_child(Ui.kicker(Loc.t("hud.contract")))
	var c: Dictionary = {}
	if arena != null and arena.run != null:
		c = arena.run.contract
	if c.is_empty():
		v.add_child(Ui.label("—", 12, Ui.MUTED))
	else:
		var progress: int = arena.run.contract_progress()
		var goal = int(c.get("goal", 1))
		var head = Ui.hbox(8)
		head.add_child(Ui.label(Loc.l(c["name"]), 13, Ui.TEXT))
		head.add_child(Ui.stretch(true, false))
		head.add_child(Ui.badge("%d/%d" % [mini(progress, goal), goal],
			Color(0.16, 0.12, 0.07, 0.95), Ui.GOLD, 10))
		v.add_child(head)
		var desc = Ui.wrapped(Loc.l(c["desc"]), 11, Ui.MUTED)
		v.add_child(desc)
		var m = Ui.bar(Ui.GOLD, 5)
		m.max_value = float(maxi(goal, 1))
		m.value = float(mini(progress, goal))
		v.add_child(m)
	return box


## Round 53 — подсказка внизу паузы собирается из ТЕКУЩИХ привязок, поэтому
## после переназначения она не врёт. Названия действий берутся без клавиши:
## сама клавиша стоит слева от тире.
func _controls_hint() -> String:
	var parts: Array = []
	for action in ["attack", "block", "special", "dash", "shove"]:
		parts.append("%s — %s" % [Controls.label(str(action)),
			Controls.title_of(str(action)).to_upper()])
	return " · ".join(parts)


## Панель управления поверх паузы: та же колонка, другой экран.
func _open_controls() -> void:
	if controls_overlay != null and is_instance_valid(controls_overlay):
		return
	if main_panel != null:
		main_panel.visible = false
	var box = Ui.panel(18)
	box.custom_minimum_size = Vector2(680, 0)
	var v = Ui.vbox(10)
	box.add_child(v)
	var head = Ui.hbox(8)
	head.add_child(Ui.kicker(Loc.t("pause.controls")))
	head.add_child(Ui.stretch(true, false))
	var back = Ui.button(Loc.t("pause.controls.back"), 11)
	back.custom_minimum_size = Vector2(110, 28)
	back.pressed.connect(_close_controls)
	head.add_child(back)
	v.add_child(head)
	var panel = ControlsPanelScene.new()
	panel.name = "ControlsPanel"
	v.add_child(panel)
	center_ref.add_child(box)
	controls_overlay = box
	SFXManager.hook_buttons(box, -12.0)


func _close_controls() -> void:
	if controls_overlay != null and is_instance_valid(controls_overlay):
		controls_overlay.queue_free()
	controls_overlay = null
	if main_panel != null:
		main_panel.visible = true


func _build_footer() -> Control:
	var row = Ui.hbox(8)
	row.custom_minimum_size = Vector2(0, 16)
	row.add_child(Ui.label(_controls_hint(), 11, Ui.MUTED))
	row.add_child(Ui.stretch(true, false))
	var rec = ""
	if Save.runs > 0:
		rec = Loc.tf("pause.record", [Save.best_kills, _formatted_time(), Save.best_wave])
	row.add_child(Ui.label(rec, 11, Ui.GOLD_DIM))
	return row


func _build_buttons() -> Control:
	var row = Ui.hbox(8)
	var resume_btn = Ui.primary_button(Loc.t("pause.continue"), 18)
	resume_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resume_btn.custom_minimum_size = Vector2(0, 50)
	resume_btn.pressed.connect(_on_resume)
	row.add_child(resume_btn)
	var menu_btn = Ui.button(Loc.t("pause.to_menu"), 13)
	menu_btn.custom_minimum_size = Vector2(150, 50)
	menu_btn.pressed.connect(_on_menu)
	row.add_child(menu_btn)
	return row


func _formatted_time() -> String:
	if arena == null:
		return "0:00"
	return Ui.clock(float(arena.elapsed))


func _refresh_stats() -> void:
	if arena == null or arena.run == null:
		return
	var run = arena.run
	if stat_labels.has("wave"):
		stat_labels["wave"].text = Waves.roman(int(run.wave))
		stat_labels["time"].text = Ui.clock(float(arena.elapsed))
		stat_labels["denarii"].text = str(int(run.denarii))
		stat_labels["series"].text = str(int(run.best_series))


func _refresh_toggles() -> void:
	for key in toggle_buttons.keys():
		var b: Button = toggle_buttons[key]
		var on = bool(Save.get_setting(str(key), _default_of(str(key))))
		b.text = "%s  %s" % [_label_for(str(key)), Loc.t("menu.on") if on else Loc.t("menu.off")]
		Ui.style_toggle(b, on)


func _label_for(key: String) -> String:
	match key:
		"shake":
			return Loc.t("pause.shake")
		"damage_numbers":
			return Loc.t("pause.damage_numbers")
		"shadows":
			return Loc.t("pause.shadows")
		"post_fx":
			return Loc.t("pause.postfx")
		"ink_style_enabled":
			return Loc.t("pause.ink")
		"blood":
			return Loc.t("pause.blood")
	return key


func _on_volume(value: float) -> void:
	Music.set_sfx_volume(value, false)
	SFXManager.apply_volume()


## Умолчание спрашивается по имени: «ТРЯСКА» и «ЧЕРНИЛЬНЫЙ КОНТУР» — флаги-
## эксперименты и стартуют ВЫКЛ, всё остальное — ВКЛ.
func _default_of(key: String) -> bool:
	return key != "shake" and key != "ink_style_enabled"


func _on_toggle(key: String) -> void:
	var current = bool(Save.get_setting(key, _default_of(key)))
	Save.set_setting(key, not current)
	_refresh_toggles()
	if arena != null:
		# тумблер живой: арена перечитывает настройки в тот же кадр, пауза не
		# пересобирается и бой не перезапускается
		arena.apply_settings()
	SFXManager.play_ui("ui_economy", -8.0)


func _set_lang(code: String) -> void:
	Loc.set_lang(code)
	SFXManager.play_ui("ui_economy", -8.0)
	_rebuild()


func _exit_tree() -> void:
	Music.set_ducked(false)


func _rebuild() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_ready()


func _toggle_fullscreen() -> void:
	var full = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _on_resume() -> void:
	SFXManager.play_ui("ui_economy", -8.0)
	Music.set_ducked(false)
	if arena != null:
		arena.resume()


func _on_menu() -> void:
	SFXManager.play_ui("ui_economy", -8.0)
	Music.set_ducked(false)
	get_tree().paused = false
	if arena != null:
		arena.quit_to_lobby()
