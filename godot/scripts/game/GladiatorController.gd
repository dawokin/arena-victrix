extends "res://scripts/game/Fighter.gd"
## The gladiator you control: mouse aim, three-hit chains, blocking with a parry
## window, dash, weapon special, drafted abilities, shove and berserk.

const AnimScript = preload("res://scripts/game/ProceduralAnimator.gd")
const Arsenal = preload("res://scripts/data/Arsenal.gd")
const Talents = preload("res://scripts/data/TalentsData.gd")

var run = null
var aim_point: Vector3 = Vector3.ZERO
var combo: int = 0
var combo_timer: float = 0.0
var dash_cd: float = 0.0
var special_cd: float = 0.0
## Round 32 — the Q special is a real three-beat animation now, and the damage
## only fires when the blade crosses the front. These carry the payload from the
## press to that frame, so the numbers and the picture cannot drift apart.
## (`special_kind` itself lives on Fighter: the animator reads it from there.)
var _special_fired: bool = false
var _special_dmg: float = 0.0
var _special_arc: float = 360.0
var _special_reach: float = 2.4
var _special_knock: float = 20.0
var _special_stun: float = 0.5
## Round 35 — полный профиль спецудара (Arsenal.special_profile): вид, таймлайн,
## флаги «по линии», «подтянуть», «подбросить», кровотечение, сеть, шаг вперёд.
var _special: Dictionary = {}
var _special_hit_at: float = 0.245
var _special_time: float = 0.55
var _special_line: bool = false
var _special_pierce: bool = false
var _special_pull: float = 0.0
var _special_launch: float = 0.0
var _special_bleed: Dictionary = {}
var _special_slow: Dictionary = {}
var _special_net_r: float = 0.0
var _special_turns: float = 1.0
## Второй проход лабриса: каждый проход бьёт каждого один раз, поэтому лезвие
## «режет, пока идёт», а не выдаёт одно кольцо урона.
var _special_pass: int = 0
var _special_pass_hits: Dictionary = {}
## Шаг вперёд распределён по замаху: ноги идут, а не телепорт.
var _special_dash_from: Vector3 = Vector3.ZERO
var _special_dash_dir: Vector3 = Vector3.ZERO
var _special_dash_total: float = 0.0
## Максимумы откатов для радиальной индикации (см. `cooldown_snapshot`).
var _attack_lock_max: float = ATTACK_LOCK_MAX
var _special_cd_max: float = 1.0
var shield: PlayerShieldComponent = null
var ability_cd: Array = [0.0, 0.0]
var shove_cd: float = 0.0
var fury: float = 0.0
var guard_t: float = 0.0
## Round 32: the block button is read as an EDGE, not a level — a tap throws the
## board out for RAISE_TIME and the timer takes it back, even if the mouse is
## still down.
var _rmb_down: bool = false
var leech_t: float = 0.0
var hurt_flash_t: float = 0.0
var _regen_acc: float = 0.0
var _attack_pending: bool = false
## Round 29: 1 = right→left, −1 = left→right. The chain's second blow starts
## from the arc end of the first, so the sign is what the arm reads.
var combo_side: int = 1
## A click that arrived too early to be the blow itself. It is kept for
## CHAIN_BUFFER seconds instead of being dropped — a fighting game never eats
## an input.
var attack_buffered: bool = false
var buffer_t: float = 0.0
var strike_time: float = CHAIN_STRIKE_LIGHT
var hold_time: float = CHAIN_HOLD_LIGHT
var window_time: float = CHAIN_WINDOW_LIGHT
var return_time: float = CHAIN_RETURN_LIGHT
## 0..1, driven by the return Tween; the animator mixes the arc end into the
## stance with it.
var return_t: float = 0.0
var _return_tween: Tween = null
## True while the wind-up/strike belong to the chain. Abilities and the weapon
## special also enter `windup`, but they keep the plain three beats.
var _chain_active: bool = false
var bash_cd: float = 0.0
var _bash_dir: Vector3 = Vector3.FORWARD
var _bash_hits: Array = []
## A perfect parry loads the next blow with a heavier counter (2.5x) for a
## short window — the payoff for standing your ground instead of dodging.
var counter_charge: float = 1.0
var counter_t: float = 0.0
var _exec_ref = null
var _exec_done: bool = false
## Round 21: the player gets no painted floor sector. The enemies keep their
## emerald/crimson tells; the gladiator's read is the blade ribbon itself.

## Round 20 — weight of arms.
## Round 27: 0.28 s, matching ProceduralAnimator.BASH_TIME_ANIM — the extra
## 40 ms are what the return of the board needs to read.
const BASH_TIME := 0.28
const BASH_REACH := 2.2
const BASH_COOLDOWN := 2.6
## Round 34: полные откаты, которые Action Bar показывает радиальным «часикам».
## Хранятся константами (а не пиками за сессию), чтобы круг всегда означал одно
## и то же: полный оборот = способность полностью восстановилась.
const DASH_COOLDOWN := 1.1
const SHOVE_COOLDOWN := 3.0
const ATTACK_LOCK_MAX := 0.35
const EXEC_HP := 0.25
const EXEC_REACH := 3.2
const EXEC_TIME := 0.32
const EXEC_HEAL := 0.18
const COUNTER_WINDOW := 4.0
const COUNTER_MULT := 2.5
const PARRY_RADIUS := 3.4

## Round 29 — the chain. One click is one blow, but a blow is not a snap back to
## guard: the arm stops at the end of the arc, holds there with a little
## breathing, offers a window and only then walks home. `combo_side` alternates
## so the next click swings back the other way out of the pose the last one
## ended in — a pendulum, not a reset.
const CHAIN_WINDUP_MIN := 0.10
const CHAIN_WINDUP_MAX := 0.16
const CHAIN_STRIKE_LIGHT := 0.06
const CHAIN_STRIKE_HEAVY := 0.09
const CHAIN_HOLD_LIGHT := 0.18
const CHAIN_HOLD_HEAVY := 0.28
const CHAIN_WINDOW_LIGHT := 0.35
const CHAIN_WINDOW_HEAVY := 0.45
const CHAIN_RETURN_LIGHT := 0.22
const CHAIN_RETURN_HEAVY := 0.30
## How long a click stays "meant" while it waits for its turn.
const CHAIN_BUFFER := 0.18


func _ready() -> void:
	shield = PlayerShieldComponent.new()
	shield.name = "Shield"
	add_child(shield)
	# Round 32: the tap block talks back — the body snaps out when the board goes
	# up, rings when a blow lands on it, and settles when it drops.
	shield.shield_raised.connect(_on_shield_raised)
	shield.shield_hit.connect(_on_shield_hit)
	_build_player_marker()


## The player has to read instantly against a crowd of identical gladiators:
## a gold ring on the sand plus a chevron floating over the helmet.
func _build_player_marker() -> void:
	var ring := MeshInstance3D.new()
	ring.name = "PlayerRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.66
	torus.outer_radius = 0.80
	ring.mesh = torus
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rmat.albedo_color = Color(0.898, 0.663, 0.235, 0.85)
	ring.material_override = rmat
	ring.position = Vector3(0, 0.045, 0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)

	var chevron := MeshInstance3D.new()
	chevron.name = "PlayerChevron"
	var prism := PrismMesh.new()
	prism.size = Vector3(0.34, 0.22, 0.12)
	chevron.mesh = prism
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.albedo_color = Color(0.917, 0.702, 0.031)
	chevron.material_override = cmat
	chevron.position = Vector3(0, 2.72, 0)
	chevron.rotation_degrees = Vector3(180.0, 0.0, 0.0)
	chevron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(chevron)


func configure(run_ref) -> void:
	run = run_ref
	var w: Dictionary = run.weapon()
	var cfg = {
		"faction": "player", "is_player": true,
		"name": "player",
		"hp": run.max_hp(), "damage": float(w["damage"]), "speed": run.move_speed(),
		"radius": 0.58, "range": float(w["range"]), "arc": float(w["arc"]),
		"windup": 0.1, "recover": 0.25, "cooldown": float(w["cooldown"]),
		"crit": float(w["crit"]) + run.crit_bonus, "backstab": run.backstab_mult,
		"ward": run.ward, "shield": bool(w["shield"]),
		"color": "7b2d2a", "trim": "d8b45a", "skin": "c9986a",
		"weapon": _weapon_kind(str(w["id"])), "weapon_len": float(w["blade"]),
		# Round 35: аниматору нужен ПОЛНЫЙ профиль оружия (паттерн, хват, темп,
		# чем занята левая рука), иначе он снова угадывал бы всё по мешу.
		"profile": w, "left": str(w["left"]), "two_hand": bool(w["two_hand"]),
		"grip": w["grip"],
		"yaw": 0.0, "scale": 1.0,
	}
	setup(cfg)
	attack_cd = float(w["cooldown"])
	crit_chance = float(w["crit"]) + run.crit_bonus
	backstab_mult = run.backstab_mult
	hit_sfx = true


