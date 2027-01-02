extends Node3D
## Gameplay orchestrator: builds the amphitheatre, owns the player, enemies,
## hazards, camera, HUD, pause menu and the run result.

const PlayerScript = preload("res://scripts/game/GladiatorController.gd")
const EnemyScript = preload("res://scripts/game/Enemy.gd")
const ProjectileScript = preload("res://scripts/game/Projectile.gd")
const PickupScript = preload("res://scripts/game/Pickup.gd")
const WaveDirectorScript = preload("res://scripts/game/WaveDirector.gd")
const TutorialDirectorScript = preload("res://scripts/game/TutorialDirector.gd")
const ArenaBuilder = preload("res://scripts/game/ArenaBuilder.gd")
const FxScript = preload("res://scripts/game/Fx.gd")
const InkScript = preload("res://scripts/game/InkOutline.gd")
const DecalPoolScript = preload("res://scripts/game/VFXDecalPool.gd")
const HudScript = preload("res://scripts/ui/ArenaHUD.gd")
const PauseScript = preload("res://scripts/ui/PauseMenu.gd")
const LevelUpScript = preload("res://scripts/ui/LevelUp.gd")
const Enemies = preload("res://scripts/data/Enemies.gd")
const Waves = preload("res://scripts/data/Waves.gd")

var run = null
var player = null
var fighters: Array = []
var hazards: Array = []
## Drops left on the sand by «Рёв трибун» (and anything else that wants to feed
## the player): they are picked up by walking over them.
var pickups: Array = []
var fx = null
## Round 36: пул остаточных следов на песке (траншеи, борозды, кольца, кратеры)
## живёт рядом с `fx` и переживает его настройки: песок рисуется всегда.
var decals = null
## Round 37: чернильный контур — полноэкранный проход поверх арены. Живёт
## отдельно от `fx`: у него свой тумблер, и он не влияет на кровь и песок.
var ink = null
var hud = null
var director = null
var camera: Camera3D = null
## Round 48 — отладочный слой (F3, Debug Draw 3D). Живёт только в debug-сборке
## и только если GDExtension зарегистрирован.
var debug_overlay: Node = null
## Round 48 — камера на Phantom Camera (`v0.9.3.1`): `PhantomCameraHost` висит на
## самой `Camera3D`, `ArenaPCam` отдаёт хосту трансформ, а кадр по-прежнему
## решает `_update_camera` — плагин получает готовое смещение `follow_offset`.
## Кооп переключает PCam на `FollowMode.GROUP` с подгонкой дистанции 12–26 м.
var pcam: Node3D = null
var pcam_host: Node = null
var camera_noise: Node3D = null
var _pcam_mode: String = "solo"
var _pcam_targets: Array = []
## Round 38 — кооп. Контейнеры и спавнеры существуют ТОЛЬКО в кооперативе, чтобы
## одиночная арена осталась ровно той же, что была.
var players_root: Node3D = null
var enemies_root: Node3D = null
var player_spawner: MultiplayerSpawner = null
var enemy_spawner: MultiplayerSpawner = null
var _enemy_seq: int = 0
var _coop_spawned: bool = false
var world_env: WorldEnvironment = null
var sun: DirectionalLight3D = null
var crowd = null
var flames: Array = []
var lights: Array = []
var radius_limit: float = 18.5
## Camera: the classic 3/4 view — the lens sits 54° above the sand, so the
## gladiator reads in volume, the frame keeps the lower stands and the braziers
## in shot, and the horizon never enters the picture.
const CAMERA_ANGLE_DEG := 54.0
const CAMERA_HEIGHT := 16.5
const CAMERA_FOV := 42.0
## Phantom Camera: пути скриптов плагина и рамки кооп-зума из INTEGRATION_GUIDE §2.1
const PCAM_SCRIPT := "res://addons/phantom_camera/scripts/phantom_camera/phantom_camera_3d.gd"
const PCAM_HOST_SCRIPT := "res://addons/phantom_camera/scripts/phantom_camera_host/phantom_camera_host.gd"
const PCAM_EMITTER_SCRIPT := "res://addons/phantom_camera/scripts/phantom_camera/phantom_camera_noise_emitter_3d.gd"
const PCAM_NOISE_SCRIPT := "res://addons/phantom_camera/scripts/resources/phantom_camera_noise_3d.gd"
const COOP_ZOOM_MIN := 12.0
const COOP_ZOOM_MAX := 26.0
const COOP_ZOOM_DIVISOR := 12.0
const CAMERA_TAN := 1.3763878139587426   # tan(54°)
## Horizontal pull-back derived from the angle so the tilt never drifts:
## distance = height / tan(angle)  →  24 / tan(54°) ≈ 17.44 m.
const CAMERA_OFFSET := Vector3(0.0, CAMERA_HEIGHT, CAMERA_HEIGHT / CAMERA_TAN)
## The rig never rotates: the tilt is baked into the transform once. It follows
## the player along the ground and leans a couple of metres towards the aim, so
## the fight always has air ahead of the blade.
## The view is biased a couple of metres up-field, so the far rim of the sand and
## the base of the lower stands stay inside the frame behind the fighters.
## The gladiator is held a little above the middle of the frame. The bias is a
## push *up-field* (away from the lens): at the 54° tilt 2.0 m of world Z lifts
## him ~1.45 m up-screen, which lands his chest near 40 % of the frame height.
## The rig is locked to him (follow 1.0) and the safe-zone correction below
## hard-holds the last few percent, so he can never slide under the bottom edge.
const CAMERA_FORWARD_BIAS := 2.0
const CAMERA_FOLLOW := 1.0
const CAMERA_LEAD := 0.35
const CAMERA_LEAD_MAX := 3.0
const CAMERA_LERP := 6.0
const CAMERA_PARALLAX := 0.03
## Safe rectangle as a fraction of the viewport: the player must stay inside it.
const CAMERA_SAFE_LEFT := 0.20
const CAMERA_SAFE_RIGHT := 0.80
const CAMERA_SAFE_TOP := 0.26
const CAMERA_SAFE_BOTTOM := 0.60
const CAMERA_HOLD_RATE := 12.0
## Seconds of spawn invulnerability: collisions, hazard ticks and other bodies
## cannot shave a fresh spawn's bar before the player has seen it full.
const SPAWN_INVULN := 0.25

var _cam_base: Vector3 = CAMERA_OFFSET
var shake_amount: float = 0.0
## Hitstop: a real-time deadline (ms). `Engine.time_scale` is dropped for a few
## dozen milliseconds on a hit and restored the moment the clock passes it.
var _hitstop_until: int = 0
var _hitstop_active: bool = false
## Camera lag behind a dash — the parallax that sells the burst of speed.
var _cam_parallax: Vector3 = Vector3.ZERO
var _cam_fov: float = CAMERA_FOV
## Round 20: a short lens punch on the big hits, and the berserk grade.
var _fov_punch: float = 0.0
var _fov_punch_t: float = 0.0
var _grade: float = 0.0
var _ember_t: float = 0.0
var input_locked: bool = false
var ended: bool = false
var _crowd_roar_t: float = 0.0
## Round 23: a kill chain. Consecutive kills inside STREAK_WINDOW keep building
## a streak that pays fury, gold sparks and a crowd roar — the "one more wave"
## pull of a horde game instead of a polite duel.
const STREAK_WINDOW := 2.5

var streak: int = 0
var streak_t: float = 0.0
var level_up_pending: bool = false
var player_dead: bool = false
var death_timer: float = 0.0
var elapsed: float = 0.0
var mouse_point: Vector3 = Vector3.ZERO
var training_mode: bool = false
## Round 42 — режиссёр учебного полигона (только при `run.training`).
var tutorial = null
var buff_t: float = 0.0
var buff_dmg: float = 1.0
var buff_as: float = 1.0
var paused_menu = null
var level_up_modal = null
var show_numbers: bool = true
var show_blood: bool = true


func _ready() -> void:
	run = App.run
	if run == null:
		App.show_lobby()
		return
	training_mode = bool(run.training)
	show_numbers = bool(Save.get_setting("damage_numbers", true))
	show_blood = bool(Save.get_setting("blood", true))
	_build_world()
	_build_arena()
	if NetworkManager.coop_active():
		_setup_coop_network()
	else:
		_spawn_player()
	decals = DecalPoolScript.new()
	decals.name = "SandTraces"
	decals.blood_enabled = show_blood
	add_child(decals)
	fx = FxScript.new()
	# мир живёт всегда: «ЦИФРЫ УРОНА» гасят только цифры, а не пыль и следы
	fx.enabled = true
	fx.numbers = show_numbers
	add_child(fx)
	# чернила включаются только по флагу «ЧЕРНИЛЬНЫЙ КОНТУР» (по умолчанию ВЫКЛ)
	ink = InkScript.new()
	ink.name = "InkOutline"
	add_child(ink)
	director = WaveDirectorScript.new()
	director.arena = self
	add_child(director)
	hud = HudScript.new()
	hud.arena = self
	add_child(hud)
	# Round 42 — обучение: семь шагов вместо волн. Режиссёр создаётся после HUD
	# (ему нужна панель подсказок) и до `director.begin()`, чтобы первый шаг
	# успел показать подсказку в том же кадре.
	if training_mode:
		tutorial = TutorialDirectorScript.new()
		tutorial.name = "Tutorial"
		tutorial.arena = self
		tutorial.hud = hud
		add_child(tutorial)
	# волны ведёт только хост: гость получает врагов спавнером
	if not NetworkManager.coop_active() or NetworkManager.is_host():
		director.begin()
	if tutorial != null:
		tutorial.begin()
	# force: прошлый забег мог закончиться на BOSS, и «боевая» тема без force
	# просто не встала бы — арена осталась бы с чужой музыкой (или без неё).
	Music.play_state("COMBAT", {"loc": str(run.loc_id), "force": true})


