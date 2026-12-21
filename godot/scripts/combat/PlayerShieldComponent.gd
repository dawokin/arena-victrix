class_name PlayerShieldComponent
extends Node
## The player's scutum: block, the two-tenths-of-a-second perfect parry, the
## shield charge that ploughs through unparryable attacks, and the counter that
## can be spent on a thrown shield.

signal parry_window_opened()
signal parry_window_closed()
signal parried(attacker: Node)
## Round 32: the board went up (a tap, not a hold) and came back down on its own.
signal shield_raised()
signal shield_lowered()
## A blow landed on the board: carries the attack's weight for the recoil.
signal shield_hit(attacker: Node, strength: float)
signal block_broken(attacker: Node)
signal charge_changed(charged: bool)
## Fired instead of `block_broken` while «Холодная ярость» holds the line.
signal thorns_held(attacker: Node)

## Round 32 — the tap block. Right mouse no longer holds the scutum up for as
## long as the button is down: it throws the board out for a third of a second
## and takes it back, and the button cannot be spammed.
##   RAISE_TIME 0.40  the window itself (0.35–0.45); the board is down after it
##   RECOVER_TIME 0.62 the arm needs to cock again (0.55–0.70)
const RAISE_TIME := 0.40
const RECOVER_TIME := 0.62
const PARRY_WINDOW := 0.2
const PARRY_COOLDOWN := 0.62
const CHARGE_TIME := 4.0

var fighter: Node3D = null
var blocking: bool = false
var parry_t: float = 0.0
var cooldown_t: float = 0.0
## Seconds of the raise still to run; the block ends when it hits zero.
var raise_t: float = 0.0
var stamina: float = 100.0
var charge_t: float = 0.0
var is_shield_charging: bool = false


func _ready() -> void:
	fighter = get_parent() as Node3D


func _process(delta: float) -> void:
	if cooldown_t > 0.0:
		cooldown_t = maxf(0.0, cooldown_t - delta)
	if blocking:
		# round 32: the window is a timer, not a button. Holding the mouse down
		# no longer keeps the shield up — the board drops on its own schedule and
		# the next tap has to wait for the arm.
		raise_t = maxf(0.0, raise_t - delta)
		if raise_t <= 0.0:
			lower()
	if parry_t > 0.0:
		parry_t = maxf(0.0, parry_t - delta)
		if parry_t <= 0.0:
			parry_window_closed.emit()
	if charge_t > 0.0:
		charge_t = maxf(0.0, charge_t - delta)
		if charge_t <= 0.0:
			charge_changed.emit(false)


## Round 32: the tap. Raises the board for `RAISE_TIME`, opens the perfect-parry
## sub-window for the first `PARRY_WINDOW`, and refuses outright while the arm is
## still recovering. Returns true when the board actually went up.
func start_block() -> bool:
	if blocking or cooldown_t > 0.0:
		return false
	blocking = true
	raise_t = RAISE_TIME
	cooldown_t = RECOVER_TIME
	parry_t = PARRY_WINDOW
	parry_window_opened.emit()
	shield_raised.emit()
	return true


## The board comes down: by the timer, by a broken guard, or by death.
func lower() -> void:
	if not blocking and raise_t <= 0.0:
		return
	blocking = false
	parry_t = 0.0
	raise_t = 0.0
	shield_lowered.emit()


func stop_block() -> void:
	lower()


## 0..1 for the HUD: how much of the raise is left, and how much of the cooldown.
func raise_fraction() -> float:
	return clampf(raise_t / RAISE_TIME, 0.0, 1.0)


func cooldown_fraction() -> float:
	return clampf(cooldown_t / RECOVER_TIME, 0.0, 1.0)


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
			# «Холодная ярость»: a berserk gladiator does not lose his guard to a
			# crush — he swallows it and answers with the thorns
			if _cold_fury():
				thorns_held.emit(attacker)
				return "block"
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
		# round 32: the board rings back from the blow — the controller turns this
		# into 8 cm of recoil, sparks at the contact point and a metal clang
		var weight: float = 1.0
		if attack != null:
			weight = clampf(1.0 - float(attack.damage) / 40.0, 0.25, 1.4)
		shield_hit.emit(attacker, weight)
		return "block"
	return "hit"


## The talent only exists for the player, so the component asks the save file
## for it and keeps the fighter's own berserk clock.
func _cold_fury() -> bool:
	if fighter == null or not is_instance_valid(fighter):
		return false
	if not Save.has_talent("berserk_thorns"):
		return false
	return float(fighter.get("berserk_t")) > 0.0


func consume_charge() -> void:
	charge_t = 0.0
	charge_changed.emit(false)


func set_charging(value: bool) -> void:
	is_shield_charging = value