var hit_sfx: bool = true


## Round 35: меш строится по id оружия — у фалькаты крюк, у лабриса два
## полотна, у булавы ребристое навершие, у цестуса накладка на кулак. Меч
## остался только запасным вариантом для незнакомого id.
const MESH_KINDS := ["trident", "hasta", "labrys", "mace", "cestus", "falcata",
	"bow", "dagger", "greatsword", "sword"]

func _weapon_kind(id: String) -> String:
	match id:
		"war_hammer", "great_falx", "maul", "hammer", "axe":
			return "greatsword"
		"twin_blades", "sica":
			return "dagger"
		"fist", "unarmed", "caestus":
			return "cestus"
	if id in MESH_KINDS:
		return id
	return "sword"


func _is_parryable() -> bool:
	return false


# ---------------------------------------------------------------- talents
## Every talent the gladiator can own hooks one event below. The rule itself is
## asked of the save file, the numbers come from `TalentsData`, and the script
## that owns the event applies them — no talent reaches into another system.

func talent_level(id: String) -> int:
	return Save.get_talent_level(id)


func _talent_value(id: String, field: String, fallback: float) -> float:
	var def: Dictionary = Talents.get_talent(id)
	return Talents.value_at(def, field, Save.get_talent_level(id), fallback)



func _think(delta: float) -> void:
	dash_cd = maxf(0.0, dash_cd - delta)
	special_cd = maxf(0.0, special_cd - delta)
	shove_cd = maxf(0.0, shove_cd - delta)
	bash_cd = maxf(0.0, bash_cd - delta)
	if counter_t > 0.0:
		counter_t = maxf(0.0, counter_t - delta)
		if counter_t <= 0.0:
			counter_charge = 1.0
	guard_t = maxf(0.0, guard_t - delta)
	leech_t = maxf(0.0, leech_t - delta)
	combo_timer = maxf(0.0, combo_timer - delta)
	# a queued click only stays meaningful for a moment — but while the blow is
	# already committed to it, the intent is held until its turn comes
	if attack_buffered:
		if state == "strike" or state == "recovery_hold" or state == "combo_window":
			buffer_t = CHAIN_BUFFER
		else:
			buffer_t = maxf(0.0, buffer_t - delta)
			if buffer_t <= 0.0:
				attack_buffered = false
	ability_cd[0] = maxf(0.0, float(ability_cd[0]) - delta)
	ability_cd[1] = maxf(0.0, float(ability_cd[1]) - delta)
	if combo_timer <= 0.0:
		combo = 0
		combo_side = 1
	if arena == null:
		return
	if bool(arena.input_locked):
		desired_vel = Vector3.ZERO
		return
	aim_point = arena.mouse_ground_point()
	turn_towards(aim_point, delta, 16.0)

	var move = Vector3.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move.z -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move.z += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move.x += 1.0
	if move.length_squared() > 0.0:
		move = move.normalized()
	desired_vel = move * move_speed

	# Round 32: a TAP, not a hold. The press throws the scutum out for 0.40 s; the
	# shield component lowers it on its own and refuses the next tap for 0.62 s.
	var rmb_down: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if rmb_down and not _rmb_down and shield != null:
		shield.start_block()
	_rmb_down = rmb_down
	var blocking_now: bool = shield != null and shield.blocking
	if blocking_now != blocking:
		blocking = blocking_now
		block_time = 0.0

	# shield up + dash = a shield charge instead of a dodge: standing your
	# ground is the aggressive option in this arena. Round 32: the charge reads
	# the raw button, so the timed block did not take the bash away from the
	# player — it only took the infinite guard away.
	if _rmb_down and (Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_SPACE)):
		_try_bash(move)
	elif Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not blocking:
		_try_attack()
	if not _rmb_down and (Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_SPACE)):
		_try_dash(move)
	if state == "bash":
		_bash_tick(delta)
	elif state == "execute":
		_execution_tick()
	elif state == "special":
		_special_tick()
	if Input.is_key_pressed(KEY_Q):
		_try_special()
	if Input.is_key_pressed(KEY_E):
		_try_ability(0)
	if Input.is_key_pressed(KEY_R):
		_try_ability(1)
	if Input.is_key_pressed(KEY_F):
		_try_berserk()
	if Input.is_key_pressed(KEY_G):
		if _rmb_down or blocking:
			_try_bash(move)
		else:
			_try_shove()

	# regeneration from the barracks
	if run.regen > 0.0 and hp < max_hp:
		_regen_acc += run.regen * delta
		if _regen_acc >= 0.5:
			heal(_regen_acc)
			_regen_acc = 0.0


func _try_attack() -> void:
	if state == "dash" or state == "stagger":
		return
	if state == "bash" or state == "execute" or state == "cast" or state == "special":
		return
	# Round 29: a blow already in flight is not a reason to eat the click. The
	# click is read as "swing again" as soon as the current beat allows it.
	if state == "windup":
		return
	if state == "strike":
		# only the back half of the contact frame counts: a click during the
		# explosion is a stray, a click on the follow-through is intent
		if state_t >= strike_time * 0.5:
			_buffer_swing()
		return
	if state == "recovery_hold":
		# the arm is parked at the arc end: hold the click, the reverse blow
		# fires the instant the hold is over
		_buffer_swing()
		return
	if state == "combo_window":
		# the window is open: no waiting, the reverse swing starts now
		_buffer_swing()
		_start_attack()
		return
	if state == "return_idle":
		# the blade is on its way home — catch it where it is and swing from
		# there instead of teleporting it back to the coil
		_start_attack()
		return
	if attack_timer > 0.0:
		return
	_start_attack()


## Keeps a click that arrived early: an input this genre must never swallow.
func _buffer_swing() -> void:
	attack_buffered = true
	buffer_t = CHAIN_BUFFER


## Один такт серии, растянутый/сжатый скоростью. Спешка НЕ режет такт ниже
## авторского: серия читается по таблице оружия, а не по баффам. Замедление
## растягивает её, но не больше чем на 15 %.
func _beat(base: float, speed: float) -> float:
	return clampf(base / maxf(speed, 0.01), base, base * 1.15)


## Throw the next blow. `combo` walks 1→2→3 (the third is the finisher) and
## `combo_side` flips with every blow of the chain, so the pose table is asked
## for a mirrored swing on the second one and the arm keeps its pendulum.
func _start_attack() -> void:
	if run == null:
		return
	_kill_return()
	attack_buffered = false
	buffer_t = 0.0
	combo += 1
	if combo > 3:
		combo = 1
	combo_timer = 1.1
	attack_index = combo
	combo_side = 1 if combo == 1 else -combo_side
	var w: Dictionary = run.weapon()
	# Round 35: такты серии больше не «угадываются» по классу замаха — они
	# приходят из таблицы самого оружия (`Arsenal.combo`). Фальката режет
	# 0.10/0.06/0.18, лабрис валит 0.20/0.09/0.30, цестус бьёт 0.07/0.05/0.12:
	# одно место правды и для картинки, и для урона.
	var prof: Dictionary = Arsenal.profile(w)
	var beats: Dictionary = prof["combo"]
	var speed: float = float(run.attack_speed_mult)
	if berserk_t > 0.0:
		speed *= 1.25
	speed = clampf(speed, 0.5, 2.5)
	# ускорение срезает такт, но не больше четверти и не больше чем на треть
	attack_windup = _beat(float(beats["windup"]), speed)
	strike_time = _beat(float(beats["strike"]), speed)
	hold_time = _beat(float(beats["hold"]), speed)
	window_time = _beat(float(beats["window"]), speed)
	return_time = _beat(float(beats["return"]), speed)
	# the base class only uses this for its own three beats; kept in step so a
	# stray `recover` never runs longer than the hold it replaced
	attack_recover = hold_time
	# and the animator stretches its strike explosion to exactly this beat
	attack_strike = strike_time
	return_t = 0.0
	_set_state("windup")
	_chain_active = true
	state_t = 0.0
	# звук взмаха больше не играет на замахе: он принадлежит моменту контакта
	# (state == "strike", см. _on_strike) — раньше он терялся под музыкой.


## Round 29: the chain's own clock, replacing the base three beats.
##
##   WINDUP ............ coil, starting from wherever the blade already is
##   STRIKE ............ contact; the last half of it accepts a buffered click
##   RECOVERY_HOLD ..... the arc end is held (no snap to guard) — a click here
##                       is queued and fires the instant the hold ends
##   COMBO_WINDOW ...... still holding the arc end, but a click now swings
##                       immediately; silence lets the window run out
##   RETURN_TO_IDLE .... a CUBIC/EASE_OUT tween walks the arm home; a click
##                       interrupts it from the current angle
func _tick_attack_state(delta: float) -> void:
	if not _chain_active:
		# the weapon special and the abilities swing once, the old way
		super._tick_attack_state(delta)
		return
	match state:
		"windup":
			if state_t >= attack_windup:
				_set_state("strike")
				_on_strike()
		"strike":
			if state_t >= strike_time:
				_set_state("recovery_hold")
		"recovery_hold":
			if state_t >= hold_time:
				if attack_buffered:
					_start_attack()
				else:
					_set_state("combo_window")
		"combo_window":
			if state_t >= window_time:
				_begin_return()
		_:
			pass


