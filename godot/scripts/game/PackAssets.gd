extends RefCounted
## Round 45 — сторонние паки в игре. Один манифест на всё: где лежит файл, как
## он встаёт в сокет, сколько он весит в метрах и чем красится иконка.
##
## Паки (см. `CREDITS.md`):
##   * Obilis — Roman Gladiator 3D Asset Pack: оружие, щиты, доспехи, шлемы,
##     знамёна и пропсы арены (`.glb`, материалы и текстуры внутри файла);
##   * sownddddd — Ancient Rome Icon Pack: 46 серых иконок 256×256.
##
## Почему манифест, а не россыпь `preload`: у каждой модели своя длина по Y и
## свой «хват» (где рукоять относительно нуля). Числа ниже измерены по bbox из
## самих `.glb`, поэтому масштаб оружия считается от игровой длины клинка
## (`weapon_len`), а не подбирается на глаз. Если файла нет (пак не выкачан),
## `spawn_*` возвращает `null`, и вызывающий код остаётся на процедурном меше —
## игра без паков работает ровно как раньше.

const MODELS := "res://assets/models/obilis_gladiators/GLB/"
const ICONS := "res://assets/icons/ancient_rome/Grayscale_Icons/All_Icons/"

## Оружие: id вида → модель пака.
##   len  — длина модели по +Y (bbox), метры;
##   grip — сдвиг по +Y, чтобы кисть взяла рукоять, а не гарду;
##   yaw  — доворот вокруг Y, если клинок в паке смотрит не туда.
const WEAPONS := {
	"sword": {"path": MODELS + "Weapons_and_Shields/Gladius_Sword.glb",
		"len": 0.85, "grip": 0.045},
	"dagger": {"path": MODELS + "Weapons_and_Shields/Pugio_Dagger.glb",
		"len": 0.535, "grip": 0.03},
	"trident": {"path": MODELS + "Weapons_and_Shields/Retiarius_Trident.glb",
		"len": 1.84, "grip": 0.0},
	"rudis": {"path": MODELS + "Weapons_and_Shields/Starter_Wooden_Sword.glb",
		"len": 0.779, "grip": 0.02},
	"sica": {"path": MODELS + "Weapons_and_Shields/Thraex_Sica.glb",
		"len": 0.753, "grip": 0.02},
}

## Щиты: стиль → модель. Сокет щита ждёт выпуклую сторону по +Z и рукоять в
## начале координат, поэтому сдвиг по Z только убирает толщину доски.
## `z` — калибровка хвата: сдвиг по +Z, который ставит ЗАДНЮЮ плоскость доски
## на начало координат сокета. Числа взяты из bbox моделей (scutum z -0.089…0.142,
## parmula -0.075…0.08, деревянный -0.035…0.115): раньше доска стояла на
## 10–11 см позади хвата и «проваливалась» в торс — это и было неестественное
## поведение щита.
const SHIELDS := {
	"scutum": {"path": MODELS + "Weapons_and_Shields/Scutum_Shield.glb",
		"len": 1.162, "width": 0.72, "z": 0.089},
	"parma": {"path": MODELS + "Weapons_and_Shields/Thraex_Parmula_Shield.glb",
		"len": 0.618, "width": 0.518, "z": 0.075},
	"wooden": {"path": MODELS + "Weapons_and_Shields/Starter_Wooden_Shield.glb",
		"len": 0.767, "width": 0.544, "z": 0.035},
}

## Пропсы арены: bbox снизу ровно на нуле, поэтому ставятся как есть.
const PROPS := {
	"brazier": {"path": MODELS + "Arena_and_Villa_Props/Arena_Brazier.glb",
		"height": 1.514, "radius": 0.48},
	"palus": {"path": MODELS + "Arena_and_Villa_Props/Training_Palus.glb",
		"height": 1.905, "radius": 0.6},
	"statue": {"path": MODELS + "Arena_and_Villa_Props/Villa_Statue.glb",
		"height": 2.673, "radius": 0.52},
	"anvil": {"path": MODELS + "Arena_and_Villa_Props/Smith_Anvil.glb",
		"height": 0.969, "radius": 0.54},
	"fountain": {"path": MODELS + "Arena_and_Villa_Props/Atrium_Fountain.glb",
		"height": 1.9, "radius": 1.15},
}

## Знамёна и штандарты: длинные полотнища по 3.8–3.9 м, ставятся у стены.
const BANNERS := {
	"lion": {"path": MODELS + "Banners_and_Standards/Banner_Golden_Lion.glb",
		"height": 3.89, "width": 1.73},
	"eagle": {"path": MODELS + "Banners_and_Standards/Banner_Imperial_Eagle.glb",
		"height": 3.837, "width": 1.8},
	"laurel": {"path": MODELS + "Banners_and_Standards/Banner_Senate_Laurel.glb",
		"height": 3.915, "width": 1.644},
	"standard": {"path": MODELS + "Banners_and_Standards/Eagle_Standard.glb",
		"height": 2.801, "width": 0.924},
}

