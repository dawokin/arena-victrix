class_name EnemyTelegraphComponent
extends Node3D
## Attack telegraph + attack state machine for one fighter.
##
## FSM: IDLE → WINDUP → LOCKED_ON → ACTIVE → RECOVERY, with STAGGERED as the
## interrupt. The component owns the timing (the fighter's own wind-up timer is
## disabled while `telegraph_driven` is set), paints the ground zone in the
## attack colour, flashes the weapon, holds an attack token and reports every
## transition as a signal.
##
## The caster only needs three small hooks: `execute_telegraph_attack()`,
## `telegraph_state(name)` and `on_parried()`.

signal telegraph_started(attack: AttackData)
signal attack_locked(attack: AttackData)
signal attack_executed(attack: AttackData)
signal attack_recovered(attack: AttackData)
signal parried(attack: AttackData)
## Round 47 — открылось окно парирования (последние PARRY_GRACE секунды замаха
## зелёной атаки). На двух нижних уровнях сложности это ещё и вспышка-подсказка.
signal parry_window_opened(attack: AttackData)

enum State { IDLE, WINDUP, LOCKED_ON, ACTIVE, RECOVERY, STAGGERED }

var state: State = State.IDLE
var attack: AttackData = null
var elapsed: float = 0.0
var caster: Node3D = null
## Ground tell: a procedural arc sector / thrust spike / slam ring (AttackTelegraph).
var telegraph: AttackTelegraph = null
var glint: MeshInstance3D = null
var tokens: AttackTokenManager = null

var _glint_mat: StandardMaterial3D = null


## The painted sector, kept under the old name so callers can still ask
## `zone.visible` without knowing how the tell is drawn.
var zone: MeshInstance3D:
	get:
		return telegraph.zone if telegraph != null else null
var _token_held: bool = false
const FxLib := preload("res://scripts/game/Fx.gd")

var _locked_emitted: bool = false
var _executed_emitted: bool = false
var _pulse: float = 0.0
## Round 47 — две фазы зелёного замаха. `parry_window` истинно только внутри
## окна, `parry_hint` включает вспышку-подсказку (нижние уровни сложности).
var parry_window: bool = false
var parry_hint: bool = true
var _parry_window_emitted: bool = false
var _hint_t: float = 0.0
const HINT_TIME := 0.34


func _ready() -> void:
	caster = get_parent() as Node3D
	tokens = get_node_or_null("/root/Tokens") as AttackTokenManager
	_build_zone()
	_build_glint()
	set_process(false)


func _build_zone() -> void:
	telegraph = AttackTelegraph.new()
	telegraph.name = "AttackTelegraph"
	add_child(telegraph)


func _build_glint() -> void:
	glint = MeshInstance3D.new()
	glint.name = "WeaponGlint"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.95, 0.95)
	glint.mesh = quad
	_glint_mat = StandardMaterial3D.new()
	_glint_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glint_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glint_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glint_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_glint_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	# a radial alpha ramp: a flat white quad reads as a hard screen-space square
	_glint_mat.albedo_texture = FxLib.soft_dot()
	glint.material_override = _glint_mat
	glint.position = Vector3(0.0, 1.35, -0.55)
	glint.visible = false
	add_child(glint)


# ------------------------------------------------------------------ public

func is_busy() -> bool:
	return state != State.IDLE and state != State.STAGGERED


func accepts_parry() -> bool:
	if attack == null or not _caster_alive():
		return false
	if state != State.WINDUP and state != State.LOCKED_ON and state != State.ACTIVE:
		return false
	if not attack.is_parryable():
		return false
	return attack.parry_window_open(elapsed)


## Starts a new attack. Returns false when a token is unavailable or busy.
func begin(data: AttackData) -> bool:
	if data == null or is_busy():
		return false
	# Round 42 — у мёртвого носителя не бывает замаха. Проверка стоит ДО токена,
	# иначе труп держал бы слот атаки до конца волны.
	if not _caster_alive():
		return false
	if tokens != null and not tokens.request_token(caster):
		return false
	_token_held = tokens != null
	attack = data
	elapsed = 0.0
	_locked_emitted = false
	_executed_emitted = false
	_parry_window_emitted = false
	parry_window = false
	_hint_t = 0.0
	state = State.WINDUP
	set_process(true)
	telegraph.configure(data)
	_show_zone(true)
	_glint_visible(true)
	_caster_state("windup")
	telegraph_started.emit(data)
	return true


