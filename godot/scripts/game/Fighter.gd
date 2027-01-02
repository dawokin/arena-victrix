extends Node3D
## Base gladiator: a body built from primitives, procedural animation, damage,
## knockback, blocking, bleeding and death. Player and Enemy extend this.

const PackAssets = preload("res://scripts/game/PackAssets.gd")
const CharacterRig = preload("res://scripts/game/CharacterRigBuilder.gd")
const WeaponMesh = preload("res://scripts/game/WeaponMeshBuilder.gd")
const Animator = preload("res://scripts/game/ProceduralAnimator.gd")
const RagdollScript = preload("res://scripts/game/Ragdoll.gd")
const FxScript = preload("res://scripts/game/Fx.gd")
const ArsenalData = preload("res://scripts/data/Arsenal.gd")

signal died(fighter)

var arena = null
var faction: String = "enemy"
var is_player: bool = false
var is_ally: bool = false
var display_name: String = ""

var max_hp: float = 100.0
var hp: float = 100.0
var damage: float = 10.0
var move_speed: float = 5.0
var radius: float = 0.55
var attack_range: float = 2.2
var attack_arc: float = 100.0
var attack_windup: float = 0.6
## Round 35: how long the STRIKE beat lasts for THIS body — the animator's
## explosion scales with it, so 0 (unset) falls back to the old 75 ms.
var attack_strike: float = 0.0
var attack_recover: float = 0.7
var attack_cd: float = 1.5
var telegraph_driven: bool = false
var crit_chance: float = 0.05
var backstab_mult: float = 1.8
var armor_ward: float = 0.0
var body_scale: float = 1.0
var shield_capable: bool = false

var vel: Vector3 = Vector3.ZERO
var desired_vel: Vector3 = Vector3.ZERO
var knock_vel: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var state: String = "idle"
var state_t: float = 0.0
var attack_timer: float = 0.0
var stun_t: float = 0.0
var slow_t: float = 0.0
const HOP_GRAVITY := 22.0

var slow_factor: float = 1.0
## Round 35: 0 = free, > 0 = planted by a net (still able to swing).
var root_t: float = 0.0
## Round 35: подброс — вертикальная скорость тела для сейсмического удара и
## апперкота. Живёт на МОДЕЛИ, а не на `position`: логика боя остаётся на
## песке, а рэгдолл-подобный полёт виден.
var hop_y: float = 0.0
var hop_vel: float = 0.0
var bleed_t: float = 0.0
var bleed_dps: float = 0.0
var invuln_t: float = 0.0
var blocking: bool = false
var block_time: float = 0.0
var berserk_t: float = 0.0
var alive: bool = true
## Round 42 — «мёртвый не бьёт и не парируется». `is_dead` выводится из
## `alive`, поэтому второго источника правды нет и рассинхрона быть не может:
## любая система, спрашивающая `is_dead`, видит ровно то же, что и `alive`.
var is_dead: bool:
	get:
		return not alive
## Round 42 — годится ли тело как цель парирования (живо, есть hp, бьёт).
var is_parryable: bool = true
## Импульс последнего удара, которым тело ушло в рэгдолл (Н·с; 12–18 обычный,
## 22–30 крит / Q / таран). Считается в `take_damage`, применяется в `die()`.
var _death_force: float = 0.0
## Round 38: прошлая позиция чужого тела — из неё считается его скорость.
var _net_last_pos: Vector3 = Vector3.ZERO
var death_t: float = 0.0
var elite: bool = false
var trait_id: String = ""
var is_boss: bool = false

var model: Node3D
var torso: Node3D
var head: Node3D
var leg_l: Node3D
var leg_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var weapon_node: Node3D
var shield_node: Node3D
var fore_l: Node3D
var fore_r: Node3D
var cape_node: Node3D
var shadow_disc: MeshInstance3D
var arc_health: MeshInstance3D
var arc_stamina: MeshInstance3D
var _shield_yaw: float = 35.0
var _block_blend: float = 0.0
var _arc_hp_last: float = -1.0
var _arc_fury_last: float = -1.0
var weapon_mat: StandardMaterial3D
var bar_root: Node3D
var bar_fill: MeshInstance3D
var bar_mat: ShaderMaterial
var bar_width: float = 1.25
var ring_node: Node3D
var flash_mats: Array = []
var flash_t: float = 0.0
# ---- Round 47: статус-VFX ------------------------------------------------
# Правило, которое нельзя ломать: эффект (поджог, лёд, яд, кровотечение, стан,
# берсерк) виден РОВНО столько, сколько тикает его таймер. Базовый материал
# тела не перекрашивается: поверх мешей ставится один общий на бойца
# `material_overlay`, а огонь и искры — дочерние частицы. `clear_status_vfx()`
# снимает оверлей в `null` и гасит частицы, поэтому «вечной» перекраски нет.
const STATUS_VFX := {
	"burn": {"color": "ff7a24", "energy": 2.4, "particles": "flame"},
	"stun": {"color": "ffe89a", "energy": 1.9, "particles": "motes"},
	"berserk": {"color": "ff3b2e", "energy": 2.0, "particles": "motes"},
	"frost": {"color": "7fd0ff", "energy": 1.6, "particles": "motes"},
	"poison": {"color": "8ce05a", "energy": 1.4, "particles": "motes"},
	"bleed": {"color": "d63a2e", "energy": 1.0, "particles": "drops"},
	"root": {"color": "c9c2a8", "energy": 0.9, "particles": "motes"},
}
## Когда эффектов несколько, оверлей получает самый «громкий»; остальные видны
## своими частицами. Порядок — приоритет.
const STATUS_PRIORITY := ["burn", "stun", "berserk", "frost", "poison", "bleed", "root"]
## Мигание оверлея: те самые 15–25 % яркости из брифа.
const STATUS_FLICKER_MIN := 0.15
const STATUS_FLICKER_MAX := 0.25
const STATUS_FLICKER_HZ := 6.5
var status_vfx: Dictionary = {}
var _status_mat: StandardMaterial3D = null
var _status_meshes: Array = []
var _status_particles: Dictionary = {}
var _status_clock: float = 0.0
## Seconds of hazard immunity after a spawn: a fighter that materialises next to
## a brazier keeps a full pool, but a deliberate blow still lands.
var spawn_grace: float = 0.0
## Seconds of spawn invulnerability. Unlike `spawn_grace` (hazards only) this
## also swallows environment blows — a brazier collision, another body's hitbox
## — but a deliberate weapon strike still lands, so a fresh spawn is not a ghost.
var spawn_invuln: float = 0.0
## Colour of the hit flash and of the body recoil. Set by `hit_flash()`: white-hot
## for a crit or a parry, orange-red for an ordinary blow.
var flash_color: Color = Color(1.0, 0.35, 0.25)
var _flash_dur: float = 0.1
var hit_lean: float = 0.0
const FLASH_TIME := 0.1
## Round 42 — границы импульса, которым удар отправляет тело в рэгдолл.
const RAGDOLL_FORCE_MIN := 12.0
const RAGDOLL_FORCE_MAX := 30.0
## The last blow that landed was a brazier's fire. The «Пироман Колизея» talent
## reads this in `die()`: a body that burns to death explodes into sparks.
var last_hit_brazier: bool = false

