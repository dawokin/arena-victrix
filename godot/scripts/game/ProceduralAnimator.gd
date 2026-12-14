extends RefCounted
## ProceduralAnimator — gladiator biomechanics for Arena Victrix.
##
## The Fighter owns gameplay (hp, states, timers); this object owns *only* the
## pose. Every frame `update(delta, state)` rewrites the whole rig from the
## current motion, so nothing accumulates and nothing snaps:
##
##   • Combat idle  — staggered stance, bent knees, bladed torso, breathing,
##                    shield covering the chest, weapon hand at the hip.
##   • Locomotion   — speed/turn aware, driven by forward_dot / right_dot, so
##                    running forward, strafing and backing off all cycle the
##                    legs differently (no moon-walk).
##   • Attacks      — three phases (windup → strike → recovery) with the pelvis
##                    and chest leading the motion; the pattern depends on the
##                    weapon class (slash / chop / thrust).
##   • Secondary    — cape and crest are damped spring chains reacting to linear
##                    and angular velocity, plus hit and block recoil impulses.

const Rig = preload("res://scripts/game/CharacterRigBuilder.gd")

# ---- tuning --------------------------------------------------------------
const IDLE_BREATH_HZ := 1.8      # chest rise/fall
const IDLE_CROUCH := 0.06        # hips drop from full height
const STANCE_PELVIS_YAW := 22.0  # pelvis bladed ~22° to the right
const STANCE_CHEST_YAW := -10.0  # chest counter-rotates 10° (net ~12° open)
const STANCE_TOE_OUT := 25.0     # back foot turned out
const RUN_LEAN_MAX := 14.0       # degrees of forward lean at full speed
const KNEE_FLEX_MAX := 1.13      # 65°
const LUNGE_MAX := 0.13          # hips push into a strike (m)
const STRIKE_TIME := 0.16        # matches Fighter's strike window

## Per-weapon-class attack poses. `wind` is the anticipation, `hit` the contact
## frame; both are absolute local rotations of the arm pivots (degrees), plus
## the torso twist (radians), lean and lunge the strike drives.
const PATTERNS := {
	"slash": {
		"wind": {"arm": Vector3(20.0, -52.0, 22.0), "fore": Vector3(-86.0, -14.0, 8.0),
			"twist": -0.46, "lean": -0.05, "lunge": -0.03},
		"hit": {"arm": Vector3(2.0, 44.0, -18.0), "fore": Vector3(-24.0, 8.0, 0.0),
			"twist": 0.55, "lean": 0.13, "lunge": 0.10},
	},
	"chop": {
		"wind": {"arm": Vector3(-104.0, -14.0, 12.0), "fore": Vector3(-52.0, 0.0, 0.0),
			"twist": -0.26, "lean": -0.11, "lunge": -0.05},
		"hit": {"arm": Vector3(48.0, 6.0, 6.0), "fore": Vector3(-18.0, 0.0, 0.0),
			"twist": 0.30, "lean": 0.22, "lunge": 0.12},
	},
	"thrust": {
		"wind": {"arm": Vector3(56.0, -18.0, 16.0), "fore": Vector3(-96.0, -6.0, 0.0),
			"twist": -0.34, "lean": -0.04, "lunge": -0.06},
		"hit": {"arm": Vector3(-62.0, 10.0, 4.0), "fore": Vector3(-6.0, 0.0, 0.0),
			"twist": 0.34, "lean": 0.16, "lunge": 0.16},
	},
}

const THRUST_WEAPONS := ["hasta", "trident", "spear", "pike"]
const CHOP_WEAPONS := ["mace", "greatsword", "labrys", "axe", "hammer"]


## Critically-ish damped spring, used for every secondary motion.
class Spring:
	var value: float = 0.0
	var vel: float = 0.0
	var target: float = 0.0
	var stiffness: float = 120.0
	var damping: float = 14.0

	func _init(v: float = 0.0, k: float = 120.0, d: float = 14.0) -> void:
		value = v
		stiffness = k
		damping = d

	func step(dt: float) -> float:
		var acc: float = (target - value) * stiffness - vel * damping
		vel += acc * dt
		value += vel * dt
		return value

	func kick(v: float) -> void:
		vel += v

	func set_now(v: float) -> void:
		value = v
		vel = 0.0
		target = v