## Доспехи и шлемы: на бойца не надеваются (в паках нет тела под них — только
## железо), поэтому висят на стойках у стены, как в настоящей армарной.
const ARMOUR := {
	"murmillo_helmet": {"path": MODELS + "Armor_and_Helmets/Murmillo_Helmet.glb",
		"height": 0.556},
	"thraex_helmet": {"path": MODELS + "Armor_and_Helmets/Thraex_Helmet.glb",
		"height": 0.638},
	"dimachaerus_helmet": {"path": MODELS + "Armor_and_Helmets/Dimachaerus_Helmet.glb",
		"height": 0.509},
	"imperial_cuirass": {"path": MODELS + "Armor_and_Helmets/Imperial_Gold_Cuirass.glb",
		"height": 0.628},
	"lorica_cuirass": {"path": MODELS + "Armor_and_Helmets/Iron_Lorica_Cuirass.glb",
		"height": 0.582},
	"bronze_shoulder": {"path": MODELS + "Armor_and_Helmets/Bronze_Shoulder_Plate.glb",
		"height": 0.31},
	"leather_shoulder": {"path": MODELS + "Armor_and_Helmets/Leather_Shoulder_Plate.glb",
		"height": 0.291},
	"manica": {"path": MODELS + "Armor_and_Helmets/Manica_Arm_Guard.glb",
		"height": 0.445},
	"galerus": {"path": MODELS + "Armor_and_Helmets/Retiarius_Galerus.glb",
		"height": 0.572},
	"ocrea": {"path": MODELS + "Armor_and_Helmets/Ocrea_Greave.glb",
		"height": 0.502},
	"arm_wraps": {"path": MODELS + "Armor_and_Helmets/Leather_Arm_Wraps.glb",
		"height": 0.41},
	"leg_wraps": {"path": MODELS + "Armor_and_Helmets/Leather_Leg_Wraps.glb",
		"height": 0.439},
	"harness": {"path": MODELS + "Armor_and_Helmets/Leather_Chest_Harness.glb",
		"height": 0.512},
	"loincloth": {"path": MODELS + "Armor_and_Helmets/Starter_Loincloth.glb",
		"height": 0.357},
}

## Иконки: id → файл пака (все 46, серые, красятся modulate). Таблица полная,
## чтобы аудит видел каждую иконку пака, а не только задействованные.
const ICON_FILES := [
	"item_arena_trident", "item_colosseum", "item_denarius_coin", "item_eagle_standard",
	"item_emperor_bust", "item_gladius", "item_jupiter_bolt", "item_legionary_character",
	"item_legionary_helmet", "item_lightning_scutum", "item_racing_chariot",
	"item_red_glazed_bowl", "item_roman_altar", "item_roman_ballista",
	"item_roman_bath_pool", "item_roman_domus", "item_roman_laurel_crown",
	"item_roman_leaf_column", "item_roman_marble_block", "item_roman_mortar",
	"item_roman_olive_tree", "item_roman_plow", "item_roman_smith_hammer",
	"item_roman_storage_chest", "item_roman_toga", "item_roman_war_galley",
	"item_roman_wax_tablet", "item_roman_wheat", "item_scored_bread",
	"item_segmented_armor", "item_senate_hall", "item_she_wolf_statue",
	"item_wine_amphora", "ui_arrow_up", "ui_attack", "ui_build", "ui_confirm",
	"ui_daily_reward", "ui_divine_power", "ui_friends", "ui_health", "ui_inventory",
	"ui_map", "ui_rebirth", "ui_settings", "ui_shop",
]

static var _scenes: Dictionary = {}
static var _textures: Dictionary = {}


## ------------------------------------------------------------------ модели

static func scene(path: String) -> PackedScene:
	if _scenes.has(path):
		return _scenes[path] as PackedScene
	var result: PackedScene = null
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is PackedScene:
			result = res as PackedScene
	_scenes[path] = result
	return result


static func has_weapon(kind: String) -> bool:
	return WEAPONS.has(kind) and scene(str(WEAPONS[kind]["path"])) != null


static func has_shield(style: String) -> bool:
	return SHIELDS.has(style) and scene(str(SHIELDS[style]["path"])) != null


## Оружие в сокет: модель масштабируется от игровой длины клинка, кисть берёт
## рукоять. Возвращает узел или `null`, если модели нет.
static func spawn_weapon(kind: String, parent: Node3D, length_v: float) -> Node3D:
	if not has_weapon(kind):
		return null
	var fit: Dictionary = WEAPONS[kind]
	return _spawn(fit, parent, "WeaponModel", length_v / maxf(0.05, float(fit["len"])),
		Vector3(0.0, float(fit.get("grip", 0.0)), 0.0), 0.0)


