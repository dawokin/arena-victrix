extends Node
## Round 43 — служебные клавиши сборки.
##
## **F9** — контент-аудит: полный отчёт в консоль и панель поверх текущего
## экрана (лобби, казармы, арена, пауза — неважно). Повторное F9 закрывает
## панель. Инструмент живёт в релизной сборке намеренно: он не трогает игру,
## пока его не позвали, и им же можно проверить установленную копию.
##
## Аудит двухслойный (см. `scripts/dev/ContentAudit.gd`): таблицы и переводы
## проверяются всегда, исходники `.gd` — только если они есть рядом, поэтому в
## экспортированной игре панель просто пишет «исходники не читались».

const ContentAudit = preload("res://scripts/dev/ContentAudit.gd")
const Ui = preload("res://scripts/ui/Ui.gd")

const PANEL_LAYER := 96
const PANEL_WIDTH := 660.0
const PANEL_HEIGHT := 470.0

## Round 48 — отладочный слой арены (Debug Draw 3D) по **F3**. Флаг живёт здесь,
## потому что DevTools — единственный узел, который видит ввод всегда, а рисует
## уже сама арена своим `DebugOverlay`.
signal debug_draw_toggled(on: bool)

var debug_draw_enabled: bool = false

var last_report: Dictionary = {}
var panel: PanelContainer = null
var body: RichTextLabel = null
var kicker: Label = null

var _layer: CanvasLayer = null
var _built := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	name = "DevTools"


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_F3:
		# F3 — только в сборке разработчика: релиз не получает отладочную
		# геометрию даже по нажатию
		if not OS.is_debug_build():
			return
		toggle_debug_draw()
		get_viewport().set_input_as_handled()
		return
	if key.keycode != KEY_F9:
		return
	toggle_audit()
	get_viewport().set_input_as_handled()


## Переключить отладочный слой. Возвращает новое состояние — на нём стоит
## автотест.
func toggle_debug_draw() -> bool:
	debug_draw_enabled = not debug_draw_enabled
	debug_draw_toggled.emit(debug_draw_enabled)
	return debug_draw_enabled


## Прогнать аудит и показать (или спрятать) панель. Возвращает отчёт — на нём
## же держится автотест.
func toggle_audit() -> Dictionary:
	if panel != null and panel.visible:
		panel.visible = false
		return last_report
	last_report = ContentAudit.run(true)
	_ensure_panel()
	panel.visible = true
	if body != null:
		body.text = ContentAudit.format_text(last_report, false)
	if kicker != null:
		kicker.text = "%s · F9" % ContentAudit.headline(last_report)
	print("--- content audit (F9) ---")
	print(ContentAudit.format_text(last_report, true))
	return last_report


func panel_open() -> bool:
	return panel != null and panel.visible


func panel_text() -> String:
	return "" if body == null else str(body.text)


func _ensure_panel() -> void:
	if _built:
		return
	_built = true
	_layer = CanvasLayer.new()
	_layer.name = "DevLayer"
	_layer.layer = PANEL_LAYER
	add_child(_layer)
	var margin := MarginContainer.new()
	margin.name = "AuditMargin"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.anchor_left = 1.0
	margin.anchor_right = 1.0
	margin.offset_left = -PANEL_WIDTH - 18.0
	margin.offset_right = -18.0
	margin.offset_top = 18.0
	margin.offset_bottom = PANEL_HEIGHT + 18.0
	_layer.add_child(margin)
	panel = PanelContainer.new()
	panel.name = "AuditPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := Ui.sb(Color("14100c"), Ui.GOLD, 2, 6)
	st.content_margin_left = 14
	st.content_margin_right = 14
	st.content_margin_top = 12
	st.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", st)
	margin.add_child(panel)
	var box := Ui.vbox(6)
	panel.add_child(box)
	kicker = Ui.kicker("АУДИТ КОНТЕНТА · F9")
	box.add_child(kicker)
	var rule := Ui.hline()
	box.add_child(rule)
	body = RichTextLabel.new()
	body.name = "AuditBody"
	body.bbcode_enabled = false
	body.scroll_active = true
	body.fit_content = false
	body.selection_enabled = true
	body.custom_minimum_size = Vector2(PANEL_WIDTH - 40.0, PANEL_HEIGHT - 70.0)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_font_size_override("normal_font_size", 12)
	body.add_theme_color_override("default_color", Ui.TEXT)
	var f := Ui.font_regular()
	if f != null:
		body.add_theme_font_override("normal_font", f)
	box.add_child(body)
	var hint := Ui.label("F9 — закрыть · полный список в консоли", 11, Ui.MUTED)
	box.add_child(hint)
	panel.visible = false