func _build_world() -> void:
	var env_def: Dictionary = run.loc["env"]

	# ---- sky: warm sand bounce so bronze and steel pick up golden reflections
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("4a3624")
	sky_mat.sky_horizon_color = Color("c9a273")
	sky_mat.sky_curve = 0.12
	sky_mat.ground_bottom_color = Color("a87f4e")
	sky_mat.ground_horizon_color = Color("c9a273")
	sky_mat.sun_angle_max = 24.0
	sky_mat.sun_curve = 0.12
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env: Environment = null
	world_env = get_node_or_null("WorldEnvironment")
	if world_env == null:
		world_env = WorldEnvironment.new()
		world_env.name = "WorldEnvironment"
		add_child(world_env)
	env = world_env.environment
	if env == null:
		env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# cold sky fill against the warm sun: keeps bronze from turning into mustard
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_sky_contribution = 0.0
	env.ambient_light_color = Color("6c7a89")
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.fog_enabled = true
	env.fog_light_color = Color(str(env_def["fog"]))
	env.fog_density = float(env_def["fog_density"])
	env.fog_sky_affect = 0.25
	var post_on := bool(Save.get_setting("post_fx", true))
	# glow only for fire, sparks and steel: a high threshold means the sand and
	# the stone never bloom, which is what turned the floor acid yellow
	env.glow_enabled = post_on
	env.glow_intensity = 0.35
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	# the sun is a real 1.35 now, so the exposure pulls it back instead of the
	# light energy being faked down to 0.6
	env.tonemap_exposure = 0.95
	env.tonemap_white = 4.2
	env.ssao_enabled = post_on
	# tight, gentle SSAO: a big radius on the flat sand crawls while the camera pans
	env.ssao_radius = 0.8
	env.ssao_intensity = 1.4
	env.ssao_power = 2.0
	# warm ochre grade for the sand: lift saturation and contrast a hair, keep
	# the tonemapped highlights creamy instead of grey
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.05
	env.adjustment_brightness = 1.0
	world_env.environment = env

	# ---- sun: warm key light with soft shadows
	sun = get_node_or_null("Sun")
	if sun == null:
		sun = DirectionalLight3D.new()
		sun.name = "Sun"
		add_child(sun)
	sun.light_color = Color("ffdfa8")
	# a late-afternoon key: warm, strong, and dropped 55° onto the sand
	sun.light_energy = 1.35
	sun.rotation_degrees = Vector3(-55, 38, 0)
	sun.shadow_enabled = bool(Save.get_setting("shadows", true))
	sun.directional_shadow_max_distance = 70.0
	sun.shadow_blur = 2.0
	# soft shadows: a 2° sun disc feathers the edge instead of cutting it
	sun.light_angular_distance = 2.0
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.6

	# ---- fill: a soft bounce from the camera side, so armour and faces keep
	# their detail instead of collapsing into a silhouette against the sun
	var fill: DirectionalLight3D = get_node_or_null("Fill") as DirectionalLight3D
	if fill == null:
		fill = DirectionalLight3D.new()
		fill.name = "Fill"
		add_child(fill)
	fill.light_color = Color("b8cfe0")
	fill.light_energy = 0.28
	fill.rotation_degrees = Vector3(-32, -18, 0)
	fill.shadow_enabled = false
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY

	camera = get_node_or_null("Camera")
	if camera == null:
		camera = Camera3D.new()
		camera.name = "Camera"
		add_child(camera)
	camera.fov = CAMERA_FOV
	# Round 37: ближняя плоскость не режет камеру о собственных бойцов, а
	# дальняя держится в пределах 250 м — так буфер глубины не «плывёт» на
	# трибунах и верхних ярусах (ближе near → точнее z, дальше far → хуже)
	camera.near = 0.3
	camera.far = 240.0
	camera.position = CAMERA_OFFSET
	# fixed orientation: -75° pitch, no yaw. Never touched again, so the view
	# can not swing or roll while the fight moves around
	camera.rotation_degrees = Vector3(-CAMERA_ANGLE_DEG, 0.0, 0.0)
	# Round 48 — сценовая камера ведёт кадр и в соло, и в коопе (в коопе её
	# рамку держит Phantom Camera в `FollowMode.GROUP`); камера-ребёнок игрока
	# из `GladiatorController` больше не борется за кадр
	camera.current = true
	_cam_base = CAMERA_OFFSET
	_apply_dof(camera)
	_setup_debug_overlay()
	_setup_phantom_camera()


## Round 48 — отладочный слой по F3. Скрипт грузится **динамически** и только
## если GDExtension `debug_draw_3d` зарегистрирован: на платформе без библиотеки
## арена просто живёт без слоя, а не падает на неизвестном классе.
func _setup_debug_overlay() -> void:
	if not OS.is_debug_build():
		return
	# без GDExtension скрипт слоя даже не грузим: он называет `DebugDraw3D`
	if not ClassDB.class_exists("DebugDraw3D"):
		return
	var script: Variant = load("res://scripts/dev/DebugOverlay.gd")
	if script == null or not script.can_instantiate():
		return
	if not script.available():
		return
	debug_overlay = script.new()
	add_child(debug_overlay)
	debug_overlay.call("bind", self)
	if App.dev != null and App.dev.has_signal("debug_draw_toggled"):
		App.dev.debug_draw_toggled.connect(Callable(debug_overlay, "set_enabled"))
		debug_overlay.call("set_enabled", App.dev.debug_draw_enabled)


## Включён ли отладочный слой (для автотеста); false, если слой не создан.
func debug_draw_on() -> bool:
	return debug_overlay != null and bool(debug_overlay.get("enabled"))


## ------------------------------------------------------- Phantom Camera
## Хост-узел ставится на собственную `Camera3D` арены, PCam — рядом с ареной
## (`top_level`, чтобы её базис не зависел от трансформа сцены). Если плагина
## нет (вырезан экспортом, другая платформа) — арена продолжает жить на прямых
## записях в `camera.position`, как раньше: интеграция не становится условием
## запуска.
func _setup_phantom_camera() -> void:
	if camera == null:
		return
	if not ResourceLoader.exists(PCAM_HOST_SCRIPT) or not ResourceLoader.exists(PCAM_SCRIPT):
		return
	var host_script: Variant = load(PCAM_HOST_SCRIPT)
	var pcam_script: Variant = load(PCAM_SCRIPT)
	if host_script == null or pcam_script == null:
		return
	pcam_host = host_script.new()
	pcam_host.name = "PhantomCameraHost"
	camera.add_child(pcam_host)
	pcam = pcam_script.new()
	pcam.name = "ArenaPCam"
	pcam.top_level = true
	pcam.rotation_degrees = Vector3(-CAMERA_ANGLE_DEG, 0.0, 0.0)
	pcam.set("priority", 10)
	pcam.set("host_layers", 1)
	# эмиттер шума смотрит на этот слой: крит и парирование «толкают» камеру
	pcam.set("noise_emitter_layer", 1)
	pcam.set("look_at_mode", pcam_script.LookAtMode.NONE)
	# без вступительного твина: камера обязана стоять на кадре с первого тика,
	# а не приезжать к нему за полсекунды. Ставится ДО входа в дерево: хост
	# читает tween_skip уже в `_enter_tree`
	pcam.set("tween_on_load", false)
	pcam.set("tween_duration", 0.0)
	add_child(pcam)
	_pcam_bind_solo(null)
	if ResourceLoader.exists(PCAM_EMITTER_SCRIPT) and ResourceLoader.exists(PCAM_NOISE_SCRIPT):
		var noise_script: Variant = load(PCAM_NOISE_SCRIPT)
		var noise_res: Resource = noise_script.new() if noise_script != null else null
		if noise_res != null:
			noise_res.set("amplitude", 0.9)
			noise_res.set("frequency", 0.6)
			noise_res.set("rotational_noise", true)
			noise_res.set("positional_noise", false)
			var emitter_script: Variant = load(PCAM_EMITTER_SCRIPT)
			if emitter_script != null:
				camera_noise = emitter_script.new()
				camera_noise.name = "CameraNoise"
				camera_noise.set("noise", noise_res)
				camera_noise.set("duration", 0.16)
				camera_noise.set("decay_time", 0.1)
				camera_noise.set("noise_emitter_layer", 1)
				add_child(camera_noise)


## Соло: `FollowMode.SIMPLE` — камера садится ровно в `цель + follow_offset`, а
## смещение считает `_update_camera` (в нём живут safe zone, параллакс и шейк).
func _pcam_bind_solo(target: Node3D) -> void:
	if pcam == null:
		return
	var pcam_script: Variant = load(PCAM_SCRIPT)
	_pcam_mode = "solo"
	_pcam_targets = [] if target == null else [target]
	pcam.set("follow_mode", pcam_script.FollowMode.SIMPLE)
	pcam.set("follow_damping", false)
	var none: Array[Node3D] = []
	pcam.set("follow_targets", none)
	pcam.set("follow_target", target)
	pcam.set("follow_offset", CAMERA_OFFSET)


## Кооп: `FollowMode.GROUP` — камера держит обоих игроков в кадре и сама
## отодвигается по их разбросу (12–26 м, делитель 12). Смещение подобрано так,
## чтобы при минимальной дистанции кадр совпал с соло.
func _pcam_bind_group(targets: Array) -> void:
	if pcam == null:
		return
	var pcam_script: Variant = load(PCAM_SCRIPT)
	_pcam_mode = "group"
	_pcam_targets = targets.duplicate()
	pcam.set("follow_target", null)
	var list: Array[Node3D] = []
	for t in targets:
		if t is Node3D:
			list.append(t)
	pcam.set("follow_targets", list)
	pcam.set("follow_mode", pcam_script.FollowMode.GROUP)
	pcam.set("follow_damping", false)
	pcam.set("auto_follow_distance", true)
	pcam.set("auto_follow_distance_min", COOP_ZOOM_MIN)
	pcam.set("auto_follow_distance_max", COOP_ZOOM_MAX)
	pcam.set("auto_follow_distance_divisor", COOP_ZOOM_DIVISOR)
	var tilt := Basis.from_euler(Vector3(deg_to_rad(-CAMERA_ANGLE_DEG), 0.0, 0.0))
	pcam.set("follow_offset", CAMERA_OFFSET - tilt.z * COOP_ZOOM_MIN)


