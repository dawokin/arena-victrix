extends RefCounted
## Builds the gladiator body out of primitives with heroic 7.5-head proportions
## (1.80 m tall, crest ~1.95 m), tuned to read from a ~60° top-down camera.
##
## Anatomy is a proper joint chain so that nothing tears or pinches when the
## ProceduralAnimator poses it:
##
##   Hips
##    ├ Pelvis  (belt, pteruges, hip joints)
##    ├ Torso   (V-shaped cuirass, pecs/abs relief, neck, galea, crest, cape)
##    │   ├ RightArm → RightForearm → hand (+ RightHandSocket → weapon)
##    │   └ LeftArm  → LeftForearm  → hand (+ LeftForearmSocket → shield)
##    ├ LeftLeg  → LeftShin  → foot
##    └ RightLeg → RightShin → foot
##
## Joints that bend (shoulder, elbow, hip, knee) carry their own sphere so the
## limb capsules never show a gap. Everything is built from primitives plus two
## tiny ArrayMesh helpers (a vertex-coloured frustum for the torso gradient and
## a trapezoid plate for the cape), so there are still no external assets.
##
## `build()` returns a Dictionary with all of those nodes plus the material list
## the damage-flash effect needs.

## Round 43 — все роли, для которых есть профиль комплекта. Неизвестный kit
## молча превращается в легионера, поэтому список существует: по нему
## проверяет контент-аудит (`scripts/dev/ContentAudit.gd`), и им же стоит
## сверяться, добавляя новую роль.
const KITS := ["legionary", "brawler", "desert", "murmillo", "retiarius",
	"sagittarius", "champion"]

# ---- combat stance (degrees, local to each pivot) -------------------------
# Left foot forward, right foot back, bladed torso: the classic gladiator guard.
#
# Round 32 — the legionary stance. The sword hand sits at the right hip, just
# outside the scutum's rim; the elbow is high (the upper arm nearly level with
# the shoulder) and the forearm hangs almost straight down to the fist, so the
# hilt leaves the hand at ~90° to the forearm — the way a fist actually holds a
# sword. The blade then runs forward and a hand's breadth up, level with the
# enemy's chest, ready to stab past the board's edge.
const STANCE_RIGHT_ARM := Vector3(30.0, -6.0, 15.0)
const STANCE_RIGHT_FORE := Vector3(-45.0, 0.0, -20.0)
# the shield arm is bent and holds the scutum over the left half of the chest
const STANCE_LEFT_ARM := Vector3(15.0, -6.0, -30.0)
const STANCE_LEFT_FORE := Vector3(-105.0, 0.0, -10.0)
# round 32: the tap block. The shield goes up and the sword hand is thrown BACK
# behind the hip (outboard, so the point clears the centred board) — the counter
# is already loaded when the board takes the blow.
const BLOCK_LEFT_ARM := Vector3(5.0, -6.0, -40.0)
const BLOCK_LEFT_FORE := Vector3(-95.0, 0.0, -20.0)
const BLOCK_RIGHT_ARM := Vector3(40.0, -6.0, 0.0)
const BLOCK_RIGHT_FORE := Vector3(-60.0, 0.0, -30.0)

# ---------------------------------------------------------------- противовес
# Round 34: щит — не декорация на левой руке, а противовес клинку. Пока правая
# рука уводит меч назад, левая выносит доску вперёд-вправо и прикрывает корпус;
# в момент контакта доска уходит назад-влево и освобождает дугу клинка. Позы
# живут здесь, рядом со стойкой и блоком, чтобы рег и аниматор читали одни и те
# же числа. Оси те же, что у стойки: X — вперёд/назад, Z — приведение к корпусу
# (отрицательное) и отведение в сторону (положительное).
## замах справа→налево: щит выведен вперёд и вправо, по дуге перед грудью
const COUNTER_COVER_ARM := Vector3(-4.0, -4.0, -36.0)
const COUNTER_COVER_FORE := Vector3(-92.0, 0.0, -14.0)
## контакт справа→налево: щит энергично отведён назад и влево, плечо развёрнуто
const COUNTER_SWING_ARM := Vector3(34.0, 6.0, -4.0)
const COUNTER_SWING_FORE := Vector3(-112.0, -12.0, -6.0)
## замах слева→направо: щит отведён в сторону от будущей дуги
const COUNTER_OPEN_ARM := Vector3(26.0, 2.0, -12.0)
const COUNTER_OPEN_FORE := Vector3(-104.0, -6.0, -8.0)
## контакт слева→направо: щит подтянут к груди и вверх — баланс скручивания
const COUNTER_TUCK_ARM := Vector3(8.0, -8.0, -46.0)
const COUNTER_TUCK_FORE := Vector3(-126.0, 6.0, -14.0)
## вихрь (Q): доска прижата к левому плечу и боку — компактный силуэт
const COUNTER_HUG_ARM := Vector3(26.0, 0.0, -20.0)
const COUNTER_HUG_FORE := Vector3(-128.0, 0.0, -4.0)
## выход из вихря: инерция отводит доску в сторону, плечо раскрывается
const COUNTER_KICK_ARM := Vector3(14.0, 4.0, 6.0)
const COUNTER_KICK_FORE := Vector3(-100.0, -8.0, 0.0)
## Round 32: the socket is derived from a fixed REFERENCE pose, never from the
## live stance. Attacks were authored against this hand position, so re-posing
## the stance must not re-aim every swing in the game.
const REF_RIGHT_ARM := Vector3(38.0, -6.0, 14.0)
const REF_RIGHT_FORE := Vector3(-52.0, 0.0, -4.0)
# The sockets below are *derived* from the stance instead of being hand-tuned
# Euler angles (the old `WEAPON_PITCH = 90` actually pointed the blade
# backwards). `WEAPON_AIM` is where the blade's +Y should end up in the
# fighter's own space.
const WEAPON_AIM := Vector3(-0.09, 0.29, 0.95)
# Round 31 — the SOCKET is the swing, the WRIST is the guard. `WEAPON_AIM` is
# how the blade sits in the fist for a blow (forward, the way the pose tables
# swing it). Held at guard, the same fist cants the blade UP and outboard —
# that is where the wrist goes, and it is what keeps a scutarius' point off his
# own board. The animator blends the two (`grip_guard`) instead of baking one
# compromise into the hand that looks wrong in both.
const WEAPON_AIM_GUARD := Vector3(-0.30, 0.15, 0.94)     # legionary: forward, +9°
const WEAPON_AIM_GUARD_POLE := Vector3(-0.35, 0.62, 0.70)   # shaft: up 38°, out
## Round 32: while the scutum is thrown out, the blade is drawn back behind the
## hip and canted outboard so a centred board never sits on the point.
const WEAPON_AIM_BLOCK := Vector3(-0.55, 0.30, 0.78)
const POLE_WEAPONS := ["hasta", "trident", "spear", "pike"]
## Round 35 — стойки для не-щитовых рук.
##   BOX_*  — боксёрская стойка цестуса: оба кулака у подбородка;
##   GRIP_* — двуручный хват: правая кисть у бедра, левая выдвинута на древко.
## Аниматор берёт их как базу, когда левая рука занята не щитом; позы ударов
## по-прежнему приходят из таблиц оружия.
const BOX_GUARD_RIGHT_ARM := Vector3(44.0, -18.0, 14.0)
const BOX_GUARD_RIGHT_FORE := Vector3(-116.0, -6.0, 0.0)
const BOX_GUARD_LEFT_ARM := Vector3(38.0, -12.0, 12.0)
const BOX_GUARD_LEFT_FORE := Vector3(-122.0, -6.0, 0.0)
const GRIP_RIGHT_ARM := Vector3(30.0, -14.0, 10.0)
const GRIP_RIGHT_FORE := Vector3(-92.0, -4.0, 0.0)
const GRIP_LEFT_ARM := Vector3(6.0, -30.0, 8.0)
const GRIP_LEFT_FORE := Vector3(-38.0, -6.0, 0.0)
## Round 35 — кто держит древко двумя руками, а кто выходит на кулаках.
## Эти два списка — единственный источник истины: риг, аниматор и контроллер
## спрашивают `left_mode_for()`, поэтому хват не может разойтись между ними.
const TWO_HAND_KINDS := ["labrys", "trident", "great_falx", "war_hammer",
	"greatsword", "axe", "hammer", "maul", "pike"]
const CESTUS_KINDS := ["cestus", "fist", "unarmed", "caestus"]


static func left_mode_for(kind: String) -> String:
	var k := kind.to_lower()
	if k in CESTUS_KINDS:
		return "fist"
	if k in TWO_HAND_KINDS:
		return "grip"
	return "shield"


static func is_two_handed(kind: String) -> bool:
	return left_mode_for(kind) == "grip"
const WEAPON_FLAT := Vector3(-1.0, 0.0, 0.0)     # blade flat faces the sword side
const SHIELD_FACE := Vector3(0.18, 0.04, 1.0)    # scutum canted 10° off the chest
const SHIELD_UP := Vector3(0.0, 1.0, 0.0)

# ---- the base fighting stance (round 30) ---------------------------------
## A gladiator never stands to attention: the knees are pre-bent under his own
## armour, the left foot is a hand's width forward, the right one braces behind
## and the whole centre of gravity sits a finger lower than the rig's neutral
## height. Both the builder and the animator read these, so the mesh and the
## procedural idle can never disagree about how a fighter stands.
const STANCE_KNEE := 0.155       # shin bend of the forward leg (rad)
const STANCE_KNEE_BACK := 0.115  # the braced leg carries a little less
const STANCE_FOOT_FWD := -0.095  # left thigh: foot forward
const STANCE_FOOT_BACK := 0.105  # right thigh: foot behind
const STANCE_HIP_DROP := 0.05    # pelvis sits this far under full height
                                 # (ProceduralAnimator.IDLE_CROUCH = this + 1 cm)
const STANCE_FOOT_X := 0.20      # half stance width (feet a shoulder apart)

# ---- proportions ---------------------------------------------------------
const HIP_Y := 0.92          # hip joint height
const THIGH := 0.42          # hip -> knee
const SHIN := 0.40           # knee -> sole
const FOOT_Y := 0.40         # knee -> ankle pivot (the sole hangs 4 cm below it)
const TORSO_Y := 0.12        # waist pivot above the hips
const SHOULDER_Y := 0.32     # shoulder pivot above the waist
const SHOULDER_X := 0.24     # half shoulder span
const UPPER_ARM := 0.30
const FOREARM := 0.30
## Round 40 — «скелет»: шарниры. Каждый шарнир — шар, и его радиус выводится из
## ТОЛЩИНЫ КОНЕЧНОСТИ, а не подбирается на глаз: шар обязан быть шире самого
## толстого конца соседних сегментов, иначе на сильном изгибе (локоть 128°,
## колено 65°) между капсулой и шаром открывается щель, через которую с
## верхней камеры видно песок. `JOINT_SEAL` — запас «на глаз» в 6 %.
const JOINT_SEAL := 1.06
const HIP_R := 0.104         # бедро у таза
const KNEE_R := 0.086        # бедро над коленом (низ шире — шар растёт)
const ELBOW_R := 0.074       # предплечье у локтя
const SHOULDER_R := 0.086    # плечо под дельтой
const WRIST_R := 0.058       # предплечье у кисти
const ANKLE_R := 0.058       # голень у стопы
const WRIST_Y := 0.30        # кисть: свой шарнир, а не продолжение предплечья
const TOE_Y := 0.036         # плюсна: ось сгиба пальцев над подошвой
const TOE_Z := 0.108
const HEAD_Y := 0.56         # head centre above the waist
const SHOULDER_SPAN := 0.70  # widest point across the deltoids
const WAIST_SPAN := 0.44     # 1.55 : 1, heroic V torso

