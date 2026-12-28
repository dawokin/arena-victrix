extends Control
## Barracks of Glory: spend laurels on permanent upgrades.

const PackIcons = preload("res://scripts/ui/PackIcons.gd")
const Ui = preload("res://scripts/ui/Ui.gd")
const CardFrames = preload("res://scripts/ui/CardFrames.gd")
const Art = preload("res://scripts/ui/UiArt.gd")
## The 5x3 card sheet stops at `purse`; the two legendary upgrades borrow an
## ability icon so their card does not look empty.
const FALLBACK_PLATES := {"phoenix": "revive", "arms": "special"}
const Locations = preload("res://scripts/data/Locations.gd")
const Upgrades = preload("res://scripts/data/Upgrades.gd")
const Talents = preload("res://scripts/data/TalentsData.gd")
const Waves = preload("res://scripts/data/Waves.gd")
const Enemies = preload("res://scripts/data/Enemies.gd")

## Two registers of power live here: upgrades raise numbers, talents change the
## rules of the arena. `view` picks which one the grid is showing.
const TALENT_LEGEND := Color("8c1c1c")
const TALENT_GOLD := Color("eab308")
## The voice of the sand: the flavour line under a talent's numbers, warm and
## dim so it reads as the whisper of the arena, not as another stat.
const TALENT_VOICE := Color("bda77f")

var view: String = "upgrades"
var filter: String = "all"
var laurel_label: Label = null
var grid: GridContainer = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Ui.theme()
	_build()
	Music.play_state("LUDUS")


func _build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_build_background()
	var margin = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)
	var col = VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)
	col.add_child(_build_header())

	var body = HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)

	var left = VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left.custom_minimum_size = Vector2(300, 0)
	body.add_child(left)
	left.add_child(_build_career())
	left.add_child(_build_threat())
	left.add_child(_build_progress())
	left.add_child(Ui.stretch(false, true))

	var right = VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	right.add_child(_build_view_switch())
	if view == "talents":
		right.add_child(_build_school_filters())
	else:
		right.add_child(_build_filters())
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	var content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	scroll.add_child(content)
	if view == "talents":
		_build_talent_sections(content)
	else:
		grid = GridContainer.new()
		grid.columns = 3
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		content.add_child(grid)
		for def in Upgrades.LIST:
			if filter != "all" and str(def["category"]) != filter:
				continue
			grid.add_child(_build_upgrade(def))
	SFXManager.hook_buttons(self, -12.0)


func _build_background() -> void:
	var bg = ColorRect.new()
	bg.color = Color("0a0806")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var grad = Gradient.new()
	grad.set_color(0, Color("2a1f15"))
	grad.set_color(1, Color("080706"))
	var tex = GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 512
	tex.height = 512
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.42, 0.1)
	tex.fill_to = Vector2(1.0, 1.0)
	var tex_rect = TextureRect.new()
	tex_rect.texture = tex
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	tex_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tex_rect)


func _build_header() -> Control:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var left = VBoxContainer.new()
	left.add_theme_constant_override("separation", 0)
	left.add_child(Ui.kicker(Loc.t("barracks.kicker")))
	left.add_child(Ui.big_title(Loc.t("barracks.title"), 42))
	var desc = Ui.wrapped(Loc.t("barracks.desc"), 11, Ui.MUTED)
	desc.custom_minimum_size = Vector2(620, 0)
	left.add_child(desc)
	row.add_child(left)
	row.add_child(Ui.stretch(true, false))

	var right = HBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var laurel_box = Ui.card(10, Ui.GOLD_DIM)
	var lv = VBoxContainer.new()
	lv.add_theme_constant_override("separation", 0)
	laurel_box.add_child(lv)
	lv.add_child(Ui.kicker(Loc.t("barracks.laurels")))
	laurel_label = Ui.label(str(Save.laurels), 26, Ui.GOLD)
	lv.add_child(laurel_label)
	lv.add_child(Ui.label(Loc.t("barracks.laurels.hint"), 9, Ui.MUTED))
	right.add_child(laurel_box)

	var back = Ui.button("←  " + Loc.t("barracks.back"), 13)
	back.custom_minimum_size = Vector2(130, 44)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(_on_back)
	right.add_child(back)
	row.add_child(right)
	return row


