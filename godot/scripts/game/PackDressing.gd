extends RefCounted
## Round 45 — реквизит третьих паков на аренах.
##
## Правила, которые нельзя нарушать (см. `godot/docs/arenas.ru.md`):
##   * декор стоит ТОЛЬКО за кольцом боя: `r >= fight_r + 1.0`, поэтому ни одна
##     колонна не ловит удар и не режет арену пополам;
##   * низ любой модели выше плоскости песка (y = 0) и выше разметки
##     (`ArenaLayers.MARK_Y = 0.015`): подставка стоит на 2 см, поэтому ни одна
##     грань не лежит в одной плоскости с песком и разметкой — мерцать нечему;
##   * у декора нет коллизий вообще: это MeshInstance3D, а не StaticBody3D,
##     значит невидимых стен за кольцом боя не появляется.
##
## Раскладка задана таблицей: арена → список [вид, id, доля круга, сдвиг, масштаб].
## Доля круга, а не градусы, — чтобы декор не сбивался в кучу при смене радиуса.

const PackAssets = preload("res://scripts/game/PackAssets.gd")

## Высота подставки: выше песка (0.0) и выше разметки (0.015).
const REST_Y := 0.02

## kinds: banner / prop / rack / stand / brazier
const RECIPES := {
	"colosseum": [
		["banner", "lion", 0.125, 0.0, 1.0],
		["banner", "eagle", 0.375, 0.0, 1.0],
		["banner", "laurel", 0.625, 0.0, 1.0],
		["banner", "standard", 0.875, 0.0, 1.0],
		["rack", "", 0.0625, 0.6, 1.0],
		["rack", "", 0.5625, 0.6, 1.0],
		["stand", "scutum", 0.25, 0.5, 1.0],
		["stand", "parma", 0.75, 0.5, 1.0],
		["prop", "statue", 0.5, 0.4, 0.9],
		["prop", "fountain", 0.0, 0.5, 0.8],
	],
	"carthage": [
		["prop", "statue", 0.05, 0.3, 1.0],
		["prop", "fountain", 0.55, 0.6, 0.9],
		["prop", "anvil", 0.28, 0.4, 1.0],
		["banner", "standard", 0.4, 0.2, 1.0],
		["banner", "laurel", 0.78, 0.2, 1.0],
		["rack", "", 0.66, 0.5, 1.0],
		["brazier", "", 0.9, 0.4, 1.0],
	],
	"germania": [
		["banner", "standard", 0.1, 0.2, 1.0],
		["banner", "standard", 0.6, 0.3, 1.0],
		["banner", "eagle", 0.85, 0.2, 1.0],
		["prop", "palus", 0.33, 0.3, 1.0],
		["prop", "anvil", 0.45, 0.4, 1.0],
		["rack", "", 0.5, 0.4, 1.0],
		["brazier", "", 0.7, 0.5, 1.0],
	],
	"training": [
		["prop", "palus", 0.1, 0.3, 1.0],
		["prop", "palus", 0.35, 0.4, 1.0],
		["prop", "anvil", 0.6, 0.3, 1.0],
		["prop", "fountain", 0.85, 0.5, 0.85],
		["banner", "lion", 0.22, 0.2, 1.0],
		["banner", "laurel", 0.72, 0.2, 1.0],
		["rack", "", 0.47, 0.4, 1.0],
		["stand", "wooden", 0.95, 0.3, 1.0],
	],
}

## Доспехи и шлемы разложены по стойкам: 14 предметов на 5 стоек, каждый
## показан хотя бы один раз. Порядок фиксирован, чтобы арены выглядели
## одинаково в каждом забеге.
const RACK_ITEMS := [
	["murmillo_helmet", "imperial_cuirass", "ocrea"],
	["thraex_helmet", "bronze_shoulder", "manica"],
	["dimachaerus_helmet", "lorica_cuirass", "galerus"],
	["leather_shoulder", "arm_wraps", "leg_wraps"],
	["harness", "loincloth"],
]

## С какой стойки начинается арена: пять стоек на четыре арены, и ни одна
## вещь пака не повторяется дважды, пока не показаны все 14.
const RACK_START := {"colosseum": 0, "carthage": 2, "germania": 4, "training": 3}


## Ставит весь декор арены. `ring_r` — радиус кольца, `ring_y` — высота пола на
## этом кольце (0 у песка, высота верхнего яруса на трибунах), `fight_r` —
## радиус боя: ближе него декор не встаёт никогда.
static func dress(parent: Node3D, loc_id: String, ring_r: float, ring_y: float,
		fight_r: float) -> Node3D:
	if parent == null:
		return null
	var recipe: Array = RECIPES.get(loc_id, RECIPES["training"])
	var root := Node3D.new()
	root.name = "PackDecor"
	parent.add_child(root)
	root.set_meta("loc", loc_id)
	root.set_meta("ring_r", ring_r)
	root.set_meta("fight_r", fight_r)
	var counts: Dictionary = {}
	var rack_index := int(RACK_START.get(loc_id, 0))
	for entry in recipe:
		var kind := str(entry[0])
		var id := str(entry[1])
		var ang: float = TAU * float(entry[2])
		var r: float = maxf(fight_r + 1.0, ring_r + float(entry[3]))
		var sc: float = float(entry[4])
		var pos := Vector3(cos(ang) * r, ring_y + REST_Y, sin(ang) * r)
		# модели паков смотрят в +Z/-Z собственной оси: разворачиваем лицом к центру
		var yaw: float = -ang + PI * 0.5
		var node: Node3D = null
		match kind:
			"banner":
				node = PackAssets.spawn_banner(id, root, pos, yaw, sc)
			"prop":
				node = PackAssets.spawn_prop(id, root, pos, yaw, sc)
			"rack":
				node = _rack(root, rack_index, pos, yaw, sc)
				rack_index += 1
			"stand":
				node = _shield_stand(root, id, pos, yaw, sc)
			"brazier":
				node = _brazier(root, pos, sc)
		if node != null:
			counts[id if kind != "rack" and kind != "brazier" else kind] = \
				int(counts.get(id if kind != "rack" and kind != "brazier" else kind, 0)) + 1
	root.set_meta("counts", counts)
	return root


