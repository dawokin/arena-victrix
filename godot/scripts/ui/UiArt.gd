extends RefCounted
## Bridges the sliced UI art sheets into the code-built screens.
##
## `godot/tools/slice_ui_atlases.py` cuts the five supplied sheets
## (`godot/assets/ui/source/*.png`) into named pieces and writes one
## `AtlasTexture` per piece. This helper loads those resources by name, caches
## them, and hands out configured `TextureRect` nodes, so a missing or renamed
## sheet degrades to "no picture" instead of a crash.

const ICON_DIR := "res://assets/ui/icons/art/"
const ICON_CELL_DIR := "res://assets/ui/icons/"
const CARD_ART_DIR := "res://assets/ui/cards/art/"
const CARD_FACE_DIR := "res://assets/ui/cards/"
const PREVIEW_DIR := "res://assets/ui/previews/"
const HUD_DIR := "res://assets/ui/hud/"

## The 16 cells of `ability_icons.png`, row-major (4x4).
const ABILITY_ICONS := [
	"attack", "block", "dash", "special",
	"shove", "berserk", "throw", "counterattack",
	"backstab", "net", "rage_jump", "stamina",
	"laurels", "denarii", "allies", "revive",
]

## The 15 cards of `barracks_cards.png`, row-major (5x3) - same order as
## `Upgrades.LIST`, so a card always matches its power-up.
const CARD_IDS := [
	"might", "sicarius", "fortuna", "fury", "wrath",
	"vitality", "ward", "recovery", "swiftness", "alacrity",
	"grip", "lanista", "greed", "growth", "purse",
]

## The 4 artworks of `menu_ui.png`.
const PREVIEW_IDS := ["colosseum", "carthage", "germania", "training"]

## The plates cut out of `hud.png`.
const HUD_PLATES := [
	"wave_panel", "boss_bar", "contract_card", "controls",
	"popups", "menu_buttons", "ring_health", "ring_stamina", "ring_rage",
]

static var _cache: Dictionary = {}


## Loads (and remembers) one sliced texture; null when the sheet is missing.
static func texture(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path] as Texture2D
	var result: Texture2D = null
	var res: Resource = null
	if ResourceLoader.exists(path):
		res = load(path)
	if res is Texture2D:
		result = res as Texture2D
	_cache[path] = result
	return result


## Full 256x256 icon cell, caption text included (menus, tooltips, docs).
static func icon_cell(name: String) -> Texture2D:
	return texture(ICON_CELL_DIR + name + ".tres")


## The illustration alone, without its frame caption - for small HUD slots.
static func icon(name: String) -> Texture2D:
	return texture(ICON_DIR + name + ".tres")


## The square art plate of a barracks card.
static func card_art(id: String) -> Texture2D:
	return texture(CARD_ART_DIR + id + ".tres")


## The whole card face of a barracks card (title, latin, effect, price).
static func card_face(id: String) -> Texture2D:
	return texture(CARD_FACE_DIR + id + ".tres")


## One of the four arena artworks.
static func preview(id: String) -> Texture2D:
	return texture(PREVIEW_DIR + id + ".tres")


## One of the named HUD plates.
static func hud(plate: String) -> Texture2D:
	return texture(HUD_DIR + plate + ".tres")


## A texture node that never fights the container it lands in.
static func picture(tex: Texture2D, size: Vector2, covered: bool = false) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = tex
	rect.custom_minimum_size = size
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	if covered:
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	else:
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return rect


## A square ability icon sized for a HUD slot, or an empty placeholder.
static func icon_picture(name: String, side: int) -> TextureRect:
	var tex := icon(name)
	if tex == null:
		tex = icon_cell(name)
	var extent := side if tex != null else 0
	return picture(tex, Vector2(extent, extent))


## Counts what actually resolved - used by the smoke test and the shot tool.
static func audit() -> Dictionary:
	var missing: Array = []
	var icons := 0
	for name in ABILITY_ICONS:
		if icon(str(name)) == null:
			missing.append("icons/" + str(name))
		else:
			icons += 1
	var cards := 0
	for id in CARD_IDS:
		if card_art(str(id)) == null:
			missing.append("cards/" + str(id))
		else:
			cards += 1
	var previews := 0
	for id in PREVIEW_IDS:
		if preview(str(id)) == null:
			missing.append("previews/" + str(id))
		else:
			previews += 1
	var plates := 0
	for plate in HUD_PLATES:
		if hud(str(plate)) == null:
			missing.append("hud/" + str(plate))
		else:
			plates += 1
	return {
		"icons": icons,
		"cards": cards,
		"previews": previews,
		"hud": plates,
		"missing": missing,
	}
