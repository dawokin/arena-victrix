extends CanvasLayer
## In-arena HUD: wave state, health, glory, denarii, fury, crowd, contract,
## ability bar, banner and the damage vignette.

const Ui = preload("res://scripts/ui/Ui.gd")
const Art = preload("res://scripts/ui/UiArt.gd")
const Arsenal = preload("res://scripts/data/Arsenal.gd")
const Waves = preload("res://scripts/data/Waves.gd")

var arena = null
var root: Control

var wave_label: Label
var status_label: Label
var hp_label: Label
var hp_bar: ProgressBar
var xp_label: Label
var xp_bar: ProgressBar
var money_label: Label
var allies_label: Label
var fury_label: Label
var fury_bar: ProgressBar
var crowd_label: Label
var crowd_bar: ProgressBar
var stats_box: VBoxContainer
var laurels_label: Label
var arsenal_label: Label
var abilities_label: Label
var contract_box: VBoxContainer
var contract_title: Label
var contract_desc: Label
var contract_progress: Label
var slot_labels: Array = []
var banner_label: Label
var hint_label: Label
var flash: ColorRect
var end_label: Label
var banner_t: float = 0.0
var contract_ref: Dictionary = {}


func _ready() -> void:
	layer = 5
	root = Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = Ui.theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_vignette()
	_build_layout()
	_build_banner()
	_setup_contract()


func _build_vignette() -> void:
	flash = ColorRect.new()
	flash.color = Color(0.55, 0.05, 0.03, 0.0)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(flash)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_layout() -> void:
	var margin = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	# the bar floats 10 px off the bottom edge so the sand under the fighters
	# stays in view
	margin.add_theme_constant_override("margin_bottom", 10)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(margin)
	var col = VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(col)

	var top = HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	col.add_child(top)
	top.add_child(_build_left_panel())
	top.add_child(Ui.stretch(true, false))
	top.add_child(_build_right_panel())

	col.add_child(Ui.stretch(false, true))
	col.add_child(_build_bottom_bar())


func _build_left_panel() -> PanelContainer:
	var p = Ui.panel(14)
	p.custom_minimum_size = Vector2(370, 0)
	var v = Ui.vbox(6)
	p.add_child(v)

	var accent = Ui.accent_strip(Ui.GOLD)
	accent.custom_minimum_size = Vector2(0, 3)
	v.add_child(accent)
	wave_label = Ui.label("ВОЛНА I", 22, Ui.GOLD)
	if Ui.font_bold() != null:
		wave_label.add_theme_font_override("font", Ui.font_bold())
	wave_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	wave_label.add_theme_constant_override("shadow_offset_y", 2)
	wave_label.add_theme_constant_override("shadow_outline_size", 4)
	v.add_child(wave_label)
	status_label = Ui.label("", 11, Ui.MUTED)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(status_label)
	v.add_child(Ui.hline())

	var hrow = Ui.hbox(6)
	hrow.add_child(Ui.kicker(Loc.t("hud.health")))
	hrow.add_child(Ui.stretch(true, false))
	hp_label = Ui.label("150 / 150", 12, Ui.TEXT)
	hrow.add_child(hp_label)
	v.add_child(hrow)
	hp_bar = Ui.bar(Ui.RED, 9)
	hp_bar.max_value = 100.0
	v.add_child(hp_bar)

	var xrow = Ui.hbox(6)
	xrow.add_child(Ui.kicker(Loc.t("hud.glory")))
	xrow.add_child(Ui.stretch(true, false))
	xp_label = Ui.label("0 / 60", 12, Ui.GOLD_DIM)
	xrow.add_child(xp_label)
	v.add_child(xrow)
	xp_bar = Ui.bar(Ui.GOLD, 6)
	v.add_child(xp_bar)

	# purse: two coins chips, then the laurels preview on its own quiet line
	var money_row = Ui.hbox(6)
	var coin_chip = _purse_chip()
	var coin_row := coin_chip.get_child(0) as HBoxContainer
	money_label = Ui.label("0", 13, Color("fbbf24"))
	money_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin_row.add_child(money_label)
	money_row.add_child(coin_chip)

	var ally_chip = _purse_chip()
	var ally_row := ally_chip.get_child(0) as HBoxContainer
	allies_label = Ui.label("", 11, Ui.MUTED)
	allies_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ally_row.add_child(allies_label)
	money_row.add_child(ally_chip)
	money_row.add_child(Ui.stretch(true, false))
	v.add_child(money_row)

	var laurel_row = Ui.hbox(5)
	laurel_row.add_child(Ui.stretch(true, false))
	laurels_label = Ui.label("", 10, Ui.GOLD_DIM)
	laurels_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	laurel_row.add_child(laurels_label)
	v.add_child(laurel_row)

	v.add_child(Ui.hline())
	fury_label = Ui.label("ЯРОСТЬ [F]  0 / 100", 11, Ui.MUTED)
	v.add_child(fury_label)
	fury_bar = Ui.bar(Color("e0553f"), 7)
	v.add_child(fury_bar)

	var crowd_row = Ui.hbox(6)
	crowd_label = Ui.label("Толпа 20%", 11, Ui.MUTED)
	crowd_row.add_child(crowd_label)
	crowd_row.add_child(Ui.stretch(true, false))
	v.add_child(crowd_row)
	crowd_bar = Ui.bar(Color("b98cff"), 5)
	v.add_child(crowd_bar)

	v.add_child(Ui.hline())
	stats_box = Ui.vbox(3)
	v.add_child(stats_box)

	v.add_child(Ui.hline())
	arsenal_label = Ui.label("", 11, Ui.GOLD_DIM)
	arsenal_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(arsenal_label)
	abilities_label = Ui.label("", 11, Ui.MUTED)
	abilities_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(abilities_label)
	return p


