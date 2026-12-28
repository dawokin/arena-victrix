extends RefCounted
## Builds the amphitheatre out of primitives: sand, masonry wall, stepped stands,
## a bobbing crowd, torch light, braziers and location hazards.
##
## Round 37 — три задачи, и все три про читаемость арены:
##   1) мерцание. Ни одна грань не делит плоскость с соседней: кладка утоплена
##      в песок, сегменты стен и трибун смещены по высоте и радиусу, плоские
##      настилы (разметка, зоны опасности) взяты из общей лестницы
##      `ArenaLayers.gd` и не пишут глубину;
##   2) контраст: у каждой арены свой материал земли с нормальной картой, у
##      Карфагена — сухой песок и битый песчаник, у Тевтобурга — сырая земля,
##      частокол, сосны и мшистые валуны (никакой «кислотной» зелени);
##   3) мипмапы и анизотропия на всех процедурных текстурах, чтобы песок и
##      камень не «рябили» на ходу камеры.

const PackDressing = preload("res://scripts/game/PackDressing.gd")
const CrowdScript = preload("res://scripts/game/Crowd.gd")
const ColosseumBuilder = preload("res://scripts/game/ColosseumBuilder.gd")
const Layers = preload("res://scripts/game/ArenaLayers.gd")

## Сколько сегментов у стены и трибун: одинаково для всех арен, чтобы толпа,
## лестница высот и проверки геометрии оставались предсказуемыми.
const WALL_SEGMENTS := 48
const TIER_SEGMENTS := 44
const TIER_COUNT := 4

## Материалы земли и камня живут в `ArenaLayers.gd`: у песка и стен обеих арен
## один и тот же процедурный тайл нормалей с мипмапами и анизотропией.
## Обёртки оставлены, чтобы имена вызовов внутри этого файла не разъезжались.
static func ground_mat(color: Color, rough: float = 0.93, freq: float = 0.5,
		bump: float = 0.6, uv_scale: float = 9.0) -> StandardMaterial3D:
	return Layers.ground_mat(color, rough, freq, bump, uv_scale)


static func stone_mat(color: Color, rough: float = 0.93, freq: float = 1.1,
		bump: float = 0.9, uv_scale: float = 3.0) -> StandardMaterial3D:
	return Layers.stone_mat(color, rough, freq, bump, uv_scale)


static func mat(color: Color, rough: float = 0.9, metal: float = 0.0) -> StandardMaterial3D:
	return Layers.solid_mat(color, rough, metal)