# ---- palette -------------------------------------------------------------
const PLAYER_CREST := Color("dc2626")
const PLAYER_CAPE := Color("b91c1c")
const ENEMY_HELM := Color("1e293b")
const ENEMY_HELM_LIGHT := Color("334155")
const ENEMY_ACCENT := Color("3730a3")
const ENEMY_ACCENT_PLUM := Color("6b21a8")
const BRONZE := Color("c08a3e")
const BRONZE_DARK := Color("8a5f28")
const STEEL := Color("98a3b3")
const LEATHER := Color("3b2a1c")
const PTERUGES := Color("2a1d14")
const GOLD_TRIM := Color("e0b44a")

static var _mats: Array = []
static var _base: Array = []


# =========================================================== materials ====

static func _material(color: Color, rough: float = 0.82, metal: float = 0.0) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	_mats.append(m)
	_base.append(color)
	return m


## Vertex-colour material: the fake ambient-occlusion gradient is baked into the
## mesh, so the torso reads darker towards the belt without any extra lights.
static func _vc_material(rough: float = 0.78, metal: float = 0.0) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color.WHITE
	m.roughness = rough
	m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats.append(m)
	_base.append(Color.WHITE)
	return m


static func _shape(mesh: Mesh, color: Color, pos: Vector3, parent: Node3D, rough: float = 0.82, metal: float = 0.0) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _material(color, rough, metal)
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _shape_vc(mesh: Mesh, pos: Vector3, parent: Node3D, rough: float = 0.78, metal: float = 0.0) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _vc_material(rough, metal)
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