## The arm walks home on a tween, not on a snap: TRANS_CUBIC/EASE_OUT starts
## fast (the blade is still carrying the swing) and settles softly into guard.
func _begin_return() -> void:
	_kill_return()
	_set_state("return_idle")
	return_t = 0.0
	_return_tween = create_tween()
	_return_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_return_tween.tween_property(self, "return_t", 1.0, maxf(return_time, 0.01))
	_return_tween.tween_callback(_finish_return)


func _kill_return() -> void:
	if _return_tween != null and _return_tween.is_valid():
		_return_tween.kill()
	_return_tween = null


func _finish_return() -> void:
	_kill_return()
	return_t = 1.0
	if state != "return_idle":
		return
	_set_state("idle")
	combo = 0
	combo_timer = 0.0
	combo_side = 1
	_chain_active = false
	attack_buffered = false
	# the chain already owns the rhythm (hold + window + return), so the old
	# full cooldown would double the wait: a short beat is enough
	var speed_up: float = 1.0
	if arena != null and arena.has_method("buff_attack_speed"):
		speed_up = maxf(0.2, float(arena.buff_attack_speed()))
	attack_timer = clampf(attack_cd * 0.4 / speed_up, 0.0, ATTACK_LOCK_MAX)
	_attack_lock_max = maxf(0.05, attack_timer)


func anim_side() -> int:
	return combo_side


func anim_return() -> float:
	return return_t if state == "return_idle" else 0.0


## Round 34 — один снимок всех откатов для Action Bar.
##
## `left` — сколько секунд ещё ждать, `max` — полная длительность отката
## (её и берёт радиальный индикатор как `max_value`), `charge` — доля заряда
## для способностей, которые копятся, а не остывают (Берсерк: ярость 0..100).
## HUD больше не разбирает восемь веток `if` по клавишам: он спрашивает этот
## словарь, поэтому новая способность появляется в панели одной строкой.
func cooldown_snapshot() -> Dictionary:
	var out: Dictionary = {}
	out["LMB"] = {"left": maxf(0.0, attack_timer), "max": maxf(0.05, _attack_lock_max)}
	var shield_left: float = 0.0
	if shield != null:
		shield_left = maxf(0.0, float(shield.cooldown_t))
		if float(shield.raise_fraction()) > 0.01:
			shield_left = 0.0
	out["RMB"] = {"left": shield_left, "max": PlayerShieldComponent.RECOVER_TIME}
	out["SHIFT"] = {"left": maxf(0.0, dash_cd), "max": DASH_COOLDOWN}
	out["Q"] = {"left": maxf(0.0, special_cd), "max": maxf(0.05, _special_cd_max)}
	out["G"] = {"left": maxf(0.0, shove_cd),
		"max": SHOVE_COOLDOWN * (float(run.shove_cd_mult) if run != null else 1.0)}
	var cd_mult: float = float(run.cd_mult) if run != null else 1.0
	var keys := ["E", "R"]
	var slot := 0
	while slot < keys.size():
		var key: String = keys[slot]
		var entry := {"left": 0.0, "max": 1.0, "locked": true}
		if run != null and run.abilities.size() > slot:
			var ab: Dictionary = Arsenal.get_ability(str(run.abilities[slot]))
			entry["locked"] = false
			entry["left"] = maxf(0.0, float(ability_cd[slot]))
			entry["max"] = maxf(0.05, float(ab.get("cooldown", 10.0)) * cd_mult)
		out[key] = entry
		slot += 1
	# Берсерк не остывает: он наполняется яростью, поэтому панель показывает
	# не «часики», а долю заряда (обратное заполнение — см. AbilitySlot).
	out["F"] = {"left": 0.0, "max": 100.0, "charge": clampf(fury, 0.0, 100.0) / 100.0}
	return out


## Round 30 — the gladiator's eyes are on the cursor. If the mouse leaves the
## sand (or the fight is elsewhere) he watches the closest thing still holding
## a blade, so the head never stares at nothing while a man charges him.
func anim_look() -> float:
	if arena == null:
		return 0.0
	var target: Vector3 = aim_point
	if position.distance_to(aim_point) > 9.0:
		var near = null
		var best := 1.0e9
		for e in arena.hostiles_of(self):
			if e == null or not is_instance_valid(e) or not e.is_alive():
				continue
			var dist: float = position.distance_to(e.position)
			if dist < best:
				best = dist
				near = e
		if near != null:
			target = near.position
	var to: Vector3 = target - position
	to.y = 0.0
	if to.length_squared() < 0.04:
		return 0.0
	return wrapf(atan2(to.x, to.z) - yaw, -PI, PI)


func _on_strike() -> void:
	if run == null or arena == null:
		return
	var w: Dictionary = run.weapon()
	var wid := str(w.get("id", "gladius"))
	# взмах в фазе STRIKE: лёгкие/средние (гладиус, фальката, хаста, тризубец) —
	# swing_light, тяжёлые (лабрис, булава) и третий удар серии — swing_heavy.
	# Плоский голос: свои звуки не глушит расстояние до камеры (~20 м).
	SFXManager.play_weapon_swing(wid, combo, -2.0 if combo == 3 else -4.0)
	var reach = float(w["range"])
	var arc = float(w["arc"])
	if combo == 3:
		arc = minf(360.0, arc * 1.25)
		reach += 0.2
	var dmg = float(w["damage"]) * run.dmg_mult
	if arena != null and arena.has_method("buff_damage_mult"):
		dmg *= float(arena.buff_damage_mult())
	if combo == 3:
		dmg *= 1.5
	if berserk_t > 0.0:
		dmg *= 1.3
	var knock = float(w.get("shove", 4.0))
	if combo == 3:
		knock *= 1.6
	var empowered := counter_charge > 1.0
	# the ribbon tells the mode without a painted floor: gold, emerald, crimson.
	# Round 35: без бешенства и без усиленного парирования лента красится в цвет
	# САМОГО оружия из Arsenal, а не в общий золотистый.
	if berserk_t > 0.0:
		trail_tint = Color("e0402f")
	elif empowered:
		trail_tint = Color("7dffa8")
	else:
		var prof_tr: Dictionary = w["trail"]
		trail_tint = Color(str(prof_tr.get("color", "fff3c4")))
	var hit_any = false
	for e in arena.hostiles_of(self):
		if e == null or not is_instance_valid(e):
			continue
		if not in_arc(e, arc, reach):
			continue
		_hit_enemy(e, dmg, knock, 0.0)
		hit_any = true
	if empowered and hit_any:
		counter_charge = 1.0
		counter_t = 0.0
		arena.fx_ring(position + forward() * 1.2, 2.4, Color("9be07a"))
		arena.fx_tag(position + Vector3(0, 2.9, 0), Loc.t("combat.counter"), Color("9be07a"))
	if not hit_any:
		# промах: тот же взмах, но тише и выше — слышно, что сталь прошла мимо
		SFXManager.play_weapon_swing(wid, combo, -10.0, 1.08)
	if combo == 3:
		arena.fx_ring(position, reach * 0.9, Color("f0b64b"))