## Какая рамка нужна прямо сейчас: соло-игрок или группа живых игроков коопа.
## Переключение происходит только при смене состава — не каждый кадр.
func _refresh_pcam_mode() -> void:
	if pcam == null:
		return
	var targets: Array = []
	if NetworkManager.coop_active():
		for f in fighters:
			if f == null or not is_instance_valid(f):
				continue
			if str(f.faction) != "player":
				continue
			if f.has_method("is_alive") and not bool(f.is_alive()):
				continue
			targets.append(f)
	if targets.size() >= 2:
		if _pcam_mode == "group" and _pcam_targets.size() == targets.size():
			return
		# кооп-кадр ведёт сценовая камера: у игрока она единственная, кто
		# действительно стоит в кадре, а не в нулевой точке мира
		camera.current = true
		_pcam_bind_group(targets)
		return
	var solo_target: Node3D = null
	if targets.size() == 1:
		solo_target = targets[0] as Node3D
	elif player != null and is_instance_valid(player):
		solo_target = player as Node3D
	var stale: bool = _pcam_mode != "solo" or _pcam_targets.size() > 1 \
		or (_pcam_targets.is_empty() and solo_target != null) \
		or (not _pcam_targets.is_empty() and _pcam_targets[0] != solo_target)
	if stale:
		if _pcam_mode == "group" and camera != null:
			# возвращаемся с группового кадра: соло-лерп стартует с того места,
			# где камера стоит сейчас, а не с последней соло-точки
			_cam_base = camera.global_position
			camera.current = not NetworkManager.coop_active()
		_pcam_bind_solo(solo_target)


## Толчок камеры на крите, парировании и добивании: короткий `emit()` эмиттера
## шума плагина. Уважает настройку «тряска камеры», как и аналитический шейк.
func camera_kick(strength: float = 1.0) -> void:
	if camera_noise == null or not is_instance_valid(camera_noise):
		return
	if not bool(Save.get_setting("shake", true)):
		return
	var k := clampf(strength, 0.0, 1.0)
	camera_noise.set("duration", 0.12 + 0.06 * k)
	camera_noise.call("emit")


## Стоит ли камера на Phantom Camera (для автотеста).
func phantom_camera_active() -> bool:
	return pcam != null and is_instance_valid(pcam)


## Depth of field: the fighting floor stays crisp, the far stands and the near
## foreground soften — the "lens" look of the original top-down frame.
func _apply_dof(cam: Camera3D) -> void:
	var attrs := CameraAttributesPractical.new()
	# the fighting floor stays crisp; the upper tiers and the far rim soften
	attrs.dof_blur_far_enabled = true
	attrs.dof_blur_far_distance = 28.0
	attrs.dof_blur_far_transition = 9.0
	attrs.dof_blur_near_enabled = false
	attrs.dof_blur_amount = 0.06
	cam.attributes = attrs


func _build_arena() -> void:
	var data: Dictionary = ArenaBuilder.build(self, run.loc, radius_limit)
	hazards = data["hazards"]
	crowd = data.get("crowd", null)
	flames = data.get("flames", [])
	lights = data.get("lights", [])
	_build_hazard_zones()


## Round 46 — опасные зоны живут не только в массиве `hazards`, но и в дереве
## сцены: узлы `HazardZone*` в группе `hazards`. ИИ врага спрашивает именно
## группу, поэтому один и тот же код работает в соло, у хоста и у гостя, и
## новая опасность (колья, масло, сети) попадает в избегание без правок ИИ.
const HAZARD_GROUP := "hazards"

var hazard_zones: Node3D = null


func _build_hazard_zones() -> void:
	if hazard_zones != null and is_instance_valid(hazard_zones):
		hazard_zones.queue_free()
	hazard_zones = Node3D.new()
	hazard_zones.name = "HazardZones"
	add_child(hazard_zones)
	var i := 0
	for h in hazards:
		if h == null:
			continue
		var kind := str(h.get("kind", ""))
		if kind != "fire" and kind != "solid":
			continue
		# «Костры / Жаровни / Колья» — всё, что жжёт или толкает телом. Сеть и
		# замедляющая зона сюда не входят: в них заходят специально.
		var zone := Node3D.new()
		zone.name = "HazardZone" + str(i)
		zone.position = Vector3(h["pos"].x, 0.0, h["pos"].z)
		zone.set_meta("kind", kind)
		zone.set_meta("radius", float(h.get("radius", 1.15)))
		hazard_zones.add_child(zone)
		zone.add_to_group(HAZARD_GROUP, true)
		i += 1


func _spawn_player() -> void:
	player = PlayerScript.new()
	player.arena = self
	add_child(player)
	player.configure(run)
	player.position = Vector3(0, 0, -2.5)
	fighters.append(player)
	# start already framed: no opening sweep from the origin
	_cam_base = CAMERA_OFFSET + Vector3(0.0, 0.0, player.position.z + CAMERA_FORWARD_BIAS)
	if camera != null:
		camera.position = _cam_base


## Round 38 — каркас коопа. Контейнеры `Players`/`Enemies` и два
## `MultiplayerSpawner` с `spawn_function`: сцена бойца строится кодом (как и вся
## арена), поэтому packed-scene тут не нужен, а списки спавна не расходятся.
func _setup_coop_network() -> void:
	players_root = Node3D.new()
	players_root.name = "Players"
	add_child(players_root)
	enemies_root = Node3D.new()
	enemies_root.name = "Enemies"
	add_child(enemies_root)
	player_spawner = MultiplayerSpawner.new()
	player_spawner.name = "PlayerSpawner"
	player_spawner.spawn_path = NodePath("..")
	player_spawner.spawn_function = _spawn_player_node
	players_root.add_child(player_spawner)
	enemy_spawner = MultiplayerSpawner.new()
	enemy_spawner.name = "EnemySpawner"
	enemy_spawner.spawn_path = NodePath("..")
	enemy_spawner.spawn_function = _spawn_enemy_node
	enemies_root.add_child(enemy_spawner)
	NetworkManager.session_ready.connect(_on_session_ready)
	# арена готова: сервер ждёт готовности всех, и только потом спавнит бойцов
	NetworkManager.arena_ready()


## Обе машины построили арену. Сервер рассылает спавн по ростеру, гость ничего
## не создаёт сам — его спавн приедет пакетом от сервера.
func _on_session_ready() -> void:
	if _coop_spawned:
		return
	_coop_spawned = true
	if not NetworkManager.is_host():
		return
	for raw_id in NetworkManager.players.keys():
		player_spawner.spawn({"peer": int(raw_id)})


## `spawn_function` игрока: имя несёт авторитет (`Player_<peer>`), поэтому
## `_enter_tree()` бойца подхватит его до `_ready()`.
func _spawn_player_node(data: Variant) -> Node:
	var d: Dictionary = data
	var peer := int(d.get("peer", 1))
	var p = PlayerScript.new()
	p.name = "Player_%d" % peer
	p.set_multiplayer_authority(peer)
	p.arena = self
	p.position = _coop_spawn_pos(peer)
	p.net_setup(peer)
	# `configure()` ждёт, что `_ready()` уже прошёл (так делает и соло-путь:
	# add_child → _ready → configure), а спавнер добавляет узел САМ
	p.ready.connect(_on_coop_player_ready.bind(p), CONNECT_ONE_SHOT)
	return p


## Боец встал на песок: получает тело, попадает в общий список, а если он наш —
## становится «камерой-целью» арены и включает свою камеру.
func _on_coop_player_ready(p) -> void:
	if p == null or not is_instance_valid(p):
		return
	p.configure(run)
	if not fighters.has(p):
		fighters.append(p)
	if not p.is_multiplayer_authority():
		return
	player = p
	if p.cam != null and is_instance_valid(p.cam):
		# переносим оптику сценовой камеры на личную: тот же угол и та же DOF,
		# только теперь она следит за СВОИМ гладиатором
		p.cam.fov = CAMERA_FOV
		p.cam.near = 0.3
		p.cam.far = 240.0
		if camera != null:
			camera.current = false
			p.cam.rotation_degrees = camera.rotation_degrees
		p.cam.position = CAMERA_OFFSET + Vector3(p.position.x, 0.0,
			p.position.z + CAMERA_FORWARD_BIAS)
		p.cam.current = true
		_apply_dof(p.cam)
		camera = p.cam
	_cam_base = CAMERA_OFFSET
	# HUD читает arena.player каждый кадр, поэтому достаточно подменить поле
	if hud != null and hud.has_method("on_local_player"):
		hud.on_local_player(p)


## Точки появления: хост у южной кромки, гость — напротив, лицом к центру.
func _coop_spawn_pos(peer: int) -> Vector3:
	if peer == 1:
		return Vector3(0.0, 0.0, -2.5)
	return Vector3(0.0, 0.0, 2.5)


## Ближайший живой гладиатор к точке. Им пользуются и ИИ врагов, и эффекты.
func nearest_player_to(pos: Vector3) -> Node3D:
	var best = null
	var best_d := 999999.0
	for f in fighters:
		if f == null or not is_instance_valid(f) or not f.is_alive():
			continue
		if str(f.faction) != "player":
			continue
		var d: float = f.position.distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = f
	if best == null and player != null and is_instance_valid(player) and player.is_alive():
		return player
	return best


