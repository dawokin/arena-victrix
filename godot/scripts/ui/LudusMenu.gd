extends Control
## Main menu: mode cards, arena selection, chronicle, barracks bonuses, settings.

const Ui = preload("res://scripts/ui/Ui.gd")
const Art = preload("res://scripts/ui/UiArt.gd")
const Locations = preload("res://scripts/data/Locations.gd")
const Upgrades = preload("res://scripts/data/Upgrades.gd")
const Waves = preload("res://scripts/data/Waves.gd")

var selected_loc: String = "colosseum"
var mode: String = "solo"
var toggle_buttons: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Ui.theme()
	if Save.get_setting("lang", "ru") != Loc.lang:
		Save.set_setting("lang", Loc.lang, false)
	Music.set_ducked(false)
	Music.apply_volumes()
	Music.play_state(Music.state_name(Music.State.MENU))
	_build()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch:
		Music.unlock_audio()


func _build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_build_background()
	var margin = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 34)
	margin.add_theme_constant_override("margin_right", 34)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)
	# the lobby is taller than 900 px on small screens: scroll instead of clipping
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(scroll)
	var col = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 10)
	scroll.add_child(col)
	col.add_child(_build_header())
	col.add_child(_build_modes())
	var middle = HBoxContainer.new()
	middle.add_theme_constant_override("separation", 14)
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(middle)
	middle.add_child(_build_campaign())
	var right = VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	right.custom_minimum_size = Vector2(360, 0)
	middle.add_child(right)
	right.add_child(_build_chronicle())
	right.add_child(_build_bonuses())
	right.add_child(_build_settings())
	col.add_child(_build_footer())
	# все кнопки лобби кликают одним и тем же ui_economy (дубли глушит дебаунс)
	SFXManager.hook_buttons(self, -12.0)


func _build_background() -> void:
	var grad = Gradient.new()
	grad.set_color(0, Color("241b13"))
	grad.set_color(1, Color("070605"))
	var tex = GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 512
	tex.height = 512
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.28)
	tex.fill_to = Vector2(1.05, 1.0)
	var bg = TextureRect.new()
	bg.texture = tex
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var tiles = ColorRect.new()
	tiles.color = Color(0.09, 0.07, 0.05, 0.35)
	tiles.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tiles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tiles)


func _build_header() -> Control:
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

	var en = Ui.button("EN", 11)
	en.custom_minimum_size = Vector2(46, 34)
	en.pressed.connect(_set_lang.bind("en"))
	if Loc.lang == "en":
		Ui.style_toggle(en, true)
	tools.add_child(en)
	var ru = Ui.button("РУ", 11)
	ru.custom_minimum_size = Vector2(46, 34)
	ru.pressed.connect(_set_lang.bind("ru"))
	if Loc.lang == "ru":
		Ui.style_toggle(ru, true)
	tools.add_child(ru)

	var barracks = Ui.button("%s   %d" % [Loc.t("menu.barracks"), Save.laurels], 13, true)
	barracks.custom_minimum_size = Vector2(190, 44)
	barracks.pressed.connect(_open_barracks)
	tools.add_child(barracks)
	row.add_child(tools)
	return row


func _build_modes() -> Control:
	# One row for all four modes: every card expands vertically, so the row is
	# exactly as tall as its tallest card and the four tops/bottoms line up
	# whatever the thumbnail or the wrapped description does.
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(_mode_card("solo", Loc.t("mode.solo.title"), Loc.t("mode.solo.desc"), true, ""))
	row.add_child(_mode_card("coop", Loc.t("mode.coop.title"), Loc.t("mode.coop.desc"), false, Loc.t("mode.soon")))
	row.add_child(_mode_card("duel", Loc.t("mode.duel.title"), Loc.t("mode.duel.desc"), false, Loc.t("mode.soon")))
	row.add_child(_mode_card("training", Loc.t("mode.training.title"), Loc.t("mode.training.desc"), true, Loc.t("mode.new")))
	return row


func _mode_card(key: String, title: String, desc: String, enabled: bool, badge: String) -> PanelContainer:
	var is_selected = (mode == key)
	var border = Ui.GOLD if is_selected else Ui.LINE
	var card = Ui.card(12, border)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 112)
	if enabled:
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.gui_input.connect(_on_mode_input.bind(key))
	else:
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	card.add_child(v)
	var strip = Ui.accent_strip(Ui.GOLD if is_selected else (Ui.LINE if enabled else Color("2a231a")))
	strip.custom_minimum_size = Vector2(0, 3)
	v.add_child(strip)
	var head = HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	if key == "training":
		var thumb: TextureRect = Art.picture(Art.preview("training"), Vector2(88, 54), true)
		if thumb.texture != null:
			head.add_child(thumb)
	var t = Ui.label(title, 14, Ui.GOLD if enabled else Ui.MUTED)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# without an expand flag an autowrapping label collapses to one character
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	if badge != "":
		head.add_child(Ui.badge(badge, Color("2f6f4f") if badge == Loc.t("mode.new") else Color("2a231a"), Color("c9f0d6") if badge == Loc.t("mode.new") else Ui.MUTED))
	v.add_child(head)
	var d = Ui.wrapped(desc, 11, Ui.MUTED)
	d.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(d)
	return card


