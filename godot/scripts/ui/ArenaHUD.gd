extends CanvasLayer
## In-arena HUD: wave state, health, glory, denarii, fury, crowd, contract,
## ability bar, banner and the damage vignette.

const PackIcons = preload("res://scripts/ui/PackIcons.gd")
const Ui = preload("res://scripts/ui/Ui.gd")
const Art = preload("res://scripts/ui/UiArt.gd")
const Arsenal = preload("res://scripts/data/Arsenal.gd")
const Waves = preload("res://scripts/data/Waves.gd")
## Round 34: слот панели способностей — отдельная сцена, а не код в HUD.
const AbilitySlotScene = preload("res://scenes/ui/AbilitySlot.tscn")
const Slot = preload("res://scripts/ui/AbilitySlot.gd")
## Round 48 — плашки управления под текущее устройство (плагин Input Helper).
const InputLabels = preload("res://scripts/ui/InputLabels.gd")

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
## Round 48 — Input Helper: чем играют сейчас, и перерисовка подсказок при
## смене устройства (клавиатура ↔ геймпад).
var device_badge: Label = null
var device: String = "keyboard"
var _tutorial_tokens: Array = []
## Round 42 — панель учебного полигона: шаг, подсказка и подсвеченные клавиши.
var tutorial_box: PanelContainer
var tutorial_kicker: Label
var tutorial_title: Label
var tutorial_hint: Label
var tutorial_keys: HBoxContainer
var tutorial_progress: Label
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
	_build_tutorial()
	_setup_contract()
	_watch_input_device()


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
	# Round 45 — денарий и лавры получили иконки пака; серые картинки красятся
	# золотом, поэтому кошелёк читается одним взглядом
	_chip_icon(coin_row, "denarii", 15)
	money_label = Ui.label("0", 13, Color("fbbf24"))
	money_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin_row.add_child(money_label)
	money_row.add_child(coin_chip)

	var ally_chip = _purse_chip()
	var ally_row := ally_chip.get_child(0) as HBoxContainer
	_chip_icon(ally_row, "friends", 13)
	allies_label = Ui.label("", 11, Ui.MUTED)
	allies_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ally_row.add_child(allies_label)
	money_row.add_child(ally_chip)
	money_row.add_child(Ui.stretch(true, false))
	v.add_child(money_row)

	var laurel_row = Ui.hbox(5)
	laurel_row.add_child(Ui.stretch(true, false))
	_chip_icon(laurel_row, "laurels", 14)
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


## Иконка пака в чипе кошелька: маленькая, по центру строки, без мыши.
func _chip_icon(row: HBoxContainer, slot_id: String, side: int) -> void:
	var pic: TextureRect = PackIcons.picture(slot_id, side)
	if pic == null:
		return
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pic)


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
	device_badge = Ui.label(Loc.t("hud.device.keyboard"), 10, Color("9a8f7d"))
	head.add_child(device_badge)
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
const SLOT_SIDE := 68
const SLOT_INSET := 4
## Длинные описания живут в тултипе: на слоте 68 px помещается только клавиша,
## иконка и таймер, а «Круговой шквал 360°, режущий всех вокруг» — нет.
## Round 35 — иконка Q-слота на каждый спецудар. Слот больше не «висит» на
## одном рисунке: взял лабрис — увидел вихрь, взял трезубец — увидел сеть.
const SPECIAL_ICONS := {
	"hook_rend": "backstab",
	"lance_charge": "dash",
	"net_catch": "net",
	"hangman_whirl": "special",
	"seismic_slam": "shove",
	"uppercut": "attack",
	"legion_thrust": "counterattack",
	"shield_bash": "block",
	"whirl_edge": "special",
	"spear_sweep": "counterattack",
	"blade_flurry": "attack",
	"quake_slam": "shove",
	"reaper_sweep": "special",
}