func _process(delta: float) -> void:
	_tick_hitstop()
	_crowd_roar_t = maxf(0.0, _crowd_roar_t - delta)
	if streak_t > 0.0:
		streak_t = maxf(0.0, streak_t - delta)
		if streak_t <= 0.0:
			streak = 0
	elapsed += delta
	if run != null:
		run.elapsed = elapsed
	if buff_t > 0.0:
		buff_t = maxf(0.0, buff_t - delta)
		if buff_t <= 0.0:
			buff_dmg = 1.0
			buff_as = 1.0
	# Round 38 — жаровни и зыбучка это мир, а не боец: в коопе их считает хост,
	# и урон он же пересылает владельцу тела
	if not NetworkManager.coop_active() or NetworkManager.is_host():
		_update_hazards(delta)
	_update_camera(delta)
	_tick_grade(delta)
	_tick_embers(delta)
	_animate_fires(delta)
	_separate()
	if player_dead:
		death_timer += delta
		if death_timer > 1.7 and not ended:
			ended = true
			App.end_run(false)
	if hud != null and crowd != null:
		crowd.set_excite(float(run.crowd))


## Micro-freeze on impact. The clock is read from `Time.get_ticks_msec()`, which
## ignores `time_scale`, so the freeze always ends in real time.
func hitstop(seconds: float) -> void:
	if not bool(Save.get_setting("post_fx", true)):
		return
	var until: int = Time.get_ticks_msec() + int(maxf(0.0, seconds) * 1000.0)
	if until > _hitstop_until:
		_hitstop_until = until
	if _hitstop_until > Time.get_ticks_msec():
		Engine.time_scale = 0.08
		_hitstop_active = true


func _tick_hitstop() -> void:
	if _hitstop_until > 0 and Time.get_ticks_msec() >= _hitstop_until:
		_hitstop_until = 0
		_hitstop_active = false
		Engine.time_scale = 1.0


## Camera trauma, gated by the «ТРЯСКА КАМЕРЫ ВКЛ» setting.
func add_trauma(amount: float) -> void:
	shake(amount)


## Lens punch: the frame snaps 2.5 degrees wider for a beat, so a heavy hit has
## a shape as well as a sound.
func fov_punch(amount: float, duration: float = 0.15) -> void:
	if not bool(Save.get_setting("post_fx", true)):
		return
	_fov_punch = maxf(_fov_punch, amount)
	_fov_punch_t = maxf(_fov_punch_t, duration)


## Perfect parry: a ring of sand blows outward, everyone close is stunned for
## 1.2 s, and steel already in the air is sent home at double damage.
func parry_shockwave(pos: Vector3, radius_v: float, source, stun_time: float = 1.2, damage: float = 0.0) -> int:
	var caught = 0
	for f in fighters:
		if f == null or not is_instance_valid(f):
			continue
		if not f.is_alive() or f == source:
			continue
		if f.faction == "player":
			continue
		var d: float = Vector2(f.position.x - pos.x, f.position.z - pos.z).length()
		if d > radius_v:
			continue
		# the «Ответный раскат» talent adds real damage; allies of the gladiator
		# are shoved but never burnt by his own parry
		if damage > 0.0 and not bool(f.get("is_ally")):
			f.take_damage(damage, pos, source, {"ignore_block": true, "knock": 5.0})
		if not f.is_alive():
			caught += 1
			continue
		f.stun(stun_time)
		f.knock_vel += (f.position - pos).normalized() * 5.0
		caught += 1
	for pj in get_tree().get_nodes_in_group("projectiles"):
		if pj == null or not is_instance_valid(pj):
			continue
		if not pj.has_method("reflect"):
			continue
		if source != null and pj.source == source:
			continue
		var pd: float = Vector2(pj.position.x - pos.x, pj.position.z - pos.z).length()
		if pd > radius_v + 0.6:
			continue
		pj.reflect(source)
		caught += 1
	fx_ring(pos, radius_v, Color("5ef0c0"))
	fx_dust(pos)
	return caught


func _exit_tree() -> void:
	# never leave the engine slowed down for the next screen
	if _hitstop_active:
		_hitstop_active = false
		Engine.time_scale = 1.0


func _update_hazards(delta: float) -> void:
	var i = 0
	while i < hazards.size():
		var hz: Dictionary = hazards[i]
		var kind = str(hz["kind"])
		var center: Vector3 = hz["pos"]
		var rad = float(hz["radius"])
		if kind == "solid":
			for f in fighters:
				if f == null or not is_instance_valid(f) or not f.is_alive():
					continue
				if float(f.spawn_grace) > 0.0:
					continue   # just spawned: no hazard damage for a moment
				var d: Vector3 = f.position - center
				d.y = 0.0
				var need = rad + float(f.radius)
				if d.length() < need and d.length() > 0.001:
					f.position = center + d.normalized() * need
					f.knock_vel += d.normalized() * 1.5
		elif kind == "slow":
			for f in fighters:
				if f == null or not is_instance_valid(f) or not f.is_alive():
					continue
				var d2: Vector3 = f.position - center
				d2.y = 0.0
				if d2.length() < rad + float(f.radius):
					f.slow(0.25, 1.0 - float(hz.get("slow", 0.45)))
		elif kind == "fire":
			var tick = float(hz.get("tick", 0.0)) - delta
			var fire_now = false
			if tick <= 0.0:
				tick = 0.5
				fire_now = true
			hz["tick"] = tick
			if fire_now:
				for f in fighters:
					if f == null or not is_instance_valid(f) or not f.is_alive():
						continue
					if float(f.spawn_grace) > 0.0:
						continue   # the brazier does not burn a fresh spawn
					var d3: Vector3 = f.position - center
					d3.y = 0.0
					if d3.length() < rad + float(f.radius):
						# Round 51 — «Взрыв жаровни»: враг, которого ВНЕСЛО в огонь
						# толчком (knock_vel ещё не погас), поджигает соседей.
						# Стоящий в зоне сам по себе просто горит, как раньше.
						var shoved_in: bool = f.knock_vel.length_squared() > 6.0 \
							and run != null and run.has_method("has_boon") \
							and run.has_boon("brazier_burst") \
							and str(f.faction) == "enemy"
						f.take_damage(float(hz.get("dps", 20.0)) * 0.5, center, null, {"ignore_block": true, "brazier": true})
						if shoved_in and f.is_alive():
							brazier_explosion(center, 2.4, float(hz.get("dps", 20.0)) * 1.6, f, 8.0, 3.0)
						# Round 47: пока боец стоит в огне, он и выглядит горящим;
						# шаг из зоны — и через секунду огонь сходит сам
						if f.is_alive():
							f.set_status_vfx("burn", 1.2)
						SFXManager.play_at("brazier_burn", center, -5.0, 1.04)
				if randf() < 0.5:
					fx.dust(center + Vector3(randf_range(-0.5, 0.5), 1.0, randf_range(-0.5, 0.5)))
		i += 1


func _update_camera(delta: float) -> void:
	if camera == null:
		return
	_refresh_pcam_mode()
	if _pcam_mode == "group":
		# кооп-кадр целиком на Phantom Camera: она сама держит обоих игроков
		# и подбирает дистанцию, поэтому соло-математика здесь не работает
		_cam_fov = lerpf(_cam_fov, CAMERA_FOV, clampf(delta * 4.0, 0.0, 1.0))
		if not phantom_camera_active():
			camera.fov = _cam_fov
		return
	var focus := Vector3.ZERO
	var rush := Vector3.ZERO
	if player != null and is_instance_valid(player):
		# hard follow: the sand moves under him, he does not drift across the frame
		focus = Vector3(player.position.x, 0.0, player.position.z)
		var lead: Vector3 = mouse_point - player.position
		lead.y = 0.0
		if lead.length() > CAMERA_LEAD_MAX:
			lead = lead.normalized() * CAMERA_LEAD_MAX
		focus += lead * CAMERA_LEAD
		rush = Vector3(player.desired_vel.x + player.knock_vel.x, 0.0,
			player.desired_vel.z + player.knock_vel.z)
	# the tilt is baked into CAMERA_OFFSET; the bias pushes up-field, which
	# (because the lens looks down the -Z axis) lifts him up-screen
	focus.z += CAMERA_FORWARD_BIAS
	focus.y = 0.0
	# stay over the sand: the lens never wanders off past the rim
	var flat := Vector2(focus.x, focus.z)
	var lim: float = radius_limit + 3.0
	if flat.length() > lim:
		flat = flat.normalized() * lim
		focus.x = flat.x
		focus.z = flat.y
	# a whisper of parallax on a dash, so the burst of speed reads
	var lag: Vector3 = -rush.limit_length(22.0) * CAMERA_PARALLAX
	_cam_parallax = _cam_parallax.lerp(lag, clampf(delta * 6.0, 0.0, 1.0))
	focus += _cam_parallax
	var desired: Vector3 = CAMERA_OFFSET + focus
	# safe zone: project from where the rig would sit and, when his head is
	# outside the box, slide the *target* by exactly the metres needed. The
	# follow lerp is then the only smoothing, so the two never fight.
	camera.position = desired
	desired += _safe_zone_shift()
	_cam_base = _cam_base.lerp(desired, clampf(delta * CAMERA_LERP, 0.0, 1.0))
	var shake := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * shake_amount * 0.35
	shake_amount = maxf(0.0, shake_amount - delta * 2.4)
	camera.position = _cam_base + shake
	# Round 48 — то же смещение уезжает в Phantom Camera: `FollowMode.SIMPLE`
	# сажает её в `цель + follow_offset`, хост кладёт трансформ на `Camera3D`
	if pcam != null and is_instance_valid(pcam):
		var anchor: Vector3 = Vector3.ZERO
		if player != null and is_instance_valid(player):
			anchor = player.global_position
		pcam.set("follow_offset", _cam_base + shake - anchor)
		if player == null or not is_instance_valid(player):
			pcam.global_position = _cam_base + shake
	# a small lens push on the dash adds speed without moving the horizon
	var target_fov: float = CAMERA_FOV + clampf(rush.length() / 11.0, 0.0, 1.0) * 2.5
	if player != null and is_instance_valid(player) and player.berserk_t > 0.0:
		# berserk widens the frame: the world looks bigger and closer at once
		target_fov += 4.0
	_cam_fov = lerpf(_cam_fov, target_fov, clampf(delta * 4.0, 0.0, 1.0))
	_fov_punch_t = maxf(0.0, _fov_punch_t - delta)
	if _fov_punch_t <= 0.0:
		_fov_punch = lerpf(_fov_punch, 0.0, clampf(delta * 10.0, 0.0, 1.0))
	camera.fov = _cam_fov - _fov_punch
	# rotation is intentionally left alone: the camera does not turn