func _build_career() -> Control:
	var panel = Ui.panel(12)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	panel.add_child(v)
	v.add_child(Ui.kicker(Loc.t("barracks.career")))
	var rows = [
		[Loc.t("barracks.runs"), str(Save.runs)],
		[Loc.t("barracks.best_wave"), Waves.roman(maxi(1, Save.best_wave))],
		[Loc.t("barracks.best_kills"), str(Save.best_kills)],
		[Loc.t("barracks.bosses"), str(Save.bosses)],
		[Loc.t("barracks.invested"), str(Save.total_invested())],
		[Loc.t("barracks.goal"), str(Save.next_upgrade_goal())],
	]
	var grid_c = GridContainer.new()
	grid_c.columns = 2
	grid_c.add_theme_constant_override("h_separation", 10)
	v.add_child(grid_c)
	for row in rows:
		var arr: Array = row
		grid_c.add_child(Ui.label(str(arr[0]).to_upper(), 9, Ui.MUTED))
		var val = Ui.label(str(arr[1]), 13, Ui.TEXT)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid_c.add_child(val)
	return panel


func _build_threat() -> Control:
	var panel = Ui.panel(12)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	panel.add_child(v)
	v.add_child(Ui.kicker(Loc.t("barracks.threat")))
	var next_wave = maxi(1, Save.best_wave + 1)
	var loc = Locations.get_loc("colosseum")
	var summ: Dictionary = Waves.summary(next_wave, loc)
	v.add_child(Ui.label(Loc.tf("barracks.threat.forecast", [Waves.roman(next_wave), Waves.title(next_wave)]), 13, Color("e08a6a")))
	v.add_child(Ui.label(Loc.tf("barracks.threat.enemies", [int(summ["enemies"]), 1]), 10, Ui.MUTED))
	v.add_child(Ui.label(Loc.tf("barracks.threat.scale", [int(round((float(summ["hp_scale"]) - 1.0) * 100.0)), int(round(float(summ["elite"]) * 100.0))]), 10, Ui.MUTED))
	var chips = HBoxContainer.new()
	chips.add_theme_constant_override("separation", 4)
	var traits: Array = summ["affixes"]
	if traits.is_empty():
		chips.add_child(Ui.badge("—", Color("221a12"), Ui.MUTED))
	for tid in traits:
		var td: Dictionary = Enemies.get_trait(str(tid))
		if td.is_empty():
			continue
		var col = Color(str(td["color"]))
		chips.add_child(Ui.badge(Loc.l(td["name"]), Color(col.r * 0.25, col.g * 0.25, col.b * 0.25, 1.0), col, 9))
	v.add_child(chips)
	return panel