func _purse_chip() -> PanelContainer:
	var chip = PanelContainer.new()
	var s = Ui.sb(Color(0.09, 0.075, 0.055, 0.85), Color(0.42, 0.32, 0.16, 0.65), 1, 4)
	s.content_margin_left = 7
	s.content_margin_right = 7
	s.content_margin_top = 2
	s.content_margin_bottom = 2
	chip.add_theme_stylebox_override("panel", s)
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	chip.add_child(row)
	return chip


func _build_right_panel() -> PanelContainer:
	var p = Ui.panel(14)
	p.custom_minimum_size = Vector2(320, 0)
	var v = Ui.vbox(7)
	p.add_child(v)

	var head = Ui.hbox(8)
	head.add_child(Ui.kicker(Loc.t("hud.controls")))
	head.add_child(Ui.stretch(true, false))
	var pause_btn = Ui.button("II", 12)
	pause_btn.custom_minimum_size = Vector2(34, 28)
	pause_btn.pressed.connect(_on_pause)
	head.add_child(pause_btn)
	var menu_btn = Ui.button(Loc.t("hud.menu"), 11)
	menu_btn.custom_minimum_size = Vector2(64, 28)
	menu_btn.pressed.connect(_on_menu)
	head.add_child(menu_btn)
	v.add_child(head)

	var lines = [
		"ЛКМ — атака · ПКМ — щит (тап 0.4 с) · Q — вихрь",
		"ПКМ + Shift — таран щитом",
		"Shift — рывок · G — толчок",
		"Q — спецудар · F — берсерк",
		"E / F у слабого — казнь · Esc — пауза",
	]
	if Loc.lang == "en":
		lines = [
			"LMB attack · RMB block",
			"RMB + Shift — shield charge",
			"Shift dash · G shove",
			"Q special · F berserk",
			"E / F on a broken foe — execute · Esc pause",
		]
	for line in lines:
		v.add_child(Ui.label(str(line), 11, Ui.MUTED))

	v.add_child(Ui.hline())
	contract_box = Ui.vbox(3)
	v.add_child(contract_box)
	contract_title = Ui.label("", 12, Ui.GOLD)
	contract_box.add_child(contract_title)
	contract_progress = Ui.label("", 11, Ui.TEXT)
	contract_box.add_child(contract_progress)
	contract_desc = Ui.label("", 11, Ui.MUTED)
	contract_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	contract_box.add_child(contract_desc)
	return p


