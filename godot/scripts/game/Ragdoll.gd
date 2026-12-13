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

const LAYER := 16          # 1 << 4: ragdolls only talk to each other and the floor
const LIFE := 4.6          # seconds before the corpse is removed
const MAX_LIVE := 8        # oldest corpse is dropped beyond this

## Cone-twist limits per joint, in degrees: `[swing, twist]`. A shoulder may
## swing wide but must not twist the forearm through the elbow; a knee only
## folds backwards. Keeping them in one table is what stops a corpse from
## ending up with a limb bent the wrong way.
const JOINT_LIMITS := {
	"PelvisChest": [34.0, 24.0],
	"ChestHead": [52.0, 42.0],
	"ChestArmL": [86.0, 52.0],
	"ChestArmR": [86.0, 52.0],
	"ArmLForeL": [72.0, 6.0],
	"ArmRForeR": [72.0, 6.0],
	"PelvisLegL": [66.0, 26.0],
	"PelvisLegR": [66.0, 26.0],
	"LegLShinL": [78.0, 4.0],
	"LegRShinR": [78.0, 4.0],
}


## `palette` keys: cloth, cloth_dark, skin, helm, crest, metal.
static func spawn(parent: Node3D, rig: Dictionary, impulse: Vector3, palette: Dictionary) -> Node3D:
	if parent == null or rig.is_empty():
		return null
	_ensure_floor(parent)

	var root := Node3D.new()
	root.name = "Ragdoll"
	parent.add_child(root)
	_prune(parent)

	var bodies := {}

	# ---- torso chain ------------------------------------------------------
	_add_body(root, bodies, "Pelvis", rig.get("hips", null), Vector3(0, -0.02, 0),
		_box_shape(Vector3(0.42, 0.26, 0.30)), 7.0, palette.get("cloth_dark", Color("3b2a1c")))
	_add_body(root, bodies, "Chest", rig.get("torso", null), Vector3(0, 0.19, 0),
		_box_shape(Vector3(0.50, 0.40, 0.34)), 9.0, palette.get("cloth", Color("8a6b4a")))
	_add_body(root, bodies, "Head", rig.get("head", null), Vector3(0, 0.0, 0),
		_sphere_shape(0.155), 2.2, palette.get("helm", Color("98a3b3")))
	# a small crest on the head body so the corpse stays readable from above
	var chest_body: RigidBody3D = bodies.get("Chest", null)
	if chest_body != null:
		var plate := MeshInstance3D.new()
		var pmesh := BoxMesh.new()
		pmesh.size = Vector3(0.42, 0.30, 0.05)
		plate.mesh = pmesh
		plate.material_override = _mat(palette.get("metal", Color("c08a3e")), 0.45, 0.4)
		plate.position = Vector3(0, 0.02, 0.17)
		chest_body.add_child(plate)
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
	var arm_skin: Color = palette.get("skin", Color("c9986a"))
	_add_body(root, bodies, "ArmL", rig.get("arm_l", null), Vector3(0, -0.15, 0),
		_capsule_shape(0.080, 0.30), 2.2, arm_skin)
	_add_body(root, bodies, "ArmR", rig.get("arm_r", null), Vector3(0, -0.15, 0),
		_capsule_shape(0.080, 0.30), 2.2, arm_skin)
	_add_body(root, bodies, "ForeL", rig.get("fore_l", null), Vector3(0, -0.14, 0),
		_capsule_shape(0.070, 0.28), 1.8, arm_skin.darkened(0.04), "shield")
	_add_body(root, bodies, "ForeR", rig.get("fore_r", null), Vector3(0, -0.14, 0),
		_capsule_shape(0.070, 0.28), 1.8, arm_skin.darkened(0.04), "weapon")
	_add_body(root, bodies, "LegL", rig.get("leg_l", null), Vector3(0, -0.21, 0),
		_capsule_shape(0.100, 0.42), 4.0, arm_skin)
	_add_body(root, bodies, "LegR", rig.get("leg_r", null), Vector3(0, -0.21, 0),
		_capsule_shape(0.100, 0.42), 4.0, arm_skin)
	_add_body(root, bodies, "ShinL", rig.get("shin_l", null), Vector3(0, -0.19, 0),
		_capsule_shape(0.080, 0.38), 3.0, arm_skin.darkened(0.03))
	_add_body(root, bodies, "ShinR", rig.get("shin_r", null), Vector3(0, -0.19, 0),
		_capsule_shape(0.080, 0.38), 3.0, arm_skin.darkened(0.03))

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

	# ---- momentum: every body gets a share of the killing blow ------------
	var push: Vector3 = impulse if impulse.length() > 0.01 else Vector3(0, 0.6, 0.2)
	for key in bodies.keys():
		var rb: RigidBody3D = bodies[key]
		var share: float = rb.mass * 0.30
		rb.apply_central_impulse(push * share)
		rb.apply_torque_impulse(Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0),
			randf_range(-1.0, 1.0)) * rb.mass * 0.30)

	var timer := Timer.new()
	timer.wait_time = LIFE
	timer.one_shot = true
	timer.autostart = true
	timer.timeout.connect(root.queue_free)
	root.add_child(timer)
	return root


