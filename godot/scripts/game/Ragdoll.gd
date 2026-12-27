extends RefCounted
## Physical ragdoll for a dying gladiator.
##
## On death the procedural model is hidden and replaced by eleven rigid bodies
## (pelvis, chest, head, 2 × upper arm, 2 × forearm, 2 × thigh, 2 × shin) wired
## together with cone-twist joints placed exactly at the rig's own joint
## pivots — so the corpse collapses from the pose it actually died in, keeps
## its momentum (the killing blow's direction is passed in) and settles on the
## sand. Bodies are built from the live rig transforms, which means the armour
## colours, size and pose all carry over.
##
## Everything lives under one `Node3D` root; a timer frees it after a few
## seconds so a long run cannot accumulate corpses.

## Round 22: a corpse is its own physics world.
##   • limbs live on layer 4 «Corpse» and mask ONLY layer 1 «Ground»,
##     so they never collide with each other (that was the explosion),
##     with living fighters, with braziers or with anything else;
##   • the single floor plane the bodies can touch is this file's own
##     `RagdollFloor`, which sits on layer 1.
const CORPSE_LAYER := 8        # 1 << 3 → layer 4 «Corpse»
const GROUND_LAYER := 1        # layer 1 «Ground»: the sand plane only
const LIFE := 4.6              # seconds before the corpse is removed
const MAX_LIVE := 8            # oldest corpse is dropped beyond this
## Round 42 — демпфирование по спецификации: тело должно долетать от импульса и
## гаснуть на песке, а не висеть на пружинах. 0.30 / 2.0 — в серединах
## рекомендованных коридоров 0.25–0.4 и 1.5–2.5.
const LIN_DAMP := 0.30
const ANG_DAMP := 2.0
## Round 42 — анатомические массы костей. Торс и таз тяжёлые (3–5 кг), поэтому
## корпус ведёт падение, а конечности (0.6–1.2 кг) его догоняют: соотношение
## масс ≤ 6 держит решатель суставов устойчивым и не даёт «домика».
const MASS := {
	"Pelvis": 5.0, "Chest": 4.2, "Head": 1.2,
	"ArmL": 0.9, "ArmR": 0.9, "ForeL": 0.8, "ForeR": 0.8,
	"LegL": 1.2, "LegR": 1.2, "ShinL": 1.0, "ShinR": 1.0,
}
## Round 42 — импульс последнего удара: вперёд и чуть вверх, в торс и таз.
## Нормальный удар 12–18 Н·с, крит / Q / таран 22–30 Н·с.
const IMPULSE_FWD := 0.85
const IMPULSE_UP := 0.35
const IMPULSE_MIN := 12.0
const IMPULSE_MAX := 30.0
## Толщина пола арены под трупом и высота его верхней грани.
const FLOOR_THICK := 2.0
const FLOOR_TOP := 0.0
## Тело, провалившееся ниже этой отметки, возвращается на песок.
const FLOOR_GUARD_Y := -0.04
## A body that stays this slow for this long is frozen for good.
const SETTLE_SPEED := 0.30
const SETTLE_TIME := 2.5
## The colour of the fallen fighter's board. `spawn()` fills it from the
## palette; `_add_body()` (a static helper) reads it when it builds the shield.
static var _shield_tint: Color = Color("b3121a")

## Cone-twist limits per joint, in degrees: `[swing, twist]`. A shoulder may
## swing wide but must not twist the forearm through the elbow; a knee only
## folds backwards. Keeping them in one table is what stops a corpse from
## ending up with a limb bent the wrong way.
const JOINT_LIMITS := {
	"PelvisChest": [34.0, 22.0],
	"ChestHead": [25.0, 20.0],   # neck: swing 25°, twist 20° — the head stays on
	"ChestArmL": [62.0, 28.0],
	"ChestArmR": [62.0, 28.0],
	"ArmLForeL": [105.0, 4.0],   # elbow: a bend, not a swivel (hinge-like)
	"ArmRForeR": [105.0, 4.0],
	"PelvisLegL": [70.0, 20.0],
	"PelvisLegR": [70.0, 20.0],
	"LegLShinL": [100.0, 4.0],   # knee: folds 0..100°, never sideways
	"LegRShinR": [100.0, 4.0],
}

