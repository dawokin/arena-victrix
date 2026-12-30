extends RefCounted
## Round 37 — РАМКИ КАРТОЧЕК ВЫБОРА.
##
## Тип награды обязан читаться периферийным зрением: игрок смотрит на три
## варианта полсекунды, и цвет рамки должен сказать «это оружие» раньше, чем
## он прочитает слово. Отсюда шесть узнаваемых семейств, каждое со своей
## толщиной, вторым контуром внутри и бейджем сверху:
##
##   weapon  — двойная кованая золото-янтарная рамка, тёплое свечение, заклёпки
##             по углам и бейдж «ОРУЖИЕ»: самая тяжёлая карточка на столе;
##   offense — острая багрово-рубиновая с тонкой внутренней обводкой;
##   defense — сталь и бирюза, эффект кованого железа;
##   utility — серебристо-фиолетовая;
##   economy — античная оливково-золотая;
##   legend  — переливающаяся золотая с ореолом, единственная анимированная.
##
## Карточка собирается как «рамка → волосяной контур → тело»: два
## `StyleBoxFlat` друг над другом дают двойную рамку без ручной отрисовки, а
## контейнеры сами держат размеры и перенос текста.

const Ui = preload("res://scripts/ui/Ui.gd")

## Семейства рамок. Порядок важен для тестов: он же порядок «силы» карточки.
const CATEGORIES := ["utility", "economy", "defense", "offense", "legend", "weapon"]

## Цвета семейств: внешняя рамка, второй контур, подложка, свечение.
const STYLES := {
	"weapon": {
		"border": "e8b24a", "border_w": 3, "inner": "ffd98a", "inner_w": 2,
		"bg": "241310", "glow": "ffae3a", "glow_size": 10, "animated": false,
	},
	"offense": {
		"border": "b2172f", "border_w": 2, "inner": "ff5a6e", "inner_w": 1,
		"bg": "1d1214", "glow": "8c1226", "glow_size": 4, "animated": false,
	},
	"defense": {
		"border": "6f9cc4", "border_w": 2, "inner": "b7d6ea", "inner_w": 1,
		"bg": "121820", "glow": "2c4a63", "glow_size": 4, "animated": false,
	},
	"utility": {
		"border": "a98bff", "border_w": 2, "inner": "d8c9ff", "inner_w": 1,
		"bg": "171226", "glow": "4a3a78", "glow_size": 4, "animated": false,
	},
	"economy": {
		"border": "a8a14a", "border_w": 2, "inner": "d9cf8a", "inner_w": 1,
		"bg": "1a1a10", "glow": "57522a", "glow_size": 4, "animated": false,
	},
	"legend": {
		"border": "ffd76a", "border_w": 3, "inner": "fff3c4", "inner_w": 2,
		"bg": "1f1608", "glow": "ffb52e", "glow_size": 12, "animated": true,
	},
}

## Тип награды → семейство рамки. Признак «это оружие» сильнее всего, поэтому
## карта оружия никогда не уедет в другую рамку.
const BOON_BY_ID := {
	"might": "offense", "precision": "offense", "ferocity": "offense",
	"rage": "offense", "leech": "offense", "wrath": "offense",
	"vigor": "defense", "ward": "defense", "bulwark": "defense",
	"swift": "utility", "focus": "utility", "trickster": "utility",
	"greed": "economy", "growth": "economy",
	"phoenix": "legend", "berserk_plus": "legend",
}


static func _col(key: String, style: Dictionary, fallback: String) -> Color:
	if style.has(key):
		return Color(str(style[key]))
	return Color(fallback)


## Семейство рамки для карты драфта (`Boons.gd`): вид карты решает больше, чем
## её id, а id добирает оттенок там, где вид слишком общий.
static func category_of_boon(boon: Dictionary) -> String:
	var kind := str(boon.get("kind", "stat"))
	if kind == "weapon":
		return "weapon"
	if kind == "ability":
		return "utility"
	# Round 51: модификатор способности — тоже утилита, но с золотым акцентом
	if kind == "modifier":
		return "utility"
	if kind == "special":
		return "legend"
	var id := str(boon.get("id", ""))
	return str(BOON_BY_ID.get(id, "offense"))


## Семейство рамки для улучшения Казарм (`Upgrades.gd`): там категория уже есть.
static func category_of_upgrade(category: String) -> String:
	match category:
		"offense":
			return "offense"
		"defense":
			return "defense"
		"utility":
			return "utility"
		"economy":
			return "economy"
		"legend":
			return "legend"
	return "utility"


## Бейдж над карточкой: то самое слово, которое ловит взгляд.
static func badge_key(cat: String) -> String:
	match cat:
		"weapon":
			return "card.weapon"
		"offense":
			return "card.offense"
		"defense":
			return "card.defense"
		"economy":
			return "card.economy"
		"legend":
			return "card.legend"
	return "card.utility"


static func border_color(cat: String) -> Color:
	var style: Dictionary = STYLES.get(cat, STYLES["utility"])
	return _col("border", style, "a98bff")


