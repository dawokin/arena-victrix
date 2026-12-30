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
##   • Attacks      — a full-body three-phase blow: anticipation (torso coils
##                    35–50°, weight sinks 8 cm, sword shoulder retreats),
##                    an explosive 0.075 s strike that carries past the target,
##                    and a follow-through pause before the guard returns.
##                    The chain is three distinct blows (right-to-left cut,
##                    reverse cut, overhead finisher) and every weapon class
##                    keeps its own character (slash / chop / thrust).
##   • Secondary    — cape and crest are damped spring chains reacting to linear
##                    and angular velocity, plus hit and block recoil impulses.

const Rig = preload("res://scripts/game/CharacterRigBuilder.gd")
const ArsenalData = preload("res://scripts/data/Arsenal.gd")
const WeaponMesh = preload("res://scripts/game/WeaponMeshBuilder.gd")

# ---- tuning --------------------------------------------------------------
const IDLE_BREATH_HZ := 1.8      # chest rise/fall (per-fighter, round 30)
## Round 30 — the idle is layered, and every layer gets its own clock.
## Breathing: 1.8–2.2 Hz depending on the build. Weight shift: 0.9–1.1 Hz.
## The arms and the weapon run 0.35 rad behind the chest, which is what makes
## steel feel heavy instead of glued to the body.
const IDLE_BREATH_MIN := 1.8
const IDLE_BREATH_MAX := 2.2
const IDLE_SWAY_MIN_HZ := 0.9
const IDLE_SWAY_MAX_HZ := 1.1
const ARM_LAG_RAD := 0.35
## The head turns inside this cone; past it the neck would break.
const LOOK_CLAMP := 0.785        # 45°
## Wounded breathing: below 30 % hp the fighter pulls at the air.
const WOUNDED_HP := 0.30
const WOUNDED_BREATH_HZ := 1.6
const WOUNDED_BREATH_AMP := 1.5
## Hips drop from full height: the rig owns the stance, the animator adds the
## extra centimetre that makes the guard look loaded instead of relaxed.
const IDLE_CROUCH := Rig.STANCE_HIP_DROP + 0.01
const STANCE_PELVIS_YAW := 22.0  # pelvis bladed ~22° to the right
const STANCE_CHEST_YAW := -10.0  # chest counter-rotates 10° (net ~12° open)
const STANCE_TOE_OUT := 25.0     # back foot turned out
const RUN_LEAN_MAX := 14.0       # degrees of forward lean at full speed
const KNEE_FLEX_MAX := 1.13      # 65°
const LUNGE_MAX := 0.13          # hips push into a strike (m)
const STRIKE_TIME := 0.16        # matches Fighter's strike window
## Inside that window the blow itself is explosive: the blade crosses the whole
## arc in 75 ms and then coasts on its own inertia for the rest.
const STRIKE_EXPLODE := 0.075
## Inertia pause at the extreme of the swing before the guard comes back.
const FOLLOW_HOLD := 0.05
## Torso coil in the anticipation, in radians: 40° / 46° (the brief asks 35–50°).
const COIL_SLASH := 0.70
const COIL_HEAVY := 0.80
## How far the blade carries past the contact pose, per weapon class.
const FOLLOW_SLASH := 0.18
const FOLLOW_HEAVY := 0.26
const FOLLOW_THRUST := 0.06

## Per-weapon-class attack poses. `wind` is the anticipation, `hit` the contact
## frame; both are absolute local rotations of the arm pivots (degrees), plus
## the torso twist (radians), lean and lunge the strike drives.
const PATTERNS := {
	"slash": {
		"wind": {"arm": Vector3(20.0, -52.0, 22.0), "fore": Vector3(-86.0, -14.0, 8.0),
			"twist": -COIL_SLASH, "lean": -0.05, "lunge": -0.03,
			"crouch": 0.08, "shift": -0.05, "shield": 0.35},
		"hit": {"arm": Vector3(2.0, 44.0, -18.0), "fore": Vector3(-24.0, 8.0, 0.0),
			"twist": 0.62, "lean": 0.13, "lunge": 0.10,
			"crouch": -0.03, "shift": 0.06, "shield": 1.0},
	},
	"chop": {
		"wind": {"arm": Vector3(-104.0, -14.0, 12.0), "fore": Vector3(-52.0, 0.0, 0.0),
			"twist": -COIL_HEAVY, "lean": -0.11, "lunge": -0.05,
			"crouch": 0.10, "shift": -0.06, "shield": 0.30},
		"hit": {"arm": Vector3(48.0, 6.0, 6.0), "fore": Vector3(-18.0, 0.0, 0.0),
			"twist": 0.40, "lean": 0.22, "lunge": 0.12,
			"crouch": -0.04, "shift": 0.07, "shield": 0.95},
	},
	"thrust": {
		"wind": {"arm": Vector3(56.0, -18.0, 16.0), "fore": Vector3(-96.0, -6.0, 0.0),
			"twist": -0.52, "lean": -0.04, "lunge": -0.06,
			"crouch": 0.07, "shift": -0.07, "shield": 0.45},
		"hit": {"arm": Vector3(-62.0, 10.0, 4.0), "fore": Vector3(-6.0, 0.0, 0.0),
			"twist": 0.46, "lean": 0.16, "lunge": 0.16,
			"crouch": -0.02, "shift": 0.10, "shield": 1.0},
	},
}

## Round 32 — the whirlwind special (Q). Three beats and one clock:
##   charge 0 → 0.16   the body coils: deep crouch, chest wound back, blade and
##                     board thrown wide;
##   whirl  0.16 → 0.33 a full 360° turn on the spot, blade flat at hip height;
##   stop   0.33 → 0.55 the knees take the landing, the ring of the turn fades.
## The damage lands at the MIDDLE of the whirl (`SPECIAL_HIT_AT`), where the
## blade is crossing the front — the controller reads these same constants, so
## the hit and the picture can never drift apart.
const SPECIAL_CHARGE := 0.16
const SPECIAL_WHIRL := 0.17
const SPECIAL_STOP := 0.22
const SPECIAL_TIME := 0.55
const SPECIAL_HIT_AT := 0.245
## Which special a weapon gets: a blade turns, a shaft lunges.
## A shaft cannot be swept in a circle without ending up in the sand: the pole
## arms get a lunge-and-cone instead of the turn.
const SPECIAL_LUNGE_WEAPONS := ["hasta", "trident", "spear", "pike"]
## Round 36 — рывок это «стрела»: оба крыла отброшены назад, локти сложены,
## плечи закрыты. Без этой позы бег на 26° вперёд читался как обычный спринт.
const DASH_ARM := Vector3(58.0, -24.0, -20.0)
const DASH_FORE := Vector3(-98.0, 0.0, 0.0)
const DASH_ARM_L := Vector3(46.0, 18.0, 16.0)
const DASH_FORE_L := Vector3(-104.0, -6.0, 0.0)

const SPECIAL_POSES := {
	"whirl": {
		"charge": {"arm": Vector3(-16.0, -44.0, -36.0), "fore": Vector3(-74.0, 0.0, -12.0),
			"twist": -1.90, "lean": -0.13, "lunge": -0.05,
			"crouch": 0.11, "shift": -0.05, "shield": 0.45,
			# Round 34: перед вращением доска прижимается к левому плечу и боку —
			# силуэт становится компактным, и щит не летит по инерции наружу
			"arm_l": Vector3(26.0, 0.0, -20.0), "fore_l": Vector3(-128.0, 0.0, -4.0),
			"board": Vector3(-0.02, 0.02, -0.06), "board_yaw": 2.0, "board_pitch": 6.0,
			"board_follow": 0.80},
		"sweep": {"arm": Vector3(6.0, 28.0, -44.0), "fore": Vector3(-28.0, 0.0, -8.0),
			"twist": 0.55, "lean": 0.10, "lunge": 0.06,
			"crouch": -0.01, "shift": 0.05, "shield": 0.85,
			"arm_l": Vector3(28.0, 0.0, -22.0), "fore_l": Vector3(-132.0, 0.0, -2.0),
			"board": Vector3(-0.05, 0.04, -0.08), "board_yaw": 0.0, "board_pitch": 10.0,
			"board_follow": 0.88},
		"stop": {"arm": Vector3(32.0, 10.0, 16.0), "fore": Vector3(-88.0, 0.0, -14.0),
			"twist": 0.0, "lean": 0.17, "lunge": 0.02,
			"crouch": 0.09, "shift": 0.0, "shield": 0.30,
			# ... а на выходе инерция отводит доску в сторону и раскрывает плечо
			"arm_l": Vector3(14.0, 4.0, 6.0), "fore_l": Vector3(-100.0, -8.0, 0.0),
			"board": Vector3(0.22, 0.0, -0.10), "board_yaw": 18.0, "board_pitch": -4.0,
			"board_follow": 0.50},
	},
	# Round 35 — новые спецудары. Тот же скелет «заряд → выпад → остановка»,
	# но своя пластика: крюк идёт дугой, натиск — линией, сеть бросает ЛЕВАЯ
	# рука, лабрис делает два оборота, булава падает в песок, апперкот идёт снизу.
	"hook": {
		"charge": {"arm": Vector3(40.0, -78.0, 26.0), "fore": Vector3(-88.0, -18.0, 12.0),
			"twist": -0.92, "lean": -0.08, "lunge": -0.06,
			"crouch": 0.13, "shift": -0.08, "shield": 0.60},
		"sweep": {"arm": Vector3(-12.0, 66.0, -28.0), "fore": Vector3(-24.0, 10.0, 0.0),
			"twist": 0.84, "lean": 0.26, "lunge": 0.24,
			"crouch": -0.04, "shift": 0.12, "shield": 1.0},
		"stop": {"arm": Vector3(6.0, 44.0, -18.0), "fore": Vector3(-46.0, 4.0, 0.0),
			"twist": 0.42, "lean": 0.12, "lunge": 0.06,
			"crouch": 0.06, "shift": 0.04, "shield": 0.55},
	},
	"charge": {
		"charge": {"arm": Vector3(62.0, -18.0, 12.0), "fore": Vector3(-112.0, -6.0, 0.0),
			"twist": -0.70, "lean": -0.18, "lunge": -0.12,
			"crouch": 0.15, "shift": -0.10, "shield": 0.55},
		"sweep": {"arm": Vector3(-66.0, 6.0, 2.0), "fore": Vector3(-4.0, 0.0, 0.0),
			"twist": 0.46, "lean": 0.30, "lunge": 0.30,
			"crouch": -0.05, "shift": 0.16, "shield": 0.90},
		"stop": {"arm": Vector3(-34.0, 2.0, 6.0), "fore": Vector3(-42.0, 0.0, 0.0),
			"twist": 0.16, "lean": 0.16, "lunge": 0.08,
			"crouch": 0.08, "shift": 0.06, "shield": 0.60},
	},
	# Round 37 — «Стена копий»: стойка фаланги. Заряд — древко отведено к бедру,
	# щит выставлен; выпад — остриё на всю длину руки, корпус вперёд; остановка —
	# копьё возвращается, ноги остаются вкопанными.
	"spearwall": {
		"charge": {"arm": Vector3(56.0, -14.0, 10.0), "fore": Vector3(-108.0, -6.0, 0.0),
			"twist": -0.52, "lean": -0.10, "lunge": -0.08,
			"crouch": 0.12, "shift": -0.06, "shield": 0.95,
			"arm_l": Vector3(28.0, -4.0, -18.0), "fore_l": Vector3(-118.0, 0.0, -2.0)},
		"sweep": {"arm": Vector3(-72.0, 6.0, 0.0), "fore": Vector3(-6.0, 0.0, 0.0),
			"twist": 0.42, "lean": 0.30, "lunge": 0.30,
			"crouch": -0.03, "shift": 0.18, "shield": 0.86,
			"arm_l": Vector3(22.0, -2.0, -14.0), "fore_l": Vector3(-104.0, 0.0, 0.0)},
		"stop": {"arm": Vector3(-34.0, 4.0, 2.0), "fore": Vector3(-38.0, 0.0, 0.0),
			"twist": 0.16, "lean": 0.16, "lunge": 0.10,
			"crouch": 0.06, "shift": 0.08, "shield": 0.88,
			"arm_l": Vector3(24.0, -2.0, -16.0), "fore_l": Vector3(-110.0, 0.0, 0.0)},
	},
	"net": {
		"charge": {"arm": Vector3(30.0, -20.0, 14.0), "fore": Vector3(-96.0, -6.0, 0.0),
			"twist": -0.36, "lean": -0.04, "lunge": -0.04,
			"crouch": 0.10, "shift": -0.05, "shield": 0.0,
			"arm_l": Vector3(64.0, -14.0, 22.0), "fore_l": Vector3(-104.0, -10.0, 6.0)},
		"sweep": {"arm": Vector3(44.0, -8.0, 8.0), "fore": Vector3(-88.0, 0.0, 0.0),
			"twist": -0.10, "lean": 0.06, "lunge": 0.04,
			"crouch": 0.04, "shift": 0.0, "shield": 0.0,
			"arm_l": Vector3(-54.0, 24.0, -18.0), "fore_l": Vector3(-14.0, 6.0, 0.0)},
		"stop": {"arm": Vector3(-58.0, 10.0, 4.0), "fore": Vector3(-10.0, 0.0, 0.0),
			"twist": 0.44, "lean": 0.20, "lunge": 0.18,
			"crouch": -0.02, "shift": 0.10, "shield": 0.0,
			"arm_l": Vector3(-26.0, 14.0, 6.0), "fore_l": Vector3(-18.0, 0.0, 0.0)},
	},
	"whirl2": {
		"charge": {"arm": Vector3(6.0, -88.0, 32.0), "fore": Vector3(-66.0, -20.0, 14.0),
			"twist": -1.95, "lean": -0.12, "lunge": -0.06,
			"crouch": 0.18, "shift": -0.06, "shield": 0.0,
			"arm_l": Vector3(-6.0, -74.0, 28.0), "fore_l": Vector3(-60.0, -16.0, 10.0)},
		# Round 36: на самом обороте пятки теряют песок — таз поднимается
		# (crouch уходит в минус), руки вытянуты, а на остановке вес падает.
		"sweep": {"arm": Vector3(2.0, 84.0, -32.0), "fore": Vector3(-20.0, 14.0, 0.0),
			"twist": 1.10, "lean": 0.18, "lunge": 0.10,
			"crouch": -0.07, "shift": 0.08, "shield": 0.0,
			"arm_l": Vector3(8.0, 68.0, -26.0), "fore_l": Vector3(-22.0, 12.0, 0.0)},
		"stop": {"arm": Vector3(18.0, 20.0, 10.0), "fore": Vector3(-78.0, 0.0, -8.0),
			"twist": 0.0, "lean": 0.20, "lunge": 0.02,
			"crouch": 0.12, "shift": 0.0, "shield": 0.0,
			"arm_l": Vector3(16.0, 12.0, 8.0), "fore_l": Vector3(-92.0, 0.0, 0.0)},
	},
	"slam": {
		"charge": {"arm": Vector3(-128.0, -8.0, 8.0), "fore": Vector3(-34.0, 0.0, 0.0),
			"twist": -0.30, "lean": -0.20, "lunge": -0.06,
			"crouch": 0.16, "shift": -0.06, "shield": 0.40},
		# Round 36: навершие втыкается в песок отвесно, а тело валится на одно
		# колено — глубокий провал таза и наклон вперёд, а не «присед».
		"sweep": {"arm": Vector3(64.0, 0.0, 2.0), "fore": Vector3(-8.0, 0.0, 0.0),
			"twist": 0.18, "lean": 0.52, "lunge": 0.18,
			"crouch": 0.34, "shift": 0.07, "shield": 0.95},
		"stop": {"arm": Vector3(44.0, 4.0, 6.0), "fore": Vector3(-34.0, 0.0, 0.0),
			"twist": 0.06, "lean": 0.30, "lunge": 0.05,
			"crouch": 0.26, "shift": 0.02, "shield": 0.55},
	},
	"uppercut": {
		# Round 36: сначала присед с кулаком у самого песка, потом взрыв вверх.
		"charge": {"arm": Vector3(52.0, -34.0, 22.0), "fore": Vector3(-126.0, -10.0, 0.0),
			"twist": -0.52, "lean": 0.04, "lunge": -0.05,
			"crouch": 0.22, "shift": -0.06, "shield": 0.0,
			"arm_l": Vector3(30.0, -18.0, 12.0), "fore_l": Vector3(-126.0, -8.0, 0.0)},
		"sweep": {"arm": Vector3(-62.0, 20.0, -14.0), "fore": Vector3(-12.0, 4.0, 0.0),
			"twist": 0.66, "lean": 0.02, "lunge": 0.14,
			"crouch": -0.11, "shift": 0.06, "shield": 0.0,
			"arm_l": Vector3(24.0, -26.0, 14.0), "fore_l": Vector3(-124.0, -8.0, 0.0)},
		"stop": {"arm": Vector3(-40.0, 10.0, -8.0), "fore": Vector3(-40.0, 0.0, 0.0),
			"twist": 0.30, "lean": -0.04, "lunge": 0.04,
			"crouch": 0.04, "shift": 0.02, "shield": 0.0,
			"arm_l": Vector3(22.0, -22.0, 12.0), "fore_l": Vector3(-120.0, -8.0, 0.0)},
	},
	# Round 36 — гладиус. Поза «за доской»: на замахе щит вынесен вперёд и
	# закрывает корпус целиком, клинок уходит за доску; на ударе рука
	# выстреливает из-за щита, а остановка — низкая стойка с косым росчерком.
	"legion": {
		"charge": {"arm": Vector3(36.0, -48.0, 16.0), "fore": Vector3(-98.0, -12.0, 6.0),
			"twist": -0.55, "lean": 0.13, "lunge": 0.05,
			"crouch": 0.12, "shift": -0.05, "shield": 1.0,
			"arm_l": Vector3(20.0, 8.0, -10.0), "fore_l": Vector3(-106.0, 0.0, 0.0),
			"board": Vector3(-0.02, 0.10, 0.12), "board_yaw": 4.0, "board_pitch": -6.0,
			"board_follow": 0.95},
		"sweep": {"arm": Vector3(-74.0, 8.0, 0.0), "fore": Vector3(-6.0, 0.0, 0.0),
			"twist": 0.30, "lean": 0.30, "lunge": 0.30,
			"crouch": -0.02, "shift": 0.10, "shield": 1.0,
			"arm_l": Vector3(16.0, 10.0, -8.0), "fore_l": Vector3(-98.0, 0.0, 0.0),
			"board": Vector3(-0.02, 0.06, 0.08), "board_yaw": 2.0, "board_pitch": -2.0,
			"board_follow": 0.80},
		"stop": {"arm": Vector3(-16.0, -54.0, -24.0), "fore": Vector3(-52.0, -10.0, 0.0),
			"twist": 0.64, "lean": 0.08, "lunge": 0.04,
			"crouch": 0.15, "shift": 0.04, "shield": 0.55,
			"arm_l": Vector3(14.0, 6.0, 4.0), "fore_l": Vector3(-100.0, -6.0, 0.0),
			"board": Vector3(0.10, 0.0, -0.02), "board_yaw": 10.0, "board_pitch": -2.0,
			"board_follow": 0.40},
	},
	"lunge": {
		"charge": {"arm": Vector3(58.0, -12.0, 10.0), "fore": Vector3(-110.0, 0.0, 0.0),
			"twist": -0.66, "lean": -0.15, "lunge": -0.10,
			"crouch": 0.13, "shift": -0.06, "shield": 0.35},
		"sweep": {"arm": Vector3(-66.0, 6.0, 2.0), "fore": Vector3(-4.0, 0.0, 0.0),
			"twist": 0.50, "lean": 0.26, "lunge": 0.27,
			"crouch": -0.06, "shift": 0.12, "shield": 1.0},
		"stop": {"arm": Vector3(-22.0, 4.0, 6.0), "fore": Vector3(-66.0, 0.0, 0.0),
			"twist": 0.10, "lean": 0.12, "lunge": 0.05,
			"crouch": 0.08, "shift": 0.0, "shield": 0.50},
	},
}