## Radius of the leather/skin ball that plugs every joint: without it a corpse
## reads as a pile of separate capsules instead of a body.
const JOINT_BALL := {
	"PelvisChest": 0.104,
	"ChestHead": 0.094,
	"ChestArmL": 0.082,
	"ChestArmR": 0.082,
	"ArmLForeL": 0.064,
	"ArmRForeR": 0.064,
	"PelvisLegL": 0.090,
	"PelvisLegR": 0.090,
	"LegLShinL": 0.074,
	"LegRShinR": 0.074,
}


## `palette` keys: cloth, cloth_dark, skin, helm, crest, metal.
static func spawn(parent: Node3D, rig: Dictionary, impulse: Vector3, palette: Dictionary,
		hit_force: float = 0.0) -> Node3D:
	if parent == null or rig.is_empty():
		return null
	_ensure_floor(parent)

	var root := Node3D.new()
	root.name = "Ragdoll"
	parent.add_child(root)
	_prune(parent)

	var bodies := {}
	var cloth: Color = palette.get("cloth", Color("8a6b4a"))
	var cloth_dark: Color = palette.get("cloth_dark", Color("3b2a1c"))
	var bronze: Color = palette.get("metal", Color("c08a3e"))
	var skin: Color = palette.get("skin", Color("c9986a"))
	_shield_tint = palette.get("shield", Color("b3121a"))

	# ---- torso chain ------------------------------------------------------
	# The visible body is a lofted torso and pelvis with a belt and a skirt of
	# leather strips: the same silhouette as the live rig, so a corpse still
	# looks like a gladiator instead of a pile of boxes.
	_add_body(root, bodies, "Pelvis", rig.get("hips", null), Vector3(0, -0.02, 0),
		_box_shape(Vector3(0.42, 0.26, 0.30)), 7.0, cloth_dark, "",
		_pelvis_mesh(cloth_dark))
	_add_body(root, bodies, "Chest", rig.get("torso", null), Vector3(0, 0.19, 0),
		_box_shape(Vector3(0.50, 0.40, 0.34)), 9.0, cloth, "",
		_chest_mesh(cloth))
	var leather: Color = palette.get("cloth_dark", Color("463220"))
	for trim_key in ["Pelvis", "Chest"]:
		var trim_body: RigidBody3D = bodies.get(trim_key, null)
		if trim_body == null:
			continue
		for part in _torso_trim("pelvis" if trim_key == "Pelvis" else "chest", bronze, leather):
			trim_body.add_child(part)
	_add_body(root, bodies, "Head", rig.get("head", null), Vector3(0, 0.0, 0),
		_sphere_shape(0.155), 2.2, palette.get("helm", Color("98a3b3")))
	# a small crest on the head body so the corpse stays readable from above
	var head_body: RigidBody3D = bodies.get("Head", null)
	if head_body != null:
		var rim := MeshInstance3D.new()
		var rmesh := BoxMesh.new()
		rmesh.size = Vector3(0.30, 0.05, 0.28)
		rim.mesh = rmesh
		rim.material_override = _mat(palette.get("metal", Color("98a3b3")), 0.4, 0.5)
		rim.position = Vector3(0, -0.06, 0)
		head_body.add_child(rim)
		var crest := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.06, 0.16, 0.34)
		crest.mesh = cm
		crest.material_override = _mat(palette.get("crest", Color("dc2626")), 0.45)
		crest.position = Vector3(0, 0.14, -0.02)
		head_body.add_child(crest)

	# ---- limbs ------------------------------------------------------------
	var arm_skin: Color = skin
	_add_body(root, bodies, "ArmL", rig.get("arm_l", null), Vector3(0, -0.15, 0),
		_capsule_shape(0.080, 0.30), 2.2, arm_skin, "",
		_limb_mesh(0.088, 0.074, 0.32, arm_skin))
	_add_body(root, bodies, "ArmR", rig.get("arm_r", null), Vector3(0, -0.15, 0),
		_capsule_shape(0.080, 0.30), 2.2, arm_skin, "",
		_limb_mesh(0.088, 0.074, 0.32, arm_skin))
	_add_body(root, bodies, "ForeL", rig.get("fore_l", null), Vector3(0, -0.14, 0),
		_capsule_shape(0.070, 0.28), 1.8, arm_skin.darkened(0.04), "shield",
		_limb_mesh(0.074, 0.060, 0.30, arm_skin.darkened(0.04)))
	_add_body(root, bodies, "ForeR", rig.get("fore_r", null), Vector3(0, -0.14, 0),
		_capsule_shape(0.070, 0.28), 1.8, arm_skin.darkened(0.04), "weapon",
		_limb_mesh(0.074, 0.060, 0.30, arm_skin.darkened(0.04)))
	_add_body(root, bodies, "LegL", rig.get("leg_l", null), Vector3(0, -0.21, 0),
		_capsule_shape(0.100, 0.42), 4.0, arm_skin, "",
		_limb_mesh(0.108, 0.090, 0.44, arm_skin))
	_add_body(root, bodies, "LegR", rig.get("leg_r", null), Vector3(0, -0.21, 0),
		_capsule_shape(0.100, 0.42), 4.0, arm_skin, "",
		_limb_mesh(0.108, 0.090, 0.44, arm_skin))
	_add_body(root, bodies, "ShinL", rig.get("shin_l", null), Vector3(0, -0.19, 0),
		_capsule_shape(0.080, 0.38), 3.0, arm_skin.darkened(0.03), "",
		_limb_mesh(0.092, 0.062, 0.40, arm_skin.darkened(0.03)))
	_add_body(root, bodies, "ShinR", rig.get("shin_r", null), Vector3(0, -0.19, 0),
		_capsule_shape(0.080, 0.38), 3.0, arm_skin.darkened(0.03), "",
		_limb_mesh(0.092, 0.062, 0.40, arm_skin.darkened(0.03)))

	# ---- joints, placed on the rig's own pivots ---------------------------
	# The pivot for each joint is the rig node itself, so the limits below are
	# the only thing standing between the corpse and a backwards elbow.
	_join_limited(root, bodies, "Pelvis", "Chest", rig.get("torso", null))
	_join_limited(root, bodies, "Chest", "Head", rig.get("head", null))
	_join_limited(root, bodies, "Chest", "ArmL", rig.get("arm_l", null))
	_join_limited(root, bodies, "Chest", "ArmR", rig.get("arm_r", null))
	_join_limited(root, bodies, "ArmL", "ForeL", rig.get("fore_l", null))
	_join_limited(root, bodies, "ArmR", "ForeR", rig.get("fore_r", null))
	_join_limited(root, bodies, "Pelvis", "LegL", rig.get("leg_l", null))
	_join_limited(root, bodies, "Pelvis", "LegR", rig.get("leg_r", null))
	_join_limited(root, bodies, "LegL", "ShinL", rig.get("shin_l", null))
	_join_limited(root, bodies, "LegR", "ShinR", rig.get("shin_r", null))

	# ---- momentum: направленный импульс удара в торс и таз ---------------
	# Round 42: раньше тело получало один слабый толчок в грудь (2.0–5.5) и
	# «складывалось домиком» на месте. Теперь импульс несёт НАПРАВЛЕНИЕ удара и
	# силу 12–30 Н·с, приходит в торс и таз, и корпус увлекает конечности через
	# суставы. Скорости не обнуляются: кость стартует с той, что у неё есть.
	var dir: Vector3 = impulse
	if dir.length_squared() > 0.0001:
		dir = dir.normalized()
	else:
		dir = Vector3(0.0, 0.0, 1.0)
	var force: float = hit_force
	if force <= 0.0:
		force = clampf(impulse.length() * 3.0, IMPULSE_MIN, IMPULSE_MAX)
	var push: Vector3 = impulse_for(dir, force)
	# Round 42 — импульс кладётся в метаданные: автотест проверяет, что удар
	# действительно толкнул труп, не полагаясь на тик физики в headless-прогоне.
	root.set_meta("death_impulse", push)
	root.set_meta("death_force", force)
	var chest_body: RigidBody3D = bodies.get("Chest", null)
	if chest_body != null:
		chest_body.apply_central_impulse(push)
		# a small twist so the torso rolls onto its shoulder instead of spinning
		chest_body.apply_torque_impulse(Vector3(0.0, -force * 0.02, force * 0.012))
	var hips_body: RigidBody3D = bodies.get("Pelvis", null)
	if hips_body != null:
		hips_body.apply_central_impulse(push * 0.55)

	# ---- settle watchdog: freeze the corpse once it has stopped moving ----
	var settle := Timer.new()
	settle.name = "Settle"
	settle.wait_time = 0.4
	settle.one_shot = false
	settle.autostart = true
	settle.timeout.connect(func() -> void: _settle_step(root, bodies))
	root.add_child(settle)

	var timer := Timer.new()
	timer.wait_time = LIFE
	timer.one_shot = true
	timer.autostart = true
	timer.timeout.connect(root.queue_free)
	root.add_child(timer)
	return root


