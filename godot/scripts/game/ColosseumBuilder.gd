extends RefCounted
## The first location, "The Colosseum": a 20 m sand disc with the SPQR emblem,
## concentric raking grooves, four ribbed stone braziers at the diagonals,
## travertine stands with arched vomitoria, banners and a 240-strong crowd.
##
## Returns { hazards, flames, lights, crowd } exactly like ArenaBuilder.

const CrowdScript = preload("res://scripts/game/Crowd.gd")

const SAND := Color("cf9f62")
const SAND_OUTER := Color("b3844f")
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


## A completely flat annulus lying in the sand plane. All decorations are drawn
## with these instead of torus/cylinder stacks: nothing intersects the ground, so
## no z-fighting, no shadow acne, no flicker while the camera moves.
static func _flat_ring(radius_v: float, width: float, material: Material, y_pos: float, parent: Node3D, segs: int = 84) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r0: float = radius_v - width * 0.5
	var r1: float = radius_v + width * 0.5
	var i := 0
	while i < segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var v00 := d0 * r0
		var v01 := d0 * r1
		var v10 := d1 * r0
		var v11 := d1 * r1
		for v in [v00, v01, v11, v00, v11, v10]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v.x, v.z))
			st.add_vertex(Vector3(v.x, y_pos, v.z))
		i += 1
	var mi := _add(st.commit(), material, Vector3.ZERO, parent)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Procedural sand: one continuous disc, mottled in world space by a noise
## texture, darkened towards the wall. Nothing is layered on top of it.
static func _sand_material(sand_r: float) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = SAND_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.028
	noise.fractal_octaves = 3
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.generate_mipmaps = true
	sm.set_shader_parameter("noise_tex", tex)
	sm.set_shader_parameter("sand_a", SAND)
	sm.set_shader_parameter("sand_b", SAND_OUTER)
	sm.set_shader_parameter("sand_radius", sand_r)
	return sm


const SAND_SHADER := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 sand_a : source_color = vec4(0.81, 0.62, 0.38, 1.0);
uniform vec4 sand_b : source_color = vec4(0.70, 0.52, 0.31, 1.0);
uniform float sand_radius = 20.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	float big = texture(noise_tex, p * 0.052).r;
	float small = texture(noise_tex, p * 0.19).r;
	float mott = smoothstep(0.30, 0.80, big) * 0.62 + small * 0.38;
	vec3 col = mix(sand_a.rgb, sand_b.rgb, mott);
	float r = clamp(length(p) / sand_radius, 0.0, 1.0);
	col *= mix(1.04, 0.58, smoothstep(0.60, 1.0, r));
	col *= 0.965 + 0.07 * texture(noise_tex, p * 0.85).r;
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.18;
}
"""


static func build(arena: Node3D, loc: Dictionary, radius_v: float) -> Dictionary:
	var root := Node3D.new()
	root.name = "Colosseum"
	arena.add_child(root)

	var sand_r: float = radius_v + 1.5  # 20 m with the default 18.5 m play radius

	# ---------------------------------------------------------------- sand
	# ONE disc with a procedural shader: mottled in world space, darkened at the
	# rim. No stacked plates and no patch instances -> nothing to z-fight.
	var sand_mat := _sand_material(sand_r)
	var base := _disc(sand_r, 0.6, sand_mat, Vector3(0, -0.30, 0), root, 96)
	base.name = "Sand"
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	base.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	# podium shadow: baked into the shader rim, plus one flat band for contrast
	var rim_shadow := _flat_ring(sand_r - 0.34, 0.66, _shadow_material(), 0.004, root)
	rim_shadow.name = "PodiumShadow"

	# concentric raking grooves
	for groove_r in [6.5, 11.5, 16.8]:
		var gr := _flat_ring(float(groove_r), 0.11, mat(SAND_OUTER.darkened(0.30), 1.0), 0.006, root)
		gr.name = "Groove" + str(int(float(groove_r) * 10.0))

	# ------------------------------------------------------------ SPQR seal
	var seal_y := 0.02
	var outer_ring := _flat_ring(2.8, 0.13, mat(BANNER_GOLD.darkened(0.15), 0.65, 0.35), seal_y, root)
	outer_ring.name = "SealRingOuter"
	var inner_ring := _flat_ring(2.42, 0.08, mat(BANNER_GOLD.darkened(0.3), 0.7, 0.3), seal_y, root)
	inner_ring.name = "SealRingInner"
	var emblem := Label3D.new()
	emblem.name = "SPQR"
	emblem.text = "S · P · Q · R"
	emblem.font_size = 300
	emblem.pixel_size = 0.0026
	emblem.modulate = Color(0.34, 0.23, 0.11, 0.78)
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
		tick_mesh.size = Vector3(0.26, 0.008, 0.075)
		var tm := _add(tick_mesh, mat(BANNER_GOLD.lightened(0.08), 0.55, 0.35),
			Vector3(cos(ta) * 3.15, seal_y + 0.006, sin(ta) * 3.15), root)
		tm.rotation.y = -ta
		tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tm.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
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
		core.radius = 0.6
		core.height = 0.34
		core.radial_segments = 16
		core.rings = 6
		var core_mi := _add(core, emissive(EMBER, 1.25), bpos + Vector3(0, 0.74, 0), root)
		core_mi.name = "BrazierCore"
		core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# flame tongue on top (animated by Arena._animate_fires)
		var flame := SphereMesh.new()
		flame.radius = 0.26
		flame.height = 0.72
		flame.radial_segments = 12
		flame.rings = 6
		var flame_mi := _add(flame, emissive(Color("ff7a20"), 1.1), bpos + Vector3(0, 1.1, 0), root)
		flame_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flames.append({"node": flame_mi, "base": 1.1, "seed": randf() * 10.0})
		# embers
		var ember_i := 0
		while ember_i < 5:
			var ember := SphereMesh.new()
			ember.radius = 0.06
			ember.height = 0.12
			ember.radial_segments = 6
			ember.rings = 3
			var ea := randf() * TAU
			var emi := _add(ember, emissive(Color("ffb066"), 0.9),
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