# ---- rig ---------------------------------------------------------------
var _model: Node3D
var _hips: Node3D
var _pelvis: Node3D
var _torso: Node3D
var _head: Node3D
var _arm_r: Node3D
var _fore_r: Node3D
var _arm_l: Node3D
var _fore_l: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _shin_l: Node3D
var _shin_r: Node3D
var _shield: Node3D
var _cape_segs: Array = []
var _crest_segs: Array = []

# ---- state -------------------------------------------------------------
var weapon_kind: String = "sword"
var pattern: String = "slash"
var is_player: bool = false
var is_ally: bool = false
var is_humanoid_big: bool = false

var t: float = 0.0
var phase: float = 0.0
var speed_norm: float = 0.0
var forward_dot: float = 1.0
var right_dot: float = 0.0

var _swing: Spring            # right arm vertical swing (degrees)
var _twist: Spring            # pelvis/chest twist (radians)
var _lean: Spring             # torso pitch (radians)
var _crouch: Spring           # hips drop (m)
var _lunge: Spring            # hips forward push (m)
var _hit: Spring              # recoil from taking damage (radians)
var _block_kick: Spring       # shield recoil (radians)
var _dash: Spring             # dash lean blend
var _block: float = 0.0
var _shield_yaw: float = 35.0
var _cape: Array = []
var _crest: Array = []
var _last_yaw: float = 0.0
var _ang_vel: float = 0.0
var _prev_speed: float = 0.0
var _accel: float = 0.0


func _init(rig: Dictionary, p_weapon_kind: String, p_is_player: bool, p_is_ally: bool = false) -> void:
	_model = rig.get("model", null)
	_hips = rig.get("hips", null)
	_pelvis = rig.get("pelvis", null)
	_torso = rig.get("torso", null)
	_head = rig.get("head", null)
	_arm_r = rig.get("arm_r", null)
	_fore_r = rig.get("fore_r", null)
	_arm_l = rig.get("arm_l", null)
	_fore_l = rig.get("fore_l", null)
	_leg_l = rig.get("leg_l", null)
	_leg_r = rig.get("leg_r", null)
	_shin_l = rig.get("shin_l", null)
	_shin_r = rig.get("shin_r", null)
	_shield = rig.get("shield_node", null)
	_cape_segs = rig.get("cape_segs", [])
	_crest_segs = rig.get("crest_segs", [])

	weapon_kind = p_weapon_kind
	is_player = p_is_player
	is_ally = p_is_ally
	pattern = _pattern_for(weapon_kind)

	_swing = Spring.new(0.0, 190.0, 20.0)
	_twist = Spring.new(0.0, 160.0, 18.0)
	_lean = Spring.new(0.0, 150.0, 17.0)
	_crouch = Spring.new(IDLE_CROUCH, 210.0, 22.0)
	_lunge = Spring.new(0.0, 240.0, 24.0)
	_hit = Spring.new(0.0, 150.0, 11.0)
	_block_kick = Spring.new(0.0, 220.0, 12.0)
	_dash = Spring.new(0.0, 130.0, 15.0)

	var i := 0
	while i < _cape_segs.size():
		_cape.append(Spring.new(0.06 + float(i) * 0.03, 90.0 - float(i) * 10.0, 10.0 - float(i) * 0.6))
		i += 1
	i = 0
	while i < _crest_segs.size():
		_crest.append(Spring.new(0.0, 170.0 - float(i) * 12.0, 13.0))
		i += 1


func _pattern_for(kind: String) -> String:
	var k := kind.to_lower()
	if k in THRUST_WEAPONS:
		return "thrust"
	if k in CHOP_WEAPONS:
		return "chop"
	return "slash"


# =============================================================== impulses ==

func on_damage(strength: float = 1.0) -> void:
	if _hit != null:
		_hit.kick(-3.4 * strength)
	if not _crest.is_empty():
		(_crest[0] as Spring).kick(-2.2)
	if not _cape.is_empty():
		(_cape[0] as Spring).kick(-1.4)