## Collection meter: how much of the barracks is already earned.
func _build_progress() -> Control:
	var panel = Ui.panel(12)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	var total := 0
	var ceiling := 0
	for def in Upgrades.LIST:
		total += Save.level_of(str(def["id"]))
		ceiling += int(def["max_level"])
	var head = HBoxContainer.new()
	head.add_child(Ui.kicker(Loc.t("barracks.progress")))
	head.add_child(Ui.stretch(true, false))
	head.add_child(Ui.badge("%d/%d" % [total, maxi(ceiling, 1)], Color("241d15"), Ui.GOLD_DIM))
	v.add_child(head)
	var meter = Ui.bar(Ui.GOLD, 5)
	meter.max_value = 100.0
	meter.value = clampf(float(total) / float(maxi(ceiling, 1)), 0.0, 1.0) * 100.0
	v.add_child(meter)
	var rows = [
		[Loc.t("barracks.levels"), "%d" % total],
		[Loc.t("barracks.capacity"), "%d" % ceiling],
	]
	for row in rows:
		var arr: Array = row
		var line = HBoxContainer.new()
		line.add_child(Ui.label(str(arr[0]).to_upper(), 9, Ui.MUTED))
		line.add_child(Ui.stretch(true, false))
		line.add_child(Ui.label(str(arr[1]), 12, Ui.TEXT))
		v.add_child(line)
	# the talent tree has its own meter: rules learned, not levels bought
	var talent_row = HBoxContainer.new()
	talent_row.add_child(Ui.label(Loc.t("barracks.talents.studied").to_upper(), 9, Ui.MUTED))
	talent_row.add_child(Ui.stretch(true, false))
	var talent_line = "%d/%d" % [Save.talent_owned(), Talents.LIST.size()]
	talent_row.add_child(Ui.label(talent_line, 12, Ui.TEXT))
	v.add_child(talent_row)
	var talent_meter = Ui.bar(Color("c084fc"), 5)
	talent_meter.max_value = 100.0
	talent_meter.value = clampf(float(Save.talent_owned()) / float(maxi(Talents.LIST.size(), 1)), 0.0, 1.0) * 100.0
	v.add_child(talent_meter)
	v.add_child(Ui.wrapped(Loc.t("barracks.progress.hint"), 9, Ui.MUTED))
	return panel


func _build_filters() -> Control:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var specs = [
		["all", Loc.t("barracks.filter.all")],
		["offense", Loc.t("barracks.filter.offense")],
		["defense", Loc.t("barracks.filter.defense")],
		["utility", Loc.t("barracks.filter.utility")],
		["economy", Loc.t("barracks.filter.economy")],
		["legend", Loc.t("barracks.filter.legend")],
	]
	for spec in specs:
		var arr: Array = spec
		var key = str(arr[0])
		var b = Ui.button(str(arr[1]), 11)
		b.custom_minimum_size = Vector2(0, 30)
		if filter == key:
			Ui.style_toggle(b, true)
		b.pressed.connect(_on_filter.bind(key))
		row.add_child(b)
	row.add_child(Ui.stretch(true, false))
	var total = Ui.label("%s %d" % [Loc.t("barracks.laurels"), Save.laurels], 12, Ui.GOLD)
	row.add_child(total)
	return row


## The register switch: numbers on the left, rules on the right.
func _build_view_switch() -> Control:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var up = Ui.button(Loc.t("barracks.view.upgrades"), 11)
	up.custom_minimum_size = Vector2(0, 30)
	if view == "upgrades":
		Ui.style_toggle(up, true)
	up.pressed.connect(_on_view.bind("upgrades"))
	row.add_child(up)
	var tal = Ui.button(Loc.t("barracks.view.talents"), 11)
	tal.custom_minimum_size = Vector2(0, 30)
	if view == "talents":
		Ui.style_toggle(tal, true)
	tal.pressed.connect(_on_view.bind("talents"))
	row.add_child(tal)
	row.add_child(Ui.stretch(true, false))
	row.add_child(Ui.label(Loc.t("barracks.talents.studied").to_upper(), 9, Ui.MUTED))
	var counted = Ui.label("%d/%d" % [Save.talent_owned(), Talents.LIST.size()], 12, Ui.GOLD)
	row.add_child(counted)
	return row


## School chips: the four gladiator archetypes plus "all".
func _build_school_filters() -> Control:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var specs: Array = [["all", Loc.t("barracks.filter.all")]]
	for school in Talents.SCHOOLS:
		specs.append([str(school["id"]), Loc.l(school["name"])])
	for spec in specs:
		var arr: Array = spec
		var key = str(arr[0])
		var b = Ui.button(str(arr[1]), 11)
		b.custom_minimum_size = Vector2(0, 30)
		if filter == key:
			Ui.style_toggle(b, true)
		b.pressed.connect(_on_filter.bind(key))
		row.add_child(b)
	row.add_child(Ui.stretch(true, false))
	return row