static func mesh_node(mesh: Mesh, material: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi


static func build(arena: Node3D, loc: Dictionary, radius_v: float) -> Dictionary:
	# the first location has a hand-built amphitheatre of its own
	if str(loc.get("id", "")) == "colosseum":
		return ColosseumBuilder.build(arena, loc, radius_v)
	var env: Dictionary = loc["env"]
	var loc_id := str(loc.get("id", ""))
	var root = Node3D.new()
	root.name = "Amphitheatre"
	arena.add_child(root)

	var ground_col = Color(str(env["ground"]))
	var ground_dark = Color(str(env["ground_dark"]))
	var wall_col = Color(str(env["wall"]))
	var tier_col = Color(str(env["tier"]))
	var accent = Color(str(loc["accent"]))
	var damp := loc_id == "germania"
	# сухой песок — крупная рябь, сырая земля — мелкая и частая
	var sand_freq: float = 0.6 if damp else 0.34
	var sand_bump: float = 0.85 if damp else 0.55
	var sand_rough: float = 0.95 if damp else 0.9

	# ---- sand floor: top face exactly on FLOOR_Y, body buried in the base plane
	var floor_mesh = CylinderMesh.new()
	floor_mesh.top_radius = radius_v
	floor_mesh.bottom_radius = radius_v
	floor_mesh.height = 0.6
	floor_mesh.radial_segments = 72
	var floor_mat := ground_mat(ground_col, sand_rough, sand_freq, sand_bump, 11.0)
	var floor_mi = mesh_node(floor_mesh, floor_mat, Vector3(0, -0.3, 0), root)
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	floor_mi.name = "SandFloor"

	# кромка песка: тёмная пыль у борта, плоское кольцо на ступени TRIM
	var trim_mi := MeshInstance3D.new()
	trim_mi.name = "SandTrim"
	trim_mi.mesh = Layers.flat_ring(radius_v - 0.28, 0.55, Layers.TRIM_Y, 96)
	trim_mi.material_override = Layers.paint_material(
		Color(ground_dark.r, ground_dark.g, ground_dark.b, 0.55), Layers.PRIO_HAZARD - 8)
	trim_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(trim_mi)

	# sand patches for texture. Каждое пятно стоит на СВОЕЙ ступени высоты
	# (0.006…0.014, шаг 0.03 мм): пятна перекрываются, но никогда не совпадают
	# плоскостью, поэтому песок не «кипит» даже когда камера идёт вдоль земли.
	var patch = CylinderMesh.new()
	patch.top_radius = 1.0
	patch.bottom_radius = 1.04
	patch.height = 0.02
	patch.radial_segments = 10
	var patch_mm = MultiMesh.new()
	patch_mm.transform_format = MultiMesh.TRANSFORM_3D
	patch_mm.use_colors = true
	patch_mm.mesh = patch
	patch_mm.instance_count = 240
	var pi = 0
	while pi < 240:
		var ang = randf() * TAU
		var rad = sqrt(randf()) * (radius_v - 0.8)
		var top_y: float = 0.006 + 0.008 * float(pi) / 239.0
		var pos = Vector3(cos(ang) * rad, top_y - 0.01, sin(ang) * rad)
		var sc = randf_range(0.6, 2.6)
		var tr = Transform3D(Basis().scaled(Vector3(sc, 1.0, sc)), pos)
		patch_mm.set_instance_transform(pi, tr)
		var shade = ground_col.lerp(ground_dark, randf_range(0.15, 1.0))
		patch_mm.set_instance_color(pi, shade)
		pi += 1
	var patch_mi = MultiMeshInstance3D.new()
	patch_mi.name = "SandPatches"
	patch_mi.multimesh = patch_mm
	var patch_mat := ground_mat(Color.WHITE, sand_rough, sand_freq * 1.6, sand_bump * 0.7, 4.0)
	patch_mat.vertex_color_use_as_albedo = true
	patch_mi.material_override = patch_mat
	root.add_child(patch_mi)

	# ---- mosaic in the sand: разметка на ступени MARK, без записи глубины
	var mosaic = Label3D.new()
	mosaic.name = "ArenaMosaic"
	mosaic.text = "CARTHAGO" if loc_id == "carthage" else "TEUTOBURG"
	mosaic.font_size = 320
	mosaic.pixel_size = 0.012
	mosaic.modulate = Color(accent.r, accent.g, accent.b, 0.16)
	mosaic.outline_size = 0
	mosaic.position = Vector3(0, Layers.MARK_Y, 0)
	mosaic.rotation_degrees = Vector3(-90, 0, 0)
	mosaic.double_sided = true
	mosaic.render_priority = Layers.PRIO_MARK
	mosaic.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mosaic)

	# внутреннее кольцо-борозда: плоское, на ступени MARK (раньше — торус,
	# висевший на высоте 0.02 и пересекавшийся с разметкой)
	var inner_mi := MeshInstance3D.new()
	inner_mi.name = "InnerGroove"
	inner_mi.mesh = Layers.flat_ring(radius_v * 0.95, 0.34, Layers.MARK_Y, 96)
	inner_mi.material_override = Layers.paint_material(
		Color(ground_dark.r * 0.8, ground_dark.g * 0.75, ground_dark.b * 0.7, 0.7), Layers.PRIO_MARK)
	inner_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(inner_mi)

	# ---- arena wall: у каждой арены своя — кладка, руины или частокол
	var wall_r = radius_v + 0.85
	if loc_id == "carthage":
		_wall_ruins(root, wall_r, wall_col)
	elif damp:
		_wall_palisade(root, wall_r, wall_col)
	else:
		_wall_masonry(root, wall_r, wall_col)

	# ---- stands: stepped rings of masonry segments (never solid discs: a filled
	# cylinder would cap the whole arena and hide the sand from the camera)
	var tier_tops: Array = []
	var tier_depth := 3.2
	var tier_rise := 1.30
	var k = 1
	while k <= TIER_COUNT:
		var inner_r = wall_r + tier_depth * float(k - 1)
		var outer_r = wall_r + tier_depth * float(k)
		var mid_r = (inner_r + outer_r) * 0.5
		var top_y = tier_rise * float(k)
		var shade = tier_col.lerp(Color.BLACK, 0.05 * float(k))
		var seg_mat := stone_mat(shade, 0.95, 1.3, 0.9, 4.0)
		var arc_len = 2.0 * PI * mid_r / float(TIER_SEGMENTS) + 0.08
		var t = 0
		while t < TIER_SEGMENTS:
			var tang = TAU * float(t) / float(TIER_SEGMENTS)
			var step_mesh = BoxMesh.new()
			# высота с запасом 0.04, позиция на 0.02 ниже: верхняя грань ровно
			# на top_y, но соседние ступени утоплены в предыдущее кольцо
			step_mesh.size = Vector3(arc_len, top_y + 0.04, outer_r - inner_r + 0.02)
			# радиальный «шаг» через одну: торцы соседних блоков больше не
			# лежат в одной плоскости, шов не мерцает
			var rad_jitter: float = 0.012 if t % 2 == 0 else -0.012
			var step = mesh_node(step_mesh, seg_mat,
				Vector3(cos(tang) * (mid_r + rad_jitter), (top_y + 0.04) * 0.5 - 0.02,
					sin(tang) * (mid_r + rad_jitter)), root)
			step.rotation.y = -tang + PI * 0.5
			t += 1
		tier_tops.append({"radius": outer_r, "inner": inner_r, "y": top_y})
		k += 1

	# ---- окружение за трибунами: руины Карфагена или лес Тевтобурга
	if loc_id == "carthage":
		_dress_carthage(root, wall_r + tier_depth * float(TIER_COUNT) + 1.0, radius_v)
	elif damp:
		_dress_germania(root, wall_r + tier_depth * float(TIER_COUNT) + 1.0, radius_v,
			wall_r, tier_tops)

	# ---- Round 45: реквизит паков на верхнем ярусе, за кольцом боя.
	# У учебного полигона своя раскладка: палус, стойки железa, деревянный щит.
	var top_band: Dictionary = tier_tops[TIER_COUNT - 1]
	var dress_id := "training" if bool(arena.get("training_mode")) else loc_id
	PackDressing.dress(root, dress_id, float(top_band["radius"]) + 0.6,
		float(top_band["y"]), radius_v)

	# ---- crowd
	var crowd_instances: Array = []
	var palette = [
		Color("8c3b2f"), Color("3f5d7a"), Color("6b6b4a"), Color("8a6d3b"),
		Color("4a4a52"), Color("7a3f5a"), Color("2f5a4a"), Color("a08050"),
	]
	var c = 0
	while c < 780:
		var band = randi() % 4
		var band_info: Dictionary = tier_tops[band]
		var band_r: float = float(band_info["radius"])
		var inner: float = float(band_info["inner"]) + 0.4
		var ang = randf() * TAU
		var rad = randf_range(inner, band_r - 0.4)
		var pos = Vector3(cos(ang) * rad, float(band_info["y"]), sin(ang) * rad)
		crowd_instances.append({
			"pos": pos,
			"scale": randf_range(0.85, 1.15),
			"yaw": -ang + PI,
			"color": palette[randi() % palette.size()].lerp(Color.WHITE, randf_range(0.0, 0.25)),
		})
		c += 1
	var crowd = CrowdScript.new()
	root.add_child(crowd)
	crowd.setup(crowd_instances)

	# ---- torch posts on the wall
	var flames: Array = []
	var lights: Array = []
	var torch_angles = [0.0, PI * 0.5, PI, PI * 1.5, PI * 0.25, PI * 0.75, PI * 1.25, PI * 1.75]
	for ta in torch_angles:
		var ang: float = float(ta)
		var post_pos = Vector3(cos(ang) * (radius_v + 0.45), 0.0, sin(ang) * (radius_v + 0.45))
		var post = CylinderMesh.new()
		post.top_radius = 0.08
		post.bottom_radius = 0.11
		post.height = 2.4
		# низ столба утоплен на 2 см: он не стоит «на» земле, а врос в неё
		mesh_node(post, stone_mat(Color("3a2f22"), 0.85, 2.0, 0.7, 3.0),
			post_pos + Vector3(0, 1.18, 0), root)
		var bowl = CylinderMesh.new()
		bowl.top_radius = 0.3
		bowl.bottom_radius = 0.16
		bowl.height = 0.25
		mesh_node(bowl, mat(Color("4a3a28"), 0.7, 0.4), post_pos + Vector3(0, 2.48, 0), root)
		var flame = SphereMesh.new()
		flame.radius = 0.19
		flame.height = 0.5
		var fmat = mat(Color("ff8a2a"), 0.4)
		fmat.emission_enabled = true
		fmat.emission = Color("ff7a20")
		fmat.emission_energy_multiplier = 2.4
		var fmi = mesh_node(flame, fmat, post_pos + Vector3(0, 2.75, 0), root)
		flames.append({"node": fmi, "base": 2.75, "seed": randf() * 10.0})
		var l = OmniLight3D.new()
		l.light_color = Color("ff9a4a")
		l.light_energy = 2.6
		l.omni_range = 9.0
		l.shadow_enabled = false
		l.position = post_pos + Vector3(0, 2.9, 0)
		root.add_child(l)
		lights.append({"node": l, "seed": randf() * 10.0})

	# ---- hazards
	var hazards: Array = []
	var hz_list: Array = loc.get("hazards", [])
	for hz in hz_list:
		var hz_def: Dictionary = hz
		var kind = str(hz_def["kind"])
		var count = int(hz_def["count"])
		var ring_frac = float(hz_def.get("ring", 0.6))
		var hz_radius = float(hz_def.get("radius", 1.0))
		var offset = randf() * TAU
		var h = 0
		while h < count:
			var ang = offset + TAU * float(h) / float(count)
			var rad = radius_v * ring_frac
			if kind == "solid":
				rad = radius_v * ring_frac * (0.75 + 0.35 * float(h % 3))
			var pos = Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
			if kind == "fire":
				_build_fire(root, pos, hz_radius, flames, lights)
				hazards.append({"kind": "fire", "pos": pos, "radius": hz_radius, "dps": float(hz_def.get("dps", 20.0))})
			elif kind == "slow":
				# Round 37: зыбучка — ОДИН плоский настил на ступени HAZARD
				# (раньше цилиндр торчал из песка на 6 см и спорил с разметкой,
				# а отдельное кольцо кромки жило в 1.5 мм под ним)
				var disc_mi := MeshInstance3D.new()
				disc_mi.name = "Quicksand"
				disc_mi.mesh = Layers.flat_disc_banded(hz_radius, Layers.HAZARD_Y, 40)
				var dm: Color = ground_dark.darkened(0.45)
				var dmat := Layers.paint_material(
					Color(dm.r, dm.g, dm.b, 0.95), Layers.PRIO_HAZARD)
				dmat.vertex_color_use_as_albedo = true
				disc_mi.material_override = dmat
				disc_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				disc_mi.position = Vector3(pos.x, 0.0, pos.z)
				root.add_child(disc_mi)
				hazards.append({"kind": "slow", "pos": pos, "radius": hz_radius, "slow": float(hz_def.get("slow", 0.5))})
			else:
				var pil = CylinderMesh.new()
				pil.top_radius = hz_radius
				pil.bottom_radius = hz_radius * 1.1
				pil.height = 3.0
				pil.radial_segments = 12
				# колонна вросла в песок: низ на -3 см, верх и капитель ниже
				var pmi = mesh_node(pil, stone_mat(wall_col.lightened(0.05), 0.95, 1.5, 1.0, 2.0),
					pos + Vector3(0, 1.47, 0), root)
				pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				var cap = BoxMesh.new()
				cap.size = Vector3(hz_radius * 2.6, 0.3, hz_radius * 2.6)
				mesh_node(cap, stone_mat(wall_col.lightened(0.12), 0.9, 2.0, 0.8, 2.0),
					pos + Vector3(0, 2.94, 0), root)
				hazards.append({"kind": "solid", "pos": pos, "radius": hz_radius * 1.15, "dps": 0.0})
			h += 1

	# ---- banners hanging on the wall
	var banner_angles = [PI * 0.5, PI * 1.5]
	for ba in banner_angles:
		var ang: float = float(ba)
		var b = BoxMesh.new()
		b.size = Vector3(1.2, 1.8, 0.05)
		var bm = mesh_node(b, mat(Color("5a1d18"), 0.9),
			Vector3(cos(ang) * (wall_r - 0.42), 2.1, sin(ang) * (wall_r - 0.42)), root)
		bm.rotation.y = -ang + PI * 0.5

	return {
		"hazards": hazards,
		"crowd": crowd,
		"flames": flames,
		"lights": lights,
	}