var _run_phase: float = 0.0
var _base_colors: Array = []
var _fade_t: float = 0.0
var rig: Dictionary = {}
var animator = null
## Round 49 — боевые клипы из `.glb` (`scripts/game/CombatClips.gd`):
## скелет со скином и именованные дорожки поверх процедурного аниматора.
## Пока файлов нет или боец не в ударе, `clip_weight` = 0 и тело целиком
## принадлежит аниматору — как до раунда.
var combat_clips: CombatClips = null
var combat_clips_pending: bool = true
var clip_weight: float = 0.0
var clip_name: String = ""
var clip_moved: int = 0
## Round 52 — окна клипов тела: сколько ещё секунд живёт каждый клип.
## До этого раунда подмешивались только удары и смерть, а стойка, шаг, вскрик
## от удара, парирование и победа лежали в библиотеке мёртвым грузом.
const HIT_REACT_TIME := 0.30
const PARRY_CLIP_TIME := 0.26
const VICTORY_TIME := 1.10
## Сколько секунд боец должен простоять, чтобы включилась клиповая стойка:
## сразу после шага или удара тело ещё дышит процедурно.
const IDLE_CLIP_DWELL := 0.35
## Насколько сильно клиповая стойка забирает тело у аниматора (0…1).
const IDLE_CLIP_WEIGHT := 0.35
## Метров в секунду: ниже — стоим, выше — шагаем клипом.
const WALK_CLIP_SPEED := 0.35
var hit_react_t: float = 0.0
var parry_clip_t: float = 0.0
var victory_t: float = 0.0
var idle_dwell: float = 0.0
## Фаза клиповой ходьбы: набирается из реальной скорости, поэтому шаг не
## скользит на месте и не «бежит» медленнее, чем тело.
var walk_phase: float = 0.0
var weapon_kind: String = "sword"
## Round 37 — длина клинка и цвет отделки запоминаются при сборке тела: при
## смене оружия в забеге меш пересобирается из этих же чисел, а не из cfg.
var weapon_len: float = 0.95
var trim_color: Color = Color("d9c8a8")
var skin_color: Color = Color("c9986a")
## Round 35 — профиль оружия из Arsenal (темп, хват, шлейф, спецудар) и то,
## чем занята левая рука: щит, древко или второй кулак.
var weapon_profile: Dictionary = {}
var left_mode: String = "shield"
var two_hand: bool = false
## Which blow of the three-hit chain is next (1..3). The animator turns it into
## the right cut: right-to-left, the reverse, or the overhead finisher.
var attack_index: int = 1
## Round 24: a short "cast" state for abilities, the shield charge and the
## execution — the animator reads these to play the matching body.
var cast_kind: String = ""
var cast_time: float = 0.32
## Round 32: which shape the Q special takes — a turn of the blade or a lunge
## with a shaft. The animator and the controller both read it.
var special_kind: String = "whirl"
var ragdoll: Node3D = null
var _palette: Dictionary = {}
var _death_dir: Vector3 = Vector3.ZERO
## Sword trail: the last few blade positions, drawn as one ribbon in world space.
## `top_level` keeps it out of the rig transform, so the smear stays where the
## blade actually swept instead of spinning with the arm.
## Round 32: the gold ring on the scutum's rim. Shown only while the tap block
## is up, so the 0.4 s window is something the player can SEE.
var shield_glint: MeshInstance3D = null
var glint_mat: StandardMaterial3D = null
var _glint_t: float = 0.0
## Round 48 — шлейф клинка стал узлом `WeaponTrail3D` (`scripts/vfx/`):
## геометрию, выборку точек и затухание считает он, боец решает только когда
## лента горит и каким цветом.
var trail: WeaponTrail3D = null
var _trail_flash: Color = Color(0, 0, 0, 0)
var _trail_flash_t: float = 0.0
## Colour the ribbon is painted with: warm gold-white for a plain swing, emerald
## for the empowered counter, crimson in berserk. Transparent = faction default.
var trail_tint: Color = Color(0, 0, 0, 0)
## How long the blade keeps leaving a smear, and how long a crit/parry colour
## sticks to the next swings.
const TRAIL_SWING := 0.16
const TRAIL_FLASH_HOLD := 0.28


func setup(cfg: Dictionary) -> void:
	faction = str(cfg.get("faction", "enemy"))
	is_player = bool(cfg.get("is_player", false))
	is_ally = bool(cfg.get("is_ally", false))
	display_name = str(cfg.get("name", ""))
	max_hp = float(cfg.get("hp", 100.0))
	hp = max_hp
	damage = float(cfg.get("damage", 10.0))
	move_speed = float(cfg.get("speed", 5.0))
	radius = float(cfg.get("radius", 0.55))
	attack_range = float(cfg.get("range", 2.2))
	attack_arc = float(cfg.get("arc", 100.0))
	attack_windup = float(cfg.get("windup", 0.6))
	attack_recover = float(cfg.get("recover", 0.7))
	attack_cd = float(cfg.get("cooldown", 1.5))
	crit_chance = float(cfg.get("crit", 0.05))
	backstab_mult = float(cfg.get("backstab", 1.8))
	armor_ward = float(cfg.get("ward", 0.0))
	shield_capable = bool(cfg.get("shield", false))
	body_scale = float(cfg.get("scale", 1.0))
	trait_id = str(cfg.get("trait_key", ""))
	elite = bool(cfg.get("elite", false))
	is_boss = bool(cfg.get("boss", false))
	yaw = float(cfg.get("yaw", 0.0))
	_build_body(cfg)
	_update_bar()


func _process(delta: float) -> void:
	if not alive:
		_death_tick(delta)
		return
	# Round 38 — кооп: чужое тело не думает и не ходит само. Позицию, поворот,
	# состояние и hp ему присылает владелец через MultiplayerSynchronizer, а мы
	# только доигрываем анимацию и полоску, чтобы он не стоял истуканом.
	if is_net_remote():
		_net_remote_tick(delta)
		return
	_tick_timers(delta)
	_think(delta)
	_move(delta)
	_animate(delta)
	_update_bar()
	_update_floor_arcs()


func _tick_timers(delta: float) -> void:
	attack_timer = maxf(0.0, attack_timer - delta)
	invuln_t = maxf(0.0, invuln_t - delta)
	state_t += delta
	if stun_t > 0.0:
		stun_t = maxf(0.0, stun_t - delta)
		if stun_t <= 0.0 and state == "stagger":
			_set_state("idle")
	if root_t > 0.0:
		root_t = maxf(0.0, root_t - delta)
	if hop_vel > 0.0 or hop_y > 0.0:
		hop_y = maxf(0.0, hop_y + hop_vel * delta)
		hop_vel -= HOP_GRAVITY * delta
		if hop_y <= 0.0:
			hop_y = 0.0
			hop_vel = 0.0
		if model != null and alive:
			model.position.y = hop_y
	if slow_t > 0.0:
		slow_t = maxf(0.0, slow_t - delta)
		if slow_t <= 0.0:
			slow_factor = 1.0
	if bleed_t > 0.0:
		bleed_t = maxf(0.0, bleed_t - delta)
		_apply_bleed(delta)
	if berserk_t > 0.0:
		berserk_t = maxf(0.0, berserk_t - delta)
	_tick_status_vfx(delta)
	if spawn_grace > 0.0:
		spawn_grace = maxf(0.0, spawn_grace - delta)
	if spawn_invuln > 0.0:
		spawn_invuln = maxf(0.0, spawn_invuln - delta)
	if flash_t > 0.0:
		flash_t = maxf(0.0, flash_t - delta)
		if flash_t <= 0.0:
			_clear_flash()
		else:
			# smooth decay instead of a hard cut back to the base colour
			var k: float = clampf(flash_t / maxf(_flash_dur, 0.001), 0.0, 1.0)
			var i_m = 0
			while i_m < flash_mats.size():
				var mat: StandardMaterial3D = flash_mats[i_m]
				if i_m < _base_colors.size():
					mat.albedo_color = (_base_colors[i_m] as Color).lerp(flash_color, k * 0.85)
				i_m += 1
	# Round 52 — окна клипов тела. Каждое окно живёт своей секундой и гаснет
	# само, поэтому клип не может «залипнуть» ни на смерти, ни на паузе.
	if hit_react_t > 0.0:
		hit_react_t = maxf(0.0, hit_react_t - delta)
	if parry_clip_t > 0.0:
		parry_clip_t = maxf(0.0, parry_clip_t - delta)
	if victory_t > 0.0:
		victory_t = maxf(0.0, victory_t - delta)
	var speed_now: float = Vector2(desired_vel.x, desired_vel.z).length()
	if state == "idle" and not blocking and speed_now < WALK_CLIP_SPEED:
		idle_dwell += delta
	else:
		idle_dwell = 0.0
	if speed_now >= WALK_CLIP_SPEED:
		# один оборот клипа ходьбы на 1.6 м пути: так нога ставится в песок,
		# а не молотит воздух на любой скорости
		walk_phase += speed_now * delta * 1.6
	if hit_lean > 0.0:
		hit_lean = maxf(0.0, hit_lean - delta * 3.6)
		if model != null:
			model.rotation.x = -hit_lean
	if blocking:
		block_time += delta
	# the blow's clock: three beats for everyone, and the gladiator overrides it
	# with the full chain (wind-up, strike, hold, combo window, soft return)
	_tick_attack_state(delta)
	if state == "cast":
		if state_t >= maxf(0.18, cast_time):
			_set_state("idle")
	elif state == "dash":
		if state_t >= 0.22:
			_set_state("idle")


## The blow's own clock. The default is the plain three-beat swing every enemy
## and every ability pose uses; a telegraph component owns the wind-up instead
## when `telegraph_driven` is set.
func _tick_attack_state(_delta: float) -> void:
	if state == "windup":
		if state_t >= attack_windup and not telegraph_driven:
			_set_state("strike")
			_on_strike()
	elif state == "strike":
		if state_t >= 0.16:
			_set_state("recover")
	elif state == "recover":
		if state_t >= attack_recover:
			_set_state("idle")
			# a frenzy (kill streak, blessing) shortens the swing recovery
			var speed_up: float = 1.0
			if arena != null and arena.has_method("buff_attack_speed"):
				speed_up = maxf(0.2, float(arena.buff_attack_speed()))
			attack_timer = attack_cd / speed_up


## True while the fighter is committed to a blow. For the gladiator that is the
## whole chain — wind-up, strike, the held follow-through, the combo window and
## the soft walk home — because the arm is still in the fight in all of them.
func in_attack() -> bool:
	return state == "windup" or state == "strike" or state == "recover" \
		or state == "recovery_hold" or state == "combo_window" or state == "return_idle"


## Which side the current blow comes from: 0 = the pose table's own default
## (enemies, abilities), 1 = right→left, −1 = left→right.
func anim_side() -> int:
	return 0


## Round 35 — длительность фазы STRIKE у этого бойца. Аниматор растягивает
## «взрыв» клинка ровно на неё, поэтому кулачный удар в 0.05 с не режется
## пополам, а лабрис в 0.09 с не успевает «схлопнуться».
func anim_strike() -> float:
	# Round 35: у врага и у гейм-мастера фаза удара одна — базовая;
	# игрок подменяет её темпом текущего оружия (см. GladiatorController).
	return attack_strike if attack_strike > 0.0 else 0.075