func _on_mode_input(event: InputEvent, key: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		SFXManager.play_ui("ui_economy", -10.0)
		mode = key
		_build()


func _build_campaign() -> Control:
	var panel = Ui.panel(14)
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

	var cards = HBoxContainer.new()
	cards.add_theme_constant_override("separation", 8)
	v.add_child(cards)
	for loc in Locations.LIST:
		cards.add_child(_arena_card(loc))

	v.add_child(_build_detail())
	v.add_child(_build_mechanics())
	return panel


func _arena_card(loc: Dictionary) -> PanelContainer:
	var id = str(loc["id"])
	var unlocked = Locations.is_unlocked(id)
	var selected = id == selected_loc
	var accent = Locations.accent_of(loc)
	var card = Ui.card(10, Ui.GOLD if selected else (Ui.LINE if unlocked else Color("241d15")))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 212)
	card.mouse_filter = Control.MOUSE_FILTER_STOP if unlocked else Control.MOUSE_FILTER_IGNORE
	card.gui_input.connect(_on_arena_input.bind(id))
	var v = _arena_card_body(loc, unlocked, selected, accent)
	card.add_child(v)
	return card


func _arena_card_body(loc: Dictionary, unlocked: bool, selected: bool, accent: Color) -> VBoxContainer:
	var id := str(loc["id"])
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	var head = HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.add_child(Ui.label(Waves.roman(int(loc["order"]) + 1), 11, accent))
	head.add_child(Ui.stretch(true, false))
	if selected:
		head.add_child(Ui.badge(Loc.t("menu.selected"), Color("3a2a12"), Ui.GOLD))
	elif Save.is_conquered(str(loc["id"])):
		head.add_child(Ui.badge(Loc.t("menu.conquered"), Color("1f3a2a"), Ui.GREEN))
	v.add_child(head)
	# The arena card leads with the real artwork sliced out of menu_ui.png; the
	# flat accent band stays as the fallback when the sheet is not installed.
	var art: Texture2D = Art.preview(id)
	if art != null:
		var shot: TextureRect = Art.picture(art, Vector2(0, 84), true)
		shot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not unlocked:
			shot.modulate = Color(0.55, 0.52, 0.50, 0.9)
		v.add_child(shot)
	else:
		var band = ColorRect.new()
		band.color = accent.darkened(0.55)
		band.custom_minimum_size = Vector2(0, 46)
		v.add_child(band)
	var name_l = Ui.label(Loc.l(loc["name"]), 15, Ui.TEXT if unlocked else Ui.MUTED)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(name_l)
	v.add_child(Ui.label(Loc.l(loc["region"]).to_upper(), 10, Ui.MUTED))
	v.add_child(Ui.stretch(false, true))
	var goal = int(loc["goal_wave"])
	var best = Save.best_for(str(loc["id"]))
	v.add_child(Ui.label(Loc.tf("menu.record", [mini(best, goal), goal]), 10, Ui.MUTED))
	var bar = Ui.bar(accent, 4)
	bar.max_value = 100.0
	bar.value = clampf(float(best) / float(goal), 0.0, 1.0) * 100.0
	v.add_child(bar)
	return v


func _build_detail() -> Control:
	var loc = Locations.get_loc(selected_loc)
	var accent = Locations.accent_of(loc)
	var card = Ui.card(12)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	card.add_child(v)
	var head = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var name_l = Ui.label(Loc.l(loc["name"]), 18, accent)
	head.add_child(name_l)
	var region = Ui.label(Loc.l(loc["region"]).to_upper(), 10, Ui.MUTED)
	region.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(region)
	head.add_child(Ui.stretch(true, false))
	var diff = int(round((float(loc["difficulty"]) - 1.0) * 100.0))
	head.add_child(Ui.badge(Loc.tf("menu.enemies", [maxi(diff, 0)]), Color("2a1e0e"), Color("fbbf24")))
	head.add_child(Ui.badge(Loc.tf("menu.laurels", [int(loc["goal_wave"]) * 4]), Color("2a1e0e"), Ui.GOLD_DIM))
	v.add_child(head)
	v.add_child(Ui.wrapped(Loc.l(loc["description"]), 11, Ui.MUTED))
	var g = Ui.wrapped(Loc.l(loc["gimmick"]), 11, Color("c9b48a"))
	v.add_child(g)
	return card


