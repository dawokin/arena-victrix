extends RefCounted
## Weapons and shields for the gladiators, authored in a grip frame:
##
##   * weapons — the grip's *middle* is the origin, the blade runs along +Y,
##     the edges are on X and the flat of the blade on Z. `RightHandSocket`
##     (see CharacterRigBuilder._socket_basis) aims +Y forward and 17° up.
##   * shields — the grip is the origin, the convex face looks along +Z and the
##     top edge is +Y. `LeftForearmSocket` aims +Z at the chest normal, and the
##     animator anchors the board in the chest frame, so it stays in front of
##     the torso instead of hanging off the elbow.
##
## Blades, spearheads and axe heads are 20–25% chunkier than a realistic scale:
## from a 60° top-down camera that reads as a clear metal glint instead of a
## pixel-thin line.

const PackAssets = preload("res://scripts/game/PackAssets.gd")

const STEEL := Color("cfd8e6")
const GOLD := Color("e0b44a")
const WOOD := Color("6b4a2a")
const LEATHER := Color("3b2a1c")
const SCUTUM_RED := Color("b3121a")
const PARMA_BLUE := Color("1e3a8a")

## Round 46 — ХВАТ ЩИТА ПО ТИПУ ОРУЖИЯ.
##
## Доска не «плавает в груди»: у каждого стяга своя посадка в сокете
## `LeftForearmSocket`, и она записана здесь, а не подобрана в аниматоре по
## месту. Числа — метры и градусы в системе бойца:
##   ahead  — вынос доски перед грудью в стойке (guard);
##   block  — добавка на блоке (доска поднимается и выходит вперёд);
##   aside  — сдвиг в сторону щитовой руки; 0 ставит доску на центр груди;
##   yaw    — доворот лица доски (положительный — к левому плечу);
##   pitch  — наклон верхней кромки (отрицательный — верх назад);
##   height — высота центра доски над песком.
## Маленькая пармула стоит ближе и выше скутума: иначе она «висит» перед
## грудью, как доска на верёвке.
const SHIELD_FRAMES := {
	"scutum": {"ahead": 0.27, "block": 0.08, "aside": 0.09,
		"yaw": -12.0, "pitch": -3.0, "height": 1.10},
	"parma": {"ahead": 0.21, "block": 0.07, "aside": 0.10,
		"yaw": -10.0, "pitch": -2.0, "height": 1.13},
	"wooden": {"ahead": 0.23, "block": 0.07, "aside": 0.10,
		"yaw": -10.0, "pitch": -2.0, "height": 1.12},
}


## Посадка доски для стиля; неизвестный стиль — скутум.
static func shield_frame(style: String) -> Dictionary:
	if SHIELD_FRAMES.has(style):
		return SHIELD_FRAMES[style]
	return SHIELD_FRAMES["scutum"]


## Стиль щита по оружию в правой руке: с трезубцем и луком — пармула (вторая
## рука занята древком), с остальным — скутум. Сюда же смотрит аниматор.
static func shield_style_for(weapon_kind: String) -> String:
	return "parma" if weapon_kind in ["trident", "bow"] else "scutum"


