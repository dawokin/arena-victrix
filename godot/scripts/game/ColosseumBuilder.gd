extends RefCounted
## The first location, "The Colosseum": a 20 m sand disc with the SPQR emblem,
## concentric raking grooves, four ribbed stone braziers at the diagonals,
## travertine stands with arched vomitoria, banners and a 240-strong crowd.
##
## Returns { hazards, flames, lights, crowd } exactly like ArenaBuilder.

const PackDressing = preload("res://scripts/game/PackDressing.gd")
const CrowdScript = preload("res://scripts/game/Crowd.gd")
const Layers = preload("res://scripts/game/ArenaLayers.gd")

## Round 37 — палитра из брифа: песок `#c49555` с тёмной кромкой, травертин
## `#d8cbb8` с прохладными тенями. Разметка — приглушённая тёмная охра.
const SAND := Color("c49555")
const SAND_OUTER := Color("a3743a")
const TRAVERTINE := Color("d8cbb8")
const TRAVERTINE_DARK := Color("b6a790")
const OCHRE := Color("8f6232")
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
	return Layers.solid_mat(color, rough, metal)


## Камень травертина — та же процедурная карта нормалей с мипмапами, что у стен
## остальных арен: сколы и зерно вместо пластика.
static func stone_mat(color: Color, rough: float = 0.93, freq: float = 1.1,
		bump: float = 0.9, uv_scale: float = 3.0) -> StandardMaterial3D:
	return Layers.stone_mat(color, rough, freq, bump, uv_scale)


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
	# the same noise, read as a tangent-space normal map: raked sand catches the
	# low sun instead of reading as a flat painted disc
	var bump_noise := FastNoiseLite.new()
	bump_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	bump_noise.frequency = 0.085
	bump_noise.fractal_octaves = 2
	var normal_tex := NoiseTexture2D.new()
	normal_tex.noise = bump_noise
	normal_tex.width = 512
	normal_tex.height = 512
	normal_tex.seamless = true
	normal_tex.as_normal_map = true
	normal_tex.bump_strength = 6.0
	normal_tex.generate_mipmaps = true
	sm.set_shader_parameter("normal_tex", normal_tex)
	sm.set_shader_parameter("sand_a", SAND)
	sm.set_shader_parameter("sand_b", SAND_OUTER)
	sm.set_shader_parameter("sand_radius", sand_r)
	return sm


const SAND_SHADER := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 sand_a : source_color = vec4(0.78, 0.59, 0.33, 1.0);
uniform vec4 sand_b : source_color = vec4(0.66, 0.48, 0.27, 1.0);
uniform vec4 ring_tint : source_color = vec4(0.55, 0.37, 0.18, 1.0);
uniform float sand_radius = 20.0;
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 v_world;