## Round 24: every ability has a body. Two keys per kind — the coil and the
## release — and the animator blends stance → coil → release → stance over the
## cast time, so an ability is something the gladiator DOES, not a floating ring.
const CAST_POSES := {
	"burst": {
		"wind": {"arm": Vector3(34, -72, 30), "fore": Vector3(-76, -10, 8),
			"twist": -0.55, "lean": -0.05, "crouch": 0.11, "shift": -0.04, "shield": 0.85},
		"hit": {"arm": Vector3(-6, 76, -26), "fore": Vector3(-16, 10, 0),
			"twist": 0.72, "lean": 0.16, "crouch": -0.02, "shift": 0.05, "shield": 1.0},
	},
	"slam": {
		"wind": {"arm": Vector3(-124, -6, 6), "fore": Vector3(-40, 0, 0),
			"twist": -0.34, "lean": -0.17, "crouch": 0.13, "shift": -0.05, "shield": 0.30},
		"hit": {"arm": Vector3(58, 0, 2), "fore": Vector3(-10, 0, 0),
			"twist": 0.22, "lean": 0.42, "crouch": 0.18, "shift": 0.06, "shield": 1.0},
	},
	"buff": {
		"wind": {"arm": Vector3(42, -14, 26), "fore": Vector3(-92, -4, 0),
			"twist": -0.20, "lean": 0.10, "crouch": 0.09, "shift": -0.03, "shield": 0.55},
		"hit": {"arm": Vector3(-44, -34, 46), "fore": Vector3(-30, 0, 0),
			"twist": 0.12, "lean": -0.16, "crouch": -0.05, "shift": 0.0, "shield": 0.25},
	},
	"leap": {
		"wind": {"arm": Vector3(64, -16, 12), "fore": Vector3(-104, 0, 0),
			"twist": -0.30, "lean": 0.22, "crouch": 0.16, "shift": -0.04, "shield": 0.70},
		"hit": {"arm": Vector3(-70, -8, 18), "fore": Vector3(-34, 0, 0),
			"twist": 0.30, "lean": -0.10, "crouch": -0.06, "shift": 0.05, "shield": 0.95},
	},
	"proj": {
		"wind": {"arm": Vector3(72, -22, 14), "fore": Vector3(-108, -8, 0),
			"twist": -0.46, "lean": -0.06, "crouch": 0.08, "shift": -0.05, "shield": 0.45},
		"hit": {"arm": Vector3(-68, 12, 4), "fore": Vector3(-6, 0, 0),
			"twist": 0.48, "lean": 0.24, "crouch": -0.03, "shift": 0.09, "shield": 1.0},
	},
	"guard": {
		"wind": {"arm": Vector3(26, -30, 16), "fore": Vector3(-96, -6, 0),
			"twist": -0.22, "lean": -0.04, "crouch": 0.10, "shift": -0.03, "shield": 0.60},
		"hit": {"arm": Vector3(12, -44, 22), "fore": Vector3(-112, -8, 0),
			"twist": 0.04, "lean": 0.12, "crouch": 0.15, "shift": 0.02, "shield": 0.10},
	},
	"heal": {
		"wind": {"arm": Vector3(46, -40, 18), "fore": Vector3(-104, -6, 0),
			"twist": -0.26, "lean": 0.08, "crouch": 0.09, "shift": -0.02, "shield": 0.40},
		"hit": {"arm": Vector3(30, -66, 24), "fore": Vector3(-126, -10, 0),
			"twist": 0.10, "lean": -0.10, "crouch": 0.05, "shift": 0.0, "shield": 0.30},
	},
	"cone": {
		"wind": {"arm": Vector3(48, -64, 24), "fore": Vector3(-88, -12, 6),
			"twist": -0.52, "lean": -0.03, "crouch": 0.10, "shift": -0.05, "shield": 0.65},
		"hit": {"arm": Vector3(4, 62, -22), "fore": Vector3(-20, 12, 0),
			"twist": 0.68, "lean": 0.18, "crouch": 0.02, "shift": 0.07, "shield": 1.0},
	},
	"bomb": {
		"wind": {"arm": Vector3(78, -14, 8), "fore": Vector3(-96, 0, 0),
			"twist": -0.40, "lean": -0.04, "crouch": 0.07, "shift": -0.05, "shield": 0.40},
		"hit": {"arm": Vector3(-52, 6, 2), "fore": Vector3(-12, 0, 0),
			"twist": 0.40, "lean": 0.30, "crouch": 0.02, "shift": 0.10, "shield": 1.0},
	},
	"summon": {
		"wind": {"arm": Vector3(52, -8, 20), "fore": Vector3(-100, 0, 0),
			"twist": -0.16, "lean": 0.06, "crouch": 0.10, "shift": -0.03, "shield": 0.35},
		"hit": {"arm": Vector3(-72, -18, 32), "fore": Vector3(-20, 0, 0),
			"twist": 0.06, "lean": -0.18, "crouch": -0.04, "shift": 0.0, "shield": 0.20},
	},
	"shove": {
		# Round 46: толчок `G` — это удар ЩИТОМ, а не взмах рукой. Доска уходит
		# вперёд (`shield_drive` 0 → 0.85) и возвращается в стойку тем же
		# движением, поэтому «зависшего» угла после толчка не остаётся.
		"wind": {"arm": Vector3(40, -26, 14), "fore": Vector3(-98, -6, 0),
			"twist": -0.24, "lean": -0.06, "crouch": 0.09, "shift": -0.05,
			"shield": 0.55, "drive": 0.0},
		"hit": {"arm": Vector3(-74, -8, 6), "fore": Vector3(-8, 0, 0),
			"twist": 0.14, "lean": 0.28, "crouch": 0.04, "shift": 0.11,
			"shield": 0.85, "drive": 0.85},
	},
	"bash": {
		"wind": {"arm": Vector3(34, -34, 20), "fore": Vector3(-104, -8, 0),
			"twist": -0.30, "lean": -0.08, "crouch": 0.11, "shift": -0.05, "shield": 0.35},
		"hit": {"arm": Vector3(20, -20, 12), "fore": Vector3(-110, -6, 0),
			"twist": 0.18, "lean": 0.40, "crouch": 0.06, "shift": 0.10, "shield": 0.05},
	},
	"execute": {
		"wind": {"arm": Vector3(-96, -10, 8), "fore": Vector3(-52, 0, 0),
			"twist": -0.38, "lean": -0.14, "crouch": 0.12, "shift": -0.05, "shield": 0.40},
		"hit": {"arm": Vector3(64, 2, 2), "fore": Vector3(-14, 0, 0),
			"twist": 0.26, "lean": 0.38, "crouch": 0.16, "shift": 0.08, "shield": 1.0},
	},
	"berserk": {
		"wind": {"arm": Vector3(52, -18, 26), "fore": Vector3(-98, -6, 0),
			"twist": -0.28, "lean": 0.14, "crouch": 0.12, "shift": -0.04, "shield": 0.70},
		# Round 36: голова и грудь откинуты назад, оружие и щит разлетаются в
		# стороны — активация должна читаться как крик, а не как вдох
		"hit": {"arm": Vector3(-34, -58, 62), "fore": Vector3(-20, 0, 0),
			"twist": 0.10, "lean": -0.30, "crouch": -0.08, "shift": 0.0, "shield": 0.10},
	},
}

