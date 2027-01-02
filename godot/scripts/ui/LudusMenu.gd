extends Control
## Main lobby — built like a poster, not a form.
##
## The arena cards lead with the whole artwork (the sheet cell ratio is kept, so
## nothing is ever cropped or letterboxed) and the caption is set *over* the
## picture on a gradient scrim: numeral medal, name, region, record progress.
## Around them: mode cards with icon medallions, a stat rail (chronicle, barracks
## bonuses, settings) and one large call to action.

const Difficulty = preload("res://scripts/data/Difficulty.gd")
const Ui = preload("res://scripts/ui/Ui.gd")
const ControlsPanelScene = preload("res://scripts/ui/ControlsPanel.gd")
const Art = preload("res://scripts/ui/UiArt.gd")
const Locations = preload("res://scripts/data/Locations.gd")
const Upgrades = preload("res://scripts/data/Upgrades.gd")
const Waves = preload("res://scripts/data/Waves.gd")
const Credits = preload("res://scripts/data/Credits.gd")

## The sheet cell of one arena artwork: 303 x 138 px in menu_ui.png.
const PREVIEW_RATIO := 303.0 / 138.0
const CARD_PAD := 7
const RAIL_WIDTH := 352

var selected_loc: String = "colosseum"
var mode: String = "solo"
## Round 38 — панель кооператива. Живёт поверх лобби, поэтому её узлы держим
## ссылками: статус, адрес и кнопка «НАЧАТЬ БОЙ» обновляются сигналами сети.
var coop_root: Control = null
## Окно «АВТОРЫ» (раунд 44): список сторонних паков из `Credits.LIST`.
var credits_root: Control = null
## Round 53 — панель переназначения клавиш из лобби.
var controls_root: Control = null
var credits_button: Button = null
var credits_blob: String = ""
var coop_status: Label = null
var coop_host_box: Control = null
var coop_addr: Label = null
var coop_players: Label = null
var coop_start_btn: Button = null
var coop_join_btn: Button = null
var coop_ip: LineEdit = null
var toggle_buttons: Dictionary = {}
## Подпись каждого тумблера хранится рядом с кнопкой: тумблеров стало четыре,
## и тернарная цепочка «post_fx / shadows / иначе blood» больше не годится.
var toggle_labels: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Ui.theme()
	if Save.get_setting("lang", "ru") != Loc.lang:
		Save.set_setting("lang", Loc.lang, false)
	Music.set_ducked(false)
	Music.apply_volumes()
	Music.play_state(Music.state_name(Music.State.MENU))
	# сеть живёт в автозагрузке: панель только слушает её сигналы
	NetworkManager.player_list_changed.connect(_on_net_players)
	NetworkManager.connection_succeeded.connect(_on_net_connected)
	NetworkManager.connection_failed.connect(_on_net_failed)
	NetworkManager.server_disconnected.connect(_on_net_disconnected)
	NetworkManager.host_started.connect(_on_net_hosted)
	_build()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch:
		Music.unlock_audio()
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		# Round 53: Esc закрывает и ширму управления, иначе из неё не выйти
		if controls_root != null and is_instance_valid(controls_root):
			_close_controls()
			get_viewport().set_input_as_handled()
			return
		if credits_root != null and is_instance_valid(credits_root):
			_close_credits()
			get_viewport().set_input_as_handled()


func _build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	toggle_buttons.clear()
	toggle_labels.clear()
	credits_root = null
	credits_button = null
	controls_root = null
	_build_background()
	_build_frame()

	var margin = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)
	# the lobby is taller than 900 px on small screens: scroll instead of clipping
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var shell = VBoxContainer.new()
	shell.add_theme_constant_override("separation", 8)
	shell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(shell)
	shell.add_child(scroll)
	var col = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 10)
	scroll.add_child(col)
	col.add_child(_build_header())
	col.add_child(_build_modes())
	var middle = HBoxContainer.new()
	middle.add_theme_constant_override("separation", 14)
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var view_h := get_viewport_rect().size.y
	middle.custom_minimum_size = Vector2(0, maxf(320.0, view_h - 432.0))
	col.add_child(middle)
	middle.add_child(_build_campaign())
	var rail = VBoxContainer.new()
	rail.add_theme_constant_override("separation", 10)
	rail.custom_minimum_size = Vector2(RAIL_WIDTH, 0)
	rail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_child(rail)
	rail.add_child(_build_chronicle())
	rail.add_child(_build_bonuses())
	rail.add_child(_build_settings())
	# the call to action is nailed to the bottom edge: the lobby scrolls above it
	shell.add_child(_build_footer())
	# all lobby buttons click the same ui_economy cue (duplicates are debounced)
	SFXManager.hook_buttons(self, -12.0)


# ------------------------------------------------------------------ backdrop

func _build_background() -> void:
	var grad = Gradient.new()
	grad.set_color(0, Color("2a2016"))
	grad.set_color(1, Color("060504"))
	var tex = GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 512
	tex.height = 512
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.24)
	tex.fill_to = Vector2(1.05, 1.0)
	var bg = TextureRect.new()
	bg.texture = tex
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# a warm pool of torchlight behind the title
	var glow_grad = Gradient.new()
	glow_grad.set_color(0, Color(0.92, 0.60, 0.20, 0.20))
	glow_grad.set_color(1, Color(0.92, 0.60, 0.20, 0.0))
	var glow_tex = GradientTexture2D.new()
	glow_tex.gradient = glow_grad
	glow_tex.width = 512
	glow_tex.height = 256
	glow_tex.fill = GradientTexture2D.FILL_RADIAL
	glow_tex.fill_from = Vector2(0.5, 0.5)
	glow_tex.fill_to = Vector2(0.5, 1.0)
	var glow = TextureRect.new()
	glow.texture = glow_tex
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.anchor_left = 0.0
	glow.anchor_right = 0.55
	glow.anchor_top = 0.0
	glow.anchor_bottom = 0.22
	glow.offset_top = -60.0
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(glow)

	# floor shading: the poster gets darker towards the bottom edge
	var floor_grad = Gradient.new()
	floor_grad.set_color(0, Color(0.02, 0.016, 0.012, 0.0))
	floor_grad.set_color(1, Color(0.02, 0.016, 0.012, 0.85))
	var floor_tex = GradientTexture2D.new()
	floor_tex.gradient = floor_grad
	floor_tex.width = 8
	floor_tex.height = 128
	floor_tex.fill = GradientTexture2D.FILL_LINEAR
	floor_tex.fill_from = Vector2(0.0, 0.0)
	floor_tex.fill_to = Vector2(0.0, 1.0)
	var floor_rect = TextureRect.new()
	floor_rect.texture = floor_tex
	floor_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	floor_rect.stretch_mode = TextureRect.STRETCH_SCALE
	floor_rect.anchor_left = 0.0
	floor_rect.anchor_right = 1.0
	floor_rect.anchor_top = 0.72
	floor_rect.anchor_bottom = 1.0
	floor_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(floor_rect)


