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

enum State { IDLE, WINDUP, LOCKED_ON, ACTIVE, RECOVERY, STAGGERED }

const SHADER_PATH := "res://shaders/arena_telegraph.gdshader"
const ZONE_Y := 0.035

var state: State = State.IDLE
var attack: AttackData = null
var elapsed: float = 0.0
var caster: Node3D = null
var zone: MeshInstance3D = null
var glint: MeshInstance3D = null
var tokens: AttackTokenManager = null

var _zone_mat: ShaderMaterial = null
var _glint_mat: StandardMaterial3D = null
var _token_held: bool = false
var _locked_emitted: bool = false
var _executed_emitted: bool = false
var _pulse: float = 0.0


func _ready() -> void:
	caster = get_parent() as Node3D
	tokens = get_node_or_null("/root/Tokens") as AttackTokenManager
	_build_zone()
	_build_glint()
	set_process(false)


func _build_zone() -> void:
	zone = MeshInstance3D.new()
	zone.name = "TelegraphZone"
	var plane := PlaneMesh.new()
	plane.size = Vector2(6.0, 6.0)
	zone.mesh = plane
	var shader: Shader = load(SHADER_PATH) as Shader
	_zone_mat = ShaderMaterial.new()
	if shader != null:
		_zone_mat.shader = shader
	zone.material_override = _zone_mat
	zone.position = Vector3(0.0, ZONE_Y, 0.0)
	zone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	zone.visible = false
	add_child(zone)


func _build_glint() -> void:
	glint = MeshInstance3D.new()
	glint.name = "WeaponGlint"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.55, 0.55)
	glint.mesh = quad
	_glint_mat = StandardMaterial3D.new()
	_glint_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glint_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glint_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glint_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_glint_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	glint.material_override = _glint_mat
	glint.position = Vector3(0.0, 1.35, -0.55)
	glint.visible = false
	add_child(glint)


# ------------------------------------------------------------------ public

func is_busy() -> bool:
	return state != State.IDLE and state != State.STAGGERED


func accepts_parry() -> bool:
	if attack == null:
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
	if tokens != null and not tokens.request_token(caster):
		return false
	_token_held = tokens != null
	attack = data
	elapsed = 0.0
	_locked_emitted = false
	_executed_emitted = false
	state = State.WINDUP
	set_process(true)
	_show_zone(true)
	_glint_visible(true)
	_caster_state("windup")
	telegraph_started.emit(data)
	return true


## Interrupt: parry landed. Only legal inside the parry window of a parryable move.
func parry() -> bool:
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
	_show_zone(false)
	_glint_visible(false)
	_release_token()
	_caster_lock(false)
	_caster_state("stagger")
	set_process(false)


func cancel() -> void:
	if state == State.IDLE:
		return
	state = State.IDLE
	elapsed = 0.0
	attack = null
	_show_zone(false)
	_glint_visible(false)
	_release_token()
	_caster_lock(false)
	set_process(false)


# -------------------------------------------------------------------- tick

func _process(delta: float) -> void:
	if attack == null:
		set_process(false)
		return
	elapsed += delta
	_pulse += delta * 6.0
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


func _go_active() -> void:
	state = State.ACTIVE
	if not _executed_emitted:
		_executed_emitted = true
		attack_executed.emit(attack)
	if caster != null and caster.has_method("execute_telegraph_attack"):
		caster.execute_telegraph_attack()
	_caster_state("strike")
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
	if zone != null:
		zone.visible = value
		if value:
			_push_zone(0.0)


func _push_zone(progress: float) -> void:
	if _zone_mat == null or zone == null or attack == null:
		return
	_zone_mat.set_shader_parameter("progress", progress)
	_zone_mat.set_shader_parameter("zone_color", attack.color())
	_zone_mat.set_shader_parameter("shape_type", int(attack.shape_type))
	_zone_mat.set_shader_parameter("radius", attack.shape_radius)
	_zone_mat.set_shader_parameter("arc_deg", attack.shape_angle_deg)
	_zone_mat.set_shader_parameter("strip_length", attack.shape_length)
	_zone_mat.set_shader_parameter("strip_width", attack.shape_width)
	_zone_mat.set_shader_parameter("pulse", sin(_pulse) * 0.5 + 0.5)
	var origin: Vector3 = global_position
	origin.y = 0.0
	_zone_mat.set_shader_parameter("origin", origin)
	var fwd: Vector3 = Vector3(0.0, 0.0, -1.0)
	if caster != null and caster.has_method("forward"):
		fwd = caster.forward()
	_zone_mat.set_shader_parameter("forward", fwd.normalized())
	# keep the quad big enough for the widest shape of this attack
	var need: float = attack.footprint() * 2.2
	if zone.mesh is PlaneMesh:
		var plane: PlaneMesh = zone.mesh
		if plane.size.x < need:
			plane.size = Vector2(need, need)


func _glint_visible(value: bool) -> void:
	if glint != null:
		glint.visible = value
		_glint_pulse(0.0)


func _glint_pulse(t: float) -> void:
	if _glint_mat == null or glint == null or attack == null:
		return
	var k: float = clampf(t, 0.0, 1.0)
	var wobble: float = 0.75 + 0.25 * sin(_pulse * 1.6)
	var c: Color = attack.color()
	c.a = clampf(0.25 + k * 0.6 * wobble, 0.0, 1.0)
	_glint_mat.albedo_color = c
	glint.scale = Vector3.ONE * (0.7 + k * 0.5 * wobble)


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