## Interrupt: parry landed. Only legal inside the parry window of a parryable move.
func parry() -> bool:
	if not _caster_alive():
		return false
	if not accepts_parry():
		return false
	var data: AttackData = attack
	_enter_staggered()
	parried.emit(data)
	if caster != null and caster.has_method("on_parried"):
		caster.on_parried(data)
	return true


## Hard interrupt from stagger damage / thrown bodies / AoE.
func interrupt() -> void:
	if state == State.IDLE:
		return
	_enter_staggered()


func _enter_staggered() -> void:
	state = State.STAGGERED
	elapsed = 0.0
	parry_window = false
	_hint_t = 0.0
	if telegraph != null:
		telegraph.hide_zone()
	_glint_visible(false)
	_release_token()
	_caster_lock(false)
	_caster_state("stagger")
	set_process(false)


## Round 42 — жёсткое выключение на смерти носителя. В отличие от `cancel()`
## гасит и `set_process`, и сам слот атаки, и наземный индикатор, поэтому
## отложенный удар не может доехать до игрока уже после смерти врага.
func shutdown() -> void:
	state = State.IDLE
	elapsed = 0.0
	attack = null
	_locked_emitted = false
	_executed_emitted = false
	_parry_window_emitted = false
	parry_window = false
	_hint_t = 0.0
	if telegraph != null:
		telegraph.hide_zone()
	if glint != null:
		glint.visible = false
	_release_token()
	_caster_lock(false)
	set_process(false)


## Round 42 — жив ли носитель. Через `combat_active()`, чтобы мёртвый (или
## добитый в нуль) враг не мог ни начать удар, ни отдать парирование.
func _caster_alive() -> bool:
	if caster == null or not is_instance_valid(caster):
		return false
	if caster.has_method("combat_active"):
		return bool(caster.combat_active())
	return true


func cancel() -> void:
	if state == State.IDLE:
		return
	state = State.IDLE
	elapsed = 0.0
	attack = null
	_parry_window_emitted = false
	parry_window = false
	_hint_t = 0.0
	if telegraph != null:
		telegraph.hide_zone()
	_glint_visible(false)
	_release_token()
	_caster_lock(false)
	set_process(false)


# -------------------------------------------------------------------- tick

func _process(delta: float) -> void:
	# Round 42 — каждый кадр телеграфа начинается с вопроса «а носитель жив?».
	# Это и есть тот единственный рубеж, из-за которого раньше труп бил.
	if not _caster_alive():
		shutdown()
		return
	if attack == null:
		set_process(false)
		return
	_sync_glint()
	elapsed += delta
	_pulse += delta * 6.0
	if _hint_t > 0.0:
		_hint_t = maxf(0.0, _hint_t - delta)
	_update_parry_window()
	match state:
		State.WINDUP:
			var p: float = clampf(elapsed / maxf(0.01, attack.windup_duration), 0.0, 1.0)
			_push_zone(p)
			_glint_pulse(elapsed / maxf(0.01, attack.windup_duration))
			if elapsed >= attack.windup_duration - attack.lock_on_time:
				state = State.LOCKED_ON
				_locked_emitted = true
				_caster_lock(true)
				attack_locked.emit(attack)
		State.LOCKED_ON:
			_push_zone(clampf(elapsed / maxf(0.01, attack.windup_duration), 0.0, 1.0))
			_glint_pulse(elapsed / maxf(0.01, attack.windup_duration))
			if elapsed >= attack.windup_duration:
				_go_active()
		State.ACTIVE:
			_push_zone(1.0)
			if elapsed >= attack.windup_duration + attack.active_duration:
				_go_recovery()
		State.RECOVERY:
			if elapsed >= attack.total_time():
				state = State.IDLE
				attack = null
				_caster_state("idle")
				set_process(false)
		_:
			set_process(false)