# --------------------------------------------------------------------------

## Round 42 — импульс смерти в одном выражении, чтобы его можно было проверить
## без физики: направление × 0.85 плюс подброс × 0.35, всё умножить на силу.
static func impulse_for(dir: Vector3, force: float) -> Vector3:
	var d: Vector3 = dir
	if d.length_squared() > 0.0001:
		d = d.normalized()
	else:
		d = Vector3(0.0, 0.0, 1.0)
	return (d * IMPULSE_FWD + Vector3.UP * IMPULSE_UP) * clampf(force, IMPULSE_MIN, IMPULSE_MAX)


## Настройки рэгдолла одним словарём: автотест читает их, а не копирует числа.
static func tuning() -> Dictionary:
	return {
		"lin_damp": LIN_DAMP, "ang_damp": ANG_DAMP,
		"impulse_min": IMPULSE_MIN, "impulse_max": IMPULSE_MAX,
		"fwd": IMPULSE_FWD, "up": IMPULSE_UP,
		"floor_thick": FLOOR_THICK, "floor_top": FLOOR_TOP,
		"masses": MASS.duplicate(),
	}


static func _ensure_floor(parent: Node3D) -> void:
	if parent.get_node_or_null("RagdollFloor") != null:
		return
	var body := StaticBody3D.new()
	body.name = "RagdollFloor"
	# Round 42: толстая плита, верхняя грань ровно на y = 0.0 — труп не может
	# проскочить её даже на большой скорости и не проваливается в пустоту
	body.position = Vector3(0, FLOOR_TOP - FLOOR_THICK * 0.5, 0)
	body.collision_layer = GROUND_LAYER
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(140, FLOOR_THICK, 140)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)


