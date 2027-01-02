extends Node
## Round 53 — управление стало данными, а не константами в коде.
##
## До этого раунда бой читал клавиши напрямую: `Input.is_key_pressed(KEY_Q)` и
## `Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)` в `GladiatorController`.
## Из-за этого игрок не мог переназначить ни одну кнопку, а HUD не знал, какую
## клавишу рисовать, — подписи были зашиты строками.
##
## Теперь есть один словарь (`ACTIONS`): из него при старте собирается
## `InputMap`, он же рисует подписи, он же пишется в сейв. Менять привязку —
## это `rebind()`, а не правка кода; сброс — `reset_to_defaults()`.
##
## Правила, которые важно не потерять:
##   * ввод читается ТОЛЬКО через `down()`/`just()` — тогда переназначение
##     действительно работает, а не «работает в меню»;
##   * у действия может быть несколько клавиш (движение — WASD и стрелки,
##     рывок — Shift и пробел); `rebind()` меняет первую и оставляет остальные;
##   * занятую клавишу действия не отбирают молча: привязки меняются местами,
##     чтобы игрок не остался без удара;
##   * сейв хранит только отличия от умолчаний, поэтому смена умолчаний в
##     будущем не ломает чужие настройки.

const SETTING := "controls"

## Порядок важен: он же порядок строк в панели управления.
## `keys` — умолчания, `mouse` — мышиные кнопки (их переназначить нельзя).
const ACTIONS := [
	{"id": "move_up", "title": "pause.controls.move_up", "keys": [KEY_W, KEY_UP]},
	{"id": "move_down", "title": "pause.controls.move_down", "keys": [KEY_S, KEY_DOWN]},
	{"id": "move_left", "title": "pause.controls.move_left", "keys": [KEY_A, KEY_LEFT]},
	{"id": "move_right", "title": "pause.controls.move_right", "keys": [KEY_D, KEY_RIGHT]},
	{"id": "attack", "title": "pause.controls.attack", "mouse": [MOUSE_BUTTON_LEFT]},
	{"id": "block", "title": "pause.controls.block", "mouse": [MOUSE_BUTTON_RIGHT]},
	{"id": "dash", "title": "pause.controls.dash", "keys": [KEY_SHIFT, KEY_SPACE]},
	{"id": "special", "title": "pause.controls.special", "keys": [KEY_Q]},
	{"id": "ability_1", "title": "pause.controls.ability_1", "keys": [KEY_E]},
	{"id": "ability_2", "title": "pause.controls.ability_2", "keys": [KEY_R]},
	{"id": "berserk", "title": "pause.controls.berserk", "keys": [KEY_F]},
	{"id": "shove", "title": "pause.controls.shove", "keys": [KEY_G]},
	{"id": "pause", "title": "pause.controls.pause", "keys": [KEY_ESCAPE], "fixed": true},
]

## Последняя ошибка для панели: конфликт, который не удалось решить.
var last_error: String = ""

var _ids: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for spec in ACTIONS:
		_ids.append(str(spec["id"]))
		_ensure_action(spec)
	_apply_saved()


# ------------------------------------------------------------------ чтение

## Действие держится прямо сейчас.
func down(action: String) -> bool:
	if not InputMap.has_action(action):
		return false
	return Input.is_action_pressed(action)


## Действие нажато в этом кадре.
func just(action: String) -> bool:
	if not InputMap.has_action(action):
		return false
	return Input.is_action_just_pressed(action)


func action_ids() -> Array:
	return _ids.duplicate()


func spec_of(action: String) -> Dictionary:
	for spec in ACTIONS:
		if str(spec["id"]) == action:
			return spec
	return {}


func is_rebindable(action: String) -> bool:
	var spec := spec_of(action)
	return not spec.is_empty() and not bool(spec.get("fixed", false)) and spec.has("keys")


func title_of(action: String) -> String:
	var spec := spec_of(action)
	if spec.is_empty():
		return action
	return Loc.t(str(spec["title"]))


## Клавиши действия в порядке привязки: первая — основная.
func keycodes(action: String) -> Array:
	var out: Array = []
	if not InputMap.has_action(action):
		return out
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			out.append(int((ev as InputEventKey).physical_keycode))
		elif ev is InputEventMouseButton:
			out.append(-int((ev as InputEventMouseButton).button_index) - 1)
	return out


## Мышиные кнопки действия (удара и щита) — их показываем как «ЛКМ»/«ПКМ».
func mouse_buttons(action: String) -> Array:
	var out: Array = []
	if not InputMap.has_action(action):
		return out
	for ev in InputMap.action_get_events(action):
		if ev is InputEventMouseButton:
			out.append(int((ev as InputEventMouseButton).button_index))
	return out