func on_block_hit(strength: float = 1.0) -> void:
	if _block_kick != null:
		_block_kick.kick(-4.2 * strength)
	if not _cape.is_empty():
		(_cape[0] as Spring).kick(1.1)


# ================================================================= update ==

## `s` keys: state, state_t, blocking, vel (Vector3), max_speed, yaw,
## windup, recover, berserk, alive.
func update(delta: float, s: Dictionary) -> void:
	if _model == null or _torso == null:
		return
	delta = clampf(delta, 0.0, 0.05)
	t += delta

	var state := str(s.get("state", "idle"))
	var state_t := float(s.get("state_t", 0.0))
	var blocking := bool(s.get("blocking", false))
	var berserk := bool(s.get("berserk", false))
	var max_speed: float = maxf(0.1, float(s.get("max_speed", 5.0)))
	var vel: Vector3 = s.get("vel", Vector3.ZERO)
	var yaw := float(s.get("yaw", 0.0))

	# ---- motion decomposition -------------------------------------------
	var flat := Vector3(vel.x, 0.0, vel.z)
	var spd := flat.length()
	speed_norm = clampf(spd / max_speed, 0.0, 1.0)
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	if spd > 0.08:
		forward_dot = flat.dot(fwd) / spd
		right_dot = flat.dot(right) / spd
	else:
		forward_dot = 1.0
		right_dot = 0.0

	_accel = lerpf(_accel, (spd - _prev_speed) / maxf(delta, 0.0001), clampf(delta * 8.0, 0.0, 1.0))
	_prev_speed = spd
	var d_yaw := wrapf(yaw - _last_yaw, -PI, PI)
	_ang_vel = lerpf(_ang_vel, d_yaw / maxf(delta, 0.0001), clampf(delta * 10.0, 0.0, 1.0))
	_last_yaw = yaw

	# ---- base pose springs ----------------------------------------------
	var attack := _attack_pose(state, state_t, float(s.get("windup", 0.6)), float(s.get("recover", 0.7)))
	var want_crouch := IDLE_CROUCH
	if blocking:
		want_crouch = IDLE_CROUCH + 0.035
	if state == "windup":
		want_crouch = IDLE_CROUCH + 0.015 + float(attack.get("crouch", 0.0))
	elif state == "strike":
		want_crouch = IDLE_CROUCH - 0.045 + float(attack.get("crouch", 0.0))
	elif state == "recover":
		want_crouch = IDLE_CROUCH + 0.01
	elif state == "dash":
		want_crouch = IDLE_CROUCH + 0.05
	elif state == "stagger":
		want_crouch = IDLE_CROUCH + 0.02
	want_crouch -= speed_norm * 0.02
	_crouch.target = want_crouch
	_crouch.step(delta)

	# locomotion lean: 10-14° forward at speed, roll into turns
	var lean_deg: float = speed_norm * RUN_LEAN_MAX * clampf(forward_dot, 0.0, 1.0)
	if forward_dot < -0.3:
		lean_deg = -6.0 * speed_norm           # backing away: sit back a little
	_lean.target = deg_to_rad(lean_deg)
	if state == "dash":
		_dash.target = 1.0
		_lean.target = deg_to_rad(26.0)
	else:
		_dash.target = 0.0
	_dash.step(delta)
	if state == "stagger":
		_lean.target = deg_to_rad(-16.0) + _hit.value * 0.4
	if state == "windup" or state == "strike" or state == "recover":
		_lean.target = lerpf(_lean.target, deg_to_rad(float(attack.get("lean_deg", 0.0))), 0.85)
	_lean.step(delta)

	# torso twist: pelvis leads, chest follows with a lag (counter-rotation)
	var twist_target := 0.0
	if state == "windup" or state == "strike" or state == "recover":
		twist_target = float(attack.get("twist", 0.0))
	_twist.target = twist_target
	_twist.step(delta)

	_lunge.target = float(attack.get("lunge", 0.0))
	_lunge.step(delta)
	_hit.step(delta)
	_block_kick.step(delta)

	# ---- breathing -------------------------------------------------------
	var br: float = sin(t * TAU * IDLE_BREATH_HZ) * (1.0 - speed_norm * 0.7)

	# ---- hips ------------------------------------------------------------
	var bob: float = 0.0
	if speed_norm > 0.05:
		bob = absf(sin(phase)) * 0.035 * speed_norm
	if _hips != null:
		_hips.position.y = Rig.HIP_Y - _crouch.value - bob + br * 0.004
		_hips.position.z = _lunge.value
		_hips.position.x = sin(phase) * 0.012 * speed_norm
	if _pelvis != null:
		_pelvis.rotation.y = deg_to_rad(STANCE_PELVIS_YAW) * (1.0 - speed_norm * 0.5) + _twist.value * 0.35
		_pelvis.rotation.z = -_ang_vel * 0.06

	# ---- legs ------------------------------------------------------------
	_locomotion(delta)

	# ---- torso / head ----------------------------------------------------
	if _torso != null:
		_torso.rotation.x = _lean.value + _hit.value * 0.11
		_torso.rotation.y = deg_to_rad(STANCE_CHEST_YAW) + _twist.value * 0.62 - _sway_counter(speed_norm)
		_torso.rotation.z = _ang_vel * 0.10 + sin(t * 1.3) * 0.006
	if _head != null:
		_head.rotation.x = -_lean.value * 0.55 + _hit.value * 0.30 + sin(t * 2.1) * 0.012
		_head.rotation.y = -_twist.value * 0.35

	# ---- arms ------------------------------------------------------------
	_arms(delta, state, attack, blocking, br)

	# ---- secondary motion ------------------------------------------------
	_secondary(delta, berserk)

	# ---- root ------------------------------------------------------------
	_model.rotation.y = yaw
	_model.rotation.z = -_ang_vel * 0.05
	if berserk:
		_model.rotation.z += sin(t * 34.0) * 0.012

	phase += delta * (5.4 + speed_norm * 5.6) * (0.55 + 0.45 * absf(forward_dot))



