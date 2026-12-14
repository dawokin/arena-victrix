extends RefCounted
## Shared look & feel: gold-on-charcoal Roman UI built entirely in code.
## Every screen calls Ui.* and assigns Ui.theme() to its root Control.

## Single source of truth for the antique dark-gold palette. `ArenaTheme.tres`
## carries the same values as a real Theme resource; the smoke test compares
## them entry by entry, so the resource and the code can never drift apart.
const THEME_PATH := "res://ArenaTheme.tres"

const BG := Color("120f0c")                                   # #120f0c deep charcoal-brown
const PANEL := Color(0.109804, 0.090196, 0.070588, 0.92)      # #1c1712 @ 92%
const PANEL_HI := Color("241d15")
const PANEL_SOFT := Color("171310")
const LINE := Color("8c672e")                                 # #8c672e thin gold frame
const GOLD := Color("eab308")                                 # #eab308 accent
const START := Color("e5a93c")                                # #e5a93c call to action
const GOLD_DIM := Color("a8803a")
const TEXT := Color("f5ebd6")                                 # #f5ebd6 warm cream
const MUTED := Color("9b8f7c")
const RED := Color("e0553f")
const GREEN := Color("7fd07f")
const BLUE := Color("6ea8fe")
const PURPLE := Color("b98cff")

const FONT_REG_LATIN := "res://assets/fonts/inter-latin-400.woff2"
const FONT_REG_CYR := "res://assets/fonts/inter-cyrillic-400.woff2"
const FONT_BOLD_LATIN := "res://assets/fonts/inter-latin-600.woff2"
const FONT_BOLD_CYR := "res://assets/fonts/inter-cyrillic-600.woff2"

static var _theme: Theme = null
static var _font_regular: Font = null
static var _font_bold: Font = null


## Loads one script subset and chains the matching Cyrillic file as a fallback,
## so Russian and English render with the same face.
static func _load_font(latin_path: String, cyr_path: String) -> Font:
	if not ResourceLoader.exists(latin_path):
		return null
	var base: Font = load(latin_path)
	if base == null:
		return null
	if ResourceLoader.exists(cyr_path):
		var cyr: Font = load(cyr_path)
		if cyr != null:
			var chain: Array[Font] = [cyr]
			base.fallbacks = chain
	return base


static func font_regular() -> Font:
	if _font_regular == null:
		_font_regular = _load_font(FONT_REG_LATIN, FONT_REG_CYR)
	return _font_regular


static func font_bold() -> Font:
	if _font_bold == null:
		_font_bold = _load_font(FONT_BOLD_LATIN, FONT_BOLD_CYR)
	return _font_bold


