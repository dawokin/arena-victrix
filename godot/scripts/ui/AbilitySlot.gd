class_name AbilitySlot
extends Control
## Round 34 — один слот Action Bar: многослойный квадрат с радиальным «часиками».
##
## Слои снизу вверх (совпадают с `AbilitySlot.tscn`):
##   1. Frame   — статичная тёмно-золотая подложка (Panel, PRESET_FULL_RECT);
##   2. Icon    — иконка способности, отступ 4 px, EXPAND_IGNORE_SIZE +
##                STRETCH_KEEP_ASPECT_CENTERED: картинка не обрезается никогда;
##   3. Clock   — TextureProgressBar поверх иконки, FILL_CLOCKWISE, тёмный
##                полупрозрачный диск: остаток отката «съедает» иконку по кругу;
##   4. TimeLabel — таймер по центру: целые секунды, а на последних 2.5 с —
##                десятые доли;
##   5. Badge   — плашка с клавишей в углу, всегда поверх остальных слоёв;
##   6. Flash   — белая вспышка готовности (alpha 0.6 → 0 за 0.18 с).
##
## Сцена собирается кодом только если какого-то слоя нет в `.tscn` — так слот
## не ломается от правки разметки, и его можно создать из теста с нуля.

const Ui = preload("res://scripts/ui/Ui.gd")
## Round 48 — подписи клавиш под текущее устройство (Input Helper).
const InputLabels = preload("res://scripts/ui/InputLabels.gd")

## Фиксированный размер слота: 68 px — влезает и диск, и бейдж, и «10.5».
const SLOT_SIZE := 68.0
const ICON_INSET := 4.0
## Готовность: иконка возвращается к полному цвету, пока идёт откат — приглушена.
const ICON_READY := Color(1.0, 1.0, 1.0, 1.0)
const ICON_COOLING := Color(0.45, 0.45, 0.45, 1.0)
const SHADE := Color(0.0, 0.0, 0.0, 0.75)
## Вспышка готовности: 0.6 → 0 за 0.18 с, импульс 1.15 → 1.0.
const FLASH_TIME := 0.18
const FLASH_ALPHA := 0.6
const PULSE_SCALE := 1.15
## Порог смены формата таймера: выше — целые секунды, ниже — десятые.
const DECIMAL_BELOW := 2.5

var key_text: String = ""
var title: String = ""
var accent: Color = Ui.GOLD
## Round 45 — цвет иконки. Серые иконки пака красятся `modulate`, а откат и
## блокировка больше не затирают палитру белым: они затемняют её же цвет.
var icon_tint: Color = Color.WHITE

var _frame: Panel = null
var _icon: TextureRect = null
var _clock: TextureProgressBar = null
var _time_label: Label = null
var _badge: PanelContainer = null
var _badge_label: Label = null
var _flash: ColorRect = null

## Состояние, которое читают HUD и смоук-тест.
var time_left: float = 0.0
var max_cooldown: float = 1.0
var cooling: bool = false
var charge_mode: bool = false
var ready_flashes: int = 0

var _was_cooling: bool = false
var _flash_tween: Tween = null
var _pulse_tween: Tween = null
## Диск «часиков» живёт на слоте, а не в статике: статический ресурс держал бы
## текстуру живой после выхода из игры (движок пишет тогда «resources still in
## use at exit»), поэтому каждый слот держит свой 16-килобайтный диск.
var _disc_tex: Texture2D = null


func _ready() -> void:
	_bind_layers()
	custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP
	pivot_offset = Vector2(SLOT_SIZE, SLOT_SIZE) * 0.5
	resized.connect(_on_resized)
	_apply_styles()
	_set_cooling_visual(false)


func _on_resized() -> void:
	pivot_offset = size * 0.5


# ------------------------------------------------------------------ сборка