static func _part(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


static func _box(size: Vector3, mat: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _part(m, mat, pos, parent)


static func _cyl(r: float, h: float, mat: Material, pos: Vector3, parent: Node3D, segs: int = 10) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	m.radial_segments = segs
	return _part(m, mat, pos, parent)


static func _cone(r: float, h: float, mat: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = 0.0
	m.bottom_radius = r
	m.height = h
	m.radial_segments = 10
	return _part(m, mat, pos, parent)


static func _sphere(r: float, mat: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 12
	m.rings = 6
	return _part(m, mat, pos, parent)


static func mat(color: Color, rough: float = 0.5, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


## A blade that curves to one side (falcata, sica): the diamond section of
## MeshKit.prism swept along a parabola, so it is a real curved sword and not
## three overlapping slabs.
static func _curved_blade(length_v: float, half_width: float, thickness: float,
		curve: float, mat_override: Material, parent: Node3D, base_y: float) -> void:
	var rings: Array = []
	var steps := 7
	var i := 0
	while i <= steps:
		var t: float = float(i) / float(steps)
		var y: float = base_y + length_v * t
		var off: float = curve * t * t
		var w: float = half_width * (1.0 - 0.55 * t)
		var th: float = thickness * (1.0 - 0.45 * t)
		rings.append([
			Vector3(off, y, th),
			Vector3(off + w, y, 0.0),
			Vector3(off, y, -th),
			Vector3(off - w, y, 0.0),
		])
		i += 1
	rings.append([
		Vector3(curve, base_y + length_v * 1.05, thickness * 0.05),
		Vector3(curve + half_width * 0.06, base_y + length_v * 1.05, 0.0),
		Vector3(curve, base_y + length_v * 1.05, -thickness * 0.05),
		Vector3(curve - half_width * 0.06, base_y + length_v * 1.05, 0.0),
	])
	_part(MeshKit.prism(rings, Color.WHITE, Color.WHITE), mat_override,
		Vector3.ZERO, parent)


## A cross guard: a bar with a bronze boss in the middle.
static func _guard(parent: Node3D, width: float, y: float, gold: Material) -> void:
	var bar := CylinderMesh.new()
	bar.top_radius = 0.030
	bar.bottom_radius = 0.030
	bar.height = width
	bar.radial_segments = 8
	var bar_mi := _part(bar, gold, Vector3(0, y, 0), parent)
	bar_mi.rotation.z = PI * 0.5
	_sphere(0.034, gold, Vector3(0, y, 0), parent)


## Grip + pommel shared by the hand weapons. Returns the y where the blade starts.
## Four leather wraps, a quillon block and a lathe-turned pommel: the hilt reads
## as a hilt even in a 40-pixel silhouette.
static func _grip(parent: Node3D, trim: Color) -> float:
	# the cylinder is centred on the origin, so mesh (0,0,0) is the middle of the
	# grip — exactly where the fist closes (RightHandSocket sits at the origin)
	_cyl(0.042, 0.2, mat(LEATHER, 0.9), Vector3.ZERO, parent, 10)
	var wrap_mat := mat(trim.darkened(0.20), 0.55, 0.45)
	var wrap_i := 0
	while wrap_i < 4:
		var ry: float = -0.086 + float(wrap_i) * 0.046
		var wrap := CylinderMesh.new()
		wrap.top_radius = 0.0455
		wrap.bottom_radius = 0.0455
		wrap.height = 0.013
		wrap.radial_segments = 12
		var wrap_mi := _part(wrap, wrap_mat, Vector3(0, ry, 0), parent)
		wrap_mi.name = "GripWrap" + str(wrap_i)
		wrap_i += 1
	_box(Vector3(0.15, 0.045, 0.075), mat(GOLD, 0.35, 0.6), Vector3(0, 0.105, 0), parent)
	var pommel := MeshKit.lathe([
		Vector2(0.020, -0.026), Vector2(0.050, -0.010), Vector2(0.052, 0.012),
		Vector2(0.028, 0.028), Vector2(0.0, 0.032),
	], 12, Color.WHITE, Color.WHITE)
	# round 32: the pommel sits so the HILT is symmetric about the socket origin
	# (guard +0.105, pommel -0.112): mesh (0,0,0) is the middle of the grip, i.e.
	# exactly where the fist closes around it
	var pom_mi := _part(pommel, mat(GOLD, 0.30, 0.70), Vector3(0, -0.112, 0), parent)
	pom_mi.name = "Pommel"
	return 0.125


## A raised mid-rib down the middle of a blade: the fuller that turns a flat
## diamond section into a real sword.
static func _rib(parent: Node3D, length_v: float, y0: float, probe: float,
		m: Material) -> void:
	var rib := _box(Vector3(probe * 0.34, length_v, 0.013), m,
		Vector3(0, y0 + length_v * 0.5, 0), parent)
	rib.name = "Fuller"


## Rivets around a shield face, laid out on a circle in the XY plane.
static func _rivets(parent: Node3D, count: int, radius_v: float, z: float,
		size: float, m: Material) -> void:
	var i := 0
	while i < count:
		var a: float = TAU * float(i) / float(count)
		var rv := _sphere(size, m, Vector3(cos(a) * radius_v, sin(a) * radius_v, z), parent)
		rv.name = "Rivet" + str(i)
		i += 1


## Round 35 — серповидное лезвие лабриса: дуга из четырёхгранных сечений,
## сужающаяся к рогам. `side` = ±1 — влево или вправо от древка.
static func _crescent(parent: Node3D, side: float, y: float, m: Material,
		span: float = 0.46, height: float = 0.50) -> void:
	var rings: Array = []
	var steps := 6
	var i := 0
	while i <= steps:
		var t: float = float(i) / float(steps)
		# дуга от обуха к рогу: чем дальше от древка, тем тоньше полотно
		var x: float = side * span * sin(t * PI * 0.86)
		var yy: float = y + (t - 0.5) * height
		var reach: float = span * 0.16 * (1.0 - 0.72 * t)
		var th: float = 0.045 * (1.0 - 0.55 * t) + 0.008
		rings.append([
			Vector3(x, yy, th),
			Vector3(x + side * reach, yy + height * 0.06, 0.0),
			Vector3(x, yy, -th),
			Vector3(x - side * reach, yy - height * 0.06, 0.0),
		])
		i += 1
	_part(MeshKit.prism(rings, Color.WHITE, Color.WHITE), m, Vector3.ZERO, parent)


## Кулачная накладка цестуса: кожаный хват, свинцовые шипы на костяшках и
## бронзовый валик над запястьем. Ставится в КАЖДУЮ руку — это и есть оружие.
static func build_cestus(parent: Node3D, skin: Color, trim: Color) -> Node3D:
	var node := Node3D.new()
	node.name = "Cestus"
	parent.add_child(node)
	var leather := mat(skin.darkened(0.35), 0.9)
	var lead := mat(Color("6d737c"), 0.45, 0.75)
	var brass := mat(trim, 0.35, 0.6)
	# обмотка вокруг кулака
	var wrap_i := 0
	while wrap_i < 3:
		_cyl(0.062, 0.030, leather, Vector3(0, -0.05 + 0.026 * float(wrap_i), 0.012), node, 10)
		wrap_i += 1
	# четыре шипа на костяшках
	var k := 0
	while k < 4:
		var x: float = -0.042 + 0.028 * float(k)
		_sphere(0.017, lead, Vector3(x, 0.052, 0.060), node)
		var spike := _cone(0.014, 0.045, lead, Vector3(x, 0.052, 0.086), node)
		spike.rotation.x = PI * 0.5
		k += 1
	# бронзовая пластина над запястьем
	_box(Vector3(0.105, 0.028, 0.075), brass, Vector3(0, 0.078, 0.010), node)
	return node


static func build_weapon(kind: String, length_v: float, parent: Node3D, steel: StandardMaterial3D, trim: Color) -> Node3D:
	# Round 45 — сначала пак. Если для вида есть настоящая модель (гладиус, пугио,
	# трезубец, рудис), она встаёт в сокет с масштабом от `length_v`; иначе ниже
	# собирается процедурный меш ровно как раньше (hasta, labrys, mace, bow,
	# greatsword, falcata, cestus — под них моделей в паке нет).
	var packed_weapon := PackAssets.spawn_weapon(kind, parent, clampf(length_v, 0.5, 2.6))
	if packed_weapon != null:
		packed_weapon.name = "Weapon"
		# пак-модель приходит со своим металлом: чужой `steel` не навязываем,
		# но рукоять школы всё равно читается цветом накладки
		_paint_grip(packed_weapon, trim)
		add_trail_markers(packed_weapon, length_v)
		return packed_weapon
	var node := Node3D.new()
	node.name = "Weapon"
	parent.add_child(node)
	var len_v := clampf(length_v, 0.5, 2.6)
	var steel_solid := mat(STEEL, 0.26, 0.85)
	var wood := mat(WOOD, 0.85)
	var gold := mat(GOLD, 0.3, 0.65)

	match kind:
		"trident":
			_cyl(0.038, len_v * 1.35, wood, Vector3(0, len_v * 0.55, 0), node, 8)
			var top := len_v * 1.2
			_box(Vector3(0.36, 0.05, 0.05), steel_solid, Vector3(0, top, 0), node)
			for i in 3:
				var px := (float(i) - 1.0) * 0.16
				_part(MeshKit.diamond_blade(0.34, 0.030, 0.014, Color.WHITE, Color.WHITE),
					steel_solid, Vector3(px, top + 0.02, 0), node)
				# side barbs on the outer prongs
				if i != 1:
					var barb := _cone(0.024, 0.12, steel_solid,
						Vector3(px + 0.055 * (1.0 if i == 2 else -1.0), top + 0.12, 0), node)
					barb.rotation.z = -0.85 * (1.0 if i == 2 else -1.0)
			# crossbar balls + socket collar
			for bi in 2:
				_sphere(0.034, gold, Vector3(0.18 * (1.0 if bi == 0 else -1.0), top, 0), node)
			_box(Vector3(0.05, 0.05, 0.12), gold, Vector3(0, 0.02, 0), node)
			var butt := _cone(0.040, 0.18, steel_solid, Vector3(0, -0.10, 0), node)
			butt.rotation.z = PI
		"hasta":
			_cyl(0.042, len_v * 1.6, wood, Vector3(0, len_v * 0.6, 0), node, 8)
			# leaf-shaped head on a socket, with a raised mid-rib
			_part(MeshKit.diamond_blade(0.34, 0.075, 0.022, Color.WHITE, Color.WHITE),
				steel_solid, Vector3(0, len_v * 1.36, 0), node)
			_rib(node, 0.24, len_v * 1.39, 0.075, mat(Color("dbe6f2"), 0.24, 0.9))
			_cyl(0.048, 0.10, gold, Vector3(0, len_v * 1.34, 0), node, 10)
			_cyl(0.044, 0.020, steel_solid, Vector3(0, len_v * 1.28, 0), node, 12)
			_box(Vector3(0.05, 0.06, 0.1), gold, Vector3(0, 0.02, 0), node)
			# sauroter: the bronze butt spike that makes a spear stand in the sand
			var sauro := _cone(0.042, 0.20, steel_solid, Vector3(0, -0.12, 0), node)
			sauro.rotation.z = PI
			_sphere(0.038, gold, Vector3(0, 0.0, 0), node)
		"labrys":
			# Round 35 — настоящее двулезвийное древко: длинный вяз, бронзовые
			# обоймы по концам и два серповидных полотна, а не две доски.
			_cyl(0.048, len_v * 1.30, wood, Vector3(0, len_v * 0.42, 0), node, 10)
			var head_y := len_v * 0.98
			_cyl(0.056, 0.16, gold, Vector3(0, head_y, 0), node, 10)
			_cyl(0.052, 0.05, gold, Vector3(0, head_y - 0.30, 0), node, 10)
			_crescent(node, 1.0, head_y, steel_solid, 0.48, len_v * 0.62)
			_crescent(node, -1.0, head_y, steel_solid, 0.48, len_v * 0.62)
			# рога-навершия на концах древка
			var butt := _cone(0.045, 0.16, gold, Vector3(0, -len_v * 0.22, 0), node)
			butt.rotation.z = PI
		"mace":
			# Round 35 — длинный хват у пятки и ребристое навершие: шесть
			# сужающихся рёбер вокруг ядра, бронзовый воротник под ними.
			_cyl(0.046, len_v * 1.15, wood, Vector3(0, len_v * 0.38, 0), node, 10)
			var mh_y := len_v * 1.02
			_cyl(0.055, 0.07, gold, Vector3(0, mh_y - 0.16, 0), node, 10)
			_sphere(0.115, steel_solid, Vector3(0, mh_y, 0), node)
			for i in 6:
				var a := TAU * float(i) / 6.0
				var flange := _box(Vector3(0.045, 0.20, 0.10), steel_solid,
					Vector3(cos(a) * 0.135, mh_y + sin(a) * 0.135, 0), node)
				flange.rotation.z = -a + PI * 0.5
				flange.scale = Vector3(1.0, 1.0, 0.85)
			_sphere(0.035, gold, Vector3(0, mh_y, 0), node)
			var spike_top := _cone(0.045, 0.14, steel_solid, Vector3(0, mh_y + 0.16, 0), node)
			spike_top.name = "MaceCrown"
			_box(Vector3(0.05, 0.06, 0.1), gold, Vector3(0, 0.02, 0), node)
		"bow":
			var arc := TorusMesh.new()
			arc.inner_radius = 0.26
			arc.outer_radius = 0.31
			arc.rings = 14
			arc.ring_segments = 4
			var arc_mi := _part(arc, mat(WOOD, 0.8), Vector3(0, 0.18, 0), node)
			arc_mi.rotation.y = PI * 0.5
			arc_mi.scale = Vector3(1, 1.35, 1)
			_cyl(0.008, 0.72, mat(Color("d8c9a8"), 0.9), Vector3(0, 0.18, 0.06), node, 4)
		"dagger":
			var base_y := _grip(node, trim)
			_guard(node, 0.16, base_y + 0.01, gold)
			_part(MeshKit.diamond_blade(0.34, 0.048, 0.016, Color.WHITE, Color.WHITE),
				steel_solid, Vector3(0, base_y + 0.03, 0), node)
			_rib(node, 0.24, base_y + 0.06, 0.048, mat(Color("dbe6f2"), 0.24, 0.9))
		"greatsword":
			var base_y2 := _grip(node, trim)
			_guard(node, 0.28, base_y2 + 0.01, gold)
			_part(MeshKit.diamond_blade(len_v * 0.95, 0.078, 0.024, Color.WHITE, Color.WHITE),
				steel_solid, Vector3(0, base_y2 + 0.03, 0), node)
			_rib(node, len_v * 0.78, base_y2 + 0.09, 0.078, mat(Color("dbe6f2"), 0.24, 0.9))
			# side rings on the quillons
			for sl in [-1.0, 1.0]:
				_sphere(0.030, gold, Vector3(0.145 * float(sl), base_y2 + 0.01, 0), node)
		"cestus", "fist", "unarmed", "caestus":
			# кулачное оружие: накладка-цестус вместо клинка
			_cyl(0.042, 0.16, mat(LEATHER, 0.9), Vector3.ZERO, node, 10)
			_box(Vector3(0.10, 0.055, 0.09), gold, Vector3(0, 0.055, 0.02), node)
			var knuckle := _sphere(0.052, steel_solid, Vector3(0, 0.085, 0.045), node)
			knuckle.name = "Knuckle"
			var kv := 0
			while kv < 3:
				var kx: float = -0.030 + 0.030 * float(kv)
				_sphere(0.014, steel_solid, Vector3(kx, 0.105, 0.070), node)
				kv += 1
		"falcata":
			# Round 35 — крюковая фальката: клинок уходит вперёд дугой, а на
			# последней трети загибается внутрь — режущая кромка снаружи, обух
			# сзади, острие смотрит на противника. Один цельный свар.
			var base_y3 := _grip(node, trim)
			_box(Vector3(0.20, 0.07, 0.085), gold, Vector3(0, base_y3 + 0.02, 0), node)
			_curved_blade(len_v * 0.88, 0.080, 0.021, 0.105, steel_solid, node, base_y3 + 0.04)
			# крюк на конце: короткий обратный загиб, которым и «рвут»
			var hook := _part(MeshKit.diamond_blade(0.16, 0.032, 0.016, Color.WHITE, Color.WHITE),
				steel_solid, Vector3(0.105, base_y3 + 0.04 + len_v * 0.90, 0), node)
			hook.rotation.z = -1.15
			hook.name = "Hook"
			# гарда с кольцом под указательный палец
			_guard(node, 0.14, base_y3 + 0.01, gold)
			var ring_guard := TorusMesh.new()
			ring_guard.inner_radius = 0.030
			ring_guard.outer_radius = 0.042
			ring_guard.rings = 12
			ring_guard.ring_segments = 5
			var ring_mi := _part(ring_guard, gold, Vector3(0.055, base_y3 + 0.06, 0), node)
			ring_mi.rotation.y = PI * 0.5
			ring_mi.name = "GuardRing"
			var spine_rib := _box(Vector3(0.016, len_v * 0.62, 0.012),
				mat(Color("dbe6f2"), 0.24, 0.9),
				Vector3(0.030, base_y3 + 0.04 + len_v * 0.34, 0), node)
			spine_rib.name = "Fuller"
			spine_rib.rotation.z = -0.10
		_:
			# gladius: diamond section, cross guard, ball pommel, needle point
			var base_y4 := _grip(node, trim)
			_guard(node, 0.24, base_y4 + 0.01, gold)
			var blade := _part(
				MeshKit.diamond_blade(len_v * 0.92, 0.068, 0.022, Color.WHITE, Color.WHITE),
				steel_solid, Vector3(0, base_y4 + 0.03, 0), node)
			blade.name = "Blade"
			_rib(node, len_v * 0.70, base_y4 + 0.09, 0.068, mat(Color("dbe6f2"), 0.24, 0.9))
			# round balls on the guard tips: the classic gladius silhouette
			for sl2 in [-1.0, 1.0]:
				_sphere(0.028, gold, Vector3(0.125 * float(sl2), base_y4 + 0.01, 0), node)

	# keep the shared steel material so weapon glow / hit flash still works
	for child in node.get_children():
		var mi: MeshInstance3D = child as MeshInstance3D
		if mi != null and mi.material_override is StandardMaterial3D:
			var m: StandardMaterial3D = mi.material_override
			if m.albedo_color.is_equal_approx(STEEL):
				mi.material_override = steel
	add_trail_markers(node, length_v)
	return node


## Round 48 — точки привязки шлейфа (`WeaponTrail3D`).
##
## Меч, копьё, лабрис и молот растут вдоль **+Y** от хвата; клинок идёт от
## четверти длины до острия. Те же 0.25 / 1.0 длины, что рисовала прежняя
## рукописная лента, поэтому след встаёт на место один в один — но теперь его
## считает `WeaponTrail3D`, а не сам боец.
##
## Маркеры живут внутри меша оружия: при смене оружия старый узел удаляется
## вместе с ними, а `Fighter` заново берёт их по именам.
static func add_trail_markers(weapon: Node3D, length_v: float) -> void:
	if weapon == null:
		return
	var blade := clampf(length_v, 0.5, 2.6)
	var base := Marker3D.new()
	base.name = "TrailBase"
	base.position = Vector3(0.0, blade * 0.25, 0.0)
	weapon.add_child(base)
	var tip := Marker3D.new()
	tip.name = "TrailTip"
	tip.position = Vector3(0.0, blade, 0.0)
	weapon.add_child(tip)
	# метаданные — на случай, если узел ищут не по имени, а по рукояти
	weapon.set_meta("trail_base", base)
	weapon.set_meta("trail_tip", tip)


## Shields are curved sheets, not boards: `scutum` is a cylinder segment that
## wraps around the bearer (96°), `parma` is a shallow dome. Both are built in
## one frame — **grip on the origin, convex face along +Z, top edge +Y** — with
## the rim pulled back to z = 0, so the board always cradles the fist and never
## ends up sideways behind the back.
static func build_shield(style: String, parent: Node3D, cloth_col: Color) -> Node3D:
	# Round 45 — щиты пака (scutum / parmula / деревянный) ставятся как есть:
	# выпуклая сторона у них уже по +Z, рукоять в начале координат.
	var packed_shield := PackAssets.spawn_shield(style, parent)
	if packed_shield != null:
		packed_shield.name = "Shield"
		if cloth_col != Color(0, 0, 0, 0):
			_tint_cloth(packed_shield, cloth_col)
		_calibrate_grip(packed_shield, style)
		return packed_shield
	var node := Node3D.new()
	node.name = "Shield"
	parent.add_child(node)
	node.set_meta("shield_style", style)
	var face := mat(SCUTUM_RED if cloth_col == Color(0, 0, 0, 0) else cloth_col, 0.72)
	face.cull_mode = BaseMaterial3D.CULL_DISABLED
	var gold := mat(GOLD, 0.3, 0.65)
	var brass := mat(Color("8a6a2a"), 0.4, 0.7)
	var back := mat(Color("4a3826"), 0.9)

	if style == "parma":
		# round shield: a shallow dome that bulges along +Z, rim ring, umbo.
		# `lathe` revolves around +Y, so a +90° pitch about X maps it to +Z.
		var dome_profile := [
			Vector2(0.34, 0.0), Vector2(0.315, 0.020), Vector2(0.24, 0.045),
			Vector2(0.12, 0.062), Vector2(0.0, 0.070),
		]
		var dome := MeshKit.lathe(dome_profile, 28, cloth_col.darkened(0.25), cloth_col, false, true)
		var dome_mi := _part(dome, face, Vector3.ZERO, node)
		dome_mi.rotation.x = PI * 0.5
		var rim := TorusMesh.new()
		rim.inner_radius = 0.325
		rim.outer_radius = 0.365
		rim.rings = 32
		rim.ring_segments = 6
		var rim_mi := _part(rim, gold, Vector3(0, 0, 0.004), node)
		rim_mi.rotation.x = PI * 0.5
		# leather facing bands + a ring of rivets, sitting on the dome shell
		for band_a in [0.0, PI * 0.5, PI, PI * 1.5]:
			var spoke := _box(Vector3(0.030, 0.310, 0.012), face,
				Vector3(cos(float(band_a)) * 0.155, sin(float(band_a)) * 0.155, 0.030), node)
			spoke.rotation.z = float(band_a) - PI * 0.5
			spoke.name = "ShieldSpoke"
		_rivets(node, 16, 0.330, 0.014, 0.011, brass)
		_sphere(0.085, brass, Vector3(0, 0, 0.058), node)
		_sphere(0.040, gold, Vector3(0, 0, 0.104), node)
		var umbo_ring := TorusMesh.new()
		umbo_ring.inner_radius = 0.082
		umbo_ring.outer_radius = 0.098
		umbo_ring.rings = 18
		umbo_ring.ring_segments = 5
		_part(umbo_ring, brass, Vector3(0, 0, 0.052), node)
	else:
		# scutum: a 0.86 x 0.54 m curved sheet on a 0.36 m radius. `lathe_arc`
		# bows towards -Z, so a PI yaw turns the convex side to +Z; `arc_z` then
		# slides the shell forward until the rim plane sits on z = 0 and the apex
		# on z = 0.12 — the board cradles the fist instead of hanging off it.
		var radius_v := 0.36
		var arc_z: float = 0.12 - radius_v
		var sheet := MeshKit.lathe_arc(radius_v, 0.43, 96.0, 20,
			cloth_col.darkened(0.30), cloth_col, 5)
		var sheet_mi := _part(sheet, face, Vector3(0, 0, arc_z), node)
		sheet_mi.rotation.y = PI
		# top and bottom rims follow the same curve
		for band_y in [0.43, -0.43]:
			var band := MeshKit.lathe_arc(radius_v + 0.008, 0.028, 96.0, 20,
				GOLD.darkened(0.20), GOLD, 1)
			var band_mi := _part(band, gold, Vector3(0, float(band_y), arc_z), node)
			band_mi.rotation.y = PI
		# vertical spine of the legionary shield, standing 6 mm proud of the shell
		var spine := MeshKit.lathe_arc(radius_v + 0.012, 0.40, 16.0, 8,
			GOLD.darkened(0.30), GOLD, 2)
		var spine_mi := _part(spine, gold, Vector3(0, 0, arc_z - 0.006), node)
		spine_mi.rotation.y = PI
		# bronze wings + umbo, both seated on the convex face
		_sphere(0.105, brass, Vector3(0, 0, 0.108), node)
		_sphere(0.048, gold, Vector3(0, 0, 0.182), node)
		for wing in [-1.0, 1.0]:
			var wing_mi := _box(Vector3(0.16, 0.05, 0.03), gold,
				Vector3(0.13 * float(wing), 0, 0.095), node)
			wing_mi.rotation.y = -0.22 * float(wing)
		# painted emblem: four studs on the red field, above and below the boss
		var stud_i := 0
		while stud_i < 4:
			var sy: float = 0.17 if stud_i < 2 else -0.17
			var sx: float = 0.085 * (1.0 if stud_i % 2 == 0 else -1.0)
			var stud_mi := _sphere(0.026, brass, Vector3(sx, sy, 0.106), node)
			stud_mi.name = "Rivet" + str(stud_i)
			stud_i += 1
		# rivets down the spine and along both bands
		var rv_i := 0
		while rv_i < 6:
			var ry2: float = -0.34 + float(rv_i) * 0.136
			var rv_mi := _sphere(0.013, brass, Vector3(0, ry2, 0.126), node)
			rv_mi.name = "Rivet" + str(rv_i + 4)
			rv_i += 1
		# leather edging on the curved sides
		for edge in [-1.0, 1.0]:
			var edge_mi := _part(MeshKit.lathe_arc(radius_v + 0.006, 0.40, 10.0, 6,
				Color("3a2a1a"), Color("4a3520"), 3), back, Vector3(0, 0, arc_z), node)
			edge_mi.rotation.y = PI + 0.72 * float(edge)
		# grip bar and hand grip on the back, straddling the origin of the fist
		_box(Vector3(0.34, 0.11, 0.03), back, Vector3(0, 0.02, -0.014), node)
		var grip := _cyl(0.032, 0.26, back, Vector3(0, 0.02, -0.040), node, 8)
		grip.rotation.z = PI * 0.5
	return node


## Round 45 — цвет школы на пак-модели. Материал дублируется: у GLB он общий с
## оригиналом ресурса, и без копии один боец перекрасил бы всех.
static func _tint_cloth(root: Node3D, col: Color) -> void:
	for mi in PackAssets.mesh_instances(root):
		var m: Material = mi.material_override
		if m == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
			m = mi.mesh.surface_get_material(0)
		if m is StandardMaterial3D:
			var std: StandardMaterial3D = (m as StandardMaterial3D).duplicate()
			std.albedo_color = col
			mi.material_override = std


## Накладка на рукоять: тонкое золотое кольцо у самого хвата, чтобы колористика
## школы (золото/сталь) читалась и на импортированном клинке.
static func _paint_grip(root: Node3D, trim: Color) -> void:
	if trim.a < 0.05:
		return
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = trim
	ring_mat.metallic = 0.75
	ring_mat.roughness = 0.32
	var ring := CylinderMesh.new()
	ring.top_radius = 0.045
	ring.bottom_radius = 0.045
	ring.height = 0.035
	ring.radial_segments = 12
	var mi := MeshInstance3D.new()
	mi.name = "GripTrim"
	mi.mesh = ring
	mi.material_override = ring_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


## Round 46 — калибровка хвата импортированной доски.
##
## У GLB своя внутренняя система координат: рукоять не обязана лежать в нуле.
## Здесь она зануляется — задняя плоскость доски встаёт ровно в начало
## координат `LeftForearmSocket`, лицо смотрит по +Z, а стиль пишется в мета,
## чтобы аниматор взял правильную посадку (`SHIELD_FRAMES`).
static func _calibrate_grip(board: Node3D, style: String) -> void:
	board.set_meta("shield_style", style)
	var fit: Dictionary = PackAssets.SHIELDS.get(style, {})
	var grip_z: float = float(fit.get("z", 0.0))
	# уже применено в `PackAssets.spawn_shield` (сдвиг ставится на корень
	# инстанса), здесь только докладываем калибровку в мета для тестов
	board.set_meta("grip_z", grip_z)
	board.set_meta("grip_fixed", true)
