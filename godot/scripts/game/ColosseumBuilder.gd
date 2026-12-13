extends RefCounted
## The first location, "The Colosseum": a 20 m sand disc with the SPQR emblem,
## concentric raking grooves, four ribbed stone braziers at the diagonals,
## travertine stands with arched vomitoria, banners and a 240-strong crowd.
##
## Returns { hazards, flames, lights, crowd } exactly like ArenaBuilder.

const CrowdScript = preload("res://scripts/game/Crowd.gd")

const SAND := Color("d4a96a")
const SAND_OUTER := Color("c39a5e")
const TRAVERTINE := Color("dfd3be")
const TRAVERTINE_DARK := Color("c7b79c")
const STONE := Color("4a423b")
const STONE_RIB := Color("5c5249")
const EMBER := Color("ff5a1f")
const BANNER_RED := Color("b3121a")
const BANNER_GOLD := Color("e0b44a")

const CROWD_PALETTE := [
	Color("c0392b"), Color("2f5d9e"), Color("2f7a4f"), Color("c98b32"),
	Color("e8e0d0"), Color("7a3f5a"), Color("3d3d46"), Color("a03c2f"),
]


static func mat(color: Color, rough: float = 0.9, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


static func emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.5
	return m


static func _add(mesh: Mesh, material: Material, pos: Vector3, parent: Node3D, name: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	if name != "":
		mi.name = name
	parent.add_child(mi)
	return mi


static func _disc(radius_v: float, height_v: float, material: Material, pos: Vector3, parent: Node3D, segs: int = 64) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = radius_v
	m.bottom_radius = radius_v
	m.height = height_v
	m.radial_segments = segs
	return _add(m, material, pos, parent)


static func _ring(radius_v: float, width: float, material: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = radius_v - width * 0.5
	t.outer_radius = radius_v + width * 0.5
	t.rings = 72
	t.ring_segments = 5
	return _add(t, material, pos, parent)


static func build(arena: Node3D, loc: Dictionary, radius_v: float) -> Dictionary:
	var root := Node3D.new()
	root.name = "Colosseum"
	arena.add_child(root)

	var sand_r: float = radius_v + 1.5  # 20 m with the default 18.5 m play radius

	# ---------------------------------------------------------------- sand
	# warm golden gradient built from nested discs: brighter centre, shadowed rim
	var base := _disc(sand_r, 0.6, mat(SAND_OUTER, 0.98), Vector3(0, -0.31, 0), root, 80)
	base.name = "SandBase"
	var mid := _disc(sand_r * 0.74, 0.02, mat(SAND.darkened(0.04), 0.97), Vector3(0, 0.004, 0), root, 72)
	mid.name = "SandMid"
	var inner := _disc(sand_r * 0.42, 0.02, mat(SAND, 0.96), Vector3(0, 0.008, 0), root, 64)
	inner.name = "SandInner"
	# soft podium shadow just inside the wall
	var rim_shadow := _ring(sand_r - 0.3, 0.62, mat(Color(0.42, 0.33, 0.22, 1.0).darkened(0.25), 1.0), Vector3(0, 0.012, 0), root)
	rim_shadow.material_override = _shadow_material()

	# scattered lighter/darker sand patches for texture
	var patch := CylinderMesh.new()
	patch.top_radius = 1.0
	patch.bottom_radius = 1.0
	patch.height = 0.02
	patch.radial_segments = 10
	var patch_mm := MultiMesh.new()
	patch_mm.transform_format = MultiMesh.TRANSFORM_3D
	patch_mm.use_colors = true
	patch_mm.mesh = patch
	patch_mm.instance_count = 260
	var p := 0
	while p < 260:
		var ang := randf() * TAU
		var rad := sqrt(randf()) * (sand_r - 1.2)
		var pos := Vector3(cos(ang) * rad, 0.014, sin(ang) * rad)
		var sc := randf_range(0.7, 3.1)
		patch_mm.set_instance_transform(p, Transform3D(Basis().scaled(Vector3(sc, 1.0, sc)), pos))
		patch_mm.set_instance_color(p, SAND.lerp(SAND_OUTER, randf_range(0.0, 1.0)))
		p += 1
	var patch_mi := MultiMeshInstance3D.new()
	patch_mi.multimesh = patch_mm
	patch_mi.material_override = mat(Color.WHITE, 0.97)
	patch_mi.material_override.set("vertex_color_use_as_albedo", true)
	root.add_child(patch_mi)

	# concentric raking grooves
	for groove_r in [6.5, 11.5, 16.8]:
		var gr := _ring(float(groove_r), 0.1, mat(SAND_OUTER.darkened(0.28), 1.0), Vector3(0, 0.016, 0), root)
		gr.name = "Groove" + str(int(float(groove_r) * 10.0))

	# ------------------------------------------------------------ SPQR seal
	var seal_y := 0.02
	var outer_ring := _ring(2.8, 0.12, mat(BANNER_GOLD.darkened(0.15), 0.65, 0.35), Vector3(0, seal_y, 0), root)
	outer_ring.name = "SealRingOuter"
	var inner_ring := _ring(2.42, 0.07, mat(BANNER_GOLD.darkened(0.3), 0.7, 0.3), Vector3(0, seal_y, 0), root)
	inner_ring.name = "SealRingInner"
	var emblem := Label3D.new()
	emblem.name = "SPQR"
	emblem.text = "S · P · Q · R"
	emblem.font_size = 260
	emblem.pixel_size = 0.0085
	emblem.modulate = Color(0.45, 0.32, 0.16, 0.55)
	emblem.outline_size = 0
	emblem.position = Vector3(0, seal_y + 0.004, 0.15)
	emblem.rotation_degrees = Vector3(-90, 0, 0)
	emblem.double_sided = true
	emblem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(emblem)
	# laurel ticks around the seal
	var tick := 0
	while tick < 24:
		var ta := TAU * float(tick) / 24.0
		var tick_mesh := BoxMesh.new()
		tick_mesh.size = Vector3(0.16, 0.012, 0.05)
		var tm := _add(tick_mesh, mat(BANNER_GOLD.darkened(0.2), 0.7, 0.3),
			Vector3(cos(ta) * 3.15, seal_y, sin(ta) * 3.15), root)
		tm.rotation.y = -ta
		tick += 1

	# ----------------------------------------------------------------- wall
	var wall_r: float = sand_r + 0.6
	var segments := 56
	var s_i := 0
	while s_i < segments:
		var wa := TAU * float(s_i) / float(segments)
		var seg := BoxMesh.new()
		seg.size = Vector3(2.0 * PI * wall_r / float(segments) + 0.06, 3.2, 0.8)
		var shade := TRAVERTINE_DARK.lerp(Color.BLACK, 0.06 if s_i % 2 == 0 else 0.13)
		var mi := _add(seg, mat(shade, 0.95), Vector3(cos(wa) * wall_r, 1.6, sin(wa) * wall_r), root)
		mi.rotation.y = -wa + PI * 0.5
		s_i += 1
	# parapet rail
	var rail := TorusMesh.new()
	rail.inner_radius = wall_r - 0.26
	rail.outer_radius = wall_r + 0.26
	rail.rings = 72
	rail.ring_segments = 4
	_add(rail, mat(TRAVERTINE, 0.85), Vector3(0, 3.2, 0), root)

	# --------------------------------------------------------------- stands
	var tier_tops: Array = []
	var tier_depth := 3.3
	var tier_rise := 1.25
	var tier_segs := 52
	var k := 1
	while k <= 4:
		var inner_r: float = wall_r + tier_depth * float(k - 1)
		var outer_r: float = wall_r + tier_depth * float(k)
		var mid_r: float = (inner_r + outer_r) * 0.5
		var top_y: float = tier_rise * float(k)
		var shade := TRAVERTINE.lerp(Color.BLACK, 0.04 * float(k))
		var step_mat := mat(shade, 0.92)
		var arc_len := 2.0 * PI * mid_r / float(tier_segs) + 0.08
		var t := 0
		while t < tier_segs:
			var ta2 := TAU * float(t) / float(tier_segs)
			var step_mesh := BoxMesh.new()
			step_mesh.size = Vector3(arc_len, top_y, outer_r - inner_r + 0.02)
			var step := _add(step_mesh, step_mat, Vector3(cos(ta2) * mid_r, top_y * 0.5, sin(ta2) * mid_r), root)
			step.rotation.y = -ta2 + PI * 0.5
			# every sixth segment is an arched vomitorium opening
			if t % 6 == 0:
				var arch := BoxMesh.new()
				arch.size = Vector3(arc_len * 0.55, top_y * 0.62, 0.35)
				_add(arch, mat(Color("241d16"), 1.0), Vector3(cos(ta2) * (mid_r + (outer_r - inner_r) * 0.5), top_y * 0.34, sin(ta2) * (mid_r + (outer_r - inner_r) * 0.5)), root)
			t += 1
		tier_tops.append({"radius": outer_r, "inner": inner_r, "y": top_y})
		k += 1

	# banners on the inner faces of the stands
	var banner_angles := [PI * 0.25, PI * 0.75, PI * 1.25, PI * 1.75]
	var b_i := 0
	for ba in banner_angles:
		var ang2: float = float(ba)
		var bm := BoxMesh.new()
		bm.size = Vector3(0.9, 1.5, 0.06)
		var bcol := BANNER_RED if b_i % 2 == 0 else BANNER_GOLD
		var banner := _add(bm, mat(bcol, 0.85), Vector3(cos(ang2) * (wall_r + 0.1), 2.2, sin(ang2) * (wall_r + 0.1)), root)
		banner.rotation.y = -ang2 + PI * 0.5
		var trim_mesh := BoxMesh.new()
		trim_mesh.size = Vector3(0.98, 0.12, 0.08)
		var trim_mi := _add(trim_mesh, mat(BANNER_GOLD if b_i % 2 == 0 else BANNER_RED, 0.5, 0.4),
			Vector3(cos(ang2) * (wall_r + 0.1), 2.95, sin(ang2) * (wall_r + 0.1)), root)
		trim_mi.rotation.y = -ang2 + PI * 0.5
		b_i += 1

	# ----------------------------------------------------------------- crowd
	var crowd_instances: Array = []
	var c := 0
	while c < 240:
		var band := c % 4
		var band_info: Dictionary = tier_tops[band]
		var band_inner: float = float(band_info["inner"]) + 0.35
		var band_outer: float = float(band_info["radius"]) - 0.3
		var ca := randf() * TAU
		var cr := randf_range(band_inner, band_outer)
		crowd_instances.append({
			"pos": Vector3(cos(ca) * cr, float(band_info["y"]), sin(ca) * cr),
			"scale": randf_range(0.85, 1.15),
			"yaw": -ca + PI,
			"color": CROWD_PALETTE[randi() % CROWD_PALETTE.size()].lerp(Color.WHITE, randf_range(0.0, 0.3)),
		})
		c += 1
	var crowd = CrowdScript.new()
	crowd.name = "Crowd"
	root.add_child(crowd)
	crowd.setup(crowd_instances)

	# -------------------------------------------------------------- braziers
	var hazards: Array = []
	var flames: Array = []
	var lights: Array = []
	var brazier_r := 11.8
	var brazier_angles := [PI * 0.25, PI * 0.75, PI * 1.25, PI * 1.75]
	for bangle in brazier_angles:
		var ang3: float = float(bangle)
		var bpos := Vector3(cos(ang3) * brazier_r, 0.0, sin(ang3) * brazier_r)
		# ribbed stone bowl
		var bowl := CylinderMesh.new()
		bowl.top_radius = 1.05
		bowl.bottom_radius = 0.62
		bowl.height = 0.85
		bowl.radial_segments = 16
		_add(bowl, mat(STONE, 0.95), bpos + Vector3(0, 0.42, 0), root)
		var foot := CylinderMesh.new()
		foot.top_radius = 0.62
		foot.bottom_radius = 0.78
		foot.height = 0.3
		foot.radial_segments = 12
		_add(foot, mat(STONE.darkened(0.12), 0.98), bpos + Vector3(0, 0.15, 0), root)
		var rib := 0
		while rib < 12:
			var ra := TAU * float(rib) / 12.0
			var rib_mesh := BoxMesh.new()
			rib_mesh.size = Vector3(0.12, 0.8, 0.16)
			var rib_mi := _add(rib_mesh, mat(STONE_RIB, 0.92),
				bpos + Vector3(cos(ra) * 0.9, 0.45, sin(ra) * 0.9), root)
			rib_mi.rotation.y = -ra
			rib += 1
		# molten core
		var core := SphereMesh.new()
		core.radius = 0.72
		core.height = 0.5
		core.radial_segments = 16
		core.rings = 6
		var core_mi := _add(core, emissive(EMBER, 2.8), bpos + Vector3(0, 0.86, 0), root)
		core_mi.name = "BrazierCore"
		core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# flame tongue on top (animated by Arena._animate_fires)
		var flame := SphereMesh.new()
		flame.radius = 0.34
		flame.height = 0.95
		flame.radial_segments = 12
		flame.rings = 6
		var flame_mi := _add(flame, emissive(Color("ff8a2a"), 2.2), bpos + Vector3(0, 1.25, 0), root)
		flame_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flames.append({"node": flame_mi, "base": 1.25, "seed": randf() * 10.0})
		# embers
		var ember_i := 0
		while ember_i < 5:
			var ember := SphereMesh.new()
			ember.radius = 0.06
			ember.height = 0.12
			ember.radial_segments = 6
			ember.rings = 3
			var ea := randf() * TAU
			var emi := _add(ember, emissive(Color("ffb066"), 1.6),
				bpos + Vector3(cos(ea) * randf_range(0.3, 0.7), 1.3 + randf() * 0.5, sin(ea) * randf_range(0.3, 0.7)), root)
			emi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			flames.append({"node": emi, "base": emi.position.y, "seed": randf() * 12.0})
			ember_i += 1
		# warm light
		var light := OmniLight3D.new()
		light.light_color = Color("ff9a4a")
		light.light_energy = 2.8
		light.omni_range = 10.0
		light.shadow_enabled = false
		light.position = bpos + Vector3(0, 1.5, 0)
		root.add_child(light)
		lights.append({"node": light, "seed": randf() * 10.0})
		hazards.append({"kind": "fire", "pos": bpos, "radius": 1.35, "dps": 22.0})

	return {
		"hazards": hazards,
		"flames": flames,
		"lights": lights,
		"crowd": crowd,
		"sand_radius": sand_r,
	}


static func _shadow_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.08, 0.05, 0.02, 0.42)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
