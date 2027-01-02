extends VBoxContainer
## Round 53 — панель переназначения клавиш.
##
## Список действий берётся из `Controls.ACTIONS`, поэтому кнопка не может
## «забыть» действие: добавили строку в словарь — она появилась в панели.
##
## Как это работает глазами игрока:
##   1. нажать на плашку с клавишей — она гаснет и просит нажать клавишу;
##   2. нажать любую клавишу — привязка записывается в сейв сразу;
##   3. Esc или повторный клик — отмена, привязка остаётся прежней.
##
## Занятую клавишу панель не отбирает молча: `Controls.rebind()` меняет
## привязки местами, а если обмен невозможен — пишет ошибку строкой под списком.

signal changed

const Ui = preload("res://scripts/ui/Ui.gd")

## action -> Button с текущей подписью.
var rows: Dictionary = {}
## Какое действие сейчас ждёт клавишу ("" — никто).
var capturing: String = ""
var hint_label: Label = null
var error_label: Label = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_unhandled_input(true)
	build()


func build() -> void:
	for child in get_children():
		child.queue_free()
	rows.clear()
	add_theme_constant_override("separation", 6)
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 4)
	add_child(grid)
	for action_v in Controls.action_ids():
		var action := str(action_v)
		var title := Ui.label(Controls.title_of(action), 12, Ui.MUTED)
		title.custom_minimum_size = Vector2(230, 26)
		grid.add_child(title)
		var button = Ui.button(Controls.label(action), 12)
		button.custom_minimum_size = Vector2(150, 26)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.disabled = not Controls.is_rebindable(action)
		button.pressed.connect(_on_row_pressed.bind(action))
		grid.add_child(button)
		rows[action] = button
	hint_label = Ui.wrapped(Loc.t("pause.controls.hint"), 10, Ui.MUTED)
	add_child(hint_label)
	error_label = Ui.wrapped("", 10, Color("ff8a6a"))
	error_label.visible = false
	add_child(error_label)
	var footer = Ui.hbox(8)
	var reset_btn = Ui.button(Loc.t("pause.controls.reset"), 11)
	reset_btn.custom_minimum_size = Vector2(150, 28)
	reset_btn.pressed.connect(func() -> void:
		Controls.reset_to_defaults()
		cancel_capture()
		refresh())
	footer.add_child(reset_btn)
	add_child(footer)
	refresh()


## Плашка строки: первый клик начинает ловлю клавиши, второй — отменяет.
func _on_row_pressed(action: String) -> void:
	if capturing == action:
		cancel_capture()
		return
	begin_capture(action)


func begin_capture(action: String) -> void:
	if not Controls.is_rebindable(action):
		return
	capturing = action
	if rows.has(action):
		(rows[action] as Button).text = Loc.t("pause.controls.press")
	if error_label != null:
		error_label.visible = false


func cancel_capture() -> void:
	if capturing != "" and rows.has(capturing):
		(rows[capturing] as Button).text = Controls.label(capturing)
	capturing = ""


## Клавиша пришла: пишем привязку и обновляем подписи. Возвращает успех —
## проверкам нужен конкретный ответ, а не «вроде сработало».
func finish_capture(keycode: int) -> bool:
	if capturing == "":
		return false
	var action := capturing
	capturing = ""
	var ok: bool = Controls.rebind(action, keycode)
	if not ok:
		if error_label != null:
			error_label.text = Controls.last_error
			error_label.visible = Controls.last_error != ""
		refresh()
		return false
	refresh()
	if hint_label != null:
		hint_label.text = Loc.t("pause.controls.hint")
	changed.emit()
	return true


func refresh() -> void:
	for action_v in rows.keys():
		var action := str(action_v)
		var button: Button = rows[action]
		if action == capturing:
			button.text = Loc.t("pause.controls.press")
		else:
			button.text = Controls.label(action)


func _unhandled_key_input(event: InputEvent) -> void:
	if capturing == "":
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_ESCAPE:
		cancel_capture()
		get_viewport().set_input_as_handled()
		return
	finish_capture(int(key.physical_keycode))
	get_viewport().set_input_as_handled()
