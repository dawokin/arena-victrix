extends RefCounted
## Weapons and shields for the gladiators, authored along +Y from the grip so a
## single mount rotation (see CharacterRigBuilder.WEAPON_PITCH) points every
## blade forward and 15° up in the fighter's own space.
##
## Blades, spearheads and axe heads are 20–25% chunkier than a realistic scale:
## from a 60° top-down camera that reads as a clear metal glint instead of a
## pixel-thin line.

const STEEL := Color("cfd8e6")
const GOLD := Color("e0b44a")
const WOOD := Color("6b4a2a")
const LEATHER := Color("3b2a1c")
const SCUTUM_RED := Color("b3121a")
const PARMA_BLUE := Color("1e3a8a")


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


## Grip + pommel shared by the hand weapons. Returns the y where the blade starts.
static func _grip(parent: Node3D, trim: Color) -> float:
	_cyl(0.042, 0.2, mat(LEATHER, 0.9), Vector3(0, -0.06, 0), parent, 8)
	_box(Vector3(0.15, 0.045, 0.075), mat(GOLD, 0.35, 0.6), Vector3(0, 0.05, 0), parent)
	_sphere(0.045, mat(GOLD, 0.35, 0.6), Vector3(0, -0.17, 0), parent)
	return 0.07


static func build_weapon(kind: String, length_v: float, parent: Node3D, steel: StandardMaterial3D, trim: Color) -> Node3D:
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
				_box(Vector3(0.045, 0.34, 0.045), steel_solid, Vector3(px, top + 0.17, 0), node)
				_cone(0.035, 0.12, steel_solid, Vector3(px, top + 0.4, 0), node)
			_box(Vector3(0.05, 0.05, 0.12), gold, Vector3(0, 0.02, 0), node)
		"hasta":
			_cyl(0.042, len_v * 1.6, wood, Vector3(0, len_v * 0.6, 0), node, 8)
			# chunky leaf-shaped head
			_cone(0.085, 0.2, steel_solid, Vector3(0, len_v * 1.4 + 0.1, 0), node)
			_box(Vector3(0.09, 0.24, 0.035), steel_solid, Vector3(0, len_v * 1.42, 0), node)
			_box(Vector3(0.05, 0.06, 0.1), gold, Vector3(0, 0.02, 0), node)
		"labrys":
			_cyl(0.045, len_v * 1.15, wood, Vector3(0, len_v * 0.4, 0), node, 8)
			var head_y := len_v * 0.95
			_box(Vector3(0.1, 0.2, 0.12), steel_solid, Vector3(0, head_y, 0), node)
			# two chunky crescents
			var blade_a := _box(Vector3(0.34, 0.34, 0.055), steel_solid, Vector3(0.2, head_y, 0), node)
			blade_a.rotation.z = -0.25
			var blade_b := _box(Vector3(0.34, 0.34, 0.055), steel_solid, Vector3(-0.2, head_y, 0), node)
			blade_b.rotation.z = 0.25
			_box(Vector3(0.06, 0.5, 0.06), gold, Vector3(0, head_y - 0.26, 0), node)
		"mace":
			_cyl(0.045, len_v * 1.05, wood, Vector3(0, len_v * 0.35, 0), node, 8)
			var mh_y := len_v * 0.92
			_sphere(0.14, steel_solid, Vector3(0, mh_y, 0), node)
			for i in 6:
				var a := TAU * float(i) / 6.0
				var spike := _box(Vector3(0.05, 0.16, 0.05), steel_solid, Vector3(cos(a) * 0.16, mh_y + sin(a) * 0.16, 0), node)
				spike.rotation.z = -a + PI * 0.5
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
			_box(Vector3(0.1, 0.34, 0.045), steel_solid, Vector3(0, base_y + 0.17, 0), node)
			_cone(0.062, 0.12, steel_solid, Vector3(0, base_y + 0.4, 0), node)
		"greatsword":
			var base_y2 := _grip(node, trim)
			_box(Vector3(0.26, 0.06, 0.09), gold, Vector3(0, base_y2 + 0.02, 0), node)
			_box(Vector3(0.15, len_v * 0.95, 0.065), steel_solid, Vector3(0, base_y2 + len_v * 0.5, 0), node)
			_cone(0.1, 0.22, steel_solid, Vector3(0, base_y2 + len_v * 0.98, 0), node)
		"falcata":
			# forward-curved single-edge blade: three overlapping slabs
			var base_y3 := _grip(node, trim)
			_box(Vector3(0.2, 0.07, 0.085), gold, Vector3(0, base_y3 + 0.02, 0), node)
			var seg1 := _box(Vector3(0.13, len_v * 0.6, 0.06), steel_solid, Vector3(0.01, base_y3 + len_v * 0.3, 0), node)
			seg1.rotation.z = -0.06
			var seg2 := _box(Vector3(0.17, len_v * 0.45, 0.055), steel_solid, Vector3(0.05, base_y3 + len_v * 0.7, 0), node)
			seg2.rotation.z = -0.22
			var seg3 := _cone(0.09, 0.26, steel_solid, Vector3(0.1, base_y3 + len_v * 0.95, 0), node)
			seg3.rotation.z = -0.4
		_:
			# gladius
			var base_y4 := _grip(node, trim)
			_box(Vector3(0.28, 0.06, 0.08), gold, Vector3(0, base_y4 + 0.02, 0), node)
			_box(Vector3(0.135, len_v * 0.92, 0.055), steel_solid, Vector3(0, base_y4 + len_v * 0.48, 0), node)
			var tip := _cone(0.085, 0.2, steel_solid, Vector3(0, base_y4 + len_v * 0.94, 0), node)
			tip.name = "Tip"

	# keep the shared steel material so weapon glow / hit flash still works
	for child in node.get_children():
		var mi: MeshInstance3D = child as MeshInstance3D
		if mi != null and mi.material_override is StandardMaterial3D:
			var m: StandardMaterial3D = mi.material_override
			if m.albedo_color.is_equal_approx(STEEL):
				mi.material_override = steel
	return node