# --------------------------------------------------------------------------

static func _ensure_floor(parent: Node3D) -> void:
	if parent.get_node_or_null("RagdollFloor") != null:
		return
	var body := StaticBody3D.new()
	body.name = "RagdollFloor"
	body.position = Vector3(0, -0.5, 0)
	body.collision_layer = LAYER
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(140, 1, 140)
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
		offset: Vector3, shape: Shape3D, mass: float, color: Color, prop: String = "") -> void:
	if pivot == null or not (pivot is Node3D):
		return
	var node: Node3D = pivot
	var basis: Basis = node.global_transform.basis.orthonormalized()
	var centre: Vector3 = node.global_position + basis * offset
	var rb := RigidBody3D.new()
	rb.name = body_name
	rb.mass = mass
	rb.linear_damp = 0.75
	rb.angular_damp = 1.35
	rb.can_sleep = true
	rb.continuous_cd = true
	rb.collision_layer = LAYER
	rb.collision_mask = LAYER
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	pm.bounce = 0.02
	rb.physics_material_override = pm
	rb.transform = Transform3D(basis, centre)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	rb.add_child(cs)
	var mesh := _mesh_for(shape)
	if mesh != null:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = _mat(color, 0.8)
		rb.add_child(mi)
	if prop == "weapon":
		var blade := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, 0.72, 0.02)
		blade.mesh = bm
		blade.material_override = _mat(Color("b9c6d8"), 0.3, 0.8)
		blade.position = Vector3(0, -0.30, 0.06)
		blade.rotation_degrees = Vector3(0, 0, 0)
		rb.add_child(blade)
	elif prop == "shield":
		var board := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.50, 0.80, 0.05)
		board.mesh = sm
		board.material_override = _mat(Color("b3121a"), 0.7)
		board.position = Vector3(0, -0.16, 0.10)
		rb.add_child(board)
	root.add_child(rb)
	rb.global_transform = Transform3D(basis, centre)
	reg[body_name] = rb


## Joint limits come from `JOINT_LIMITS`, keyed by body pair.
static func _join_limited(root: Node3D, bodies: Dictionary, a_name: String, b_name: String,
		pivot) -> void:
	var key: String = a_name + b_name
	var limits: Array = JOINT_LIMITS.get(key, [70.0, 10.0])
	_join(root, bodies, a_name, b_name, pivot, float(limits[0]), float(limits[1]))


static func _join(root: Node3D, bodies: Dictionary, a_name: String, b_name: String, pivot,
		swing_deg: float, twist_deg: float) -> void:
	var a: RigidBody3D = bodies.get(a_name, null)
	var b: RigidBody3D = bodies.get(b_name, null)
	if a == null or b == null or pivot == null or not (pivot is Node3D):
		return
	var node: Node3D = pivot
	var joint := ConeTwistJoint3D.new()
	joint.name = "J" + a_name + b_name
	joint.swing_span = deg_to_rad(swing_deg)
	joint.twist_span = deg_to_rad(twist_deg)
	# a soft, slightly relaxed joint: bodies give way instead of snapping
	joint.bias = 0.30
	joint.softness = 0.90
	joint.relaxation = 1.05
	joint.set_meta("swing_deg", swing_deg)
	joint.set_meta("twist_deg", twist_deg)
	root.add_child(joint)
	joint.global_position = node.global_position
	joint.set_node_a(NodePath("../" + str(a.name)))
	joint.set_node_b(NodePath("../" + str(b.name)))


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


static func _mat(color: Color, rough: float = 0.8, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m
