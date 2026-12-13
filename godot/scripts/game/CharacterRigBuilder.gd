extends RefCounted
## Builds the gladiator body out of primitives, tuned to read from a ~60° top-down
## camera: heroic proportions (~1.8 m), broad shoulders with pauldrons, a tall
## helmet, a coloured tunic, a dark belt with pteruges and a contact shadow.
##
## Every articulated part is a pivot node so the controller can pose the arms:
##   Hips → torso/head, RightArm → RightForearm → hand (+ weapon)
##                      LeftArm  → LeftForearm  → hand (+ shield)
##
## `build()` returns a Dictionary with all of those nodes plus the material list
## the flash effect needs.

# ---- combat stance (degrees, local to each pivot) -------------------------
const STANCE_RIGHT_ARM := Vector3(25.0, 0.0, 12.0)
const STANCE_RIGHT_FORE := Vector3(-65.0, 0.0, 0.0)
const STANCE_LEFT_ARM := Vector3(-30.0, 12.0, -12.0)
const STANCE_LEFT_FORE := Vector3(-55.0, 45.0, 0.0)
const BLOCK_LEFT_ARM := Vector3(-52.0, 34.0, -6.0)
const BLOCK_LEFT_FORE := Vector3(-72.0, 30.0, 0.0)
# blade sits in the palm, angled 15° up and pointing along the character's +Z
const WEAPON_PITCH := 115.0
const WEAPON_TILT := 15.0

# ---- palette -------------------------------------------------------------
const PLAYER_CREST := Color("dc2626")
const PLAYER_CAPE := Color("b91c1c")
const ENEMY_HELM := Color("1e293b")
const ENEMY_HELM_LIGHT := Color("334155")
const ENEMY_ACCENT := Color("3730a3")
const ENEMY_ACCENT_PLUM := Color("6b21a8")
const BRONZE := Color("c08a3e")
const STEEL := Color("98a3b3")
const LEATHER := Color("3b2a1c")
const PTERUGES := Color("2a1d14")

static var _mats: Array = []
static var _base: Array = []


static func _material(color: Color, rough: float = 0.82, metal: float = 0.0) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	_mats.append(m)
	_base.append(color)
	return m


static func _shape(mesh: Mesh, color: Color, pos: Vector3, parent: Node3D, rough: float = 0.82, metal: float = 0.0) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _material(color, rough, metal)
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _capsule(r: float, h: float, color: Color, pos: Vector3, parent: Node3D, metal: float = 0.0) -> MeshInstance3D:
	var m = CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 10
	m.rings = 4
	return _shape(m, color, pos, parent, 0.8, metal)


static func _box(size: Vector3, color: Color, pos: Vector3, parent: Node3D, metal: float = 0.0) -> MeshInstance3D:
	var m = BoxMesh.new()
	m.size = size
	return _shape(m, color, pos, parent, 0.75, metal)


static func _sphere(r: float, color: Color, pos: Vector3, parent: Node3D, metal: float = 0.0) -> MeshInstance3D:
	var m = SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 12
	m.rings = 6
	return _shape(m, color, pos, parent, 0.6, metal)


static func _cylinder(r: float, h: float, color: Color, pos: Vector3, parent: Node3D, metal: float = 0.0) -> MeshInstance3D:
	var m = CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	m.radial_segments = 12
	return _shape(m, color, pos, parent, 0.7, metal)