static func spawn_shield(style: String, parent: Node3D) -> Node3D:
	if not has_shield(style):
		return null
	var fit: Dictionary = SHIELDS[style]
	return _spawn(fit, parent, "ShieldModel", 1.0,
		Vector3(0.0, 0.0, float(fit.get("z", 0.0))), 0.0)


static func spawn_prop(id: String, parent: Node3D, pos: Vector3, yaw: float = 0.0,
		scale_v: float = 1.0) -> Node3D:
	if not PROPS.has(id):
		return null
	return _spawn(PROPS[id], parent, "Prop_" + id, scale_v, pos, yaw)


static func spawn_banner(id: String, parent: Node3D, pos: Vector3, yaw: float = 0.0,
		scale_v: float = 1.0) -> Node3D:
	if not BANNERS.has(id):
		return null
	# имя не начинается с «Banner»: так называются полотнища на стене Колизея,
	# и смоук-тест проверяет именно их радиус
	return _spawn(BANNERS[id], parent, "PackBanner_" + id, scale_v, pos, yaw)


static func spawn_armour(id: String, parent: Node3D, pos: Vector3, yaw: float = 0.0,
		scale_v: float = 1.0) -> Node3D:
	if not ARMOUR.has(id):
		return null
	return _spawn(ARMOUR[id], parent, "Armour_" + id, scale_v, pos, yaw)


## Общий путь: инстанс, масштаб, сдвиг, поворот, регистрация материалов под
## вспышку урона. Материалы дублируются, иначе одна вспышка перекрасила бы все
## такие же модели на арене.
static func _spawn(fit: Dictionary, parent: Node3D, name: String, scale_v: float,
		offset: Vector3, yaw: float) -> Node3D:
	var packed := scene(str(fit["path"]))
	if packed == null or parent == null:
		return null
	var inst: Node3D = packed.instantiate()
	if inst == null:
		return null
	inst.name = name
	parent.add_child(inst)
	var s: float = maxf(0.01, scale_v)
	inst.scale = Vector3(s, s, s)
	inst.position = offset
	if yaw != 0.0:
		inst.rotation.y = yaw
	inst.set_meta("pack_path", str(fit["path"]))
	# Внутренние имена GLB («Banner_Golden_Lion», «Arena_Brazier») не должны
	# сталкиваться с проверками арены, которые ищут узлы по имени: полотнища на
	# стене Колизея зовутся `Banner*`, и чужое знамя на трибуне ломало бы их счёт.
	var mesh_index := 0
	for mi in mesh_instances(inst):
		mi.name = "PackMesh" + str(mesh_index)
		mesh_index += 1
	return inst


## Материалы модели — по одной копии на инстанс, чтобы вспышка урона и чернила
## не разъезжались между бойцами. Возвращает пары [material, base_color].
static func flash_materials(inst: Node3D) -> Array:
	var out: Array = []
	for mi in mesh_instances(inst):
		var m: Material = mi.material_override
		if m == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
			m = mi.mesh.surface_get_material(0)
		if m is StandardMaterial3D:
			var std: StandardMaterial3D = (m as StandardMaterial3D).duplicate()
			mi.material_override = std
			out.append([std, std.albedo_color])
		elif m is BaseMaterial3D:
			mi.material_override = m
	return out


static func mesh_instances(root: Node) -> Array:
	var out: Array = []
	if root == null:
		return out
	for child in root.get_children():
		if child is MeshInstance3D:
			out.append(child)
		out.append_array(mesh_instances(child))
	return out


## ------------------------------------------------------------------ иконки

static func icon_texture(id: String) -> Texture2D:
	if _textures.has(id):
		return _textures[id] as Texture2D
	var result: Texture2D = null
	var path := ICONS + id + ".png"
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Texture2D:
			result = res as Texture2D
	_textures[id] = result
	return result


## Готовый `TextureRect`: серая иконка пака, покрашенная в палитру игры.
## `side` — сторона в пикселях, `tint` — цвет (серый пак красится как есть).
static func icon_picture(id: String, side: int, tint: Color = Color.WHITE) -> TextureRect:
	var tex := icon_texture(id)
	if tex == null:
		return null
	var rect := TextureRect.new()
	rect.texture = tex
	rect.modulate = tint
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(side, side)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## ------------------------------------------------------------------ аудит

## Все пути манифеста — для контент-аудита: он проверяет, что каждый файл на
## месте, и что ни одна модель не забыта.
static func model_paths() -> Array:
	var out: Array = []
	for table in [WEAPONS, SHIELDS, PROPS, BANNERS, ARMOUR]:
		for key in table.keys():
			out.append(str(table[key]["path"]))
	return out


static func icon_paths() -> Array:
	var out: Array = []
	for id in ICON_FILES:
		out.append(ICONS + str(id) + ".png")
	return out


static func counts() -> Dictionary:
	return {
		"weapons": WEAPONS.size(), "shields": SHIELDS.size(), "props": PROPS.size(),
		"banners": BANNERS.size(), "armour": ARMOUR.size(), "icons": ICON_FILES.size(),
	}