# ------------------------------------------------------------------ стены ---

## Кладка: сегменты через одну выше на 2 см и утоплены в песок на 2 см, поэтому
## ни один блок не делит плоскость с соседом — ни сверху, ни по торцу.
static func _wall_masonry(root: Node3D, wall_r: float, wall_col: Color) -> void:
	var i = 0
	while i < WALL_SEGMENTS:
		var ang = TAU * float(i) / float(WALL_SEGMENTS)
		var seg = BoxMesh.new()
		var h: float = 3.4 + (0.02 if i % 2 == 0 else 0.0)
		seg.size = Vector3(2.0 * TAU * wall_r / float(WALL_SEGMENTS) + 0.05, h + 0.04, 0.7)
		var shade = wall_col.lerp(Color.BLACK, 0.12 if i % 2 == 0 else 0.22)
		var r_off: float = 0.012 if i % 2 == 0 else -0.012
		var mi = mesh_node(seg, stone_mat(shade, 0.95, 1.2, 0.9, 3.0),
			Vector3(cos(ang) * (wall_r + r_off), (h + 0.04) * 0.5 - 0.02, sin(ang) * (wall_r + r_off)), root)
		mi.rotation.y = -ang + PI * 0.5
		i += 1
	# top rail: торус лежит на верхней грани кладки, ни с чем не спорит
	var rail = TorusMesh.new()
	rail.inner_radius = wall_r - 0.2
	rail.outer_radius = wall_r + 0.2
	rail.rings = 64
	rail.ring_segments = 4
	mesh_node(rail, stone_mat(wall_col.lightened(0.1), 0.88, 1.6, 0.7, 3.0), Vector3(0, 3.4, 0), root)