func _hit_enemy(e, base_dmg: float, knock: float, stun_time: float,
		extra: Dictionary = {}) -> void:
	var to_me = position - e.position
	to_me.y = 0.0
	var back = false
	if to_me.length_squared() > 0.0001:
		back = e.forward().dot(to_me.normalized()) < -0.35
	var dmg = base_dmg
	var empowered := counter_charge > 1.0
	if empowered:
		# the parry loaded this blow: heavier, wider, unmistakable
		dmg *= counter_charge
		knock *= 1.4
	var crit = false
	if randf() < crit_chance:
		dmg *= 1.75
		crit = true
	if back:
		dmg *= backstab_mult
		run.backstabs += 1
		arena.fx_tag(e.position + Vector3(0, 2.5, 0), Loc.t("combat.backstab"), Color("f472b6"))
	elif crit:
		arena.fx_tag(e.position + Vector3(0, 2.5, 0), Loc.t("combat.crit"), Color("fbbf24"))
	var opts: Dictionary = {"knock": knock, "stun": stun_time, "crit": crit, "backstab": back}
	for k in extra:
		opts[k] = extra[k]
	var res: Dictionary = e.take_damage(dmg, position, self, opts)
	var dealt = float(res.get("damage", 0.0))
	if empowered and dealt > 0.0:
		counter_charge = 1.0
		counter_t = 0.0
	if crit or back:
		arena.fx_scar(e.position, (e.position - position).normalized())
	var impact: Vector3 = e.position + Vector3(0, 1.1, 0)
	var hit_dir: Vector3 = impact - (position + Vector3(0, 1.1, 0))
	hit_dir.y = 0.0
	if hit_dir.length_squared() > 0.0001:
		hit_dir = hit_dir.normalized()
	else:
		hit_dir = forward()
	if dealt > 0.0:
		# ---- impact: micro hitstop, camera trauma and a burst at the contact
		var weapon_id := str(run.weapon().get("id", "gladius")) if run != null else "gladius"
		var heavy: bool = crit or back or combo == 3 or weapon_id in ["labrys", "mace", "cestus"]
		arena.hitstop(0.065 if heavy else 0.035)
		e.hit_flash(Color(1.0, 0.95, 0.7) if (crit or back) else Color(1.0, 0.35, 0.25))
		var blocked_hit: bool = bool(res.get("blocked", false))
		arena.fx_sparks(impact, hit_dir, Color("cfe0ff") if blocked_hit else Color("ffd27a"))
		if not blocked_hit:
			arena.fx_blood_burst(impact, hit_dir)
	if bool(res.get("blocked", false)):
		SFXManager.play_front("shield_block", -4.0, 0.94)
		arena.fx_parry(e.position + Vector3(0, 1.2, 0))
	elif back:
		SFXManager.play_front("hit_backstab", -1.0, 0.96)
	elif crit:
		SFXManager.play_front("hit_backstab", -3.0, 1.08)
	else:
		var wid := str(run.weapon().get("id", "gladius")) if run != null else "gladius"
		# режущее / колющее / дробящее берётся из sfx_mapping.json: один
		# каталог на всю игру, а не таблица в коде
		SFXManager.play_weapon_hit(wid, -2.0)
	if dealt > 0.0:
		add_fury(dealt * 0.55 * run.rage_mult)
		if run.lifesteal > 0.0 or leech_t > 0.0:
			var pct = run.lifesteal
			if leech_t > 0.0:
				pct += 0.30
			heal(dealt * pct)
		_apply_hit_talents(e, back, crit, dealt)


## Talents that answer the blow itself: a backstab buys the next dash, every
## third link of the chain opens a wound, and a critical on a roaring crowd can
## drop coin or medicine on the sand.
func _apply_hit_talents(e, back: bool, crit: bool, dealt: float) -> void:
	if e == null or not is_instance_valid(e):
		return
	if back and Save.has_talent("backstab_dash_reset"):
		dash_cd = 0.0
		add_fury(_talent_value("backstab_dash_reset", "fury", 15.0))
		arena.fx_ring(e.position, 1.5, Color("f472b6"))
		arena.fx_tag(e.position + Vector3(0, 2.9, 0), Loc.t("talents.proc.sand_ghost"), Color("f472b6"))
	if combo == 3 and Save.has_talent("combo_bleed"):
		var dps := _talent_value("combo_bleed", "bleed_dps", 5.0)
		var seconds := _talent_value("combo_bleed", "bleed_time", 5.0)
		e.apply_bleed(dps, seconds)
		arena.fx_scar(e.position, (e.position - position).normalized())
		arena.fx_tag(e.position + Vector3(0, 2.7, 0), Loc.t("talents.proc.bleed"), Color("e0553f"))
	if crit:
		_maybe_crowd_drop(e.position)


## «Рёв трибун»: the crowd above 70 % throws money and medicine at its favourite.
## `force` exists so the drop can be shown off without waiting for a lucky roll.
func _maybe_crowd_drop(pos: Vector3, force: bool = false) -> void:
	if arena == null or run == null:
		return
	if not Save.has_talent("crowd_drops"):
		return
	var gate := _talent_value("crowd_drops", "crowd_gate", 0.70)
	if float(run.crowd) <= gate:
		return
	var chance := _talent_value("crowd_drops", "chance", 0.25)
	if not force and randf() > chance:
		return
	var kind := "coin"
	if randf() < 0.4:
		kind = "flask"
	var value := int(round(_talent_value("crowd_drops", "coin", 25.0)))
	var frac := _talent_value("crowd_drops", "flask", 0.20)
	arena.spawn_pickup(kind, pos, value, frac)
	arena.fx_dust(pos)


func _try_dash(move: Vector3) -> void:
	if dash_cd > 0.0 or state == "dash":
		return
	if state == "stagger":
		return
	var dir = move
	if dir.length_squared() < 0.01:
		var to_aim = aim_point - position
		to_aim.y = 0.0
		dir = to_aim.normalized()
	if dir.length_squared() < 0.01:
		return
	dash_cd = DASH_COOLDOWN
	invuln_t = 0.34
	_set_state("dash")
	state_t = 0.0
	knock_vel += dir * 15.0
	desired_vel = Vector3.ZERO
	arena.fx_dust(position)
	SFXManager.play_front("berserk_dash", -6.0, 1.12)


## Shield charge: shoulder-first, weight behind it. Scatters light troops,
## cracks heavy blocks and drives anyone it touches into the braziers.
func _try_bash(move: Vector3) -> void:
	if bash_cd > 0.0 or state == "bash" or state == "execute" or state == "stagger":
		return
	if in_attack() or state == "dash":
		return
	var dir = move
	if dir.length_squared() < 0.01:
		dir = forward()
	_bash_dir = dir.normalized()
	bash_cd = BASH_COOLDOWN * run.shove_cd_mult
	_bash_hits = []
	_set_state("bash")
	state_t = 0.0
	invuln_t = maxf(invuln_t, 0.30)
	if shield != null:
		shield.set_charging(true)
	# a short, heavy step: the body drives the board, it does not outrun it
	knock_vel += _bash_dir * 15.0
	desired_vel = Vector3.ZERO
	if arena != null:
		arena.fx_dust(position)
		arena.fx_ring(position, 1.4, Color("cfe0ff"))
	SFXManager.play_front("shield_block", -2.0, 0.82)


func _bash_tick(delta: float) -> void:
	var hit_any := false
	for e in arena.hostiles_of(self):
		if e == null or not is_instance_valid(e):
			continue
		if _bash_hits.has(e):
			continue
		if not in_arc(e, 85.0, BASH_REACH):
			continue
		_bash_hits.append(e)
		var heavy_body: bool = float(e.max_hp) >= 90.0 or bool(e.shield_capable)
		var dmg: float = (17.0 if heavy_body else 13.0) * run.dmg_mult
		# the ram throws a body, it does not launch it across the arena: the
		# stun is what buys the follow-up, not the distance
		var res: Dictionary = e.take_damage(dmg, position, self,
			{"knock": 22.0 if heavy_body else 30.0, "stun": 1.2, "ignore_block": true, "bash": true})
		if float(res.get("damage", 0.0)) <= 0.0:
			continue
		hit_any = true
		run.throws += 1
		arena.fx_sparks(e.position + Vector3(0, 1.1, 0), _bash_dir, Color("cfe0ff"))
		arena.fx_dust(e.position)
		arena.fx_scar(e.position, -_bash_dir)
		_slam_into_brazier(e)
	if hit_any:
		arena.hitstop(0.05)
		arena.fov_punch(2.0)
		SFXManager.play_front("shield_block", -1.0, 0.7)
	if state_t >= BASH_TIME:
		if shield != null:
			shield.set_charging(false)
		_set_state("idle")
		knock_vel *= 0.35


## Braziers are weapons: a body driven into one bursts into sparks, and the
## blast shoves everyone standing around it.
func _slam_into_brazier(e) -> void:
	if arena == null or not is_instance_valid(e):
		return
	for h in arena.hazards:
		if h == null or not is_instance_valid(h):
			continue
		if str(h.get("kind")) != "fire":
			continue
		var spot: Vector3 = h["pos"]
		if Vector2(e.position.x - spot.x, e.position.z - spot.z).length() > 2.6:
			continue
		# driven into the fire: this counts as a brazier death for «Пироман Колизея»
		e.take_damage(18.0 * run.dmg_mult, spot, self, {"ignore_block": true, "knock": 10.0, "brazier": true})
		arena.fx_sparks(spot + Vector3(0, 1.2, 0), _bash_dir, Color("ffb066"))
		arena.fx_ring(spot, 2.6, Color("ff9a4d"))
		arena.fx_tag(e.position + Vector3(0, 2.5, 0), Loc.t("combat.brazier"), Color("ff9a4d"))
		SFXManager.play_at("brazier_burn", spot, -2.0, 0.9)
		return


