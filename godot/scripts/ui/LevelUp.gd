extends CanvasLayer
## Level-up draft: three boons, pick one, back to the sand.

const Ui = preload("res://scripts/ui/Ui.gd")
const Boons = preload("res://scripts/data/Boons.gd")

var arena = null
var root: Control
var choices: Array = []


func _ready() -> void:
	Music.play_state("SHOP")
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 30
	root = Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = Ui.theme()

	var dim = ColorRect.new()
	dim.color = Color(0.02, 0.015, 0.01, 0.78)
	root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel = Ui.panel(24)
	panel.custom_minimum_size = Vector2(820, 0)
	center.add_child(panel)
	var v = Ui.vbox(12)
	panel.add_child(v)

	var kick = Ui.kicker(Loc.t("level.kicker"))
	kick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(kick)
	var level_num = 1
	if arena != null and arena.run != null:
		level_num = int(arena.run.level)
	var title = Ui.big_title(Loc.tf("level.title", [level_num]), 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var desc = Ui.wrapped(Loc.t("level.desc"), 12, Ui.MUTED)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(desc)

	if arena != null and arena.run != null:
		choices = Boons.roll(arena.run.boons, str(arena.run.weapon_id), arena.run.abilities, 3)
	else:
		choices = []

	var row = Ui.hbox(12)
	v.add_child(row)
	if choices.is_empty():
		var empty = Ui.wrapped(Loc.t("level.max"), 14, Ui.GOLD)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(empty)
		var close = Ui.primary_button(Loc.t("pause.continue"), 16)
		close.pressed.connect(_close_only)
		v.add_child(close)
		return
	for choice in choices:
		row.add_child(_build_card(choice))


func _build_card(boon: Dictionary) -> PanelContainer:
	var accent = Color(str(boon.get("accent", "f0b64b")))
	var card = Ui.card(14, accent.darkened(0.35))
	card.custom_minimum_size = Vector2(250, 190)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var v = Ui.vbox(6)
	card.add_child(v)
	var strip = Ui.accent_strip(accent)
	strip.custom_minimum_size = Vector2(0, 3)
	v.add_child(strip)
	# Round 24: the card says what taking it AGAIN does — a rank for an owned
	# ability, a stack for a stat — so the draft reads as a build.
	var stacks := 0
	var max_stacks := int(boon.get("max", 1))
	if arena != null and arena.run != null:
		stacks = int((arena.run.boons as Dictionary).get(str(boon["id"]), 0))
	var title_line := Ui.label(Loc.l(boon["title"]), 17, accent)
	v.add_child(title_line)
	var rank_text := ""
	if max_stacks > 1:
		rank_text = "%d / %d" % [stacks + 1, max_stacks]
	if rank_text != "":
		var badge := Ui.label(rank_text, 11, Ui.MUTED)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.add_child(badge)
	var text = Ui.wrapped(Loc.l(boon["desc"]), 12, Ui.TEXT)
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(text)
	var kind = str(boon.get("kind", "stat"))
	var badge_text = "УСИЛЕНИЕ" if kind == "stat" else ("ОРУЖИЕ" if kind == "weapon" else "СПОСОБНОСТЬ")
	if Loc.lang == "en":
		badge_text = "BOON" if kind == "stat" else ("WEAPON" if kind == "weapon" else "ABILITY")
	v.add_child(Ui.label(badge_text, 10, Ui.MUTED))
	var take = Ui.button(Loc.t("level.choose"), 13, true)
	take.pressed.connect(_pick.bind(str(boon["id"])))
	v.add_child(take)
	card.gui_input.connect(_on_card_input.bind(str(boon["id"])))
	return card


func _on_card_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_pick(id)


func _pick(id: String) -> void:
	SFXManager.play_ui("ui_economy", -6.0, 1.0)
	if arena != null:
		if arena.run != null:
			arena.run.apply_boon(id)
		arena.close_level_up()


func _close_only() -> void:
	if arena != null:
		arena.close_level_up()