## Руины: та же кладка, но битая — разная высота, провалы, осыпь у подошвы.
## Цвета песчаника из брифа: `#8a7355` и тёмный `#6e5a42`.
static func _wall_ruins(root: Node3D, wall_r: float, wall_col: Color) -> void:
	var stone := Color("8a7355")
	var stone_dark := Color("6e5a42")
	var i = 0
	while i < WALL_SEGMENTS:
		var ang = TAU * float(i) / float(WALL_SEGMENTS)
		# каждый седьмой пролёт обрушен до основания — сквозь него видно горизонт
		var collapsed: bool = i % 7 == 3
		var h: float = 0.55 if collapsed else randf_range(1.7, 3.5)
		var seg = BoxMesh.new()
		seg.size = Vector3(2.0 * TAU * wall_r / float(WALL_SEGMENTS) + 0.06,
			h + 0.1, 0.62 if collapsed else 0.72)
		var shade: Color = stone.lerp(stone_dark, randf() * 0.9)
		if not collapsed:
			shade = shade.lerp(wall_col, 0.18)
		var r_off: float = randf_range(-0.02, 0.02)
		var mi = mesh_node(seg, stone_mat(shade, 0.95, randf_range(0.9, 1.6), 1.05, 2.6),
			Vector3(cos(ang) * (wall_r + r_off), (h + 0.1) * 0.5 - 0.05, sin(ang) * (wall_r + r_off)), root)
		mi.rotation.y = -ang + PI * 0.5
		mi.rotation.z = randf_range(-0.02, 0.02)
		# осыпь: два обломка у подошвы, чуть вдавленных в песок
		if not collapsed and i % 3 == 0:
			var fall := BoxMesh.new()
			var fh: float = randf_range(0.25, 0.5)
			fall.size = Vector3(randf_range(0.7, 1.3), fh, randf_range(0.4, 0.7))
			var fpos := Vector3(cos(ang) * (wall_r - randf_range(0.5, 1.1)), fh * 0.5 - 0.04,
				sin(ang) * (wall_r - randf_range(0.5, 1.1)))
			var fmi = mesh_node(fall, stone_mat(stone_dark.lerp(stone, randf() * 0.5),
				0.96, 1.8, 1.2, 2.0), fpos, root)
			fmi.rotation.y = randf() * TAU
			fmi.rotation.x = randf_range(-0.14, 0.14)
		i += 1