## The nearest enemy worth finishing: badly hurt, or stunned by a parry.
func exec_target():
	if arena == null:
		return null
	var best = null
	var best_d := 999.0
	for e in arena.hostiles_of(self):
		if e == null or not is_instance_valid(e):
			continue
		if not bool(e.alive):
			continue
		var hurt: bool = float(e.hp) / maxf(1.0, float(e.max_hp)) <= EXEC_HP
		var stunned: bool = float(e.stun_t) >= 0.45
		if not hurt and not stunned:
			continue
		var d: float = Vector2(e.position.x - position.x, e.position.z - position.z).length()
		if d > EXEC_REACH:
			continue
		if d < best_d:
			best_d = d
			best = e
	return best


## Glory Strike: a short dash into the kill, paid back in health, fury and the
## roar of the crowd.
func _start_execution(target) -> void:
	if target == null or not is_instance_valid(target):
		return
	_set_state("execute")
	state_t = 0.0
	_exec_ref = target
	_exec_done = false
	attack_timer = 0.0
	var to_target: Vector3 = target.position - position
	to_target.y = 0.0
	if to_target.length_squared() > 0.0001:
		knock_vel += to_target.normalized() * 11.0
	invuln_t = maxf(invuln_t, 0.40)
	if shield != null:
		shield.set_charging(false)
	if arena != null:
		arena.hitstop(0.065)
		arena.fov_punch(2.5)
	SFXManager.play_front("hit_backstab", -1.0, 0.88)


func _execution_tick() -> void:
	var target = _exec_ref
	if not _exec_done and target != null and is_instance_valid(target):
		var d: float = Vector2(target.position.x - position.x, target.position.z - position.z).length()
		if d <= 2.4:
			_land_execution(target)
	elif not _exec_done and state_t >= EXEC_TIME * 0.6:
		# the target died or slid away: keep the turn moving instead of stalling
		_set_state("idle")
		return
	if state_t >= EXEC_TIME:
		_exec_ref = null
		_set_state("idle")
		knock_vel *= 0.3


func _land_execution(target) -> void:
	_exec_done = true
	if arena == null:
		return
	var dmg: float = maxf(70.0, float(target.hp) + 25.0)
	target.take_damage(dmg, position, self, {"ignore_block": true, "knock": 8.0, "crit": true})
	var heal_amt: float = max_hp * EXEC_HEAL
	heal(heal_amt)
	add_fury(35.0)
	# «Второе дыхание»: the kill feeds both the wound and the rage
	if Save.has_talent("execute_berserk_extend"):
		var extra_hp := max_hp * _talent_value("execute_berserk_extend", "heal", 0.15)
		heal(extra_hp)
		if berserk_t > 0.0:
			berserk_t += _talent_value("execute_berserk_extend", "extend", 1.5)
			arena.fx_ring(position, 2.6, Color("fb923c"))
		arena.fx_tag(position + Vector3(0, 3.0, 0), Loc.t("talents.proc.second_wind"), Color("fb923c"))
	_maybe_crowd_drop(target.position)
	if run != null:
		run.crowd = clampf(run.crowd + 0.10, 0.0, 1.0)
	var spot: Vector3 = target.position + Vector3(0, 1.2, 0)
	arena.fx_blood_burst(spot, _bash_dir)
	arena.fx_scar(target.position, _bash_dir)
	arena.fx_sparks(spot, _bash_dir, Color("ffd07a"))
	arena.fx_ring(target.position, 2.2, Color("ffc85a"))
	arena.fx_tag(spot + Vector3(0, 1.3, 0), Loc.t("combat.execution"), Color("ffd166"))
	arena.hitstop(0.065)
	arena.fov_punch(2.5)
	SFXManager.play_at("hit_pierce", target.position, -1.0, 0.86)
	SFXManager.play_at("crowd_cheer", target.position, -8.0, 1.05)


## Round 32 — Q is a real move now. The press spends the cooldown and starts the
## three-beat animation; the damage waits for the frame the blade actually
## crosses the front (`_special_tick`). No more "invisible damage around".
func _try_special() -> void:
	if run == null:
		return
	if shield != null and shield.is_charged() and arena != null:
		shield.consume_charge()
		arena.fire_shield(self, forward(), 26.0 * run.dmg_mult)
		SFXManager.play_front("swing_heavy", -4.0, 0.7)
		return
	if special_cd > 0.0:
		return
	if in_attack() or state == "stagger" or state == "special" or state == "cast":
		return
	var sp: Dictionary = run.special()
	_special = sp
	special_cd = float(sp["cooldown"]) * run.cd_mult
	_special_cd_max = maxf(0.05, special_cd)
	_special_dmg = float(sp["damage"]) * run.dmg_mult
	if berserk_t > 0.0:
		_special_dmg *= 1.3
	_special_arc = float(sp["arc"])
	_special_reach = float(sp["range"])
	_special_stun = float(sp["stun"])
	_special_knock = float(sp["knock"])
	# Round 35: вид удара едет ИЗ ТАБЛИЦЫ, а не из класса оружия. Крюк,
	# натиск, сеть, двойной вихрь, удар о песок и апперкот — у каждого свой
	# таймлайн, и урон встанет ровно в середину его STRIKE.
	special_kind = str(sp.get("kind", "whirl"))
	_special_hit_at = float(sp.get("hit_at", AnimScript.SPECIAL_HIT_AT))
	_special_time = float(sp.get("time", AnimScript.SPECIAL_TIME))
	_special_line = bool(sp.get("line", false))
	_special_pierce = bool(sp.get("pierce_block", false))
	_special_pull = float(sp.get("pull", 0.0))
	_special_launch = float(sp.get("launch", 0.0))
	_special_bleed = sp.get("bleed", {})
	_special_slow = sp.get("slow", {})
	_special_net_r = float(sp.get("net_radius", 0.0))
	_special_turns = float(sp.get("turns", 1.0))
	if special_kind == "whirl" or special_kind == "whirl2":
		# the blade goes all the way round, so it must also bite all the way
		# round: the run's cone cannot leave the man behind you untouched
		_special_arc = 360.0
	_special_fired = false
	_special_pass = 0
	_special_pass_hits = {}
	_special_dash_total = float(sp.get("dash", 0.0))
	_special_dash_from = position
	_special_dash_dir = _aim_flat()
	combo = 0
	combo_side = 1
	_chain_active = false
	_set_state("special")
	state_t = 0.0
	# the telegraph: the coiled ring at the feet while the body winds up, so the
	# hit that follows is announced instead of invisible
	var ring_c: Color = Color(str(sp.get("ring", "ffd98a")))
	arena.fx_ring(position, 1.35, ring_c)
	arena.fx_ring(position, 0.9, ring_c.darkened(0.25))
	arena.fx_sparks(position + Vector3(0.0, 1.1, 0.0), _aim_flat(), ring_c)
	SFXManager.play_ability(str(sp.get("id", "")), "cast", -6.0)


## The damage beat. Each kind owns its own clock (`Arsenal.special_timeline`):
## the numbers land in the middle of ITS strike, never on the key press.
func _special_tick() -> void:
	# шаг вперёд идёт вместе с замахом: тело доезжает до цели к моменту удара
	if arena != null and _special_dash_total > 0.0:
		var kd: float = clampf(state_t / maxf(_special_hit_at, 0.05), 0.0, 1.0)
		position = arena.clamp_position(
			_special_dash_from + _special_dash_dir * (_special_dash_total * kd), radius)
	if special_kind == "whirl2":
		_spin_tick()
	elif not _special_fired and state_t >= _special_hit_at:
		_special_fired = true
		_special_impact()
	if state_t >= _special_time:
		_set_state("idle")
		combo = 0
		_special_dash_total = 0.0


## «Вихрь палача»: два оборота — два прохода лезвия. Каждый проход бьёт
## каждого ровно один раз, поэтому урон идёт ВОЛНОЙ по кольцу, а не одной
## вспышкой; отбрасывание — на первом проходе.
func _spin_tick() -> void:
	var charge: float = float(_special.get("charge", 0.20))
	var strike: float = float(_special.get("strike", 0.36))
	var fracs := [0.28, 0.78]
	var i := 0
	while i < fracs.size():
		var at: float = charge + strike * float(fracs[i])
		if state_t >= at and _special_pass <= i:
			_special_pass = i + 1
			_special_pass_hits = {}
			_special_sweep(i == 0)
		i += 1
	if not _special_fired and state_t >= _special_time - 0.02:
		_special_fired = true