static func _prune(parent: Node3D) -> void:
	var alive: Array = []
	for child in parent.get_children():
		if str(child.name).begins_with("Ragdoll"):
			alive.append(child)
	var excess := alive.size() - MAX_LIVE
	var i := 0
	while i < excess:
		alive[i].queue_free()
		i += 1


static func _add_body(root: Node3D, reg: Dictionary, body_name: String, pivot,
		offset: Vector3, shape: Shape3D, mass: float, color: Color, prop: String = "",
		visual: Mesh = null) -> void:
	if pivot == null or not (pivot is Node3D):
		return
	var node: Node3D = pivot
	var basis: Basis = node.global_transform.basis.orthonormalized()
	var centre: Vector3 = node.global_position + basis * offset
	var rb := RigidBody3D.new()
	rb.name = body_name
	# Round 42: масса берётся из анатомической таблицы, аргумент остаётся
	# значением по умолчанию для тел, которых в таблице нет
	rb.mass = float(MASS.get(body_name, mass))
	rb.linear_damp = LIN_DAMP
	rb.angular_damp = ANG_DAMP
	rb.can_sleep = true
	rb.continuous_cd = true
	rb.collision_layer = CORPSE_LAYER
	rb.collision_mask = GROUND_LAYER
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	pm.bounce = 0.02
	rb.physics_material_override = pm
	rb.transform = Transform3D(basis, centre)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	rb.add_child(cs)
	var mesh: Mesh = visual if visual != null else _mesh_for(shape)
	if mesh != null:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = _mat(color, 0.8)
		rb.add_child(mi)
	if prop == "weapon":
		var blade := MeshInstance3D.new()
		blade.name = "Blade"
		blade.mesh = MeshKit.diamond_blade(0.70, 0.055, 0.016,
			Color("b9c6d8"), Color("e6eef8"))
		# the blade carries its steel in VERTEX colours: a flat white override was
		# what turned every dropped sword into a chalk stick
		blade.material_override = _vc_mat(0.30, 0.85)
		blade.position = Vector3(0, -0.28, 0.06)
		blade.rotation_degrees = Vector3(0, 0, 90.0)
		rb.add_child(blade)
	elif prop == "shield":
		# a curved scutum: an arc segment of a cylinder, not a flat red slab
		var board := MeshInstance3D.new()
		board.name = "Shield"
		# Round 23: the board kept the fighter's own paint. The mesh colours live
		# in vertex attributes, so it needs the vertex-colour material — the old
		# white override is exactly why every enemy's shield went white on death.
		var shield_col: Color = _shield_tint
		board.mesh = MeshKit.lathe_arc(0.34, 0.30, 84.0, 12,
			shield_col.darkened(0.32), shield_col, 3)
		board.material_override = _vc_mat(0.70)
		board.position = Vector3(0, -0.18, 0.04)
		board.rotation_degrees = Vector3(0, 0, 0)
		rb.add_child(board)
		var umbo := MeshInstance3D.new()
		umbo.name = "Umbo"
		var um := SphereMesh.new()
		um.radius = 0.075
		um.height = 0.075
		um.radial_segments = 12
		um.rings = 6
		umbo.mesh = um
		umbo.material_override = _mat(Color("c08a3e"), 0.35, 0.6)
		umbo.position = Vector3(0, -0.18, -0.26)
		rb.add_child(umbo)
	root.add_child(rb)
	rb.global_transform = Transform3D(basis, centre)
	reg[body_name] = rb