## How far the blade has walked home during RETURN_TO_IDLE, 0..1.
func anim_return() -> float:
	return 0.0


## Round 30 — where the head points while the body does something else, in
## radians relative to the body's forward axis. The base fighter simply looks
## straight ahead; the gladiator watches the mouse and the enemies watch him.
func anim_look() -> float:
	return 0.0


## Waiting fighters glance around; the player's eyes are on the cursor already,
## so his head must not wander off it.
func anim_micro_look() -> bool:
	return not is_player


func _apply_bleed(delta: float) -> void:
	var dmg = bleed_dps * delta
	hp -= dmg
	if hp <= 0.0:
		hp = 0.0
		die()
	elif not is_player and hp < max_hp:
		pass


## Round 51 — РАЗДЕЛЕНИЕ. Раньше враги ехали в одну точку и складывались в
## одну модель: толпа шла как один боец. Теперь каждый отталкивается от соседей
## в радиусе 2.5 м, и волна приходит дугой, а не монолитом.
const SEPARATION_RADIUS := 2.5
const SEPARATION_PUSH := 3.4
const SEPARATION_FALLOFF := 0.6


## Сила расталкивания от соседей того же боя (в м/с). Игрока не толкают: он и
## так центр схватки, а «уезжающий» под ногами пол — худшее из ощущений.
func _separation_vel() -> Vector3:
	if is_player or arena == null or knock_vel.length_squared() > 4.0:
		return Vector3.ZERO
	var push := Vector3.ZERO
	for other in arena.fighters:
		if other == null or other == self or not is_instance_valid(other):
			continue
		if not other.has_method("is_alive") or not other.is_alive():
			continue
		var d: Vector3 = position - other.position
		d.y = 0.0
		var dist: float = d.length()
		if dist >= SEPARATION_RADIUS or dist < 0.0001:
			continue
		var k: float = 1.0 - dist / SEPARATION_RADIUS
		push += d.normalized() * (SEPARATION_PUSH * k + SEPARATION_FALLOFF)
	return push


func _move(delta: float) -> void:
	if stun_t > 0.0 or root_t > 0.0:
		desired_vel = Vector3.ZERO
	var speed_mul = slow_factor
	if berserk_t > 0.0:
		speed_mul *= 1.22
	var walk = desired_vel * speed_mul + _separation_vel()
	var total = walk + knock_vel
	position += total * delta
	position.y = 0.0
	knock_vel = knock_vel.move_toward(Vector3.ZERO, 24.0 * delta)
	if arena != null and arena.has_method("clamp_position"):
		position = arena.clamp_position(position, radius)


func _animate(delta: float) -> void:
	if model == null:
		return
	_update_trail(delta)
	if animator == null:
		animator = Animator.new(rig, weapon_kind, is_player, is_ally, weapon_profile)
	animator.update(delta, {
		"state": state,
		"state_t": state_t,
		"blocking": blocking,
		"vel": Vector3(desired_vel.x + knock_vel.x, 0.0, desired_vel.z + knock_vel.z),
		"max_speed": move_speed,
		"yaw": yaw,
		"windup": attack_windup,
		"strike": anim_strike(),
		"recover": attack_recover,
		"berserk": berserk_t > 0.0,
		"alive": alive,
		"combo": attack_index,
		"combo_side": anim_side(),
		"return_t": anim_return(),
		# round 30: the living idle — where the eyes go and how hurt the man is
		"look": anim_look(),
		"micro_look": anim_micro_look(),
		"hp_frac": hp_fraction(),
		"cast": cast_kind,
		"cast_time": cast_time,
		# round 32: the whirl and the shield glint
		"special_kind": special_kind,
	})
	# Round 49 — клип удара подмешивается ПОВЕРХ аниматора: аниматор
	# держит стойку и ходьбу, клип ведёт руку, корпус и голову в окне удара.
	_apply_combat_clip(delta)

	if state == "windup":
		var parryable = _is_parryable()
		_set_weapon_glow(Color("6bff9c") if parryable else Color("ff5a4a"), 0.9)
	else:
		_set_weapon_glow(Color("000000"), 0.0)
	_update_shield_glint(delta)


## Round 52 — какой клип и в какой момент играет прямо сейчас. Раньше здесь
## были только удары; теперь сюда же приходят стойка, шаг, вскрик от удара,
## парирование и победа — все пять клипов, что лежали в библиотеке без дела.
## Пусто — тело целиком принадлежит процедурному аниматору.
##
## Приоритет: удар (боевой жест важнее всего) → парирование → победа →
## вскрик → шаг → стойка. Вес — насколько сильно клип забирает у аниматора.
func clip_state() -> Dictionary:
	if combat_clips == null:
		return {}
	if state in ["windup", "strike", "recover", "recovery_hold",
			"combo_window", "return_idle"]:
		# Телеграф владеет замахом и сам рисует позу-предупреждение: клип в этом
		# окне с ним не спорит, иначе игрок теряет подсказку, когда бить.
		if state == "windup" and telegraph_driven:
			return {}
		var strike_clip: String = CombatClips.attack_clip(weapon_kind, attack_index)
		if strike_clip == "" or not combat_clips.has(strike_clip):
			return {}
		return {"name": strike_clip,
			"time": _clip_time_in_phase(combat_clips.duration(strike_clip)),
			"weight": 1.0}
	# Короткий ответ щита: парирование читается телом, а не одной искрой.
	if parry_clip_t > 0.0 and combat_clips.has("parry"):
		var parry_len: float = combat_clips.duration("parry")
		return {"name": "parry",
			"time": parry_len * (1.0 - clampf(parry_clip_t / PARRY_CLIP_TIME, 0.0, 1.0)),
			"weight": 0.85}
	# Волна зачищена: тело выдыхает и поднимает клинок.
	if victory_t > 0.0 and combat_clips.has("victory"):
		var win_len: float = combat_clips.duration("victory")
		return {"name": "victory",
			"time": win_len * (1.0 - clampf(victory_t / VICTORY_TIME, 0.0, 1.0)),
			"weight": 0.9}
	# Пропущенный удар: голова и корпус дёргаются в клипе, а не только в цифре.
	if hit_react_t > 0.0 and combat_clips.has("hit_react"):
		var react_len: float = combat_clips.duration("hit_react")
		return {"name": "hit_react",
			"time": react_len * (1.0 - clampf(hit_react_t / HIT_REACT_TIME, 0.0, 1.0)),
			"weight": 0.8}
	# Стойка и шаг — только на своих ногах и только вне боя.
	if state == "idle" and not blocking:
		var speed_now: float = Vector2(desired_vel.x, desired_vel.z).length()
		if speed_now >= WALK_CLIP_SPEED and combat_clips.has("walk_combat"):
			var walk_len: float = combat_clips.duration("walk_combat")
			var gait: float = clampf(speed_now / maxf(move_speed, 0.1), 0.0, 1.0)
			# Время берётся из фазы процедурных ног, а не из своего счётчика:
			# две ходьбы идут в ногу, и шаг читается как один, а не как драка
			# двух циклов. Свой счётчик нужен только до первого кадра аниматора.
			var stride_phase: float = walk_phase
			if animator != null:
				stride_phase = float(animator.phase)
			var walk_t: float = fposmod(stride_phase, TAU) / TAU * walk_len
			return {"name": "walk_combat",
				"time": CombatClips.wrap_time("walk_combat", walk_t, walk_len),
				"weight": clampf(0.30 + gait * 0.25, 0.0, 0.55)}
		if idle_dwell >= IDLE_CLIP_DWELL and combat_clips.has("idle_combat"):
			var idle_len: float = combat_clips.duration("idle_combat")
			# Вес намеренно небольшой: клип даёт стойке вес и покачивание, но
			# оставляет аниматору взгляд на противника и микро-движения головы.
			return {"name": "idle_combat",
				"time": CombatClips.wrap_time("idle_combat", idle_dwell, idle_len),
				"weight": IDLE_CLIP_WEIGHT}
	return {}


## Кнопка «парирование удалась»: клип ответа щита. Зовётся из `take_damage`,
## когда щит поймал удар в окно.
func play_parry_clip() -> void:
	parry_clip_t = PARRY_CLIP_TIME


## Победа: клип торжества на зачищенной волне (и по контракту толпы, и в
## обучении). Длительность — длина клипа `victory`, чтобы окно не пережило позу.
func celebrate(seconds: float = VICTORY_TIME) -> void:
	if not alive:
		return
	hit_react_t = 0.0
	victory_t = maxf(victory_t, maxf(seconds, 0.1))


## Фаза FSM → момент внутри клипа. Замах, взмах и восстановление растягиваются
## на свою долю клипа, поэтому клип идёт в ногу с боем при любой длине замаха,
## а его хвост держится, пока идёт окно комбо.
func _clip_time_in_phase(length: float) -> float:
	if length <= 0.0:
		return 0.0
	var windup_end: float = length * CombatClips.WINDUP_PHASE
	var strike_end: float = length * CombatClips.STRIKE_PHASE
	match state:
		"windup":
			return clampf(state_t / maxf(attack_windup, 0.01), 0.0, 1.0) * windup_end
		"strike":
			return lerpf(windup_end, strike_end,
				clampf(state_t / maxf(anim_strike(), 0.01), 0.0, 1.0))
		_:
			return lerpf(strike_end, length,
				clampf(state_t / maxf(attack_recover, 0.01), 0.0, 1.0))