## One ability square. Everything is layered on the same 64 x 64 rect — the
## icon fills it, the cooldown shades it, the hot key sits in the corner — so no
## text container can ever squeeze the artwork into a strip.
const SLOT_SIDE := 64
const SLOT_INSET := 4


func _build_bottom_bar() -> Control:
	var center = HBoxContainer.new()
	center.add_theme_constant_override("separation", 14)
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel = Ui.panel(6)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# translucent: the sand and the shadow of a charging brute read through it
	var bar_style = Ui.sb(Color(0.055, 0.045, 0.032, 0.72), Color(0.44, 0.34, 0.17, 0.7), 1, 8)
	bar_style.content_margin_left = 8
	bar_style.content_margin_right = 8
	bar_style.content_margin_top = 6
	bar_style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", bar_style)
	center.add_child(panel)
	var row = Ui.hbox(6)
	panel.add_child(row)
	slot_labels.clear()
	var specs = [
		["LMB", Loc.t("hud.attack"), Ui.GOLD, "attack"],
		["RMB", Loc.t("hud.parry"), Ui.BLUE, "block"],
		["SHIFT", "РЫВОК" if Loc.lang == "ru" else "DASH", Ui.MUTED, "dash"],
		["Q", Loc.t("hud.special"), Color("ffb066"), "special"],
		["E", "-", Ui.PURPLE, ""],
		["R", "-", Ui.PURPLE, ""],
		["F", Loc.t("hud.berserk"), Ui.RED, "berserk"],
		["G", Loc.t("hud.shove"), Color("c9986a"), "shove"],
	]
	for spec in specs:
		row.add_child(_ability_square(spec))
	return center


## A single layered square: panel, icon, cooldown shade, hot key.
func _ability_square(spec: Array) -> Control:
	var accent_c: Color = spec[2]
	var key_text := str(spec[0])
	var title := str(spec[1])
	var slot = Control.new()
	slot.custom_minimum_size = Vector2(SLOT_SIDE, SLOT_SIDE)
	slot.size_flags_vertical = Control.SIZE_SHRINK_END
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	slot.tooltip_text = "%s — %s" % [key_text, title]

	var bg = Panel.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg_style = Ui.sb(Color(0.055, 0.045, 0.032, 0.72),
		Color(accent_c.r * 0.6, accent_c.g * 0.6, accent_c.b * 0.6, 0.8), 1, 6)
	bg.add_theme_stylebox_override("panel", bg_style)
	slot.add_child(bg)

	# the artwork owns the whole square, inset by four pixels: never squeezed
	var glyph: TextureRect = Art.icon_picture(str(spec[3]), SLOT_SIDE - SLOT_INSET * 2)
	glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glyph.offset_left = SLOT_INSET
	glyph.offset_top = SLOT_INSET
	glyph.offset_right = -SLOT_INSET
	glyph.offset_bottom = -SLOT_INSET
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.size_flags_horizontal = Control.SIZE_FILL
	glyph.size_flags_vertical = Control.SIZE_FILL
	slot.add_child(glyph)

	# cooldown: a shade that drains from the top as the ability comes back
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.015, 0.01, 0.55)
	shade.anchor_left = 0.0
	shade.anchor_right = 1.0
	shade.anchor_top = 1.0
	shade.anchor_bottom = 1.0
	shade.offset_left = 1.0
	shade.offset_right = -1.0
	shade.offset_top = 0.0
	shade.offset_bottom = 0.0
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(shade)

	# the hot key: 10 px, dark outline, bottom-right corner, over the picture
	var key_l = Ui.label(key_text, 10, Color(1.0, 0.94, 0.82))
	key_l.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.02, 0.95))
	key_l.add_theme_constant_override("outline_size", 4)
	key_l.anchor_left = 1.0
	key_l.anchor_right = 1.0
	key_l.anchor_top = 1.0
	key_l.anchor_bottom = 1.0
	key_l.offset_left = -40.0
	key_l.offset_right = -4.0
	key_l.offset_top = -18.0
	key_l.offset_bottom = -1.0
	key_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	key_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(key_l)

	slot_labels.append({
		"key": key_text, "title": title, "cl": slot, "glyph": glyph,
		"shade": shade, "peak": 0.0, "ready": true,
	})
	return slot