## A hairline double frame around the whole screen, like a printed plate.
func _build_frame() -> void:
	var outer = _rect_frame(Color(0.55, 0.40, 0.16, 0.45), 10.0)
	add_child(outer)
	var inner = _rect_frame(Color(0.55, 0.40, 0.16, 0.20), 14.0)
	add_child(inner)


func _rect_frame(color: Color, inset: float) -> Control:
	var c = Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.anchor_right = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = inset
	c.offset_top = inset
	c.offset_right = -inset
	c.offset_bottom = -inset
	for side in ["top", "bottom"]:
		var line = ColorRect.new()
		line.color = color
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.anchor_left = 0.0
		line.anchor_right = 1.0
		if side == "top":
			line.anchor_top = 0.0
			line.anchor_bottom = 0.0
			line.offset_bottom = 1.0
		else:
			line.anchor_top = 1.0
			line.anchor_bottom = 1.0
			line.offset_top = -1.0
		c.add_child(line)
	for side in ["left", "right"]:
		var line = ColorRect.new()
		line.color = color
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.anchor_top = 0.0
		line.anchor_bottom = 1.0
		if side == "left":
			line.anchor_left = 0.0
			line.anchor_right = 0.0
			line.offset_right = 1.0
		else:
			line.anchor_left = 1.0
			line.anchor_right = 1.0
			line.offset_left = -1.0
		c.add_child(line)
	return c


# -------------------------------------------------------------------- header

func _build_header() -> Control:
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)

	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var left = VBoxContainer.new()
	left.add_theme_constant_override("separation", 0)
	left.add_child(Ui.kicker(Loc.t("app.subtitle")))
	left.add_child(Ui.big_title(Loc.t("app.title"), 46))
	row.add_child(left)
	row.add_child(Ui.stretch(true, false))

	var tools = HBoxContainer.new()
	tools.add_theme_constant_override("separation", 8)
	tools.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var lang = HBoxContainer.new()
	lang.add_theme_constant_override("separation", 4)
	var en = Ui.button("EN", 11)
	en.custom_minimum_size = Vector2(44, 34)
	en.pressed.connect(_set_lang.bind("en"))
	if Loc.lang == "en":
		Ui.style_toggle(en, true)
	lang.add_child(en)
	var ru = Ui.button("РУ", 11)
	ru.custom_minimum_size = Vector2(44, 34)
	ru.pressed.connect(_set_lang.bind("ru"))
	if Loc.lang == "ru":
		Ui.style_toggle(ru, true)
	lang.add_child(ru)
	tools.add_child(lang)

	var purse = HBoxContainer.new()
	purse.add_theme_constant_override("separation", 7)
	purse.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var purse_caption = Ui.label(Loc.t("menu.laurels_short"), 9, Ui.GOLD_DIM)
	purse_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	purse.add_child(purse_caption)
	var purse_value = Ui.label(str(Save.laurels), 19, Ui.GOLD)
	if Ui.font_bold() != null:
		purse_value.add_theme_font_override("font", Ui.font_bold())
	purse.add_child(purse_value)
	var purse_bg = Ui.panel(10)
	var ps = purse_bg.get_theme_stylebox("panel") as StyleBoxFlat
	if ps != null:
		ps.border_color = Ui.LINE.darkened(0.15)
		ps.set_border_width_all(1)
	purse_bg.add_child(purse)
	purse_bg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tools.add_child(purse_bg)

	var barracks = Ui.button(Loc.t("menu.barracks"), 13, true)
	barracks.custom_minimum_size = Vector2(168, 44)
	barracks.pressed.connect(_open_barracks)
	tools.add_child(barracks)
	row.add_child(tools)
	box.add_child(row)

	box.add_child(_gold_rule(1.0))
	return box


## A hairline that thins out to the sides with a small diamond in the middle.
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
	dia.rotation = deg_to_rad(45.0)
	c.add_child(dia)
	return c


# --------------------------------------------------------------------- modes

func _build_modes() -> Control:
	# One row for all four modes: every card expands vertically, so the row is
	# exactly as tall as its tallest card and the four tops/bottoms line up
	# whatever the icon or the wrapped description does.
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(_mode_card("solo", Loc.t("mode.solo.title"), Loc.t("mode.solo.desc"), true, "", "laurels"))
	row.add_child(_mode_card("coop", Loc.t("mode.coop.title"), Loc.t("mode.coop.desc"), true, Loc.t("mode.new"), "allies"))
	row.add_child(_mode_card("duel", Loc.t("mode.duel.title"), Loc.t("mode.duel.desc"), false, Loc.t("mode.soon"), "attack"))
	row.add_child(_mode_card("training", Loc.t("mode.training.title"), Loc.t("mode.training.desc"), true, Loc.t("mode.new"), "block"))
	return row


func _mode_card(key: String, title: String, desc: String, enabled: bool, badge: String, icon_name: String) -> PanelContainer:
	var is_selected = (mode == key)
	var border = Ui.GOLD if is_selected else Ui.LINE
	var card = Ui.card(11, border)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 112)
	if enabled:
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.gui_input.connect(_on_mode_input.bind(key))
	else:
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	card.add_child(v)
	var strip = Ui.accent_strip(Ui.GOLD if is_selected else (Ui.LINE if enabled else Color("2a231a")))
	strip.custom_minimum_size = Vector2(0, 3)
	v.add_child(strip)

	var head = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var medallion = _medallion(icon_name, 56, Ui.GOLD if enabled else Color("6a5a44"))
	medallion.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(medallion)
	var titles = VBoxContainer.new()
	titles.add_theme_constant_override("separation", 1)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var t = Ui.label(title, 14, Ui.GOLD if enabled else Ui.MUTED)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# without an expand flag an autowrapping label collapses to one character
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_child(t)
	if badge != "":
		var b = Ui.badge(badge, Color("2f6f4f") if badge == Loc.t("mode.new") else Color("2a231a"), Color("c9f0d6") if badge == Loc.t("mode.new") else Ui.MUTED)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		titles.add_child(b)
	head.add_child(titles)
	v.add_child(head)
	var d = Ui.wrapped(desc, 11, Ui.MUTED)
	d.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(d)
	# the summary line lives in the tooltip: three stacked captions pushed the
	# description into the card border
	card.tooltip_text = "%s — %s" % [title, Loc.t("mode." + key + ".tag")]
	d.custom_minimum_size = Vector2(0, 30)
	return card


