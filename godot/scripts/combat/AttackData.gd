class_name AttackData
extends Resource
## Configuration for one enemy attack — the whole "tell" of the fight.
##
## Every enemy attack is a Resource, so designers can add a new move without
## touching code. The telegraph component reads these numbers, the ground zone
## is drawn in the attack colour, and the player's shield decides whether the
## move can be parried at all.

enum AttackType {
	PARRYABLE,    ## emerald #1CFF85 — step in and parry it
	UNPARRYABLE,  ## crimson #FF2A00 — a crush: dodge with Shift or take it on the shield charge
}

enum ShapeType {
	CONE,    ## radial sector in front of the attacker
	STRIP,   ## rectangle in front of the attacker (lunge / thrust)
	CIRCLE,  ## full circle around the attacker (slam)
}

## Emerald and crimson from the brief: reach for green, run from red.
const PARRYABLE_COLOR := Color(0.11, 1.0, 0.52)
const UNPARRYABLE_COLOR := Color(1.0, 0.165, 0.0)
## How far before the active window a parry still counts (seconds).
const PARRY_GRACE := 0.15

@export var attack_type: AttackType = AttackType.PARRYABLE
@export var shape_type: ShapeType = ShapeType.CONE
## Total wind-up before the blow lands.
@export var windup_duration: float = 0.75
## Last part of the wind-up during which the attacker stops turning: the
## direction is committed, so sidestepping is a real answer.
@export var lock_on_time: float = 0.25
## Window in which the attack deals damage.
@export var active_duration: float = 0.2
## After the blow: no token, no movement, punishable.
@export var recovery_duration: float = 0.6
@export var damage: float = 16.0
@export var stagger_damage: float = 20.0
@export var shape_radius: float = 2.6
@export var shape_angle_deg: float = 90.0
@export var shape_length: float = 3.0
@export var shape_width: float = 1.5
@export var knockback: float = 3.0
## Text used for the floating tag above the attacker ("ТЯЖЁЛЫЙ ЗАМАХ").
@export var title_ru: String = ""


func is_parryable() -> bool:
	return attack_type == AttackType.PARRYABLE


func color() -> Color:
	return PARRYABLE_COLOR if attack_type == AttackType.PARRYABLE else UNPARRYABLE_COLOR


## Radius of the ground decal quad that must cover the whole shape.
func footprint() -> float:
	match shape_type:
		ShapeType.STRIP:
			return maxf(shape_length, shape_width)
		_:
			return shape_radius


func total_time() -> float:
	return windup_duration + active_duration + recovery_duration


## Round 47 — замах делится на две фазы, которые видит игрок:
##   WINDUP        — приглушённый телеграф, «готовься»;
##   PARRY_WINDOW  — последние PARRY_GRACE секунды, «жми ПКМ сейчас».
## Начало окна считается здесь, чтобы индикатор, звук и правило парирования
## не разъехались ни на кадр.
func parry_window_start() -> float:
	return maxf(0.0, windup_duration - PARRY_GRACE)


## True while the attack can be parried: the active window plus PARRY_GRACE.
func parry_window_open(elapsed: float) -> bool:
	return elapsed >= parry_window_start() and elapsed <= windup_duration + active_duration


func duplicate_for(damage_mult: float) -> AttackData:
	var copy: AttackData = duplicate(true) as AttackData
	copy.damage = damage * damage_mult
	copy.stagger_damage = stagger_damage * damage_mult
	return copy