## Клип подмешивается поверх аниматора: вес 0 — чистый аниматор, 1 — чистый
## клип. Взвод и сброс плавные (8 единиц в секунду), поэтому переход не рвёт
## позу: аниматор каждый кадр пишет своё, а клип подтягивает к себе.
func _apply_combat_clip(delta: float) -> void:
	_ensure_combat_clips()
	if combat_clips == null or rig.is_empty():
		return
	var clip: Dictionary = clip_state()
	if clip.is_empty():
		clip_weight = maxf(0.0, clip_weight - delta * 10.0)
		clip_moved = 0
		if clip_weight <= 0.0:
			clip_name = ""
		return
	var name: String = str(clip["name"])
	var target: float = clampf(float(clip.get("weight", 1.0)), 0.0, 1.0)
	# Между семьями клипов вес падает в ноль, внутри семьи — тянется дальше:
	# цепочка из трёх ударов не «моргает», а переход «шаг → удар» не рвёт позу.
	if clip_name != "" and CombatClips.family(name) != CombatClips.family(clip_name):
		clip_weight = 0.0
	var rate: float = 8.0 if target >= clip_weight else 12.0
	clip_weight = move_toward(clip_weight, target, delta * rate)
	clip_name = name
	clip_moved = combat_clips.apply(rig, name, float(clip["time"]), clip_weight)


## Клип смерти доводит тело до последней позы, и физика забирает его уже
## оттуда: рэгдолл собирается по текущим трансформам рига, поэтому труп падает
## из позы клипа, а не из боевой стойки.
func _apply_death_pose() -> void:
	_ensure_combat_clips()
	if combat_clips == null or not combat_clips.has("death"):
		return
	var length: float = combat_clips.duration("death")
	if length <= 0.0:
		return
	clip_name = "death"
	clip_weight = 1.0
	clip_moved = combat_clips.apply(rig, "death", length * 0.9, 1.0)


## Набор клипов ленивый: тело могло быть пересобрано (смена оружия), и папка у
## новой школы своя.
func _ensure_combat_clips() -> void:
	if not combat_clips_pending:
		return
	combat_clips_pending = false
	combat_clips = CombatClips.create(weapon_kind, self)


func _reset_combat_clips() -> void:
	if combat_clips != null:
		combat_clips.dispose()
	combat_clips = null
	combat_clips_pending = true
	clip_weight = 0.0
	clip_name = ""
	clip_moved = 0


## Round 32: the rim of the scutum burns gold while the tap block holds. The
## pulse is 7 Hz — fast enough to read as an alarm, slow enough to see.
func _update_shield_glint(delta: float) -> void:
	if shield_glint == null:
		return
	var on: bool = blocking and alive and is_player
	shield_glint.visible = on
	if not on:
		_glint_t = 0.0
		return
	_glint_t += delta
	var pulse: float = 0.55 + 0.45 * sin(_glint_t * TAU * 7.0)
	if glint_mat != null:
		glint_mat.albedo_color = Color(1.0, 0.80 + 0.12 * pulse, 0.28 + 0.22 * pulse, pulse)


## Шлейф клинка. Саму ленту ведёт `WeaponTrail3D` (`res://scripts/vfx/`): он
## сэмплирует маркеры оружия `TrailBase`/`TrailTip`, старит точки и строит
## треугольную полосу. Боец отвечает только за две вещи: КОГДА лента горит
## (строго окно удара) и КАКИМ цветом (золото / оранжевый крит / зелёный
## парируемый удар). Стан, смерть и парирование гасят её сразу.
func _build_trail() -> void:
	if trail != null and is_instance_valid(trail):
		return
	trail = WeaponTrail3D.new()
	trail.name = "WeaponTrail"
	trail.lifetime = 0.20
	trail.max_points = 26
	trail.min_sample_distance = 0.035
	add_child(trail)
	# Round 48 — плагин растит ленту как аддитивную альфу: на песке такие слои
	# не пишут глубину (правило проекта, иначе лента мерцает о собственные точки)
	var tmat := trail.material_override as StandardMaterial3D
	if tmat != null:
		tmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_bind_trail_points()


## Точки привязки живут в меше оружия и пересобираются вместе с ним (смена
## оружия), поэтому ссылки берутся заново по именам маркеров.
func _bind_trail_points() -> void:
	if trail == null or weapon_node == null:
		return
	var base := weapon_node.find_child("TrailBase", true, false) as Node3D
	var tip := weapon_node.find_child("TrailTip", true, false) as Node3D
	if base != null and tip != null:
		trail.base_point = base
		trail.tip_point = tip


func _update_trail(delta: float) -> void:
	if trail == null or not is_instance_valid(trail):
		_build_trail()
	if trail == null:
		return
	if trail.base_point == null or not is_instance_valid(trail.base_point):
		_bind_trail_points()
	_trail_flash_t = maxf(0.0, _trail_flash_t - delta)
	if not is_alive() or stun_t > 0.0:
		# удар прерван: лента обрывается сразу, а не доигрывает за мёртвым
		trail.emitting = false
		trail.clear_trail()
		return
	_apply_trail_preset()
	trail.emitting = _trail_window()


## Окно удара: сам взмах (не замах и не откат). У спецудара — его собственная
## раскадровка, поэтому лента идёт ровно там, где идёт лезвие.
func _trail_window() -> bool:
	if state == "strike" and state_t < TRAIL_SWING:
		return true
	if state == "special" and special_kind != "net":
		var tl: Dictionary = ArsenalData.special_timeline(special_kind)
		var from_t: float = float(tl["charge"])
		var to_t: float = from_t + float(tl["strike"])
		return state_t >= from_t and state_t <= to_t
	return false


## Пресет ленты на этот кадр. Порядок старшинства: свежая вспышка (крит или
## парирование), затем парируемый удар противника, затем цвет школы.
func _apply_trail_preset() -> void:
	if trail == null:
		return
	if _trail_flash_t > 0.0 and _trail_flash.a > 0.01:
		trail.trail_color = _trail_flash
	elif state == "strike" and _is_parryable():
		trail.set_preset_parry()
	elif trail_tint.a > 0.01:
		trail.trail_color = trail_tint
	else:
		trail.trail_color = trail_color()


## Короткая вспышка цвета: крит — оранжевый, парирование — зелёный. Держится
## `hold` секунд, чтобы попасть в сам взмах, а не только в кадр удара.
func flash_trail(color: Color, hold: float = TRAIL_FLASH_HOLD) -> void:
	_trail_flash = color
	_trail_flash_t = maxf(0.0, hold)
	if trail == null:
		_build_trail()
	if trail != null:
		trail.trail_color = color


## Гасит ленту немедленно (стан, смерть, парирование, смена оружия).
func clear_trail() -> void:
	if trail != null and is_instance_valid(trail):
		trail.emitting = false
		trail.clear_trail()
	_trail_flash_t = 0.0


func trail_emitting() -> bool:
	return trail != null and is_instance_valid(trail) and trail.emitting


func trail_point_count() -> int:
	if trail == null or not is_instance_valid(trail):
		return 0
	return trail._samples.size()


## Ручной тик ленты: в игре её крутит собственный `_process` узла, а тесты и
## скриншот-инструмент двигают кадр сами.
func trail_step(delta: float) -> void:
	if trail != null and is_instance_valid(trail):
		trail._process(delta)


## The ribbon's colour: the gladiator's own tint wins, otherwise the weapon
## school (falcata crimson, trident ice, labrys ember-gold), then the faction
## palette — gold preset for the player, ember for enemies, steel for allies.
func trail_color() -> Color:
	if trail_tint.a > 0.01:
		return trail_tint
	if state == "special":
		# round 32: the whirl paints a gold ring around the waist
		return WeaponTrail3D.COLOR_NORMAL
	if is_player:
		if weapon_profile.has("trail"):
			var trd: Variant = weapon_profile["trail"]
			if typeof(trd) == TYPE_DICTIONARY and (trd as Dictionary).has("color"):
				return Color(str((trd as Dictionary)["color"]))
		return WeaponTrail3D.COLOR_NORMAL
	if is_ally:
		return Color("9fd8ff")
	return Color("ffb08a")


func notify_hit_reaction(blocked: bool, strength: float = 1.0) -> void:
	# Round 52: тело получает клип-реакцию, а не только наклон в цифре. Сильный
	# удар держит клип дольше — но окно всегда короче, чем у парирования.
	hit_react_t = maxf(hit_react_t, HIT_REACT_TIME * clampf(strength, 0.6, 1.2))
	if animator == null:
		return
	if blocked:
		animator.on_block_hit(strength)
	else:
		animator.on_damage(strength)


func _death_tick(delta: float) -> void:
	death_t += delta
	if model != null and model.visible:
		var k = clampf(death_t / 0.45, 0.0, 1.0)
		model.rotation.x = -PI * 0.47 * ease(k, 0.6)
		model.position.y = -0.25 * k
	_fade_t += delta
	if _fade_t > 5.0:
		queue_free()