const ABILITY_ICONS_BY_ID := {
	"whirlwind": "special",
	"war_cry": "rage_jump",
	"seismic_slam": "shove",
	"pilum_volley": "throw",
	"testudo": "block",
	"bloodthirst": "revive",
	"sand_blast": "net",
	"greek_fire": "throw",
	"rally_conscripts": "allies",
}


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
	# Round 45 — пятый элемент: роль иконки в паке `ancient_rome`. Серая
	# картинка красится палитрой слота (рубин/сталь/золото), а если пака нет —
	# HUD берёт прежний атлас, поэтому игра не зависит от наличия файлов.
	var specs = [
		["LMB", Loc.t("hud.attack"), Ui.GOLD, "attack", "attack"],
		["RMB", Loc.t("hud.parry"), Ui.BLUE, "block", "block"],
		["SHIFT", "РЫВОК" if Loc.lang == "ru" else "DASH", Ui.MUTED, "dash", "dash"],
		["Q", Loc.t("hud.special"), Color("ffb066"), "special", "special"],
		["E", "-", Ui.PURPLE, "", "ability"],
		["R", "-", Ui.PURPLE, "", "ability"],
		["F", Loc.t("hud.berserk"), Ui.RED, "berserk", "berserk"],
		["G", Loc.t("hud.shove"), Color("c9986a"), "shove", "shove"],
	]
	for spec in specs:
		row.add_child(_ability_square(spec))
	return center