## Round 35 — ХАРАКТЕР ОРУЖИЯ.
##
## Класс движения (`PATTERNS`) отвечает на вопрос «рубящий / тяжёлый / колющий /
## кулачный», но внутри класса фальката и лабрис бьют совершенно по-разному:
## у одной кисть уходит в крюк над плечом, у другого топор проносится по
## горизонтали. Здесь у каждого оружия свои `wind` и `hit`; второй удар серии
## берётся зеркалом (`_mirror_pose`), третий — финisher класса.
##
## Ключи левой руки: `arm_l`/`fore_l` — вторая рука на древке (двуручный хват)
## или второй кулак (цестус); `board`/`board_yaw`/`board_pitch` — щит.
const WEAPON_POSES := {
	"falcata": {
		# крюковой клинок: кисть уходит высоко за плечо, удар — диагональ вниз
		"wind": {"arm": Vector3(46.0, -58.0, 18.0), "fore": Vector3(-96.0, -16.0, 10.0),
			"twist": -0.78, "lean": -0.06, "lunge": -0.04,
			"crouch": 0.09, "shift": -0.06, "shield": 0.55},
		"hit": {"arm": Vector3(-16.0, 50.0, -26.0), "fore": Vector3(-18.0, 6.0, 0.0),
			"twist": 0.72, "lean": 0.17, "lunge": 0.12,
			"crouch": -0.03, "shift": 0.07, "shield": 1.0},
	},
	"hasta": {
		# фаланга: щит впереди, копьё вылетает из-за него по прямой
		"wind": {"arm": Vector3(58.0, -20.0, 14.0), "fore": Vector3(-104.0, -8.0, 0.0),
			"twist": -0.55, "lean": -0.05, "lunge": -0.07,
			"crouch": 0.08, "shift": -0.08, "shield": 0.70},
		"hit": {"arm": Vector3(-64.0, 8.0, 2.0), "fore": Vector3(-4.0, 0.0, 0.0),
			"twist": 0.42, "lean": 0.20, "lunge": 0.20,
			"crouch": -0.02, "shift": 0.12, "shield": 0.95},
	},
	"trident": {
		# двуручное древко: обе руки уходят вперёд одним рывком
		"wind": {"arm": Vector3(52.0, -26.0, 18.0), "fore": Vector3(-98.0, -10.0, 4.0),
			"twist": -0.62, "lean": -0.06, "lunge": -0.08,
			"crouch": 0.09, "shift": -0.08, "shield": 0.0,
			"arm_l": Vector3(34.0, -30.0, 18.0), "fore_l": Vector3(-86.0, -8.0, 0.0)},
		"hit": {"arm": Vector3(-58.0, 12.0, 4.0), "fore": Vector3(-8.0, 0.0, 0.0),
			"twist": 0.50, "lean": 0.22, "lunge": 0.22,
			"crouch": -0.03, "shift": 0.12, "shield": 0.0,
			"arm_l": Vector3(-26.0, 14.0, 6.0), "fore_l": Vector3(-18.0, 0.0, 0.0)},
	},
	"labrys": {
		# топор прорыва: полное скручивание и горизонтальный размах
		"wind": {"arm": Vector3(10.0, -84.0, 30.0), "fore": Vector3(-70.0, -18.0, 12.0),
			"twist": -0.95, "lean": -0.10, "lunge": -0.06,
			"crouch": 0.12, "shift": -0.08, "shield": 0.0,
			"arm_l": Vector3(-8.0, -70.0, 26.0), "fore_l": Vector3(-64.0, -14.0, 8.0)},
		"hit": {"arm": Vector3(4.0, 78.0, -30.0), "fore": Vector3(-22.0, 12.0, 0.0),
			"twist": 0.86, "lean": 0.24, "lunge": 0.14,
			"crouch": -0.05, "shift": 0.10, "shield": 0.0,
			"arm_l": Vector3(10.0, 62.0, -24.0), "fore_l": Vector3(-24.0, 10.0, 0.0)},
	},
	"mace": {
		# булава: замах сверху-слева, удар падает по диагонали под весом навершия
		"wind": {"arm": Vector3(-96.0, -30.0, 16.0), "fore": Vector3(-56.0, -6.0, 0.0),
			"twist": -0.70, "lean": -0.14, "lunge": -0.05,
			"crouch": 0.11, "shift": -0.06, "shield": 0.45},
		"hit": {"arm": Vector3(52.0, 10.0, 4.0), "fore": Vector3(-14.0, 0.0, 0.0),
			"twist": 0.34, "lean": 0.30, "lunge": 0.13,
			"crouch": -0.04, "shift": 0.09, "shield": 1.0},
	},
	"cestus": {
		# бокс: правый кросс, левый кулак держит подбородок
		"wind": {"arm": Vector3(34.0, -34.0, 16.0), "fore": Vector3(-118.0, -6.0, 0.0),
			"twist": -0.44, "lean": -0.03, "lunge": -0.04,
			"crouch": 0.07, "shift": -0.05, "shield": 0.0,
			"arm_l": Vector3(26.0, -20.0, 10.0), "fore_l": Vector3(-124.0, -8.0, 0.0)},
		"hit": {"arm": Vector3(-6.0, 30.0, -14.0), "fore": Vector3(-12.0, 0.0, 0.0),
			"twist": 0.52, "lean": 0.14, "lunge": 0.10,
			"crouch": -0.02, "shift": 0.08, "shield": 0.0,
			"arm_l": Vector3(22.0, -24.0, 12.0), "fore_l": Vector3(-128.0, -8.0, 0.0)},
	},
}


## The finisher (third LMB) is its own blow, not a bigger first one: an
## overhead smash for slashing and heavy steel, a full-body lunge for a spear.
const FINISHERS := {
	"slash": {
		"wind": {"arm": Vector3(-118.0, -10.0, 6.0), "fore": Vector3(-44.0, 0.0, 0.0),
			"twist": -0.60, "lean": -0.15, "lunge": -0.06,
			"crouch": 0.12, "shift": -0.05, "shield": 0.25},
		"hit": {"arm": Vector3(44.0, 2.0, 2.0), "fore": Vector3(-12.0, 0.0, 0.0),
			"twist": 0.30, "lean": 0.34, "lunge": 0.20,
			"crouch": -0.05, "shift": 0.09, "shield": 1.0},
	},
	"chop": {
		"wind": {"arm": Vector3(-128.0, -8.0, 4.0), "fore": Vector3(-38.0, 0.0, 0.0),
			"twist": -0.66, "lean": -0.18, "lunge": -0.07,
			"crouch": 0.14, "shift": -0.06, "shield": 0.20},
		"hit": {"arm": Vector3(56.0, 4.0, 4.0), "fore": Vector3(-10.0, 0.0, 0.0),
			"twist": 0.34, "lean": 0.38, "lunge": 0.22,
			"crouch": -0.06, "shift": 0.10, "shield": 1.0},
	},
	"thrust": {
		"wind": {"arm": Vector3(64.0, -14.0, 12.0), "fore": Vector3(-104.0, -4.0, 0.0),
			"twist": -0.58, "lean": -0.06, "lunge": -0.09,
			"crouch": 0.09, "shift": -0.09, "shield": 0.30},
		"hit": {"arm": Vector3(-70.0, 8.0, 2.0), "fore": Vector3(-2.0, 0.0, 0.0),
			"twist": 0.50, "lean": 0.24, "lunge": 0.24,
			"crouch": -0.05, "shift": 0.13, "shield": 1.0},
	},
}

## The shield arm swings back as a counterweight while the sword arm crosses
## the body: the two arms are one mechanism, not two independent puppets.
## Round 23: in guard the board no longer sits dead centre on the sternum, and
## on block it squares up and slides back to the centre line.
## Round 31: it hangs 9 cm to the SHIELD side, where the left arm carries it. It
## used to sit 9 cm the other way, on top of the sword hand, which is how the
## gladius came out through its owner's own scutum. A scutum is worn on the left
## and covers the left half of the body; the sword arm works in the open on the
## other side — that is the gap Vegetius complains about, and the stance has to
## show it instead of hiding the hand behind the board.
## Round 46: посадка доски переехала в `WeaponMeshBuilder.SHIELD_FRAMES` —
## вынос, добавка на блоке, сдвиг вбок, доворот, наклон и высота теперь свои
## у скутума, пармулы и деревянного щита, а не одни на всех.

const SHIELD_COUNTER_ARM := Vector3(28.0, 16.0, -34.0)
const SHIELD_COUNTER_FORE := Vector3(-104.0, -10.0, 0.0)

## Round 34 — противовес. Правая рука ведёт клинок, левая ведёт доску по той же
## фазовой кривой и тому же easing'у, поэтому руки читаются как одно тело.
## `BOARD_*` — сдвиг доски в системе бойца (x: влево, y: вверх, z: вперёд) и её
## довороты/наклон в градусах; `follow` — доля, на которую доска тянется за
## кистью, чтобы она никогда не отрывалась от предплечья.
## Инерция доски: доля хода за кадр (1/сек), применяется к сдвигу и доворотам.
const BOARD_LAG_RATE := 24.0
## Скорость, с которой щитовая рука догоняет цель позы. Удар — почти сразу,
## стойка и блок — мягко, чтобы кисть не «ломалась» на смене состояния.
const ARM_L_BLEND_RATE := 14.0
const ARM_L_SNAP_RATE := 26.0
## Предел поворота доски за кадр, градусы: скачок лица щита виден как рывок.
const BOARD_YAW_STEP := 18.0

## Round 27 — the shield charge has a body. The scutum is the weapon here, so it
## gets three beats of its own: load into the shoulder, punch out along the
## fighter's forward axis, come back to the guard. The sword does not sit out the
## charge either: it tucks behind the board on the wind-up and cuts out past its
## edge on the punch, then returns home a beat after the shield.
##
## `shield_drive` is the board's travel: 0 at the guard, 1 at the full reach of
## the charge, negative while it is pulled into the shoulder. It is fed through a
## spring, so the board never snaps — it eases home even if the attack is cut.
const BASH_TIME_ANIM := 0.28       # must match GladiatorController.BASH_TIME
const BASH_LOAD := 0.34            # share of the charge spent loading the shoulder
const BASH_PUNCH := 0.64           # ... and of the punch itself
# Round 51: рука теперь едет через сглаживание, а не прыгает в позу, поэтому
# пик выпада недобирал 1–2 см. Ход доски чуть больше, чтобы удар всё равно
# читался как удар: 0.30 → 0.34 м над стражей.
const BASH_REACH := 0.34           # metres the board adds over the guard
const BASH_PULL := -0.30           # ... and how far it is pulled in first
const BASH_ASIDE_PUSH := -0.04     # ... and stays off the sternum, so the cuirass reads
## The board is bolted to the chest: when the body lunges, leans or dashes it has
## to travel with it, or the scutum appears to swim away from the arm holding it.
const BOARD_LUNGE_FOLLOW := 0.80
const BOARD_LEAN_FOLLOW := 0.15
const BOARD_LEAN_PITCH := 0.55

## The charge arm: shoulder first, elbow locked behind the board, so the punch is
## the whole torso and not a wave of the hand. The rig hangs the upper arm at
## x = 0 and swings it forward with +x, so the push reads as ~70°, not as a
## shoulder shrug.
const BASH_PUSH_ARM := Vector3(86.0, -8.0, -12.0)
const BASH_PUSH_FORE := Vector3(-18.0, -6.0, 0.0)
## The sword: tucked behind the board on the load, then a short forward cut that
## comes out past the board's right edge.
const BASH_WIND_ARM := Vector3(46.0, -26.0, 20.0)
const BASH_WIND_FORE := Vector3(-112.0, -10.0, 0.0)
const BASH_HIT_ARM := Vector3(66.0, 28.0, -10.0)
const BASH_HIT_FORE := Vector3(-42.0, 6.0, 0.0)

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
var _foot_l: Node3D
var _foot_r: Node3D
var _shin_r: Node3D
var _toes_l: Node3D
var _toes_r: Node3D
var _shield: Node3D
var _hand_l: Node3D
var _hand_r: Node3D
var _weapon: Node3D
var _weapon_basis: Basis = Basis()
var _grip_guard: Quaternion = Quaternion()
var _grip_block: Quaternion = Quaternion()
var _cape_segs: Array = []
var _crest_segs: Array = []

# ---- state -------------------------------------------------------------
var weapon_kind: String = "sword"
var pattern: String = "slash"
var is_player: bool = false
## Round 35 — профиль оружия (Arsenal), его id и роль левой руки.
var profile: Dictionary = {}
var weapon_id: String = ""
var left_mode: String = "shield"
var two_hand: bool = false
## Жёсткий доворот оружия в кулаке (из профиля): применяется поверх сокета и
## поверх двуручной ориентации, поэтому хват одинаков в стойке, блоке и ударе.
var grip_cant: Basis = Basis()
var _two_hand_q: Quaternion = Quaternion()
var _two_hand_ready: bool = false
## Длительность фазы STRIKE в этом кадре — «взрыв» клинка масштабируется по ней.
var strike_dur: float = STRIKE_TIME
var is_ally: bool = false
var is_humanoid_big: bool = false

var t: float = 0.0
var phase: float = 0.0
var _prev_state: String = ""
## Round 30 — the living stance. `body_kind` is worked out from the weapon, so
## a labrys carries itself low and slow while a retiarius is springy.
var body_kind: String = "medium"
var _breath_hz: float = IDLE_BREATH_HZ
var _sway_hz: float = 1.0
var _sway_amp: float = 1.0
var _stance_drop: float = 0.0
var _stance_lean: float = 0.0
var _stance_droop: float = 0.0
## Every fighter gets his own phase offsets: a crowd that breathes in unison
## reads as a chorus line, not as men waiting to kill each other.
var _stance_phase: float = 0.0
var _sway_phase: float = 0.0
var _breath_val: float = 0.0
var _sway_val: float = 0.0
## Gaze: smoothed head yaw plus the idle micro-turns (looking around).
var _look_yaw: float = 0.0
var _micro_t: float = 0.0
var _micro_yaw: float = 0.0
var _micro_target: float = 0.0
## 0..1, how far the body has sagged into a wound.
var _hurt_sag: float = 0.0
## Round 29: the pose the blade is in at the moment a new wind-up begins, and
## the pose the previous frame asked for. A chained blow starts from the first,
## which is how the reverse swing grows out of the previous arc end.
var _from_pose: Dictionary = {}
var _last_pose: Dictionary = {}
var _prev_cast: String = ""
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
var _shield_drive: Spring     # shield charge travel: 0 guard, 1 full punch
var _shield_hit: Spring       # round 32: the board ringing back from a blow (m)
var _spin: float = 0.0        # round 32: the whirl's extra yaw (rad), 0 when idle
## Round 34: сглаженный сдвиг доски-противовеса (м, в системе «вбок/вверх/вперёд»)
## и её довороты. Сглаживание даёт инерцию: щит приходит на 1–2 кадра позже руки,
## поэтому читается как масса, а не как приклеенная к груди пластина.
var _board_off: Vector3 = Vector3.ZERO
var _board_yaw: float = 0.0
var _board_pitch: float = 0.0
## Round 51 — сглаженная поза щитовой руки. Между IDLE, BLOCK, STRIKE и Q поза
## приходила ступенькой: цель считалась по состоянию кадра, поэтому угол кисти
## скакал за один кадр. Теперь рука едет к цели экспонентой.
var _arm_l_smooth: Vector3 = Vector3.ZERO
var _fore_l_smooth: Vector3 = Vector3.ZERO
var _arm_l_primed: bool = false
var _block: float = 0.0
var _shield_yaw: float = 35.0
var _cape: Array = []
var _crest: Array = []
var _last_yaw: float = 0.0
var _ang_vel: float = 0.0
var _prev_speed: float = 0.0
var _accel: float = 0.0