static func build_shield(style: String, parent: Node3D, cloth_col: Color) -> Node3D:
	var node := Node3D.new()
	node.name = "Shield"
	parent.add_child(node)
	var face := mat(SCUTUM_RED if cloth_col == Color(0, 0, 0, 0) else cloth_col, 0.7)
	var gold := mat(GOLD, 0.3, 0.65)
	var brass := mat(Color("8a6a2a"), 0.4, 0.7)
	var back := mat(Color("4a3826"), 0.9)

	if style == "parma":
		# round shield
		var disc := _cyl(0.34, 0.06, face, Vector3.ZERO, node, 24)
		disc.rotation.x = PI * 0.5
		var rim := TorusMesh.new()
		rim.inner_radius = 0.33
		rim.outer_radius = 0.37
		rim.rings = 28
		rim.ring_segments = 6
		var rim_mi := _part(rim, gold, Vector3(0, 0, 0.01), node)
		rim_mi.rotation.x = PI * 0.5
		_sphere(0.075, brass, Vector3(0, 0, 0.06), node)
	else:
		# scutum: tall rectangle sized like the real thing (0.54 x 0.86 m) so it
		# actually covers the body instead of floating at the flank
		var w := 0.54
		var h := 0.86
		_box(Vector3(w, h, 0.055), face, Vector3.ZERO, node)
		for border in [
			[Vector3(w + 0.04, 0.06, 0.075), Vector3(0, h * 0.5, 0)],
			[Vector3(w + 0.04, 0.06, 0.075), Vector3(0, -h * 0.5, 0)],
			[Vector3(0.06, h + 0.04, 0.075), Vector3(w * 0.5, 0, 0)],
			[Vector3(0.06, h + 0.04, 0.075), Vector3(-w * 0.5, 0, 0)],
		]:
			var arr: Array = border
			_box(arr[0], gold, arr[1], node)
		_box(Vector3(0.10, h * 0.52, 0.07), gold, Vector3(0, 0, 0.03), node)
		_sphere(0.105, brass, Vector3(0, 0, 0.06), node)
		# grip on the back, where the fist closes around it
		var grip := _cyl(0.035, 0.26, back, Vector3(0, 0.02, -0.07), node, 8)
		grip.rotation.z = PI * 0.5
		_box(Vector3(0.34, 0.11, 0.03), back, Vector3(0, 0.02, -0.045), node)
	return node
