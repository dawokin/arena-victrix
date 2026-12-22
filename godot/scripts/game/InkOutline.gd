extends CanvasLayer
## Round 37 — ЧЕРНИЛЬНЫЙ КОНТУР.
##
## Один полноэкранный проход поверх 3D-арены: `BackBufferCopy` отдаёт кадр в
## задний буфер, `ColorRect` со шейдером `borderlands_ink` находит края и
## обводит их тушью. Ничего в материалах, свете и декалях не меняется, поэтому
## включение/выключение — это `visible` у одного узла.
##
## ВАЖНО (контракт раунда 36): «ПОСТООБРАБОТКА ВЫКЛ» и «ЧЕРНИЛЬНЫЙ КОНТУР ВЫКЛ»
## — разные тумблеры. Кровь/сажа по-прежнему зависят только от «КРОВЬ», пыль,
## борозды и кольца рисуются всегда, следы остаются видимыми при выключенной
## постобработке. Слой стоит ПОД HUD (layer 2 против 5), так что цифры урона,
## полоски и портреты никогда не попадают под чернила.

const INK_SHADER := preload("res://shaders/borderlands_ink.gdshader")
const LAYER := 2
## Значения по умолчанию повторяют шейдер, но записываются в материал явно:
## так их видно в `tuning()`, и автотест проверяет живые числа, а не пустоту.
const LINE_WIDTH := 1.15
const THRESHOLD := 0.055
const STRENGTH := 0.88
const HATCH := 0.14
const VIGNETTE := 0.22

var rect: ColorRect
var mat: ShaderMaterial
var copy: BackBufferCopy
var on: bool = false


func _ready() -> void:
	layer = LAYER
	# без копии заднего буфера шейдер читал бы сам себя
	copy = BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(copy)
	mat = ShaderMaterial.new()
	mat.shader = INK_SHADER
	mat.set_shader_parameter("line_width", LINE_WIDTH)
	mat.set_shader_parameter("threshold", THRESHOLD)
	mat.set_shader_parameter("strength", STRENGTH)
	mat.set_shader_parameter("hatch_amount", HATCH)
	mat.set_shader_parameter("vignette", VIGNETTE)
	rect = ColorRect.new()
	rect.name = "InkPass"
	rect.material = mat
	rect.color = Color(1, 1, 1, 1)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# размер под экран задаётся каждый кадр, поэтому окно можно тянуть
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(rect)
	apply()


## Читает настройку и решает, рисовать ли проход. Выключенный узел не
## участвует в отрисовке вовсе — путь без постобработки остаётся прежним.
func apply() -> void:
	on = bool(Save.get_setting("ink_style_enabled", false))
	if rect != null:
		rect.visible = on
	# копия буфера стоит столько же, сколько сам проход: выключенный контур не
	# копирует кадр вовсе
	if copy != null:
		copy.visible = on
	set_process(on)


func _process(_delta: float) -> void:
	# окно может изменить размер посреди боя
	if rect != null and rect.size != get_viewport().get_visible_rect().size:
		rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Живой тумблер: и в главном меню, и в паузе флаг пишется в сейв, а арена
## подхватывает его этим же кадром.
func set_enabled(value: bool) -> void:
	Save.set_setting("ink_style_enabled", value)
	apply()


## Для тестов и подсказок: какие значения реально стоят в материале.
## Неизвестный параметр возвращает `null`, поэтому числа берутся через
## `_num()`, а не через конструктор `float()` — тот на null падает.
func tuning() -> Dictionary:
	return {
		"line_width": _num("line_width", LINE_WIDTH),
		"threshold": _num("threshold", THRESHOLD),
		"strength": _num("strength", STRENGTH),
		"hatch": _num("hatch_amount", HATCH),
		"vignette": _num("vignette", VIGNETTE),
	}


func _num(key: String, fallback: float) -> float:
	if mat == null:
		return fallback
	var v: Variant = mat.get_shader_parameter(key)
	if v == null:
		return fallback
	return float(v)