func _build_banner() -> void:
	banner_label = Ui.big_title("", 34)
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.anchor_left = 0.5
	banner_label.anchor_right = 0.5
	banner_label.anchor_top = 0.13
	banner_label.anchor_bottom = 0.13
	banner_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	banner_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	banner_label.modulate = Color(1, 1, 1, 0)
	banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(banner_label)

	hint_label = Ui.wrapped("", 14, Color("f4d79a"))
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.anchor_left = 0.5
	hint_label.anchor_right = 0.5
	hint_label.anchor_top = 0.80
	hint_label.anchor_bottom = 0.80
	hint_label.custom_minimum_size = Vector2(620, 0)
	hint_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	hint_label.modulate = Color(1, 1, 1, 0)
	hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hint_label)

	end_label = Ui.big_title("", 54)
	end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_label.anchor_left = 0.5
	end_label.anchor_right = 0.5
	end_label.anchor_top = 0.42
	end_label.anchor_bottom = 0.42
	end_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	end_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	end_label.modulate = Color(1, 1, 1, 0)
	end_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(end_label)


func _setup_contract() -> void:
	contract_ref = {}


func banner(text: String) -> void:
	if banner_label == null:
		return
	banner_label.text = text
	banner_t = 2.4


func show_end(conquered: bool) -> void:
	if end_label == null:
		return
	end_label.text = Loc.t("over.victory") if conquered else Loc.t("over.title")
	end_label.modulate = Color(1, 1, 1, 1)


func _on_pause() -> void:
	if arena != null:
		arena.open_pause()


func _on_menu() -> void:
	if arena != null:
		arena.open_pause()


