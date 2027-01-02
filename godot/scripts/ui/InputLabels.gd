extends RefCounted
## Round 48 — подписи управления под текущее устройство (плагин Input Helper).
##
## С раунда 53 ввод идёт через `Controls` (действия `InputMap`), но плашки
## по-прежнему передают токен (`Q`, `SHIFT`, `LMB`): здесь токен переводится в
## действие и в текущую привязку. Поэтому переназначенная клавиша сразу видна
## на HUD, а не только в панели управления. Input Helper используется по
## прямому назначению: определить, чем играют **сейчас**, и подписать этим
## клавиши — включая раскладку (на AZERTY/QWERTZ физическая W превращается в Z/A).
##
## Если у действия есть joypad-событие в `InputMap`, плашка покажет кнопку
## геймпада; пока привязок нет — остаётся клавиатурная, и HUD честно пишет,
## что геймпад виден, но не назначен.

## Мышиные «клавиши» проекта: у Input Helper это отдельные события, и на плашке
## остаётся привычное игроку короткое имя (в тексте подсказок Loc пишет «ЛКМ»).
const MOUSE_TOKENS := ["LMB", "RMB", "MMB"]
## Токен плашки → действие InputMap (если однажды появится привязка геймпада).
const ACTION_OF := {
	"LMB": "attack", "RMB": "block", "Q": "special", "F": "berserk",
	"G": "shove", "E": "ability_1", "R": "ability_2", "SHIFT": "dash",
	"ESC": "pause",
}


## Узел-автозагрузка Input Helper. `null`, если плагин почему-то не поднялся:
## подписи тогда просто останутся клавиатурными.
static func helper() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("InputHelper")


## Чем играют сейчас: значение, которое Input Helper держит у себя.
static func device() -> String:
	var h = helper()
	if h == null:
		return "keyboard"
	return str(h.get("device"))


## Геймпад/джойстик сейчас в руках?
static func is_pad() -> bool:
	return device() != "keyboard"


static func label(token: String) -> String:
	var key := token.strip_edges()
	if key.is_empty():
		return ""
	var upper := key.to_upper()
	if MOUSE_TOKENS.has(upper):
		return upper
	if is_pad():
		var pad := pad_label(upper)
		if pad != "":
			return pad
	return keyboard_label(key)


## Кнопка геймпада для действия, если привязка есть; иначе пустая строка.
static func pad_label(upper: String) -> String:
	var h = helper()
	if h == null:
		return ""
	if not ACTION_OF.has(upper):
		return ""
	var action := str(ACTION_OF[upper])
	if not InputMap.has_action(action):
		return ""
	var ev: InputEvent = h.get_joypad_input_for_action(action)
	if ev == null:
		return ""
	var text := str(h.get_label_for_input(ev))
	# «A Button» / «Right Trigger» — на плашке лишнее слово
	return text.replace(" Button", "").strip_edges()


## Клавиатурная подпись с поправкой на физическую раскладку. Переписываются
## только одиночные символы: «SHIFT», «ESC», «LMB» — это имена плашек, а не
## клавиши, и они обязаны остаться прежними.
## Round 53: сперва спрашиваем `Controls`, потому что привязку могли поменять.
## Токен без действия (`W`, `A`, `S`, `D` на плашках движения) остаётся как был.
static func keyboard_label(token: String) -> String:
	var upper := token.strip_edges().to_upper()
	if ACTION_OF.has(upper) and Controls != null and Controls.is_bound(str(ACTION_OF[upper])):
		return Controls.label(str(ACTION_OF[upper]))
	if token.strip_edges().length() != 1:
		return token
	var h = helper()
	var code := OS.find_keycode_from_string(token)
	if code != KEY_NONE and h != null:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		var text := str(h.get_label_for_input(ev)).strip_edges()
		if text != "":
			return text
	return token