// Anti-aliased ring: one crisp line of `width` metres at `target` metres.
float ring_mask(float r, float target, float width) {
	float d = abs(r - target);
	float aa = max(fwidth(r) * 1.1, 0.0035);
	return 1.0 - smoothstep(width, width + aa, d);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	float r = length(p);
	float ang = atan(p.y, p.x);

	// Warm ochre base with a very gentle large-scale wash: no blotches, just
	// the soft unevenness of raked sand.
	float wash = texture(noise_tex, p * 0.055).r;
	vec3 col = mix(sand_b.rgb, sand_a.rgb, clamp(0.42 + (wash - 0.5) * 0.55, 0.0, 1.0));

	// Fine procedural grain: sub-centimetre speckle plus a raked streak pattern.
	float grain = texture(noise_tex, p * 1.85).r;
	float micro = texture(noise_tex, p * 5.1).r;
	// Round 24: high-frequency detail has to DIE OUT before one pixel is wider
	// than the pattern. The angular rake in particular had no mip level at all,
	// so the sand crawled and sparkled as the camera moved. `detail` fades both
	// terms with distance and the brightness is compensated, so nothing darkens.
	float cam_dist = length(v_world - CAMERA_POSITION_WORLD);
	float detail = 1.0 - smoothstep(7.0, 26.0, cam_dist);
	col *= 0.955 + detail * (0.075 * grain + 0.030 * micro) + (1.0 - detail) * 0.0525;
	col *= 1.0 - detail * 0.008 + detail * 0.008 * sin(ang * 130.0 + r * 4.0);

	// Concentric rings raked into the sand around the SPQR seal: two broad
	// grooves, two hairlines, all anti-aliased so they never shimmer.
	float rings = ring_mask(r, 6.5, 0.026) * 0.90;
	rings += ring_mask(r, 11.5, 0.026) * 0.90;
	rings += ring_mask(r, 16.8, 0.024) * 0.72;
	rings += ring_mask(r, 9.05, 0.009) * 0.60;
	rings += ring_mask(r, 14.2, 0.009) * 0.60;
	rings = clamp(rings, 0.0, 1.0);
	col = mix(col, mix(col * 0.70, ring_tint.rgb, 0.24), rings);

	// dust settled in front of the wall
	col *= mix(1.05, 0.55, smoothstep(0.60, 1.0, r / sand_radius));

	ALBEDO = col;
	ROUGHNESS = 0.92;
	SPECULAR = 0.14;
	// micro-relief: the noise normal map is sampled in world space, so the grain
	// stays put while the camera glides across the sand
	NORMAL_MAP = texture(normal_tex, p * 0.09).rgb * 2.0 - 1.0;
	NORMAL_MAP_DEPTH = 0.22;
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

	# The concentric rings raked around the seal are painted by SAND_SHADER:
	# crisp, anti-aliased with fwidth, and impossible to z-fight with the sand.

	# ------------------------------------------------------------ SPQR seal
	# the seal is static paint on the sand: it lives below every dynamic decal.
	# Round 37: высота берётся из лестницы `ArenaLayers` (MARK, 15 мм), а не
	# подбирается на месте: раньше клеймо спорило с тором кромки и с песком.
	var seal_y: float = Layers.MARK_Y
	var outer_ring := _flat_ring(2.8, 0.13, _paint_mat(BANNER_GOLD.darkened(0.28), 0.62, 0.3), seal_y, root)
	outer_ring.name = "SealRingOuter"
	var inner_ring := _flat_ring(2.42, 0.08, _paint_mat(BANNER_GOLD.darkened(0.44), 0.7, 0.25), seal_y, root)
	inner_ring.name = "SealRingInner"
	var emblem := Label3D.new()
	emblem.name = "SPQR"
	emblem.text = "S · P · Q · R"
	emblem.font_size = 300
	emblem.pixel_size = 0.0026
	# приглушённая тёмная охра: разметка читается, но не перебивает бойцов
	emblem.modulate = Color(OCHRE.r, OCHRE.g, OCHRE.b, 0.82)
	emblem.outline_size = 0
	emblem.render_priority = Layers.PRIO_MARK
	emblem.position = Vector3(0, seal_y + 0.002, 0.15)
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
		var tm := _add(tick_mesh, _paint_mat(Color(OCHRE.r, OCHRE.g, OCHRE.b, 0.9), 0.55, 0.3),
			Vector3(cos(ta) * 3.15, seal_y + 0.0015, sin(ta) * 3.15), root)
		tm.rotation.y = -ta
		tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tm.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		tick += 1

	# ----------------------------------------------------------------- wall
	var wall_r: float = sand_r + 0.6
	root.set_meta("wall_r", wall_r)
	var segments := 56
	var s_i := 0
	while s_i < segments:
		var wa := TAU * float(s_i) / float(segments)
		var seg := BoxMesh.new()
		# Round 37: блоки через один выше на 2 см, утоплены в песок на 3 см и
		# сдвинуты по радиусу на ±1.2 см — соседние грани больше не копланарны
		var h: float = 3.2 + (0.02 if s_i % 2 == 0 else 0.0)
		seg.size = Vector3(2.0 * PI * wall_r / float(segments) + 0.06, h + 0.06, 0.8)
		var shade := TRAVERTINE_DARK.lerp(Color.BLACK, 0.06 if s_i % 2 == 0 else 0.13)
		var r_off: float = 0.012 if s_i % 2 == 0 else -0.012
		var mi := _add(seg, stone_mat(shade, 0.95, 1.2, 0.85, 3.0),
			Vector3(cos(wa) * (wall_r + r_off), (h + 0.06) * 0.5 - 0.03, sin(wa) * (wall_r + r_off)), root)
		mi.rotation.y = -wa + PI * 0.5
		s_i += 1
	# parapet rail
	var rail := TorusMesh.new()
	rail.inner_radius = wall_r - 0.26
	rail.outer_radius = wall_r + 0.26
	rail.rings = 72
	rail.ring_segments = 4
	_add(rail, stone_mat(TRAVERTINE, 0.85, 1.6, 0.7, 3.0), Vector3(0, 3.21, 0), root)

	# pilasters every fourth bay: vertical rhythm along the wall
	var pil_i := 0
	while pil_i < segments:
		if pil_i % 4 == 0:
			var pa: float = TAU * float(pil_i) / float(segments)
			var pr: float = wall_r - 0.42
			var pil := CylinderMesh.new()
			pil.top_radius = 0.16
			pil.bottom_radius = 0.19
			pil.height = 3.15
			pil.radial_segments = 10
			var pil_mi := _add(pil, mat(TRAVERTINE.darkened(0.04), 0.9),
				Vector3(cos(pa) * pr, 1.58, sin(pa) * pr), root)
			pil_mi.name = "Pilaster" + str(pil_i)
			var base_block := BoxMesh.new()
			base_block.size = Vector3(0.44, 0.18, 0.32)
			# Round 37: база пилястра вросла в песок (было 0.10 → низ висел в 1 см
			# над полом и давал тонкую тёмную щель, которую читали как мерцание)
			var base_mi := _add(base_block, stone_mat(TRAVERTINE.darkened(0.06), 0.92, 1.8, 0.7, 2.0),
				Vector3(cos(pa) * pr, 0.065, sin(pa) * pr), root)
			base_mi.rotation.y = -pa + PI * 0.5
			var cap := BoxMesh.new()
			cap.size = Vector3(0.46, 0.16, 0.34)
			var cap_mi := _add(cap, mat(TRAVERTINE.lightened(0.05), 0.88),
				Vector3(cos(pa) * pr, 3.10, sin(pa) * pr), root)
			cap_mi.rotation.y = -pa + PI * 0.5
		pil_i += 1

	# cornice: a projecting band with a row of dentils under it
	var cornice := TorusMesh.new()
	cornice.inner_radius = wall_r - 0.34
	cornice.outer_radius = wall_r + 0.32
	cornice.rings = 84
	cornice.ring_segments = 4
	var corn_mi := _add(cornice, mat(TRAVERTINE.lightened(0.12), 0.84),
		Vector3(0, 3.32, 0), root)
	corn_mi.name = "Cornice"
	var dent_i := 0
	while dent_i < 44:
		var da: float = TAU * float(dent_i) / 44.0
		var dent := BoxMesh.new()
		dent.size = Vector3(0.15, 0.11, 0.15)
		var dent_mi := _add(dent, mat(TRAVERTINE.darkened(0.10), 0.9),
			Vector3(cos(da) * (wall_r - 0.30), 3.14, sin(da) * (wall_r - 0.30)), root)
		dent_mi.rotation.y = -da + PI * 0.5
		dent_i += 1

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
			# верхняя грань ровно на top_y, но блок утоплен в предыдущее кольцо
			step_mesh.size = Vector3(arc_len, top_y + 0.04, outer_r - inner_r + 0.02)
			var rad_j: float = 0.012 if t % 2 == 0 else -0.012
			var step := _add(step_mesh, step_mat,
				Vector3(cos(ta2) * (mid_r + rad_j), (top_y + 0.04) * 0.5 - 0.02,
					sin(ta2) * (mid_r + rad_j)), root)
			step.rotation.y = -ta2 + PI * 0.5
			# every sixth segment is an arched vomitorium opening
			if t % 6 == 0:
				var arch := BoxMesh.new()
				arch.size = Vector3(arc_len * 0.55, top_y * 0.62, 0.35)
				_add(arch, mat(Color("241d16"), 1.0), Vector3(cos(ta2) * (mid_r + (outer_r - inner_r) * 0.5), top_y * 0.34, sin(ta2) * (mid_r + (outer_r - inner_r) * 0.5)), root)
			t += 1
		tier_tops.append({"radius": outer_r, "inner": inner_r, "y": top_y})
		k += 1

	# Banners hanging on the INNER face of the wall. `wall_r + 0.1` buried them
	# inside the 0.8 m thick wall panels; only their edge stuck out, which is
	# what read as a long thin red sliver flying past the braziers. Hang them
	# 6 cm in front of the inner face instead.
	var banner_r: float = wall_r - 0.46
	var banner_angles := [PI * 0.25, PI * 0.75, PI * 1.25, PI * 1.75]
	var b_i := 0
	for ba in banner_angles:
		var ang2: float = float(ba)
		var bm := BoxMesh.new()
		bm.size = Vector3(0.9, 1.5, 0.06)
		var bcol := BANNER_RED if b_i % 2 == 0 else BANNER_GOLD
		var banner := _add(bm, mat(bcol, 0.85), Vector3(cos(ang2) * banner_r, 2.2, sin(ang2) * banner_r), root)
		banner.rotation.y = -ang2 + PI * 0.5
		banner.name = "Banner" + str(b_i)
		var trim_mesh := BoxMesh.new()
		trim_mesh.size = Vector3(0.98, 0.12, 0.08)
		var trim_mi := _add(trim_mesh, mat(BANNER_GOLD if b_i % 2 == 0 else BANNER_RED, 0.5, 0.4),
			Vector3(cos(ang2) * banner_r, 2.95, sin(ang2) * banner_r), root)
		trim_mi.rotation.y = -ang2 + PI * 0.5
		trim_mi.name = "BannerTrim" + str(b_i)
		# fringe along the hem: three little tassels
		var tas_i := 0
		while tas_i < 3:
			var tx: float = (float(tas_i) - 1.0) * 0.29
			var tassel := SphereMesh.new()
			tassel.radius = 0.045
			tassel.height = 0.15
			tassel.radial_segments = 8
			tassel.rings = 3
			var off := Vector3(cos(ang2 + PI * 0.5) * tx, 0, sin(ang2 + PI * 0.5) * tx)
			var tas_mi := _add(tassel, mat(BANNER_GOLD, 0.6, 0.3),
				Vector3(cos(ang2) * banner_r, 1.42, sin(ang2) * banner_r) + off, root)
			tas_mi.name = "BannerTassel" + str(b_i) + "_" + str(tas_i)
			tas_i += 1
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
	# Bronze tripod bowls with rim spikes, glowing coals and a warm light —
	# round, lathe-turned silhouettes instead of the old stone stools.
	var hazards: Array = []
	var flames: Array = []
	var lights: Array = []
	var brazier_r := 11.8
	var brazier_angles := [PI * 0.25, PI * 0.75, PI * 1.25, PI * 1.75]
	var brazier_index := 0
	for bangle in brazier_angles:
		var ang3: float = float(bangle)
		var bpos := Vector3(cos(ang3) * brazier_r, 0.0, sin(ang3) * brazier_r)
		_brazier(root, brazier_index, bpos, flames, lights)
		brazier_index += 1
		hazards.append({"kind": "fire", "pos": bpos, "radius": 1.35, "dps": 22.0})

	# ------------------------------------------------- Round 45: реквизит паков
	# Знамёна, штандарты, статуя, фонтан, стойки с доспехами и щитами стоят на
	# верхнем ярусе — за кольцом боя и выше разметки, поэтому ни один удар и ни
	# один шаг их не касается.
	var top_band: Dictionary = tier_tops[tier_tops.size() - 1]
	var dress_id := "training" if bool(arena.get("training_mode")) else "colosseum"
	PackDressing.dress(root, dress_id, float(top_band["radius"]) + 0.6,
		float(top_band["y"]), radius_v)

	return {
		"hazards": hazards,
		"flames": flames,
		"lights": lights,
		"crowd": crowd,
		"sand_radius": sand_r,
	}


const FxLib := preload("res://scripts/game/Fx.gd")


## A small plume of embers rising out of a bowl: additive billboard quads that
## drift up, cool from gold to nothing and vanish above the spikes.
static func _embers(node: Node3D) -> void:
	var particles := GPUParticles3D.new()
	particles.name = "Embers"
	particles.amount = 16
	# A slow, wide cloud of sparks. With the old 1.55 m/s lift over 1.6 s the
	# column reached 2.5 m and the top-down camera smeared it into a long
	# orange wedge; 0.75 m/s over 1.1 s keeps it inside the bowl's silhouette.
	particles.lifetime = 1.1
	particles.position = Vector3(0, 1.06, 0)
	particles.visibility_aabb = AABB(Vector3(-1.2, -0.6, -1.2), Vector3(2.4, 2.0, 2.4))
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0, 1, 0)
	proc.spread = 40.0
	proc.initial_velocity_min = 0.30
	proc.initial_velocity_max = 0.75
	proc.gravity = Vector3(0, -0.55, 0)
	proc.scale_min = 0.45
	proc.scale_max = 0.95
	proc.color = Color(1.0, 0.62, 0.20, 1.0)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.82, 0.42, 1.0))
	ramp.set_color(1, Color(0.85, 0.20, 0.04, 0.0))
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	proc.color_ramp = ramp_tex
	particles.process_material = proc
	var quad := QuadMesh.new()
	quad.size = Vector2(0.075, 0.075)
	var emat := StandardMaterial3D.new()
	emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	emat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	emat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	emat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	emat.vertex_color_use_as_albedo = true
	emat.albedo_texture = FxLib.soft_dot()
	emat.disable_receive_shadows = true
	quad.material = emat
	particles.draw_pass_1 = quad
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.emitting = true
	node.add_child(particles)