## Round 47 — фаза PARRY_WINDOW. Событие отдаётся один раз на замах; на нижних
## уровнях сложности вместе с ним приходит вспышка настила, свечение оружия и
## короткий металлический акцент, чтобы новичок считывал момент, а не «весь замах».
func _update_parry_window() -> void:
	if attack == null:
		parry_window = false
		return
	var open_now: bool = attack.is_parryable() and attack.parry_window_open(elapsed)
	parry_window = open_now
	if not open_now or _parry_window_emitted:
		return
	_parry_window_emitted = true
	parry_window_opened.emit(attack)
	if not parry_hint:
		return
	_hint_t = HINT_TIME
	if telegraph != null:
		telegraph.flash_hint(1.0)
	if caster != null and is_instance_valid(caster):
		SFXManager.play_at("shield_block", caster.position + Vector3(0.0, 1.3, 0.0), -13.0, 1.28)


## Включает или выключает вспышку-подсказку (по уровню сложности).
func set_parry_hint(value: bool) -> void:
	parry_hint = value


## Открыто ли окно парирования прямо сейчас.
func in_parry_window() -> bool:
	return parry_window


func _go_active() -> void:
	if not _caster_alive():
		shutdown()
		return
	state = State.ACTIVE
	if not _executed_emitted:
		_executed_emitted = true
		attack_executed.emit(attack)
	if caster != null and caster.has_method("execute_telegraph_attack"):
		caster.execute_telegraph_attack()
	_caster_state("strike")
	telegraph.strike()
	_glint_visible(false)


func _go_recovery() -> void:
	state = State.RECOVERY
	_show_zone(false)
	_release_token()
	_caster_lock(false)
	_caster_state("recover")
	attack_recovered.emit(attack)


# ------------------------------------------------------------------ visuals

func _show_zone(value: bool) -> void:
	if telegraph == null:
		return
	if value:
		telegraph.windup()
	else:
		telegraph.fade_out()


## Wind-up progress 0..1: the tell ramps from a faint hint to a bright edge.
func _push_zone(progress: float) -> void:
	if telegraph == null or attack == null:
		return
	telegraph.set_progress(progress)


func _glint_visible(value: bool) -> void:
	if glint != null:
		_sync_glint()
		glint.visible = value
		_glint_pulse(0.0)


## The glint hangs over the weapon *behind* the fighter's shoulder, so its
## offset has to follow the facing — otherwise it drifts to world -Z.
func _sync_glint() -> void:
	if glint == null or caster == null or not ("yaw" in caster):
		return
	glint.position = Basis(Vector3.UP, float(caster.get("yaw"))) * Vector3(0.0, 1.35, -0.55)


func _glint_pulse(t: float) -> void:
	if _glint_mat == null or glint == null or attack == null:
		return
	var k: float = clampf(t, 0.0, 1.0)
	var wobble: float = 0.75 + 0.25 * sin(_pulse * 1.6)
	# вспышка окна парирования: клинок на миг вспыхивает крупнее и светлее
	var hint_k: float = clampf(_hint_t / HINT_TIME, 0.0, 1.0)
	var c: Color = attack.color()
	c.a = clampf(0.25 + k * 0.6 * wobble + hint_k * 0.7, 0.0, 1.0)
	c = c.lerp(Color(1.0, 1.0, 1.0), hint_k * 0.55)
	_glint_mat.albedo_color = c
	glint.scale = Vector3.ONE * (0.7 + k * 0.5 * wobble + hint_k * 0.9)


# ------------------------------------------------------------------- caster

func _caster_state(name: String) -> void:
	if caster != null and caster.has_method("telegraph_state"):
		caster.telegraph_state(name)


func _caster_lock(value: bool) -> void:
	if caster != null and caster.has_method("telegraph_lock_on"):
		caster.telegraph_lock_on(value)


func _release_token() -> void:
	if tokens != null and _token_held:
		tokens.release_token(caster)
	_token_held = false


# -------------------------------------------------------------------- state

func state_name() -> String:
	match state:
		State.WINDUP: return "WINDUP"
		State.LOCKED_ON: return "LOCKED_ON"
		State.ACTIVE: return "ACTIVE"
		State.RECOVERY: return "RECOVERY"
		State.STAGGERED: return "STAGGERED"
		_: return "IDLE"