## Hard safe zone. Returns the ground shift (in metres) that puts the
## gladiator's chest back inside the safe rectangle. The pixels-per-metre basis
## comes from the live projection, so it holds at any tilt, fov or zoom.
func _safe_zone_shift() -> Vector3:
	if camera == null or player == null or not is_instance_valid(player):
		return Vector3.ZERO
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if vp.x < 16.0 or vp.y < 16.0:
		return Vector3.ZERO
	var anchor: Vector3 = player.position + Vector3(0.0, 1.0, 0.0)
	var sp: Vector2 = camera.unproject_position(anchor)
	var lo := Vector2(vp.x * CAMERA_SAFE_LEFT, vp.y * CAMERA_SAFE_TOP)
	var hi := Vector2(vp.x * CAMERA_SAFE_RIGHT, vp.y * CAMERA_SAFE_BOTTOM)
	var want := Vector2(clampf(sp.x, lo.x, hi.x), clampf(sp.y, lo.y, hi.y))
	if want.distance_to(sp) < 0.5:
		return Vector3.ZERO
	var px: Vector2 = camera.unproject_position(anchor + Vector3(1.0, 0.0, 0.0)) - sp
	var pz: Vector2 = camera.unproject_position(anchor + Vector3(0.0, 0.0, 1.0)) - sp
	var det: float = px.x * pz.y - pz.x * px.y
	if absf(det) < 0.0001:
		return Vector3.ZERO
	var ex: float = want.x - sp.x
	var ey: float = want.y - sp.y
	var along_x: float = (pz.y * ex - pz.x * ey) / det
	var along_z: float = (-px.y * ex + px.x * ey) / det
	# the camera moves one way, the gladiator moves the other way on screen
	return -Vector3(along_x, 0.0, along_z)


## Berserk grade: the arena drains its colour toward hot crimson and gold, the
## sand goes blood-warm and the fires burn hotter. Everything eases back in a
## second when the fury runs out.
func _tick_grade(delta: float) -> void:
	if world_env == null or world_env.environment == null:
		return
	var sky_env: Environment = world_env.environment
	if not sky_env.adjustment_enabled:
		return
	var want: float = 0.0
	if player != null and is_instance_valid(player) and player.berserk_t > 0.0:
		want = 1.0
	_grade = move_toward(_grade, want, delta * 2.4)
	sky_env.adjustment_saturation = lerpf(1.05, 0.80, _grade)
	sky_env.adjustment_contrast = lerpf(1.06, 1.16, _grade)
	sky_env.adjustment_brightness = lerpf(1.0, 1.04, _grade)
	sky_env.glow_intensity = lerpf(0.35, 0.52, _grade)
	if sun != null:
		sun.light_color = Color("ffdfa8").lerp(Color("ff9a5c"), _grade)


## Smoke and floating embers over the braziers, always, but only for fires the
## camera can actually see: a handful of motes every fifth of a second.
func _tick_embers(delta: float) -> void:
	if fx == null or not bool(Save.get_setting("post_fx", true)):
		return
	_ember_t -= delta
	if _ember_t > 0.0:
		return
	_ember_t = 0.18
	var eye: Vector3 = camera.position if camera != null else Vector3.ZERO
	for h in hazards:
		if h == null:
			continue
		if str(h.get("kind")) != "fire":
			continue
		var spot: Vector3 = h["pos"]
		if spot.distance_to(eye) > 26.0:
			continue
		fx.embers(spot + Vector3(0, 1.0, 0))
		return


func _animate_fires(delta: float) -> void:
	var t = float(Time.get_ticks_msec()) * 0.001
	for f in flames:
		var d: Dictionary = f
		var node: Node3D = d["node"]
		if node == null or not is_instance_valid(node):
			continue
		var seed_v = float(d["seed"])
		var base_y = float(d["base"])
		node.position.y = base_y + sin(t * 3.0 + seed_v) * 0.07
		var s = 1.0 + sin(t * 7.0 + seed_v * 2.0) * 0.12
		node.scale = Vector3(s, 1.0 + sin(t * 5.0 + seed_v) * 0.10, s)
	for l in lights:
		var ld: Dictionary = l
		var light: OmniLight3D = ld["node"]
		if light == null or not is_instance_valid(light):
			continue
		var light_base: float = float(ld.get("base", 2.8))
		light.light_energy = light_base + sin(t * 9.0 + float(ld["seed"])) * light_base * 0.18


func _separate() -> void:
	var i = 0
	var n = fighters.size()
	while i < n:
		var a = fighters[i]
		if a == null or not is_instance_valid(a) or not a.is_alive():
			i += 1
			continue
		var j = i + 1
		while j < n:
			var b = fighters[j]
			if b != null and is_instance_valid(b) and b.is_alive():
				var d: Vector3 = b.position - a.position
				d.y = 0.0
				var need = float(a.radius) + float(b.radius)
				var dist = d.length()
				if dist < need and dist > 0.001:
					var push = d.normalized() * (need - dist) * 0.5
					a.position -= push
					b.position += push
					# bowling: a body thrown hard enough takes the next one down
					_bowl(a, b, d.normalized(), dist, need)
					_bowl(b, a, -d.normalized(), dist, need)
			j += 1
		i += 1


## A knocked-flying fighter that slams into another knocks it down too.
func _bowl(mover, other, dir: Vector3, dist: float, need: float) -> void:
	if mover == null or other == null:
		return
	if mover.invuln_t > 0.0 or other.invuln_t > 0.0 or other.spawn_invuln > 0.0:
		return
	if mover.knock_vel.length() < 9.0:
		return
	if mover.faction == other.faction:
		return
	if other.stun_t > 0.2:
		return
	if dist > need * 0.9:
		return
	var hit_dmg: float = 3.0 + mover.knock_vel.length() * 0.25
	other.take_damage(hit_dmg, mover.position, mover, {"knock": 6.0, "stun": 0.8})
	fx_dust(other.position)
	fx_tag(other.position + Vector3(0, 2.4, 0), Loc.t("combat.bowling"), Color("cfe0ff"))


func _unhandled_input(event: InputEvent) -> void:
	if ended:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		# Round 53: пауза — это действие `pause` из InputMap. Клавиша по
		# умолчанию та же (Esc), но проверка идёт через привязку, а не по коду.
		if event.is_action_pressed("pause") or event.keycode == KEY_ESCAPE:
			if level_up_pending:
				return
			if paused_menu != null:
				resume()
			else:
				open_pause()


# ---------------------------------------------------------------- helpers

func arena_radius() -> float:
	return radius_limit


func fx_shake(amount: float) -> void:
	shake(amount)


func clamp_position(pos: Vector3, _rad: float = 0.55) -> Vector3:
	var flat = Vector2(pos.x, pos.z)
	var limit = radius_limit - 1.1
	if flat.length() > limit:
		flat = flat.normalized() * limit
	return Vector3(flat.x, 0.0, flat.y)


func mouse_ground_point() -> Vector3:
	if camera == null:
		return Vector3.ZERO
	var mp = get_viewport().get_mouse_position()
	var origin = camera.project_ray_origin(mp)
	var dir = camera.project_ray_normal(mp)
	if absf(dir.y) < 0.0001:
		return mouse_point
	var tt = -origin.y / dir.y
	if tt < 0.0:
		return mouse_point
	mouse_point = origin + dir * tt
	return mouse_point


func hostile_count() -> int:
	var n = 0
	for f in fighters:
		if f != null and is_instance_valid(f) and f.is_alive() and str(f.faction) == "enemy":
			n += 1
	return n


func ally_count() -> int:
	var n = 0
	for f in fighters:
		if f != null and is_instance_valid(f) and f.is_alive() and str(f.faction) == "ally":
			n += 1
	return n


func hostiles_of(source) -> Array:
	var out: Array = []
	if source == null:
		return out
	var source_enemy = str(source.faction) == "enemy"
	for f in fighters:
		if f == null or not is_instance_valid(f) or not f.is_alive():
			continue
		if f == source:
			continue
		var is_enemy = str(f.faction) == "enemy"
		if is_enemy != source_enemy:
			out.append(f)
	return out


func pick_target(who) -> Node3D:
	if who == null or not is_instance_valid(who):
		return null
	if str(who.faction) == "enemy":
		var allies: Array = []
		for f in fighters:
			if f != null and is_instance_valid(f) and f.is_alive() and str(f.faction) == "ally":
				allies.append(f)
		if allies.size() > 0 and randf() < 0.35:
			return allies[randi() % allies.size()]
		# Round 38: в коопе враг идёт к БЛИЖАЙШЕМУ живому гладиатору, а не к
		# «главному» игроку, иначе второй боец стоит нетронутым
		var near_p := nearest_player_to(who.position)
		if near_p != null:
			return near_p
		if allies.size() > 0:
			return allies[randi() % allies.size()]
		return null
	var best = null
	var best_d = 99999.0
	for f in fighters:
		if f == null or not is_instance_valid(f) or not f.is_alive() or str(f.faction) != "enemy":
			continue
		var d: float = f.position.distance_squared_to(who.position)
		if d < best_d:
			best_d = d
			best = f
	return best