## Стойка армарной: две деревянные стойки, перекладина и три предмета железа,
## развешанных на перекладине. Всё — меши, тел и коллизий нет.
static func _rack(parent: Node3D, index: int, pos: Vector3, yaw: float,
		scale_v: float) -> Node3D:
	var items: Array = RACK_ITEMS[index % RACK_ITEMS.size()]
	var node := Node3D.new()
	node.name = "ArmourRack" + str(index)
	node.position = pos
	node.rotation.y = yaw
	node.scale = Vector3(scale_v, scale_v, scale_v)
	parent.add_child(node)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("4a3524")
	wood.roughness = 0.85
	var half := 1.15
	for side in [-1.0, 1.0]:
		var post := BoxMesh.new()
		post.size = Vector3(0.11, 2.15, 0.11)
		var mi := MeshInstance3D.new()
		mi.name = "Post" + ("L" if side < 0.0 else "R")
		mi.mesh = post
		mi.material_override = wood
		mi.position = Vector3(side * half, 1.075, 0.0)
		node.add_child(mi)
	var bar := BoxMesh.new()
	bar.size = Vector3(half * 2.0 + 0.12, 0.09, 0.09)
	var bar_mi := MeshInstance3D.new()
	bar_mi.name = "Crossbar"
	bar_mi.mesh = bar
	bar_mi.material_override = wood
	bar_mi.position = Vector3(0.0, 2.05, 0.0)
	node.add_child(bar_mi)
	var slot := 0
	for piece in items:
		var x: float = (float(slot) - 1.0) * 0.72
		var item: Node3D = PackAssets.spawn_armour(str(piece), node,
			Vector3(x, 1.62, 0.0), 0.0, 0.9)
		if item != null:
			item.rotation.x = -0.15
		slot += 1
	return node


## Щит на подставке: наклонная деревянная рама и настоящая доска из пака,
## прислонённая к ней. Так на арене видны и скутум, и пармула, и деревянный щит.
static func _shield_stand(parent: Node3D, style: String, pos: Vector3, yaw: float,
		scale_v: float) -> Node3D:
	var node := Node3D.new()
	node.name = "ShieldStand_" + style
	node.position = pos
	node.rotation.y = yaw
	node.scale = Vector3(scale_v, scale_v, scale_v)
	parent.add_child(node)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("573f28")
	wood.roughness = 0.9
	var rail := BoxMesh.new()
	rail.size = Vector3(0.9, 0.1, 0.1)
	var rail_mi := MeshInstance3D.new()
	rail_mi.name = "Rail"
	rail_mi.mesh = rail
	rail_mi.material_override = wood
	rail_mi.position = Vector3(0.0, 0.16, 0.0)
	node.add_child(rail_mi)
	var board: Node3D = PackAssets.spawn_shield(style, node)
	if board != null:
		board.name = "Board"
		# наклон назад, как настоящий щит, оставленный у стены
		board.position = Vector3(0.0, 0.62, 0.06)
		board.rotation.x = -0.30
		board.scale = Vector3(0.95, 0.95, 0.95)
	return node


## Жаровня пака с углями и тёплым светом: огонь в ней не анимируется (это декор
## за кольцом боя), но силуэт и свет читаются с камеры сверху.
static func _brazier(parent: Node3D, pos: Vector3, scale_v: float) -> Node3D:
	var node: Node3D = PackAssets.spawn_prop("brazier", parent, pos, 0.0, scale_v)
	if node == null:
		return null
	node.name = "DecorBrazier"
	var coal_mat := StandardMaterial3D.new()
	coal_mat.albedo_color = Color("ff8a2a")
	coal_mat.emission_enabled = true
	coal_mat.emission = Color("ff6a14")
	coal_mat.emission_energy_multiplier = 2.4
	var i := 0
	while i < 5:
		var sphere := SphereMesh.new()
		sphere.radius = 0.10
		sphere.height = 0.12
		sphere.radial_segments = 8
		sphere.rings = 4
		var mi := MeshInstance3D.new()
		mi.name = "Coal" + str(i)
		mi.mesh = sphere
		mi.material_override = coal_mat
		var a: float = TAU * float(i) / 5.0
		mi.position = Vector3(cos(a) * 0.20, 1.16, sin(a) * 0.20)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
		i += 1
	var light := OmniLight3D.new()
	light.name = "Glow"
	light.light_color = Color("ff9a4a")
	light.light_energy = 1.6
	light.omni_range = 7.0
	light.shadow_enabled = false
	light.position = Vector3(0.0, 1.6, 0.0)
	node.add_child(light)
	return node