## Частокол Тевтобурга: заострённые брёвна, врытые в земляной вал.
## Дерево не блестит (0.95), кора тёмная, торец — темнее на срезе.
static func _wall_palisade(root: Node3D, wall_r: float, wall_col: Color) -> void:
	var bark := Color("3b2f24")
	# земляной вал под частоколом: два ряда, утопленных в песок
	var bank = CylinderMesh.new()
	bank.top_radius = wall_r + 0.55
	bank.bottom_radius = wall_r + 0.95
	bank.height = 0.5
	bank.radial_segments = 56
	mesh_node(bank, ground_mat(bark.lerp(Color("5c5338"), 0.45), 0.95, 1.2, 1.0, 6.0),
		Vector3(0, 0.19, 0), root)
	var stakes := 96
	var i = 0
	while i < stakes:
		var ang = TAU * float(i) / float(stakes) + 0.01 * sin(float(i) * 7.0)
		var h: float = randf_range(1.85, 2.25)
		var r: float = wall_r - 0.05 + randf_range(-0.03, 0.03)
		var stake = CylinderMesh.new()
		stake.top_radius = 0.055
		stake.bottom_radius = 0.14
		stake.height = h
		stake.radial_segments = 7
		var shade: Color = bark.lerp(wall_col, randf() * 0.5)
		var mi = mesh_node(stake, stone_mat(shade, 0.95, 2.4, 0.8, 2.0),
			Vector3(cos(ang) * r, h * 0.5 - 0.12, sin(ang) * r), root)
		# лёгкий наклон вразнобой: частокол стоит криво, как настоящий
		mi.rotation.x = randf_range(-0.05, 0.05)
		mi.rotation.z = randf_range(-0.05, 0.05)
		i += 1
	# поперечные жерди: две обвязки, каждая на своей высоте
	var t := 0
	while t < 2:
		var y: float = 0.95 + 0.55 * float(t)
		var rail = TorusMesh.new()
		rail.inner_radius = wall_r + 0.10
		rail.outer_radius = wall_r + 0.19
		rail.rings = 72
		rail.ring_segments = 5
		mesh_node(rail, stone_mat(bark.darkened(0.1 + 0.06 * float(t)), 0.95, 2.6, 0.7, 2.0),
			Vector3(0, y, 0), root)
		t += 1