## Один проход кольца. `first` — проход, который ещё и расшвыривает.
func _special_sweep(first: bool) -> void:
	if arena == null:
		return
	var fwd: Vector3 = _aim_flat()
	var caught: int = 0
	for e in arena.hostiles_of(self):
		if e == null or not is_instance_valid(e):
			continue
		if not _in_special_arc(e, fwd, 360.0, _special_reach):
			continue
		var key: int = int(e.get_instance_id())
		if _special_pass_hits.has(key):
			continue
		_special_pass_hits[key] = true
		if first:
			var push: Vector3 = e.position - position
			push.y = 0.0
			if push.length_squared() < 0.0001:
				push = fwd
			e.knock_vel += push.normalized() * _special_knock
		_special_hit(e, 1.0, 0.35 if first else 0.0)
		caught += 1
	# багрово-золотое кольцо едет за лезвием
	var edge: float = 0.0 if first else 0.5
	arena.fx_arc(position, _special_reach, 150.0, Color("ff7a4a"), 0.26, 0.5, rad_to_deg(edge * TAU))
	arena.fx_arc(position, _special_reach * 0.96, 150.0, Color("ffd98a"), 0.24, 0.34, rad_to_deg(edge * TAU))
	if first:
		arena.fx_dust(position)
		arena.fx_shake(0.34)
	else:
		arena.fx_shake(0.26)
	if caught > 0:
		arena.hitstop(0.055)


func _special_impact() -> void:
	if arena == null:
		return
	var fwd: Vector3 = _aim_flat()
	var caught: int = 0
	match special_kind:
		"hook":
			caught = _special_hook(fwd)
		"charge":
			caught = _special_lance(fwd)
		"net":
			caught = _special_net(fwd)
		"slam":
			caught = _special_slam(fwd)
		"uppercut":
			caught = _special_uppercut(fwd)
		"lunge":
			caught = _special_ring(fwd, false)
		_:
			caught = _special_ring(fwd, true)
	var sp_id := str(_special.get("id", ""))
	SFXManager.play_ability(sp_id, "hit", -2.0)
	arena.fx_shake(0.30 + 0.06 * float(caught))
	if caught > 0:
		arena.hitstop(0.05)
		arena.fx_tag(position + Vector3(0.0, 2.9, 0.0), Loc.t("combat.special"),
			Color(str(_special.get("ring", "ffd98a"))))


## «Крюк разрыва»: широкий зацеп вперёд. Пробивает щиты, подтягивает к себе и
## рвёт на кровотечение — крюк не отбрасывает, он ЛОВИТ.
func _special_hook(fwd: Vector3) -> int:
	var caught: int = 0
	var tint := Color(str(_special.get("trail", "e8b04a")))
	for e in arena.hostiles_of(self):
		if e == null or not is_instance_valid(e):
			continue
		if not _in_special_arc(e, fwd, _special_arc, _special_reach):
			continue
		_special_hit(e, 1.0, 0.2, {"ignore_block": true})
		# подтяжка: крюк тянет к себе, а не от себя
		var to_me: Vector3 = position - e.position
		to_me.y = 0.0
		if to_me.length_squared() > 0.0001:
			e.knock_vel = to_me.normalized() * (_special_pull * 6.0)
		if not _special_bleed.is_empty():
			e.apply_bleed(float(_special_bleed.get("dps", 6.0)), float(_special_bleed.get("sec", 3.0)))
		caught += 1
	arena.fx_arc(position, _special_reach * 0.92, _special_arc, tint, 0.34, 0.62, -_special_arc * 0.5)
	arena.fx_arc(position, _special_reach * 0.7, _special_arc * 0.8, Color("ff8a5a"), 0.30, 0.4, -_special_arc * 0.4)
	arena.fx_sparks(position + fwd * 1.4 + Vector3(0.0, 1.2, 0.0), fwd, tint)
	if caught > 0:
		arena.fx_scar(position + fwd * 1.2, fwd)
	return caught


## «Сокрушительный натиск»: три метра по прямой. Бьёт ТОЛЬКО по линии —
## никакого кругового урона: щит в сторону не спасёт, а шаг в бок спасёт.
func _special_lance(fwd: Vector3) -> int:
	var caught: int = 0
	for e in arena.hostiles_of(self):
		if e == null or not is_instance_valid(e):
			continue
		if not _in_special_line(e, fwd, _special_reach, 1.05):
			continue
		e.knock_vel += fwd * _special_knock
		_special_hit(e, 1.0, 0.0, {"ignore_block": true})
		caught += 1
	var tail: Vector3 = position + fwd * _special_reach
	arena.fx_beam(position + Vector3(0.0, 0.9, 0.0), tail + Vector3(0.0, 0.9, 0.0),
		Color(str(_special.get("trail", "fff0b8"))), 0.24, 0.13)
	arena.fx_dust(position + fwd * 0.8)
	arena.fx_dust(position + fwd * 1.8)
	arena.fx_ring(tail, 1.1, Color("ffd98a"))
	arena.fx_sparks(tail + Vector3(0.0, 1.0, 0.0), fwd, Color("fff0b8"))
	return caught


## «Бросок сети»: левая рука накрывает зону по курсору — враги в ней
## прикованы на 2 с, а трезубец в это же мгновение идёт добивающим выпадом.
func _special_net(fwd: Vector3) -> int:
	var dist: float = clampf(aim_point.distance_to(position), 1.0, _special_reach)
	var spot: Vector3 = position + fwd * dist
	spot.y = 0.0
	var net_r: float = _special_net_r if _special_net_r > 0.0 else 1.8
	arena.fx_net(spot, net_r, 2.0)
	var tangle_t: float = float(_special_slow.get("sec", 2.0))
	var tangle_k: float = float(_special_slow.get("factor", 0.25))
	var caught: int = 0
	for e in arena.hostiles_of(self):
		if e == null or not is_instance_valid(e):
			continue
		var flat: Vector3 = e.position - spot
		flat.y = 0.0
		# добивающий выпад трезубца — узким клином, сеть — по зоне
		var stabbed: bool = _in_special_arc(e, fwd, 55.0, _special_reach)
		if flat.length() > net_r + e.radius and not stabbed:
			continue
		if flat.length() <= net_r + e.radius:
			e.root(tangle_t)
			e.slow(tangle_t, tangle_k)
			caught += 1
		_special_hit(e, 1.0 if stabbed else 0.35, 0.15)
	arena.fx_ring(spot, net_r, Color("cfd8e6"))
	arena.fx_beam(position + Vector3(0.0, 1.1, 0.0), spot + Vector3(0.0, 1.1, 0.0),
		Color("d8ecff"), 0.2, 0.08)
	return caught


## «Сейсмический удар»: булава падает в песок — кольцо пыли и трещин
## подбрасывает и оглушает всех в 3 м.
func _special_slam(fwd: Vector3) -> int:
	var caught: int = 0
	var spot: Vector3 = position + fwd * 1.15
	for e in arena.hostiles_of(self):
		if e == null or not is_instance_valid(e):
			continue
		if not _in_special_arc(e, fwd, 360.0, _special_reach):
			continue
		var push: Vector3 = e.position - spot
		push.y = 0.0
		if push.length_squared() > 0.0001:
			e.knock_vel += push.normalized() * _special_knock
		e.stun(_special_stun)
		if _special_launch > 0.0:
			e.launch(_special_launch)
		_special_hit(e, 1.0, 0.25)
		caught += 1
	arena.fx_cracks(spot, _special_reach)
	arena.fx_ring(spot, _special_reach, Color("ffd98a"))
	arena.fx_ring(spot, _special_reach * 0.62, Color("fff3c4"))
	arena.fx_dust(spot)
	arena.fx_dust(spot + fwd * 0.6)
	return caught


## «Гладиаторский апперкот»: подшаг, взрыв снизу — враг уходит вверх и назад.
func _special_uppercut(fwd: Vector3) -> int:
	var caught: int = 0
	for e in arena.hostiles_of(self):
		if e == null or not is_instance_valid(e):
			continue
		if not _in_special_arc(e, fwd, _special_arc, _special_reach):
			continue
		e.knock_vel += fwd * _special_knock
		if _special_launch > 0.0:
			e.launch(_special_launch)
		e.stun(_special_stun)
		_special_hit(e, 1.0, 0.0)
		caught += 1
	arena.fx_arc(position, _special_reach * 0.8, 70.0, Color("ffd2b0"), 0.26, 0.45, -35.0)
	arena.fx_sparks(position + fwd * 1.1 + Vector3(0.0, 1.6, 0.0), Vector3.UP, Color("fff0d0"))
	arena.fx_dust(position + fwd * 0.7)
	return caught


## Кольцевой удар (вихрь клинка, наследие): всё вокруг, отбрасывание наружу.
func _special_ring(fwd: Vector3, gold: bool) -> int:
	var caught: int = 0
	for e in arena.hostiles_of(self):
		if e == null or not is_instance_valid(e):
			continue
		if not _in_special_arc(e, fwd, _special_arc, _special_reach):
			continue
		var push: Vector3 = e.position - position
		push.y = 0.0
		if push.length_squared() < 0.0001:
			push = fwd
		e.knock_vel += push.normalized() * _special_knock
		_special_hit(e, 1.0, 0.35)
		caught += 1
	if special_kind == "lunge":
		var tail: Vector3 = position + fwd * _special_reach
		arena.fx_dust(position + fwd * 1.2)
		arena.fx_ring(position + fwd * 0.9, _special_reach * 0.7, Color("ffb066"))
		arena.fx_beam(position + Vector3(0.0, 0.9, 0.0), tail + Vector3(0.0, 0.9, 0.0),
			Color("ffd7a0"), 0.22, 0.1)
	elif gold:
		arena.fx_ring(position, _special_reach * 0.85, Color("ffd98a"))
		arena.fx_ring(position, _special_reach * 0.55, Color("fff3c4"))
		arena.fx_arc(position, _special_reach * 0.9, 220.0, Color("ffd27a"), 0.3, 0.4, -110.0)
		arena.fx_dust(position)
	else:
		arena.fx_ring(position, _special_reach * 0.8, Color("ffb066"))
		arena.fx_dust(position)
	return caught