## One section per school: name, latin motto, the studied counter and a 3-wide
## grid of cards. Keystones are gold, the legendary avatar is crimson.
func _build_talent_sections(content: Control) -> void:
	var intro = Ui.wrapped(Loc.t("barracks.talents.desc"), 10, Ui.MUTED)
	content.add_child(intro)
	for school in Talents.SCHOOLS:
		var sid = str(school["id"])
		if filter != "all" and filter != sid:
			continue
		var accent = Color(str(school["accent"]))
		var head = HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		head.add_child(Ui.label(Loc.l(school["name"]).to_upper(), 12, accent))
		head.add_child(Ui.label(str(school["latin"]).to_upper(), 9, Ui.MUTED))
		head.add_child(Ui.stretch(true, false))
		var studied = Save.talents_in_school(sid)
		var capacity = Talents.in_school(sid).size()
		head.add_child(Ui.label("%d/%d" % [studied, capacity], 10, accent))
		content.add_child(head)
		content.add_child(Ui.wrapped(Loc.l(school["tagline"]), 10, Ui.MUTED))
		var ranks: Array = Talents.in_school(sid)
		var g = GridContainer.new()
		# a two-talent school fills the row instead of leaving a hole
		g.columns = maxi(1, mini(3, ranks.size()))
		g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_theme_constant_override("h_separation", 8)
		g.add_theme_constant_override("v_separation", 8)
		content.add_child(g)
		for def in ranks:
			g.add_child(_build_talent(def))