func can_attack(fighter) -> bool:
	var attacking = 0
	for f in fighters:
		if f == null or not is_instance_valid(f) or not f.is_alive():
			continue
		if str(f.faction) != str(fighter.faction):
			continue
		if f.state == "windup" or f.state == "strike":
			attacking += 1
	if str(fighter.faction) == "enemy":
		return attacking < 2
	return attacking < 2


func spawn_enemy(type_id: String, elite: bool, trait_key: String, side: String) -> void:
	# Round 38 — враги принадлежат хосту. Гость не спавнит никого: его копии
	# приезжают через `EnemySpawner`, иначе у каждого была бы своя волна.
	if NetworkManager.coop_active() and not NetworkManager.is_host():
		return
	# the four gates sit on the diagonals, which is where the braziers stand:
	# scan sideways for a spot with room around it so nobody materialises in fire
	var gate = randi() % 4
	var ang = PI * 0.25 + PI * 0.5 * float(gate) + randf_range(-0.2, 0.2)
	var pos: Vector3 = _clear_spawn_point(ang)
	var diff = float(run.loc["difficulty"])
	_enemy_seq += 1
	var payload := {
		# порядковый номер считается ХОСТОМ и едет в данных: имя узла обязано
		# совпасть на обеих машинах, иначе RPC по этому врагу не найдёт адресата
		"seq": _enemy_seq,
		"type": type_id, "elite": elite, "trait": trait_key, "side": side,
		"pos": pos, "wave": int(run.wave),
		# Round 46: арена задаёт свой коэффициент, выбранная сложность —
		# свой; враг получает произведение и не знает, откуда взялось число
		"hp_scale": Waves.hp_scale(int(run.wave)) * diff * float(run.diff.get("hp", 1.0)),
		"dmg_scale": Waves.damage_scale(int(run.wave)) * diff * float(run.diff.get("damage", 1.0)),
	}
	if NetworkManager.coop_active():
		# спавнер сам создаст врага локально и разошлёт те же данные гостю
		# (узел он добавит сам — поэтому для него врага строим «без родителя»)
		enemy_spawner.spawn(payload)
		return
	_add_enemy(payload, self)


## `spawn_function` врага: гость строит ровно то, что построил хост.
func _spawn_enemy_node(data: Variant) -> Node:
	var d: Dictionary = data
	return _add_enemy(d)


## Общая сборка врага для хоста и гостя: тело, цифры волны, спавн-грация.
## `into == null` — сборка для `MultiplayerSpawner`: родителя назначит он сам.
func _add_enemy(payload: Dictionary, into: Node = null) -> Node:
	var type_id := str(payload.get("type", "pit_fighter"))
	var e = EnemyScript.new()
	e.arena = self
	e.arch_id = type_id
	if NetworkManager.coop_active():
		# имя уникально и одинаково на обеих машинах: спавнер адресует узлы по нему
		e.name = "Enemy_%d" % int(payload.get("seq", 0))
		# авторитет врага — сервер: клиент его только рисует
		e.set_multiplayer_authority(1)
	e.position = payload.get("pos", Vector3.ZERO)
	e.ready.connect(_on_enemy_ready.bind(e, payload), CONNECT_ONE_SHOT)
	if into != null:
		into.add_child(e)
	return e


## Враг вошёл в мир. Тело собирается здесь, а не до `add_child`: так порядок
## (`_ready` → `configure`) совпадает у соло, хоста и гостя.
func _on_enemy_ready(e: Node, payload: Dictionary) -> void:
	if e == null or not is_instance_valid(e):
		return
	var type_id := str(payload.get("type", "pit_fighter"))
	var arch: Dictionary = Enemies.get_arch(type_id)
	e.configure(arch, int(payload.get("wave", run.wave)), run.loc,
		str(payload.get("side", "enemy")), bool(payload.get("elite", false)),
		str(payload.get("trait", "")), float(payload.get("hp_scale", 1.0)),
		float(payload.get("dmg_scale", 1.0)))
	# a fighter that materialises inside a hazard must not lose health on the
	# first frame: max_hp is final by now, so the pool and the bar are reset to
	# it, and 0.25 s of spawn invulnerability covers collisions and stray hits
	e.hp = e.max_hp
	e.spawn_grace = 0.6
	e.spawn_invuln = SPAWN_INVULN
	e.refresh_health_bar()
	e.face_towards(Vector3.ZERO)
	if NetworkManager.coop_active():
		e._setup_net_sync(["position", "rotation", "state", "state_t", "hp", "alive"])
	fighters.append(e)
	if _is_boss_type(type_id):
		Music.play_state("BOSS", {"loc": str(run.loc_id), "force": true})
		Music.play_stinger("intro")
	if fx != null:
		fx.ring(e.position, 1.4, Color("f0b64b"))


## A gate position with breathing room from every fire and solid hazard.
func _clear_spawn_point(base_ang: float) -> Vector3:
	var best := base_ang
	var best_room := -999.0
	var step := 0
	while step < 24:
		var swing: float = float(step) * 0.13
		var a: float = base_ang + (swing if step % 2 == 0 else -swing)
		var p := Vector3(cos(a), 0.0, sin(a)) * (radius_limit - 1.8)
		var room := _hazard_room(p)
		if room > best_room:
			best_room = room
			best = a
		if room > 1.0:
			break
		step += 1
	return Vector3(cos(best), 0.0, sin(best)) * (radius_limit - 1.8)


## Free metres between a point and the nearest fire/solid hazard's edge.
func _hazard_room(p: Vector3) -> float:
	var worst := 99.0
	for h in hazards:
		if h == null:
			continue
		var kind := str(h.get("kind", ""))
		if kind != "fire" and kind != "solid":
			continue
		var spot: Vector3 = h["pos"]
		var need: float = float(h["radius"]) + 1.5
		worst = minf(worst, Vector2(p.x - spot.x, p.z - spot.z).length() - need)
	return worst


func summon_allies(count: int, duration: float, power: float) -> void:
	# союзники спавнятся на сервере и приезжают гостю спавнером врагов? нет —
	# это те же тела, но их спавнит только хост, чтобы не было двух наборов
	if NetworkManager.coop_active() and not NetworkManager.is_host():
		return
	var spawn = mini(count, 3 - ally_count())
	var i = 0
	var arch: Dictionary = Enemies.get_arch("pit_fighter")
	while i < spawn:
		var e = EnemyScript.new()
		e.arena = self
		e.arch_id = "pit_fighter"
		e.ally_ttl = duration
		add_child(e)
		var ang = randf() * TAU
		e.position = player.position + Vector3(cos(ang), 0.0, sin(ang)) * 1.6
		e.configure(arch, int(run.wave), run.loc, "ally", false, "", 1.0, 1.0)
		e.damage *= power
		e.hp = e.max_hp
		e.spawn_invuln = SPAWN_INVULN
		e.refresh_health_bar()
		fighters.append(e)
		fx.ring(e.position, 1.2, Color("6ea8fe"))
		i += 1


func spawn_projectile(origin: Vector3, dir: Vector3, dmg: float, source, color: Color,
		opts: Dictionary = {}) -> void:
	var p = ProjectileScript.new()
	add_child(p)
	p.setup(self, source, origin, dir, dmg, color, 26.0)
	# Round 51 — «рикошет» и «пилум с огнём»: снаряд несёт своё поведение с
	# собой, а не спрашивает пул наград на каждом кадре.
	p.bounces = int(opts.get("bounces", 0))
	p.ignite = opts.get("burn", {})
	# «Рикошет» — награда игрока: чужие снаряды отскакивать не начинают
	if p.bounces <= 0 and source != null and is_instance_valid(source) and source == player \
			and run != null and run.has_method("has_boon") and run.has_boon("ricochet"):
		p.bounces = 1


## Поджог по площади: «огненный вихрь» и «долгий греческий огонь» бьют не
## только уроном, но и статусом. Огонь вешается только живым.
func apply_burn_area(center: Vector3, radius_v: float, dps: float, sec: float, source) -> int:
	var caught := 0
	for f in hostiles_of(source):
		if f == null or not is_instance_valid(f) or not f.is_alive():
			continue
		var d: Vector3 = f.position - center
		d.y = 0.0
		if d.length() <= radius_v + float(f.radius):
			f.apply_burn(dps, sec)
			caught += 1
	return caught


func damage_area(center: Vector3, radius_v: float, dmg: float, source, knock: float, stun_time: float) -> void:
	for f in hostiles_of(source):
		var d: Vector3 = f.position - center
		d.y = 0.0
		if d.length() <= radius_v + float(f.radius):
			f.take_damage(dmg, center, source, {"knock": knock, "stun": stun_time})


func explode(center: Vector3, radius_v: float, dmg: float, source, burn: float) -> void:
	damage_area(center, radius_v, dmg, source, 12.0, 0.3)
	for f in hostiles_of(source):
		var d: Vector3 = f.position - center
		d.y = 0.0
		if d.length() <= radius_v + float(f.radius) and burn > 0.0:
			# Round 47: взрыв способности — это огонь, а не порез
			f.apply_burn(burn, 3.0)
	if fx != null:
		fx.boom(center, radius_v, Color("ff7a2a"))
	shake(0.7)