## A round icon plate: the ability art masked into the gold ring.
## Round 23: the plate CLIPS its child to the drawn circle, so a square icon can
## no longer poke its corners out of a round frame.
func _medallion(icon_name: String, side: int, accent: Color) -> Control:
	var holder = PanelContainer.new()
	var s = Ui.sb(Color(0.10, 0.075, 0.045, 1.0), accent, 2, side / 2)
	s.content_margin_left = 4
	s.content_margin_right = 4
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	s.shadow_color = Color(0, 0, 0, 0.55)
	s.shadow_size = 3
	holder.add_theme_stylebox_override("panel", s)
	holder.custom_minimum_size = Vector2(side, side)
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var pic = Art.picture(Art.icon(icon_name), Vector2(side - 8, side - 8), true)
	pic.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pic.stretch_mode = TextureRect.STRETCH_SCALE
	holder.add_child(pic)
	return holder


# ------------------------------------------------------------------ campaign

func _build_campaign() -> Control:
	var panel = Ui.panel(13)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)

	var head = HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.add_child(Ui.kicker(Loc.t("menu.arena.pick")))
	head.add_child(Ui.badge(Loc.t("menu.demo"), Color("2a1e0e"), Ui.GOLD))
	head.add_child(Ui.stretch(true, false))
	head.add_child(Ui.label(Loc.tf("menu.campaign_count", [Save.conquered_count(), Locations.LIST.size()]), 11, Ui.MUTED))
	v.add_child(head)
	v.add_child(Ui.wrapped(Loc.t("menu.arena.pick.sub"), 11, Ui.MUTED))

	# three cards across the whole column: the artwork finally gets its width
	var cards = HBoxContainer.new()
	cards.add_theme_constant_override("separation", 10)
	v.add_child(cards)
	for loc in Locations.LIST:
		if str(loc["id"]) == "training":
			continue
		cards.add_child(_arena_card(loc))

	v.add_child(Ui.stretch(false, true))
	v.add_child(_gold_rule(0.5))
	v.add_child(_build_detail())
	v.add_child(Ui.stretch(false, true))
	v.add_child(_build_mechanics())
	return panel


func _arena_card(loc: Dictionary) -> PanelContainer:
	var id = str(loc["id"])
	var unlocked = Locations.is_unlocked(id)
	var selected = id == selected_loc
	var accent = Locations.accent_of(loc)
	var card = Ui.card(CARD_PAD, Ui.GOLD if selected else (Ui.LINE if unlocked else Color("241d15")))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP if unlocked else Control.MOUSE_FILTER_IGNORE
	card.gui_input.connect(_on_arena_input.bind(id))
	if selected:
		var s = card.get_theme_stylebox("panel") as StyleBoxFlat
		if s != null:
			s.shadow_color = Color(0.92, 0.70, 0.24, 0.22)
			s.shadow_size = 9
	card.add_child(_arena_card_body(loc, unlocked, selected, accent))
	return card


func _arena_card_body(loc: Dictionary, unlocked: bool, selected: bool, accent: Color) -> VBoxContainer:
	var id := str(loc["id"])
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	v.add_child(_arena_plate(loc, unlocked, selected, accent))

	# meta strip under the picture: record progress, never a wall of text
	var goal = int(loc["goal_wave"])
	var best = Save.best_for(id)
	var meta = HBoxContainer.new()
	meta.add_theme_constant_override("separation", 7)
	var rec = Ui.label(Loc.tf("menu.record", [mini(best, goal), goal]), 10, Ui.MUTED)
	meta.add_child(rec)
	meta.add_child(Ui.stretch(true, false))
	var bar = Ui.bar(accent if unlocked else Ui.MUTED, 4)
	bar.custom_minimum_size = Vector2(78, 4)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.max_value = 100.0
	bar.value = clampf(float(best) / float(goal), 0.0, 1.0) * 100.0
	meta.add_child(bar)
	v.add_child(meta)
	return v


## The whole artwork, kept in ratio, with the caption set over its lower third.
func _arena_plate(loc: Dictionary, unlocked: bool, selected: bool, accent: Color) -> Control:
	var id := str(loc["id"])
	# The plate keeps the sheet ratio: its height follows its width, so the
	# artwork is never cropped and never floats on letterbox bars.
	var shot = TextureRect.new()
	shot.name = "ArenaPlate"
	shot.texture = Art.preview(id)
	shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shot.custom_minimum_size = Vector2(0, 150)
	shot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not unlocked:
		shot.modulate = Color(0.52, 0.49, 0.46, 0.92)
	shot.resized.connect(_fit_plate.bind(shot))

	var overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shot.add_child(overlay)

	# bottom scrim: the picture melts into the panel, the caption stays readable
	var scrim = TextureRect.new()
	scrim.texture = _fade_texture(Color(0.031, 0.025, 0.020, 0.0), Color(0.031, 0.025, 0.020, 0.96))
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.anchor_left = 0.0
	scrim.anchor_right = 1.0
	scrim.anchor_top = 0.28
	scrim.anchor_bottom = 1.0
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(scrim)

	# top scrim so the medals read against a bright sky
	var top_scrim = TextureRect.new()
	top_scrim.texture = _fade_texture(Color(0.031, 0.025, 0.020, 0.7), Color(0.031, 0.025, 0.020, 0.0))
	top_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	top_scrim.stretch_mode = TextureRect.STRETCH_SCALE
	top_scrim.anchor_left = 0.0
	top_scrim.anchor_right = 1.0
	top_scrim.anchor_top = 0.0
	top_scrim.anchor_bottom = 0.26
	top_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(top_scrim)

	var pad = MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 9)
	pad.add_theme_constant_override("margin_right", 9)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 9)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(pad)

	var stack = VBoxContainer.new()
	stack.add_theme_constant_override("separation", 2)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(stack)

	var head = HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_numeral(str(loc["order"]), accent))
	head.add_child(Ui.stretch(true, false))
	if selected:
		head.add_child(Ui.badge(Loc.t("menu.selected"), Color("3a2a12"), Ui.GOLD))
	elif Save.is_conquered(id):
		head.add_child(Ui.badge(Loc.t("menu.conquered"), Color("1f3a2a"), Ui.GREEN))
	elif not unlocked:
		head.add_child(Ui.badge(Loc.t("menu.locked"), Color("241d15"), Ui.MUTED))
	stack.add_child(head)
	stack.add_child(Ui.stretch(true, true))

	var name_l = _overlay_label(Loc.l(loc["name"]).to_upper(), 18, Ui.TEXT if unlocked else Color("cfc4b2"), true)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(name_l)
	var region = _overlay_label(Loc.l(loc["region"]).to_upper(), 9, accent if unlocked else Ui.MUTED, false)
	stack.add_child(region)
	if not unlocked:
		stack.add_child(_overlay_label(Loc.t("menu.locked.hint"), 9, Ui.MUTED, false))
	return shot