func _think(_delta: float) -> void:
	desired_vel = Vector3.ZERO


func _on_strike() -> void:
	pass


func _is_parryable() -> bool:
	return true


# ---------------------------------------------------------------- combat

func forward() -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw))


func face_towards(point: Vector3) -> void:
	var d = point - position
	d.y = 0.0
	if d.length_squared() < 0.0001:
		return
	yaw = atan2(d.x, d.z)


func turn_towards(point: Vector3, delta: float, speed: float = 9.0) -> void:
	var d = point - position
	d.y = 0.0
	if d.length_squared() < 0.0001:
		return
	var target = atan2(d.x, d.z)
	yaw = lerp_angle(yaw, target, clampf(speed * delta, 0.0, 1.0))


func in_arc(target: Node3D, arc_deg: float, reach: float) -> bool:
	if target == null:
		return false
	var d = target.position - position
	d.y = 0.0
	var dist = d.length()
	var extra = 0.0
	if "radius" in target:
		extra = float(target.get("radius"))
	if dist > reach + extra:
		return false
	if arc_deg >= 359.0:
		return true
	var dir = d.normalized()
	var ang = rad_to_deg(forward().angle_to(dir))
	return ang <= arc_deg * 0.5


## Приём урона от чужой машины. Сервер бьёт любого, гость — только врагов
## (их телом владеет сервер) и своё собственное тело; чужого игрока трогать
## нельзя, иначе один гость мог бы «убить» второго в обход боя.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_apply_damage(amount: float, from_pos: Vector3, opts: Dictionary) -> void:
	if not NetworkManager.is_online():
		return
	var from := multiplayer.get_remote_sender_id()
	var owner_id := get_multiplayer_authority()
	if from != 1 and owner_id != 1 and from != owner_id:
		return
	# тело чужое — значит, решать не нам: иначе урон уйдёт по кругу
	if is_net_remote():
		return
	take_damage(amount, from_pos, null, opts)


## Round 38 — сетевое тело. Владелец (тот, у кого `is_multiplayer_authority()`)
## симулирует бойца целиком; остальные получают его состояние синхронизатором.
## В соло `coop_active()` ложно, поэтому обе функции — просто `false`.
func is_net_remote() -> bool:
	return NetworkManager.coop_active() and not is_multiplayer_authority()


## Владеет ли этим телом СЕРВЕР: враги и волны принадлежат хосту, поэтому на
## гостевой машине они только отображаются.
func is_net_owned_by_server() -> bool:
	return NetworkManager.coop_active() and get_multiplayer_authority() == 1


func _net_remote_tick(delta: float) -> void:
	# смерть приходит числом: hp доехал по сети, ragdoll — уже локальная работа
	if hp <= 0.0 and alive:
		die()
		return
	# Скорость чужого тела читается из его смещения за кадр: без этого ноги
	# стоят, а тело едет по песку — аниматор берёт темп именно из `desired_vel`
	if delta > 0.0001:
		var moved := position - _net_last_pos
		moved.y = 0.0
		desired_vel = moved / delta
	_net_last_pos = position
	_tick_timers(delta)
	_animate(delta)
	_update_bar()
	_update_floor_arcs()


## Один `MultiplayerSynchronizer` на тело: свойства перечислены списком, чтобы
## сетевой контракт бойца был виден рядом с его состоянием, а не в .tscn.
func _setup_net_sync(props: Array) -> void:
	if not NetworkManager.coop_active() or props.is_empty():
		return
	if get_node_or_null("NetSync") != null:
		return
	var sync := MultiplayerSynchronizer.new()
	sync.name = "NetSync"
	var cfg := SceneReplicationConfig.new()
	for raw in props:
		var path := NodePath(".:" + str(raw))
		cfg.add_property(path)
		# spawn: попадает в стартовый пакет (поздний гость видит бойца целиком)
		cfg.property_set_spawn(path, true)
		# always: состояние едет каждый сетевой тик, а не по изменению — у FSM
		# половина полей (state_t) меняется постоянно
		cfg.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
		cfg.property_set_sync(path, true)
	sync.scene_replication_config = cfg
	sync.set_multiplayer_authority(get_multiplayer_authority())
	add_child(sync)
	# стартовая точка для скорости: боец появляется уже в своей позе
	_net_last_pos = position


func take_damage(amount: float, from_pos: Vector3, attacker = null, opts: Dictionary = {}) -> Dictionary:
	# Round 38 — урон применяет ВЛАДЕЛЕЦ тела. Если тело чужое (враг на сервере
	# или напарник, которого бьёт ИИ хоста), запрос уходит ему, а мы возвращаем
	# оптимистичный ответ: искры и цифры рисуются в кадре удара, а не через
	# полсекунды, когда вернётся пакет.
	if is_net_remote():
		rpc_id(get_multiplayer_authority(), "_rpc_apply_damage", amount, from_pos, opts)
		return {"damage": amount, "blocked": false, "parried": false, "remote": true}
	var res = {"damage": 0.0, "blocked": false, "parried": false}
	last_hit_brazier = bool(opts.get("brazier", false))
	# Round 42: мёртвое тело не получает урон и не запускает реакций — иначе
	# добивание трупа перезапускало `die()` и плодило рэгдоллов
	if not combat_active() or invuln_t > 0.0:
		return res
	# environment damage (hazard ticks, body collisions) can never shave a
	# bar that just spawned; a weapon blow from a fighter still lands
	if spawn_invuln > 0.0 and (attacker == null or attacker == self):
		return res
	var dmg = amount
	var dir = from_pos - position
	dir.y = 0.0
	var frontal = false
	if dir.length_squared() > 0.0001:
		frontal = forward().dot(dir.normalized()) > 0.1
	if blocking and frontal and not bool(opts.get("ignore_block", false)):
		if _check_parry(attacker, opts):
			res["parried"] = true
			if attacker != null and attacker.has_method("on_parried"):
				attacker.on_parried(self)
			_spawn_parry_fx()
			play_parry_clip()
			return res
		dmg *= 1.0 - block_reduction()
		res["blocked"] = true
	dmg *= 1.0 - clampf(armor_ward, 0.0, 0.8)
	hp -= dmg
	res["damage"] = dmg
	# secondary motion: shield recoil when blocking, torso recoil on a clean hit
	notify_hit_reaction(bool(res["blocked"]), clampf(dmg / 18.0, 0.45, 2.0))
	if dir.length_squared() > 0.0001:
		_death_dir = -dir.normalized()   # knock the corpse away from the blow
	# Round 42 — сила, с которой труп полетит: обычный удар 12–18, крит/Q/таран
	# 22–30. Считается здесь, потому что только тут известны и урон, и толчок.
	_death_force = clampf(8.0 + dmg * 0.35 + float(opts.get("knock", 0.0)) * 0.6,
		RAGDOLL_FORCE_MIN, RAGDOLL_FORCE_MAX)
	var hot: bool = bool(opts.get("crit", false)) or bool(opts.get("backstab", false))
	hit_flash(Color(1.0, 0.95, 0.7) if hot else Color(1.0, 0.35, 0.25))
	# the body gives way: a short backward recoil that settles on its own
	hit_lean = clampf(dmg / 26.0, 0.30, 1.0) * 0.30
	var knock = float(opts.get("knock", 0.0))
	if knock > 0.0 and dir.length_squared() > 0.0001:
		knock_vel += dir.normalized() * -knock
	var stun = float(opts.get("stun", 0.0))
	if stun > 0.0:
		stun(stun)
	if arena != null and arena.has_method("on_fighter_damaged"):
		arena.on_fighter_damaged(self, dmg, from_pos, res)
	if hp <= 0.0:
		hp = 0.0
		# Round 42 — смерть уносит НАПРАВЛЕНИЕ и силу удара: рэгдолл падает
		# от последнего попадания, а не проседает на месте
		die(_death_dir, _death_force)
	return res


## Round 42 — в базовом теле парирования нет, но сигнатура общая: подкласс
## получает и атакующего, и опции удара (снаряд парируется без правила FSM).
func _check_parry(_attacker, _opts: Dictionary = {}) -> bool:
	return false


func block_reduction() -> float:
	return 0.55 if shield_capable else 0.35


func _spawn_parry_fx() -> void:
	if arena != null and arena.has_method("fx_parry"):
		arena.fx_parry(position + Vector3(0, 1.2, 0))


func on_parried(_by) -> void:
	stun(0.9)


## Round 35 — подброс: тело получает вертикальный импульс и падает обратно.
func launch(power: float) -> void:
	if power <= 0.0 or is_dead:
		return
	hop_vel = maxf(hop_vel, power)


func stun(seconds: float) -> void:
	if seconds <= 0.0 or is_dead:
		return
	stun_t = maxf(stun_t, seconds)
	set_status_vfx("stun", seconds)
	# Round 48 — прерванный удар не дорисовывает ленту
	clear_trail()
	blocking = false
	_set_state("stagger")
	state_t = 0.0


## Round 35 — сеть. `root` не станит: боец продолжает драться, но с места не
## сходит, пока сеть на нём. Отдельно от `slow`, потому что `slow` уже
## ограничен снизу множителем 0.15 и до нуля его не опустить.
func root(seconds: float) -> void:
	if is_dead:
		return
	root_t = maxf(root_t, seconds)
	set_status_vfx("root", seconds)


