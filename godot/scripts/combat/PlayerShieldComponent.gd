class_name PlayerShieldComponent
extends Node
## The player's scutum: block, the two-tenths-of-a-second perfect parry, the
## shield charge that ploughs through unparryable attacks, and the counter that
## can be spent on a thrown shield.

signal parry_window_opened()
signal parry_window_closed()
signal parried(attacker: Node)
signal block_broken(attacker: Node)
signal charge_changed(charged: bool)

const PARRY_WINDOW := 0.2
const PARRY_COOLDOWN := 0.45
const CHARGE_TIME := 4.0

var fighter: Node3D = null
var blocking: bool = false
var parry_t: float = 0.0
var cooldown_t: float = 0.0
var stamina: float = 100.0
var charge_t: float = 0.0
var is_shield_charging: bool = false


func _ready() -> void:
	fighter = get_parent() as Node3D


func _process(delta: float) -> void:
	if cooldown_t > 0.0:
		cooldown_t = maxf(0.0, cooldown_t - delta)
	if parry_t > 0.0:
		parry_t = maxf(0.0, parry_t - delta)
		if parry_t <= 0.0:
			parry_window_closed.emit()
	if charge_t > 0.0:
		charge_t = maxf(0.0, charge_t - delta)
		if charge_t <= 0.0:
			charge_changed.emit(false)


## Player pressed the block button: always blocks, and opens the parry window
## when the cooldown allows it.
func start_block() -> bool:
	blocking = true
	if cooldown_t > 0.0:
		return false
	parry_t = PARRY_WINDOW
	cooldown_t = PARRY_COOLDOWN
	parry_window_opened.emit()
	return true


func stop_block() -> void:
	blocking = false
	parry_t = 0.0


func parry_active() -> bool:
	return blocking and parry_t > 0.0


func is_charged() -> bool:
	return charge_t > 0.0


## A hit is arriving. Returns "parry", "block", "break" or "hit".
func resolve_hit(attacker: Node, attack: AttackData) -> String:
	if is_shield_charging:
		# sprinting with the shield up ploughs straight through anything
		if attacker != null and attacker.has_method("on_parried"):
			attacker.on_parried(attack)
		return "parry"
	if attack != null and not attack.is_parryable():
		if blocking:
			block_broken.emit(attacker)
			stop_block()
			return "break"
		return "hit"
	if parry_active():
		charge_t = CHARGE_TIME
		charge_changed.emit(true)
		parried.emit(attacker)
		if attacker != null and attacker.has_method("on_parried"):
			attacker.on_parried(attack)
		return "parry"
	if blocking:
		return "block"
	return "hit"


func consume_charge() -> void:
	charge_t = 0.0
	charge_changed.emit(false)


func set_charging(value: bool) -> void:
	is_shield_charging = value