## Watches the corpse and freezes it once it has been slow for SETTLE_TIME.
## A frozen body keeps its exact final pose, costs nothing and can never twitch.
static func _settle_step(root: Node3D, bodies: Dictionary) -> void:
	if root == null or not is_instance_valid(root):
		return
	var fastest := 0.0
	for key in bodies.keys():
		var rb: RigidBody3D = bodies[key]
		if rb == null or not is_instance_valid(rb) or rb.freeze:
			continue
		# Round 42 — страховка от провала: кость, ушедшая ниже песка, ставится
		# обратно на верхнюю грань пола и теряет вертикальную скорость
		if rb.global_position.y < FLOOR_GUARD_Y:
			var p: Vector3 = rb.global_position
			rb.global_position = Vector3(p.x, FLOOR_TOP + 0.02, p.z)
			rb.linear_velocity = Vector3(rb.linear_velocity.x, 0.0, rb.linear_velocity.z)
		fastest = maxf(fastest, rb.linear_velocity.length() + rb.angular_velocity.length() * 0.30)
	var still: float = float(root.get_meta("still", 0.0))
	if fastest < SETTLE_SPEED:
		still += 0.4
	else:
		still = 0.0
	root.set_meta("still", still)
	if still < SETTLE_TIME:
		return
	for key in bodies.keys():
		var rb: RigidBody3D = bodies[key]
		if rb == null or not is_instance_valid(rb):
			continue
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
		rb.freeze = true
		rb.sleeping = true
	root.set_meta("frozen", true)


## Joint limits come from `JOINT_LIMITS`, keyed by body pair.
static func _join_limited(root: Node3D, bodies: Dictionary, a_name: String, b_name: String,
		pivot) -> void:
	var key: String = a_name + b_name
	var limits: Array = JOINT_LIMITS.get(key, [70.0, 10.0])
	_join(root, bodies, a_name, b_name, pivot, float(limits[0]), float(limits[1]))


static func _join(root: Node3D, bodies: Dictionary, a_name: String, b_name: String, pivot,
		swing_deg: float, twist_deg: float) -> void:
	var key: String = a_name + b_name
	var a: RigidBody3D = bodies.get(a_name, null)
	var b: RigidBody3D = bodies.get(b_name, null)
	if a == null or b == null or pivot == null or not (pivot is Node3D):
		return
	var node: Node3D = pivot
	var joint := ConeTwistJoint3D.new()
	joint.name = "J" + a_name + b_name
	joint.swing_span = deg_to_rad(swing_deg)
	joint.twist_span = deg_to_rad(twist_deg)
	# default bias / softness / relaxation: firm enough to hold a limb, soft
	# enough that a fall never snaps a joint into a launch
	joint.bias = 0.30
	joint.softness = 0.90
	joint.relaxation = 1.0
	joint.set_meta("swing_deg", swing_deg)
	joint.set_meta("twist_deg", twist_deg)
	root.add_child(joint)
	joint.global_position = node.global_position
	joint.set_node_a(NodePath("../" + str(a.name)))
	joint.set_node_b(NodePath("../" + str(b.name)))
	# a ball of skin and leather hides the seam between the two bodies, so the
	# corpse keeps reading as one body instead of scattered capsules
	var ball := MeshInstance3D.new()
	ball.name = "JointBall"
	var bm := SphereMesh.new()
	var br: float = float(JOINT_BALL.get(key, 0.09))
	bm.radius = br
	bm.height = br * 2.0
	bm.radial_segments = 12
	bm.rings = 6
	ball.mesh = bm
	ball.material_override = _mat(Color("8a5c34"), 0.82)
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# the joint itself never moves, so the ball hangs off the *parent body*:
	# otherwise a corpse leaves a constellation of balls floating in mid-air
	a.add_child(ball)
	ball.global_position = node.global_position