func _build_mechanics() -> Control:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var items = [
		[Loc.t("mech.block.title"), Loc.t("mech.block.desc"), Ui.GREEN],
		[Loc.t("mech.backstab.title"), Loc.tf("mech.backstab.desc", ["18"]), Color("f472b6")],
		[Loc.t("mech.berserk.title"), Loc.t("mech.berserk.desc"), Ui.RED],
		[Loc.t("mech.push.title"), Loc.t("mech.push.desc"), Color("c9986a")],
	]
	for item in items:
		var arr: Array = item
		var accent_c: Color = arr[2]
		var card = Ui.card(9)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v = VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		card.add_child(v)
		var strip = Ui.accent_strip(accent_c)
		strip.custom_minimum_size = Vector2(0, 2)
		v.add_child(strip)
		v.add_child(Ui.label(str(arr[0]), 12, accent_c))
		var d = Ui.wrapped(str(arr[1]), 10, Ui.MUTED)
		v.add_child(d)
		row.add_child(card)
	return row


func _build_chronicle() -> Control:
	var panel = Ui.panel(12)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	panel.add_child(v)
	v.add_child(Ui.kicker(Loc.t("menu.chronicle")))
	if Save.runs == 0:
		v.add_child(Ui.wrapped(Loc.t("menu.chronicle.empty"), 11, Ui.MUTED))
	else:
		var lines = [
			"%s: %d" % [Loc.t("barracks.runs"), Save.runs],
			"%s: %s" % [Loc.t("barracks.best_wave"), Waves.roman(maxi(1, Save.best_wave))],
			"%s: %d" % [Loc.t("barracks.best_kills"), Save.best_kills],
			"%s: %d" % [Loc.t("barracks.bosses"), Save.bosses],
		]
		for line in lines:
			v.add_child(Ui.label(str(line), 11, Ui.TEXT))
	return panel


func _build_bonuses() -> Control:
	var panel = Ui.panel(12)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	panel.add_child(v)
	v.add_child(Ui.kicker(Loc.t("menu.bonuses")))
	var owned: Array = []
	for def in Upgrades.LIST:
		var lv = Save.level_of(str(def["id"]))
		if lv > 0:
			owned.append([def, lv])
	if owned.is_empty():
		v.add_child(Ui.wrapped(Loc.t("menu.bonuses.empty"), 11, Ui.MUTED))
	else:
		var shown = 0
		for entry in owned:
			if shown >= 5:
				break
			var pair: Array = entry
			var def: Dictionary = pair[0]
			var lv: int = pair[1]
			var row = HBoxContainer.new()
			row.add_child(Ui.label(Loc.l(def["name"]), 11, Ui.TEXT))
			row.add_child(Ui.stretch(true, false))
			row.add_child(Ui.label("+%d" % (lv * 1), 11, Upgrades.accent_of(def)))
			v.add_child(row)
			shown += 1
		if owned.size() > 5:
			v.add_child(Ui.label("+%d" % (owned.size() - 5), 10, Ui.MUTED))
	return panel


func _build_settings() -> Control:
	var panel = Ui.panel(12)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	var head = HBoxContainer.new()
	head.add_child(Ui.kicker(Loc.t("menu.settings")))
	head.add_child(Ui.stretch(true, false))
	v.add_child(head)

	v.add_child(_volume_row("menu.music_volume", float(Music.music_volume()), true))
	v.add_child(_volume_row("menu.sfx_volume", float(Music.sfx_volume()), false))

	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var toggles = [
		["post_fx", Loc.t("menu.postfx")],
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
	v.add_child(row)
	_refresh_toggles()
	return panel


func _refresh_toggles() -> void:
	for key in toggle_buttons.keys():
		var b: Button = toggle_buttons[key]
		var on = bool(Save.get_setting(str(key), true))
		var label = Loc.t("menu.postfx") if str(key) == "post_fx" else (Loc.t("menu.shadows") if str(key) == "shadows" else Loc.t("menu.blood"))
		b.text = "%s %s" % [label, Loc.t("menu.on") if on else Loc.t("menu.off")]
		Ui.style_toggle(b, on)


func _build_footer() -> Control:
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var play = Ui.primary_button(Loc.t("menu.play"), 22)
	play.custom_minimum_size = Vector2(0, 56)
	play.pressed.connect(_start)
	v.add_child(play)
	var hints = Ui.wrapped(Loc.t("menu.hints"), 11, Ui.MUTED)
	hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hints)
	return v


func _on_arena_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		SFXManager.play_ui("ui_economy", -10.0)
		selected_loc = id
		_build()


func _volume_row(label_key: String, value: float, is_music: bool) -> HBoxContainer:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(Ui.label(Loc.t(label_key), 11, Ui.MUTED))
	var slider = HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 1.0
	slider.value = value
	slider.custom_minimum_size = Vector2(0, 16)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var val = Ui.label("%d%%" % int(value), 11, Ui.GOLD)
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


func _on_toggle(key: String) -> void:
	var current = bool(Save.get_setting(key, true))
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