func _init(rig: Dictionary, p_weapon_kind: String, p_is_player: bool, p_is_ally: bool = false,
		p_profile: Dictionary = {}) -> void:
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
	_foot_l = rig.get("foot_l", null)
	_foot_r = rig.get("foot_r", null)
	_toes_l = rig.get("toes_l", null)
	_toes_r = rig.get("toes_r", null)
	_shin_r = rig.get("shin_r", null)
	_shield = rig.get("shield_node", null)
	_hand_l = rig.get("hand_l", null)
	_hand_r = rig.get("hand_r", null)
	_weapon = rig.get("weapon_node", null)
	_weapon_basis = rig.get("weapon_basis", Basis())
	_grip_guard = rig.get("grip_guard", Quaternion())
	_grip_block = rig.get("grip_block", Quaternion())
	_cape_segs = rig.get("cape_segs", [])
	_crest_segs = rig.get("crest_segs", [])

	weapon_kind = p_weapon_kind
	is_player = p_is_player
	is_ally = p_is_ally
	# Round 35: профиль оружия из Arsenal несёт характер (pattern), темп и то,
	# чем занята левая рука. Без профиля (враги) работает старая таблица по виду.
	profile = p_profile.duplicate(true) if not p_profile.is_empty() else {}
	weapon_id = str(profile.get("id", ""))
	left_mode = str(profile.get("left", rig.get("left_mode", Rig.left_mode_for(weapon_kind))))
	two_hand = bool(profile.get("two_hand", rig.get("two_hand", left_mode == "grip")))
	pattern = str(profile.get("pattern", _pattern_for(weapon_kind)))
	grip_cant = rig.get("grip_cant", Basis())
	_setup_stance()

	_swing = Spring.new(0.0, 190.0, 20.0)
	_twist = Spring.new(0.0, 160.0, 18.0)
	_lean = Spring.new(0.0, 150.0, 17.0)
	_crouch = Spring.new(IDLE_CROUCH, 210.0, 22.0)
	_lunge = Spring.new(0.0, 240.0, 24.0)
	_hit = Spring.new(0.0, 150.0, 11.0)
	_block_kick = Spring.new(0.0, 220.0, 12.0)
	_dash = Spring.new(0.0, 130.0, 15.0)
	# snappy but not violent: the board leaves and comes home with a little weight
	_shield_drive = Spring.new(0.0, 210.0, 21.0)
	# round 32: stiff and quick — the board rings back 8 cm and is home in ~0.15 s
	_shield_hit = Spring.new(0.0, 320.0, 15.0)

	var i := 0
	while i < _cape_segs.size():
		_cape.append(Spring.new(0.06 + float(i) * 0.03, 90.0 - float(i) * 10.0, 10.0 - float(i) * 0.6))
		i += 1
	i = 0
	while i < _crest_segs.size():
		_crest.append(Spring.new(0.0, 170.0 - float(i) * 12.0, 13.0))
		i += 1


## Round 30 — the body the weapon asks for. Heavy steel is carried low, slowly
## and with the chest over the front foot; a light man stands tall and springs
## on the balls of his feet. Everything the idle does is scaled from here.
func _setup_stance() -> void:
	var heavy_names := ["greatsword", "war_hammer", "great_falx", "labrys", "mace", "hammer", "axe"]
	var light_names := ["dagger", "twin_blades", "hasta", "trident", "spear", "pike", "bow"]
	if weapon_kind in heavy_names or pattern == "chop":
		body_kind = "heavy"
	elif weapon_kind in light_names:
		body_kind = "light"
	else:
		body_kind = "medium"
	_stance_phase = randf() * TAU
	_sway_phase = fposmod(_stance_phase * 1.7 + randf() * 0.9, TAU)
	_micro_t = randf_range(0.8, 2.4)
	if body_kind == "heavy":
		_breath_hz = lerpf(1.80, 1.92, randf())
		_sway_hz = lerpf(0.90, 0.97, randf())
		_sway_amp = 0.80
		_stance_drop = 0.035
		_stance_lean = 5.0
		_stance_droop = 5.0
	elif body_kind == "light":
		_breath_hz = lerpf(2.05, IDLE_BREATH_MAX, randf())
		_sway_hz = lerpf(1.02, IDLE_SWAY_MAX_HZ, randf())
		_sway_amp = 1.28
		_stance_drop = -0.012
		_stance_lean = -1.0
		_stance_droop = -3.0
	else:
		_breath_hz = lerpf(1.85, 2.0, randf())
		_sway_hz = lerpf(0.96, 1.04, randf())
		_sway_amp = 1.0
		_stance_drop = 0.0
		_stance_lean = 2.0
		_stance_droop = 1.0


## Pure id → attack class mapping, shared with the controller so a spear's
## timing and a spear's pose never disagree.
static func _pattern_for(kind: String) -> String:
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
	var combo := int(s.get("combo", 1))
	var side := int(s.get("combo_side", 0))
	var ret := float(s.get("return_t", 0.0))
	# Round 35: «взрыв» клинка масштабируется по реальной длине фазы STRIKE.
	# Кулак (0.05 с) и лабрис (0.09 с) получают каждый свой темп, а не общий
	# 75-миллисекундный шаблон, из-за которого быстрые удары обрывались.
	strike_dur = clampf(float(s.get("strike", STRIKE_TIME)), 0.03, 0.45)
	# Round 29: a blow is never allowed to teleport into its coil. When a new
	# wind-up starts — out of the held arc of the previous hit or out of a
	# return tween that was cut short — it starts from the pose the blade is
	# actually in right now.
	if state == "windup" and _prev_state != "windup":
		_from_pose = _last_pose.duplicate()
	var attack := _attack_pose(state, state_t, float(s.get("windup", 0.6)),
		float(s.get("recover", 0.7)), combo, side, ret)
	_last_pose = attack.duplicate()
	# the whole chain is "swinging": the held arc and the walk home read as one
	# movement, so the body keeps the attack's weight through all of it
	var swinging: bool = state == "windup" or state == "strike" or state == "recover" \
		or state == "recovery_hold" or state == "combo_window" or state == "return_idle"
	# Round 24: abilities, the shield charge and the execution each get a real
	# body: the same three-phase logic as a blow, driven by their own clock.
	var special: bool = state == "special"
	var special_kind: String = str(s.get("special_kind", "whirl"))
	if special:
		attack = _special_pose(special_kind, state_t)
	var casting: bool = state == "cast" or state == "bash" or state == "execute"
	if casting:
		var dur := 0.32
		var kind := state
		if state == "bash":
			# the charge is not an ability with a shield in hand: the board is
			# the weapon, so it has its own choreography and the sword cuts out
			# from behind it (round 27)
			attack = _bash_pose(clampf(state_t / BASH_TIME_ANIM, 0.0, 1.0))
		else:
			if state == "cast":
				dur = maxf(0.18, float(s.get("cast_time", 0.32)))
				kind = str(s.get("cast", "shove"))
			attack = _cast_pose(kind, clampf(state_t / dur, 0.0, 1.0))
	# ---- living idle: breath, weight shift, wounds (round 30) -------------
	# Three clocks, three amplitudes, one body: the chest breathes on its own
	# frequency, the weight walks slowly from foot to foot, and the arms and
	# the weapon run a fixed 0.35 rad behind the chest. Every fighter starts
	# both sines at his own phase, so a crowd of them never breathes in step.
	var idle_k: float = clampf(1.0 - speed_norm * 1.35, 0.0, 1.0)
	var hp_frac: float = clampf(float(s.get("hp_frac", 1.0)), 0.0, 1.0)
	var breath_hz: float = _breath_hz
	var breath_amp: float = 1.0
	var wounded: float = clampf((WOUNDED_HP - hp_frac) / WOUNDED_HP, 0.0, 1.0)
	if wounded > 0.0:
		# short, deep, a little too fast — and the shoulders come down over the
		# wound instead of holding the guard up
		breath_hz = lerpf(breath_hz, WOUNDED_BREATH_HZ, wounded)
		breath_amp = lerpf(1.0, WOUNDED_BREATH_AMP, wounded)
	_hurt_sag = lerpf(_hurt_sag, wounded, clampf(delta * 2.2, 0.0, 1.0))
	var br: float = sin(t * TAU * breath_hz + _stance_phase) * breath_amp * idle_k
	var br_lag: float = sin(t * TAU * breath_hz + _stance_phase - ARM_LAG_RAD) \
		* breath_amp * idle_k
	var sway: float = sin(t * TAU * _sway_hz + _sway_phase) * _sway_amp * idle_k
	_breath_val = br
	_sway_val = sway

	var want_crouch := IDLE_CROUCH
	if blocking:
		want_crouch = IDLE_CROUCH + 0.035
	if swinging:
		# the pose table owns the weight: 8 cm down into the coil, up on contact
		want_crouch = IDLE_CROUCH + float(attack.get("crouch", 0.0))
	elif casting or special:
		want_crouch = IDLE_CROUCH + float(attack.get("crouch", 0.0))
	elif state == "dash":
		want_crouch = IDLE_CROUCH + 0.05
	elif state == "stagger":
		want_crouch = IDLE_CROUCH + 0.02
	# the stance carries its own load: a murmillo sits lower, a retiarius rises
	# a centimetre onto the balls of his feet
	want_crouch += _stance_drop * idle_k + _hurt_sag * 0.02
	want_crouch -= speed_norm * 0.02
	_crouch.target = want_crouch
	_crouch.step(delta)

	# locomotion lean: 10-14° forward at speed, roll into turns
	var lean_deg: float = speed_norm * RUN_LEAN_MAX * clampf(forward_dot, 0.0, 1.0)
	if forward_dot < -0.3:
		lean_deg = -6.0 * speed_norm           # backing away: sit back a little
	# the build's own posture: a heavyset man carries his chest over the front
	# foot even when he is doing nothing at all
	lean_deg += _stance_lean * idle_k
	_lean.target = deg_to_rad(lean_deg)
	if state == "dash":
		_dash.target = 1.0
		# Round 36: рывок — это низкий наклон, а не бег: тело на 32° вперёд,
		# голова ниже плеч, силуэт вытянут по траектории.
		_lean.target = deg_to_rad(32.0)
	else:
		_dash.target = 0.0
	_dash.step(delta)
	if state == "stagger":
		_lean.target = deg_to_rad(-16.0) + _hit.value * 0.4
	# braking: the body sits back when the legs are stopping a run
	if _accel < -2.0 and state == "idle":
		_lean.target += deg_to_rad(clampf(-_accel * 1.6, 0.0, 9.0))
	if swinging:
		_lean.target = lerpf(_lean.target, deg_to_rad(float(attack.get("lean_deg", 0.0))), 0.85)
	elif casting:
		# the charge throws the chest into the board: the lean is what sells the
		# weight behind the punch, so an ability's pose owns it too
		_lean.target = lerpf(_lean.target, deg_to_rad(float(attack.get("lean_deg", 0.0))), 0.70)
	elif special:
		# round 32: the whirl owns the whole torso — a 360° turn has to be led by
		# the chest, not decorated by it
		_lean.target = lerpf(_lean.target, deg_to_rad(float(attack.get("lean_deg", 0.0))), 0.85)
	_lean.step(delta)

	# torso twist: pelvis leads, chest follows with a lag (counter-rotation)
	var twist_target := 0.0
	if swinging or special:
		twist_target = float(attack.get("twist", 0.0))
	_twist.target = twist_target
	_twist.step(delta)

	_lunge.target = float(attack.get("lunge", 0.0))
	_lunge.step(delta)
	_hit.step(delta)
	_block_kick.step(delta)
	# the board's own clock: it follows the pose, and when the pose is gone (the
	# charge ended mid-punch) the target is 0 and the scutum eases home
	_shield_drive.target = float(attack.get("shield_drive", 0.0))
	_shield_drive.step(delta)
	_shield_hit.step(delta)
	# landing: the leap's cast ends in a compression, the dash in a short skid
	if _prev_state != state:
		if _prev_state == "cast" and _prev_cast == "leap" and state == "idle":
			_crouch.kick(0.42)
			_lean.kick(deg_to_rad(7.0))
		elif _prev_state == "dash" and state == "idle":
			_crouch.kick(0.22)
	_prev_state = state
	_prev_cast = str(s.get("cast", _prev_cast))

	# ---- hips ------------------------------------------------------------
	var bob: float = 0.0
	if speed_norm > 0.05:
		bob = absf(sin(phase)) * 0.035 * speed_norm
	if _hips != null:
		_hips.position.y = Rig.HIP_Y - _crouch.value - bob + br * 0.004 - _hurt_sag * 0.012
		_hips.position.z = _lunge.value
		# the weight walks from one foot to the other: hips ±2 cm, pelvis roll
		_hips.position.x = sin(phase) * 0.012 * speed_norm + sway * 0.02
	if _pelvis != null:
		_pelvis.rotation.y = deg_to_rad(STANCE_PELVIS_YAW) * (1.0 - speed_norm * 0.5) + _twist.value * 0.35
		# the pelvis drops on the swing side and rolls with the stride — and keeps
		# rolling a little with the idle weight shift
		_pelvis.rotation.z = -_ang_vel * 0.06 + sin(phase) * 0.05 * speed_norm + sway * 0.016
		# pelvic tilt: a small double-frequency bob plus the lean of the run
		_pelvis.rotation.x = sin(phase * 2.0) * 0.018 * speed_norm - _lean.value * 0.22

	# ---- legs ------------------------------------------------------------
	_locomotion(delta)
	# the weight shift has to reach the legs or the hips slide on locked knees
	if _shin_l != null:
		_shin_l.rotation.x += sway * 0.025
	if _shin_r != null:
		_shin_r.rotation.x -= sway * 0.025
	# the front foot steps into the blow: weight transfer the eye can read
	if state == "strike":
		var step: float = clampf(state_t / STRIKE_EXPLODE, 0.0, 1.0)
		if _leg_l != null:
			_leg_l.rotation.x -= 0.40 * step
		if _leg_r != null:
			_leg_r.rotation.x += 0.16 * step
	elif state == "windup":
		var sink: float = clampf(state_t / maxf(float(s.get("windup", 0.6)), 0.01), 0.0, 1.0)
		if _leg_r != null:
			_leg_r.rotation.x += 0.10 * sink
	elif state == "stagger":
		# the hit throws the body back: one leg catches the weight, the other trails
		var recoil: float = clampf(1.0 - state_t * 2.2, 0.0, 1.0)
		if _leg_r != null:
			_leg_r.rotation.x += 0.26 * recoil
		if _leg_l != null:
			_leg_l.rotation.x -= 0.14 * recoil
	elif special:
		# round 32: the whirl rides a pivot. The charge sits both knees down, the
		# turn pushes the weight onto the front foot and pulls the back heel up,
		# and the stop lands on two bent legs.
		var t_s: float = state_t - SPECIAL_CHARGE - SPECIAL_WHIRL
		if t_s < 0.0:
			var load: float = clampf(state_t / maxf(SPECIAL_CHARGE, 0.01), 0.0, 1.0)
			if _leg_l != null:
				_leg_l.rotation.x -= 0.20 * load
			if _leg_r != null:
				_leg_r.rotation.x += 0.26 * load
			if _shin_r != null:
				_shin_r.rotation.x += 0.34 * load
		else:
			var land: float = clampf(t_s / maxf(SPECIAL_STOP, 0.01), 0.0, 1.0)
			if _shin_l != null:
				_shin_l.rotation.x += 0.26 * (1.0 - land * 0.5)
			if _shin_r != null:
				_shin_r.rotation.x += 0.30 * (1.0 - land * 0.5)
			if _foot_r != null:
				_foot_r.rotation.x += deg_to_rad(18.0) * (1.0 - land)
	elif state == "cast" and str(s.get("cast", "")) == "leap":
		# airborne tuck: knees come up under the chest, then plant on landing
		var flight: float = 1.0 - absf(clampf(state_t / 0.32, 0.0, 1.0) * 2.0 - 1.0)
		if _leg_l != null:
			_leg_l.rotation.x -= 0.42 * flight
		if _leg_r != null:
			_leg_r.rotation.x -= 0.30 * flight

	# ---- torso / head ----------------------------------------------------
	if _torso != null:
		# chest: the breath lifts and tips it (±1.5 cm, ±1.5°), the weight shift
		# rolls it (±1.2°) and a wound folds it forward
		_torso.rotation.x = _lean.value + _hit.value * 0.11 + deg_to_rad(1.5) * br \
			- deg_to_rad(4.0) * _hurt_sag
		_torso.rotation.y = deg_to_rad(STANCE_CHEST_YAW) + _twist.value * 0.62 \
			- _sway_counter(speed_norm) + deg_to_rad(0.8) * sway
		_torso.rotation.z = _ang_vel * 0.10 + sin(t * 1.3) * 0.006 + deg_to_rad(1.2) * sway \
			+ sin(phase + PI) * 0.028 * speed_norm
		# the sword shoulder retreats into the coil and drives through on contact
		var sh: float = float(attack.get("shift", 0.0))
		_torso.position = Vector3(sh, Rig.TORSO_Y + br * 0.015, -sh * 0.7)
	# ---- gaze ------------------------------------------------------------
	# The head is not part of the breath cycle: it goes where the fight is.
	# `look` is the body-relative yaw of the target (mouse for the player, the
	# player for the enemies), clamped to a comfortable ±45°; on top of that
	# the enemies add short micro-turns so a waiting fighter is never a statue.
	if _head != null:
		var body_yaw_now: float = (deg_to_rad(STANCE_CHEST_YAW) + _twist.value * 0.62
			- _sway_counter(speed_norm))
		var look_in: float = float(s.get("look", 0.0))
		var want_look: float = clampf(wrapf(look_in - body_yaw_now, -PI, PI), -LOOK_CLAMP, LOOK_CLAMP)
		if bool(s.get("micro_look", false)) and idle_k > 0.4:
			_micro_t = maxf(0.0, _micro_t - delta)
			if _micro_t <= 0.0:
				# a glance at the gate, at a fallen man, at the crowd
				_micro_t = randf_range(1.5, 3.6)
				_micro_target = deg_to_rad(randf_range(-13.0, 13.0))
			_micro_yaw = lerpf(_micro_yaw, _micro_target, clampf(delta * 2.4, 0.0, 1.0))
			want_look = clampf(want_look + _micro_yaw, -LOOK_CLAMP, LOOK_CLAMP)
		_look_yaw = lerp_angle(_look_yaw, want_look, clampf(delta * 6.5, 0.0, 1.0))
		# the gaze stays level: the neck eats the run's bob and the chest's roll
		_head.rotation.x = -_lean.value * 0.55 + _hit.value * 0.30 + sin(t * 2.1) * 0.012 \
			- bob * 1.6 + deg_to_rad(2.0) * _hurt_sag
		_head.rotation.y = -_twist.value * 0.35 + _look_yaw
		_head.rotation.z = -(_torso.rotation.z if _torso != null else 0.0) * 0.55

	# ---- arms ------------------------------------------------------------
	_arms(delta, state, attack, blocking, br_lag)
	# Round 35: двуручный хват. Древко не «прибито» к кисти — оно проходит
	# через ОБЕ руки, поэтому ориентация берётся из отрезка «правая кисть →
	# левая кисть». Левая рука лежит на древке по построению, а не по удачной
	# позе, и хват не ломается ни в замахе, ни в блоке, ни в спецударе.
	var grip_relaxed: bool = state == "idle" or state == "dash" \
		or state == "stagger" or state == "return_idle"
	_orient_two_hand(delta, state, special_kind, grip_relaxed)

	# ---- secondary motion ------------------------------------------------
	_secondary(delta, berserk)

	# ---- root ------------------------------------------------------------
	# Round 32: the whirl is a real turn of the MODEL, not a camera trick. The
	# body keeps its logical facing (`yaw`, which the aim and the AI use), while
	# `_spin` carries the visible 360°; a finished turn is a whole TAU, so it
	# closes on the same angle it started from and nothing jumps.
	var spin_target := 0.0
	if special and (special_kind == "whirl" or special_kind == "whirl2"):
		var tl_spin: Dictionary = ArsenalData.special_timeline(special_kind)
		var turns: float = 2.0 if special_kind == "whirl2" else 1.0
		var w: float = clampf((state_t - float(tl_spin["charge"])) / maxf(float(tl_spin["strike"]), 0.01), 0.0, 1.0)
		spin_target = TAU * turns * _ease_in_out_cubic(w)
		_spin = spin_target
	elif not special:
		_spin = lerp_angle(_spin, 0.0, clampf(delta * 9.0, 0.0, 1.0))
	_model.rotation.y = yaw + _spin
	_model.rotation.z = -_ang_vel * 0.05
	if berserk:
		_model.rotation.z += sin(t * 34.0) * 0.012

	phase += delta * (5.4 + speed_norm * 5.6) * (0.55 + 0.45 * absf(forward_dot))