## Внешняя рамка карточки. `tint` перекрывает цвет семейства там, где у экрана
## есть свой устав: у Казарм ключевой талант обязан остаться прежним золотом, а
## легендарный — прежним багровым, иначе регистр талантов перестаёт читаться.
static func outer_box(cat: String, tint: Color = Color(0, 0, 0, 0),
		tint_w: int = 0) -> StyleBoxFlat:
	var style: Dictionary = STYLES.get(cat, STYLES["utility"])
	var border_col: Color = Color(str(style["border"])) if tint.a <= 0.01 else tint
	var bw: int = int(style["border_w"]) if tint_w <= 0 else tint_w
	var sb: StyleBoxFlat = Ui.sb(Color(str(style["bg"])), border_col, bw, 6)
	sb.content_margin_left = 2
	sb.content_margin_right = 2
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	# тёплый ореол у тяжёлых карточек: weapon и legend светятся изнутри
	var glow_size := int(style.get("glow_size", 0))
	if glow_size > 0:
		sb.shadow_color = Color(str(style["glow"]), 0.30)
		sb.shadow_size = glow_size
	sb.anti_aliasing = true
	return sb


## Внутренний волосяной контур: вторая линия рамки, из-за которой карточка
## читается как кованая, а не как «квадрат с обводкой».
static func inner_box(cat: String, pad: int = 10, tint: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var style: Dictionary = STYLES.get(cat, STYLES["utility"])
	var inner_col: Color = Color(str(style["inner"])) if tint.a <= 0.01 else tint.lightened(0.35)
	var sb: StyleBoxFlat = Ui.sb(Color(0, 0, 0, 0), inner_col, int(style["inner_w"]), 4)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	sb.anti_aliasing = true
	return sb


## Готовая карточка: возвращает {frame, body}. `body` — контейнер, в который
## вызывающий код кладёт иконку, заголовок и текст.
static func card(cat: String, pad: int = 10, tint: Color = Color(0, 0, 0, 0),
		tint_w: int = 0) -> Dictionary:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", outer_box(cat, tint, tint_w))
	var inner := PanelContainer.new()
	inner.add_theme_stylebox_override("panel", inner_box(cat, pad, tint))
	# клик по любому пустому месту карточки должен проходить до её обработчика,
	# поэтому обёртка и тело только ПРОПУСКАЮТ мышь, а ловит её сама рамка
	inner.mouse_filter = Control.MOUSE_FILTER_PASS
	frame.add_child(inner)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	inner.add_child(body)
	_shade_corners(frame, cat)
	return {"frame": frame, "body": body, "inner": inner}


## Угловые заклёпки и орнамент. `weapon` получает четыре клёпки по углам и
## двойную линию сверху; остальные — тонкий штрих только под бейджем.
static func _shade_corners(frame: PanelContainer, cat: String) -> void:
	if cat != "weapon" and cat != "legend":
		return
	var inner: Control = frame.get_child(0) as Control
	if inner == null:
		return
	var body: Node = inner.get_child(0)
	if body == null:
		return
	var gold := Color("ffd98a") if cat == "legend" else Color("e8b24a")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_rivet(gold))
	row.add_child(Ui.stretch(true, false))
	row.add_child(_rivet(gold))
	(body as VBoxContainer).add_child(row)
	(body as VBoxContainer).move_child(row, 0)


## Одна заклёпка: маленький ромб, чуть светящийся.
static func _rivet(col: Color) -> Control:
	var c := ColorRect.new()
	c.color = col
	c.custom_minimum_size = Vector2(6, 6)
	c.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	c.rotation_degrees = 45.0
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Переливание легендарной рамки: единственная анимированная карточка. Цвет
## рамки и ореола ходит по кругу, поэтому «золото» не выглядит наклейкой.
static func animate(cat: String, frame: Control, pulse_border: bool = true) -> Tween:
	if cat != "legend" or frame == null:
		return null
	# карточку строят ДО того, как её положат в сетку: твин создаётся только
	# когда узел уже в дереве, иначе он не запустится вовсе
	if not frame.is_inside_tree():
		frame.tree_entered.connect(_animate_when_ready.bind(cat, frame, pulse_border), CONNECT_ONE_SHOT)
		return null
	var sb := frame.get_theme_stylebox("panel") as StyleBoxFlat
	if sb == null:
		return null
	var tw := frame.create_tween()
	tw.set_loops()
	if pulse_border:
		tw.tween_property(sb, "border_color", Color("ffe9a8"), 0.9)
	else:
		# у талантов цвет рамки — часть устава регистра, поэтому дышит только
		# ореол, а золото/багрец остаются ровно теми, что записаны в таблице
		tw.tween_property(sb, "shadow_size", int(sb.shadow_size) + 3, 0.9)
	tw.parallel().tween_property(sb, "shadow_color", Color("ffb52e", 0.55), 0.9)
	if pulse_border:
		tw.tween_property(sb, "border_color", Color("f0a93a"), 0.9)
	else:
		tw.tween_property(sb, "shadow_size", maxi(2, int(sb.shadow_size) - 3), 0.9)
	tw.parallel().tween_property(sb, "shadow_color", Color("ffb52e", 0.22), 0.9)
	return tw


## Отложенный запуск перелива: срабатывает в тот кадр, когда карточку положили
## в сетку, и сразу отключается.
static func _animate_when_ready(cat: String, frame: Control, pulse_border: bool) -> void:
	animate(cat, frame, pulse_border)


## Бейдж типа награды — строкой поверх карточки, как в брифе: ОРУЖИЕ, АТАКА…
static func badge(cat: String) -> PanelContainer:
	var col := border_color(cat)
	var bg := Color(col.r * 0.20, col.g * 0.20, col.b * 0.20, 1.0)
	return Ui.badge(Loc.t(badge_key(cat)), bg, col, 9)