static func _joint(r: float, color: Color, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	## Anatomical joint ball: keeps the capsules connected at every angle.
	var mi := _sphere(r, color, pos, parent)
	mi.name = "Joint"
	return mi


## Round 40: радиус шарнира от толщины конечности. Считается один раз и в одном
## месте, поэтому «шар уже капсулы» больше не может появиться случайно.
static func seal_radius(limb_r: float) -> float:
	return limb_r * JOINT_SEAL


## Шарнир с уплощением по оси конечности: колено и локоть чуть сплющены сверху,
## поэтому читаются суставом, а не бильярдным шаром, вклеенным в ногу.
static func _joint_flat(limb_r: float, color: Color, pos: Vector3, parent: Node3D,
		flat: float = 0.92) -> MeshInstance3D:
	var mi := _joint(seal_radius(limb_r), color, pos, parent)
	mi.scale = Vector3(1.0, flat, 1.0)
	return mi


## An elliptical loft (see MeshKit.loft) as a vertex-coloured mesh node: the
## torso, the pelvis and the armour bands are all built this way, 12-16 sides.
static func _lofted(profile: Array, segments: int, col_low: Color, col_high: Color,
		bulge_front: float = 0.0, bulge_back: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = MeshKit.loft(profile, segments, col_low, col_high, bulge_front, bulge_back)
	mi.material_override = _vc_material()
	return mi


## A tapered limb segment from (radius, y) rows, smooth-shaded so a 12-sided
## thigh reads round instead of faceted.
static func _limb(parent: Node3D, rows: Array, segs: int, color: Color) -> MeshInstance3D:
	var profile: Array = []
	for row in rows:
		var pair: Array = row
		profile.append(Vector2(float(pair[0]), float(pair[1])))
	var mi := MeshInstance3D.new()
	mi.mesh = MeshKit.lathe(profile, segs, color.darkened(0.26), color.lightened(0.07))
	mi.material_override = _vc_material(0.8)
	parent.add_child(mi)
	return mi


## A torus ring: bracer cuffs, greave rims, sandal straps, collar bands.
static func _ring(radius_v: float, thickness: float, color: Color, pos: Vector3,
		parent: Node3D, metal: float = 0.5) -> MeshInstance3D:
	var m := TorusMesh.new()
	m.inner_radius = maxf(0.002, radius_v - thickness)
	m.outer_radius = radius_v + thickness
	m.rings = 16
	m.ring_segments = 6
	return _shape(m, color, pos, parent, 0.42, metal)


## A curved armour plate (helmet mask, cheek guard, flank plate, neck guard).
## `MeshKit.lathe_arc` bulges towards -Z, so a plate on the chest needs yaw PI.
static func _curved_plate(radius_v: float, half_h: float, arc: float, low: Color,
		high: Color, pos: Vector3, parent: Node3D, yaw: float = PI,
		metal: float = 0.5) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = MeshKit.lathe_arc(radius_v, half_h, arc, 14, low, high, 3)
	var mat := _vc_material(0.45, metal)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = yaw
	parent.add_child(mi)
	return mi


## A ring of rivets around a horizontal circle: helmet rim, belt, shield rim.
static func _rivets(parent: Node3D, count: int, radius_v: float, y: float,
		size: float, color: Color, centre: Vector3 = Vector3.ZERO,
		span: float = TAU) -> void:
	var i := 0
	while i < count:
		var a: float = -span * 0.5 + span * float(i) / float(count)
		var rv := _sphere(size, color,
			centre + Vector3(sin(a) * radius_v, y, cos(a) * radius_v), parent, 0.55)
		rv.name = "Rivet" + str(i)
		i += 1


# =========================================================== mesh utils ===

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		n: Vector3, ca: Color, cb: Color) -> void:
	# a,b on the bottom edge, c,d on the top edge of a trapezoid (a->d, b->c)
	st.set_normal(n)
	st.set_color(ca)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_color(ca)
	st.add_vertex(b)
	st.set_normal(n)
	st.set_color(cb)
	st.add_vertex(c)
	st.set_normal(n)
	st.set_color(ca)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_color(cb)
	st.add_vertex(c)
	st.set_normal(n)
	st.set_color(cb)
	st.add_vertex(d)


## A tapered box whose vertex colours fade from `col_b` (bottom) to `col_t`
## (top): the fake ambient-occlusion gradient of the cuirass and the skirt.
static func _frustum(wb: float, db: float, wt: float, dt: float, h: float,
		col_b: Color, col_t: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var b := [
		Vector3(-wb * 0.5, 0.0, -db * 0.5), Vector3(wb * 0.5, 0.0, -db * 0.5),
		Vector3(wb * 0.5, 0.0, db * 0.5), Vector3(-wb * 0.5, 0.0, db * 0.5),
	]
	var t := [
		Vector3(-wt * 0.5, h, -dt * 0.5), Vector3(wt * 0.5, h, -dt * 0.5),
		Vector3(wt * 0.5, h, dt * 0.5), Vector3(-wt * 0.5, h, dt * 0.5),
	]
	var i := 0
	while i < 4:
		var j := (i + 1) % 4
		var edge: Vector3 = b[j] - b[i]
		var riser: Vector3 = t[i] - b[i]
		var n: Vector3 = edge.cross(riser).normalized()
		if n.dot((b[i] + b[j]) * 0.5) < 0.0:
			n = -n
		_quad(st, b[i], b[j], t[j], t[i], n, col_b, col_t)
		i += 1
	_quad(st, b[3], b[2], t[2], t[3], Vector3.DOWN, col_b, col_b)
	_quad(st, t[0], t[1], t[2], t[3], Vector3.UP, col_t, col_t)
	return st.commit()


## A trapezoid plate hanging from its top edge; used by the cape segments.
static func _plate(top_w: float, bot_w: float, h: float, col_t: Color, col_b: Color, bow: float = 0.04) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 3
	var r := 0
	var prev: Array = []
	while r <= rows:
		var k := float(r) / float(rows)
		var w: float = lerpf(top_w, bot_w, k)
		var z: float = sin(k * PI) * bow
		var row: Array = []
		var c := 0
		while c <= 2:
			var cx := (float(c) / 2.0 - 0.5) * w
			var bend: float = (1.0 - absf(float(c) / 2.0 - 0.5) * 2.0) * bow * 0.6
			row.append({"p": Vector3(cx, -h * k, z + bend), "col": col_t.lerp(col_b, k)})
			c += 1
		if r > 0:
			var cc := 0
			while cc < 2:
				var a: Dictionary = prev[cc]
				var b2: Dictionary = prev[cc + 1]
				var c2: Dictionary = row[cc + 1]
				var d2: Dictionary = row[cc]
				var n := (Vector3(b2["p"]) - Vector3(a["p"])).cross(Vector3(d2["p"]) - Vector3(a["p"])).normalized()
				if n.z < 0.0:
					n = -n
				_quad(st, a["p"], b2["p"], c2["p"], d2["p"], n, a["col"], d2["col"])
				cc += 1
		prev = row
		r += 1
	return st.commit()


## A flat ring segment in the XZ plane: the player's health/stamina arcs.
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
	var m := CylinderMesh.new()
	m.top_radius = radius_v
	m.bottom_radius = radius_v * 0.94
	m.height = 0.005
	m.radial_segments = 24
	var mi := MeshInstance3D.new()
	mi.mesh = m
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.05, 0.03, 0.01, 0.45)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Round 37: ступень SHADOW (32.5 мм) общей лестницы `ArenaLayers.gd` —
	# выше следов боя и зон опасности, ниже маркеров и телеграфов
	mat.render_priority = 24
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mi.material_override = mat
	mi.position = Vector3(0, 0.0325, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Rotation for a hand socket, derived from the resting stance.
##
## `arm_deg` / `fore_deg` are the same constants the animator poses the arm
## with, so the chain arm * fore is the forearm's basis in the fighter's own
## space (forward = +Z, up = +Y). Inverting it turns the two "where should this
## end up" vectors into the socket's local rotation:
##
##   * `aim_up`   — where the socket's local +Y should point (blade axis / shield
##                  top edge)
##   * `aim_face` — where the socket's local +Z should point (blade flat normal
##                  / shield convex face)
##
## No magic Euler angles: change the stance and the grips follow.
## Round 32 — the rim glint mesh. A ribbon that walks a superellipse inscribed
## in the scutum's face (0.55 x 0.90 m), sitting 4 cm proud of the board so it
## never z-fights with the painted bronze. Additive gold, no shadow, no light.
static func _build_glint(parent: Node3D) -> Array:
	var half := Vector2(0.275, 0.451)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := 96
	var i := 0
	while i <= n:
		var a: float = TAU * float(i) / float(n)
		var ca: float = cos(a)
		var sa: float = sin(a)
		# superellipse p = 4: a rounded rectangle, not an oval
		var p := Vector2(half.x * signf(ca) * pow(absf(ca), 0.5),
			half.y * signf(sa) * pow(absf(sa), 0.5))
		var nrm := Vector2(p.x / maxf(half.x * half.x, 0.0001),
			p.y / maxf(half.y * half.y, 0.0001)).normalized()
		var inner: Vector2 = p - nrm * 0.026
		var outer: Vector2 = p + nrm * 0.012
		st.set_color(Color(1.0, 0.92, 0.62, 0.20))
		st.add_vertex(Vector3(inner.x, inner.y, 0.045))
		st.set_color(Color(1.0, 0.78, 0.30, 1.0))
		st.add_vertex(Vector3(outer.x, outer.y, 0.045))
		i += 1
	var mi := MeshInstance3D.new()
	mi.name = "RimGlint"
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(1.0, 0.82, 0.36, 1.0)
	mi.material_override = m
	mi.visible = false
	parent.add_child(mi)
	return [mi, m]


## The forearm's own +Y in the frame `_socket_basis` works in — the direction
## the fist pushes the blade. Same chain, so a derived aim is square to the arm
## by construction instead of by a hand-tuned guess.
static func _fore_y(arm_deg: Vector3, fore_deg: Vector3) -> Vector3:
	return (Basis.from_euler(_deg_to_rad_vec(arm_deg)) \
		* Basis.from_euler(_deg_to_rad_vec(fore_deg)) \
		* Vector3(0.0, 1.0, 0.0)).normalized()


## Round 37 — все базисы хвата для одного оружия в одном месте.
##
## Каждый профиль оружия задаёт свой доворот кисти (фальката загибает остриё
## вперёд, копьё выравнивает древко, булава опускает навершие). Это жёсткий
## поворот оружия в кулаке: он одинаков для стойки, блока и удара, поэтому не
## ломает ни одну позу из таблиц.
##
## Возвращает {weapon_basis, grip_cant, grip_guard, grip_block, aim_guard,
## aim_block}. `CharacterRigBuilder.build` вызывает её при спавне, а
## `apply_grip` — при смене оружия в забеге: второй дороги нет.
static func _grip_frames(weapon_kind: String, grip_cfg: Variant) -> Dictionary:
	var grip_cant := Basis()
	if typeof(grip_cfg) == TYPE_DICTIONARY:
		var gd: Dictionary = grip_cfg
		grip_cant = Basis.from_euler(Vector3(
			deg_to_rad(float(gd.get("pitch", 0.0))),
			deg_to_rad(float(gd.get("yaw", 0.0))),
			deg_to_rad(float(gd.get("roll", 0.0)))))
	var pole: bool = weapon_kind.to_lower() in POLE_WEAPONS
	# round 32: the guard and the block aim square to the arm, derived from the
	# very Euler chain the socket is built from (a shaft keeps its own cant)
	var aim_guard: Vector3 = WEAPON_AIM_GUARD_POLE if pole else \
		_square_to_arm(WEAPON_AIM_GUARD, STANCE_RIGHT_ARM, STANCE_RIGHT_FORE)
	var weapon_basis: Basis = _socket_basis(REF_RIGHT_ARM, REF_RIGHT_FORE,
		WEAPON_AIM, WEAPON_FLAT) * grip_cant
	var rest: Quaternion = weapon_basis.get_rotation_quaternion()
	var guard_basis: Basis = _socket_basis(STANCE_RIGHT_ARM, STANCE_RIGHT_FORE,
		aim_guard, WEAPON_FLAT)
	var aim_block: Vector3 = WEAPON_AIM_GUARD_POLE if pole else \
		_square_to_arm(WEAPON_AIM_BLOCK, BLOCK_RIGHT_ARM, BLOCK_RIGHT_FORE)
	var block_basis: Basis = _socket_basis(BLOCK_RIGHT_ARM, BLOCK_RIGHT_FORE,
		aim_block, WEAPON_FLAT)
	return {
		"weapon_basis": weapon_basis,
		"grip_cant": grip_cant,
		"grip_guard": rest.inverse() * guard_basis.get_rotation_quaternion(),
		"grip_block": rest.inverse() * block_basis.get_rotation_quaternion(),
		"aim_guard": aim_guard,
		"aim_block": aim_block,
	}


## Round 37 — пересобрать хват на уже построенной руке. Вызывается при смене
## оружия: меш, поворот кисти и стойка должны поменяться одним кадром, иначе
## гладиатор на секунду остаётся с копьём в кулаке мечника.
static func apply_grip(rig: Dictionary, cfg: Dictionary) -> void:
	var node: Node3D = rig.get("weapon_node", null)
	if node == null:
		return
	var kind := str(cfg.get("weapon", "sword")).to_lower()
	var frames: Dictionary = _grip_frames(kind, cfg.get("grip", {}))
	var basis: Basis = frames["weapon_basis"]
	node.basis = basis
	rig["weapon_basis"] = basis
	rig["grip_cant"] = frames["grip_cant"]
	rig["grip_guard"] = frames["grip_guard"]
	rig["grip_block"] = frames["grip_block"]
	rig["aim_guard"] = frames["aim_guard"]
	rig["aim_block"] = frames["aim_block"]
	rig["two_hand"] = bool(cfg.get("two_hand", false))
	rig["left_mode"] = str(cfg.get("left", left_mode_for(kind)))


## Round 32: a gripped sword leaves the fist SQUARE to the forearm. `want` says
## where the point should look; the part of it that runs along the arm is
## removed, so the blade cannot end up as an extension of the forearm no matter
## what the elbow is doing.
static func _square_to_arm(want: Vector3, arm_deg: Vector3, fore_deg: Vector3) -> Vector3:
	var w: Vector3 = want.normalized()
	var fy: Vector3 = _fore_y(arm_deg, fore_deg)
	var aim: Vector3 = w - fy * fy.dot(w)
	if aim.length() < 0.08:
		return w
	return aim.normalized()


static func _socket_basis(arm_deg: Vector3, fore_deg: Vector3,
		aim_up: Vector3, aim_face: Vector3) -> Basis:
	var fore := Basis.from_euler(_deg_to_rad_vec(arm_deg)) \
		* Basis.from_euler(_deg_to_rad_vec(fore_deg))
	var inv := fore.inverse()
	var y_axis: Vector3 = (inv * aim_up).normalized()
	var z_axis: Vector3 = inv * aim_face
	z_axis = (z_axis - y_axis * y_axis.dot(z_axis)).normalized()
	var x_axis: Vector3 = y_axis.cross(z_axis).normalized()
	return Basis(x_axis, y_axis, z_axis)


static func _deg_to_rad_vec(v: Vector3) -> Vector3:
	return Vector3(deg_to_rad(v.x), deg_to_rad(v.y), deg_to_rad(v.z))


# ================================================================ kits ====
## Round 41 — РОЛИ. Раньше все враги собирались одним и тем же телом: разница
## была только в цвете и оружии, поэтому мурмиллон, ретиарий и лучник читались
## одинаково. Теперь у каждой архетипной роли свой «набор»: чем покрыта голова,
## есть ли панцирь, чем заняты плечи, предплечья и голени, что висит за спиной.
## Набор — это словарь флагов, а не отдельная модель: тело остаётся одним, но
## силуэт у каждой роли свой, и его видно с игровой камеры.
##
## `legionary` — набор по умолчанию, ровно то тело, что было до раунда 41:
## гладиатор игрока, союзники и незнакомые роли выглядят как раньше.
static func kit_profile(kit: String) -> Dictionary:
	var p := {
		"kit": "legionary",
		"helmet": "galea",      # galea | none | hood | spangen | brim
		"crest": "low",         # low | tall | double | none
		"torso": "cuirass",     # cuirass | harness | tunic
		"shoulder": "pauldron", # pauldron | galerus | one | none
		"forearm": "bracer",    # bracer | manica | wraps | none
		"legs": "greaves",      # greaves | left | wraps | none
		"cape": false,
		"quiver": false,
		"net": false,
		"skirt": false,
		"headband": false,
	}
	match kit:
		"brawler":
			# вольный боец: без шлема, с повязкой на лбу, голый торс в ремнях
			p["helmet"] = "none"
			p["torso"] = "harness"
			p["shoulder"] = "one"
			p["forearm"] = "manica"
			p["legs"] = "wraps"
			p["headband"] = true
		"desert":
			# налётчик: капюшон, ткань вместо брони, обмотки на руках и ногах
			p["helmet"] = "hood"
			p["torso"] = "tunic"
			p["shoulder"] = "none"
			p["forearm"] = "wraps"
			p["legs"] = "wraps"
			p["skirt"] = true
		"murmillo":
			# мурмиллон: широкие поля гребнятого шлема, тяжёлая манника
			p["helmet"] = "brim"
			p["crest"] = "tall"
			p["forearm"] = "manica"
			p["legs"] = "left"
		"retiarius":
			# ретиарий: без шлема, галера на ЛЕВОМ плече, сеть на бедре
			p["helmet"] = "none"
			p["torso"] = "harness"
			p["shoulder"] = "galerus"
			p["forearm"] = "none"
			p["legs"] = "none"
			p["net"] = true
			p["headband"] = true
		"sagittarius":
			# сагиттарий: конический шлем без маски, колчан, туника до колен
			p["helmet"] = "spangen"
			p["crest"] = "none"
			p["torso"] = "tunic"
			p["shoulder"] = "none"
			p["forearm"] = "wraps"
			p["legs"] = "wraps"
			p["quiver"] = true
			p["skirt"] = true
		"champion":
			# чемпион: двойной гребень, плащ, золото поверх брони
			p["crest"] = "double"
			p["forearm"] = "manica"
			p["cape"] = true
	return p


# =============================================================== build ====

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

	# Round 41: набор роли. Всё, что ниже, читает его флаги, поэтому силуэт
	# задаётся в одном месте, а не разбросан по телу.
	var kit := str(cfg.get("kit", "legionary"))
	var kp: Dictionary = kit_profile(kit)
	var torso_style := str(kp["torso"])

	var model := Node3D.new()
	model.name = "Model"

	# ================================================================ legs
	var hips := Node3D.new()
	hips.name = "Hips"
	hips.position = Vector3(0, HIP_Y, 0)
	model.add_child(hips)

	var leg_style := str(kp["legs"])
	var leg_l := _build_leg("LeftLeg", 1.0, hips, skin, tunic, leg_style)
	var leg_r := _build_leg("RightLeg", -1.0, hips, skin, tunic, leg_style)

	# ============================================================== pelvis
	var pelvis := Node3D.new()
	pelvis.name = "Pelvis"
	hips.add_child(pelvis)
	# Pelvis: a 14-sided loft instead of a box, closed at the top so the hips
	# never show a seam when the ragdoll takes over.
	var pelvis_mesh := _lofted([
		Vector3(0.190, -0.20, 0.130),
		Vector3(0.225, -0.13, 0.155),
		Vector3(0.246, -0.05, 0.172),
		Vector3(0.238, 0.02, 0.162),
	], 14, tunic.darkened(0.46), tunic.darkened(0.10), 0.10, 0.06)
	pelvis_mesh.name = "PelvisLoft"
	pelvis.add_child(pelvis_mesh)

	# cingulum: the wide leather belt that ties the pelvis to the torso, with a
	# bronze buckle and the two hanging studs of a soldier's apron
	var belt := _lofted([
		Vector3(0.250, -0.015, 0.176),
		Vector3(0.264, 0.030, 0.188),
		Vector3(0.252, 0.075, 0.178),
	], 14, LEATHER.darkened(0.20), LEATHER.lightened(0.12), 0.08, 0.05)
	belt.name = "Cingulum"
	pelvis.add_child(belt)
	var buckle := _sphere(0.058, BRONZE, Vector3(0, 0.030, 0.196), pelvis, 0.65)
	buckle.name = "Buckle"
	buckle.scale = Vector3(1.30, 1.00, 0.40)
	var stud := 0
	while stud < 2:
		var sx: float = 0.055 * float(stud * 2 - 1)
		var stud_mi := _sphere(0.022, BRONZE, Vector3(sx, -0.015, 0.196), pelvis, 0.6)
		stud_mi.name = "Stud" + str(stud)
		stud += 1

	# pteruges: eleven leather straps that overlap the hip joints, so a falling
	# body never shows a gap between the belt and the thigh
	var pteruges := Node3D.new()
	pteruges.name = "Pteruges"
	pelvis.add_child(pteruges)
	var strip := 0
	while strip < 11:
		var ang := -PI * 1.02 + PI * 2.04 * float(strip) / 10.0
		var strap := _box(Vector3(0.066, 0.30, 0.042), PTERUGES,
			Vector3(sin(ang) * 0.232, -0.135, cos(ang) * 0.176), pteruges)
		strap.rotation.y = ang
		strap.rotation.x = 0.10
		strap.name = "Pteruges" + str(strip)
		var tip := _sphere(0.022, BRONZE_DARK,
			Vector3(sin(ang) * 0.238, -0.285, cos(ang) * 0.182), pteruges, 0.4)
		tip.name = "PterugesStud" + str(strip)
		strip += 1

	# =============================================================== torso
	var torso := Node3D.new()
	torso.name = "Torso"
	torso.position = Vector3(0, TORSO_Y, 0)
	hips.add_child(torso)

	# V-shaped cuirass: narrow at the waist, broad across the chest, with the
	# fake AO gradient baked into the vertex colours.
	# Cuirass: a 16-sided elliptical loft, narrow at the waist and broad across
	# the chest, with the front half pushed out to carve the V of a muscled
	# breastplate (lorica musculata) and the back left flatter.
	# голый торс — это тот же лофт в цвет кожи, ткань — тот же лофт в цвет ткани:
	# так у роли без панциря не появляется дыра на месте груди
	var torso_low: Color = tunic.darkened(0.40)
	var torso_high: Color = tunic.lightened(0.05)
	if torso_style == "harness":
		torso_low = skin.darkened(0.34)
		torso_high = skin.lightened(0.10)
	elif torso_style == "tunic":
		torso_low = tunic.darkened(0.46)
		torso_high = tunic.lightened(0.02)
	var cuirass := _lofted([
		Vector3(WAIST_SPAN * 0.5, 0.0, 0.150),
		Vector3(0.252, 0.085, 0.162),
		Vector3(0.298, 0.200, 0.182),
		Vector3(0.315, 0.290, 0.174),
		Vector3(0.292, SHOULDER_Y + 0.040, 0.150),
	], 16, torso_low, torso_high, 0.22, 0.10)
	cuirass.name = "Cuirass"
	torso.add_child(cuirass)

	# the sternum groove of the lorica: two angled ridges that meet in a V
	for sgn in [-1.0, 1.0]:
		var ridge := _box(Vector3(0.030, 0.185, 0.026), tunic.darkened(0.55),
			Vector3(0.052 * float(sgn), 0.215, 0.176), torso)
		ridge.rotation.z = -0.34 * float(sgn)
		ridge.name = "SternumRidge" + ("L" if float(sgn) > 0.0 else "R")

	# bronze breastplate: pectoral relief + abdominal rows, lit darker downwards
	var plate_col_top: Color = BRONZE.lightened(0.16) if is_player else trim.lightened(0.12)
	var plate_col_bot: Color = BRONZE_DARK if is_player else trim.darkened(0.25)
	var chest := _shape_vc(_frustum(0.43, 0.09, 0.50, 0.10, 0.26, plate_col_bot, plate_col_top),
		Vector3(0, 0.04, 0.135), torso, 0.42, 0.55)
	chest.name = "ChestPlate"
	var pec_l := _sphere(0.083, plate_col_top, Vector3(0.098, 0.245, 0.135), torso, 0.5)
	pec_l.scale = Vector3(1.0, 0.82, 0.55)
	pec_l.name = "PecL"
	var pec_r := _sphere(0.083, plate_col_top, Vector3(-0.098, 0.245, 0.135), torso, 0.5)
	pec_r.scale = Vector3(1.0, 0.82, 0.55)
	pec_r.name = "PecR"
	var ab := 0
	while ab < 3:
		var ay := 0.165 - float(ab) * 0.072
		var ac: Color = plate_col_top.lerp(plate_col_bot, 0.35 + float(ab) * 0.22)
		var al := _sphere(0.046, ac, Vector3(0.052, ay, 0.145), torso, 0.4)
		al.scale = Vector3(0.95, 0.7, 0.5)
		al.name = "AbL" + str(ab)
		var ar := _sphere(0.046, ac, Vector3(-0.052, ay, 0.145), torso, 0.4)
		ar.scale = Vector3(0.95, 0.7, 0.5)
		ar.name = "AbR" + str(ab)
		ab += 1

	# accent stripe down the middle of the tunic
	_box(Vector3(0.085, 0.16, 0.035), accent, Vector3(0, 0.20, 0.17), torso).name = "AccentStripe"

	# bronze collar rim: catches the sun and separates chest from neck
	var collar := _ring(0.226, 0.013, plate_col_top.lightened(0.10),
		Vector3(0, 0.296, 0.004), torso, 0.55)
	collar.name = "Collar"
	collar.scale = Vector3(1.20, 1.0, 1.02)
	# shoulder strap buckles over the collar bones
	var strap_i := 0
	while strap_i < 2:
		var sgn_s: float = 1.0 if strap_i == 0 else -1.0
		var buck := _box(Vector3(0.058, 0.032, 0.080), BRONZE_DARK,
			Vector3(0.168 * sgn_s, 0.300, 0.086), torso, 0.6)
		buck.rotation.z = 0.26 * sgn_s
		buck.name = "StrapBuckle" + str(strap_i)
		strap_i += 1
	# flank plates: two curved sheets that widen the chest silhouette
	var flank_i := 0
	while flank_i < 2:
		var sgn_f: float = 1.0 if flank_i == 0 else -1.0
		var flank := _curved_plate(0.240, 0.118, 84.0, tunic.darkened(0.46),
			tunic.lightened(0.04), Vector3(0, 0.170, 0), torso,
			PI * 0.5 * sgn_f, 0.42)
		flank.name = "FlankPlate" + ("L" if sgn_f > 0.0 else "R")
		flank_i += 1
	# hem band where the cuirass meets the belt
	var hem_band := _ring(0.214, 0.016, BRONZE_DARK, Vector3(0, 0.014, 0), torso, 0.6)
	hem_band.name = "CuirassHem"
	hem_band.scale = Vector3(1.08, 1.0, 1.04)

	# ---- Round 41: роль без панциря снимает металл и надевает своё ----------
	if torso_style != "cuirass":
		var armour_bits := ["ChestPlate", "PecL", "PecR", "AbL0", "AbL1", "AbL2",
			"AbR0", "AbR1", "AbR2", "AccentStripe", "Collar", "StrapBuckle0",
			"StrapBuckle1", "FlankPlateL", "FlankPlateR", "CuirassHem",
			"SternumRidgeL", "SternumRidgeR"]
		for bit in armour_bits:
			var nd := torso.find_child(str(bit), true, false)
			if nd != null:
				nd.visible = false
	if torso_style == "harness":
		_build_harness(torso, trim, tunic)
	if bool(kp["skirt"]) and torso_style == "tunic":
		# ткань вместо птеруг: ремни легионера в тунике не носят
		for kid in pelvis.get_children():
			if str(kid.name).begins_with("Pteruges"):
				kid.visible = false
		_build_skirt(pelvis, tunic, trim)

	# ================================================================ arms
	var right_arm := Node3D.new()
	right_arm.name = "RightArm"
	right_arm.position = Vector3(-SHOULDER_X, SHOULDER_Y, 0)
	torso.add_child(right_arm)
	var left_arm := Node3D.new()
	left_arm.name = "LeftArm"
	left_arm.position = Vector3(SHOULDER_X, SHOULDER_Y, 0)
	torso.add_child(left_arm)

	# deltoid ball under the pauldron plate: no shoulder gap at any rotation
	var delt_r := _joint(maxf(0.108, seal_radius(SHOULDER_R)), skin, Vector3(-0.02, 0.005, 0), right_arm)
	var delt_l := _joint(maxf(0.108, seal_radius(SHOULDER_R)), skin, Vector3(0.02, 0.005, 0), left_arm)
	delt_r.scale = Vector3(1.0, 0.95, 1.0)
	delt_l.scale = Vector3(1.0, 0.95, 1.0)
	# Round 41: плечи — часть набора. Легионер носит наплечники, ретиарий —
	# гале́р только на левом плече, налётчик — ничего.
	var shoulder_style := str(kp["shoulder"])
	if shoulder_style == "pauldron":
		# The plate hugs the deltoid ball (radius 0.108 at +0.005): a 0.125 cap
		# scaled 1.14 / 0.58 / 1.10 reaches 0.141 across, seats its underside at
		# -0.024 — inside the ball — and its inner edge at 0.11 from the shoulder
		# pivot, so there is no air between pauldron, joint and cuirass.
		var pauldron_r := _sphere(0.125, pauldron_col, Vector3(-0.012, 0.048, 0), right_arm, 0.5)
		pauldron_r.scale = Vector3(1.14, 0.58, 1.10)
		pauldron_r.name = "PauldronR"
		var pauldron_l := _sphere(0.125, pauldron_col, Vector3(0.012, 0.048, 0), left_arm, 0.5)
		pauldron_l.scale = Vector3(1.14, 0.58, 1.10)
		pauldron_l.name = "PauldronL"
		# a second, smaller plate gives the shoulder a layered silhouette from above
		var cap_r := _sphere(0.095, pauldron_col.darkened(0.12), Vector3(-0.018, 0.076, 0), right_arm, 0.55)
		cap_r.scale = Vector3(1.05, 0.40, 1.02)
		var cap_l := _sphere(0.095, pauldron_col.darkened(0.12), Vector3(0.018, 0.076, 0), left_arm, 0.55)
		cap_l.scale = Vector3(1.05, 0.40, 1.02)

		# rim + rivets on the shoulder plates so they read as hammered bronze
		var pauldron_rim_r := _ring(0.140, 0.011, pauldron_col.lightened(0.22),
			Vector3(-0.012, 0.012, 0), right_arm, 0.6)
		pauldron_rim_r.name = "PauldronRimR"
		pauldron_rim_r.scale = Vector3(1.12, 1.0, 1.08)
		var pauldron_rim_l := _ring(0.140, 0.011, pauldron_col.lightened(0.22),
			Vector3(0.012, 0.012, 0), left_arm, 0.6)
		pauldron_rim_l.name = "PauldronRimL"
		pauldron_rim_l.scale = Vector3(1.12, 1.0, 1.08)

		# shoulder sleeve: a leather hoop on top of each upper arm, so the joint
		# reads as pauldron over sleeve over deltoid with no slit at any rotation
		var sleeve_r := _ring(0.096, 0.014, tunic.darkened(0.30), Vector3(0, -0.014, 0), right_arm, 0.2)
		sleeve_r.name = "SleeveR"
		var sleeve_l := _ring(0.096, 0.014, tunic.darkened(0.30), Vector3(0, -0.014, 0), left_arm, 0.2)
		sleeve_l.name = "SleeveL"
	elif shoulder_style == "galerus":
		# гале́р: большая бронзовая пластина на ЛЕВОМ плече (ретиарий прикрывает
		# им голову от удара сверху), на правом — кожаная накладка
		var galerus := _sphere(0.148, BRONZE, Vector3(0.020, 0.052, 0), left_arm, 0.62)
		galerus.scale = Vector3(1.18, 0.52, 1.24)
		galerus.name = "Galerus"
		var gal_rim := _ring(0.164, 0.013, BRONZE_DARK, Vector3(0.020, 0.020, 0), left_arm, 0.6)
		gal_rim.scale = Vector3(1.16, 1.0, 1.20)
		gal_rim.name = "GalerusRim"
		_rivets(left_arm, 6, 0.150, 0.030, 0.011, BRONZE_DARK, Vector3(0.020, 0.0, 0.0))
		var pad := _sphere(0.108, LEATHER.lightened(0.12), Vector3(-0.012, 0.030, 0), right_arm, 0.0)
		pad.scale = Vector3(1.10, 0.50, 1.08)
		pad.name = "ShoulderPadR"
	elif shoulder_style == "one":
		# одна кожаная накладка на левом плече: дешёвая защита вольного бойца
		var one := _sphere(0.124, LEATHER.lightened(0.08), Vector3(0.014, 0.034, 0), left_arm, 0.0)
		one.scale = Vector3(1.12, 0.52, 1.12)
		one.name = "ShoulderPadL"
		var one_rim := _ring(0.130, 0.012, BRONZE_DARK, Vector3(0.014, 0.010, 0), left_arm, 0.5)
		one_rim.scale = Vector3(1.10, 1.0, 1.08)
		one_rim.name = "ShoulderRimL"

	var arm_meta := [
		[SHOULDER_R, 0.000], [0.090, -0.090], [0.080, -0.220], [0.072, -0.300],
	]
	_limb(right_arm, arm_meta, 12, skin).name = "UpperArmR"
	_limb(left_arm, arm_meta, 12, skin).name = "UpperArmL"

	# Round 41: манника — не для всех. У вольного бойца и мурмиллона рука
	# сегментирована, у налётчика только обмотки, у ретиария рука голая.
	var forearm_style := str(kp["forearm"])
	var manica_i := 0
	while forearm_style in ["bracer", "manica"] and manica_i < 4:
		var my: float = -0.048 - float(manica_i) * 0.060
		var hoop := _ring(0.0925 - float(manica_i) * 0.0045, 0.013,
			tunic.darkened(0.10 + float(manica_i) * 0.05), Vector3(0, my, 0),
			right_arm, 0.30)
		hoop.name = "Manica" + str(manica_i)
		manica_i += 1

	var right_fore := Node3D.new()
	right_fore.name = "RightForearm"
	right_fore.position = Vector3(0, -UPPER_ARM, 0)
	right_arm.add_child(right_fore)
	var elbow_r := _joint_flat(ELBOW_R, skin.darkened(0.04), Vector3.ZERO, right_fore)
	elbow_r.name = "ElbowCapR"
	var fore_meta := [
		[ELBOW_R, 0.000], [0.078, -0.075], [0.066, -0.190], [WRIST_R, -WRIST_Y],
	]
	_limb(right_fore, fore_meta, 12, skin).name = "ForearmR"
	_build_forearm_gear(right_fore, "R", forearm_style, tunic)

	var left_fore := Node3D.new()
	left_fore.name = "LeftForearm"
	left_fore.position = Vector3(0, -UPPER_ARM, 0)
	left_arm.add_child(left_fore)
	var elbow_l := _joint_flat(ELBOW_R, skin.darkened(0.04), Vector3.ZERO, left_fore)
	elbow_l.name = "ElbowCapL"
	_limb(left_fore, fore_meta, 12, skin).name = "ForearmL"
	_build_forearm_gear(left_fore, "L", forearm_style, tunic)

	# Round 40 — кисть на своём шарнире. Раньше кулак был приварен к предплечью:
	# запястье не могло ни довернуться, ни «просесть» под весом клинка. Теперь
	# в конце предплечья стоит `RightWrist`/`LeftWrist`, и всё содержимое кисти
	# живёт в его системе координат (смещения пересчитаны на WRIST_Y).
	var wrist_r := Node3D.new()
	wrist_r.name = "RightWrist"
	wrist_r.position = Vector3(0, -WRIST_Y, 0)
	right_fore.add_child(wrist_r)
	_joint(seal_radius(WRIST_R), skin.darkened(0.06), Vector3.ZERO, wrist_r).name = "WristBallR"
	var wrist_l := Node3D.new()
	wrist_l.name = "LeftWrist"
	wrist_l.position = Vector3(0, -WRIST_Y, 0)
	left_fore.add_child(wrist_l)
	_joint(seal_radius(WRIST_R), skin.darkened(0.06), Vector3.ZERO, wrist_l).name = "WristBallL"

	var hand_r := _box(Vector3(0.10, 0.115, 0.125), skin.darkened(0.05),
		Vector3(0, -0.025, 0.01), wrist_r)
	hand_r.name = "RightHand"
	var hand_l := _box(Vector3(0.10, 0.115, 0.125), skin.darkened(0.05),
		Vector3(0, -0.025, 0.01), wrist_l)
	hand_l.name = "LeftHand"

	# Кулак: ладонь, четыре пальца в два сгиба и большой палец поверх хвата.
	# Один блок-«кирпич» читался кирпичом; пальцы дают силуэт сжатой кисти с
	# любой стороны, а на оружии они обхватывают рукоять.
	var hand_i := 0
	while hand_i < 2:
		var wrist: Node3D = wrist_r if hand_i == 0 else wrist_l
		var side_h: float = 1.0 if hand_i == 0 else -1.0
		var thumb := _box(Vector3(0.042, 0.058, 0.052), skin.darkened(0.08),
			Vector3(0.040 * side_h, -0.048, 0.056), wrist)
		thumb.rotation_degrees = Vector3(24, 0, -18 * side_h)
		thumb.name = "Thumb" + ("R" if hand_i == 0 else "L")
		var knuckle := _box(Vector3(0.098, 0.030, 0.030), skin.lightened(0.04),
			Vector3(0, 0.017, 0.048), wrist)
		knuckle.name = "Knuckles" + ("R" if hand_i == 0 else "L")
		var band := _ring(0.070, 0.011, BRONZE_DARK, Vector3(0, 0.032, 0.01), wrist, 0.55)
		band.name = "WristBand" + ("R" if hand_i == 0 else "L")
		var f_i := 0
		while f_i < 4:
			var fx: float = (float(f_i) - 1.5) * 0.026
			# first phalanx: down over the palm, canted a little towards the thumb
			var p1 := _box(Vector3(0.023, 0.052, 0.030), skin.darkened(0.04),
				Vector3(fx, -0.082, 0.040), wrist)
			p1.rotation_degrees = Vector3(-16.0, 0.0, 0.0)
			p1.name = "Finger%s%da" % ["R" if hand_i == 0 else "L", f_i]
			# second phalanx curls back under the grip
			var p2 := _box(Vector3(0.022, 0.044, 0.028), skin.darkened(0.10),
				Vector3(fx, -0.104, 0.020), wrist)
			p2.rotation_degrees = Vector3(-58.0, 0.0, 0.0)
			p2.name = "Finger%s%db" % ["R" if hand_i == 0 else "L", f_i]
			f_i += 1
		hand_i += 1

	# ================================================================ head
	var neck := _cylinder(0.072, 0.11, skin.darkened(0.12), Vector3(0, 0.44, 0), torso)
	neck.name = "Neck"
	var head := Node3D.new()
	head.name = "HeadPivot"
	head.position = Vector3(0, HEAD_Y, 0.01)
	torso.add_child(head)
	var skull := _sphere(0.132, skin, Vector3.ZERO, head)
	skull.name = "Head"
	var jaw := _box(Vector3(0.15, 0.09, 0.13), skin.darkened(0.08), Vector3(0, -0.09, 0.03), head)

	# Round 41 — голова по роли: шлем легионера, широкополый мурмиллона,
	# конический «spangen» лучника, капюшон налётчика или голая голова с
	# повязкой у вольного бойца и ретиария.
	var head_style := str(kp["helmet"])
	var crest_style := str(kp["crest"])
	if head_style == "none":
		_build_bare_head(head, skin, helmet_col, crest_col, bool(kp["headband"]))
	elif head_style == "hood":
		_build_hood(head, skin, tunic, trim)
	else:
		_build_galea(head, helmet_col, crest_col, accent, is_player, trim,
			head_style, crest_style)

	# ================================================================ cape
	var cape: Node3D = null
	var cape_segs: Array = []
	var cape_col: Color = PLAYER_CAPE if is_player else Color("6d1a1a")
	if is_player or bool(kp["cape"]):
		cape = Node3D.new()
		cape.name = "Cape"
		cape.position = Vector3(0, SHOULDER_Y + 0.02, -0.17)
		torso.add_child(cape)
		var seg_h := 0.29
		var parent: Node3D = cape
		var s_idx := 0
		while s_idx < 4:
			var seg := Node3D.new()
			seg.name = "CapeSeg" + str(s_idx)
			if s_idx > 0:
				seg.position = Vector3(0, -seg_h * 0.96, 0)
			parent.add_child(seg)
			var top_w: float = 0.46 - float(s_idx) * 0.015
			var bot_w: float = 0.46 + float(s_idx) * 0.035
			var plate := _shape_vc(_plate(top_w, bot_w, seg_h,
				cape_col.lightened(0.12 - float(s_idx) * 0.04),
				cape_col.darkened(0.30 + float(s_idx) * 0.04)), Vector3.ZERO, seg, 0.95)
			plate.name = "CapeCloth" + str(s_idx)
			# soft folds: two vertical creases per segment, darker than the cloth
			var fold_i := 0
			while fold_i < 2:
				var fx: float = (float(fold_i) - 0.5) * top_w * 0.52
				var fold := _box(Vector3(0.030, seg_h * 0.92, 0.020),
					cape_col.darkened(0.42), Vector3(fx, -seg_h * 0.46, 0.012), seg, 0.0)
				fold.name = "CapeFold" + str(s_idx) + "_" + str(fold_i)
				fold_i += 1
			if s_idx == 0:
				var clasp_i := 0
				while clasp_i < 2:
					var cx2: float = 0.185 * (1.0 if clasp_i == 0 else -1.0)
					var clasp := _sphere(0.034, GOLD_TRIM, Vector3(cx2, 0.03, 0.010), seg, 0.7)
					clasp.scale = Vector3(1.0, 0.7, 0.45)
					clasp.name = "CapeClasp" + str(clasp_i)
					clasp_i += 1
			if s_idx == 3:
				var hem := _box(Vector3(bot_w - 0.01, 0.035, 0.03), GOLD_TRIM,
					Vector3(0, -seg_h + 0.02, 0.02), seg, 0.6)
				hem.name = "CapeHem"
			cape_segs.append(seg)
			parent = seg
			s_idx += 1

	# ====================================================== weapon / shield
	# Both sockets sit at the *centre of the fist* and are rotated by
	# `_socket_basis`, which inverts the stance chain: the weapon mesh is
	# authored along +Y with the grip centred on its origin, the shield mesh
	# with its +Z (convex face) forward and its grip on the origin, so this is
	# the only place the hand pose is converted into a grip pose.
	var weapon_node := Node3D.new()
	weapon_node.name = "RightHandSocket"
	hand_r.add_child(weapon_node)
	# Round 31/32: three socket bases, all derived from hand poses.
	#   weapon_basis — the fist as it is swung; baked from the REFERENCE pose so
	#                  the pose tables of every attack keep the aim they were
	#                  authored with, whatever the stance does;
	#   grip_guard   — the wrist cant that turns the same fist into the legionary
	#                  guard (blade forward and a little up, out of the board's
	#                  way);
	#   grip_block   — the wrist cant of the tap block, blade drawn back behind
	#                  the hip and canted outboard.
	var weapon_kind_now := str(cfg.get("weapon", "sword")).to_lower()
	var left_mode := str(cfg.get("left", left_mode_for(weapon_kind_now)))
	var two_hand := bool(cfg.get("two_hand", left_mode == "grip"))
	# Round 37 — хват в сокете считается ОДНОЙ функцией (`_grip_frames`), так что
	# смена оружия в забеге пересобирает те же три базиса, что и при спавне.
	var frames: Dictionary = _grip_frames(weapon_kind_now, cfg.get("grip", {}))
	var grip_cant: Basis = frames["grip_cant"]
	var aim_guard: Vector3 = frames["aim_guard"]
	var aim_block: Vector3 = frames["aim_block"]
	weapon_node.basis = frames["weapon_basis"]
	var grip_guard: Quaternion = frames["grip_guard"]
	var grip_block: Quaternion = frames["grip_block"]

	var shield_node := Node3D.new()
	shield_node.name = "LeftForearmSocket"
	hand_l.add_child(shield_node)
	shield_node.basis = _socket_basis(STANCE_LEFT_ARM, STANCE_LEFT_FORE,
		SHIELD_UP, SHIELD_FACE)
	# Round 32: the rim glint. A glowing gold outline hugging the scutum's rim,
	# hidden until the tap block fires — the player has to SEE the 0.4 s window
	# or the timing read is invisible. Additive, unshaded, a squircle that
	# follows a rectangular board closely.
	var glint: Array = _build_glint(shield_node)
	var glint_mi: MeshInstance3D = glint[0]
	var glint_mat: StandardMaterial3D = glint[1]

	# ---- Round 41: что висит за спиной и на бедре ------------------------
	if bool(kp["quiver"]):
		_build_quiver(torso, tunic, trim)
	if bool(kp["net"]):
		_build_net(pelvis)

	_polish_materials()

	# apply the resting stance
	right_arm.rotation_degrees = STANCE_RIGHT_ARM
	right_fore.rotation_degrees = STANCE_RIGHT_FORE
	left_arm.rotation_degrees = STANCE_LEFT_ARM
	left_fore.rotation_degrees = STANCE_LEFT_FORE

	return {
		"model": model,
		"hips": hips,
		"pelvis": pelvis,
		"torso": torso,
		"head": head,
		"helmet": head.get_node_or_null("Helmet"),
		"leg_l": leg_l,
		"leg_r": leg_r,
		"shin_l": leg_l.get_node_or_null("LeftShin"),
		"shin_r": leg_r.get_node_or_null("RightShin"),
		"foot_l": leg_l.get_node_or_null("LeftShin/LeftFoot"),
		"foot_r": leg_r.get_node_or_null("RightShin/RightFoot"),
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
		"wrist_r": wrist_r,
		"wrist_l": wrist_l,
		"toes_l": leg_l.get_node_or_null("LeftShin/LeftFoot/Toes"),
		"toes_r": leg_r.get_node_or_null("RightShin/RightFoot/Toes"),
		"cape": cape,
		"cape_segs": cape_segs,
		"crest_segs": head.get_meta("crest_segs", []),
		"weapon_node": weapon_node,
		"weapon_basis": weapon_node.basis,
		"grip_cant": grip_cant,
		"two_hand": two_hand,
		"left_mode": left_mode,
		"grip_guard": grip_guard,
		"grip_block": grip_block,
		"aim_guard": aim_guard,
		"aim_block": aim_block,
		"shield_node": shield_node,
		"shield_glint": glint_mi,
		"glint_mat": glint_mat,
		"materials": _mats.duplicate(),
		"base_colors": _base.duplicate(),
		"palette": {
			"cloth": tunic,
			"cloth_dark": tunic.darkened(0.28),
			"skin": skin,
			"helm": helmet_col,
			"crest": crest_col,
			"metal": pauldron_col,
		},
	}


## Skin and cloth are matte (roughness 0.78, no metallic sheen); bronze, steel
## and gold get the physical response they are supposed to have. Called once per
## rig, right before the parts are handed to the fighter.
const METAL_TONES := [Color("c08a3e"), Color("8a5f28"), Color("98a3b3"), Color("e0b44a")]

static func _is_metal_tone(c: Color) -> bool:
	for tone in METAL_TONES:
		if absf(c.r - tone.r) < 0.13 and absf(c.g - tone.g) < 0.13 and absf(c.b - tone.b) < 0.13:
			return true
	return false


static func _polish_materials() -> void:
	var i = 0
	while i < _mats.size():
		var m: StandardMaterial3D = _mats[i]
		if m == null:
			i += 1
			continue
		# a low specular kills the wet-plastic highlight the sun used to stamp on
		# shoulders and chests; the metal flag below restores it only for metal
		m.metallic_specular = 0.22
		var declared_metal: bool = m.metallic > 0.2
		var toned_metal: bool = false
		if i < _base.size():
			var base_col: Color = _base[i]
			toned_metal = base_col != Color.WHITE and _is_metal_tone(base_col)
		if declared_metal or toned_metal:
			m.metallic = 0.85
			m.roughness = 0.32
		else:
			m.metallic = 0.0
			m.roughness = maxf(m.roughness, 0.78)
		i += 1


# ============================================================ sub-builds ====

static func _build_leg(node_name: String, side: float, hips: Node3D, skin: Color, tunic: Color,
		leg_style: String = "greaves") -> Node3D:
	var leg := Node3D.new()
	leg.name = node_name
	leg.position = Vector3(STANCE_FOOT_X * side, -0.02, 0)
	hips.add_child(leg)
	# hip ball, tapered thigh, knee ball inside the shin pivot
	_joint_flat(HIP_R, skin.darkened(0.05), Vector3(0, 0.0, 0), leg, 0.96).name = "HipBall"
	_limb(leg, [[HIP_R, 0.000], [0.113, -0.080], [0.099, -0.280], [KNEE_R, -0.410]],
		12, skin).name = "Thigh"
	var shin := Node3D.new()
	shin.name = "LeftShin" if side > 0.0 else "RightShin"
	shin.position = Vector3(0, -THIGH, 0)
	leg.add_child(shin)
	var knee := _joint_flat(KNEE_R, skin.darkened(0.02), Vector3.ZERO, shin)
	knee.name = "KneeCap"
	# bronze knee guard (patella) over the joint
	var patella := _sphere(0.079, BRONZE_DARK, Vector3(0, 0.005, 0.056), shin, 0.55)
	patella.scale = Vector3(1.05, 0.95, 0.55)
	patella.name = "Patella"
	_limb(shin, [[0.084, 0.000], [0.089, -0.070], [0.071, -0.250], [ANKLE_R, -FOOT_Y]],
		12, skin.darkened(0.03)).name = "Shin"
	# Round 41: голень — по роли. Мурмиллон закрывает ТОЛЬКО левую (переднюю)
	# ногу, налётчик и лучник носят обмотки, ретиарий — ничего.
	var wears_greave: bool = leg_style == "greaves" or (leg_style == "left" and side > 0.0)
	if wears_greave:
		# greave: bronze on the shin, reads as a hard highlight from above
		var greave_col: Color = Color("b9a06a").lerp(tunic, 0.35)
		var greave := _cylinder(0.088, 0.20, greave_col, Vector3(0, -0.16, 0.004), shin, 0.6)
		greave.name = "Greave"
		# a raised centre ridge and two rims turn the cylinder into armour
		var g_ridge := _box(Vector3(0.020, 0.185, 0.028), greave_col.lightened(0.18),
			Vector3(0, -0.160, 0.084), shin, 0.55)
		g_ridge.name = "GreaveRidge"
		_ring(0.091, 0.010, BRONZE_DARK, Vector3(0, -0.066, 0.004), shin, 0.6).name = "GreaveTop"
		_ring(0.081, 0.010, BRONZE_DARK, Vector3(0, -0.256, 0.004), shin, 0.6).name = "GreaveCuff"
		# thigh strap with a bronze stud
		var thigh_strap := _ring(0.106, 0.012, LEATHER.lightened(0.18), Vector3(0, -0.150, 0), leg, 0.35)
		thigh_strap.name = "ThighStrap"
		var thigh_stud := _sphere(0.020, BRONZE, Vector3(0, -0.150, 0.104), leg, 0.6)
		thigh_stud.name = "ThighStud"
	elif leg_style == "wraps":
		# обмотки: три витка ткани от лодыжки вверх
		var wrap_col: Color = tunic.lightened(0.16)
		var w_i := 0
		while w_i < 3:
			var wy: float = -0.300 + float(w_i) * 0.075
			var wrap := _ring(0.078 - float(w_i) * 0.004, 0.024, wrap_col, Vector3(0, wy, 0.002), shin, 0.1)
			wrap.name = "ShinWrap" + str(w_i)
			w_i += 1
		_ring(0.106, 0.012, LEATHER.lightened(0.10), Vector3(0, -0.150, 0), leg, 0.25).name = "ThighStrap"
	# ---- ankle pivot -------------------------------------------------------
	# Round 25: the foot is no longer welded to the shin. A pivot at the ankle
	# lets the animator roll heel-to-toe, plant the sole flat on contact and
	# point the toes at push-off — the difference between walking and gliding.
	var ankle := Node3D.new()
	ankle.name = "LeftFoot" if side > 0.0 else "RightFoot"
	ankle.position = Vector3(0, -FOOT_Y, 0)
	shin.add_child(ankle)
	# Round 40: шарнир стопы и скруглённая пятка. Голень заканчивается на оси
	# переката, и без шара на подъёме пятки в стыке открывалась щель; плоский
	# торец подошвы при перекате втыкался углом в песок — теперь угол круглый.
	_joint(seal_radius(ANKLE_R), skin.darkened(0.06), Vector3.ZERO, ankle).name = "AnkleBall"
	# пятка: круглый задний угол подошвы. Низ шара — ровно на уровне подошвы
	# (−0.077 против −0.080), поэтому в песок она не проваливается
	var heel := _sphere(0.045, LEATHER, Vector3(0, -0.045, -0.052), ankle)
	heel.scale = Vector3(1.32, 0.72, 1.25)
	heel.name = "Heel"
	# foot: leather sole, three straps, three toes (all in the ankle's own frame)
	var foot := _box(Vector3(0.145, 0.08, 0.27), LEATHER, Vector3(0, -0.44 + FOOT_Y, 0.055), ankle)
	foot.name = "Foot"
	var strap_i := 0
	while strap_i < 3:
		var sz: float = -0.010 + float(strap_i) * 0.075
		var strap_mi := _box(Vector3(0.148, 0.014, 0.026), LEATHER.lightened(0.22),
			Vector3(0, -0.404 + FOOT_Y, sz), ankle, 0.3)
		strap_mi.name = "SandalStrap" + str(strap_i)
		strap_i += 1
	# Round 40: пальцы живут на своей оси — у плюсны. Пока стопа «катится»,
	# пальцы гасят перекат и остаются на песке, а не уезжают вместе с носком.
	var toes := Node3D.new()
	toes.name = "Toes"
	toes.position = Vector3(0, -TOE_Y, TOE_Z)
	ankle.add_child(toes)
	var toe_i := 0
	while toe_i < 3:
		var tx2: float = (float(toe_i) - 1.0) * 0.042
		# низ пальцев — на уровне подошвы (−0.080), а не под ней
		var toe := _sphere(0.026, skin.darkened(0.06), Vector3(tx2, -0.024, 0.074), toes)
		toe.scale = Vector3(1.0, 0.78, 1.30)
		toe.name = "Toe" + str(toe_i)
		toe_i += 1
	# ремешок по пальцам: тёмная полоса поверх плюсны читается как сандалий
	var toe_strap := _box(Vector3(0.128, 0.018, 0.030), LEATHER.lightened(0.20),
		Vector3(0, -0.006, 0.020), toes, 0.3)
	toe_strap.name = "ToeStrap"
	return leg


## Round 41 — чем закрыто предплечье. Легионер: кожаный наруч с бронзовыми
## обоймами. Мурмиллон: сегментированная манника. Налётчик: тканевые обмотки.
## Ретиарий: ничего — рука голая, чтобы тризубец держался «живой» рукой.
static func _build_forearm_gear(fore: Node3D, side: String, style: String, tunic: Color) -> void:
	if style == "bracer":
		_cylinder(0.080, 0.15, LEATHER, Vector3(0, -0.200, 0), fore)
		_ring(0.084, 0.011, BRONZE_DARK, Vector3(0, -0.130, 0), fore, 0.6).name = "BracerTop" + side
		_ring(0.072, 0.011, BRONZE_DARK, Vector3(0, -0.276, 0), fore, 0.6).name = "BracerCuff" + side
	elif style == "manica":
		var i := 0
		while i < 3:
			var hy: float = -0.120 - float(i) * 0.062
			var hoop := _ring(0.082 - float(i) * 0.004, 0.014,
				tunic.darkened(0.06 + float(i) * 0.05), Vector3(0, hy, 0), fore, 0.3)
			hoop.name = "ManicaFore" + side + str(i)
			i += 1
	elif style == "wraps":
		var wrap_col: Color = tunic.lightened(0.14)
		var w := 0
		while w < 3:
			var wy: float = -0.150 - float(w) * 0.050
			var wrap := _ring(0.076, 0.020, wrap_col, Vector3(0, wy, 0), fore, 0.1)
			wrap.name = "ForeWrap" + side + str(w)
			w += 1


## Round 41 — голая голова: короткая стрижка, борода и повязка в цвет роли.
## Вольный боец и ретиарий выходят на песок без шлема, и это должно читаться
## как решение, а не как забытый шлем.
static func _build_bare_head(head: Node3D, skin: Color, helm_col: Color,
		accent: Color, headband: bool) -> void:
	var hair_col: Color = Color("2b1d13")
	var hair := _sphere(0.138, hair_col, Vector3(0, 0.014, -0.012), head)
	hair.scale = Vector3(1.02, 0.92, 1.04)
	hair.name = "Hair"
	# стрижка «под горшок»: тёмная кромка над ушами, лоб открыт
	var fringe := _box(Vector3(0.230, 0.055, 0.030), hair_col.darkened(0.20),
		Vector3(0, 0.052, 0.108), head)
	fringe.rotation_degrees = Vector3(12, 0, 0)
	fringe.name = "HairFringe"
	var beard := _box(Vector3(0.128, 0.070, 0.070), hair_col.lightened(0.06),
		Vector3(0, -0.112, 0.056), head)
	beard.name = "Beard"
	if headband:
		var band := _ring(0.138, 0.020, accent, Vector3(0, 0.044, -0.004), head, 0.1)
		band.scale = Vector3(1.02, 1.0, 1.04)
		band.name = "Headband"
		# узел повязки на затылке
		var knot := _sphere(0.030, accent.darkened(0.10), Vector3(0, 0.040, -0.136), head, 0.0)
		knot.scale = Vector3(1.2, 0.9, 0.9)
		knot.name = "HeadbandKnot"


## Round 41 — капюшон налётчика: ткань по затылку, накинутая на плечи, и
## закрывающая нижнюю половину лица накидка. Из-под капюшона видны только глаза.
static func _build_hood(head: Node3D, skin: Color, tunic: Color, trim: Color) -> void:
	# светлая песчаная ткань: капюшон должен читаться светлым пятном на тёмном
	# теле, иначе на игровой камере налётчик неотличим от вольного бойца
	var hood_col: Color = Color("d9c7a2").lerp(tunic, 0.22)
	var hood := Node3D.new()
	hood.name = "Hood"
	head.add_child(hood)
	var cowl := _curved_plate(0.176, 0.170, 232.0, hood_col.darkened(0.28),
		hood_col.lightened(0.10), Vector3(0, 0.010, -0.006), hood, 0.0, 0.0)
	cowl.name = "Cowl"
	cowl.rotation_degrees = Vector3(-6, 0, 0)
	# накидка на плечи: конус ткани от шеи вниз
	var mantle := MeshInstance3D.new()
	mantle.name = "Mantle"
	mantle.mesh = MeshKit.lathe([
		Vector2(0.150, -0.230), Vector2(0.230, -0.170), Vector2(0.246, -0.120),
	], 16, hood_col.darkened(0.42), hood_col.darkened(0.10), false, false)
	mantle.material_override = _vc_material(0.95)
	mantle.position = Vector3(0, 0.020, -0.010)
	hood.add_child(mantle)
	# вуаль: ткань от переносицы до подбородка, оставляет полосу глаз
	var veil := _box(Vector3(0.190, 0.120, 0.030), hood_col.darkened(0.46),
		Vector3(0, -0.072, 0.116), hood, 0.0)
	veil.rotation_degrees = Vector3(-6, 0, 0)
	veil.name = "Veil"
	# ободок капюшона в цвет отделки
	var trim_band := _ring(0.170, 0.014, trim.darkened(0.15), Vector3(0, 0.136, -0.010), hood, 0.2)
	trim_band.scale = Vector3(1.04, 1.0, 1.06)
	trim_band.name = "HoodTrim"


## Round 41 — колчан сагиттария: труба за спиной, четыре стрелы с оперением.
static func _build_quiver(torso: Node3D, tunic: Color, trim: Color) -> void:
	var quiver := Node3D.new()
	quiver.name = "Quiver"
	quiver.position = Vector3(-0.128, 0.215, -0.238)
	quiver.rotation_degrees = Vector3(-18, 0, 26)
	torso.add_child(quiver)
	var tube := _cylinder(0.062, 0.360, LEATHER.darkened(0.10), Vector3.ZERO, quiver, 0.1)
	tube.name = "QuiverTube"
	_ring(0.068, 0.012, BRONZE_DARK, Vector3(0, 0.150, 0), quiver, 0.5).name = "QuiverLip"
	_ring(0.068, 0.012, BRONZE_DARK, Vector3(0, -0.090, 0), quiver, 0.5).name = "QuiverBand"
	var strap := _box(Vector3(0.050, 0.320, 0.026), LEATHER.lightened(0.08),
		Vector3(0.070, 0.030, 0.058), quiver, 0.0)
	strap.rotation_degrees = Vector3(0, 0, -22)
	strap.name = "QuiverStrap"
	var i := 0
	while i < 4:
		var ax: float = (float(i) - 1.5) * 0.030
		var shaft := _cylinder(0.008, 0.180, Color("b08a53"),
			Vector3(ax, 0.245, -0.008), quiver, 0.2)
		shaft.name = "Arrow" + str(i)
		var fletch_col: Color = trim.lightened(0.10) if i % 2 == 0 else Color("dc2626")
		var fletch := _box(Vector3(0.030, 0.052, 0.008), fletch_col,
			Vector3(ax, 0.320, -0.008), quiver, 0.0)
		fletch.name = "Fletch" + str(i)
		i += 1


## Round 41 — сеть ретиария: бухта верёвки на левом бедре и пара свисающих
## концов. Он ею не бьёт (это силуэт), но по ней роль читается сразу.
static func _build_net(pelvis: Node3D) -> void:
	var net := Node3D.new()
	net.name = "Net"
	net.position = Vector3(0.196, -0.128, 0.150)
	net.rotation_degrees = Vector3(0, 0, 6)
	pelvis.add_child(net)
	var rope: Color = Color("cbb894")
	# бухта висит на передней стороне бедра и развёрнута к камере: три витка
	# верёвки видны как кольца, а не как ребро тора
	var i := 0
	while i < 3:
		var coil := _ring(0.106 - float(i) * 0.011, 0.019, rope.darkened(float(i) * 0.07),
			Vector3(0, -float(i) * 0.014, float(i) * 0.022), net, 0.0)
		coil.rotation_degrees = Vector3(90, 0, 0)
		coil.scale = Vector3(1.0, 0.86, 1.0)
		coil.name = "NetCoil" + str(i)
		i += 1
	# узел, которым бухта привязана к поясу
	var knot := _sphere(0.034, rope, Vector3(0.0, 0.098, 0.024), net, 0.0)
	knot.name = "NetKnot"
	var tail_i := 0
	while tail_i < 3:
		var tx: float = (float(tail_i) - 1.0) * 0.030
		var tail := _cylinder(0.011, 0.260, rope.darkened(0.10),
			Vector3(tx * 0.9, -0.196, 0.034 + 0.010 * float(tail_i)), net, 0.0)
		tail.rotation_degrees = Vector3(8.0 * float(tail_i - 1), 0, -6.0 * float(tail_i - 1))
		tail.name = "NetTail" + str(tail_i)
		tail_i += 1


## Round 41 — сбруя вместо панциря: два ремня крест-накрест по груди, бронзовое
## кольцо на грудине и наплечные бляхи. Голый торс волей-неволей должен чем-то
## держаться, иначе «без брони» читается как «недоделанная модель».
static func _build_harness(torso: Node3D, trim: Color, tunic: Color) -> void:
	var strap_col: Color = LEATHER.lightened(0.10)
	var i := 0
	while i < 2:
		var sgn: float = 1.0 if i == 0 else -1.0
		var strap := _box(Vector3(0.062, 0.330, 0.030), strap_col,
			Vector3(0.086 * sgn, 0.185, 0.158), torso, 0.0)
		strap.rotation.z = 0.30 * sgn
		strap.name = "HarnessStrap" + str(i)
		var plate := _box(Vector3(0.080, 0.052, 0.036), trim.darkened(0.18),
			Vector3(0.150 * sgn, 0.288, 0.130), torso, 0.5)
		plate.rotation.z = 0.22 * sgn
		plate.name = "HarnessPlate" + str(i)
		i += 1
	var ring := _ring(0.054, 0.014, BRONZE, Vector3(0, 0.198, 0.172), torso, 0.7)
	ring.rotation_degrees = Vector3(90, 0, 0)
	ring.name = "HarnessRing"
	# широкий поясной ремень поверх голого живота
	var belt := _box(Vector3(0.430, 0.066, 0.300), tunic.darkened(0.30),
		Vector3(0, 0.070, 0.010), torso, 0.0)
	belt.name = "HarnessBelt"
	_box(Vector3(0.075, 0.052, 0.040), BRONZE, Vector3(0, 0.070, 0.158), torso, 0.6).name = "HarnessBuckle"


## Round 41 — туника до колен: широкие полотнища ткани вместо узких птеруг.
static func _build_skirt(pelvis: Node3D, tunic: Color, trim: Color) -> void:
	var skirt := Node3D.new()
	skirt.name = "Skirt"
	pelvis.add_child(skirt)
	var strips := 12
	var i := 0
	while i < strips:
		var ang: float = -PI + TAU * float(i) / float(strips - 1)
		var cloth_col: Color = tunic.lightened(0.05).lerp(tunic.darkened(0.25), 0.30)
		if i % 2 == 0:
			cloth_col = cloth_col.darkened(0.10)
		var panel := _box(Vector3(0.098, 0.300, 0.038), cloth_col,
			Vector3(sin(ang) * 0.235, -0.140, cos(ang) * 0.180), skirt)
		panel.rotation.y = ang
		panel.rotation.x = 0.06
		panel.name = "Skirt" + str(i)
		i += 1
	var hem := _ring(0.242, 0.013, trim.darkened(0.10), Vector3(0, -0.020, 0), skirt, 0.3)
	hem.scale = Vector3(1.0, 1.0, 0.78)
	hem.name = "SkirtHem"


static func _build_galea(head: Node3D, helm_col: Color, crest_col: Color, accent: Color,
		is_player: bool, trim: Color, style: String = "galea",
		crest_style: String = "low") -> void:
	var helmet := Node3D.new()
	helmet.name = "Helmet"
	head.add_child(helmet)

	# ---- dome: a lathe-turned galea, wide at the brow, tapering to the crown
	var dome := MeshInstance3D.new()
	dome.name = "Dome"
	if style == "spangen":
		# конический шлем: узкое темя, без маски и нащёчников
		dome.mesh = MeshKit.lathe([
			Vector2(0.112, -0.070), Vector2(0.150, -0.030), Vector2(0.166, 0.020),
			Vector2(0.150, 0.086), Vector2(0.106, 0.150), Vector2(0.040, 0.196),
			Vector2(0.010, 0.214),
		], 18, helm_col.darkened(0.30), helm_col.lightened(0.20))
	else:
		dome.mesh = MeshKit.lathe([
			Vector2(0.118, -0.086), Vector2(0.156, -0.052), Vector2(0.172, 0.006),
			Vector2(0.168, 0.062), Vector2(0.142, 0.110), Vector2(0.092, 0.152),
			Vector2(0.032, 0.170),
		], 18, helm_col.darkened(0.26), helm_col.lightened(0.16))
	dome.material_override = _vc_material(0.40, 0.55)
	dome.position = Vector3(0, 0.004, -0.012)
	dome.scale = Vector3(1.04, 1.0, 1.10)
	helmet.add_child(dome)

	# ---- comb: the raised spine the crest rides on
	if crest_style != "none":
		var comb := _box(Vector3(0.030, 0.052, 0.250), helm_col.lightened(0.30),
			Vector3(0, 0.170, -0.022), helmet, 0.45)
		comb.name = "Comb"
		comb.rotation_degrees = Vector3(-9, 0, 0)
		var finial := _sphere(0.024, BRONZE, Vector3(0, 0.192, -0.014), helmet, 0.65)
		finial.name = "Finial"
		if crest_style == "double":
			# двойной гребень: второй шип поперёк темени
			var comb2 := _box(Vector3(0.150, 0.040, 0.045), helm_col.lightened(0.34),
				Vector3(0, 0.182, 0.010), helmet, 0.45)
			comb2.name = "Comb2"

	# ---- brow band with a ring of rivets
	var rim := _ring(0.170, 0.013, helm_col.lightened(0.26), Vector3(0, -0.028, -0.010), helmet, 0.65)
	rim.name = "Rim"
	rim.scale = Vector3(1.05, 1.0, 1.09)
	_rivets(helmet, 10, 0.172, -0.030, 0.0105, BRONZE_DARK, Vector3(0, 0, -0.010))
	var brow := _box(Vector3(0.250, 0.030, 0.070), helm_col.lightened(0.16),
		Vector3(0, 0.008, 0.128), helmet, 0.4)
	brow.name = "Brow"
	brow.rotation_degrees = Vector3(10, 0, 0)

	# ---- broad brim: мурмиллонский шлем с полями, закрывающими шею и плечи
	if style == "brim":
		var brim := _ring(0.196, 0.020, helm_col.darkened(0.16),
			Vector3(0, -0.052, -0.010), helmet, 0.5)
		brim.scale = Vector3(1.16, 1.0, 1.22)
		brim.name = "Brim"
		_rivets(helmet, 12, 0.206, -0.056, 0.010, BRONZE_DARK, Vector3(0, 0, -0.010))
	if style == "spangen":
		# назальный наносник и лобная обойма — вся защита лица у лучника
		var nasal := _box(Vector3(0.026, 0.120, 0.022), helm_col.lightened(0.10),
			Vector3(0, -0.040, 0.152), helmet, 0.5)
		nasal.rotation_degrees = Vector3(-6, 0, 0)
		nasal.name = "Nasal"
		var band2 := _ring(0.166, 0.014, helm_col.lightened(0.28),
			Vector3(0, -0.020, -0.008), helmet, 0.6)
		band2.name = "BrowBand"

	# ---- face mask: a curved plate with two dark eye slits
	var full_face: bool = style != "spangen"
	var mask := _curved_plate(0.152, 0.086, 132.0, helm_col.darkened(0.30),
		helm_col.lightened(0.08), Vector3(0, -0.050, -0.008), helmet, PI, 0.5)
	mask.name = "FaceMask"
	mask.visible = full_face
	var eye_i := 0
	while eye_i < 2 and full_face:
		var ex: float = 0.047 * (1.0 if eye_i == 0 else -1.0)
		var slit := _box(Vector3(0.054, 0.019, 0.026), Color("0a0e13"),
			Vector3(ex, -0.018, 0.150), helmet, 0.15)
		slit.name = "EyeSlit" + str(eye_i)
		eye_i += 1
	# a heavy grille over the mouth keeps the face from looking empty
	if not is_player and full_face:
		var bar_i := 0
		while bar_i < 3:
			var bx: float = (float(bar_i) - 1.0) * 0.036
			var bar := _box(Vector3(0.013, 0.070, 0.020), helm_col.darkened(0.10),
				Vector3(bx, -0.088, 0.152), helmet, 0.4)
			bar.name = "Grille" + str(bar_i)
			bar_i += 1

	# ---- deep neck guard, flaring back and down
	var guard := _curved_plate(0.160, 0.052, 150.0, helm_col.darkened(0.14),
		helm_col.darkened(0.02), Vector3(0, -0.088, -0.014), helmet, 0.0, 0.5)
	guard.name = "NeckGuard"
	guard.rotation_degrees = Vector3(-14, 0, 0)
	guard.visible = full_face

	# ---- cheek guards: curved plates either side of the face
	var cheek_i := 0
	while cheek_i < 2:
		var sgn_c: float = 1.0 if cheek_i == 0 else -1.0
		var cheek := _curved_plate(0.154, 0.082, 74.0, helm_col.darkened(0.16),
			helm_col.lightened(0.06), Vector3(0, -0.078, 0), helmet,
			PI + 0.86 * sgn_c, 0.5)
		cheek.name = "CheekGuard" + ("L" if sgn_c > 0.0 else "R")
		cheek.visible = full_face
		cheek_i += 1

	if not is_player and style != "spangen":
		var band := _box(Vector3(0.32, 0.045, 0.10), accent, Vector3(0, 0.045, 0.055), helmet)
		band.name = "AccentBand"

	# ---- crest (crista): overlapping arc segments, chained for lag ----------
	var segs: Array = []
	if crest_style == "none":
		head.set_meta("crest_segs", segs)
		return
	var crest_tall: float = 1.35 if crest_style in ["tall", "double"] else 1.0
	var crest_base := _box(Vector3(0.048, 0.042, 0.130), BRONZE,
		Vector3(0, 0.150, 0.078), helmet, 0.6)
	crest_base.name = "CrestBase"
	crest_base.rotation_degrees = Vector3(12, 0, 0)
	var count := 7
	var pts: Array = []
	var i := 0
	while i < count:
		var k := float(i) / float(count - 1)          # 0 at the brow, 1 at the rear
		var h: float = (0.072 + sin(k * PI) * 0.070) * (1.22 if is_player else 1.0) * crest_tall
		pts.append({
			"p": Vector3(0, 0.128 + sin(k * PI) * 0.062 - k * 0.030, 0.115 - k * 0.315),
			"h": h,
			"k": k,
		})
		i += 1
	var prev: Node3D = helmet
	var prev_p := Vector3.ZERO
	i = 0
	while i < count:
		var seg := Node3D.new()
		seg.name = "CrestSeg" + str(i)
		var p: Vector3 = pts[i]["p"]
		seg.position = p - prev_p
		prev.add_child(seg)
		var hh: float = pts[i]["h"]
		var kk: float = pts[i]["k"]
		var tuft := _sphere(0.058, crest_col.darkened(0.04 + kk * 0.14), Vector3.ZERO, seg, 0.3)
		tuft.scale = Vector3(0.40, hh / 0.058, 1.72)
		tuft.name = "Plume"
		segs.append(seg)
		prev = seg
		prev_p = p
		i += 1
	head.set_meta("crest_segs", segs)


static func _add_mesh(mesh: Mesh, color: Color, pos: Vector3, parent: Node3D,
		metal: float = 0.0, rough: float = 0.6) -> MeshInstance3D:
	return _shape(mesh, color, pos, parent, rough, metal)