func _sway_counter(n: float) -> float:
	## Shoulders counter-rotate against the pelvis during the stride.
	return sin(phase) * 0.10 * n


# ------------------------------------------------------------- locomotion

## The gait is a real two-leg cycle now, not a sine wave on the thighs:
##   0.00 heel strike · 0.25 mid-stance · 0.50 toe-off · 0.78 mid-swing
## Per-leg phase, a loading dip after contact, an ankle that rolls heel-to-toe
## and a stride that grows with speed. `blend` fades it all into the idle stance
## so a fighter standing still keeps his weight on the front foot.
func _locomotion(delta: float) -> void:
	var n: float = speed_norm
	var blend: float = clampf(n * 2.4, 0.0, 1.0)
	var stride: float = (0.14 + 0.26 * n) * n
	var side_swing: float = sin(phase) * 0.06 * n * right_dot
	# `left` follows the node, not the old inverted habit: the shield side (+x)
	# now leads. A scutarius stands behind his board, not beside it — the left
	# foot is forward and the right one braces behind with the toes turned out.
	_pose_leg(_leg_l, _shin_l, _foot_l, _toes_l, phase, stride, blend, n, 1.0, side_swing)
	_pose_leg(_leg_r, _shin_r, _foot_r, _toes_r, phase + PI, stride, blend, n, -1.0, -side_swing)


## One leg of the cycle. `c` is that leg's own phase, `left` is +1 for the left
## leg (used by the idle offsets and the toe-out).
func _pose_leg(leg: Node3D, shin: Node3D, foot: Node3D, toes: Node3D, c: float, stride: float,
		blend: float, n: float, left: float, side: float) -> void:
	if leg == null:
		return
	# 0..1 inside the leg's own cycle
	var u: float = fposmod(c, TAU) / TAU
	var contact: float = _bump(u, 0.02, 0.16)
	var stance: float = _bump(u, 0.25, 0.18)
	var toe_off: float = _bump(u, 0.50, 0.13)
	var mid_swing: float = _bump(u, 0.78, 0.20)

	var thigh: float = -stride * cos(c) - 0.05 * contact * n
	var knee: float = (0.30 + 0.70 * n) * (0.62 * mid_swing + 0.22 * toe_off + 0.12 * contact)
	knee = clampf(knee, 0.0, 1.15)
	# ankle: plant flat on contact, drive the toes at push-off, lift them in swing
	var ankle: float = deg_to_rad(24.0) * toe_off - deg_to_rad(20.0) * mid_swing \
		- deg_to_rad(7.0) * contact + deg_to_rad(5.0) * stance
	ankle = clampf(ankle, deg_to_rad(-32.0), deg_to_rad(34.0))

	# the base stance lives in the rig (round 30): the left foot is forward, the
	# right one braces behind, both knees are pre-bent under the armour
	var idle_thigh: float = Rig.STANCE_FOOT_FWD if left > 0.0 else Rig.STANCE_FOOT_BACK
	var idle_knee: float = Rig.STANCE_KNEE if left > 0.0 else Rig.STANCE_KNEE_BACK
	var idle_yaw: float = deg_to_rad(-4.0) if left > 0.0 else deg_to_rad(STANCE_TOE_OUT)

	leg.rotation.x = lerpf(idle_thigh, thigh, blend)
	leg.rotation.z = -side * 0.55 - 0.02 * left * (1.0 - blend)
	# a turn pivots the feet: the outer leg swings its toes round the corner
	leg.rotation.y = idle_yaw * (1.0 - blend) \
		+ clampf(_ang_vel, -2.5, 2.5) * 0.08 * blend * left
	if shin != null:
		shin.rotation.x = lerpf(idle_knee, knee + 0.04, blend)
	if foot != null:
		foot.rotation.x = ankle * blend
		# a little roll onto the outer edge keeps the sole from skating flat
		foot.rotation.z = sin(c) * deg_to_rad(4.0) * n
	if toes != null:
		# Round 40: пальцы гасят перекат. Стопа катится носком в песок, а пальцы
		# ДОВОРАЧИВАЮТСЯ обратно — на подъёме пятки носок остаётся на песке, и
		# подошва не проваливается под её уровень.
		toes.rotation.x = -ankle * 0.55 * blend


## Triangular bump on the unit cycle, wrapping over 0: 1 at `center`, 0 at
## `center ± width`.
static func _bump(u: float, center: float, width: float) -> float:
	var d: float = absf(u - center)
	d = minf(d, 1.0 - d)
	return clampf(1.0 - d / maxf(width, 0.001), 0.0, 1.0)


# ------------------------------------------------------------------- arms

## Round 32: the tap block owns the sword arm only when no strike pose is in
## flight — a blow that starts inside the window keeps its own arms.
func _block_pose_owned(attack: Dictionary) -> bool:
	if _block <= 0.001:
		return false
	if attack.has("arm") or attack.has("arm_l"):
		return false
	return true


## Round 32 — the raise itself. Called once, the frame the player taps block:
## the board is thrown out, so the body answers with a hard half-step, a dip and
## a shoulder turn instead of waiting for the blend to arrive.
func shield_raised() -> void:
	_lunge.kick(1.60)          # ~0.10 m half-step into the board
	_crouch.kick(0.60)         # ~0.04 m dip
	_twist.kick(-1.50)         # ~7° shoulder turn, shield side forward
	_block_kick.kick(1.20)
	_lean.kick(0.95)           # ~4.5° of chest over the board


## Round 34 — текущий противовес доски: сдвиг в системе бойца (x — влево,
## y — вверх, z — вперёд), доворот и наклон в градусах. Смоук-тест читает этот
## снимок, чтобы проверить, что щит реально ходит за клинком, а не стоит.
func shield_counter() -> Dictionary:
	return {"offset": _board_off, "yaw": _board_yaw, "pitch": _board_pitch}


## Round 32 — a blow landed on the board: the arm springs back 8 cm, the chest
## takes the ring of it and the board is home again inside a sixth of a second.
func shield_hit(strength: float = 1.0) -> void:
	var s: float = clampf(strength, 0.3, 2.0)
	_shield_hit.kick(-1.7 * s)   # ~0.09 m of ring-back on the board
	_hit.kick(0.9 * s)
	_crouch.kick(0.30 * s)
	_lunge.kick(-0.9 * s)


## Round 35 — двуручное древко. Оружие ориентируется по отрезку «правая кисть →
## левая кисть»: +Y меша (древко) смотрит вдоль него, Z — в плоскость лезвий.
## Поворот идёт через кватернион с инерцией (18/с), поэтому древко догоняет руки
## на 1–2 кадра и не щёлкает между позами.
## Если руки сошлись так, что древко смотрит назад, направление подмешивается к
## взгляду бойца — так оружие никогда не окажется за спиной.
func _orient_two_hand(delta: float, state: String, kind: String, relaxed: bool) -> void:
	if not two_hand or _weapon == null or _hand_l == null or _hand_r == null:
		return
	# Левая рука занята собой: бросок сети, любое колдовство. Тогда древко
	# возвращается в сокет правой кисти, иначе трезубец проворачивался бы вслед
	# за брошенной сетью. Захват сбрасывается, чтобы вернуться чётко.
	var left_busy: bool = state == "cast" \
		or (state == "special" and (kind == "net" or kind == "uppercut"))
	if left_busy:
		_two_hand_ready = false
		return
	var from_p: Vector3 = _hand_r.global_position
	var to_p: Vector3 = _hand_l.global_position
	var axis: Vector3 = to_p - from_p
	if axis.length() < 0.08:
		return
	axis = axis.normalized()
	# модель смотрит вдоль +Z своей локальной оси; для двуручного хвата древко
	# должно уходить вперёд-вверх, а не назад за спину
	var ahead: Vector3 = _model.global_basis.z
	ahead.y = 0.0
	if ahead.length() < 0.01:
		ahead = Vector3.FORWARD
	ahead = ahead.normalized()
	# Поправка «древко вперёд» — только в стойке: там хват выбираю я, и за спину
	# оружие уходить не должно. В ударе древко идёт РОВНО по линии рук: это
	# физика двуручного хвата, и никакая эстетика её не перебивает.
	if relaxed:
		var fwd: float = axis.dot(ahead)
		if fwd < 0.35:
			axis = (axis + ahead * (0.35 - fwd)).normalized()
	var up_ref := Vector3.UP if absf(axis.dot(Vector3.UP)) < 0.9 else Vector3.FORWARD
	var side_v: Vector3 = axis.cross(up_ref)
	if side_v.length() < 0.01:
		side_v = Vector3.RIGHT
	side_v = side_v.normalized()
	var plane_v: Vector3 = side_v.cross(axis).normalized()
	var want: Basis = Basis(side_v, axis, plane_v) * grip_cant
	var q_want: Quaternion = want.get_rotation_quaternion()
	if not _two_hand_ready:
		_two_hand_q = q_want
		_two_hand_ready = true
	else:
		var q_follow: Quaternion = _two_hand_q.slerp(q_want, clampf(delta * 18.0, 0.0, 1.0))
		# Инерция — только для мелкой дрожи. Если руки ушли больше чем на 14°,
		# древко ДОГОНЯЕТ их сразу: на ударе хват не имеет права отставать,
		# иначе лезвие живёт своей жизнью и «левая рука на древке» — обман.
		if q_follow.angle_to(q_want) > deg_to_rad(14.0):
			q_follow = q_want
		_two_hand_q = q_follow
	_weapon.global_basis = Basis(_two_hand_q).orthonormalized()