func _sway_counter(n: float) -> float:
	## Shoulders counter-rotate against the pelvis during the stride.
	return sin(phase) * 0.10 * n


# ------------------------------------------------------------- locomotion

func _locomotion(delta: float) -> void:
	var amp: float = speed_norm * (0.30 + 0.34 * absf(forward_dot) + 0.22 * absf(right_dot))
	var swing := sin(phase) * amp
	var side_swing := sin(phase) * amp * right_dot

	# idle stagger: left leg forward, right leg back and turned out
	var idle_l: float = -0.075
	var idle_r: float = 0.085
	var blend: float = clampf(speed_norm * 2.2, 0.0, 1.0)

	if _leg_l != null:
		_leg_l.rotation.x = lerpf(idle_l, -swing, blend)
		_leg_l.rotation.z = -side_swing * 0.55 - 0.02
		_leg_l.rotation.y = deg_to_rad(-4.0) * (1.0 - blend)
	if _leg_r != null:
		_leg_r.rotation.x = lerpf(idle_r, swing, blend)
		_leg_r.rotation.z = -side_swing * 0.45 + 0.02
		_leg_r.rotation.y = deg_to_rad(STANCE_TOE_OUT) * (1.0 - blend)

	# knees: flex while the foot lifts, plus the idle bend
	var knee_l: float = clampf(sin(phase + 1.15), 0.0, 1.0) * speed_norm * KNEE_FLEX_MAX
	var knee_r: float = clampf(sin(phase + PI + 1.15), 0.0, 1.0) * speed_norm * KNEE_FLEX_MAX
	var idle_knee := 0.13
	if _shin_l != null:
		_shin_l.rotation.x = lerpf(idle_knee, knee_l + 0.04, blend)
	if _shin_r != null:
		_shin_r.rotation.x = lerpf(idle_knee * 0.8, knee_r + 0.04, blend)


# ------------------------------------------------------------------- arms