## Height = width / sheet ratio: the artwork fills the plate exactly.
func _fit_plate(plate: TextureRect) -> void:
	var w := plate.size.x
	if w <= 2.0:
		return
	var h := roundf(w / PREVIEW_RATIO)
	if absf(plate.custom_minimum_size.y - h) > 1.0:
		plate.custom_minimum_size = Vector2(0.0, h)


func _overlay_label(text: String, size: int, color: Color, bold: bool) -> Label:
	var l = Ui.label(text, size, color)
	if bold and Ui.font_bold() != null:
		l.add_theme_font_override("font", Ui.font_bold())
	# captions sit on a picture: a hard shadow keeps them legible on any frame
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Roman numeral in a small gold-edged medal.
func _numeral(order: String, accent: Color) -> Control:
	var holder = PanelContainer.new()
	var s = Ui.sb(Color(0.06, 0.05, 0.04, 0.86), accent.darkened(0.15), 1, 3)
	s.content_margin_left = 7
	s.content_margin_right = 7
	s.content_margin_top = 1
	s.content_margin_bottom = 1
	holder.add_theme_stylebox_override("panel", s)
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l = _overlay_label(Waves.roman(int(order) + 1), 12, accent, true)
	holder.add_child(l)
	return holder


## Vertical (or horizontal) transparent-to-solid ramp used as a scrim.
func _fade_texture(from_color: Color, to_color: Color) -> GradientTexture2D:
	var g = Gradient.new()
	g.set_color(0, from_color)
	g.set_color(1, to_color)
	var tex = GradientTexture2D.new()
	tex.gradient = g
	tex.width = 8
	tex.height = 128
	tex.fill = GradientTexture2D.FILL_LINEAR
	tex.fill_from = Vector2(0.0, 0.0)
	tex.fill_to = Vector2(0.0, 1.0)
	return tex


func _build_detail() -> Control:
	var loc = Locations.get_loc(selected_loc)
	var accent = Locations.accent_of(loc)
	var card = Ui.card(11)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var stripe = ColorRect.new()
	stripe.color = accent
	stripe.custom_minimum_size = Vector2(3, 0)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(stripe)

	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(v)

	var head = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(Ui.label(Loc.l(loc["name"]), 18, accent))
	var region = Ui.label(Loc.l(loc["region"]).to_upper(), 10, Ui.MUTED)
	region.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(region)
	head.add_child(Ui.stretch(true, false))
	var goal = int(loc["goal_wave"])
	head.add_child(Ui.badge(Loc.tf("menu.goal", [Waves.roman(goal)]), Color("2a1e0e"), Ui.GOLD))
	v.add_child(head)
	v.add_child(Ui.wrapped(Loc.l(loc["description"]), 11, Ui.MUTED))

	v.add_child(_gimmick_chip(Loc.l(loc["gimmick"]), accent))

	var side = VBoxContainer.new()
	side.add_theme_constant_override("separation", 5)
	side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	side.add_child(Ui.badge(Loc.tf("menu.laurels", [int(loc.get("conquest_laurels", goal * 4))]), Color("2a1e0e"), Ui.GOLD_DIM))
	var rank := clampi(1 + int(round((float(loc["difficulty"]) - 1.0) * 5.0)), 1, 3)
	var diff_row = HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 5)
	diff_row.add_child(_diff_pips(rank, accent))
	var diff_caption = Ui.label(Loc.t("menu.difficulty").to_upper(), 9, Ui.MUTED)
	diff_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	diff_row.add_child(diff_caption)
	side.add_child(diff_row)
	row.add_child(side)
	return card


## Difficulty as three diamonds: filled up to the arena's rank.
func _diff_pips(rank: int, accent: Color) -> Control:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	for i in 3:
		var pip = ColorRect.new()
		pip.color = accent if i < rank else Color(0.28, 0.24, 0.19, 0.9)
		pip.custom_minimum_size = Vector2(7, 7)
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var holder = Control.new()
		holder.custom_minimum_size = Vector2(9, 9)
		holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pip.anchor_left = 0.0
		pip.anchor_top = 0.0
		pip.offset_right = 7
		pip.offset_bottom = 7
		pip.pivot_offset = Vector2(3.5, 3.5)
		pip.rotation = deg_to_rad(45.0)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(pip)
		row.add_child(holder)
	return row


## The arena signature rule, set in a tinted chip with a gold edge.
func _gimmick_chip(text: String, accent: Color) -> Control:
	var chip = PanelContainer.new()
	var s = Ui.sb(Color(accent.r, accent.g, accent.b, 0.10), Color(accent.r, accent.g, accent.b, 0.55), 1, 4)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 3
	s.content_margin_bottom = 3
	chip.add_theme_stylebox_override("panel", s)
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var l = Ui.wrapped(text, 11, Color("c9b48a"))
	chip.add_child(l)
	return chip


func _build_mechanics() -> Control:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var items = [
		[Loc.t("mech.block.title"), Loc.t("mech.block.desc"), Ui.GREEN, "block"],
		[Loc.t("mech.backstab.title"), Loc.tf("mech.backstab.desc", ["18"]), Color("f472b6"), "backstab"],
		[Loc.t("mech.berserk.title"), Loc.t("mech.berserk.desc"), Ui.RED, "berserk"],
		[Loc.t("mech.push.title"), Loc.t("mech.push.desc"), Color("c9986a"), "shove"],
	]
	for item in items:
		var arr: Array = item
		var accent_c: Color = arr[2]
		var card = Ui.card(9)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v = VBoxContainer.new()
		v.add_theme_constant_override("separation", 3)
		card.add_child(v)
		var strip = Ui.accent_strip(accent_c)
		strip.custom_minimum_size = Vector2(0, 2)
		v.add_child(strip)
		var head = HBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		var plate = PanelContainer.new()
		var ps = Ui.sb(Color(0.16, 0.125, 0.075, 0.95), accent_c.darkened(0.35), 1, 4)
		ps.content_margin_left = 2
		ps.content_margin_right = 2
		ps.content_margin_top = 2
		ps.content_margin_bottom = 2
		plate.add_theme_stylebox_override("panel", ps)
		plate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var pic = Art.picture(Art.icon(str(arr[3])), Vector2(20, 20))
		pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		plate.add_child(pic)
		head.add_child(plate)
		head.add_child(Ui.label(str(arr[0]), 12, accent_c))
		v.add_child(head)
		v.add_child(Ui.wrapped(str(arr[1]), 10, Ui.MUTED))
		row.add_child(card)
	return row


# ---------------------------------------------------------------------- rail