## «Пироман Колизея»: a body that dies in a brazier bursts into sparks and sets
## its neighbours alight. Only the victim's own side burns — a dying enemy takes
## his brothers with him, not the gladiator standing next to the fire.
func brazier_explosion(center: Vector3, radius_v: float, dmg: float, victim, burn_dps: float, burn_time: float) -> int:
	var caught = 0
	# a copy: a brother who dies to these sparks leaves `fighters` mid-loop
	for f in fighters.duplicate():
		if f == null or not is_instance_valid(f) or f == victim or not f.is_alive():
			continue
		if victim != null and str(f.faction) != str(victim.faction):
			continue
		var d: Vector3 = f.position - center
		d.y = 0.0
		if d.length() > radius_v + float(f.radius):
			continue
		# the sparks are not a brazier: they wound and ignite, they do not chain
		f.take_damage(dmg, center, null, {"ignore_block": true, "knock": 7.0})
		if burn_dps > 0.0 and f.is_alive():
			# Round 47: поджог — это огонь, а не «кровотечение»: свой визуал
			f.apply_burn(burn_dps, burn_time)
		if fx != null:
			fx.embers(f.position + Vector3(0.0, 1.0, 0.0))
		caught += 1
	if fx != null:
		fx.sparks(center + Vector3(0.0, 1.2, 0.0), Vector3.UP, Color("ffb066"))
		fx.ring(center, radius_v, Color("ff7a2a"))
		fx.dust(center)
	shake(0.45)
	SFXManager.play_at("brazier_burn", center, -2.0, 0.86)
	return caught


## Leaves a coin or a flask on the sand. The pickup collects itself when the
## gladiator walks over it, so a reward never costs a button press.
func spawn_pickup(kind: String, pos: Vector3, value: int = 25, fraction: float = 0.20) -> Node3D:
	var drop = PickupScript.new()
	drop.name = "Pickup"
	drop.arena = self
	drop.position = clamp_position(pos, 0.6) + Vector3(0.0, 0.0, 0.0)
	add_child(drop)
	drop.setup(kind, value, fraction)
	pickups.append(drop)
	if fx != null:
		fx.ring(drop.position, 0.8, Color("fde047") if kind != "flask" else Color("7fd07f"))
	return drop


func forget_pickup(drop) -> void:
	pickups.erase(drop)


func pickup_count() -> int:
	return pickups.size()


func add_buff(duration: float, dmg_mult: float, attack_speed_mult: float) -> void:
	buff_t = duration
	buff_dmg = dmg_mult
	buff_as = attack_speed_mult


func buff_damage_mult() -> float:
	return buff_dmg if buff_t > 0.0 else 1.0


func buff_attack_speed() -> float:
	return buff_as if buff_t > 0.0 else 1.0


# ---------------------------------------------------------------- events

func on_wave_started(wave: int) -> void:
	if fx != null:
		fx.ring(Vector3.ZERO, radius_limit * 0.9, Color("f0b64b"))
	if not _boss_alive():
		Music.play_state("COMBAT", {"loc": str(run.loc_id)})
	SFXManager.play_at("crowd_cheer", Vector3.ZERO, -10.0, 1.02)


func on_wave_cleared(cleared: int) -> void:
	# Round 47: волна кончилась — ни один статусный визуал не переживает её
	for f in fighters:
		if f != null and is_instance_valid(f):
			f.clear_all_status_vfx()
	if crowd != null:
		crowd.set_excite(1.0)
	# Round 52 — зачищенная волна: живой гладиатор отвечает клипом победы, а не
	# продолжает стоять в боевой стойке под фанфары.
	if player != null and is_instance_valid(player) and player.has_method("celebrate"):
		player.celebrate()
	SFXManager.play_at("crowd_cheer", Vector3.ZERO, -4.0, 1.0)
	_crowd_roar_t = 6.0
	Music.play_state("INTERMISSION", {"loc": str(run.loc_id), "force": true})
	if training_mode:
		return
	if cleared >= int(run.loc["goal_wave"]):
		finish_run(true)


## Round 42 — единственный канал событий полигона. Боевой код игрока и врага
## зовёт его, не зная, идёт ли обучение: без режиссёра вызов ничего не делает.
func tutorial_notify(kind: String, info: Dictionary = {}) -> void:
	if tutorial != null and is_instance_valid(tutorial):
		tutorial.notify(kind, info)


## Финал полигона: баннер, короткая пауза и возврат в лудус (без экрана
## результатов — в обучении нечего записывать в летопись).
func finish_tutorial() -> void:
	if ended:
		return
	ended = true
	input_locked = true
	if hud != null:
		hud.banner(Loc.t("tutorial.done.title"))
	SFXManager.play_ui("ui_economy", -2.0, 1.1)
	var timer = get_tree().create_timer(2.0)
	timer.timeout.connect(_back_to_ludus)


func _back_to_ludus() -> void:
	if not is_inside_tree():
		return
	App.show_lobby()


## Легаси-вход обучения: теперь ведёт в финал полигона (возврат в лудус).
func on_training_complete() -> void:
	finish_tutorial()


func finish_run(conquered: bool) -> void:
	if ended:
		return
	ended = true
	input_locked = true
	Music.play_state("VICTORY" if conquered else "DEFEAT", {"force": true})
	if hud != null:
		hud.show_end(conquered)
	if conquered:
		SFXManager.play_ui("ui_economy", -2.0, 0.9)
	if run != null and run.contract_done():
		# контракт толпы выполнен — трибуны ликуют
		SFXManager.play_at("crowd_cheer", Vector3.ZERO, -2.0, 0.96)
	var timer = get_tree().create_timer(2.2)
	timer.timeout.connect(_finish_now.bind(conquered))


func _finish_now(conquered: bool) -> void:
	if App.run == null:
		return
	App.end_run(conquered)


func on_fighter_died(f) -> void:
	fighters.erase(f)
	if f == null or not is_instance_valid(f):
		return
	if bool(f.is_boss):
		Music.play_state("COMBAT", {"loc": str(run.loc_id), "force": true})
	if bool(f.is_player):
		# Round 38 — кооп на двоих: бой кончается, только когда легли ОБА.
		# Смерть напарника — это падение камеры и вскрик толпы, а не конец забега.
		if NetworkManager.coop_active():
			var still_up := false
			for other in fighters:
				if other != null and is_instance_valid(other) and other.is_alive() \
						and str(other.faction) == "player":
					still_up = true
			if still_up:
				shake(0.5)
				SFXManager.set_crowd(0.5)
				return
		player_dead = true
		input_locked = true
		shake(0.9)
		SFXManager.set_crowd(0.2)
		return
	if str(f.faction) == "enemy":
		# Round 38: смерть, которую симулировал хост, приезжает гостю готовой —
		# труп и кровь он рисует, а денарии и опыт за неё не получает
		if f.has_method("is_net_remote") and bool(f.is_net_remote()):
			if fx != null:
				fx.blood(f.position + Vector3(0, 1.0, 0), Vector3.UP, 10)
				fx.ring(f.position, 1.1, Color("c02020"))
			# У каждого свой забег: гость получает те же денарии и опыт за
			# убийство, которое симулировал хост, иначе он не растёт в коопе
			var arch_g: Dictionary = Enemies.get_arch(str(f.arch_id))
			var leveled_g: bool = run.on_kill(int(arch_g["denarii"]), int(arch_g["xp"]),
				bool(f.is_boss))
			if leveled_g:
				offer_level_up()
			return
		var arch: Dictionary = Enemies.get_arch(str(f.arch_id))
		var leveled: bool = run.on_kill(int(arch["denarii"]), int(arch["xp"]), bool(f.is_boss))
		if crowd != null:
			crowd.set_excite(1.0)
			# рост одобрения толпы: рёв не чаще раза в 6 секунд
			if _crowd_roar_t <= 0.0:
				_crowd_roar_t = 6.0
				SFXManager.play_at("crowd_cheer", f.position, -8.0, 1.05)
		if fx != null:
			fx.blood(f.position + Vector3(0, 1.0, 0), Vector3.UP, 10)
			fx.ring(f.position, 1.1, Color("c02020"))
		_grant_streak(f)
		if leveled:
			offer_level_up()


## Kill chain: fury for every link (berserk comes roaring back), a gold burst
## that grows with the streak, and a crowd roar every fifth kill.
func _grant_streak(f) -> void:
	if streak_t > 0.0:
		streak += 1
	else:
		streak = 1
	streak_t = STREAK_WINDOW
	var alive_player = player != null and is_instance_valid(player) and player.is_alive()
	if alive_player:
		player.add_fury(3.0 + minf(6.0, float(streak) * 0.5))
	if fx != null:
		fx.sparks(f.position + Vector3(0, 0.9, 0), Vector3.UP, Color("ffcf5a"))
		fx.ring(f.position, 0.9 + minf(1.2, float(streak) * 0.12), Color("f0b437"))
	if streak > 0 and streak % 5 == 0:
		SFXManager.play_at("crowd_cheer", f.position, -4.0, 1.12)
		if alive_player:
			player.add_fury(10.0)
		# five links in a row buy a short frenzy: +15 % damage and swing speed.
		# This is the Vampire-Survivors pull — the fight feeds the fighter.
		add_buff(5.0, 1.15, 1.15)
		if crowd != null:
			crowd.set_excite(1.0)
		banner(Loc.tf("hud.killstreak", [str(streak)]))


func on_fighter_damaged(f, dmg: float, from_pos: Vector3, res: Dictionary) -> void:
	if fx == null:
		return
	var color = Color("f2e6cc")
	if bool(res.get("blocked", false)):
		color = Color("9aa3ad")
	elif bool(f.is_player):
		color = Color("ff6a5a")
	var big = float(dmg) >= 30.0
	fx.number(f.position + Vector3(0, 2.0, 0), dmg, color, big)
	if show_blood and randf() < 0.5:
		var dir: Vector3 = f.position - from_pos
		dir.y = 0.0
		fx.blood(f.position + Vector3(0, 1.1, 0), dir.normalized(), 4)
		fx.blood_decal(f.position, randf_range(0.35, 0.7))
	if bool(f.is_player):
		shake(0.3)


func offer_level_up() -> void:
	if level_up_pending or ended:
		return
	level_up_pending = true
	level_up_modal = LevelUpScript.new()
	level_up_modal.arena = self
	add_child(level_up_modal)
	Music.play_state("SHOP", {"loc": str(run.loc_id)})
	get_tree().paused = true