## A flat ring segment in the XZ plane: used for the player's health/stamina arcs.
static func arc_ribbon(radius_v: float, width: float, sweep: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var steps := maxi(3, int(absf(sweep) / TAU * 56.0))
	var i := 0
	while i <= steps:
		var a := sweep * float(i) / float(steps)
		var dir := Vector3(cos(a), 0.0, sin(a))
		st.set_normal(Vector3.UP)
		st.add_vertex(dir * (radius_v - width * 0.5))
		st.set_normal(Vector3.UP)
		st.add_vertex(dir * (radius_v + width * 0.5))
		i += 1
	return st.commit()


## Contact shadow so the fighters sit on the sand instead of floating over it.
static func contact_shadow(radius_v: float, parent: Node3D) -> MeshInstance3D:
	var m = CylinderMesh.new()
	m.top_radius = radius_v
	m.bottom_radius = radius_v * 0.94
	m.height = 0.005
	m.radial_segments = 24
	var mi = MeshInstance3D.new()
	mi.mesh = m
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.05, 0.03, 0.01, 0.45)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.position = Vector3(0, 0.015, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Builds a full gladiator. `cfg` carries the palette and the class flags.
static func build(cfg: Dictionary) -> Dictionary:
	_mats = []
	_base = []

	var is_player := bool(cfg.get("is_player", false))
	var is_ally := bool(cfg.get("is_ally", false))
	var skin := Color(str(cfg.get("skin", "c9986a")))
	var tunic := Color(str(cfg.get("color", "8a6b4a")))
	var trim := Color(str(cfg.get("trim", "d9c8a8")))
	var helmet_col := trim.darkened(0.15)
	var pauldron_col := trim
	var crest_col := PLAYER_CREST if is_player else ENEMY_HELM
	var accent := ENEMY_ACCENT
	# enemies read as dark steel over charcoal: keep their class hue, kill the brightness
	if not is_player and not is_ally:
		tunic = tunic.lerp(ENEMY_HELM, 0.5).darkened(0.22)
		trim = trim.lerp(ENEMY_HELM_LIGHT, 0.35)
	if is_player:
		helmet_col = STEEL.darkened(0.1)
		pauldron_col = BRONZE
	elif is_ally:
		helmet_col = Color("2f4f8a")
		pauldron_col = Color("9fc0ff")
		accent = Color("1d4ed8")
	else:
		helmet_col = ENEMY_HELM
		pauldron_col = ENEMY_HELM_LIGHT
		accent = ENEMY_ACCENT if not bool(cfg.get("elite", false)) else ENEMY_ACCENT_PLUM

	var model := Node3D.new()
	model.name = "Model"

	# ---- legs (hip pivots, so they can stride) ----------------------------
	var hips := Node3D.new()
	hips.name = "Hips"
	# feet land on y = 0 and the crest tops out near 1.95 m
	hips.position = Vector3(0, 0.76, 0)
	model.add_child(hips)

	var leg_l := Node3D.new()
	leg_l.name = "LeftLeg"
	leg_l.position = Vector3(0.15, 0.05, 0)
	hips.add_child(leg_l)
	_capsule(0.115, 0.62, skin, Vector3(0, -0.20, 0), leg_l)
	_capsule(0.095, 0.5, skin.darkened(0.06), Vector3(0, -0.52, 0), leg_l)
	_box(Vector3(0.17, 0.1, 0.26), LEATHER, Vector3(0, -0.76, 0.04), leg_l)
	leg_l.rotation.x = 0.0

	var leg_r := Node3D.new()
	leg_r.name = "RightLeg"
	leg_r.position = Vector3(-0.15, 0.05, 0)
	hips.add_child(leg_r)
	_capsule(0.115, 0.62, skin, Vector3(0, -0.20, 0), leg_r)
	_capsule(0.095, 0.5, skin.darkened(0.06), Vector3(0, -0.52, 0), leg_r)
	_box(Vector3(0.17, 0.1, 0.26), LEATHER, Vector3(0, -0.76, 0.04), leg_r)

	# ---- hips: tunic skirt, dark belt with pteruges -----------------------
	_box(Vector3(0.46, 0.24, 0.32), tunic.darkened(0.2), Vector3(0, 0.02, 0), hips)
	_box(Vector3(0.5, 0.1, 0.36), LEATHER, Vector3(0, 0.14, 0), hips)
	_sphere(0.07, BRONZE, Vector3(0, 0.14, 0.19), hips, 0.7)
	var pteruges := Node3D.new()
	pteruges.name = "Pteruges"
	hips.add_child(pteruges)
	var strip := 0
	while strip < 9:
		var ang := -PI * 0.92 + PI * 1.84 * float(strip) / 8.0
		var sx := sin(ang) * 0.24
		var sz := cos(ang) * 0.19
		var strap := _box(Vector3(0.075, 0.3, 0.05), PTERUGES, Vector3(sx, -0.2, sz), pteruges)
		strap.rotation.y = ang
		strap.rotation.x = 0.08
		strip += 1

	# ---- cuirass ---------------------------------------------------------
	var torso := _capsule(0.27, 0.76, tunic, Vector3(0, 0.5, 0), hips)
	torso.name = "Cuirass"
	torso.scale = Vector3(1.12, 1.0, 0.92)
	# muscle / armour plate over the chest, slightly lighter
	var chest := _capsule(0.24, 0.62, trim if not is_player else BRONZE, Vector3(0, 0.56, 0.03), hips, 0.55)
	chest.name = "ChestPlate"
	chest.scale = Vector3(1.12, 1.0, 0.75)
	# accent stripe down the tunic
	_box(Vector3(0.1, 0.5, 0.04), accent, Vector3(0, 0.5, 0.22), hips)

	# ---- shoulders: broad pauldrons (silhouette from above) --------------
	var right_arm := Node3D.new()
	right_arm.name = "RightArm"
	right_arm.position = Vector3(-0.36, 0.79, 0)
	hips.add_child(right_arm)
	var left_arm := Node3D.new()
	left_arm.name = "LeftArm"
	left_arm.position = Vector3(0.36, 0.79, 0)
	hips.add_child(left_arm)

	var pauldron_r := _sphere(0.17, pauldron_col, Vector3(-0.03, 0.03, 0), right_arm, 0.5)
	pauldron_r.scale = Vector3(1.4, 0.42, 1.3)
	var pauldron_l := _sphere(0.17, pauldron_col, Vector3(0.03, 0.03, 0), left_arm, 0.5)
	pauldron_l.scale = Vector3(1.4, 0.42, 1.3)

	_capsule(0.095, 0.54, skin, Vector3(0, -0.28, 0), right_arm)
	_capsule(0.095, 0.54, skin, Vector3(0, -0.28, 0), left_arm)

	# ---- forearms (weapon / shield live here) ----------------------------
	var right_fore := Node3D.new()
	right_fore.name = "RightForearm"
	right_fore.position = Vector3(0, -0.34, 0)
	right_arm.add_child(right_fore)
	_capsule(0.088, 0.46, skin, Vector3(0, -0.2, 0), right_fore)
	# leather bracer
	_cylinder(0.098, 0.16, LEATHER, Vector3(0, -0.3, 0), right_fore)

	var left_fore := Node3D.new()
	left_fore.name = "LeftForearm"
	left_fore.position = Vector3(0, -0.34, 0)
	left_arm.add_child(left_fore)
	_capsule(0.088, 0.46, skin, Vector3(0, -0.2, 0), left_fore)
	_cylinder(0.098, 0.16, LEATHER, Vector3(0, -0.3, 0), left_fore)

	# hands
	var hand_r := _box(Vector3(0.11, 0.12, 0.13), skin.darkened(0.05), Vector3(0, -0.47, 0.01), right_fore)
	hand_r.name = "RightHand"
	var hand_l := _box(Vector3(0.11, 0.12, 0.13), skin.darkened(0.05), Vector3(0, -0.47, 0.01), left_fore)
	hand_l.name = "LeftHand"

	# ---- head + helmet ---------------------------------------------------
	var neck := _cylinder(0.075, 0.12, skin.darkened(0.1), Vector3(0, 0.9, 0), hips)
	neck.name = "Neck"
	var head := _sphere(0.17, skin, Vector3(0, 1.03, 0.01), hips)
	head.name = "Head"
	var helmet := _sphere(0.2, helmet_col, Vector3(0, 1.07, 0), hips, 0.5)
	helmet.name = "Helmet"
	helmet.scale = Vector3(1.0, 0.95, 1.05)
	# cheek guards + neck guard read as a helmet from above
	_box(Vector3(0.3, 0.1, 0.2), helmet_col.darkened(0.1), Vector3(0, 0.96, 0.02), hips)
	_box(Vector3(0.26, 0.14, 0.06), helmet_col.darkened(0.15), Vector3(0, 1.0, -0.16), hips)
	# crest: bright red ridge for the player, low dark ridge for enemies
	var crest := _box(
		Vector3(0.07, 0.16 if is_player else 0.1, 0.44 if is_player else 0.3),
		crest_col,
		Vector3(0, 1.19 if is_player else 1.16, -0.02),
		hips, 0.4
	)
	crest.name = "Crest"
	if is_player:
		# plume tail so the hero sweeps a bright line across the sand
		var plume := _box(Vector3(0.05, 0.1, 0.26), PLAYER_CREST.lightened(0.1), Vector3(0, 1.13, -0.28), hips, 0.35)
		plume.rotation.x = 0.25
	# enemy accent: a dark blue/purple band across the helmet
	if not is_player:
		var band := _box(Vector3(0.33, 0.05, 0.1), accent, Vector3(0, 1.13, 0.05), hips)
		band.name = "AccentBand"

	# ---- cape (player only) ----------------------------------------------
	var cape: Node3D = null
	if is_player:
		cape = Node3D.new()
		cape.name = "Cape"
		cape.position = Vector3(0, 0.86, -0.15)
		hips.add_child(cape)
		var cloth := _box(Vector3(0.5, 0.86, 0.045), PLAYER_CAPE, Vector3(0, -0.45, -0.02), cape, 0.95)
		cloth.name = "CapeCloth"
		cloth.rotation.x = 0.12
		var cloth2 := _box(Vector3(0.42, 0.5, 0.04), PLAYER_CAPE.darkened(0.15), Vector3(0, -0.95, -0.1), cape, 0.95)
		cloth2.rotation.x = 0.28

	# ---- weapon / shield mounts -----------------------------------------
	# weapon: palm of the right hand, pointing forward-up
	var weapon_node := Node3D.new()
	weapon_node.name = "WeaponMount"
	weapon_node.position = Vector3(0, -0.35, 0.02)
	weapon_node.rotation_degrees = Vector3(WEAPON_PITCH, 0, 0)
	right_fore.add_child(weapon_node)

	# shield: outside of the left forearm
	var shield_node := Node3D.new()
	shield_node.name = "ShieldMount"
	shield_node.position = Vector3(0.11, -0.22, 0.02)
	left_fore.add_child(shield_node)

	# apply the resting stance
	right_arm.rotation_degrees = STANCE_RIGHT_ARM
	right_fore.rotation_degrees = STANCE_RIGHT_FORE
	left_arm.rotation_degrees = STANCE_LEFT_ARM
	left_fore.rotation_degrees = STANCE_LEFT_FORE

	return {
		"model": model,
		"hips": hips,
		"torso": torso,
		"head": head,
		"helmet": helmet,
		"leg_l": leg_l,
		"leg_r": leg_r,
		"arm_r": right_arm,
		"arm_l": left_arm,
		"RightArm": right_arm,
		"LeftArm": left_arm,
		"fore_r": right_fore,
		"fore_l": left_fore,
		"RightForearm": right_fore,
		"LeftForearm": left_fore,
		"hand_r": hand_r,
		"hand_l": hand_l,
		"cape": cape,
		"weapon_node": weapon_node,
		"shield_node": shield_node,
		"materials": _mats.duplicate(),
		"base_colors": _base.duplicate(),
	}