func _process(delta: float) -> void:
	if arena == null or arena.run == null:
		return
	var run = arena.run
	var player = arena.player
	if run == null:
		return

	wave_label.text = Loc.tf("wave.set", [Waves.roman(int(run.wave)), Waves.title(int(run.wave))])
	var director = arena.director
	if director != null:
		if str(director.state) == "prep":
			status_label.text = Loc.tf("hud.next_wave", [snappedf(director.time_to_next(), 0.1)])
		elif bool(run.training):
			status_label.text = Loc.tf("training.goal", [])
		else:
			status_label.text = Loc.tf("hud.wave_in_progress", [director.remaining()])
			status_label.text += "\n" + Loc.tf("hud.conquest", [mini(int(run.wave), int(run.loc["goal_wave"])), int(run.loc["goal_wave"])])

	if player != null and is_instance_valid(player):
		var frac: float = player.hp_fraction()
		hp_bar.value = frac * 100.0
		hp_label.text = "%d / %d" % [int(ceil(float(player.hp))), int(player.max_hp)]
		var fill_color = Ui.RED
		if frac > 0.6:
			fill_color = Color("7fd07f")
		elif frac > 0.3:
			fill_color = Color("e0a33f")
		var sb = Ui.sb(fill_color, fill_color, 0, 3)
		sb.content_margin_top = 0
		sb.content_margin_bottom = 0
		hp_bar.add_theme_stylebox_override("fill", sb)

	xp_bar.value = clampf(float(run.xp) / maxf(1.0, float(run.xp_to_next)), 0.0, 1.0) * 100.0
	xp_label.text = "%d / %d" % [int(run.xp), int(run.xp_to_next)]
	money_label.text = "%d %s" % [int(run.denarii), Loc.t("hud.denarii")]
	allies_label.text = "%s %d" % [Loc.t("hud.allies"), arena.ally_count()]
	laurels_label.text = "%s %d" % [Loc.t("hud.laurels_if_fall"), run.laurels_preview()]

	if player != null and is_instance_valid(player):
		fury_bar.value = clampf(float(player.fury), 0.0, 100.0)
		if player.berserk_t > 0.0:
			fury_label.text = "%s  %.1f" % [Loc.t("hud.berserk"), float(player.berserk_t)]
		else:
			fury_label.text = "%s  %d / 100" % [Loc.t("hud.fury"), int(player.fury)]

	crowd_bar.value = clampf(float(run.crowd), 0.0, 1.0) * 100.0
	crowd_label.text = "%s %d%%" % [Loc.t("hud.crowd"), int(round(float(run.crowd) * 100.0))]

	_update_stats(run)
	_update_arsenal(run, player)
	_update_contract(run)
	_update_slots(run, player, director)

	if flash != null and player != null and is_instance_valid(player):
		var a: float = clampf(float(player.hurt_flash_t), 0.0, 1.0) * 0.4
		flash.color = Color(0.55, 0.05, 0.03, a)

	if banner_t > 0.0:
		banner_t = maxf(0.0, banner_t - delta)
		var alpha = clampf(banner_t, 0.0, 1.0) * clampf((2.4 - banner_t) * 3.0, 0.0, 1.0)
		banner_label.modulate = Color(1, 1, 1, alpha)
	elif banner_label != null:
		banner_label.modulate = Color(1, 1, 1, 0)

	_update_hints(run)
	if end_label != null and end_label.modulate.a > 0.0:
		end_label.modulate = Color(1, 1, 1, minf(1.0, end_label.modulate.a + delta * 2.0))


func _update_stats(run) -> void:
	Ui.clear(stats_box)
	var rows = [
		[Loc.t("hud.kills"), str(int(run.kills))],
		[Loc.t("hud.glory_stat"), str(int(run.glory))],
		[Loc.t("hud.backstabs"), str(int(run.backstabs))],
		[Loc.t("hud.parries"), str(int(run.parries))],
		[Loc.t("hud.throws"), str(int(run.throws))],
		[Loc.t("hud.series"), "%d / %d" % [int(run.series), int(run.best_series)]],
	]
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	stats_box.add_child(grid)
	for row in rows:
		var arr: Array = row
		grid.add_child(Ui.label(str(arr[0]), 11, Ui.MUTED))
		var val = Ui.label(str(arr[1]), 11, Ui.TEXT)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(val)


func _update_arsenal(run, _player) -> void:
	var w: Dictionary = run.weapon()
	arsenal_label.text = Loc.tf("hud.arsenal", [Loc.l(w["name"])])
	var parts: Array = []
	for aid in run.abilities:
		parts.append(Arsenal.ability_name(str(aid)))
	if parts.is_empty():
		abilities_label.text = "—"
	else:
		abilities_label.text = "E · " + str(parts[0]) if parts.size() > 0 else ""
		if parts.size() > 1:
			abilities_label.text += "\nR · " + str(parts[1])


func _update_contract(run) -> void:
	Ui.clear(contract_box)
	var c: Dictionary = run.contract
	if c.is_empty():
		contract_box.add_child(Ui.label(Loc.t("contract.kicker"), 11, Ui.GOLD_DIM))
		contract_box.add_child(Ui.label("—", 11, Ui.MUTED))
		return
	var progress: int = run.contract_progress()
	var goal = int(c.get("goal", 1))
	var done: bool = run.contract_done()
	var head = Ui.hbox(6)
	head.add_child(Ui.kicker(Loc.t("hud.contract")))
	head.add_child(Ui.stretch(true, false))
	var state_text = "%d/%d" % [mini(progress, goal), goal]
	head.add_child(Ui.label(state_text, 11, Ui.GREEN if done else Ui.GOLD))
	contract_box.add_child(head)
	contract_box.add_child(Ui.label(Loc.l(c["name"]), 12, Ui.TEXT))
	var desc = Ui.label(Loc.l(c["desc"]), 10, Ui.MUTED)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	contract_box.add_child(desc)
	var reward = "+%d %s · +%d %s" % [int(c.get("denarii", 0)), Loc.t("hud.denarii"), int(c.get("laurels", 0)), Loc.t("menu.laurels_short")]
	contract_box.add_child(Ui.label(reward, 10, Color("fbbf24")))