## Round 37 — оружие сменилось картой драфта (или ещё чем-то вне спавна).
## Боец пересобирает меш, хват, стойку и удары, HUD перекрашивает слот Q.
func apply_weapon_change() -> void:
	if player == null or not is_instance_valid(player):
		return
	if player.has_method("apply_weapon"):
		player.apply_weapon("")
	if hud != null and hud.has_method("refresh_q_slot"):
		hud.refresh_q_slot()


func close_level_up() -> void:
	level_up_pending = false
	if level_up_modal != null and is_instance_valid(level_up_modal):
		level_up_modal.queue_free()
	level_up_modal = null
	get_tree().paused = false
	Music.play_state("COMBAT", {"loc": str(run.loc_id), "force": true})


func open_pause() -> void:
	if paused_menu != null or ended:
		return
	# never freeze the pause screen behind a hitstop
	_hitstop_until = 0
	Engine.time_scale = 1.0
	input_locked = true
	paused_menu = PauseScript.new()
	paused_menu.arena = self
	add_child(paused_menu)
	get_tree().paused = true


func resume() -> void:
	if paused_menu != null and is_instance_valid(paused_menu):
		paused_menu.queue_free()
	paused_menu = null
	if level_up_pending:
		return
	get_tree().paused = false
	input_locked = false


func quit_to_lobby() -> void:
	get_tree().paused = false
	App.run = null
	App.show_lobby()


func retry() -> void:
	get_tree().paused = false
	App.restart_run()


func apply_settings() -> void:
	if sun != null:
		sun.shadow_enabled = bool(Save.get_setting("shadows", true))
	if world_env != null and world_env.environment != null:
		world_env.environment.glow_enabled = bool(Save.get_setting("post_fx", true))
	show_numbers = bool(Save.get_setting("damage_numbers", true))
	show_blood = bool(Save.get_setting("blood", true))
	if ink != null and is_instance_valid(ink):
		ink.apply()
	if fx != null:
		fx.enabled = true
		fx.numbers = show_numbers
	if decals != null:
		decals.blood_enabled = show_blood


# ---------------------------------------------------------------- fx wrappers

## Opt-in only: «ТРЯСКА КАМЕРЫ ВКЛ» ships switched off, and every combat call is
## gated here, so a frame never shakes unless the player asks for it.
func shake(amount: float) -> void:
	if not bool(Save.get_setting("shake", false)):
		shake_amount = 0.0
		return
	shake_amount = minf(1.6, shake_amount + amount)


func banner(text: String) -> void:
	if hud != null:
		hud.banner(text)


func fx_ring(pos: Vector3, radius_v: float, color: Color) -> void:
	if fx != null:
		fx.ring(pos, radius_v, color)


## Кольцо не на песке, а на заданной высоте: белый удар апперкота вспыхивает
## вокруг кулака, а не под ногами.
func fx_ring_at(pos: Vector3, radius_v: float, color: Color) -> void:
	if fx != null and fx.has_method("ring_at"):
		fx.ring_at(pos, radius_v, color)


func fx_tag(pos: Vector3, text: String, color: Color) -> void:
	if fx != null:
		fx.tag(pos, text, color)


## Throws the scutum: a spinning disc that flies straight and can detonate an
## overheated enemy's armour.
func fire_shield(from_fighter: Node3D, dir: Vector3, dmg: float) -> ShieldProjectile:
	var proj := ShieldProjectile.new()
	proj.arena = self
	proj.owner_fighter = from_fighter
	proj.damage = dmg
	add_child(proj)
	proj.global_position = from_fighter.global_position + Vector3(0, 1.1, 0) + dir.normalized() * 0.9
	proj.velocity = dir.normalized() * ShieldProjectile.SPEED
	proj.hit_fighter.connect(_on_shield_hit)
	return proj


func _on_shield_hit(_f) -> void:
	fx_shake(0.25)


## Armour overload: everything hostile inside the radius is staggered and burnt.
func shield_burst(centre: Vector3, radius: float, dmg: float, stun: float, source: Node3D) -> void:
	fx_ring(centre, radius, Color("ff6a1a"))
	fx_ring(centre, radius * 0.6, Color("ffb347"))
	fx_shake(0.6)
	SFXManager.play_at("hit_blunt", centre, -2.0, 0.6)
	for f in fighters:
		if f == null or not is_instance_valid(f) or f == source:
			continue
		if not bool(f.alive):
			continue
		var d: Vector3 = f.global_position - centre
		d.y = 0.0
		if d.length() > radius:
			continue
		if f.has_method("take_damage"):
			f.take_damage(dmg, centre, source, {"knock": 7.0, "stun": stun, "ignore_block": true})


func fx_parry(pos: Vector3) -> void:
	if fx != null:
		fx.ring(pos, 1.0, Color("6bff9c"))


func fx_dust(pos: Vector3) -> void:
	if fx != null:
		fx.dust(pos)


## ------------------------------------------------------- round 36: следы песка
##
## Один вход для всех способностей: `kind` — вид следа, `opts` — размер,
## поворот, цвет и время жизни. Пул сам решает, когда гасить.

func fx_decal(kind: String, pos: Vector3, opts: Dictionary = {}) -> void:
	if decals != null:
		decals.spawn(kind, pos, opts)


## Борозда/траншея между двумя точками: длина и поворот считаются здесь, чтобы
## вызывающая сторона думала о бое, а не о геометрии.
func fx_trace_line(kind: String, from: Vector3, to: Vector3, width: float,
		life: float, color: Color = Color(1, 1, 1, 1)) -> void:
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var length := flat.length()
	if length < 0.05:
		return
	var dir := flat / length
	# плоскость XZ: yaw = 0 смотрит в +Z, поэтому ось «длины» — это +Z
	var yaw := atan2(dir.x, dir.z)
	var mid := (from + to) * 0.5
	var opts := {
		"size": Vector2(width, length), "yaw": yaw, "life": life,
	}
	if color.a > 0.99:
		fx_decal(kind, mid, opts)
		return
	opts["color"] = color
	fx_decal(kind, mid, opts)


## Призрак рывка: снимок модели в текущей позе.
func fx_ghost(node: Node3D, color: Color = Color("e6c88a"), life: float = 0.3,
		alpha: float = 0.42) -> void:
	if fx != null:
		fx.ghost(node, color, life, alpha)


## Столб искр и пыли (берсерк, удар о землю).
func fx_column(pos: Vector3, radius_v: float = 0.9, color: Color = Color("ff7a3a"),
		life: float = 0.9) -> void:
	if fx != null:
		fx.column(pos, radius_v, color, life)


## Пыльный отпечаток приземления: кольцо + облако.
func fx_landing(pos: Vector3, radius_v: float = 1.1) -> void:
	if fx != null:
		fx.landing(pos, radius_v)


## Искры-лепестки с трибун: падают сверху и гаснут (эффект «власти»).
func fx_petals(pos: Vector3, radius_v: float = 2.2, color: Color = Color("ffd27a"),
		life: float = 2.5) -> void:
	if fx != null:
		fx.petals(pos, radius_v, color, life)


## Sparks and blood at the exact point of contact, as one-shot GPU particles.
func fx_sparks(pos: Vector3, dir: Vector3, color: Color = Color("ffd27a")) -> void:
	if fx != null:
		fx.sparks(pos, dir, color)


## A dragged groove in the sand: a shield charge, a body thrown, a heavy blow.
func fx_scar(pos: Vector3, dir: Vector3) -> void:
	if fx != null and show_blood:
		fx.scar(pos, dir)


func fx_brazier_embers(pos: Vector3) -> void:
	if fx != null:
		fx.embers(pos)


func fx_blood_burst(pos: Vector3, dir: Vector3) -> void:
	if fx != null and show_blood:
		fx.blood_burst(pos, dir)


func fx_blood(pos: Vector3, dir: Vector3) -> void:
	if fx != null and show_blood:
		fx.blood(pos, dir, 5)
		fx.blood_decal(pos, randf_range(0.32, 0.6))


## Round 35 — шлейфы спецударов. Дуга (крюк фалькаты, кольцо лабриса), луч
## (натиск копья), трещины (сейсмический удар булавы) и сеть ретиария.
func fx_arc(pos: Vector3, radius_v: float, arc_deg: float, color: Color,
		life: float = 0.32, width: float = 0.55, from_deg: float = 0.0) -> void:
	if fx != null:
		fx.ribbon_arc(pos, radius_v, arc_deg, color, life, width, from_deg)


func fx_beam(from: Vector3, to: Vector3, color: Color, life: float = 0.26,
		width: float = 0.16) -> void:
	if fx != null:
		fx.beam(from, to, color, life, width)


func fx_cracks(pos: Vector3, radius_v: float) -> void:
	if fx != null:
		fx.cracks(pos, radius_v)


func fx_net(pos: Vector3, radius_v: float, life: float = 2.0) -> void:
	if fx != null:
		fx.net(pos, radius_v, Color(0.82, 0.86, 0.9, 0.92), life)


func fx_boom(pos: Vector3, radius_v: float) -> void:
	if fx != null:
		fx.boom(pos, radius_v, Color("ff7a2a"))


# ------------------------------------------------------------------ bosses

## Boss archetypes: the shipped "champion" plus the named bosses the soundtrack
## is themed around, so a future data entry is recognised without new wiring.
const BOSS_TYPES := ["champion", "warlord", "dune_tyrant", "storm_chief", "frost_jarl", "cinder_colossus"]


func _is_boss_type(type_id: String) -> bool:
	if BOSS_TYPES.has(type_id):
		return true
	var arch: Dictionary = Enemies.get_arch(type_id)
	return bool(arch.get("boss", false))


func _boss_alive() -> bool:
	for f in fighters:
		if f != null and is_instance_valid(f) and bool(f.is_boss) and bool(f.alive):
			return true
	return false