func _arms(delta: float, state: String, attack: Dictionary, blocking: bool, br: float) -> void:
	# right arm = stance + breathing + attack pose
	var arm_r_deg: Vector3 = Rig.STANCE_RIGHT_ARM
	var fore_r_deg: Vector3 = Rig.STANCE_RIGHT_FORE
	# Round 35: без щита руки стоят иначе — боксёрский кулак у подбородка или
	# двуручный хват. Удары по-прежнему перекрывают базу своей позой.
	if left_mode == "fist":
		arm_r_deg = Rig.BOX_GUARD_RIGHT_ARM
		fore_r_deg = Rig.BOX_GUARD_RIGHT_FORE
	elif left_mode == "grip":
		arm_r_deg = Rig.GRIP_RIGHT_ARM
		fore_r_deg = Rig.GRIP_RIGHT_FORE
	if state == "idle" or state == "stagger" or state == "dash":
		# `br` arrives already 0.35 rad behind the chest (round 30): the sword
		# hand follows the breath late, which is what makes the blade feel like
		# it weighs something. `_sway_val` adds the slow walk of the weight.
		var guard_k: float = clampf(1.0 - speed_norm, 0.0, 1.0)
		var droop: float = _stance_droop * guard_k
		arm_r_deg += Vector3(br * 1.8 + droop + _sway_val * 1.4, _sway_val * 0.5,
			br * 1.2 + _sway_val * 0.6)
		fore_r_deg += Vector3(-droop * 1.1, 0.0, 0.0)
	elif attack.has("arm"):
		arm_r_deg = attack["arm"]
		fore_r_deg = attack["fore"]
	if state == "stagger":
		arm_r_deg += Vector3(sin(t * 21.0) * 14.0, 0.0, sin(t * 17.0) * 10.0)
	if state == "recovery_hold" or state == "combo_window":
		# Round 29: a held pose still breathes. ±2° of inertia on the hand and
		# the forearm keeps the blade alive at the arc end instead of freezing
		# it, and it is small enough to read as weight, not as a new swing.
		arm_r_deg += Vector3(sin(t * 3.1) * 2.0, sin(t * 1.7 + 0.8) * 1.2, sin(t * 2.3 + 2.0) * 1.8)
		fore_r_deg += Vector3(sin(t * 2.6 + 0.4) * 1.2, 0.0, 0.0)
	# Round 25: the arms run too. The shield arm swings freely against the legs;
	# the sword arm only half-swings, because a fighter keeps the blade ready.
	var pump: float = 0.0
	if speed_norm > 0.05 and not attack.has("arm"):
		pump = sin(phase) * speed_norm
		arm_r_deg += Vector3(-pump * 9.0, pump * 4.0, pump * 5.0)
		fore_r_deg += Vector3(-absf(pump) * 7.0, 0.0, 0.0)
	# Round 32: on the tap block the sword hand is thrown BACK behind the hip —
	# the counter is loaded while the board takes the blow — and it returns with
	# the same snap. `_block` owns the pose, so an attack that starts inside the
	# window simply overrides it (`attack.has("arm")` sets the pose outright).
	if _block_pose_owned(attack):
		arm_r_deg = arm_r_deg.lerp(Rig.BLOCK_RIGHT_ARM, _block)
		fore_r_deg = fore_r_deg.lerp(Rig.BLOCK_RIGHT_FORE, _block)
	# Round 36: рывок отбрасывает оба крыла назад — руки не болтаются на бегу
	var dash_k: float = clampf(_dash.value, 0.0, 1.0)
	if dash_k > 0.01:
		arm_r_deg = arm_r_deg.lerp(DASH_ARM, dash_k)
		fore_r_deg = fore_r_deg.lerp(DASH_FORE, dash_k)
	if _arm_r != null:
		_arm_r.rotation_degrees = arm_r_deg + Vector3(_twist.value * -12.0, 0.0, -_twist.value * 8.0)
	if _fore_r != null:
		_fore_r.rotation_degrees = fore_r_deg
	# Round 31: the wrist, not the arm, decides where the blade points at rest.
	# `weapon_basis` is the fist as the pose tables swing it (blade forward along
	# the blow); `_grip_guard` cants the same fist up and outboard for a guard.
	# An attack rolls the wrist back to the swing base and `return_idle` rolls it
	# home again, so no state ever shows a compromise that fits neither.
	if _weapon != null:
		var gk: float = 1.0
		if attack.has("arm"):
			gk = clampf(float(attack.get("grip", 1.0)), 0.0, 1.0)
		var q: Quaternion = Quaternion().slerp(_grip_guard, gk)
		if _block > 0.001:
			q = q.slerp(_grip_block, clampf(_block, 0.0, 1.0))
		_weapon.basis = _weapon_basis * Basis(q)

	# left arm = shield guard, blends into the block pose, and swings back as
	# the counterweight of the sword arm during a blow.
	# Round 32: the tap block is a SNAP, not a lean. 0.40 s is not long enough to
	# watch a slow blend, so the board is up in ~0.07 s and comes down slower
	# (0.14 s), which is what makes the window feel like a punch and not a pose.
	# Round 46 — блок это ПЛАВНЫЙ переход, а не ступенька: доска поднимается
	# экспоненциально (быстрее, ~0.07 с до 90%) и опускается медленнее, поэтому
	# кисть не «ломается» на последнем кадре и угол не зависает.
	var block_target: float = 1.0 if blocking else 0.0
	var block_rate: float = 20.0 if blocking else 9.0
	_block = lerpf(_block, block_target, clampf(delta * block_rate, 0.0, 1.0))
	if absf(_block - block_target) < 0.002:
		_block = block_target
	var counter: float = clampf(float(attack.get("shield", 0.0)), 0.0, 1.0)
	var l_base: Vector3 = Rig.STANCE_LEFT_ARM
	var lf_base: Vector3 = Rig.STANCE_LEFT_FORE
	if left_mode == "fist":
		l_base = Rig.BOX_GUARD_LEFT_ARM
		lf_base = Rig.BOX_GUARD_LEFT_FORE
	elif left_mode == "grip":
		l_base = Rig.GRIP_LEFT_ARM
		lf_base = Rig.GRIP_LEFT_FORE
	var la: Vector3 = l_base.lerp(Rig.BLOCK_LEFT_ARM, _block if left_mode == "shield" else 0.0)
	var lf: Vector3 = lf_base.lerp(Rig.BLOCK_LEFT_FORE, _block if left_mode == "shield" else 0.0)
	if attack.has("arm_l"):
		# the charge: the shield arm is the weapon, so the pose owns it outright
		# instead of swinging it back as a counterweight. Round 34: the same path
		# carries the swing counterweight (cover → thrown back → held → home).
		la = attack["arm_l"]
		lf = attack.get("fore_l", lf)
	else:
		la = la.lerp(SHIELD_COUNTER_ARM, counter)
		lf = lf.lerp(SHIELD_COUNTER_FORE, counter)
	la += Vector3(br * 1.1 - _block_kick.value * 3.0, _block_kick.value * 2.0, _sway_val * 0.8)
	lf += Vector3(0.0, -_block_kick.value * 2.0, 0.0)
	if pump != 0.0:
		# opposite arm to the leg on the same side: a real contralateral swing
		la += Vector3(pump * 16.0, -pump * 3.0, -pump * 6.0)
		lf += Vector3(-absf(pump) * 12.0, 0.0, 0.0)
	if dash_k > 0.01:
		la = la.lerp(DASH_ARM_L, dash_k)
		lf = lf.lerp(DASH_FORE_L, dash_k)
	# Round 51 — ПЛАВНОСТЬ. Цель позы считается заново каждый кадр, и раньше она
	# сразу писалась в кость: на смене состояния (стража → блок → удар → Q)
	# кисть перескакивала за один кадр. Удар по-прежнему быстрый (26/с), всё
	# остальное едет мягче (14/с), поэтому угол не «ломается».
	if not _arm_l_primed:
		_arm_l_primed = true
		_arm_l_smooth = la
		_fore_l_smooth = lf
	var arm_rate: float = ARM_L_SNAP_RATE if attack.has("arm_l") else ARM_L_BLEND_RATE
	var arm_k: float = clampf(delta * arm_rate, 0.0, 1.0)
	_arm_l_smooth = _arm_l_smooth.lerp(la, arm_k)
	_fore_l_smooth = _fore_l_smooth.lerp(lf, arm_k)
	if _arm_l != null:
		_arm_l.rotation_degrees = _arm_l_smooth + Vector3(0.0, 0.0, -_twist.value * 10.0)
	if _fore_l != null:
		_fore_l.rotation_degrees = _fore_l_smooth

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
		# Round 27: the charge. `_shield_drive` runs 0 → 1 on the punch and back
		# to 0, so the board leaves the chest, punches out along the forward axis
		# and returns home — it is no longer a wall that stands still while the
		# body throws itself at the enemy.
		var drive: float = _shield_drive.value
		# Round 46: посадка доски зависит от стиля щита (скетум / пармула /
		# деревянный), а не от единых констант на все случаи.
		var frame: Dictionary = _board_frame()
		var f_ahead: float = float(frame["ahead"])
		var f_block: float = float(frame["block"])
		var f_aside: float = float(frame["aside"])
		var f_yaw: float = float(frame["yaw"])
		var f_pitch: float = float(frame["pitch"])
		var f_height: float = float(frame["height"])
		# Round 34 — противовес. Сдвиг доски приходит из позы (та же фаза, что у
		# клинка), но с инерцией: доска догоняет руку за 1–2 кадра, поэтому
		# читается как масса, а не как пластина, приваренная к груди.
		var lag: float = clampf(delta * BOARD_LAG_RATE, 0.0, 1.0)
		_board_off = _board_off.lerp(attack.get("board", Vector3.ZERO), lag)
		_board_yaw = lerpf(_board_yaw, float(attack.get("board_yaw", 0.0)), lag)
		_board_pitch = lerpf(_board_pitch, float(attack.get("board_pitch", 0.0)), lag)
		var follow: float = clampf(float(attack.get("board_follow", 0.0)), 0.0, 1.0)
		var target_yaw: float = 0.0 if (blocking or drive > 0.15) else f_yaw
		var yaw_want: float = lerpf(_shield_yaw, target_yaw, clampf(delta * 9.0, 0.0, 1.0))
		# Round 51: даже на смене состояния доска поворачивается не больше чем
		# на BOARD_YAW_STEP за кадр — рывок лица щита читается как баг, а не как
		# движение руки
		_shield_yaw = clampf(yaw_want, _shield_yaw - BOARD_YAW_STEP, _shield_yaw + BOARD_YAW_STEP)
		var yaw_now: float = _model.global_rotation.y
		var side: Vector3 = Vector3(cos(yaw_now), 0.0, -sin(yaw_now))   # the fighter's shield side
		var ahead: Vector3 = Vector3(sin(yaw_now), 0.0, cos(yaw_now))
		var crouch_drop: float = _crouch.value - IDLE_CROUCH
		# The board is bolted to the chest, so a lunge carries it forward and a
		# lean brings the chest — and with it the shield — closer to the fist
		# instead of leaving the scutum hanging out in front of the body.
		var reach: float = f_ahead + f_block * _block \
			+ BASH_REACH * drive \
			+ _lunge.value * BOARD_LUNGE_FOLLOW \
			- _lean.value * BOARD_LEAN_FOLLOW \
			+ _shield_hit.value
		reach = maxf(0.12, reach)
		# доска живёт в системе бойца: «вбок» — его щитовая сторона, «вперёд» —
		# его взгляд. Сдвиг фазы прибавляется к готовой постановке, поэтому дуга
		# щита повторяет дугу клинка, но со своей амплитудой.
		var centre: Vector3 = _model.global_position \
			+ Vector3(0.0, f_height + 0.05 * _block - crouch_drop * 1.6 + 0.10 * drive
				+ _breath_val * 0.008, 0.0) \
			+ ahead * reach \
			+ side * (f_aside * (1.0 - _block) + BASH_ASIDE_PUSH * drive)
		# On the punch the board hangs off the fist, not off the chest: the grip
		# is the mesh origin, so the scutum pivots around the hand that drives
		# it and can never be photographed floating ahead of its own arm.
		if _hand_l != null and drive > 0.02:
			centre = centre.lerp(_hand_l.global_position, clampf(drive, 0.0, 1.0) * 0.55)
		# Round 34: противовес — доска тянется за кистью на долю `follow` (она
		# никогда не отрывается от предплечья) и дополнительно сдвигается по
		# фазе: вперёд-вправо на замахе, назад-влево в контакте.
		centre += side * _board_off.x + ahead * _board_off.z + Vector3(0.0, _board_off.y, 0.0)
		if _hand_l != null and follow > 0.001:
			centre = centre.lerp(_hand_l.global_position + ahead * 0.10, follow * 0.55)
		# Round 28: the charge may not bury the board in the man. The scutum is
		# 0.86 m of painted bronze; if it comes closer than this to the body
		# centre on the punch, it reads as part of the cuirass instead of a wall
		# thrown at the enemy, so it is pushed out along the charge axis.
		if drive > 0.02:
			var standoff: float = 0.26 * clampf(drive, 0.0, 1.0)
			var back_now: float = (centre - _model.global_position).dot(ahead)
			if back_now < standoff:
				centre += ahead * (standoff - back_now)
		# `yaw_now + _shield_yaw`: the old code rotated the board by the local
		# yaw alone, i.e. it faced world +Z instead of the fighter's forward —
		# with the stance's -132° facing that left the scutum 120° off, hanging
		# sideways behind the shoulder.
		#
		# The pitch is the body's: a run or a dash leans into the charge, and the
		# board leans with the chest (BOARD_LEAN_PITCH). On the punch the pitch
		# goes POSITIVE — the top rim leads and the bottom trails — because a
		# board tipped the other way lays its top edge into the shoulder and the
		# helmet, which is exactly how a shield "merges" with the man holding it.
		var pitch: float = f_pitch - rad_to_deg(_lean.value) * BOARD_LEAN_PITCH + 20.0 * drive \
			+ _board_pitch
		# ... and on the punch it turns 16° off the flat: a board held dead square
		# covers the man behind it like a painted-on plate, while a canted one
		# shows its rim, its thickness and the shoulder that drives it
		var ram_yaw: float = _shield_yaw + 16.0 * drive + _board_yaw
		var basis: Basis = Basis(Vector3.UP, yaw_now + deg_to_rad(ram_yaw)) \
			* Basis(Vector3.RIGHT, deg_to_rad(pitch))
		_shield.global_transform = Transform3D(basis, centre)


# --------------------------------------------------------- attack patterns

## Round 34 — три позы противовеса на каждую сторону удара.
##   wind_*  — замах: щит вынесен навстречу корпусу (справа→налево) или отведён
##             в сторону от будущей дуги (слева→направо);
##   hit_*   — контакт: доска уходит назад-влево (противовес) или подтягивается
##             к груди и вверх (баланс скручивания торса).
## `wind`/`hit` — сдвиг доски по фазе, `*_yaw`/`*_pitch` — её доворот и наклон,
## `*_follow` — насколько доска идёт за кистью.
## Посадка доски текущего стиля. Стиль живёт на корне доски (`Shield`), а
## корень пересобирается при смене оружия, поэтому читается каждый кадр —
## заодно это ловит смену стиля на лету (скетум → пармула с трезубцем).
func _board_frame() -> Dictionary:
	var style := "scutum"
	if _shield != null and _shield.get_child_count() > 0:
		var board: Node = _shield.get_child(0)
		style = str(board.get_meta("shield_style", "scutum"))
	return WeaponMesh.shield_frame(style)