func _build_chronicle() -> Control:
	var panel = Ui.panel(12)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	panel.add_child(v)
	var head = HBoxContainer.new()
	head.add_child(Ui.kicker(Loc.t("menu.chronicle")))
	head.add_child(Ui.stretch(true, false))
	head.add_child(Ui.badge("%d/%d" % [Save.conquered_count(), Locations.LIST.size()], Color("241d15"), Ui.MUTED))
	v.add_child(head)

	# the tile grid stays in place even with no runs: the rail never collapses
	var empty := Save.runs == 0
	var dash := "—"
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	grid.add_child(_stat_tile(Loc.t("barracks.runs"), dash if empty else str(Save.runs), Ui.GOLD))
	grid.add_child(_stat_tile(Loc.t("barracks.best_wave"), dash if empty else Waves.roman(maxi(1, Save.best_wave)), Color("fbbf24")))
	grid.add_child(_stat_tile(Loc.t("barracks.best_kills"), dash if empty else str(Save.best_kills), Color("f472b6")))
	grid.add_child(_stat_tile(Loc.t("barracks.bosses"), dash if empty else str(Save.bosses), Ui.RED))
	if empty:
		v.add_child(Ui.wrapped(Loc.t("menu.chronicle.empty"), 11, Ui.MUTED))
	return panel


func _stat_tile(caption: String, value: String, accent: Color) -> Control:
	var tile = PanelContainer.new()
	var s = Ui.sb(Color(0.08, 0.068, 0.055, 0.85), Ui.LINE.darkened(0.35), 1, 5)
	s.content_margin_left = 9
	s.content_margin_right = 9
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	tile.add_theme_stylebox_override("panel", s)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	tile.add_child(v)
	var big = Ui.label(value, 22, accent)
	if Ui.font_bold() != null:
		big.add_theme_font_override("font", Ui.font_bold())
	v.add_child(big)
	v.add_child(Ui.label(caption.to_upper(), 9, Ui.MUTED))
	return tile


func _build_bonuses() -> Control:
	var panel = Ui.panel(12)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	var head = HBoxContainer.new()
	head.add_child(Ui.kicker(Loc.t("menu.bonuses")))
	head.add_child(Ui.stretch(true, false))
	var total := 0
	var ceiling := 0
	var owned: Array = []
	for def in Upgrades.LIST:
		var lv = Save.level_of(str(def["id"]))
		total += lv
		ceiling += int(def["max_level"])
		if lv > 0:
			owned.append([def, lv])
	head.add_child(Ui.badge("%d/%d" % [total, maxi(ceiling, 1)], Color("241d15"), Ui.GOLD_DIM if total > 0 else Ui.MUTED))
	v.add_child(head)

	var meter = Ui.bar(Ui.GOLD, 4)
	meter.max_value = 100.0
	meter.value = clampf(float(total) / float(maxi(ceiling, 1)), 0.0, 1.0) * 100.0
	v.add_child(meter)

	if owned.is_empty():
		v.add_child(Ui.wrapped(Loc.t("menu.bonuses.empty"), 11, Ui.MUTED))
	else:
		var shown = 0
		for entry in owned:
			if shown >= 4:
				break
			var pair: Array = entry
			var def: Dictionary = pair[0]
			var lv: int = pair[1]
			var row = HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			row.add_child(Art.picture(Art.card_art(str(def["id"])), Vector2(20, 20)))
			row.add_child(Ui.label(Loc.l(def["name"]), 11, Ui.TEXT))
			row.add_child(Ui.stretch(true, false))
			var lv_text := ("УР. %d" if Loc.lang == "ru" else "LV %d") % lv
			row.add_child(Ui.label(lv_text, 10, Upgrades.accent_of(def)))
			v.add_child(row)
			shown += 1
		if owned.size() > 4:
			v.add_child(Ui.label("+%d" % (owned.size() - 4), 10, Ui.MUTED))
	return panel


func _build_settings() -> Control:
	var panel = Ui.panel(12)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	var head = HBoxContainer.new()
	head.add_child(Ui.kicker(Loc.t("menu.settings")))
	head.add_child(Ui.stretch(true, false))
	# компактная кнопка «АВТОРЫ»: тёмное золото, одна строка рядом с заголовком
	credits_button = Ui.button(Loc.t("menu.credits"), 10)
	credits_button.name = "CreditsButton"
	credits_button.custom_minimum_size = Vector2(0, 24)
	credits_button.pressed.connect(_open_credits)
	head.add_child(credits_button)
	var keys_button = Ui.button(Loc.t("pause.controls.open"), 10)
	keys_button.name = "ControlsButton"
	keys_button.custom_minimum_size = Vector2(0, 24)
	keys_button.tooltip_text = Loc.t("pause.controls.hint")
	keys_button.pressed.connect(_open_controls)
	head.add_child(keys_button)
	v.add_child(head)

	v.add_child(_volume_row("menu.music_volume", float(Music.music_volume()), true))
	v.add_child(_volume_row("menu.sfx_volume", float(Music.sfx_volume()), false))
	v.add_child(_gold_rule(0.6))

	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var toggles = [
		["post_fx", Loc.t("menu.postfx")],
		["ink_style_enabled", Loc.t("menu.ink")],
		["shadows", Loc.t("menu.shadows")],
		["blood", Loc.t("menu.blood")],
	]
	for spec in toggles:
		var arr: Array = spec
		var key = str(arr[0])
		var b = Ui.button("", 10)
		b.custom_minimum_size = Vector2(0, 28)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_on_toggle.bind(key))
		row.add_child(b)
		toggle_buttons[key] = b
		toggle_labels[key] = str(arr[1])
	v.add_child(row)
	_refresh_toggles()
	return panel


func _refresh_toggles() -> void:
	for key in toggle_buttons.keys():
		var b: Button = toggle_buttons[key]
		var on = bool(Save.get_setting(str(key), _default_of(str(key))))
		var label = str(toggle_labels.get(str(key), str(key)))
		b.text = "%s %s" % [label, Loc.t("menu.on") if on else Loc.t("menu.off")]
		Ui.style_toggle(b, on)


# -------------------------------------------------------------------- footer

## Полоса сложности: подпись «СЛОЖНОСТЬ», четыре кнопки и подсказка выбранного
## уровня. Активная плашка горит своим цветом и несёт множитель награды.
func _build_difficulty() -> Control:
	# Round 46 — четыре тёмно-золотые плашки одна ширины: в каждой название
	# уровня и множитель наград. Текст живёт в самой кнопке двумя строками:
	# вложенный контейнер кнопка не раскладывает, и он вылезал за верхний край.
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var cap = Ui.label(Loc.t("menu.difficulty").to_upper(), 10, Ui.MUTED)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap.custom_minimum_size = Vector2(84, 0)
	row.add_child(cap)
	var current := Difficulty.saved()
	for row_def in Difficulty.LIST:
		var def: Dictionary = row_def
		var id := str(def["id"])
		var accent := Color(str(def["accent"]))
		var picked: bool = id == current
		var btn := Button.new()
		btn.name = "Difficulty_" + id
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(0, 46)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.text = Loc.l(def["name"]).to_upper() + "\n" + Difficulty.reward_label(id)
		btn.add_theme_font_size_override("font_size", 13)
		btn.add_theme_color_override("font_color", accent if picked else Ui.TEXT)
		btn.add_theme_color_override("font_hover_color", Color("f6e4bd"))
		btn.add_theme_color_override("font_pressed_color", Color("f6e4bd"))
		var bg: Color = accent.darkened(0.72) if picked else Color(0.09, 0.075, 0.055, 0.9)
		var edge: Color = accent if picked else Color(accent.r, accent.g, accent.b, 0.35)
		btn.add_theme_stylebox_override("normal", Ui.sb(bg, edge, 2 if picked else 1, 4))
		btn.add_theme_stylebox_override("hover", Ui.sb(bg.lightened(0.08), accent, 2, 4))
		btn.add_theme_stylebox_override("pressed", Ui.sb(bg, accent, 2, 4))
		btn.add_theme_stylebox_override("focus", Ui.sb(bg, edge, 1, 4))
		btn.tooltip_text = Loc.l(def["blurb"]) + "  " + Difficulty.reward_label(id)
		btn.pressed.connect(_on_difficulty.bind(id))
		row.add_child(btn)
	return row