static func sb(bg_color: Color, border: Color = LINE, border_w: int = 1, radius: int = 4) -> StyleBoxFlat:
	var s = StyleBoxFlat.new()
	s.bg_color = bg_color
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var loaded: Theme = null
	if ResourceLoader.exists(THEME_PATH):
		var res: Resource = load(THEME_PATH)
		if res is Theme:
			loaded = res as Theme
	if loaded != null:
		# the .tres owns styles and colours; fonts are chained at runtime so
		# Cyrillic and Latin share one face
		if loaded.default_font_size <= 0:
			loaded.default_font_size = 15
		var reg_l = font_regular()
		if reg_l != null:
			loaded.default_font = reg_l
		_theme = loaded
		return loaded
	var t = Theme.new()
	t.default_font_size = 15
	var reg = font_regular()
	var bold = font_bold()
	if reg != null:
		t.default_font = reg
	t.set_color("font_color", "Label", TEXT)

	var normal = sb(PANEL)
	normal.border_color = LINE
	var hover = sb(PANEL_HI, GOLD_DIM, 1, 4)
	var pressed = sb(Color("241a10"), GOLD, 1, 4)
	var disabled = sb(Color("110e0b"), Color("2a231a"), 1, 4)

	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", GOLD)
	t.set_color("font_pressed_color", "Button", Color("fff0cf"))
	t.set_color("font_disabled_color", "Button", Color("6b6257"))
	t.set_font_size("font_size", "Button", 14)

	t.set_stylebox("panel", "PanelContainer", sb(PANEL))
	t.set_stylebox("panel", "Panel", sb(PANEL))

	var bar_bg = sb(Color("221a12"), Color("2e2519"), 1, 3)
	bar_bg.content_margin_top = 0
	bar_bg.content_margin_bottom = 0
	var bar_fill = sb(GOLD, GOLD, 0, 3)
	bar_fill.content_margin_top = 0
	bar_fill.content_margin_bottom = 0
	t.set_stylebox("background", "ProgressBar", bar_bg)
	t.set_stylebox("fill", "ProgressBar", bar_fill)

	t.set_stylebox("slider", "HSlider", sb(Color("221a12"), LINE, 1, 3))
	t.set_stylebox("grabber_area", "HSlider", sb(GOLD_DIM, GOLD_DIM, 0, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", sb(GOLD, GOLD, 0, 3))

	t.set_color("font_color", "CheckButton", TEXT)
	t.set_color("font_pressed_color", "CheckButton", GOLD)
	t.set_stylebox("focus", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("focus", "HSlider", StyleBoxEmpty.new())
	t.set_stylebox("scroll", "VScrollBar", StyleBoxEmpty.new())
	_theme = t
	return t


static func label(text: String, size: int = 15, color: Color = TEXT) -> Label:
	var l = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func wrapped(text: String, size: int = 13, color: Color = MUTED) -> Label:
	var l = label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func kicker(text: String) -> Label:
	var l = label(text.to_upper(), 11, GOLD_DIM)
	l.add_theme_constant_override("outline_size", 0)
	if font_bold() != null:
		l.add_theme_font_override("font", font_bold())
	return l


static func title(text: String, size: int = 30) -> Label:
	var l = label(text.to_upper(), size, GOLD)
	if font_bold() != null:
		l.add_theme_font_override("font", font_bold())
	return l


static func big_title(text: String, size: int = 40) -> Label:
	var l = label(text.to_upper(), size, Color("f4d79a"))
	if font_bold() != null:
		l.add_theme_font_override("font", font_bold())
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.add_theme_constant_override("shadow_outline_size", 6)
	return l


static func panel(pad: int = 16) -> PanelContainer:
	var p = PanelContainer.new()
	var s = sb(PANEL)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad - 4
	s.content_margin_bottom = pad - 4
	p.add_theme_stylebox_override("panel", s)
	return p


static func card(pad: int = 12, border: Color = LINE) -> PanelContainer:
	var p = PanelContainer.new()
	var s = sb(PANEL_SOFT, border)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad - 4
	s.content_margin_bottom = pad - 4
	p.add_theme_stylebox_override("panel", s)
	return p


static func hbox(sep: int = 12) -> HBoxContainer:
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func vbox(sep: int = 8) -> VBoxContainer:
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func spacer(w: float = 0.0, h: float = 0.0) -> Control:
	var c = Control.new()
	c.custom_minimum_size = Vector2(w, h)
	if w <= 0.0 and h <= 0.0:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


static func stretch(w: bool = true, h: bool = false) -> Control:
	var c = Control.new()
	if w:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if h:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


static func button(text: String, size: int = 14, accent: bool = false) -> Button:
	var b = Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.custom_minimum_size = Vector2(0, 38)
	if accent:
		var n = sb(Color("2a1e0e"), GOLD, 1, 4)
		n.border_color = GOLD_DIM
		b.add_theme_stylebox_override("normal", n)
		var h = sb(Color("3a2a12"), GOLD, 1, 4)
		b.add_theme_stylebox_override("hover", h)
		b.add_theme_color_override("font_color", GOLD)
	return b


static func primary_button(text: String, size: int = 20) -> Button:
	var b = Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", Color("1a1206"))
	b.add_theme_color_override("font_hover_color", Color("241806"))
	b.add_theme_color_override("font_pressed_color", Color("120c04"))
	var n = sb(START, Color("ffd98a"), 0, 5)
	var h = sb(Color("f2ba58"), Color("fff0c0"), 0, 5)
	var p = sb(Color("cf942f"), START, 0, 5)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", p)
	b.custom_minimum_size = Vector2(0, 56)
	return b


static func pill(text: String, bg: Color, fg: Color, size: int = 10) -> Label:
	var l = label(text.to_upper(), size, fg)
	var s = sb(bg, bg, 0, 3)
	s.content_margin_left = 7
	s.content_margin_right = 7
	s.content_margin_top = 2
	s.content_margin_bottom = 2
	l.add_theme_stylebox_override("normal", s)
	var holder = l
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return l


static func clock(seconds: float) -> String:
	var total = int(maxf(0.0, seconds))
	var m = total / 60
	var s = total % 60
	return "%d:%02d" % [m, s]


static func badge(text: String, bg: Color, fg: Color, size: int = 10) -> PanelContainer:
	var p = PanelContainer.new()
	var s = sb(bg, bg, 0, 3)
	s.content_margin_left = 7
	s.content_margin_right = 7
	s.content_margin_top = 2
	s.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", s)
	p.add_child(label(text.to_upper(), size, fg))
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return p


static func bar(color: Color, height: int = 8) -> ProgressBar:
	var b = ProgressBar.new()
	b.max_value = 100.0
	b.value = 100.0
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, height)
	var fill = sb(color, color, 0, 3)
	fill.content_margin_top = 0
	fill.content_margin_bottom = 0
	b.add_theme_stylebox_override("fill", fill)
	# a visible track, so an empty bar still reads as a bar
	var track = sb(Color(0.06, 0.05, 0.04, 0.9), Color(color.r, color.g, color.b, 0.28), 1, 3)
	track.content_margin_top = 0
	track.content_margin_bottom = 0
	b.add_theme_stylebox_override("background", track)
	return b


static func hline(color: Color = LINE) -> ColorRect:
	var r = ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(0, 1)
	return r


static func accent_strip(color: Color) -> ColorRect:
	var r = ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(3, 0)
	return r


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


static func style_toggle(b: Button, on: bool) -> void:
	var n = sb(Color("231a11") if on else Color("151210"), GOLD if on else LINE)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_color_override("font_color", GOLD if on else MUTED)
	var h = sb(Color("2c2115"), GOLD_DIM)
	b.add_theme_stylebox_override("hover", h)
	var p = sb(Color("2c2115"), GOLD_DIM)
	b.add_theme_stylebox_override("pressed", p)