# --------------------------------------------------------------- окружение ---

## Карфаген: разбитые колонны по кругу и обломки архитрава за стеной.
static func _dress_carthage(root: Node3D, ring_r: float, radius_v: float) -> void:
	var stone := Color("8a7355")
	var stone_dark := Color("6e5a42")
	var i = 0
	while i < 9:
		var ang: float = TAU * float(i) / 9.0 + randf_range(-0.12, 0.12)
		var r: float = ring_r + randf_range(0.4, 2.6)
		var base := Vector3(cos(ang) * r, 0.0, sin(ang) * r)
		# ствол снесён на разной высоте: 1.2…3.4 м
		var h: float = randf_range(1.2, 3.4)
		var shaft = CylinderMesh.new()
		shaft.top_radius = 0.42
		shaft.bottom_radius = 0.5
		shaft.height = h
		shaft.radial_segments = 14
		var mi = mesh_node(shaft, stone_mat(stone.lerp(stone_dark, randf() * 0.7),
			0.95, 1.6, 1.1, 2.2), base + Vector3(0, h * 0.5 - 0.06, 0), root)
		mi.rotation.z = randf_range(-0.05, 0.05)
		# барабан, упавший рядом и вдавленный в песок
		var drum = CylinderMesh.new()
		drum.top_radius = 0.42
		drum.bottom_radius = 0.42
		drum.height = randf_range(0.8, 1.6)
		drum.radial_segments = 14
		var dmi = mesh_node(drum, stone_mat(stone_dark.lerp(stone, 0.3), 0.95, 1.7, 1.0, 2.2),
			base + Vector3(randf_range(-1.6, 1.6), 0.34, randf_range(-1.6, 1.6)), root)
		dmi.rotation = Vector3(PI * 0.5, randf() * TAU, 0.0)
		i += 1
	# архитрав: два обломка, лежащих с наклоном
	var j := 0
	while j < 2:
		var ang2: float = PI * (0.3 + 0.9 * float(j))
		var beam = BoxMesh.new()
		beam.size = Vector3(randf_range(2.4, 3.6), 0.5, 0.7)
		var bmi = mesh_node(beam, stone_mat(stone.lerp(stone_dark, 0.5), 0.95, 1.4, 1.0, 2.2),
			Vector3(cos(ang2) * ring_r, 0.28, sin(ang2) * ring_r), root)
		bmi.rotation.y = ang2 + randf_range(-0.3, 0.3)
		bmi.rotation.z = randf_range(-0.08, 0.08)
		j += 1
	# каменная крошка на песке: настоящие камешки, а не плоские наклейки —
	# им нечем мерцать, они лежат на разной высоте и по-разному повёрнуты
	var k := 0
	while k < 30:
		var a3: float = randf() * TAU
		var rr: float = randf_range(radius_v * 0.25, radius_v * 0.98)
		var pebble := SphereMesh.new()
		var pr: float = randf_range(0.07, 0.19)
		pebble.radius = pr
		pebble.height = pr * randf_range(0.5, 0.9)
		pebble.radial_segments = 7
		pebble.rings = 4
		var pmi = mesh_node(pebble, stone_mat(stone.lerp(stone_dark, randf()), 0.95, 2.4, 1.0, 1.4),
			Vector3(cos(a3) * rr, pr * randf_range(0.15, 0.4), sin(a3) * rr), root)
		pmi.rotation.y = randf() * TAU
		k += 1