func slow(seconds: float, factor: float) -> void:
	if is_dead:
		return
	slow_t = maxf(slow_t, seconds)
	slow_factor = minf(slow_factor, clamped_factor(factor))
	set_status_vfx("frost", seconds)


func clamped_factor(value: float) -> float:
	return clampf(value, 0.15, 1.0)


func apply_bleed(dps: float, seconds: float) -> void:
	bleed_dps = maxf(bleed_dps, dps)
	bleed_t = maxf(bleed_t, seconds)
	set_status_vfx("bleed", seconds)


## Round 47 — поджог: урон идёт кровотечением, а визуал — огнём. Отдельный вход,
## чтобы костёр, взрыв жаровни и «Солнечный диск» жгли одинаково.
func apply_burn(dps: float, seconds: float) -> void:
	apply_bleed(dps, seconds)
	set_status_vfx("burn", seconds)


func heal(amount: float) -> void:
	if not alive:
		return
	hp = minf(max_hp, hp + amount)
	_update_bar()


func set_blocking(value: bool) -> void:
	if not combat_active():
		blocking = false
		return
	if value and blocking:
		return
	blocking = value
	block_time = 0.0
	if value:
		_set_state("block")
		state_t = 0.0


func _set_state(next: String) -> void:
	state = next
	state_t = 0.0


## Round 42 — смерть с направлением и силой удара. Обе части необязательны:
## старые вызовы `die()` (кровотечение, сеть, конец забега) работают как раньше
## и получают удар «по умолчанию» из последнего попадания.
func die(hit_dir: Vector3 = Vector3.ZERO, hit_force: float = 0.0) -> void:
	if not alive:
		return
	alive = false
	# Round 48 — мёртвый клинок не оставляет следа
	clear_trail()
	# Round 51 — и мёртвый доспех не светится: свечение от огня и перегрева
	# гасится вместе с телом, а не уезжает в рэгдолл оранжевым.
	_clear_heat_glow()
	# Round 42 — СНАЧАЛА бой выключается целиком (одна точка правды), и только
	# потом тело уходит в физику: иначе отложенный удар телеграфа успевал
	# долететь до игрока уже после смерти.
	_combat_shutdown()
	death_t = 0.0
	_fade_t = 0.0
	bar_root.visible = false
	# hand the body over to physics: the procedural model is hidden and eleven
	# jointed rigid bodies take its place, inheriting the killing blow
	if ragdoll == null and model != null and arena != null:
		# Round 49 — сначала клип смерти доводит тело до последней позы, и
		# только потом физика забирает его: рэгдолл собирается по текущим
		# трансформам рига, поэтому поза клипа становится позой трупа.
		_apply_death_pose()
		var dir: Vector3 = hit_dir
		if dir.length_squared() < 0.0001:
			dir = _death_dir
		if dir.length_squared() < 0.0001:
			dir = forward()
		var force: float = hit_force
		if force <= 0.0:
			force = _death_force if _death_force > 0.0 else 15.0
		ragdoll = RagdollScript.spawn(arena, rig, dir.normalized(), _palette,
			clampf(force, RAGDOLL_FORCE_MIN, RAGDOLL_FORCE_MAX))
	model.visible = false
	if shadow_disc != null:
		shadow_disc.visible = false
	if ring_node != null:
		ring_node.visible = false
	if arc_health != null:
		arc_health.visible = false
	if arc_stamina != null:
		arc_stamina.visible = false
	# своя смерть — плоским голосом (камера в ~20 м, 3D-голос там глохнет)
	if is_player:
		SFXManager.play_front("hit_backstab", -3.0, 0.94)
	else:
		SFXManager.play_at("hit_backstab", position + Vector3(0, 1.0, 0), -3.0, 0.94)
	died.emit(self)
	if arena != null and arena.has_method("on_fighter_died"):
		arena.on_fighter_died(self)


## Round 42 — полное выключение боя в ОДНОМ месте. Всё, что может сработать
## с задержкой, обнуляется здесь: таймеры удара, состояние FSM, блок, скорости,
## подсветка клинка, хитбоксы. Подклассы добавляют своё через хук
## `_on_dead_combat_shutdown()` (враг гасит телеграф и слот атаки, игрок —
## заряд парирования), и ни один из них не переопределяет порядок.
func _combat_shutdown() -> void:
	blocking = false
	block_time = 0.0
	is_parryable = false
	attack_timer = 0.0
	stun_t = 0.0
	root_t = 0.0
	slow_t = 0.0
	slow_factor = 1.0
	berserk_t = 0.0
	invuln_t = 0.0
	desired_vel = Vector3.ZERO
	knock_vel = Vector3.ZERO
	hop_vel = 0.0
	state = "dead"
	state_t = 0.0
	clear_all_status_vfx()
	_set_weapon_glow(Color("000000"), 0.0)
	_disable_hitboxes()
	_on_dead_combat_shutdown()


## Hook for subclasses: everything role-specific that must stop on death.
func _on_dead_combat_shutdown() -> void:
	pass


## Round 42 — у мёртвого тела не остаётся ни одного живого Area3D: ни щит, ни
## будущие триггеры оружия не могут ни поймать, ни выдать удар. Настройки
## дублируются отложенно: смерть может прийти изнутри физического шага.
func _disable_hitboxes() -> void:
	for node in find_children("*", "Area3D", true, false):
		var area: Area3D = node
		area.monitoring = false
		area.monitorable = false
		if area.is_inside_tree():
			area.set_deferred("monitoring", false)
			area.set_deferred("monitorable", false)
	for node2 in find_children("*", "CollisionShape3D", true, false):
		var shape: CollisionShape3D = node2
		if shape.get_parent() is Area3D:
			shape.set_deferred("disabled", true)


## Оружие, которым боец бьёт: по нему выбирается звук попадания.
func sound_weapon_id() -> String:
	return weapon_kind


func is_alive() -> bool:
	return alive


## Round 42 — единственная проверка «можно ли этому телу драться». Всё, что
## может сработать с задержкой (отложенный удар телеграфа, отложенный урон,
## парирование), обязано спросить её ПЕРВОЙ строкой. Мёртвое тело отвечает
## `false` мгновенно, ещё до того как рэгдолл возьмёт геометрию.
func combat_active() -> bool:
	return alive and hp > 0.0


func hp_fraction() -> float:
	if max_hp <= 0.0:
		return 0.0
	return clampf(hp / max_hp, 0.0, 1.0)


# ---------------------------------------------------------------- visuals