func _shield_counter_pose(mirrored: bool) -> Dictionary:
	if mirrored:
		return {
			"wind_arm": Rig.COUNTER_OPEN_ARM, "wind_fore": Rig.COUNTER_OPEN_FORE,
			"hit_arm": Rig.COUNTER_TUCK_ARM, "hit_fore": Rig.COUNTER_TUCK_FORE,
			"wind": Vector3(0.16, 0.02, 0.02), "hit": Vector3(-0.11, 0.14, 0.02),
			"wind_yaw": 14.0, "hit_yaw": -6.0,
			"wind_pitch": 2.0, "hit_pitch": 8.0,
			"wind_follow": 0.35, "hit_follow": 0.72,
		}
	return {
		"wind_arm": Rig.COUNTER_COVER_ARM, "wind_fore": Rig.COUNTER_COVER_FORE,
		"hit_arm": Rig.COUNTER_SWING_ARM, "hit_fore": Rig.COUNTER_SWING_FORE,
		"wind": Vector3(0.03, -0.02, 0.05), "hit": Vector3(0.20, 0.05, -0.16),
		"wind_yaw": 8.0, "hit_yaw": 26.0,
		"wind_pitch": 4.0, "hit_pitch": -6.0,
		"wind_follow": 0.45, "hit_follow": 0.65,
	}


## The blow's body. Round 29 turns it from a single three-beat swing into the
## chain's pose source:
##
##   windup ......... coil, starting from whatever pose the blade is already in
##                    (`_from_pose`) — after a chained hit that is the arc end
##   strike ......... contact + the follow-through overshoot
##   recovery_hold .. the arc end, held still: no snap to guard
##   combo_window ... the same held pose (the click window is a timing read, not
##                    a new body)
##   return_idle .... the arc end mixed back into the stance by `ret`, which the
##                    controller drives with a CUBIC/EASE_OUT tween
##
## `side` is the chain's `combo_side` (1 right→left, −1 left→right, 0 = callers
## that predate the chain and still mirror on the second hit).
func _attack_pose(state: String, state_t: float, windup: float, recover: float,
		combo: int, side: int = 0, ret: float = 0.0) -> Dictionary:
	var pat: Dictionary = _pose_for(combo)
	var wind: Dictionary = pat["wind"]
	var hit: Dictionary = pat["hit"]
	var mirrored: bool = side < 0
	if side == 0 and combo == 2:
		mirrored = true
	if mirrored and combo < 3:
		# the reverse cut: everything the first blow did, mirrored across the body
		wind = _mirror_pose(wind)
		hit = _mirror_pose(hit)
	var follow: float = FOLLOW_SLASH
	if pattern == "chop":
		follow = FOLLOW_HEAVY
	elif pattern == "thrust":
		follow = FOLLOW_THRUST
	if combo >= 3:
		follow *= 1.15

	var wa: Vector3 = wind["arm"]
	var wf: Vector3 = wind["fore"]
	var ha: Vector3 = hit["arm"]
	var hf: Vector3 = hit["fore"]
	# the extreme of the swing: the blade carries past the contact pose
	var ea: Vector3 = ha + (ha - wa) * follow
	var ef: Vector3 = hf + (hf - wf) * follow
	var wt: float = float(wind["twist"])
	var ht: float = float(hit["twist"])
	var et: float = ht + (ht - wt) * follow
	# Round 34 — противовес щита: те же ключи и тот же easing, что у клинка.
	var cp: Dictionary = _shield_counter_pose(mirrored)
	var wl: Vector3 = cp["wind_arm"]
	var wlf: Vector3 = cp["wind_fore"]
	var hl: Vector3 = cp["hit_arm"]
	var hlf: Vector3 = cp["hit_fore"]
	var el: Vector3 = hl + (hl - wl) * follow
	var elf: Vector3 = hlf + (hlf - wlf) * follow
	var wb: Vector3 = cp["wind"]
	var hb: Vector3 = cp["hit"]
	var eb: Vector3 = hb + (hb - wb) * 0.55
	var wyaw: float = float(cp["wind_yaw"])
	var hyaw: float = float(cp["hit_yaw"])
	var wpitch: float = float(cp["wind_pitch"])
	var hpitch: float = float(cp["hit_pitch"])
	var wfollow: float = float(cp["wind_follow"])
	var hfollow: float = float(cp["hit_follow"])
	var out: Dictionary = {}

	if state == "windup":
		var k: float = clampf(state_t / maxf(windup, 0.01), 0.0, 1.0)
		# anticipation: fast into the coil, a small settle at the peak
		var e: float = _ease_out_back(k, 1.28)
		var ec: float = _ease_in_out_cubic(k)
		out["arm"] = _from_vec("arm", Rig.STANCE_RIGHT_ARM).lerp(wa, e)
		out["fore"] = _from_vec("fore", Rig.STANCE_RIGHT_FORE).lerp(wf, e)
		out["twist"] = lerpf(_from_float("twist", 0.0), wt, ec)
		out["lean_deg"] = lerpf(_from_float("lean_deg", 0.0), rad_to_deg(float(wind["lean"])), k)
		out["lunge"] = lerpf(_from_float("lunge", 0.0), float(wind["lunge"]), k)
		out["crouch"] = lerpf(_from_float("crouch", 0.0),
			float(wind.get("crouch", 0.08)) * _ease_out_cubic(k), k)
		out["shift"] = lerpf(_from_float("shift", 0.0), float(wind.get("shift", -0.04)), k)
		out["shield"] = lerpf(_from_float("shield", 0.0), float(wind.get("shield", 0.3)), k)
		# и щит идёт той же кривой: выносится по дуге перед грудью, пока меч
		# закручивается назад — корпус прикрыт до самого контакта
		out["arm_l"] = Rig.STANCE_LEFT_ARM.lerp(wl, e)
		out["fore_l"] = Rig.STANCE_LEFT_FORE.lerp(wlf, e)
		out["board"] = Vector3.ZERO.lerp(wb, ec)
		out["board_yaw"] = lerpf(0.0, wyaw, ec)
		out["board_pitch"] = lerpf(0.0, wpitch, ec)
		out["board_follow"] = lerpf(0.0, wfollow, ec)
		# round 31: the wrist un-cocks out of the guard into the swing base
		out["grip"] = lerpf(_from_float("grip", 1.0), 0.0, ec)
	elif state == "strike":
		# two beats: the first half is the explosion, the second is inertia
		var total: float = maxf(strike_dur, 0.03)
		var explode: float = clampf(total * 0.5, 0.02, total * 0.9)
		var k2: float = clampf(state_t / explode, 0.0, 1.0)
		var e2: float = _ease_out_quint(k2)
		var over: float = clampf((state_t - explode) / maxf(total - explode, 0.01), 0.0, 1.0)
		over = _ease_out_cubic(over)
		out["arm"] = wa.lerp(ha, e2).lerp(ea, over)
		out["fore"] = wf.lerp(hf, e2).lerp(ef, over)
		out["twist"] = lerpf(lerpf(wt, ht, e2), et, over)
		out["lean_deg"] = lerpf(rad_to_deg(float(wind["lean"])), rad_to_deg(float(hit["lean"])), e2)
		out["lunge"] = lerpf(float(wind["lunge"]), float(hit["lunge"]), e2)
		out["crouch"] = lerpf(float(wind.get("crouch", 0.08)), float(hit.get("crouch", -0.03)), e2)
		out["shift"] = lerpf(float(wind.get("shift", -0.04)), float(hit.get("shift", 0.06)), e2)
		out["shield"] = lerpf(float(wind.get("shield", 0.3)), float(hit.get("shield", 1.0)), e2)
		# взрыв и перелёт: доска уходит в противовес ровно в те же два такта,
		# что и клинок — 75 мс выброса, затем собственная инерция
		out["arm_l"] = wl.lerp(hl, e2).lerp(el, over)
		out["fore_l"] = wlf.lerp(hlf, e2).lerp(elf, over)
		out["board"] = wb.lerp(hb, e2).lerp(eb, over)
		out["board_yaw"] = lerpf(lerpf(wyaw, hyaw, e2), hyaw * 1.15, over)
		out["board_pitch"] = lerpf(lerpf(wpitch, hpitch, e2), hpitch * 1.1, over)
		out["board_follow"] = lerpf(lerpf(wfollow, hfollow, e2), hfollow, over)
		out["grip"] = 0.0
	elif state == "recovery_hold" or state == "combo_window":
		# Round 29: the weapon stays where physics left it. The arm, the twist
		# and the weight all sit at the arc end; `_arms` adds the ±2° breathing
		# so it is a held pose, not a freeze-frame.
		out["arm"] = ea
		out["fore"] = ef
		out["twist"] = et
		out["lean_deg"] = rad_to_deg(float(hit["lean"]))
		out["lunge"] = float(hit["lunge"])
		out["crouch"] = float(hit.get("crouch", -0.03))
		out["shift"] = float(hit.get("shift", 0.06))
		out["shield"] = float(hit.get("shield", 1.0))
		# доска держится отведённой: инерция не даёт руке щёлкнуть назад в
		# стойку, пока клинок ещё висит на дуге
		out["arm_l"] = el
		out["fore_l"] = elf
		out["board"] = eb
		out["board_yaw"] = hyaw * 1.15
		out["board_pitch"] = hpitch * 1.1
		out["board_follow"] = hfollow
		out["grip"] = 0.0
	elif state == "return_idle":
		# the walk home: `ret` arrives already eased by the tween (CUBIC/OUT),
		# so this is a straight mix and the interrupt can be cut anywhere
		var r: float = clampf(ret, 0.0, 1.0)
		out["arm"] = ea.lerp(Rig.STANCE_RIGHT_ARM, r)
		out["fore"] = ef.lerp(Rig.STANCE_RIGHT_FORE, r)
		out["twist"] = lerpf(et, 0.0, r)
		out["lean_deg"] = rad_to_deg(float(hit["lean"])) * (1.0 - r)
		out["lunge"] = float(hit["lunge"]) * (1.0 - r)
		out["crouch"] = float(hit.get("crouch", -0.03)) * (1.0 - r)
		out["shift"] = float(hit.get("shift", 0.06)) * (1.0 - r)
		out["shield"] = float(hit.get("shield", 1.0)) * (1.0 - r)
		# домой обе руки идут вместе: та же CUBIC/EASE_OUT кривая `ret`
		out["arm_l"] = el.lerp(Rig.STANCE_LEFT_ARM, r)
		out["fore_l"] = elf.lerp(Rig.STANCE_LEFT_FORE, r)
		out["board"] = eb.lerp(Vector3.ZERO, r)
		out["board_yaw"] = hyaw * 1.15 * (1.0 - r)
		out["board_pitch"] = hpitch * 1.1 * (1.0 - r)
		out["board_follow"] = hfollow * (1.0 - r)
		out["grip"] = r
	elif state == "recover":
		# a short pause at the extreme (inertia), then the guard comes back
		var k3: float = clampf((state_t - FOLLOW_HOLD) / maxf(recover - FOLLOW_HOLD, 0.01), 0.0, 1.0)
		var e3: float = _ease_out_cubic(k3)
		out["arm"] = ea.lerp(Rig.STANCE_RIGHT_ARM, e3)
		out["fore"] = ef.lerp(Rig.STANCE_RIGHT_FORE, e3)
		out["twist"] = lerpf(et, 0.0, e3)
		out["lean_deg"] = rad_to_deg(float(hit["lean"])) * (1.0 - e3)
		out["lunge"] = float(hit["lunge"]) * (1.0 - e3)
		out["crouch"] = float(hit.get("crouch", -0.03)) * (1.0 - e3)
		out["shift"] = float(hit.get("shift", 0.06)) * (1.0 - e3)
		out["shield"] = float(hit.get("shield", 1.0)) * (1.0 - e3)
		out["arm_l"] = el.lerp(Rig.STANCE_LEFT_ARM, e3)
		out["fore_l"] = elf.lerp(Rig.STANCE_LEFT_FORE, e3)
		out["board"] = eb.lerp(Vector3.ZERO, e3)
		out["board_yaw"] = hyaw * 1.15 * (1.0 - e3)
		out["board_pitch"] = hpitch * 1.1 * (1.0 - e3)
		out["board_follow"] = hfollow * (1.0 - e3)
		out["grip"] = e3
	return out


## Where a new coil starts: the pose the blade was left in, or a fallback for
## the very first blow out of guard.
func _from_vec(key: String, fallback: Vector3) -> Vector3:
	if _from_pose.has(key):
		return _from_pose[key]
	return fallback


func _from_float(key: String, fallback: float) -> float:
	if _from_pose.has(key):
		return float(_from_pose[key])
	return fallback