func _on_difficulty(id: String) -> void:
	if Difficulty.saved() == id:
		return
	Difficulty.save(id)
	SFXManager.play_ui("ui_economy", -8.0)
	_build()


func _build_footer() -> Control:
	var band = PanelContainer.new()
	var bs = Ui.sb(Color(0.075, 0.062, 0.046, 0.94), Color(0.45, 0.33, 0.14, 0.55), 1, 4)
	bs.content_margin_left = 12
	bs.content_margin_right = 12
	bs.content_margin_top = 8
	bs.content_margin_bottom = 8
	bs.border_width_top = 1
	bs.border_width_bottom = 0
	bs.border_width_left = 0
	bs.border_width_right = 0
	band.add_theme_stylebox_override("panel", bs)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	band.add_child(box)

	var loc = Locations.get_loc(selected_loc)
	var summary = HBoxContainer.new()
	summary.add_theme_constant_override("separation", 8)
	summary.add_child(Ui.stretch(true, false))
	summary.add_child(Ui.label(Loc.l(loc["name"]).to_upper(), 11, Ui.GOLD))
	summary.add_child(Ui.label("·", 11, Ui.MUTED))
	summary.add_child(Ui.label(Loc.l(loc["region"]).to_upper(), 11, Ui.MUTED))
	summary.add_child(Ui.label("·", 11, Ui.MUTED))
	summary.add_child(Ui.label(Loc.tf("menu.goal", [Waves.roman(int(loc["goal_wave"]))]), 11, Ui.MUTED))
	summary.add_child(Ui.label("·", 11, Ui.MUTED))
	summary.add_child(Ui.label(Loc.t("mode." + mode + ".title").to_upper(), 11, Ui.MUTED))
	# сложность и её множитель — в той же строке, что арена и цель
	var diff_now: Dictionary = Difficulty.get_level(Difficulty.saved())
	summary.add_child(Ui.label("·", 11, Ui.MUTED))
	summary.add_child(Ui.label(Loc.l(diff_now["name"]), 11, Color(str(diff_now["accent"]))))
	summary.add_child(Ui.label(Difficulty.reward_label(str(diff_now["id"])), 11, Ui.MUTED))
	summary.add_child(Ui.stretch(true, false))
	box.add_child(summary)

	# Round 46 — выбор сложности прямо у кнопки старта: четыре тёмно-золотые
	# плашки, в каждой — название и множитель награды. Выбор пишется в сейв и
	# читается забегом, поэтому меню и бой всегда согласованы.
	box.add_child(_build_difficulty())

	var play = Ui.primary_button(Loc.t("menu.play"), 22)
	play.custom_minimum_size = Vector2(0, 54)
	play.pressed.connect(_start)
	box.add_child(play)
	var hints = Ui.wrapped(Loc.t("menu.hints"), 11, Ui.MUTED)
	hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hints)
	return band


# ------------------------------------------------------------------ handlers