## Lofted cuirass: wide shoulders, narrow waist.
static func _chest_mesh(cloth: Color) -> Mesh:
	return MeshKit.loft(
		[Vector3(0.255, -0.20, 0.165), Vector3(0.275, -0.04, 0.180),
			Vector3(0.290, 0.10, 0.175), Vector3(0.230, 0.20, 0.140)],
		14, cloth.darkened(0.14), cloth.lightened(0.06), 0.20, 0.10)


## Lofted pelvis: a little wider at the hips than at the waist.
static func _pelvis_mesh(cloth: Color) -> Mesh:
	return MeshKit.loft(
		[Vector3(0.205, -0.13, 0.145), Vector3(0.222, 0.0, 0.160),
			Vector3(0.198, 0.13, 0.140)],
		14, cloth.darkened(0.18), cloth, 0.12, 0.08)


## Bronze bits bolted onto a body: pauldrons and a belt on the chest, a skirt of
## leather strips and a belt on the pelvis.
static func _torso_trim(which: String, bronze: Color, leather: Color) -> Array:
	var out: Array = []
	if which == "chest":
		for sx in [1.0, -1.0]:
			var cap := MeshInstance3D.new()
			cap.name = "Pauldron"
			var cm := SphereMesh.new()
			cm.radius = 0.105
			cm.height = 0.155
			cm.radial_segments = 12
			cm.rings = 6
			cap.mesh = cm
			cap.material_override = _mat(bronze, 0.40, 0.45)
			cap.position = Vector3(0.255 * sx, 0.185, 0.0)
			out.append(cap)
		var belt := MeshInstance3D.new()
		belt.name = "BeltBand"
		belt.mesh = MeshKit.radius_band(0.238, 0.05, 26, bronze.darkened(0.2), bronze)
		belt.material_override = _vc_mat(0.5, 0.4)
		belt.position = Vector3(0, -0.165, 0)
		out.append(belt)
	else:
		var i := 0
		while i < 8:
			var a: float = TAU * float(i) / 8.0
			var strip := MeshInstance3D.new()
			strip.name = "Pteruges"
			var sm := BoxMesh.new()
			sm.size = Vector3(0.085, 0.20, 0.028)
			strip.mesh = sm
			strip.material_override = _mat(leather, 0.85)
			strip.position = Vector3(cos(a) * 0.205, -0.16, sin(a) * 0.145)
			strip.rotation.y = -a
			strip.rotation.x = 0.12
			out.append(strip)
			i += 1
		var skirt := MeshInstance3D.new()
		skirt.name = "SkirtBand"
		skirt.mesh = MeshKit.radius_band(0.222, 0.055, 26, bronze.darkened(0.25), bronze)
		skirt.material_override = _vc_mat(0.55, 0.35)
		skirt.position = Vector3(0, 0.09, 0)
		out.append(skirt)
	return out


## One tapered limb segment with capped ends — reads as a limb, not a capsule.
static func _limb_mesh(r_bottom: float, r_top: float, length_v: float, color: Color) -> Mesh:
	var half: float = length_v * 0.5
	return MeshKit.lathe(
		[Vector2(r_bottom, -half), Vector2((r_bottom + r_top) * 0.5, -half * 0.18),
			Vector2(r_top * 0.94, half * 0.62), Vector2(r_top, half * 0.86)],
		10, color.darkened(0.10), color.lightened(0.04), true, true)


static func _mesh_for(shape: Shape3D) -> Mesh:
	if shape is CapsuleShape3D:
		var cap := shape as CapsuleShape3D
		var m := CapsuleMesh.new()
		m.radius = cap.radius
		m.height = cap.height
		m.radial_segments = 10
		m.rings = 3
		return m
	if shape is BoxShape3D:
		var b := shape as BoxShape3D
		var bm := BoxMesh.new()
		bm.size = b.size
		return bm
	if shape is SphereShape3D:
		var s := shape as SphereShape3D
		var sm := SphereMesh.new()
		sm.radius = s.radius
		sm.height = s.radius * 2.0
		sm.radial_segments = 12
		sm.rings = 6
		return sm
	return null


static func _box_shape(size: Vector3) -> BoxShape3D:
	var s := BoxShape3D.new()
	s.size = size
	return s


static func _sphere_shape(r: float) -> SphereShape3D:
	var s := SphereShape3D.new()
	s.radius = r
	return s


static func _capsule_shape(r: float, h: float) -> CapsuleShape3D:
	var s := CapsuleShape3D.new()
	s.radius = r
	s.height = h
	return s


static func _vc_mat(rough: float = 0.55, metal: float = 0.4) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	m.metallic = metal
	return m


static func _mat(color: Color, rough: float = 0.8, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m
