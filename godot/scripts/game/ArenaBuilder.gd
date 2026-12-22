extends RefCounted
## Builds the amphitheatre out of primitives: sand, masonry wall, stepped stands,
## a bobbing crowd, torch light, braziers and location hazards.

const CrowdScript = preload("res://scripts/game/Crowd.gd")
const ColosseumBuilder = preload("res://scripts/game/ColosseumBuilder.gd")


static func mat(color: Color, rough: float = 0.9, metal: float = 0.0) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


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
	var root = Node3D.new()
	root.name = "Amphitheatre"
	arena.add_child(root)

	var ground_col = Color(str(env["ground"])).darkened(0.14)
	var ground_dark = Color(str(env["ground_dark"])).darkened(0.12)
	var wall_col = Color(str(env["wall"]))
	var tier_col = Color(str(env["tier"]))
	var accent = Color(str(loc["accent"]))

	# ---- sand floor
	var floor_mesh = CylinderMesh.new()
	floor_mesh.top_radius = radius_v
	floor_mesh.bottom_radius = radius_v
	floor_mesh.height = 0.6
	floor_mesh.radial_segments = 72
	var floor_mi = mesh_node(floor_mesh, mat(ground_col, 0.95), Vector3(0, -0.3, 0), root)
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# sand patches for texture
	var patch = CylinderMesh.new()
	patch.top_radius = 1.0
	patch.bottom_radius = 1.0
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
		var pos = Vector3(cos(ang) * rad, 0.012, sin(ang) * rad)
		var sc = randf_range(0.6, 2.6)
		var tr = Transform3D(Basis().scaled(Vector3(sc, 1.0, sc)), pos)
		patch_mm.set_instance_transform(pi, tr)
		var shade = ground_col.lerp(ground_dark, randf_range(0.0, 1.0))
		patch_mm.set_instance_color(pi, shade)
		pi += 1
	var patch_mi = MultiMeshInstance3D.new()
	patch_mi.multimesh = patch_mm
	patch_mi.material_override = mat(Color.WHITE, 0.95)
	patch_mi.material_override.set("vertex_color_use_as_albedo", true)
	root.add_child(patch_mi)

	# ---- SPQR mosaic in the sand
	var mosaic = Label3D.new()
	mosaic.text = "S · P · Q · R"
	mosaic.font_size = 320
	mosaic.pixel_size = 0.012
	mosaic.modulate = Color(accent.r, accent.g, accent.b, 0.12)
	mosaic.outline_size = 0
	mosaic.position = Vector3(0, 0.03, 0)
	mosaic.rotation_degrees = Vector3(-90, 0, 0)
	mosaic.double_sided = true
	mosaic.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mosaic)

	var inner_ring = TorusMesh.new()
	inner_ring.inner_radius = radius_v * 0.94
	inner_ring.outer_radius = radius_v * 0.96
	inner_ring.rings = 48
	inner_ring.ring_segments = 3
	var ring_mi = mesh_node(inner_ring, mat(ground_dark.darkened(0.12), 0.9), Vector3(0, 0.02, 0), root)
	ring_mi.scale = Vector3(1, 0.4, 1)

	# ---- arena wall (segmented masonry)
	var segments = 48
	var wall_r = radius_v + 0.85
	var i = 0
	while i < segments:
		var ang = TAU * float(i) / float(segments)
		var seg = BoxMesh.new()
		seg.size = Vector3(2.0 * TAU * wall_r / float(segments) + 0.05, 3.4, 0.7)
		var shade = wall_col.lerp(Color.BLACK, 0.12 if i % 2 == 0 else 0.22)
		var mi = mesh_node(seg, mat(shade, 0.95), Vector3(cos(ang) * wall_r, 1.7, sin(ang) * wall_r), root)
		mi.rotation.y = -ang + PI * 0.5
		i += 1
	# top rail
	var rail = TorusMesh.new()
	rail.inner_radius = wall_r - 0.2
	rail.outer_radius = wall_r + 0.2
	rail.rings = 64
	rail.ring_segments = 4
	mesh_node(rail, mat(wall_col.lightened(0.1), 0.8), Vector3(0, 3.4, 0), root)

	# ---- stands: stepped rings of masonry segments (never solid discs: a filled
	# cylinder would cap the whole arena and hide the sand from the camera)
	var tier_tops: Array = []
	var tier_depth := 3.2
	var tier_rise := 1.30
	var tier_segs := 44
	var k = 1
	while k <= 4:
		var inner_r = wall_r + tier_depth * float(k - 1)
		var outer_r = wall_r + tier_depth * float(k)
		var mid_r = (inner_r + outer_r) * 0.5
		var top_y = tier_rise * float(k)
		var shade = tier_col.lerp(Color.BLACK, 0.05 * float(k))
		var seg_mat = mat(shade, 0.95)
		var arc_len = 2.0 * PI * mid_r / float(tier_segs) + 0.08
		var t = 0
		while t < tier_segs:
			var tang = TAU * float(t) / float(tier_segs)
			var step_mesh = BoxMesh.new()
			step_mesh.size = Vector3(arc_len, top_y, outer_r - inner_r + 0.02)
			var step = mesh_node(step_mesh, seg_mat, Vector3(cos(tang) * mid_r, top_y * 0.5, sin(tang) * mid_r), root)
			step.rotation.y = -tang + PI * 0.5
			t += 1
		tier_tops.append({"radius": outer_r, "inner": inner_r, "y": top_y})
		k += 1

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
		mesh_node(post, mat(Color("3a2f22"), 0.8, 0.3), post_pos + Vector3(0, 1.2, 0), root)
		var bowl = CylinderMesh.new()
		bowl.top_radius = 0.3
		bowl.bottom_radius = 0.16
		bowl.height = 0.25
		mesh_node(bowl, mat(Color("4a3a28"), 0.7, 0.4), post_pos + Vector3(0, 2.5, 0), root)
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
				var disc = CylinderMesh.new()
				disc.top_radius = hz_radius
				disc.bottom_radius = hz_radius * 0.85
				disc.height = 0.06
				disc.radial_segments = 20
				mesh_node(disc, mat(ground_dark.darkened(0.28), 1.0), pos + Vector3(0, 0.03, 0), root)
				hazards.append({"kind": "slow", "pos": pos, "radius": hz_radius, "slow": float(hz_def.get("slow", 0.5))})
			else:
				var pil = CylinderMesh.new()
				pil.top_radius = hz_radius
				pil.bottom_radius = hz_radius * 1.1
				pil.height = 3.0
				pil.radial_segments = 12
				var pmi = mesh_node(pil, mat(wall_col.lightened(0.05), 0.95), pos + Vector3(0, 1.5, 0), root)
				pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				var cap = BoxMesh.new()
				cap.size = Vector3(hz_radius * 2.6, 0.3, hz_radius * 2.6)
				mesh_node(cap, mat(wall_col.lightened(0.12), 0.9), pos + Vector3(0, 3.0, 0), root)
				hazards.append({"kind": "solid", "pos": pos, "radius": hz_radius * 1.15, "dps": 0.0})
			h += 1

	# ---- banners hanging on the wall
	var banner_angles = [PI * 0.5, PI * 1.5]
	for ba in banner_angles:
		var ang: float = float(ba)
		var b = BoxMesh.new()
		b.size = Vector3(1.2, 1.8, 0.05)
		var bm = mesh_node(b, mat(Color("5a1d18"), 0.9), Vector3(cos(ang) * (wall_r - 0.42), 2.1, sin(ang) * (wall_r - 0.42)), root)
		bm.rotation.y = -ang + PI * 0.5

	return {
		"hazards": hazards,
		"crowd": crowd,
		"flames": flames,
		"lights": lights,
	}


static func _build_fire(root: Node3D, pos: Vector3, hz_radius: float, flames: Array, lights: Array) -> void:
	# wide stone brazier base
	var base = CylinderMesh.new()
	base.top_radius = hz_radius * 0.95
	base.bottom_radius = hz_radius * 0.6
	base.height = 0.5
	base.radial_segments = 14
	mesh_node(base, mat(Color("4e4234"), 0.95), pos + Vector3(0, 0.25, 0), root)
	var bowl = CylinderMesh.new()
	bowl.top_radius = hz_radius * 1.05
	bowl.bottom_radius = hz_radius * 0.9
	bowl.height = 0.45
	bowl.radial_segments = 14
	mesh_node(bowl, mat(Color("5a4a38"), 0.9), pos + Vector3(0, 0.7, 0), root)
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