## Drives the eight squares: the cooldown shade drains as the ability comes
## back, the glyph greys out while it is unavailable, and the tooltip carries
## the long description that used to be printed inside the card.
func _update_slots(run, player, _director) -> void:
	var i = 0
	while i < slot_labels.size():
		var s: Dictionary = slot_labels[i]
		var key = str(s["key"])
		var title = str(s["title"])
		var text = ""
		var ready := true
		var cd := 0.0
		if player != null and is_instance_valid(player):
			if key == "Q":
				cd = float(player.special_cd)
			elif key == "E":
				if run.abilities.size() > 0:
					title = Arsenal.ability_name(str(run.abilities[0]))
					cd = float(player.ability_cd[0])
				else:
					ready = false
			elif key == "R":
				if run.abilities.size() > 1:
					title = Arsenal.ability_name(str(run.abilities[1]))
					cd = float(player.ability_cd[1])
				else:
					ready = false
			elif key == "SHIFT":
				cd = float(player.dash_cd)
			elif key == "G":
				cd = float(player.shove_cd)
			elif key == "F":
				cd = 0.0
				text = "%d%%" % int(float(player.fury))
				ready = float(player.fury) >= 100.0
			elif key == "LMB":
				cd = float(player.attack_timer)
			elif key == "RMB":
				# round 32: the board is a timed tap now, so the square shows the
				# arm cocking again instead of a hold that never ended
				if player.shield != null:
					cd = float(player.shield.cooldown_t)
					if player.shield.raise_fraction() > 0.01:
						cd = 0.0
		if cd > 0.001:
			ready = false
		if not ready and text == "":
			text = "%.1f" % cd if cd > 0.001 else Loc.t("hud.locked")
		if text == "":
			text = Loc.t("hud.ready") if ready else ""
		var glyph: TextureRect = s["glyph"]
		var shade: ColorRect = s["shade"]
		# the shade keeps the shape of the longest cooldown this slot has shown,
		# so it drains smoothly instead of jumping when the timer restarts
		var peak: float = maxf(float(s["peak"]), cd)
		s["peak"] = peak
		var frac := 0.0
		if cd > 0.001 and peak > 0.001:
			frac = clampf(cd / peak, 0.0, 1.0)
		shade.offset_top = -SLOT_SIDE * frac
		shade.visible = frac > 0.02
		glyph.modulate = Color(1, 1, 1, 1) if ready else Color(0.58, 0.54, 0.48, 0.92)
		var panel: Control = s["cl"]
		var tip := "%s — %s" % [key, title]
		if not ready and cd > 0.001:
			tip += "  ·  %.1f" % cd
		panel.tooltip_text = tip
		s["title"] = title
		s["ready"] = ready
		s["cd_text"] = text
		i += 1


func _update_hints(run) -> void:
	if not bool(run.training):
		hint_label.modulate = Color(1, 1, 1, 0)
		return
	var kills = int(run.kills)
	var text = ""
	if kills < 3:
		text = Loc.t("hint.training.attack")
	elif kills < 5:
		text = Loc.t("hint.training.block")
	elif kills < 7:
		text = Loc.t("hint.training.bash")
	elif kills < 9:
		text = Loc.t("hint.training.dash")
	else:
		text = Loc.t("hint.training.berserk")
	hint_label.text = text + "\n" + Loc.tf("training.goal", [])
	hint_label.modulate = Color(1, 1, 1, 0.9)