## Тевтобург: стена леса за частоколом, валуны на валу и мшистая подстилка.
static func _dress_germania(root: Node3D, ring_r: float, radius_v: float,
		wall_r: float, tier_tops: Array) -> void:
	# сосны тремя рядами: плотно у горизонта, реже ближе к арене
	var row := 0
	while row < 3:
		var count := 26 - row * 6
		var i := 0
		while i < count:
			var ang: float = TAU * float(i) / float(count) + randf_range(-0.1, 0.1)
			var r: float = ring_r + float(row) * 4.2 + randf_range(-1.2, 1.2)
			_pine(root, Vector3(cos(ang) * r, 0.0, sin(ang) * r), randf_range(0.85, 1.35))
			i += 1
		row += 1
	# валуны: на валу за частоколом и на трибунах, но не на песке арены
	var b := 0
	while b < 14:
		var ang2: float = randf() * TAU
		var tier: Dictionary = tier_tops[b % tier_tops.size()]
		var rr: float = randf_range(float(tier["inner"]) + 0.5, float(tier["radius"]) - 0.5)
		var boulder := SphereMesh.new()
		boulder.radius = randf_range(0.35, 0.8)
		boulder.height = boulder.radius * randf_range(1.2, 1.7)
		boulder.radial_segments = 10
		boulder.rings = 6
		var bmi = mesh_node(boulder, stone_mat(Color("5d615e").lerp(Color("6d7166"), randf()),
			0.94, 2.2, 1.1, 1.6),
			Vector3(cos(ang2) * rr, float(tier["y"]) + 0.05, sin(ang2) * rr), root)
		bmi.scale = Vector3(randf_range(0.9, 1.4), randf_range(0.7, 1.0), randf_range(0.9, 1.4))
		bmi.rotation.y = randf() * TAU
		b += 1
	# сухая трава у кромки: пучки-конусы, приподнятые над землёй, а не пятна
	# на плоскости — трава обязана читаться силуэтом, а не цветом
	var g := 0
	while g < 44:
		var a3: float = randf() * TAU
		var rr3: float = randf_range(radius_v * 0.55, radius_v * 0.99)
		var th: float = randf_range(0.16, 0.34)
		var tuft := CylinderMesh.new()
		tuft.top_radius = 0.0
		tuft.bottom_radius = randf_range(0.06, 0.12)
		tuft.height = th
		tuft.radial_segments = 5
		var grass := Color("6e6041").lerp(Color("5c5338"), randf())
		var gmi = mesh_node(tuft, mat(grass, 0.95),
			Vector3(cos(a3) * rr3, th * 0.5 - 0.02, sin(a3) * rr3), root)
		gmi.rotation.z = randf_range(-0.25, 0.25)
		g += 1