## One bronze brazier: a tripod, a lathe-turned bowl, spikes around the rim,
## a bed of coals and a flickering warm light. Everything hangs off one
## `Brazier<i>` node, so the parts are always grouped and uniquely named.
static func _brazier(root: Node3D, index: int, base: Vector3,
		flames: Array, lights: Array) -> void:
	var node := Node3D.new()
	node.name = "Brazier" + str(index)
	node.position = base
	root.add_child(node)

	var bronze := mat(Color("8a5f28"), 0.36, 0.85)
	var bronze_light := mat(Color("c08a3e"), 0.30, 0.75)
	var bronze_dark := mat(Color("5d3f1c"), 0.48, 0.7)

	# ---- tripod: three splayed legs with hoof feet
	var leg := 0
	while leg < 3:
		var la: float = TAU * float(leg) / 3.0 + 0.4
		var foot := Vector3(cos(la) * 0.62, 0.0, sin(la) * 0.62)
		var top := Vector3(cos(la) * 0.24, 0.72, sin(la) * 0.24)
		var leg_mi := _strut(foot, top, 0.075, bronze_dark)
		leg_mi.name = "Leg" + str(leg)
		node.add_child(leg_mi)
		var hoof := CylinderMesh.new()
		hoof.top_radius = 0.09
		hoof.bottom_radius = 0.13
		hoof.height = 0.12
		hoof.radial_segments = 10
		# Round 37: копыто утоплено в песок — жаровня стоит, а не парит
		var hoof_mi := _add(hoof, bronze, foot + Vector3(0, 0.035, 0), node)
		hoof_mi.name = "Hoof" + str(leg)
		leg += 1

	# ---- bowl: lathe-turned profile, wide lip, rounded belly
	var bowl_profile := [
		Vector2(0.14, 0.64), Vector2(0.32, 0.68), Vector2(0.54, 0.78),
		Vector2(0.72, 0.94), Vector2(0.82, 1.10), Vector2(0.86, 1.20),
		Vector2(0.82, 1.25),
	]
	var bowl := MeshKit.lathe(bowl_profile, 22, Color("a8742f"), Color("5d3f1c"), true, false)
	var bowl_mi := _add(bowl, _vc_material(), Vector3.ZERO, node)
	bowl_mi.name = "Bowl"

	# rim band
	var rim := MeshKit.lathe([Vector2(0.83, 1.21), Vector2(0.92, 1.25), Vector2(0.86, 1.30)],
		22, Color("d8ab5e"), Color("8a5f28"), false, false)
	var rim_mi := _add(rim, _vc_material(0.28, 0.9), Vector3.ZERO, node)
	rim_mi.name = "Rim"

	# ---- spikes around the rim: iron prongs angled up and out
	var spike := 0
	while spike < 10:
		var sa: float = TAU * float(spike) / 10.0 + 0.15
		var dir := Vector3(cos(sa), 0.0, sin(sa))
		var tip := dir * 1.00 + Vector3(0, 1.58, 0)
		var root_p := dir * 0.88 + Vector3(0, 1.26, 0)
		var spike_mi := _strut(root_p, tip, 0.026, bronze_light)
		spike_mi.name = "Spike" + str(spike)
		node.add_child(spike_mi)
		spike += 1

	# ---- coals: a bed of embers inside the bowl
	var coal := 0
	while coal < 7:
		var ka := randf() * TAU
		var kr := randf_range(0.10, 0.46)
		var ember := SphereMesh.new()
		ember.radius = randf_range(0.07, 0.12)
		ember.height = ember.radius * 1.2
		ember.radial_segments = 8
		ember.rings = 4
		var heat: float = randf_range(0.45, 0.85)
		var ci := _add(ember, emissive(Color("c4470c").lerp(Color("ff9a3c"), randf()), heat),
			Vector3(cos(ka) * kr, 1.02 + randf() * 0.05, sin(ka) * kr), node)
		ci.name = "Coal" + str(coal)
		ci.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flames.append({"node": ci, "base": ci.position.y, "seed": randf() * 12.0})
		coal += 1

	# ---- flame tongues, licked upwards by Arena._animate_fires.
	# Squat blobs: a tall thin emissive sphere projects as a long radial streak
	# from the top-down camera, which read as a stretched orange triangle
	# hanging off the bowl instead of a flame.
	var tongue := 0
	while tongue < 2:
		var ta: float = randf() * TAU
		var flame := SphereMesh.new()
		flame.radius = randf_range(0.19, 0.23)
		flame.height = randf_range(0.24, 0.32)
		flame.radial_segments = 12
		flame.rings = 6
		var fi := _add(flame, emissive(Color("ff7a22"), 0.42),
			Vector3(cos(ta) * 0.09, 1.13, sin(ta) * 0.09), node)
		fi.name = "Flame" + str(tongue)
		fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flames.append({"node": fi, "base": fi.position.y, "seed": randf() * 10.0})
		tongue += 1

	# ---- soft warm light
	var light := OmniLight3D.new()
	light.name = "Glow"
	light.light_color = Color("ff9a4a")
	light.light_energy = 2.2
	light.omni_range = 9.5
	light.omni_attenuation = 1.35
	light.shadow_enabled = false
	light.position = Vector3(0, 1.7, 0)
	node.add_child(light)
	lights.append({"node": light, "base": 2.2, "seed": randf() * 10.0})

	_embers(node)