## Один удар спецудара: урон, отбрасывание и оглушение в одном месте, чтобы
## «по линии» и «по площади» отличались только выбором целей.
func _special_hit(e, mult: float = 1.0, knock_scale: float = 1.0,
		extra: Dictionary = {}) -> void:
	var opts: Dictionary = extra.duplicate()
	if _special_pierce:
		opts["ignore_block"] = true
	_hit_enemy(e, _special_dmg * mult, _special_knock * knock_scale, _special_stun, opts)


## Цель внутри клина от направления прицела (не от лица: спец ведут мышью).
func _in_special_arc(e, fwd: Vector3, arc_deg: float, reach: float) -> bool:
	var rel: Vector3 = e.position - position
	rel.y = 0.0
	var rad: float = 0.55
	if e.get("radius") != null:
		rad = float(e.get("radius"))
	if rel.length() > reach + rad:
		return false
	if arc_deg >= 359.0:
		return true
	if rel.length_squared() < 0.0001:
		return true
	var ang: float = rad_to_deg(absf(wrapf(atan2(rel.x, rel.z) - atan2(fwd.x, fwd.z), -PI, PI)))
	return ang <= arc_deg * 0.5


## Цель на линии: продольный отрезок длиной `reach` и полушриной `half_width`.
func _in_special_line(e, fwd: Vector3, reach: float, half_width: float) -> bool:
	var rel: Vector3 = e.position - position
	rel.y = 0.0
	var along: float = rel.dot(fwd)
	if along < -0.4 or along > reach:
		return false
	var lateral: Vector3 = rel - fwd * along
	var rad: float = 0.55
	if e.get("radius") != null:
		rad = float(e.get("radius"))
	return lateral.length() <= half_width + rad


## Куда смотрит мышь, выпрямленное по песку. Спецудары бьют по прицелу.
func _aim_flat() -> Vector3:
	var dir: Vector3 = aim_point - position
	dir.y = 0.0
	if dir.length_squared() < 0.0004:
		return forward()
	return dir.normalized()


## The board went up: the body snaps out with it.
func _on_shield_raised() -> void:
	if animator != null:
		animator.shield_raised()
	if arena != null:
		# the ring blooms on the board itself, not in front of the man
		var board: Vector3 = position + forward() * 0.45 + Vector3(0.0, 1.15, 0.0)
		var sh_node = rig.get("shield_node", null) if rig != null else null
		if sh_node != null and is_instance_valid(sh_node):
			board = sh_node.global_position
		arena.fx_ring(board, 0.55, Color("ffd27a"))
	SFXManager.play_front("swing_heavy", -12.0, 1.45)


## A blow landed on the board: 8 cm of recoil, sparks at the contact, a clang.
func _on_shield_hit(attacker, strength: float) -> void:
	if animator != null:
		animator.shield_hit(strength)
	if arena != null:
		var contact: Vector3 = position + forward() * 0.55 + Vector3(0.0, 1.25, 0.0)
		if attacker != null and is_instance_valid(attacker):
			contact = (contact + attacker.position + Vector3(0.0, 1.2, 0.0)) * 0.5
		arena.fx_sparks(contact, forward(), Color("ffe9b0"))
		arena.fx_ring(contact, 0.4, Color("ffd27a"))
	SFXManager.play_front("shield_block", -2.0, 1.06)


func _try_ability(slot: int) -> void:
	if run == null or slot >= run.abilities.size():
		return
	# E next to a broken foe is a Glory Strike, not an ability
	var marked = exec_target()
	if marked != null:
		_start_execution(marked)
		return
	if float(ability_cd[slot]) > 0.0:
		return
	var id = str(run.abilities[slot])
	var ab: Dictionary = Arsenal.get_ability(id)
	if ab.is_empty():
		return
	var rank := 1
	var rank_dmg := 1.0
	var rank_area := 1.0
	if run.has_method("ability_rank_of"):
		rank = int(run.ability_rank_of(id))
		rank_dmg = float(run.ability_rank_mult(id))
		rank_area = float(run.ability_rank_area(id))
	var cd = float(ab["cooldown"]) * run.cd_mult
	if run.has_method("ability_rank_cd"):
		cd *= float(run.ability_rank_cd(id))
	ability_cd[slot] = cd
	var kind = str(ab["kind"])
	var dmg = float(ab.get("damage", 0.0)) * run.dmg_mult * rank_dmg
	match kind:
		"burst":
			arena.damage_area(position, (float(ab["radius"]) * rank_area), dmg, self, float(ab["knock"]), 0.0)
			_cast("burst")
			arena.fx_ring(position, float(ab["radius"]), Color("ffd98a"))
			arena.fx_shake(0.35)
			SFXManager.play_front("brazier_burn", -6.0, 1.1)
		"buff":
			arena.damage_area(position, float(ab["radius"]), dmg, self, float(ab["knock"]), 0.3)
			add_fury(40.0)
			_cast("buff", 0.42)
			arena.add_buff(6.0, 1.3, 1.25)
			arena.fx_ring(position, float(ab["radius"]), Color("ff8a5a"))
			arena.banner(Loc.t("hud.crowd.roar"))
			SFXManager.play_front("crowd_cheer", -4.0, 1.0)
		"leap":
			var target_pos: Vector3 = arena.clamp_position(aim_point, radius + 0.2)
			var dist = position.distance_to(target_pos)
			if dist > (float(ab["leap"]) * rank_area):
				target_pos = position + (target_pos - position).normalized() * float(ab["leap"])
			invuln_t = 0.4
			_cast("leap", 0.30)
			position = target_pos
			arena.damage_area(position, float(ab["radius"]), dmg, self, float(ab["knock"]), float(ab["stun"]))
			arena.fx_ring(position, float(ab["radius"]), Color("ffb066"))
			arena.fx_shake(0.6)
			SFXManager.play_front("hit_blunt", -2.0, 0.9)
		"proj":
			var count = int(ab["count"])
			var to = aim_point - position
			to.y = 0.0
			var base_dir = to.normalized()
			var i = 0
			while i < count:
				var spread = (float(i) - float(count - 1) * 0.5) * 0.16
				var dir = base_dir.rotated(Vector3.UP, spread)
				arena.spawn_projectile(position + Vector3(0, 1.2, 0), dir, dmg, self, Color("d8c9a8"))
				i += 1
			_cast("proj")
			SFXManager.play_front("hit_pierce", -4.0, 0.95)
		"guard":
			guard_t = float(ab["duration"]) * rank_area
			_cast("guard", 0.38)
			arena.fx_ring(position, 1.6, Color("6ea8fe"))
			SFXManager.play_front("shield_block", -4.0, 0.9)
		"heal":
			heal(max_hp * float(ab["heal"]) * rank_dmg)
			_cast("heal", 0.38)
			leech_t = float(ab["duration"])
			arena.fx_ring(position, 1.4, Color("7fd07f"))
			SFXManager.play_ui("ui_economy", -8.0, 1.1)
		"cone":
			for e in arena.hostiles_of(self):
				if e != null and is_instance_valid(e) and in_arc(e, (float(ab["arc"]) * rank_area), (float(ab["range"]) * rank_area)):
					_hit_enemy(e, dmg, 3.0, float(ab["stun"]))
					e.slow(3.0, 0.6)
			_cast("cone")
			arena.fx_ring(position, float(ab["range"]) * 0.7, Color("d6c08a"))
			SFXManager.play_front("net_grapple", -2.0, 1.0)
		"bomb":
			_cast("bomb")
			arena.explode(aim_point, float(ab["radius"]), dmg, self, float(ab["burn"]))
			SFXManager.play_at("brazier_burn", aim_point, -2.0, 0.95)
		"summon":
			_cast("summon", 0.44)
			arena.summon_allies(int(ab["count"]), float(ab["duration"]), run.ally_power)
			SFXManager.play_front("crowd_cheer", -6.0, 1.05)
		_:
			pass
	arena.fx_shake(0.2)