## Round 34 — слот панели: переиспользуемая сцена `AbilitySlot.tscn`.
## HUD только передаёт ключ, иконку, акцент и тултип; слои (подложка, иконка,
## радиальные «часики», таймер, бейдж, вспышка) живут в самой сцене.
func _ability_square(spec: Array) -> AbilitySlot:
	var key_text := str(spec[0])
	var title := str(spec[1])
	var accent_c: Color = spec[2]
	var icon_name := str(spec[3])
	var slot_id := str(spec[4]) if spec.size() > 4 else ""
	var slot: AbilitySlot = AbilitySlotScene.instantiate()
	var icon: Texture2D = null
	var tint: Color = Color.WHITE
	if slot_id != "":
		icon = PackIcons.texture(slot_id)
		if icon != null:
			tint = PackIcons.tint(slot_id)
	if icon == null and icon_name != "":
		var prepared: TextureRect = Art.icon_picture(icon_name, SLOT_SIDE - SLOT_INSET * 2)
		if prepared != null:
			icon = prepared.texture
			# временный TextureRect нужен только ради текстуры — узел не в дереве
			prepared.free()
	var tip := "%s — %s" % [key_text, title]
	slot.setup(key_text, title, icon, accent_c, tip, tint)
	slot.tooltip_text = tip
	slot_labels.append({
		"key": key_text, "title": title, "cl": slot, "slot": slot,
		"icon_name": icon_name, "icon_slot": slot_id, "ready": true,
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


## Round 42 — верхняя по центру карточка шага: «ШАГ 3 ИЗ 7», название
## механики, одна короткая строка подсказки и клавиши, которые нужно нажать.
## Клавиша подсвечивается золотом — это и есть «подсказка с подсветкой».
func _build_tutorial() -> void:
	tutorial_box = Ui.panel(12)
	tutorial_box.name = "TutorialHint"
	tutorial_box.anchor_left = 0.5
	tutorial_box.anchor_right = 0.5
	tutorial_box.anchor_top = 0.012
	tutorial_box.anchor_bottom = 0.012
	tutorial_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tutorial_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	tutorial_box.custom_minimum_size = Vector2(600, 0)
	tutorial_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tutorial_box)
	var v = Ui.vbox(6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tutorial_box.add_child(v)
	var row = Ui.hbox(10)
	tutorial_kicker = Ui.kicker(Loc.t("tutorial.kicker"))
	row.add_child(tutorial_kicker)
	row.add_child(Ui.stretch(true, false))
	tutorial_progress = Ui.label("1 / 7", 12, Ui.GOLD)
	if Ui.font_bold() != null:
		tutorial_progress.add_theme_font_override("font", Ui.font_bold())
	row.add_child(tutorial_progress)
	v.add_child(row)
	v.add_child(Ui.accent_strip(Ui.GOLD))
	tutorial_title = Ui.label("", 20, Ui.GOLD)
	if Ui.font_bold() != null:
		tutorial_title.add_theme_font_override("font", Ui.font_bold())
	v.add_child(tutorial_title)
	tutorial_hint = Ui.wrapped("", 14, Ui.TEXT)
	tutorial_hint.custom_minimum_size = Vector2(560, 0)
	v.add_child(tutorial_hint)
	tutorial_keys = Ui.hbox(6)
	tutorial_keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(tutorial_keys)
	tutorial_box.visible = false


## Показать шаг. `keys` — клавиши механики, `progress` — «2 / 3» внутри шага.
func tutorial_show(index: int, total: int, title: String, hint: String,
		keys: Array, progress: String) -> void:
	if tutorial_box == null:
		return
	tutorial_box.visible = true
	if tutorial_kicker != null:
		tutorial_kicker.text = Loc.tf("tutorial.kicker", [index, total]).to_upper()
	if tutorial_title != null:
		tutorial_title.text = title.to_upper()
	if tutorial_hint != null:
		tutorial_hint.text = hint
	if tutorial_progress != null:
		tutorial_progress.text = str(progress)
	_tutorial_tokens = keys.duplicate()
	if tutorial_keys != null:
		_refresh_tutorial_keys()


func tutorial_hide() -> void:
	if tutorial_box != null:
		tutorial_box.visible = false


## Round 48 — подписки на смену устройства: Input Helper сообщает её сам,
## HUD только перерисовывает плашки и бейдж.
func _watch_input_device() -> void:
	device = InputLabels.device()
	var helper = InputLabels.helper()
	if helper != null and helper.has_signal("device_changed") \
			and not helper.device_changed.is_connected(_on_device_changed):
		helper.device_changed.connect(_on_device_changed)
	_on_device_changed(device, 0)


func _on_device_changed(next_device: String, _index: int) -> void:
	device = next_device
	if device_badge != null:
		# ключи перевода берутся здесь, а не в статическом хелпере: аудит
		# ищет именно прямой вызов Loc.t в коде
		device_badge.text = Loc.t("hud.device.pad") if InputLabels.is_pad() \
			else Loc.t("hud.device.keyboard")
		device_badge.modulate = Color("b98cff") if InputLabels.is_pad() else Color("9a8f7d")
	_refresh_tutorial_keys()
	for s in slot_labels:
		var slot = s.get("cl", null)
		if slot != null and slot.has_method("refresh_prompt"):
			slot.refresh_prompt()


func _refresh_tutorial_keys() -> void:
	if tutorial_keys == null:
		return
	for child in tutorial_keys.get_children():
		tutorial_keys.remove_child(child)
		child.queue_free()
	for k in _tutorial_tokens:
		tutorial_keys.add_child(_key_chip(str(k)))


## Клавиша-плашка: тёмная подложка, золотая кромка, жирный золотой символ.
func _key_chip(key: String) -> Control:
	var p = PanelContainer.new()
	p.name = "Key_" + key
	var st := Ui.sb(Color("241a11"), Ui.GOLD, 2, 5)
	st.content_margin_left = 9
	st.content_margin_right = 9
	st.content_margin_top = 3
	st.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", st)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l = Ui.label(InputLabels.label(key), 13, Ui.GOLD)
	if Ui.font_bold() != null:
		l.add_theme_font_override("font", Ui.font_bold())
	p.add_child(l)
	return p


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
			# Round 42: счётчик «12 убийств» заменён живым прогрессом шагов
			var tut = arena.tutorial
			if tut != null:
				status_label.text = Loc.tf("tutorial.progress", [tut.index + 1, tut.total()])
			else:
				status_label.text = Loc.t("tutorial.title")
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


## Round 34 — ведёт восемь слотов. Все откаты приходят одним снимком из
## контроллера (`cooldown_snapshot()`), поэтому HUD не знает, откуда взялось
## число: он только передаёт `(time_left, max_cooldown)` в слот, а тот сам
## рисует «часики», формат таймера и вспышку готовности.
## Round 37 — слот Q обязан переодеться в тот же кадр, что и оружие: имя,
## иконка, цвет, подсказка и откат. Кэш строки сбрасывается, и следующий
## `_update_slots` собирает слот заново.
func refresh_q_slot() -> void:
	for s in slot_labels:
		if str(s.get("key", "")) == "Q":
			s["icon_name"] = ""
			s["special_id"] = ""


func _update_slots(run, player, _director) -> void:
	if run == null:
		return
	var snapshot: Dictionary = {}
	if player != null and is_instance_valid(player) and player.has_method("cooldown_snapshot"):
		snapshot = player.cooldown_snapshot()
	var i = 0
	while i < slot_labels.size():
		var s: Dictionary = slot_labels[i]
		var key = str(s["key"])
		var title = str(s["title"])
		var slot: AbilitySlot = s["slot"]
		# слоты E и R живут на драфте: имя, иконка и описание приходят из Arsen.
		var ability_id := ""
		var q_special: Dictionary = {}
		if key == "Q":
			# Round 35: Q — это спецудар ТЕКУЩЕГО оружия. Сменил оружие в
			# забеге — слот сам переоденется: имя, иконка, цвет, подсказка.
			q_special = run.special()
			var sp_id := str(q_special.get("id", ""))
			var sp_name := str(Loc.l(q_special.get("name", {})))
			if sp_name != "":
				title = sp_name
			var q_icon := str(SPECIAL_ICONS.get(sp_id, "special"))
			if str(s.get("icon_name", "")) != q_icon or str(s.get("special_id", "")) != sp_id:
				var q_prep: TextureRect = Art.icon_picture(q_icon, SLOT_SIDE - SLOT_INSET * 2)
				var q_tex: Texture2D = null
				if q_prep != null:
					q_tex = q_prep.texture
					q_prep.free()
				var q_accent := Color(str(q_special.get("ring", "ffb066")))
				# Round 45: серый пак знает спецудары по имени, и это главный
				# путь; атлас остаётся фолбэком
				var q_pack: Texture2D = PackIcons.special_texture(sp_id)
				var q_tint: Color = PackIcons.special_tint(sp_id)
				if q_pack != null:
					q_tex = q_pack
				else:
					q_tint = Color.WHITE
				slot.setup(key, title, q_tex, q_accent,
					_slot_tip(key, title, "", q_special), q_tint)
				s["icon_name"] = q_icon
				s["special_id"] = sp_id
		if key == "E" and run.abilities.size() > 0:
			ability_id = str(run.abilities[0])
		elif key == "R" and run.abilities.size() > 1:
			ability_id = str(run.abilities[1])
		if ability_id != "":
			title = Arsenal.ability_name(ability_id)
			var icon_name := str(ABILITY_ICONS_BY_ID.get(ability_id, "special"))
			if str(s.get("icon_name", "")) != icon_name:
				var prepared: TextureRect = Art.icon_picture(icon_name, SLOT_SIDE - SLOT_INSET * 2)
				var icon_tex: Texture2D = null
				if prepared != null:
					icon_tex = prepared.texture
					prepared.free()
				slot.setup(key, title, icon_tex, Color("b98cff"), _slot_tip(key, title, ability_id))
				s["icon_name"] = icon_name
		var entry: Dictionary = snapshot.get(key, {})
		var left: float = float(entry.get("left", 0.0))
		var total: float = float(entry.get("max", 1.0))
		var locked: bool = bool(entry.get("locked", false))
		if locked:
			# слот без выбранной способности: пустая плашка и подпись «заблокировано»
			slot.set_locked()
			slot.tooltip_text = "%s — %s" % [key, Loc.t("hud.slot_locked")]
			s["title"] = title
			s["ready"] = false
			i += 1
			continue
		if key == "F" and entry.has("charge"):
			slot.update_charge(float(entry["charge"]), total)
		else:
			slot.update_cooldown(left, total)
		slot.tooltip_text = _slot_tip(key, title, ability_id, q_special)
		if key == "F":
			# Берсерк копится яростью: тултип показывает, сколько уже набрано
			slot.tooltip_text += "\n" + Loc.tf("hud.charge",
				["%d" % roundi(float(entry.get("charge", 0.0)) * 100.0)])
		s["title"] = title
		s["ready"] = bool(slot.is_ready())
		i += 1


## Тултип слота: клавиша, название, длинное описание способности и подсказка
## о состоянии. Всё длинное живёт здесь, а не на 68-пиксельной иконке.
func _slot_tip(key: String, title: String, ability_id: String,
		special: Dictionary = {}) -> String:
	var tip := "%s — %s" % [key, title]
	if not special.is_empty():
		var sp_desc := str(Loc.l(special.get("desc", {})))
		if sp_desc != "":
			tip += "\n" + sp_desc
		if special.has("cooldown"):
			tip += "\n" + Loc.tf("hud.cooldown", ["%.0f" % float(special["cooldown"])])
	if ability_id != "":
		var ab: Dictionary = Arsenal.get_ability(ability_id)
		var desc := str(Loc.l(ab.get("desc", "")))
		if desc != "":
			tip += "\n" + desc
		if ab.has("cooldown"):
			tip += "\n" + Loc.tf("hud.cooldown", ["%.0f" % float(ab["cooldown"])])
	return tip


## Round 42 — в обучении нижней строки больше нет: подсказки ведёт режиссёр
## шагов (`TutorialDirector` → `tutorial_show`), и он же знает, что уже сделано.
## Счётчик «убей 12 врагов» из обучения удалён целиком.
func _update_hints(run) -> void:
	hint_label.modulate = Color(1, 1, 1, 0)