## Сосна: ствол и три яруса хвои. Хвоя — холодный серо-зелёный (`#2f4734`),
## кора — тёмно-коричневая (`#3b2f24`), никакой «кислотной» зелени.
static func _pine(root: Node3D, pos: Vector3, scale_v: float) -> void:
	var trunk = CylinderMesh.new()
	trunk.top_radius = 0.12 * scale_v
	trunk.bottom_radius = 0.22 * scale_v
	trunk.height = 2.0 * scale_v
	trunk.radial_segments = 8
	mesh_node(trunk, stone_mat(Color("3b2f24"), 0.95, 2.6, 0.9, 2.0),
		pos + Vector3(0, 1.0 * scale_v - 0.08, 0), root)
	var i := 0
	while i < 3:
		var cone = CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = (1.55 - 0.40 * float(i)) * scale_v
		cone.height = (2.3 - 0.32 * float(i)) * scale_v
		cone.radial_segments = 9
		var tint: Color = Color("2f4734").lerp(Color("3c5540"), randf() * 0.45)
		var cm := stone_mat(tint, 0.95, 3.0, 0.7, 2.0)
		cm.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh_node(cone, cm, pos + Vector3(0, (1.85 + 1.28 * float(i)) * scale_v, 0), root)
		i += 1


static func _build_fire(root: Node3D, pos: Vector3, hz_radius: float, flames: Array, lights: Array) -> void:
	# wide stone brazier base
	var base = CylinderMesh.new()
	base.top_radius = hz_radius * 0.95
	base.bottom_radius = hz_radius * 0.6
	base.height = 0.5
	base.radial_segments = 14
	# низ утоплен на 2 см: жаровня вросла в песок и не висит над ним
	mesh_node(base, stone_mat(Color("4e4234"), 0.95, 1.8, 1.0, 2.0), pos + Vector3(0, 0.23, 0), root)
	var bowl = CylinderMesh.new()
	bowl.top_radius = hz_radius * 1.05
	bowl.bottom_radius = hz_radius * 0.9
	bowl.height = 0.45
	bowl.radial_segments = 14
	mesh_node(bowl, stone_mat(Color("5a4a38"), 0.9, 2.2, 0.9, 2.0), pos + Vector3(0, 0.68, 0), root)
	# Round 37: выжженное кольцо вокруг жаровни — плоский настил на ступени
	# HAZARD, чтобы огонь читался на песке и не спорил ни с разметкой, ни с балом
	var scorch := MeshInstance3D.new()
	scorch.name = "BrazierScorch"
	scorch.mesh = Layers.flat_ring(hz_radius * 1.35, hz_radius * 0.55, Layers.HAZARD_Y, 40)
	scorch.material_override = Layers.paint_material(Color(0.09, 0.06, 0.04, 0.72), Layers.PRIO_HAZARD)
	scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scorch.position = pos
	root.add_child(scorch)
	# burning coals
	var coals = SphereMesh.new()
	coals.radius = hz_radius * 0.7
	coals.height = hz_radius * 0.5
	var cmat = mat(Color("ff6a1a"), 0.5)
	cmat.emission_enabled = true
	cmat.emission = Color("ff5a10")
	cmat.emission_energy_multiplier = 2.6
	mesh_node(coals, cmat, pos + Vector3(0, 0.95, 0), root)
	# flame
	var flame = SphereMesh.new()
	flame.radius = hz_radius * 0.45
	flame.height = hz_radius * 1.5
	var fmat = mat(Color("ffa23a"), 0.4)
	fmat.emission_enabled = true
	fmat.emission = Color("ff8a20")
	fmat.emission_energy_multiplier = 3.0
	var fmi = mesh_node(flame, fmat, pos + Vector3(0, 1.4, 0), root)
	flames.append({"node": fmi, "base": 1.4, "seed": randf() * 10.0})
	var l = OmniLight3D.new()
	l.light_color = Color("ff7a2a")
	l.light_energy = 3.4
	l.omni_range = 7.5
	l.shadow_enabled = false
	l.position = pos + Vector3(0, 1.5, 0)
	root.add_child(l)
	lights.append({"node": l, "seed": randf() * 10.0})