## Round 27 — the body of the shield charge. Three beats, in order:
##
##   load   (0 .. 0.34)  the board is pulled into the shoulder, the torso coils
##                       away, the sword hand tucks in BEHIND the scutum;
##   punch  (0.34 .. 0.64) the whole body drives forward: the board punches out
##                       along the forward axis and the blade cuts out past its
##                       edge — a sword hidden behind a wall is the read;
##   return (0.64 .. 1)  the shield comes home first, the sword a beat later.
##
## Keys: `arm`/`fore` are the sword hand, `arm_l`/`fore_l` the shield arm and
## `shield_drive` the board's travel (see BASH_REACH), which the animator turns
## into real metres in `_arms`.
func _bash_pose(k: float) -> Dictionary:
	var out: Dictionary = {}
	if k < BASH_LOAD:
		# load: weight onto the back foot, board to the chest, blade behind it
		var e: float = _ease_out_cubic(k / BASH_LOAD)
		out["arm"] = Rig.STANCE_RIGHT_ARM.lerp(BASH_WIND_ARM, e)
		out["fore"] = Rig.STANCE_RIGHT_FORE.lerp(BASH_WIND_FORE, e)
		out["arm_l"] = Rig.STANCE_LEFT_ARM.lerp(BASH_PUSH_ARM, e * 0.40)
		out["fore_l"] = Rig.STANCE_LEFT_FORE.lerp(BASH_PUSH_FORE, e * 0.25)
		out["twist"] = -0.28 * e
		out["lean_deg"] = -7.0 * e
		out["crouch"] = 0.09 * e
		out["shift"] = -0.05 * e
		out["lunge"] = -0.04 * e
		out["shield_drive"] = BASH_PULL * e
	elif k < BASH_PUNCH:
		# punch: torso, hips and board fire at once, the blade follows the board
		var e2: float = _ease_out_quint((k - BASH_LOAD) / (BASH_PUNCH - BASH_LOAD))
		out["arm"] = BASH_WIND_ARM.lerp(BASH_HIT_ARM, e2)
		out["fore"] = BASH_WIND_FORE.lerp(BASH_HIT_FORE, e2)
		out["arm_l"] = Rig.STANCE_LEFT_ARM.lerp(BASH_PUSH_ARM, lerpf(0.40, 1.0, e2))
		out["fore_l"] = Rig.STANCE_LEFT_FORE.lerp(BASH_PUSH_FORE, lerpf(0.25, 1.0, e2))
		out["twist"] = lerpf(-0.28, 0.24, e2)
		out["lean_deg"] = lerpf(-7.0, 16.0, e2)
		out["crouch"] = lerpf(0.09, 0.01, e2)
		out["shift"] = lerpf(-0.05, 0.11, e2)
		out["lunge"] = lerpf(-0.04, 0.20, e2)
		out["shield_drive"] = lerpf(BASH_PULL, 1.0, e2)
	else:
		var e3: float = _ease_in_out_cubic((k - BASH_PUNCH) / (1.0 - BASH_PUNCH))
		out["arm"] = BASH_HIT_ARM.lerp(Rig.STANCE_RIGHT_ARM, e3)
		out["fore"] = BASH_HIT_FORE.lerp(Rig.STANCE_RIGHT_FORE, e3)
		out["arm_l"] = BASH_PUSH_ARM.lerp(Rig.STANCE_LEFT_ARM, e3)
		out["fore_l"] = BASH_PUSH_FORE.lerp(Rig.STANCE_LEFT_FORE, e3)
		out["twist"] = lerpf(0.24, 0.0, e3)
		out["lean_deg"] = lerpf(16.0, 0.0, e3)
		out["crouch"] = lerpf(0.01, 0.0, e3)
		out["shift"] = lerpf(0.11, 0.0, e3)
		out["lunge"] = lerpf(0.20, 0.0, e3)
		out["shield_drive"] = lerpf(1.0, 0.0, e3)
	return out


## Round 32 — the three beats of the whirlwind, read straight from the clock.
## The return leg folds the stop pose back into the legionary stance so the frame
## where the state flips to `idle` has nothing left to blend.
func _special_pose(kind: String, state_t: float) -> Dictionary:
	var tab: Dictionary = SPECIAL_POSES.get(kind, SPECIAL_POSES["whirl"])
	var rest := {"arm": Rig.STANCE_RIGHT_ARM, "fore": Rig.STANCE_RIGHT_FORE,
		"twist": 0.0, "lean": 0.0, "lunge": 0.0, "crouch": 0.0, "shift": 0.0,
		"shield": 0.0, "grip": 1.0,
		"arm_l": Rig.STANCE_LEFT_ARM, "fore_l": Rig.STANCE_LEFT_FORE,
		"board": Vector3.ZERO, "board_yaw": 0.0, "board_pitch": 0.0,
		"board_follow": 0.0}
	# Round 35: у каждого вида спецудара свой таймлайн (заряд / удар / выход),
	# и контроллер считает урон по ТЕМ ЖЕ числам из Arsenal — картинка и урон
	# не могут разойтись.
	var tl: Dictionary = ArsenalData.special_timeline(kind)
	var charge_t: float = maxf(0.01, float(tl["charge"]))
	var strike_t: float = maxf(0.01, float(tl["strike"]))
	var recover_t: float = maxf(0.01, float(tl["recover"]))
	if kind == "spearwall":
		return _spearwall_pose(state_t)
	if state_t < charge_t:
		var e: float = _ease_out_back(clampf(state_t / charge_t, 0.0, 1.0), 1.55)
		return _mix_pose(rest, tab["charge"], e)
	var t2: float = state_t - charge_t
	if t2 < strike_t:
		var e2: float = _ease_out_quint(clampf(t2 / strike_t, 0.0, 1.0))
		return _mix_pose(tab["charge"], tab["sweep"], e2)
	var t3: float = clampf((t2 - strike_t) / recover_t, 0.0, 1.0)
	if t3 < 0.42:
		# the landing: heavy, fast, knees take it
		return _mix_pose(tab["sweep"], tab["stop"], _ease_out_cubic(t3 / 0.42))
	# the walk home: everything that is left of the pose drains into the stance
	return _mix_pose(tab["stop"], rest, _ease_in_out_cubic((t3 - 0.42) / 0.58))


## Round 37 — «Стена копий» качает руку ШЕСТЬ раз за удар, а не висит в одном
## выпаде. Локальная фаза каждого выпада считается из той же таблицы, что и
## урон (`Arsenal.wall_beats`), поэтому остриё уходит вперёд ровно в тот кадр,
## когда контроллер ставит цифру.
func _spearwall_pose(state_t: float) -> Dictionary:
	var tab: Dictionary = SPECIAL_POSES["spearwall"]
	var tl: Dictionary = ArsenalData.special_timeline("spearwall")
	var charge_t: float = maxf(0.01, float(tl["charge"]))
	var strike_t: float = maxf(0.01, float(tl["strike"]))
	var recover_t: float = maxf(0.01, float(tl["recover"]))
	var thrusts: int = maxi(2, int(ArsenalData.special_profile("spear_wall").get("thrusts", 6)))
	var beat: float = strike_t / float(thrusts)
	# k: −1 — древко отведено, +1 — полный выпад
	var k: float = -1.0
	if state_t < charge_t:
		k = -clampf(state_t / charge_t, 0.0, 1.0)
	elif state_t < charge_t + strike_t:
		var t: float = state_t - charge_t
		var idx: int = clampi(int(t / maxf(0.001, beat)), 0, thrusts - 1)
		var local: float = clampf((t - beat * float(idx)) / maxf(0.001, beat), 0.0, 1.0)
		# 0…0.45 — выпад, 0.45…1.0 — возврат к отведённому древку
		k = 1.0 - 2.0 * clampf((local - 0.45) / 0.55, 0.0, 1.0)
		if local <= 0.45:
			k = _ease_out_quint(local / 0.45)
	else:
		k = -1.0
	var mix: float = clampf((k + 1.0) * 0.5, 0.0, 1.0)
	var pose: Dictionary = _mix_pose(tab["charge"], tab["sweep"], mix)
	if state_t >= charge_t + strike_t:
		var t3: float = clampf((state_t - charge_t - strike_t) / recover_t, 0.0, 1.0)
		pose = _mix_pose(pose, tab["stop"], _ease_out_cubic(t3))
	return pose


## Blend two pose dictionaries. Only the keys the tables share are mixed, so a
## pose can carry `grip` (the wrist) and a plain stance entry cannot.
func _mix_pose(p: Dictionary, q: Dictionary, k: float) -> Dictionary:
	var kk: float = clampf(k, 0.0, 1.0)
	var out: Dictionary = {}
	out["arm"] = (p["arm"] as Vector3).lerp(q["arm"], kk)
	out["fore"] = (p["fore"] as Vector3).lerp(q["fore"], kk)
	for key in ["twist", "lean", "lunge", "crouch", "shift", "shield"]:
		out[key] = lerpf(float(p.get(key, 0.0)), float(q.get(key, 0.0)), kk)
	out["lean_deg"] = rad_to_deg(float(out["lean"]))
	out["grip"] = lerpf(float(p.get("grip", 1.0)), float(q.get("grip", 1.0)), kk)
	# Round 34: доска переезжает между позами теми же кривыми, что и всё тело
	if p.has("arm_l") and q.has("arm_l"):
		out["arm_l"] = (p["arm_l"] as Vector3).lerp(q["arm_l"], kk)
		out["fore_l"] = ((p.get("fore_l", Rig.STANCE_LEFT_FORE)) as Vector3).lerp(
			(q.get("fore_l", Rig.STANCE_LEFT_FORE)) as Vector3, kk)
		out["board"] = ((p.get("board", Vector3.ZERO)) as Vector3).lerp(
			(q.get("board", Vector3.ZERO)) as Vector3, kk)
		out["board_yaw"] = lerpf(float(p.get("board_yaw", 0.0)), float(q.get("board_yaw", 0.0)), kk)
		out["board_pitch"] = lerpf(float(p.get("board_pitch", 0.0)), float(q.get("board_pitch", 0.0)), kk)
		out["board_follow"] = lerpf(float(p.get("board_follow", 0.0)), float(q.get("board_follow", 0.0)), kk)
	return out


## The body of an ability: stance → coil (0..0.34) → release (0.34..0.62) →
## settle back to guard. Unlike a weapon blow the effect has already fired, so
## the coil is short and the release is the readable part.
func _cast_pose(kind: String, k: float) -> Dictionary:
	var pose: Dictionary = CAST_POSES.get(kind, CAST_POSES["shove"])
	var wind: Dictionary = pose["wind"]
	var hit: Dictionary = pose["hit"]
	var out: Dictionary = {}
	var wa: Vector3 = wind["arm"]
	var wf: Vector3 = wind["fore"]
	var ha: Vector3 = hit["arm"]
	var hf: Vector3 = hit["fore"]
	var wt: float = float(wind["twist"])
	var ht: float = float(hit["twist"])
	var wd: float = float(wind.get("drive", 0.0))
	var hd: float = float(hit.get("drive", 0.0))
	if k < 0.34:
		var e: float = _ease_out_cubic(k / 0.34)
		out["arm"] = Rig.STANCE_RIGHT_ARM.lerp(wa, e)
		out["fore"] = Rig.STANCE_RIGHT_FORE.lerp(wf, e)
		out["twist"] = lerpf(0.0, wt, e)
		out["lean_deg"] = rad_to_deg(float(wind["lean"])) * e
		out["lunge"] = 0.0
		out["crouch"] = float(wind["crouch"]) * e
		out["shift"] = float(wind["shift"]) * e
		out["shield"] = float(wind["shield"]) * e
		out["shield_drive"] = wd * e
	elif k < 0.62:
		var e2: float = _ease_out_quint((k - 0.34) / 0.28)
		out["arm"] = wa.lerp(ha, e2)
		out["fore"] = wf.lerp(hf, e2)
		out["twist"] = lerpf(wt, ht, e2)
		out["lean_deg"] = lerpf(rad_to_deg(float(wind["lean"])), rad_to_deg(float(hit["lean"])), e2)
		out["lunge"] = 0.06 * e2
		out["crouch"] = lerpf(float(wind["crouch"]), float(hit["crouch"]), e2)
		out["shift"] = lerpf(float(wind["shift"]), float(hit["shift"]), e2)
		out["shield"] = lerpf(float(wind["shield"]), float(hit["shield"]), e2)
		out["shield_drive"] = lerpf(wd, hd, e2)
	else:
		var e3: float = _ease_out_cubic((k - 0.62) / 0.38)
		out["arm"] = ha.lerp(Rig.STANCE_RIGHT_ARM, e3)
		out["fore"] = hf.lerp(Rig.STANCE_RIGHT_FORE, e3)
		out["twist"] = lerpf(ht, 0.0, e3)
		out["lean_deg"] = rad_to_deg(float(hit["lean"])) * (1.0 - e3)
		out["lunge"] = 0.06 * (1.0 - e3)
		out["crouch"] = float(hit["crouch"]) * (1.0 - e3)
		out["shift"] = float(hit["shift"]) * (1.0 - e3)
		out["shield"] = float(hit["shield"]) * (1.0 - e3)
		out["shield_drive"] = hd * (1.0 - e3)
	return out


## Which table entry drives the current blow: the chain's third hit is the
## finisher, everything else follows the weapon class.
func _pose_for(combo: int) -> Dictionary:
	if combo >= 3:
		# третий удар — всегда «финишер» класса движения, но оружие может
		# прислать свой: тогда он и решает
		if profile.has("finisher"):
			return profile["finisher"]
		return FINISHERS.get(pattern, FINISHERS["slash"])
	if WEAPON_POSES.has(weapon_id):
		return WEAPON_POSES[weapon_id]
	if profile.has("poses"):
		return profile["poses"]
	return PATTERNS.get(pattern, PATTERNS["slash"])


## Mirrors a pose across the body's centre line: the reverse cut is the same
## mechanics thrown the other way, which is what makes the chain read.
static func _mirror_pose(src: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var a: Vector3 = src["arm"]
	var f: Vector3 = src["fore"]
	out["arm"] = Vector3(a.x, -a.y, -a.z)
	out["fore"] = Vector3(f.x, -f.y, -f.z)
	out["twist"] = -float(src["twist"])
	out["lean"] = float(src.get("lean", 0.0))
	out["lunge"] = float(src.get("lunge", 0.0))
	out["crouch"] = float(src.get("crouch", 0.08))
	out["shift"] = -float(src.get("shift", -0.04))
	out["shield"] = float(src.get("shield", 0.3))
	# Round 35: вторая рука зеркалится вместе с корпусом — иначе на обратном
	# ударе двуручный хват остался бы на прежней стороне и древко бы вывернулось.
	if src.has("arm_l"):
		var la: Vector3 = src["arm_l"]
		out["arm_l"] = Vector3(la.x, -la.y, -la.z)
		var lf: Vector3 = src.get("fore_l", Rig.STANCE_LEFT_FORE)
		out["fore_l"] = Vector3(lf.x, -lf.y, -lf.z)
	if src.has("board"):
		var bd: Vector3 = src["board"]
		out["board"] = Vector3(-bd.x, bd.y, bd.z)
		out["board_yaw"] = -float(src.get("board_yaw", 0.0))
		out["board_pitch"] = float(src.get("board_pitch", 0.0))
		out["board_follow"] = float(src.get("board_follow", 0.0))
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
		seg.rotation.z = sin(t * 1.7 + float(i) * 0.9 + _sway_phase) * 0.03 + _ang_vel * 0.04
		i += 1

	# Crest: plumes lag behind the head and flick on hits / hard turns.
	i = 0
	while i < _crest_segs.size():
		var spr2: Spring = _crest[i]
		# the crest is the last thing to react: it lags the breath and the sway
		spr2.target = -_lean.value * 0.55 - _ang_vel * 0.05 + _breath_val * 0.05 \
			+ _sway_val * 0.03
		if berserk:
			spr2.target += sin(t * 30.0 + float(i)) * 0.05
		if _crest_segs[i] != null:
			var cseg: Node3D = _crest_segs[i]
			cseg.rotation.x = spr2.step(delta)
			cseg.rotation.z = sin(t * 2.6 + float(i) * 0.6 + _stance_phase) * 0.02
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


## The strike's curve: 90 % of the arc in the first half of the explode window,
## which is what makes the blow look instantaneous rather than pushed.
static func _ease_out_quint(x: float) -> float:
	var f := 1.0 - clampf(x, 0.0, 1.0)
	return 1.0 - f * f * f * f * f