func _arms(delta: float, state: String, attack: Dictionary, blocking: bool, br: float) -> void:
	# right arm = stance + breathing + attack pose
	var arm_r_deg: Vector3 = Rig.STANCE_RIGHT_ARM
	var fore_r_deg: Vector3 = Rig.STANCE_RIGHT_FORE
	if state == "idle" or state == "stagger" or state == "dash":
		arm_r_deg += Vector3(br * 0.9, 0.0, br * 0.6)
	elif attack.has("arm"):
		arm_r_deg = attack["arm"]
		fore_r_deg = attack["fore"]
	if state == "stagger":
		arm_r_deg += Vector3(sin(t * 21.0) * 14.0, 0.0, sin(t * 17.0) * 10.0)
	if _arm_r != null:
		_arm_r.rotation_degrees = arm_r_deg + Vector3(_twist.value * -12.0, 0.0, -_twist.value * 8.0)
	if _fore_r != null:
		_fore_r.rotation_degrees = fore_r_deg

	# left arm = shield guard, blends into the block pose
	_block = move_toward(_block, 1.0 if blocking else 0.0, delta * 8.5)
	var la: Vector3 = Rig.STANCE_LEFT_ARM.lerp(Rig.BLOCK_LEFT_ARM, _block)
	var lf: Vector3 = Rig.STANCE_LEFT_FORE.lerp(Rig.BLOCK_LEFT_FORE, _block)
	la += Vector3(br * 0.7 - _block_kick.value * 3.0, _block_kick.value * 2.0, 0.0)
	lf += Vector3(0.0, -_block_kick.value * 2.0, 0.0)
	if _arm_l != null:
		_arm_l.rotation_degrees = la + Vector3(0.0, 0.0, -_twist.value * 10.0)
	if _fore_l != null:
		_fore_l.rotation_degrees = lf

	# Shield board. Its parent stays the LeftForearm (so the rig is still a rig),
	# but the board is anchored in the CHEST frame: the scutum is a wall in front
	# of the body, not a wing on the elbow, so it can never drift out to the flank.
	if _shield != null and _shield.visible:
		# The board hangs in the CHEST frame: square to the enemy (+Z of the
		# model), centred on the sternum, canted 12° in towards the sword
		# shoulder in guard and dead square — 0° — on block, where it also rises
		# 5 cm and pushes out 9 cm. The mesh's own +Z is its convex face, so a
		# positive yaw turns the face towards the fighter's left; -12° aims it at
		# the opponent instead of down the flank.
		var target_yaw: float = 0.0 if blocking else -12.0
		_shield_yaw = lerpf(_shield_yaw, target_yaw, clampf(delta * 9.0, 0.0, 1.0))
		var yaw_now: float = _model.global_rotation.y
		var side: Vector3 = Vector3(cos(yaw_now), 0.0, -sin(yaw_now))   # the fighter's shield side
		var ahead: Vector3 = Vector3(sin(yaw_now), 0.0, cos(yaw_now))
		var crouch_drop: float = _crouch.value - IDLE_CROUCH
		var centre: Vector3 = _model.global_position \
			+ Vector3(0.0, 1.12 + 0.05 * _block - crouch_drop * 1.6, 0.0) \
			+ ahead * (0.25 + 0.09 * _block) \
			+ side * (0.02 - 0.02 * _block)
		# `yaw_now + _shield_yaw`: the old code rotated the board by the local
		# yaw alone, i.e. it faced world +Z instead of the fighter's forward —
		# with the stance's -132° facing that left the scutum 120° off, hanging
		# sideways behind the shoulder.
		var basis: Basis = Basis(Vector3.UP, yaw_now + deg_to_rad(_shield_yaw)) \
			* Basis(Vector3.RIGHT, deg_to_rad(-3.0))
		_shield.global_transform = Transform3D(basis, centre)


# --------------------------------------------------------- attack patterns

