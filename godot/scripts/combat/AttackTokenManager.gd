class_name AttackTokenManager
extends Node
## Global attack-token pool (autoload `Tokens`).
##
## Only N enemies may wind up at the same time, so a pack never turns into an
## unreadable wall of telegraphs. An enemy asks for a token before WINDUP and
## gives it back on RECOVERY or when staggered; the pool is also swept every
## frame so a dead or freed enemy can never leak a token.

signal token_granted(enemy: Node)
signal token_released(enemy: Node)
signal pool_changed(used: int, total: int)

## Round 51: ближний бой читается, когда на игрока идут не больше двух. Три
## одновременных замаха превращали стойку в стену телеграфов, из которой
## невозможно выбрать, от чего уходить; двое оставляют место для парирования и
## обхода. Это же число читает смоук-тест под именем `max_active_attackers`.
const MAX_ACTIVE_ATTACKERS := 2
@export var max_tokens: int = MAX_ACTIVE_ATTACKERS

var _held: Array[Node] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	# drop tokens held by freed/finished enemies
	var i := 0
	while i < _held.size():
		var enemy: Node = _held[i]
		if enemy == null or not is_instance_valid(enemy):
			_held.remove_at(i)
			continue
		i += 1


func used() -> int:
	return _held.size()


func available() -> int:
	return maxi(0, max_tokens - used())


func has_token(enemy: Node) -> bool:
	return _held.has(enemy)


## Grants a token if the pool has room and the enemy does not already hold one.
func request_token(enemy: Node) -> bool:
	if enemy == null:
		return false
	if _held.has(enemy):
		return true
	_sweep()
	if _held.size() >= max_tokens:
		return false
	_held.append(enemy)
	pool_changed.emit(used(), max_tokens)
	token_granted.emit(enemy)
	return true


func release_token(enemy: Node) -> void:
	if enemy == null:
		return
	var idx := _held.find(enemy)
	if idx < 0:
		return
	_held.remove_at(idx)
	pool_changed.emit(used(), max_tokens)
	token_released.emit(enemy)


func reset_pool() -> void:
	_held.clear()
	pool_changed.emit(0, max_tokens)


func set_max_tokens(value: int) -> void:
	max_tokens = maxi(1, value)
	_sweep()
	pool_changed.emit(used(), max_tokens)


func _sweep() -> void:
	var i := 0
	while i < _held.size():
		var e: Node = _held[i]
		if e == null or not is_instance_valid(e):
			_held.remove_at(i)
			continue
		i += 1


# Token holder is also reachable as a plain Node from tests / tools.
func holders() -> Array:
	return _held.duplicate()