## A talent card: icon, name, latin subtitle, the mechanical effect and the
## price in laurels. The frame is the rank of the talent — 1px accent for a
## common talent, 2px gold for a keystone, 3px crimson for the legendary one.
func _build_talent(def: Dictionary) -> PanelContainer:
	var id = str(def["id"])
	var level = Save.get_talent_level(id)
	var max_level = Talents.max_level_of(def)
	var accent = Talents.accent_of(def)
	var keystone = bool(def.get("is_keystone", false))
	var legend = bool(def.get("legend", false))
	var maxed = level >= max_level
	# Round 37: ключевой талант носит переливчатую золотую рамку, легендарный —
	# багровую, обычный — тихую стальную
	# у регистра талантов свой устав: ключевой — прежнее золото 2 px, легендарный —
	# прежний багрец 3 px, остальные — тихая стальная рамка семейства
	var cat := "utility"
	var tint := Color(0, 0, 0, 0)
	var tint_w := 0
	if keystone:
		cat = "legend"
		tint = TALENT_GOLD
		tint_w = 2
	# легендарный читается СИЛЬНЕЕ ключевого: легендарный кейстоун носит багрец,
	# а не золото, иначе самый дорогой талант регистра выглядит как обычный
	if legend:
		# тяжёлую форму карточки берём у легендарного семейства (переливчатый
		# ореол), а цвет — прежний багрец регистра
		cat = "legend"
		tint = TALENT_LEGEND
		tint_w = 3
	var built: Dictionary = CardFrames.card(cat, 8, tint, tint_w)
	var card: PanelContainer = built["frame"]
	var v: VBoxContainer = built["body"]
	card.custom_minimum_size = Vector2(0, 164)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.gui_input.connect(_on_talent_input.bind(id))
	var edge_tint = accent if level > 0 or maxed else accent.darkened(0.55)
	if keystone:
		edge_tint = TALENT_GOLD
	if legend:
		edge_tint = TALENT_LEGEND
	var edge = Ui.accent_strip(edge_tint)
	edge.custom_minimum_size = Vector2(0, 2)
	v.add_child(edge)

	var head = HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	# the illustration stays whole: STRETCH_KEEP_ASPECT_CENTERED, never cropped
	var plate_tex: Texture2D = Art.icon(str(def["icon"]))
	if plate_tex == null:
		plate_tex = Art.icon("special")
	if plate_tex != null:
		var face = Art.picture(plate_tex, Vector2(44, 44))
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		head.add_child(face)
	# Round 45 — серый знак семьи таланта рядом с рисунком: золото у ключевых и
	# легендарных, сталь у защитных, рубин у атакующих
	var pack_slot := "legend" if (keystone or legend) else _pack_slot_of(str(def.get("category", "")))
	var pack_pic: TextureRect = PackIcons.picture(pack_slot, 22)
	if pack_pic == null:
		pack_pic = PackIcons.picture("utility", 22)
	if pack_pic != null:
		pack_pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(pack_pic)
	var title_l = Ui.label(Loc.l(def["name"]), 14, accent)
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_l.clip_text = true
	title_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(title_l)
	if legend:
		head.add_child(Ui.badge(Loc.t("barracks.talents.legend"), Color("3a1010"), Color("ff9a8a"), 8))
	elif keystone:
		head.add_child(Ui.badge(Loc.t("barracks.talents.keystone"), Color("3a2c10"), TALENT_GOLD, 8))
	v.add_child(head)
	v.add_child(Ui.label(str(def["latin_subtitle"]).to_upper(), 9, Ui.MUTED))
	v.add_child(Ui.wrapped(Loc.l(def["effect"]), 10, Ui.TEXT))
	# Round 27: the numbers say what it does, this line says why it is worth the
	# laurels. It sits right under the rule — its own paragraph, not a footnote
	# pinned to the price — and the slack of the card falls between them.
	var voice := Loc.l(def.get("flavor", ""))
	if voice != "":
		v.add_child(Ui.wrapped(voice, 9, TALENT_VOICE))
	var slack := Control.new()
	slack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(slack)

	var foot = HBoxContainer.new()
	foot.add_theme_constant_override("separation", 4)
	foot.add_child(_pips(level, max_level, accent))
	foot.add_child(Ui.stretch(true, false))
	var gate_open: bool = Save.talent_gate_ok(id)
	if maxed:
		foot.add_child(Ui.label(Loc.t("barracks.max"), 10, Ui.GOLD))
	elif not gate_open:
		# Russian counts: 1 талант, 2–4 таланта, 5+ талантов
		var need: int = int(def.get("requires", 0))
		var gate_key := "barracks.talents.locked5"
		var tail: int = need % 10
		var hundred: int = need % 100
		if tail == 1 and hundred != 11:
			gate_key = "barracks.talents.locked1"
		elif tail >= 2 and tail <= 4 and (hundred < 12 or hundred > 14):
			gate_key = "barracks.talents.locked2"
		foot.add_child(Ui.label(Loc.tf(gate_key, [need]), 9, Ui.MUTED))
	else:
		var cost: int = Save.talent_cost(id)
		var affordable: bool = Save.laurels >= cost
		foot.add_child(Ui.label("%d" % cost, 12, Ui.GOLD if affordable else Color("7a6f60")))
		foot.add_child(Ui.label(Loc.t("menu.laurels_short"), 9, Ui.MUTED))
	v.add_child(foot)
	# рамку таланта не переливаем: её цвет — устав регистра, дышит только ореол
	CardFrames.animate(cat, card, false)
	return card


func _on_view(key: String) -> void:
	if view == key:
		return
	view = key
	filter = "all"
	SFXManager.play_ui("ui_economy", -10.0, 1.08)
	_build()


## Shot tool / smoke test hook: open the talent register directly.
func open_talents() -> void:
	view = "talents"
	filter = "all"
	_build()


func _on_talent_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Save.buy_talent(id):
			_build()
		else:
			SFXManager.play_ui("shield_block", -6.0, 0.9)