## A tapered strut between two points, built as a lathe so it reads as a round
## bronze bar rather than a stretched box.
static func _strut(from: Vector3, to: Vector3, radius_v: float, material: Material) -> MeshInstance3D:
	var delta := to - from
	var length_v := delta.length()
	var mi := MeshInstance3D.new()
	var profile := [
		Vector2(radius_v * 1.15, 0.0),
		Vector2(radius_v, length_v * 0.5),
		Vector2(radius_v * 0.75, length_v),
	]
	mi.mesh = MeshKit.lathe(profile, 10, Color.WHITE, Color.WHITE, true, true)
	mi.material_override = material
	mi.position = from
	if length_v > 0.0001:
		# +Y of the lathe points at `to`
		mi.quaternion = Quaternion(Vector3.UP, delta.normalized())
	return mi


static func _vc_material(rough: float = 0.55, metal: float = 0.65) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color.WHITE
	m.roughness = rough
	m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Плоская роспись по песку (клеймо, лавровые насечки): альфа, без записи
## глубины, с приоритетом разметки — общий язык с `ArenaLayers.gd`.
static func _paint_mat(color: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := mat(color, rough, metal)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.render_priority = Layers.PRIO_MARK
	return m


static func _shadow_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.08, 0.05, 0.02, 0.42)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Round 37: плоская тень не пишет глубину и стоит на ступени TRIM лестницы
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.render_priority = Layers.PRIO_HAZARD - 8
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m