## Подпись для HUD и панели: «W», «SHIFT», «ЛКМ». Мышь важнее клавиши: если у
## действия есть кнопка мыши, игрок ждёт именно её.
func label(action: String) -> String:
	var buttons := mouse_buttons(action)
	if not buttons.is_empty():
		match int(buttons[0]):
			MOUSE_BUTTON_LEFT:
				return "ЛКМ" if Loc.lang == "ru" else "LMB"
			MOUSE_BUTTON_RIGHT:
				return "ПКМ" if Loc.lang == "ru" else "RMB"
			MOUSE_BUTTON_MIDDLE:
				return "СКМ" if Loc.lang == "ru" else "MMB"
	var keys := keycodes(action)
	if keys.is_empty():
		return "—"
	return key_name(int(keys[0]))


## Имя физической клавиши так, как его ждёт игрок: «W», «SHIFT», «ПРОБЕЛ».
func key_name(keycode: int) -> String:
	if keycode < 0:
		return "—"
	var text := OS.get_keycode_string(keycode)
	if text == "":
		return "—"
	if text == "Space":
		return "ПРОБЕЛ" if Loc.lang == "ru" else "SPACE"
	if text == "Escape":
		return "ESC"
	return text.to_upper()


## Есть ли у действия хоть одна привязка.
func is_bound(action: String) -> bool:
	return not keycodes(action).is_empty() or not mouse_buttons(action).is_empty()


## Действия, у которых сейчас та же клавиша.
func actions_using(keycode: int, except_action: String = "") -> Array:
	var out: Array = []
	for id in _ids:
		if str(id) == except_action or not is_rebindable(str(id)):
			continue
		if keycodes(str(id)).has(keycode):
			out.append(str(id))
	return out


## Отличается ли текущая раскладка от умолчаний.
func is_custom() -> bool:
	var saved: Dictionary = Save.get_setting(SETTING, {})
	return not saved.is_empty()


# ------------------------------------------------------------------ запись

## Переназначить основную клавишу действия. Занятую клавишу не отбираем молча:
## действие-владелец получает нашу прежнюю клавишу (обмен), иначе игрок
## остался бы без удара или рывка.
func rebind(action: String, keycode: int) -> bool:
	last_error = ""
	if keycode <= 0:
		last_error = Loc.t("pause.controls.error.key")
		return false
	if not is_rebindable(action):
		last_error = Loc.t("pause.controls.error.fixed")
		return false
	var previous := keycodes(action)
	var prev_key: int = int(previous[0]) if previous.size() > 0 else 0
	# Клавиша занята другим действием — меняемся, а не выкидываем.
	for other in actions_using(keycode, action):
		if prev_key <= 0:
			# у нас нечего отдать: вторую привязку к одной клавише не ставим
			last_error = Loc.tf("pause.controls.error.taken", [Loc.t(str(spec_of(str(other))["title"]))])
			return false
		_set_keys(str(other), prev_key, keycodes(str(other)).slice(1))
	_set_keys(action, keycode, previous.slice(1))
	_save()
	return true


## Сброс к умолчаниям: из сейва уходит весь раздел.
func reset_to_defaults() -> void:
	last_error = ""
	Save.set_setting(SETTING, {})
	for spec in ACTIONS:
		_ensure_action(spec, true)


func _set_keys(action: String, primary: int, rest: Array) -> void:
	InputMap.action_erase_events(action)
	var ev_key := InputEventKey.new()
	ev_key.physical_keycode = primary
	InputMap.action_add_event(action, ev_key)
	for extra in rest:
		var code := int(extra)
		if code <= 0 or code == primary:
			continue
		var ev_more := InputEventKey.new()
		ev_more.physical_keycode = code
		InputMap.action_add_event(action, ev_more)


func _ensure_action(spec: Dictionary, force_defaults: bool = false) -> void:
	var id := str(spec["id"])
	if not InputMap.has_action(id):
		InputMap.add_action(id, 0.2)
	if force_defaults:
		InputMap.action_erase_events(id)
	if force_defaults or InputMap.action_get_events(id).is_empty():
		for button in spec.get("mouse", []):
			var ev_mouse := InputEventMouseButton.new()
			ev_mouse.button_index = int(button)
			InputMap.action_add_event(id, ev_mouse)
		for code in spec.get("keys", []):
			var ev_key := InputEventKey.new()
			ev_key.physical_keycode = int(code)
			InputMap.action_add_event(id, ev_key)


## Сейв хранит только отличия от умолчаний: {action: [клавиши]}.
func _save() -> void:
	var out: Dictionary = {}
	for spec in ACTIONS:
		var id := str(spec["id"])
		if not is_rebindable(id):
			continue
		var defaults: Array = []
		for code in spec.get("keys", []):
			defaults.append(int(code))
		var now := keycodes(id)
		if now.size() != defaults.size():
			out[id] = now
			continue
		for i in now.size():
			if int(now[i]) != int(defaults[i]):
				out[id] = now
				break
	Save.set_setting(SETTING, out)


func _apply_saved() -> void:
	var saved_v: Variant = Save.get_setting(SETTING, {})
	if typeof(saved_v) != TYPE_DICTIONARY:
		return
	var saved: Dictionary = saved_v
	for id in saved.keys():
		var action := str(id)
		if not is_rebindable(action):
			continue
		var codes: Array = saved[id]
		if codes.is_empty():
			continue
		var rest: Array = codes.slice(1)
		_set_keys(action, int(codes[0]), rest)
