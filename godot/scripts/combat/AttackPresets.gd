class_name AttackPresets
extends RefCounted
## Factory for the standard AttackData resources.
##
## Keeping the presets in code means the numbers live in one typed place and the
## smoke test can build them without shipping .tres files; a designer can still
## drop an AttackData .tres next to them and pass it to begin() instead.

const AttackData = preload("res://scripts/combat/AttackData.gd")


## Light poke: parryable, fast, mostly a threat to keep you honest.
static func light(windup: float = 0.55, damage: float = 12.0) -> AttackData:
	var a := AttackData.new()
	a.attack_type = AttackData.AttackType.PARRYABLE
	a.shape_type = AttackData.ShapeType.CONE
	a.windup_duration = windup
	a.lock_on_time = 0.22
	a.active_duration = 0.16
	a.recovery_duration = 0.5
	a.damage = damage
	a.stagger_damage = 14.0
	a.shape_radius = 2.5
	a.shape_angle_deg = 95.0
	a.title_ru = "ЗАМАХ"
	return a


## Heavy overhead: unparryable, slow, big stagger — must be dodged or charged.
static func heavy(windup: float = 0.95, damage: float = 24.0) -> AttackData:
	var a := AttackData.new()
	a.attack_type = AttackData.AttackType.UNPARRYABLE
	a.shape_type = AttackData.ShapeType.STRIP
	a.windup_duration = windup
	a.lock_on_time = 0.3
	a.active_duration = 0.22
	a.recovery_duration = 0.75
	a.damage = damage
	a.stagger_damage = 26.0
	a.shape_length = 3.4
	a.shape_width = 1.7
	a.knockback = 5.0
	a.title_ru = "ТЯЖЁЛЫЙ УДАР"
	return a


## Boss slam: unparryable radial shock, warns the whole ring of sand.
static func slam(windup: float = 1.25, damage: float = 30.0) -> AttackData:
	var a := AttackData.new()
	a.attack_type = AttackData.AttackType.UNPARRYABLE
	a.shape_type = AttackData.ShapeType.CIRCLE
	a.windup_duration = windup
	a.lock_on_time = 0.4
	a.active_duration = 0.24
	a.recovery_duration = 0.9
	a.damage = damage
	a.stagger_damage = 34.0
	a.shape_radius = 4.6
	a.knockback = 8.0
	a.title_ru = "СОКРУШАЮЩИЙ УДАР"
	return a


## Pick a preset from a fighter's stats and parryability roll.
static func for_enemy(parryable: bool, windup: float, damage: float, boss: bool) -> AttackData:
	if boss:
		return slam(maxf(windup, 1.1), damage * 1.2)
	if parryable:
		return light(windup, damage)
	return heavy(windup, damage)