func _on_mode_input(event: InputEvent, key: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		SFXManager.play_ui("ui_economy", -10.0)
		mode = key
		if key == "coop":
			# кооп — не режим лобби, а отдельная панель: в бой ведёт хост
			_build()
			_open_coop()
			return
		_build()


func _on_arena_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		SFXManager.play_ui("ui_economy", -10.0)
		selected_loc = id
		_build()


func _volume_row(label_key: String, value: float, is_music: bool) -> HBoxContainer:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var name_l = Ui.label(Loc.t(label_key), 11, Ui.MUTED)
	name_l.custom_minimum_size = Vector2(64, 0)
	row.add_child(name_l)
	var slider = HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 1.0
	slider.value = value
	slider.custom_minimum_size = Vector2(0, 16)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var val = Ui.label("%d%%" % int(value), 11, Ui.GOLD)
	val.custom_minimum_size = Vector2(34, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(v2: float):
		val.text = "%d%%" % int(v2)
		if is_music:
			Music.set_music_volume(v2, false)
		else:
			Music.set_sfx_volume(v2, false)
			SFXManager.apply_volume())
	row.add_child(slider)
	row.add_child(val)
	return row


func _on_volume(value: float) -> void:
	Save.set_setting("volume", value, false)
	SFXManager.apply_volume()


## Флаги, которые по умолчанию ВКЛ, и флаги-эксперименты, которые по умолчанию
## ВЫКЛ, живут в одной строке тумблеров, поэтому умолчание спрашивается по имени,
## а не берётся «true на всех».
func _default_of(key: String) -> bool:
	return key != "ink_style_enabled" and key != "shake"


func _on_toggle(key: String) -> void:
	var current = bool(Save.get_setting(key, _default_of(key)))
	Save.set_setting(key, not current)
	SFXManager.play_ui("ui_economy", -8.0)
	_refresh_toggles()


func _set_lang(code: String) -> void:
	Loc.set_lang(code)
	SFXManager.play_ui("ui_economy", -8.0)
	_build()


func _open_barracks() -> void:
	SFXManager.play_ui("ui_economy", -8.0)
	App.show_barracks()


func _start() -> void:
	SFXManager.play_ui("ui_economy", -6.0)
	if not Locations.is_unlocked(selected_loc):
		SFXManager.play_ui("shield_block", -6.0, 0.92)
		return
	App.start_run(selected_loc, mode == "training")


# ------------------------------------------------------------ кооператив (2 игрока)
## Панель коопа: тёмное золото, минимум полей. Хост видит СВОЙ адрес и порт —
## иначе напарнику нечего вводить; гость видит статус подключения и причину
## отказа словами, а не кодом ошибки.

# -------------------------------------------------------------------- авторы

## Окно «АВТОРЫ»: та же тёмно-золотая панель, что у кооператива, но содержимое
## берётся из `Credits.LIST`, а не из кода. Ссылку можно открыть в браузере:
## на вебе это новая вкладка, на десктопе — системный браузер.
## Round 53 — экран управления из лобби. Тот же `ControlsPanel`, что и в паузе:
## одна правда о привязках, два входа в неё.
func _open_controls() -> void:
	if controls_root != null and is_instance_valid(controls_root):
		controls_root.queue_free()
	SFXManager.play_ui("ui_economy", -10.0)
	controls_root = Control.new()
	controls_root.name = "ControlsPanelRoot"
	controls_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	controls_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(controls_root)
	var scrim = ColorRect.new()
	scrim.color = Color(0.03, 0.025, 0.02, 0.72)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	controls_root.add_child(scrim)
	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls_root.add_child(center)
	var panel = PanelContainer.new()
	panel.name = "ControlsCard"
	var ps = Ui.sb(Color(0.086, 0.071, 0.051, 0.98), Color(0.55, 0.40, 0.16, 0.85), 2, 6)
	ps.content_margin_left = 20
	ps.content_margin_right = 20
	ps.content_margin_top = 16
	ps.content_margin_bottom = 16
	ps.shadow_color = Color(0, 0, 0, 0.65)
	ps.shadow_size = 10
	panel.add_theme_stylebox_override("panel", ps)
	panel.custom_minimum_size = Vector2(620, 0)
	center.add_child(panel)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	v.add_child(Ui.kicker(Loc.t("pause.controls")))
	v.add_child(Ui.hline(Ui.LINE))
	var rows = ControlsPanelScene.new()
	rows.name = "ControlsPanel"
	v.add_child(rows)
	var close = Ui.button(Loc.t("pause.controls.back"), 13)
	close.name = "ControlsClose"
	close.custom_minimum_size = Vector2(0, 34)
	close.pressed.connect(_close_controls)
	v.add_child(close)
	SFXManager.hook_buttons(controls_root, -12.0)


func _close_controls() -> void:
	if controls_root != null and is_instance_valid(controls_root):
		controls_root.queue_free()
	controls_root = null


func _open_credits() -> void:
	if credits_root != null and is_instance_valid(credits_root):
		credits_root.queue_free()
	SFXManager.play_ui("ui_economy", -10.0)
	credits_root = Control.new()
	credits_root.name = "CreditsPanel"
	credits_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	credits_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(credits_root)

	var scrim = ColorRect.new()
	scrim.color = Color(0.03, 0.025, 0.02, 0.72)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	credits_root.add_child(scrim)

	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	credits_root.add_child(center)

	var panel = PanelContainer.new()
	panel.name = "CreditsCard"
	var ps = Ui.sb(Color(0.086, 0.071, 0.051, 0.98), Color(0.55, 0.40, 0.16, 0.85), 2, 6)
	ps.content_margin_left = 20
	ps.content_margin_right = 20
	ps.content_margin_top = 16
	ps.content_margin_bottom = 16
	ps.shadow_color = Color(0, 0, 0, 0.65)
	ps.shadow_size = 10
	panel.add_theme_stylebox_override("panel", ps)
	panel.custom_minimum_size = Vector2(620, 0)
	center.add_child(panel)

	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	v.add_child(Ui.kicker(Loc.t("credits.title")))
	v.add_child(Ui.wrapped(Loc.t("credits.subtitle"), 11, Ui.MUTED))
	v.add_child(Ui.hline(Ui.LINE))
	credits_blob = ""
	for row in Credits.LIST:
		var entry: Dictionary = row
		v.add_child(_credit_row(entry))
		credits_blob += "%s — %s — %s\n" % [str(entry["title"]),
			str(entry["author"]), str(entry["url"])]
	v.add_child(Ui.hline(Color(0.30, 0.24, 0.15, 1.0)))
	v.add_child(Ui.wrapped(Loc.t("credits.license"), 10, Ui.MUTED))
	var close = Ui.button(Loc.t("credits.close"), 13)
	close.name = "CreditsClose"
	close.custom_minimum_size = Vector2(0, 34)
	close.pressed.connect(_close_credits)
	v.add_child(close)
	SFXManager.hook_buttons(credits_root, -12.0)


## Строка автора: название паком, автор, «ОТКРЫТЬ» и заметка о том, что взято.
func _credit_row(entry: Dictionary) -> Control:
	var box = HBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	var text = VBoxContainer.new()
	text.add_theme_constant_override("separation", 2)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title = Ui.label(str(entry["title"]), 13, Ui.GOLD)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(title)
	text.add_child(Ui.label(Loc.tf("credits.by", [str(entry["author"])]), 11, Ui.TEXT))
	text.add_child(Ui.wrapped(Loc.l(entry["note"]), 10, Ui.MUTED))
	text.add_child(Ui.label(str(entry["url"]), 9, Color("8f8474")))
	box.add_child(text)
	var open_btn = Ui.button(Loc.t("credits.open"), 11)
	open_btn.custom_minimum_size = Vector2(96, 30)
	open_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var url := str(entry["url"])
	open_btn.pressed.connect(func() -> void:
		SFXManager.play_ui("ui_economy", -8.0)
		OS.shell_open(url))
	box.add_child(open_btn)
	return box


func _close_credits() -> void:
	SFXManager.play_ui("ui_economy", -10.0)
	if credits_root != null and is_instance_valid(credits_root):
		credits_root.queue_free()
	credits_root = null


func credits_text() -> String:
	return credits_blob


func _open_coop() -> void:
	if coop_root != null and is_instance_valid(coop_root):
		coop_root.queue_free()
	coop_root = Control.new()
	coop_root.name = "CoopPanel"
	coop_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	coop_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(coop_root)

	var scrim = ColorRect.new()
	scrim.color = Color(0.03, 0.025, 0.02, 0.72)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	coop_root.add_child(scrim)

	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coop_root.add_child(center)

	var panel = PanelContainer.new()
	var ps = Ui.sb(Color(0.086, 0.071, 0.051, 0.98), Color(0.55, 0.40, 0.16, 0.85), 2, 6)
	ps.content_margin_left = 18
	ps.content_margin_right = 18
	ps.content_margin_top = 14
	ps.content_margin_bottom = 14
	ps.shadow_color = Color(0, 0, 0, 0.65)
	ps.shadow_size = 10
	panel.add_theme_stylebox_override("panel", ps)
	panel.custom_minimum_size = Vector2(560, 0)
	center.add_child(panel)

	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	panel.add_child(v)

	v.add_child(Ui.kicker(Loc.t("coop.title")))
	var sub = Ui.wrapped(Loc.t("coop.subtitle"), 11, Ui.MUTED)
	v.add_child(sub)
	v.add_child(Ui.hline(Ui.LINE))

	# ---- роль 1: хост
	var host_btn = Ui.primary_button(Loc.t("coop.host"), 15)
	host_btn.custom_minimum_size = Vector2(0, 42)
	host_btn.pressed.connect(_on_coop_host)
	v.add_child(host_btn)

	coop_host_box = VBoxContainer.new()
	coop_host_box.add_theme_constant_override("separation", 4)
	coop_host_box.visible = false
	v.add_child(coop_host_box)
	coop_addr = Ui.label("", 13, Ui.GOLD)
	coop_addr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	coop_host_box.add_child(coop_addr)
	coop_players = Ui.label("", 11, Ui.MUTED)
	coop_host_box.add_child(coop_players)
	coop_start_btn = Ui.button(Loc.t("coop.start"), 14, true)
	coop_start_btn.custom_minimum_size = Vector2(0, 38)
	coop_start_btn.disabled = true
	coop_start_btn.pressed.connect(_on_coop_start)
	coop_host_box.add_child(coop_start_btn)

	# ---- роль 2: гость
	var join_head = Ui.label(Loc.t("coop.ip.label"), 10, Ui.MUTED)
	v.add_child(join_head)
	var join_row = HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	v.add_child(join_row)
	coop_ip = LineEdit.new()
	coop_ip.text = "127.0.0.1"
	coop_ip.placeholder_text = Loc.t("coop.ip.hint")
	coop_ip.max_length = 64
	coop_ip.custom_minimum_size = Vector2(0, 36)
	coop_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	coop_ip.add_theme_font_size_override("font_size", 14)
	coop_ip.add_theme_color_override("font_color", Ui.TEXT)
	coop_ip.add_theme_color_override("font_placeholder_color", Color(0.55, 0.50, 0.42, 1.0))
	coop_ip.add_theme_color_override("caret_color", Ui.GOLD)
	var ip_style = Ui.sb(Color(0.055, 0.047, 0.037, 1.0), Ui.LINE, 1, 4)
	ip_style.content_margin_left = 10
	ip_style.content_margin_right = 10
	ip_style.content_margin_top = 6
	ip_style.content_margin_bottom = 6
	coop_ip.add_theme_stylebox_override("normal", ip_style)
	coop_ip.add_theme_stylebox_override("focus", Ui.sb(Color(0.075, 0.062, 0.046, 1.0), Ui.GOLD, 1, 4))
	coop_ip.text_submitted.connect(func(_t: String) -> void: _on_coop_join())
	join_row.add_child(coop_ip)
	coop_join_btn = Ui.button(Loc.t("coop.join"), 14)
	coop_join_btn.custom_minimum_size = Vector2(170, 36)
	coop_join_btn.pressed.connect(_on_coop_join)
	join_row.add_child(coop_join_btn)

	coop_status = Ui.wrapped(Loc.t("coop.status.idle"), 11, Ui.MUTED)
	coop_status.custom_minimum_size = Vector2(0, 32)
	v.add_child(coop_status)
	v.add_child(Ui.hline(Color(0.30, 0.24, 0.15, 1.0)))

	var back = Ui.button(Loc.t("coop.back"), 13)
	back.custom_minimum_size = Vector2(0, 34)
	back.pressed.connect(_close_coop)
	v.add_child(back)

	_refresh_coop()


func _close_coop() -> void:
	SFXManager.play_ui("ui_economy", -10.0)
	NetworkManager.leave_game()
	mode = "solo"
	if coop_root != null and is_instance_valid(coop_root):
		coop_root.queue_free()
	coop_root = null
	_build()


func _on_coop_host() -> void:
	SFXManager.play_ui("ui_economy", -8.0)
	NetworkManager.pending_loc = selected_loc
	var err: int = NetworkManager.host_game(NetworkManager.DEFAULT_PORT)
	if err != OK:
		if coop_status != null:
			coop_status.text = Loc.tf("coop.status.error", [NetworkManager.last_error])
			coop_status.add_theme_color_override("font_color", Color("e0553f"))
		return
	_refresh_coop()


func _on_coop_join() -> void:
	SFXManager.play_ui("ui_economy", -8.0)
	var addr := "127.0.0.1"
	if coop_ip != null:
		addr = coop_ip.text.strip_edges()
	var err: int = NetworkManager.join_game(addr, NetworkManager.DEFAULT_PORT)
	if err != OK:
		if coop_status != null:
			coop_status.text = Loc.tf("coop.status.error", [NetworkManager.last_error])
			coop_status.add_theme_color_override("font_color", Color("e0553f"))
		return
	_refresh_coop()


func _on_coop_start() -> void:
	if not NetworkManager.can_start():
		if coop_status != null:
			coop_status.text = Loc.t("coop.need_players")
		return
	SFXManager.play_ui("ui_economy", -6.0)
	NetworkManager.begin_run(selected_loc)


## Панель перерисовывается из состояния сети: ни одна строка не «залипает».
func _refresh_coop() -> void:
	if coop_root == null or not is_instance_valid(coop_root):
		return
	var host := NetworkManager.is_host()
	if coop_host_box != null:
		coop_host_box.visible = host
	if coop_addr != null:
		coop_addr.text = "%s\n%s" % [
			NetworkManager.host_address_lines(NetworkManager.DEFAULT_PORT),
			Loc.tf("coop.port", [NetworkManager.DEFAULT_PORT]),
		]
	if coop_players != null:
		coop_players.text = Loc.tf("coop.players", [NetworkManager.peer_count(), NetworkManager.MAX_PLAYERS])
	if coop_start_btn != null:
		coop_start_btn.disabled = not NetworkManager.can_start()
	if coop_join_btn != null:
		# гость подключается один раз: второй клик по живому сокету только шумит
		coop_join_btn.disabled = NetworkManager.is_online()
	if coop_ip != null:
		coop_ip.editable = not NetworkManager.is_online()
	if coop_status == null:
		return
	coop_status.add_theme_color_override("font_color", Ui.MUTED)
	if NetworkManager.is_host():
		coop_status.text = Loc.t("coop.status.hosting_ready") if NetworkManager.can_start() else Loc.t("coop.status.hosting")
	elif NetworkManager.is_client_only():
		coop_status.text = Loc.t("coop.status.joined")
	elif NetworkManager.last_error != "":
		coop_status.text = Loc.tf("coop.status.error", [NetworkManager.last_error])
		coop_status.add_theme_color_override("font_color", Color("e0553f"))
	else:
		coop_status.text = Loc.t("coop.status.idle")


func _on_net_players() -> void:
	_refresh_coop()


func _on_net_hosted() -> void:
	_refresh_coop()


func _on_net_connected() -> void:
	_refresh_coop()


func _on_net_failed() -> void:
	_refresh_coop()


func _on_net_disconnected() -> void:
	_refresh_coop()
	if coop_status != null:
		coop_status.text = Loc.t("coop.status.bye")
		coop_status.add_theme_color_override("font_color", Color("e0553f"))