func _attack_pose(state: String, state_t: float, windup: float, recover: float) -> Dictionary:
	var pat: Dictionary = PATTERNS.get(pattern, PATTERNS["slash"])
	var wind: Dictionary = pat["wind"]
	var hit: Dictionary = pat["hit"]
	var out: Dictionary = {}
	var wa: Vector3 = wind["arm"]
	var wf: Vector3 = wind["fore"]
	var ha: Vector3 = hit["arm"]
	var hf: Vector3 = hit["fore"]

	if state == "windup":
		var k: float = clampf(state_t / maxf(windup, 0.01), 0.0, 1.0)
		# anticipation: fast into the wind-up, a slow settle at the peak
		var e: float = _ease_out_back(k, 1.35)
		out["arm"] = Rig.STANCE_RIGHT_ARM.lerp(wa, e)
		out["fore"] = Rig.STANCE_RIGHT_FORE.lerp(wf, e)
		out["twist"] = lerpf(0.0, float(wind["twist"]), _ease_in_out_cubic(k))
		out["lean_deg"] = rad_to_deg(float(wind["lean"])) * k
		out["lunge"] = float(wind["lunge"]) * k
		out["crouch"] = 0.015 * k
	elif state == "strike":
		var k2: float = clampf(state_t / STRIKE_TIME, 0.0, 1.0)
		var e2: float = _ease_in_out_cubic(k2)
		out["arm"] = wa.lerp(ha, e2)
		out["fore"] = wf.lerp(hf, e2)
		out["twist"] = lerpf(float(wind["twist"]), float(hit["twist"]), e2)
		out["lean_deg"] = lerpf(rad_to_deg(float(wind["lean"])), rad_to_deg(float(hit["lean"])), e2)
		out["lunge"] = lerpf(float(wind["lunge"]), float(hit["lunge"]), e2)
		out["crouch"] = -0.02 * e2
	elif state == "recover":
		var k3: float = clampf(state_t / maxf(recover, 0.01), 0.0, 1.0)
		# follow-through overshoots slightly, then settles back into the guard
		var e3: float = _ease_out_cubic(k3)
		out["arm"] = ha.lerp(Rig.STANCE_RIGHT_ARM, e3)
		out["fore"] = hf.lerp(Rig.STANCE_RIGHT_FORE, e3)
		out["twist"] = lerpf(float(hit["twist"]), 0.0, e3)
		out["lean_deg"] = rad_to_deg(float(hit["lean"])) * (1.0 - e3)
		out["lunge"] = float(hit["lunge"]) * (1.0 - e3)
		out["crouch"] = -0.01 * (1.0 - e3)
	return out


# ------------------------------------------------------- secondary motion

func _secondary(delta: float, berserk: bool) -> void:
	# Cape: four damped segments. Speed pulls it back, a dash lifts it almost
	# horizontal, stopping lets inertia roll it forward over the shoulders.
	var trail: float = speed_norm * 0.55 + _dash.value * 1.45 + maxf(0.0, _accel) * 0.05
	var i := 0
	while i < _cape_segs.size():
		var spr: Spring = _cape[i]
		spr.target = 0.06 + float(i) * 0.05 + trail * (1.0 - float(i) * 0.12) - _lean.value * 0.4
		if _cape_segs[i] == null:
			i += 1
			continue
		var seg: Node3D = _cape_segs[i]
		seg.rotation.x = spr.step(delta)
		seg.rotation.z = sin(t * 1.7 + float(i) * 0.9) * 0.03 + _ang_vel * 0.04
		i += 1

	# Crest: plumes lag behind the head and flick on hits / hard turns.
	i = 0
	while i < _crest_segs.size():
		var spr2: Spring = _crest[i]
		spr2.target = -_lean.value * 0.55 - _ang_vel * 0.05
		if berserk:
			spr2.target += sin(t * 30.0 + float(i)) * 0.05
		if _crest_segs[i] != null:
			var cseg: Node3D = _crest_segs[i]
			cseg.rotation.x = spr2.step(delta)
			cseg.rotation.z = sin(t * 2.6 + float(i) * 0.6) * 0.02
		i += 1


# ------------------------------------------------------------------ easing

static func _ease_out_back(x: float, s: float = 1.70158) -> float:
	var t2 := clampf(x, 0.0, 1.0) - 1.0
	return 1.0 + t2 * t2 * ((s + 1.0) * t2 + s)


static func _ease_in_out_cubic(x: float) -> float:
	var t2 := clampf(x, 0.0, 1.0)
	if t2 < 0.5:
		return 4.0 * t2 * t2 * t2
	var f := -2.0 * t2 + 2.0
	return 1.0 - f * f * f * 0.5


static func _ease_out_cubic(x: float) -> float:
	var f := 1.0 - clampf(x, 0.0, 1.0)
	return 1.0 - f * f * f