## Достаёт слои из сцены; отсутствующие создаёт (слот работает и без .tscn).
func _bind_layers() -> void:
	_frame = get_node_or_null("Frame") as Panel
	if _frame == null:
		_frame = Panel.new()
		_frame.name = "Frame"
		add_child(_frame)
	_icon = get_node_or_null("Icon") as TextureRect
	if _icon == null:
		_icon = TextureRect.new()
		_icon.name = "Icon"
		add_child(_icon)
	_clock = get_node_or_null("Clock") as TextureProgressBar
	if _clock == null:
		_clock = TextureProgressBar.new()
		_clock.name = "Clock"
		add_child(_clock)
	_time_label = get_node_or_null("TimeLabel") as Label
	if _time_label == null:
		_time_label = Label.new()
		_time_label.name = "TimeLabel"
		add_child(_time_label)
	# порядок создания = порядок отрисовки: вспышка уходит под таймер и бейдж
	_flash = get_node_or_null("Flash") as ColorRect
	if _flash == null:
		_flash = ColorRect.new()
		_flash.name = "Flash"
		add_child(_flash)
	_badge = get_node_or_null("Badge") as PanelContainer
	if _badge == null:
		_badge = PanelContainer.new()
		_badge.name = "Badge"
		add_child(_badge)
	_badge_label = get_node_or_null("Badge/Key") as Label
	if _badge_label == null:
		_badge_label = Label.new()
		_badge_label.name = "Key"
		_badge.add_child(_badge_label)

	# 1. подложка на весь слот
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 2. иконка с отступом 4 px, без обрезки и искажений
	_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon.offset_left = ICON_INSET
	_icon.offset_top = ICON_INSET
	_icon.offset_right = -ICON_INSET
	_icon.offset_bottom = -ICON_INSET
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 3. «часики» ровно поверх иконки
	_clock.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock.fill_mode = TextureProgressBar.FILL_CLOCKWISE
	_clock.step = 0.01
	_clock.max_value = 1.0
	_clock.value = 0.0
	_clock.min_value = 0.0
	_clock.texture_under = null
	if _clock.texture_progress == null:
		_clock.texture_progress = _disc()
	# 4. таймер по центру
	_time_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_time_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_time_label.add_theme_font_override("font", Ui.font_bold())
	_time_label.add_theme_font_size_override("font_size", 19)
	_time_label.add_theme_color_override("font_color", Ui.TEXT)
	_time_label.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.95))
	_time_label.add_theme_constant_override("outline_size", 2)
	# 5. плашка клавиши: верхний левый угол
	_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_badge.offset_left = 2.0
	_badge.offset_top = 2.0
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_label.add_theme_font_override("font", Ui.font_bold())
	_badge_label.add_theme_font_size_override("font_size", 10)
	_badge_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.82))
	_badge_label.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.95))
	_badge_label.add_theme_constant_override("outline_size", 2)
	_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 6. вспышка
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(1.0, 1.0, 1.0, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.visible = false


func _apply_styles() -> void:
	var bg := Ui.sb(Color(0.055, 0.045, 0.032, 0.72),
		Color(accent.r * 0.6, accent.g * 0.6, accent.b * 0.6, 0.8), 1, 6)
	if _frame != null:
		_frame.add_theme_stylebox_override("panel", bg)
	if _badge != null:
		var badge_style := Ui.sb(Color(0.07, 0.055, 0.038, 0.92), Color(accent.r, accent.g, accent.b, 0.55), 1, 3)
		badge_style.content_margin_left = 4
		badge_style.content_margin_right = 4
		badge_style.content_margin_top = 0
		badge_style.content_margin_bottom = 0
		_badge.add_theme_stylebox_override("panel", badge_style)
	if _clock != null:
		_clock.modulate = Color(1, 1, 1, 1)


## Диск этого слота: 64×64, alpha 0.75, генерируется один раз при сборке.
func _disc() -> Texture2D:
	if _disc_tex == null:
		_disc_tex = disc_texture()
	return _disc_tex


## Тёмный диск «часиков» (64×64, alpha 0.75). Чистая функция: новый ресурс на
## каждый вызов, чтобы ничто не жило дольше самого слота.
static func disc_texture(size: int = 64) -> Texture2D:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := (float(size) - 1.0) * 0.5
	var radius := c - 0.5
	var y := 0
	while y < size:
		var x := 0
		while x < size:
			var d := Vector2(float(x) - c, float(y) - c).length()
			# мягкая кромка в 1.5 px: на 68 px слот читается как круг, не как пиксели
			var edge := clampf((radius + 0.75 - d) / 1.5, 0.0, 1.0)
			if edge > 0.0:
				img.set_pixel(x, y, Color(SHADE.r, SHADE.g, SHADE.b, SHADE.a * edge))
			x += 1
		y += 1
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------- API

## Кто этот слот: клавиша, подпись, иконка, акцент рамки и длинный тултип.
func setup(key: String, label_text: String, icon: Texture2D, accent_color: Color, tip: String = "", tint: Color = Color.WHITE) -> void:
	key_text = key
	title = label_text
	accent = accent_color
	icon_tint = tint
	_bind_layers()
	refresh_prompt()
	if _icon != null:
		_icon.texture = icon
		_icon.modulate = icon_tint
	tooltip_text = tip if tip != "" else "%s — %s" % [key, label_text]
	_apply_styles()


## Round 48 — переписать плашку под текущее устройство ввода. На клавиатуре
## текст остаётся прежним, с геймпадом — кнопкой его действия (если привязка
## есть в `InputMap`).
func refresh_prompt() -> void:
	if _badge_label == null or key_text == "":
		return
	_badge_label.text = InputLabels.label(key_text)


## Основной вызов из HUD: остаток отката и его полная длительность.
## Когда способность готова (`time_left <= 0`) — часики снимаются, иконка
## возвращает цвет, а переход из отката в готовность играет вспышку.
func update_cooldown(seconds_left: float, total: float) -> void:
	var left: float = maxf(0.0, seconds_left)
	var full: float = maxf(0.01, total)
	if charge_mode:
		charge_mode = false
		_clock.fill_mode = TextureProgressBar.FILL_CLOCKWISE
	time_left = left
	max_cooldown = full
	cooling = left > 0.005
	_clock.max_value = full
	_clock.step = 0.01
	_clock.value = clampf(left, 0.0, full)
	_clock.visible = cooling
	_time_label.text = format_time(left)
	_time_label.visible = cooling
	_set_cooling_visual(cooling)
	if cooling:
		_was_cooling = true
	elif _was_cooling:
		_was_cooling = false
		play_ready_flash()


## Способность, которая не остывает, а копится (Берсерк): заполнение идёт от
## нуля к полному кругу, в центре — проценты заряда.
func update_charge(fraction: float, total: float = 100.0) -> void:
	var f: float = clampf(fraction, 0.0, 1.0)
	charge_mode = true
	time_left = 0.0
	max_cooldown = total
	cooling = f < 0.999
	_clock.max_value = total
	_clock.step = 0.01
	_clock.value = f * total
	_clock.visible = true
	_time_label.visible = true
	_time_label.text = "%d%%" % int(round(f * 100.0))
	_set_cooling_visual(cooling)
	if f >= 0.999:
		if _was_cooling:
			_was_cooling = false
			play_ready_flash()
	elif not _was_cooling:
		_was_cooling = true


## Слот без выбранной способности (драфт ещё не дал E/R): пустая плашка.
func set_locked() -> void:
	cooling = true
	time_left = 0.0
	charge_mode = false
	if _clock != null:
		_clock.visible = false
	if _time_label != null:
		_time_label.visible = false
	if _icon != null:
		var dim: Color = icon_tint.darkened(0.6)
		dim.a = 0.62
		_icon.modulate = dim
	_was_cooling = false


## Готова ли способность (нет отката и нет блокировки).
func is_ready() -> bool:
	return not cooling


## Формат таймера: целые секунды, а на последних 2.5 с — десятые доли.
## 5 → «5», 3.0 → «3», 2.4 → «2.4», 0.42 → «0.4».
static func format_time(seconds_left: float) -> String:
	var t: float = maxf(0.0, seconds_left)
	if t <= 0.0:
		return ""
	if t > DECIMAL_BELOW:
		return str(int(ceil(t)))
	var tenths: float = snappedf(t, 0.1)
	if tenths <= 0.05:
		return "0.0"
	return "%.1f" % tenths


## Вспышка готовности: белая заливка 0.6 → 0 за 0.18 с и импульс масштаба
## 1.15 → 1.0 (TRANS_BACK / EASE_OUT). Перезапускается без наложения твинов.
func play_ready_flash() -> void:
	ready_flashes += 1
	if not is_inside_tree():
		return
	if _flash != null:
		_flash.visible = true
		_flash.color = Color(1.0, 1.0, 1.0, FLASH_ALPHA)
		if _flash_tween != null and _flash_tween.is_valid():
			_flash_tween.kill()
		_flash_tween = create_tween()
		_flash_tween.tween_property(_flash, "color", Color(1.0, 1.0, 1.0, 0.0), FLASH_TIME)
		_flash_tween.tween_callback(_hide_flash)
	pivot_offset = size * 0.5
	scale = Vector2(PULSE_SCALE, PULSE_SCALE)
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	_pulse_tween = create_tween()
	_pulse_tween.set_trans(Tween.TRANS_BACK)
	_pulse_tween.set_ease(Tween.EASE_OUT)
	_pulse_tween.tween_property(self, "scale", Vector2.ONE, FLASH_TIME)


func _hide_flash() -> void:
	if _flash != null:
		_flash.visible = false


func _set_cooling_visual(on: bool) -> void:
	if _icon != null:
		_icon.modulate = icon_tint.darkened(0.55) if on else icon_tint


# ------------------------------------------------------------------ отладка

func debug_layers() -> Dictionary:
	return {
		"frame": _frame, "icon": _icon, "clock": _clock, "time_label": _time_label,
		"badge": _badge, "badge_label": _badge_label, "flash": _flash,
	}


func debug_time_text() -> String:
	return "" if _time_label == null else _time_label.text