func _build_upgrade(def: Dictionary) -> PanelContainer:
	var id = str(def["id"])
	var level = Save.level_of(id)
	var max_level = int(def["max_level"])
	var accent = Upgrades.accent_of(def)
	var maxed = level >= max_level
	# Round 37: рамка идёт от категории улучшения — атака, защита, утилита,
	# экономика и легенда выглядят как разные вещи, а не как один шаблон
	var cat := CardFrames.category_of_upgrade(str(def.get("category", "")))
	var built: Dictionary = CardFrames.card(cat, 8)
	var card: PanelContainer = built["frame"]
	var v: VBoxContainer = built["body"]
	card.custom_minimum_size = Vector2(0, 118)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.gui_input.connect(_on_card_input.bind(id))
	var edge = Ui.accent_strip(accent if level > 0 or maxed else accent.darkened(0.55))
	edge.custom_minimum_size = Vector2(0, 2)
	v.add_child(edge)

	var head = HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	var plate_tex: Texture2D = Art.card_art(id)
	if plate_tex == null and FALLBACK_PLATES.has(id):
		plate_tex = Art.icon(str(FALLBACK_PLATES[id]))
	if plate_tex != null:
		head.add_child(Art.picture(plate_tex, Vector2(46, 46)))
	var title_l = Ui.label(Loc.l(def["name"]), 15, accent)
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_l.clip_text = true
	title_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(title_l)
	head.add_child(Ui.badge(_category_label(str(def["category"])), Color(accent.r * 0.2, accent.g * 0.2, accent.b * 0.2, 1.0), accent, 9))
	# Round 45: категория усиления — оружие/доспех/экономика — серой иконкой пака
	var cat_pic: TextureRect = PackIcons.picture(_pack_slot_of(str(def.get("category", ""))), 24)
	if cat_pic != null:
		cat_pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(cat_pic)
	v.add_child(head)
	CardFrames.animate(cat, card)
	v.add_child(Ui.label(str(def["latin"]).to_upper(), 9, Ui.MUTED))
	var effect = Ui.wrapped(Loc.l(def["effect"]), 10, Ui.TEXT)
	effect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(effect)

	var foot = HBoxContainer.new()
	foot.add_theme_constant_override("separation", 4)
	foot.add_child(_pips(level, max_level, accent))
	foot.add_child(Ui.stretch(true, false))
	if maxed:
		foot.add_child(Ui.label(Loc.t("barracks.max"), 10, Ui.GOLD))
	else:
		var cost = Save.cost_of(id)
		var affordable = Save.laurels >= cost
		foot.add_child(Ui.label("%d" % cost, 12, Ui.GOLD if affordable else Color("7a6f60")))
		foot.add_child(Ui.label(Loc.t("menu.laurels_short"), 9, Ui.MUTED))
	v.add_child(foot)
	return card


func _pips(level: int, max_level: int, accent: Color) -> Control:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	var i = 0
	while i < mini(max_level, 8):
		var pip = ColorRect.new()
		pip.custom_minimum_size = Vector2(10, 4)
		pip.color = accent if i < level else Color("2c251c")
		row.add_child(pip)
		i += 1
	if max_level > 8:
		row.add_child(Ui.label("%d/%d" % [level, max_level], 9, Ui.MUTED))
	return row


## Категория (усиление или школа таланта) → роль иконки в паке.
##   offense / sicarius / berserker — клинок и ярость (рубин);
##   defense / murmillo             — сегментный доспех (сталь);
##   economy / lanista              — денарий (золото);
##   legend                         — лавровый венец;
##   остальное                      — стрелка роста.
func _pack_slot_of(category: String) -> String:
	match category:
		"offense", "attack", "damage", "sicarius", "berserker":
			return "offense"
		"defense", "defence", "armor", "murmillo":
			return "defense"
		"economy", "money", "lanista":
			return "economy"
		"legend", "keystone":
			return "legend"
		_:
			return "utility"


func _category_label(cat: String) -> String:
	match cat:
		"offense":
			return Loc.t("barracks.filter.offense")
		"defense":
			return Loc.t("barracks.filter.defense")
		"utility":
			return Loc.t("barracks.filter.utility")
		"economy":
			return Loc.t("barracks.filter.economy")
		"legend":
			return Loc.t("barracks.filter.legend")
	return cat


func _on_card_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Save.buy(id):
			# покупка улучшения (звук экономики уже дал SaveManager)
			_build()
		else:
			SFXManager.play_ui("shield_block", -6.0, 0.9)


func _on_filter(key: String) -> void:
	filter = key
	SFXManager.play_ui("ui_economy", -10.0, 1.1)
	_build()


func _on_back() -> void:
	SFXManager.play_ui("ui_economy", -8.0)
	App.show_lobby()