func _mesh_of(mesh: Mesh, color: Color, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	mi.mesh = mesh
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	mat.metallic = 0.05
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	flash_mats.append(mat)
	_base_colors.append(color)
	return mi


func _capsule(radius_v: float, height_v: float, color: Color, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var m = CapsuleMesh.new()
	m.radius = radius_v
	m.height = height_v
	m.radial_segments = 10
	m.rings = 4
	return _mesh_of(m, color, pos, parent)


## Round 37 — СМЕНА ОРУЖИЯ В ЗАБЕГЕ.
##
## Одна функция меняет всё, что делает оружие оружием:
##   1. меш в правом сокете: старый сразу удаляется, новый строится
## Round 45 — меш из пака приезжает со своими материалами. Их надо продублировать
## и подписать под вспышку урона, иначе удар перестанет подсвечивать клинок и щит.
## Идёт ли бой на учебном полигоне (там деревянное оружие).
func _in_training() -> bool:
	if arena == null:
		return false
	return bool(arena.get("training_mode"))


func _register_pack_flash(node: Node3D) -> void:
	if node == null:
		return
	for pair in PackAssets.flash_materials(node):
		var arr: Array = pair
		flash_mats.append(arr[0])
		_base_colors.append(arr[1])


##      `WeaponMeshBuilder.build_weapon(weapon_kind)`;
##   2. хват: базисы сокета, стража и блока пересчитываются
##      `CharacterRigBuilder.apply_grip` по `grip` профиля;
##   3. левая рука: щит, двуручный хват или цестус — по `left`/`two_hand`;
##   4. боевая стойка и позы ударов: аниматор пересобирается из профиля
##      (`pattern`, `two_hand`, `left`), поэтому MOVE/IDLE тоже новые;
##   5. цифры: урон, дальность, дуга, крит, замах и откат.
## Хитбокс, темп и звук серии читаются из `run.weapon()` в момент удара, так что
## после этой функции они тоже новые — второго места правды нет.
func equip_weapon(cfg: Dictionary) -> void:
	if model == null or weapon_node == null:
		return
	weapon_kind = str(cfg.get("weapon", "sword"))
	# Round 49: у новой школы своя папка клипов — набор перезагрузится
	_reset_combat_clips()
	var prof: Variant = cfg.get("profile", {})
	weapon_profile = prof if typeof(prof) == TYPE_DICTIONARY else {}
	left_mode = str(cfg.get("left", CharacterRig.left_mode_for(weapon_kind)))
	two_hand = bool(cfg.get("two_hand", left_mode == "grip"))
	weapon_len = float(cfg.get("weapon_len", weapon_len))
	# ---- цифры бойца
	damage = float(cfg.get("damage", damage))
	attack_range = float(cfg.get("range", attack_range))
	attack_arc = float(cfg.get("arc", attack_arc))
	attack_cd = float(cfg.get("cooldown", attack_cd))
	attack_windup = float(cfg.get("windup", attack_windup))
	attack_recover = float(cfg.get("recover", attack_recover))
	crit_chance = float(cfg.get("crit", crit_chance))
	# скорость забега тоже читается из того же рецепта: смена оружия не должна
	# оставить чужой темп шага
	move_speed = float(cfg.get("speed", move_speed))
	shield_capable = bool(cfg.get("shield", shield_capable))
	# ---- 1. хват
	CharacterRig.apply_grip(rig, cfg)
	# ---- 2. меш: старый убирается сразу, новый встаёт в тот же сокет
	_clear_socket(weapon_node, "")
	WeaponMesh.build_weapon(weapon_kind, weapon_len, weapon_node, weapon_mat, trim_color)
	_register_pack_flash(weapon_node)
	# Round 48 — новый меш принёс новые маркеры шлейфа: лента берёт их заново
	clear_trail()
	_bind_trail_points()
	# ---- 3. левая рука
	if shield_node != null:
		# блик по кромке щита — отдельный узел, он переживает пересборку доски
		_clear_socket(shield_node, "RimGlint")
		var has_shield: bool = (shield_capable or is_player) and left_mode == "shield" and not two_hand
		shield_node.visible = has_shield
		if has_shield:
			# Round 46: стиль щита под оружие правой руки — из одного места
			var style := WeaponMesh.shield_style_for(weapon_kind)
			var cloth := Color("b3121a") if is_player else (Color("1e3a8a") if is_ally else Color("00000000"))
			WeaponMesh.build_shield(style, shield_node, cloth)
			_register_pack_flash(shield_node)
	var hand_l: Node3D = rig.get("hand_l", null)
	if hand_l != null:
		var old_cestus := hand_l.get_node_or_null("Cestus")
		if old_cestus != null:
			old_cestus.queue_free()
		if left_mode == "fist":
			WeaponMesh.build_cestus(hand_l, skin_color, trim_color)
	# ---- 4. стойка и удары: аниматор пересобирается из нового профиля
	animator = null
	# старый след не имеет права дожить до нового оружия: он принадлежал
	# прежней ленте и прежнему цвету
	clear_trail()
	attack_index = 1
	_set_state("idle")
	state_t = 0.0


## Дочерние меши сокета сносятся одним движением; `keep` защищает узел блика
## щита, который живёт дольше доски.
func _clear_socket(socket: Node3D, keep: String) -> void:
	for child in socket.get_children():
		if keep != "" and str(child.name) == keep:
			continue
		socket.remove_child(child)
		child.queue_free()


func _box(size: Vector3, color: Color, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var m = BoxMesh.new()
	m.size = size
	return _mesh_of(m, color, pos, parent)


func _sphere(radius_v: float, color: Color, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var m = SphereMesh.new()
	m.radius = radius_v
	m.height = radius_v * 2.0
	m.radial_segments = 12
	m.rings = 6
	return _mesh_of(m, color, pos, parent)


func _build_body(cfg: Dictionary) -> void:
	var trim = Color(str(cfg.get("trim", "d9c8a8")))
	weapon_len = float(cfg.get("weapon_len", 0.95))
	trim_color = trim
	skin_color = Color(str(cfg.get("skin", "c9986a")))

	weapon_kind = str(cfg.get("weapon", "sword"))
	weapon_profile = cfg.get("profile", {}) if typeof(cfg.get("profile", {})) == TYPE_DICTIONARY else {}
	left_mode = str(cfg.get("left", CharacterRig.left_mode_for(weapon_kind)))
	two_hand = bool(cfg.get("two_hand", left_mode == "grip"))
	rig = CharacterRig.build(cfg)
	# Round 49: тело пересобрали — клипы переезжают вместе с ним
	_reset_combat_clips()
	model = rig["model"]
	model.scale = Vector3.ONE * body_scale
	add_child(model)

	torso = rig["torso"]
	head = rig["head"]
	leg_l = rig["leg_l"]
	leg_r = rig["leg_r"]
	arm_l = rig["arm_l"]
	arm_r = rig["arm_r"]
	fore_l = rig["fore_l"]
	fore_r = rig["fore_r"]
	cape_node = rig["cape"]
	weapon_node = rig["weapon_node"]
	shield_glint = rig.get("shield_glint", null)
	glint_mat = rig.get("glint_mat", null)
	shield_node = rig["shield_node"]
	flash_mats = rig["materials"]
	_base_colors = rig["base_colors"]
	_status_meshes.clear()
	_palette = rig.get("palette", {})
	# The corpse rebuilds the shield from the palette, so the fighter's own board
	# colour has to travel with it: a dead ally keeps a blue scutum, a dead enemy
	# the regulation crimson instead of a white slab.
	if is_ally:
		_palette["shield"] = Color("1e3a8a")
	else:
		_palette["shield"] = WeaponMesh.SCUTUM_RED

	# ---- weapon in the right palm
	weapon_mat = StandardMaterial3D.new()
	weapon_mat.albedo_color = Color("b9c6d8")
	weapon_mat.metallic = 0.85
	weapon_mat.roughness = 0.26
	weapon_mat.emission_enabled = true
	weapon_mat.emission = Color(0, 0, 0)
	weapon_mat.emission_energy_multiplier = 0.0
	flash_mats.append(weapon_mat)
	_base_colors.append(Color("b9c6d8"))
	_status_meshes.clear()
	# Round 45 — учебный полигон: болванчики бьют деревянным рудисом из пака,
	# игрок остаётся при своём оружии (иначе рушились бы проверки клинка)
	var mesh_kind: String = weapon_kind
	if not is_player and _in_training():
		mesh_kind = "rudis"
	WeaponMesh.build_weapon(mesh_kind, weapon_len, weapon_node, weapon_mat, trim)
	_register_pack_flash(weapon_node)
	_bind_trail_points()

	# ---- shield in the left hand (round 35: только если левая рука свободна)
	var has_shield: bool = (shield_capable or is_player) and left_mode == "shield" and not two_hand
	if has_shield:
		var shield_style = WeaponMesh.shield_style_for(weapon_kind)
		var cloth = Color("00000000")
		if is_player:
			cloth = Color("b3121a")
		elif is_ally:
			cloth = Color("1e3a8a")
		WeaponMesh.build_shield(shield_style, shield_node, cloth)
		_register_pack_flash(shield_node)
	else:
		shield_node.visible = false
	# ---- цестус: накладка на левый кулак, второй рукой бьют так же
	if left_mode == "fist":
		var left_hand: Node3D = rig.get("hand_l", null)
		if left_hand != null:
			WeaponMesh.build_cestus(left_hand, Color(str(cfg.get("skin", "c9986a"))), trim)

	# ---- contact shadow keeps the fighter planted on the sand
	shadow_disc = CharacterRig.contact_shadow(radius * 1.15, self)

	# ---- floor arcs under the player (health + stamina)
	if is_player:
		_arc_hp_last = -1.0
		_arc_fury_last = -1.0
		arc_health = _make_arc(Color("22c55e"), 0.86)
		arc_stamina = _make_arc(Color("38bdf8"), 1.02)

	# ---- hit ring used for elites / bosses
	ring_node = Node3D.new()
	var ring = TorusMesh.new()
	ring.inner_radius = 0.62
	ring.outer_radius = 0.72
	ring.rings = 16
	ring.ring_segments = 6
	var rm = MeshInstance3D.new()
	rm.mesh = ring
	var rmat = StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color("ff5a4a")
	rmat.emission_enabled = true
	rmat.emission = Color("ff5a4a")
	rmat.emission_energy_multiplier = 1.4
	rm.material_override = rmat
	# Round 37: кольцо элиты — на ступени маркеров лестницы, а не «на глаз»
	rm.position = Vector3(0, 0.040, 0)
	rmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	rmat.render_priority = 33
	rm.scale = Vector3(1, 0.6, 1)
	ring_node.add_child(rm)
	ring_node.visible = elite or is_boss
	if is_boss:
		rmat.albedo_color = Color("ffcc4d")
		rmat.emission = Color("ffcc4d")
	add_child(ring_node)

	_build_health_bar()


func _make_arc(color: Color, radius_v: float) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	var m = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mi.material_override = m
	m.render_priority = FxScript.PRIO_ARC
	mi.mesh = CharacterRig.arc_ribbon(radius_v, 0.11, TAU)
	mi.position = Vector3(0, FxScript.Y_ARC, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _update_floor_arcs() -> void:
	if arc_health == null or arc_stamina == null:
		return
	var hp_frac = hp_fraction()
	if absf(hp_frac - _arc_hp_last) > 0.03:
		_arc_hp_last = hp_frac
		arc_health.mesh = CharacterRig.arc_ribbon(0.86, 0.11, TAU * clampf(hp_frac, 0.001, 1.0))
	var fury_frac = 0.0
	if is_player and arena != null and arena.player != null:
		fury_frac = clampf(float(arena.player.fury) / 100.0, 0.0, 1.0)
	if absf(fury_frac - _arc_fury_last) > 0.03:
		_arc_fury_last = fury_frac
		arc_stamina.mesh = CharacterRig.arc_ribbon(1.02, 0.11, TAU * clampf(fury_frac, 0.001, 1.0))


func _set_weapon_glow(color: Color, energy: float) -> void:
	if weapon_mat == null:
		return
	weapon_mat.emission = color
	weapon_mat.emission_energy_multiplier = energy


func _build_health_bar() -> void:
	bar_root = Node3D.new()
	bar_root.position = Vector3(0, 2.25 + (0.35 if is_boss else 0.0), 0)
	# the camera is a fixed 75° rig, so the plate simply leans back to face it;
	# no billboarding means no basis rewrite and no drift of the fill
	bar_root.rotation_degrees = Vector3(-75.0, 0.0, 0.0)
	add_child(bar_root)
	bar_width = 1.45 if is_boss else 1.15

	var quad := QuadMesh.new()
	quad.size = Vector2(bar_width, 0.17)
	var plate := MeshInstance3D.new()
	plate.name = "HealthPlate"
	plate.mesh = quad
	bar_mat = ShaderMaterial.new()
	var shader: Shader = load("res://shaders/health_bar.gdshader") as Shader
	if shader != null:
		bar_mat.shader = shader
	bar_mat.set_shader_parameter("fill", 1.0)
	bar_mat.set_shader_parameter("tint", _bar_tint())
	plate.material_override = bar_mat
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar_root.add_child(plate)
	bar_fill = plate
	bar_root.visible = false


func _bar_tint() -> Color:
	if is_boss:
		return Color("ffcc4d")
	if is_ally or is_player:
		return Color("7fd07f")
	return Color("e0553f")


## Re-asserts the bar after the spawn modifiers are applied: max_hp first, then
## hp, then the UI. Called by the arena right after `configure`.
func refresh_health_bar() -> void:
	hp = clampf(hp, 0.0, max_hp)
	_update_bar()


## Fill is a shader uniform, so it always matches hp / max_hp exactly: the old
## bar scaled a billboarded quad, whose basis is rewritten every frame, and the
## fill drifted away from the real value.
func _update_bar() -> void:
	if bar_mat == null:
		return
	var frac: float = hp_fraction()
	bar_mat.set_shader_parameter("fill", frac)
	bar_mat.set_shader_parameter("tint", Color("ff7a5a") if frac < 0.34 and not is_boss else _bar_tint())
	if bar_root != null:
		bar_root.visible = alive and (not is_player) and (frac < 0.999 or is_boss or is_ally)


func _apply_flash() -> void:
	for i in flash_mats.size():
		var mat: StandardMaterial3D = flash_mats[i]
		mat.albedo_color = flash_color


## White-hot or orange-red hit flash with a smooth fade. `take_damage` picks the
## colour; anything else (parry, execute) can call it directly.
## Снять нагрев доспеха и статусные оверлеи (огонь, стан, кровь) с тела.
func _clear_heat_glow() -> void:
	var heat_node = get_node_or_null("ArmorHeat")
	if heat_node != null and heat_node.has_method("reset_heat"):
		heat_node.reset_heat()
	clear_all_status_vfx()


func hit_flash(color: Color, duration: float = FLASH_TIME) -> void:
	flash_color = color
	_flash_dur = maxf(0.02, duration)
	flash_t = _flash_dur
	_apply_flash()


func _clear_flash() -> void:
	for i in flash_mats.size():
		var mat: StandardMaterial3D = flash_mats[i]
		if i < _base_colors.size():
			mat.albedo_color = _base_colors[i]


func flash() -> void:
	hit_flash(Color(1.0, 0.82, 0.72))


# ------------------------------------------------- Round 47: статус-VFX ------

## id активных эффектов (для теста и для отладки).
func status_vfx_ids() -> Array:
	return status_vfx.keys()


func has_status_vfx(id: String) -> bool:
	return status_vfx.has(id)


## Сколько секунд эффекту осталось; 0 — эффекта нет.
func status_vfx_seconds(id: String) -> float:
	if not status_vfx.has(id):
		return 0.0
	return float((status_vfx[id] as Dictionary).get("t", 0.0))


## Включает эффект или продлевает уже идущий. Один вход для всех статусов.
func set_status_vfx(id: String, seconds: float) -> void:
	if is_dead or seconds <= 0.0 or not STATUS_VFX.has(id):
		return
	if status_vfx.has(id):
		var rec: Dictionary = status_vfx[id]
		rec["t"] = maxf(float(rec.get("t", 0.0)), seconds)
	else:
		status_vfx[id] = {"t": seconds}
		_status_particles[id] = _make_status_particles(id)
	_refresh_status_overlay()


## Снимает ОДИН эффект: частицы гаснут и освобождаются, оверлей пересобирается
## из оставшихся (или уходит в `null`, если не осталось ни одного).
func clear_status_vfx(id: String) -> void:
	if not status_vfx.has(id):
		return
	status_vfx.erase(id)
	var node = _status_particles.get(id, null)
	_status_particles.erase(id)
	if node != null and is_instance_valid(node):
		if node is GPUParticles3D:
			(node as GPUParticles3D).emitting = false
		node.queue_free()
	_refresh_status_overlay()


## Смерть, очистка волны, конец забега — всё проходит здесь.
func clear_all_status_vfx() -> void:
	for id_v in status_vfx.keys():
		clear_status_vfx(str(id_v))
	status_vfx.clear()
	_status_particles.clear()
	_refresh_status_overlay()


func _top_status() -> String:
	for id in STATUS_PRIORITY:
		if status_vfx.has(id):
			return id
	return ""


func _status_body_meshes() -> Array:
	if not _status_meshes.is_empty():
		return _status_meshes
	if model == null:
		return _status_meshes
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or not is_instance_valid(mi):
			continue
		# только тело, оружие и щит: их материалы лежат в `flash_mats`, поэтому
		# блики, следы и полоски под оверлей не попадают
		if mi.material_override != null and flash_mats.has(mi.material_override):
			_status_meshes.append(mi)
	return _status_meshes


## Ставит (или полностью снимает) оверлей тела. Материал тела не меняется.
func _refresh_status_overlay() -> void:
	var top := _top_status()
	if top == "":
		if _status_mat != null:
			for mi_v in _status_meshes:
				var mi_old := mi_v as MeshInstance3D
				if mi_old != null and is_instance_valid(mi_old) and mi_old.material_overlay == _status_mat:
					mi_old.material_overlay = null
			_status_mat = null
		return
	var def: Dictionary = STATUS_VFX[top]
	var col := Color(str(def["color"]))
	if _status_mat == null:
		_status_mat = StandardMaterial3D.new()
		_status_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_status_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_status_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_status_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_status_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_status_mat.disable_receive_shadows = true
		_status_mat.emission_enabled = true
	var flicker: float = 0.5 + 0.5 * sin(_status_clock * TAU * STATUS_FLICKER_HZ)
	_status_mat.albedo_color = Color(col.r, col.g, col.b,
		lerpf(STATUS_FLICKER_MIN, STATUS_FLICKER_MAX, flicker))
	_status_mat.emission = col
	_status_mat.emission_energy_multiplier = float(def["energy"])
	for mi_v in _status_body_meshes():
		var mi := mi_v as MeshInstance3D
		if mi != null and is_instance_valid(mi):
			mi.material_overlay = _status_mat


func _tick_status_vfx(delta: float) -> void:
	if status_vfx.is_empty():
		return
	_status_clock += delta
	for id_v in status_vfx.keys():
		var rec: Dictionary = status_vfx[id_v]
		rec["t"] = float(rec.get("t", 0.0)) - delta
		if float(rec["t"]) <= 0.0:
			clear_status_vfx(str(id_v))
	if _status_mat == null:
		return
	var def: Dictionary = STATUS_VFX.get(_top_status(), {})
	if def.is_empty():
		_refresh_status_overlay()
		return
	# «лёгкое мигание» из брифа: 15–25 % прозрачности поверх тела
	var col := Color(str(def["color"]))
	var flicker: float = 0.5 + 0.5 * sin(_status_clock * TAU * STATUS_FLICKER_HZ)
	_status_mat.albedo_color = Color(col.r, col.g, col.b,
		lerpf(STATUS_FLICKER_MIN, STATUS_FLICKER_MAX, flicker))


## Дочерние частицы одного эффекта: пламя поджога, искры стана, капли крови.
func _make_status_particles(id: String) -> GPUParticles3D:
	var def: Dictionary = STATUS_VFX[id]
	var kind := str(def.get("particles", "motes"))
	var col := Color(str(def["color"]))
	var p := GPUParticles3D.new()
	p.name = "StatusFX_" + id
	p.amount = 14 if kind == "flame" else 8
	p.lifetime = 0.55 if kind == "flame" else 0.8
	p.local_coords = true
	p.position = Vector3(0.0, 1.05, 0.0)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-1.5, -1.5, -1.5), Vector3(3.0, 3.0, 3.0))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 20.0 if kind == "flame" else 62.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 1.3 if kind == "flame" else 0.6
	pm.gravity = Vector3(0, 1.6, 0) if kind == "flame" else Vector3(0, -1.4, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	pm.color = col
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.18) if kind == "flame" else Vector2(0.085, 0.085)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_texture = FxScript.soft_dot()
	mat.albedo_color = col
	quad.material = mat
	p.draw_pass_1 = quad
	add_child(p)
	p.emitting = true
	return p