func _try_berserk() -> void:
	# F on a broken foe executes; otherwise it is the fury button
	var marked = exec_target()
	if marked != null:
		_start_execution(marked)
		return
	if berserk_t > 0.0 or fury < 100.0:
		return
	fury = 0.0
	berserk_t = 6.0 + run.berserk_bonus
	_cast("berserk", 0.50)
	arena.fx_ring(position, 3.0, Color("e0553f"))
	arena.fx_shake(0.5)
	arena.banner(Loc.t("hud.berserk"))
	arena.fov_punch(3.0, 0.22)
	arena.fx_ring(position, 3.6, Color("ff7a3a"))
	SFXManager.play_front("berserk_dash", -2.0, 0.92)
	SFXManager.play_front("crowd_cheer", -5.0, 1.02)


func _try_shove() -> void:
	if shove_cd > 0.0:
		return
	shove_cd = SHOVE_COOLDOWN * run.shove_cd_mult
	_cast("shove", 0.30)
	var reach = 2.4
	var dir = forward()
	var pushed = false
	SFXManager.play_front("net_grapple", -8.0, 1.12)
	for e in arena.hostiles_of(self):
		if e == null or not is_instance_valid(e):
			continue
		if not in_arc(e, 120.0, reach):
			continue
		var res: Dictionary = e.take_damage(4.0 * run.dmg_mult, position, self, {"knock": 16.0, "stun": 0.5})
		if float(res.get("damage", 0.0)) > 0.0:
			pushed = true
			run.throws += 1
			var from_center: float = Vector2(e.position.x, e.position.z).length()
			if from_center > arena.arena_radius() - 2.2:
				e.take_damage(14.0 * run.dmg_mult, e.position + dir, self, {"ignore_block": true})
				arena.fx_tag(e.position + Vector3(0, 2.4, 0), "СТЕНА", Color("f0b64b"))
	if pushed:
		SFXManager.play_front("net_grapple", -3.0, 0.9)
		arena.fx_dust(position + dir * 1.2)


## Round 24: play a body for the ability that just fired. The effect is
## instant (so combat stays responsive); the pose is the readable follow-through.
func _cast(kind: String, time: float = 0.32) -> void:
	if in_attack() or state == "stagger" or state == "bash" or state == "execute":
		return
	cast_kind = kind
	cast_time = time
	_set_state("cast")
	state_t = 0.0


func add_fury(amount: float) -> void:
	fury = clampf(fury + amount, 0.0, 100.0)


func _check_parry(attacker) -> bool:
	if not blocking:
		return false
	var incoming: AttackData = null
	if attacker != null and attacker.has_method("current_attack"):
		incoming = attacker.current_attack()
	var outcome := "hit"
	if shield != null:
		if incoming == null:
			incoming = AttackPresets.light(0.4, 0.0)
		outcome = shield.resolve_hit(attacker, incoming)
	else:
		# legacy path: the 0.24 s hold rule
		if block_time <= 0.24:
			outcome = "parry"
	if outcome != "parry":
		return false
	run.parries += 1
	if attacker != null and attacker.has_method("take_damage"):
		var counter = float(run.weapon()["damage"]) * run.dmg_mult * 0.8
		attacker.take_damage(counter, position, self, {"ignore_block": true, "stun": 1.2})
	arena.hitstop(0.065)
	arena.fx_sparks(position + forward() * 1.0, forward(), Color("9be07a"))
	arena.fx_ring(position + forward() * 0.8, 1.7, Color("1cff85"))
	arena.fx_tag(position + Vector3(0, 2.6, 0), Loc.t("combat.parry"), Color("1cff85"))
	SFXManager.play_front("parry_perfect", -2.0, 1.0)
	# the perfect block is a weapon: thrown steel comes back doubled and the next
	# blow is a counter. The shockwave that scatters the ring is a talent — the
	# answer, not the greeting.
	arena.hitstop(0.07)
	arena.fov_punch(2.5)
	if Save.has_talent("parry_shockwave"):
		var radius_v := _talent_value("parry_shockwave", "radius", PARRY_RADIUS)
		var stun_s := _talent_value("parry_shockwave", "stun", 1.2)
		var wave_dmg: float = _talent_value("parry_shockwave", "damage", 20.0) * float(run.dmg_mult)
		var caught: int = arena.parry_shockwave(position, radius_v, self, stun_s, wave_dmg)
		if caught > 0:
			arena.fx_tag(position + Vector3(0, 3.1, 0), Loc.t("talents.proc.shockwave"), Color("5ef0c0"))
	counter_charge = COUNTER_MULT
	counter_t = COUNTER_WINDOW
	arena.fx_tag(position + Vector3(0, 3.1, 0), Loc.t("combat.counter_ready"), Color("9be07a"))
	add_fury(18.0)
	return true


func block_reduction() -> float:
	var base = 0.62 if shield_capable else 0.38
	if run != null:
		base += run.block_bonus
	return clampf(base, 0.0, 0.9)


## Оружие атакующего для выбора звука попадания (враг хранит weapon_kind).
func _attacker_weapon(attacker) -> String:
	if attacker != null and is_instance_valid(attacker) and attacker.has_method("sound_weapon_id"):
		var kind := str(attacker.sound_weapon_id())
		if not kind.is_empty():
			return kind
	return "mace"


func take_damage(amount: float, from_pos: Vector3, attacker = null, opts: Dictionary = {}) -> Dictionary:
	if guard_t > 0.0:
		amount *= 0.4
	var res: Dictionary = super.take_damage(amount, from_pos, attacker, opts)
	if float(res.get("damage", 0.0)) > 0.0:
		if run != null:
			run.on_player_hit()
		arena.fx_shake(0.35)
		hurt_flash_t = 0.35
		if bool(res.get("blocked", false)):
			# щит игрока: скутум глухой, парма звонче
			var wid := str(run.weapon().get("id", "gladius")) if run != null else "gladius"
			var parma := wid in ["hasta", "trident", "bow"]
			SFXManager.play_front("shield_block", -3.0, 1.04 if parma else 0.92)
			_berserk_thorns(attacker, float(res.get("damage", 0.0)))
		else:
			SFXManager.play_front(SFXManager.hit_sound(_attacker_weapon(attacker)), -4.0)
	return res


## «Холодная ярость»: in Berserk the shield answers. Every hit the guard swallows
## is thrown back into the attacker's face at a share of its own damage.
func _berserk_thorns(attacker, blocked_dmg: float) -> void:
	if blocked_dmg <= 0.0 or berserk_t <= 0.0:
		return
	if attacker == null or not is_instance_valid(attacker) or not attacker.has_method("take_damage"):
		return
	if not Save.has_talent("berserk_thorns"):
		return
	var pct := _talent_value("berserk_thorns", "reflect", 0.25)
	var back := blocked_dmg * pct
	if back <= 0.0:
		return
	attacker.take_damage(back, position, self, {"ignore_block": true, "knock": 2.5})
	if arena != null:
		arena.fx_sparks(attacker.position + Vector3(0.0, 1.3, 0.0), forward(), Color("ff8a5a"))
		arena.fx_tag(attacker.position + Vector3(0.0, 2.6, 0.0), Loc.t("talents.proc.thorns"), Color("ff8a5a"))


func die() -> void:
	# Two paths lead back from the sand: the barracks' «Феникс» upgrade and the
	# «Аватара Марса» talent. Both spend the one revive the run allows; the
	# talent adds the god's own rage on top.
	var talent_revive := Save.has_talent("phoenix_revive")
	if run != null and not run.phoenix_used and (run.phoenix or talent_revive):
		run.phoenix_used = true
		var hp_frac := 0.4
		var radius_v := 5.5
		var wave_dmg: float = 40.0 * float(run.dmg_mult)
		if talent_revive:
			hp_frac = _talent_value("phoenix_revive", "hp", 0.4)
			radius_v = _talent_value("phoenix_revive", "radius", 5.5)
			wave_dmg = _talent_value("phoenix_revive", "damage", 40.0) * maxf(1.0, float(run.dmg_mult))
		hp = max_hp * hp_frac
		alive = true
		state = "idle"
		blocking = false
		stun_t = 0.0
		invuln_t = 2.0
		_update_bar()
		arena.damage_area(position, radius_v, wave_dmg, self, 18.0, 1.2)
		arena.fx_dust(position)
		arena.fx_ring(position, radius_v, Color("ffd98a"))
		arena.fx_shake(0.8)
		if talent_revive:
			berserk_t = maxf(berserk_t, _talent_value("phoenix_revive", "berserk", 5.0))
			arena.fx_ring(position, 3.4, Color("e0553f"))
			arena.fx_tag(position + Vector3(0.0, 3.4, 0.0), Loc.t("talents.proc.mars"), Color("ffd166"))
			SFXManager.play_front("berserk_dash", -2.0)
		arena.banner(Loc.t("combat.phoenix"))
		SFXManager.play_ui("ui_economy", -1.0, 0.88)
		return
	super.die()


func _update_bar() -> void:
	pass
