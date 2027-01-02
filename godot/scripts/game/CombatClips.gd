class_name CombatClips
extends RefCounted
## Round 49 — боевые клипы из `.glb`: скелет, скин и именованные дорожки.
##
## До этого раунда боевые позы жили только в коде (`ProceduralAnimator`):
## пружины и синусы гнули локальные повороты узлов рига. Клипов как файлов в
## проекте не было вообще. Здесь появляется вторая, файловая правда:
## `godot/assets/animations/combat/*/*.glb` — настоящий glTF со скелетом
## `Skeleton3D`, скиннинг-мешем и именованными клипами.
##
## Как это связано с ригом:
##   * кости названы по `SkeletonProfileHumanoid` (`Hips`, `Chest`, `Head`,
##     `RightUpperArm`…), поэтому ретаргет-контракт — это `BoneMap`, а не
##     самодельный словарь: `build_bone_map()` раскладывает профиль на скелет;
##   * `PROFILE_TO_RIG` переводит профильные кости в узлы процедурного рига
##     (`RightUpperArm` → `arm_r`, `RightLowerArm` → `fore_r`, `Chest` → `torso`);
##   * `apply()` подмешивает позу клипа в живые узлы с весом, поэтому клип
##     можно включать и выключать плавно поверх аниматора.
##
## Скелет и клипы печёт `tools/make_combat_clips.py` (стандартная библиотека
## Python, без зависимостей) — файлы в репозитории воспроизводимы, а не
## нарисованы руками. Все четыре файла проходят `gltf-validator` с нулём
## ошибок и предупреждений.

const DIR := "res://assets/animations/combat/"
const COMMON_FILE := "common/humanoid_combat.glb"

## Школа → файл с клипами ударов. Общие клипы (стойка, смерть, парирование)
## лежат в одном файле на всех.
const SCHOOLS := {
	"sword": "sword_shield/gladius_combat.glb",
	"spear": "spear/hasta_combat.glb",
	"heavy": "heavy/labrys_combat.glb",
}

## Где в клипе кончается замах и где кончается сам взмах, в долях длины.
## FSM и клип живут на разных часах: у врага с телеграфом замах бывает 1.2 с, а
## клип — 0.42 с. Поэтому фаза переводится в долю клипа, а не в абсолютные
## секунды: иначе длинный замах «уезжает» в хвост клипа и держит позу после
## удара вместо позы занесённого клинка.
const WINDUP_PHASE := 0.32
const STRIKE_PHASE := 0.68

## Удар 1..3 цепочки для каждой школы (порядок = `attack_index`).
const ATTACK_CLIPS := {
	"sword": ["swing_1", "swing_2", "swing_3"],
	"spear": ["thrust_1", "thrust_2", "sweep"],
	"heavy": ["overhead", "slam", "cleave"],
}

## Round 52 — клипы, которые до этого раунда лежали в библиотеке без дела:
## стойка, шаг, реакция на удар, парирование и победа. Теперь их включает
## `Fighter.clip_state()`, а веса подмешивания живут в одном месте.
const BODY_CLIPS := ["idle_combat", "walk_combat", "hit_react", "parry", "victory"]
## Клипы, которые крутятся по кругу: их время заворачивается через длину.
const LOOP_CLIPS := ["idle_combat", "walk_combat"]

## Семья клипа: удар, реакция (урон/парирование/победа) или локомоция.
## Между семьями вес сбрасывается в ноль, внутри семьи — тянется дальше,
## чтобы цепочка из трёх ударов не «моргала» на каждом звене.
static func family(clip: String) -> String:
	if clip in LOOP_CLIPS:
		return "locomotion"
	if clip == "hit_react" or clip == "parry" or clip == "victory":
		return "reaction"
	return "attack"


## Время клипа, свёрнутое в его длину для зацикленных клипов.
static func wrap_time(clip: String, t: float, length: float) -> float:
	if length <= 0.0:
		return 0.0
	if clip in LOOP_CLIPS:
		return fmod(maxf(t, 0.0), length)
	return clampf(t, 0.0, length)


## Виды оружия, которые бьют древком: укол вперёд и широкий смах.
const SPEAR_KINDS := ["hasta", "spear", "trident", "pike", "sarissa", "lance", "pilum"]
## Двуручное железо: замах сверху и удар-молот.
const HEAVY_KINDS := ["labrys", "mace", "greatsword", "war_hammer", "great_falx",
	"axe", "hammer", "maul"]

## Кость профиля → узел рига (`CharacterRigBuilder`). Ключи — ровно те имена,
## что в `SkeletonProfileHumanoid`, значения — те, что в словаре рига.
const PROFILE_TO_RIG := {
	"Hips": "hips",
	"Chest": "torso",
	"Head": "head",
	"RightUpperArm": "arm_r",
	"RightLowerArm": "fore_r",
	"RightHand": "hand_r",
	"LeftUpperArm": "arm_l",
	"LeftLowerArm": "fore_l",
	"LeftHand": "hand_l",
	"RightUpperLeg": "leg_r",
	"RightLowerLeg": "shin_r",
	"RightFoot": "foot_r",
	"LeftUpperLeg": "leg_l",
	"LeftLowerLeg": "shin_l",
	"LeftFoot": "foot_l",
}

## Загруженные файлы: один словарь на файл (скелет + свой AnimationPlayer).
var sets: Array = []
## Имя клипа → индекс файла в `sets`.
var clip_index: Dictionary = {}
## Профиль и карта ретаргета: профиль — `SkeletonProfileHumanoid`, карта — `BoneMap`.
var profile: SkeletonProfileHumanoid = null
var bone_map: BoneMap = null
var mapped_bones: int = 0
var unmapped_bones: Array = []
var school: String = "sword"
var error: String = ""


## Собирает набор клипов для вида оружия. Возвращает `null`, если файлов нет
## (например, ассеты ещё не импортированы) — тогда боец живёт на аниматоре, как
## жил до раунда, и ничего не ломается.
static func create(weapon_kind: String, host: Node) -> CombatClips:
	var out: CombatClips = CombatClips.new()
	out.school = school_for(weapon_kind)
	if not out._load(host):
		return null
	return out


## Куда относить вид оружия: `spear`, `heavy` или общий `sword`.
static func school_for(weapon_kind: String) -> String:
	var kind: String = weapon_kind.to_lower()
	if kind in SPEAR_KINDS:
		return "spear"
	if kind in HEAVY_KINDS:
		return "heavy"
	return "sword"


## Имя клипа удара для очередного звена цепочки (1..3).
static func attack_clip(weapon_kind: String, index: int) -> String:
	var names: Array = ATTACK_CLIPS.get(school_for(weapon_kind), [])
	if names.is_empty():
		return ""
	return str(names[clampi(index - 1, 0, names.size() - 1)])


func _load(host: Node) -> bool:
	var wanted: Array = [COMMON_FILE, str(SCHOOLS.get(school, SCHOOLS["sword"]))]
	for rel in wanted:
		var path: String = DIR + str(rel)
		if not ResourceLoader.exists(path):
			error = "missing " + path
			continue
		var packed: Resource = ResourceLoader.load(path)
		if packed == null or not (packed is PackedScene):
			error = "not a scene: " + path
			continue
		var scene: Node = (packed as PackedScene).instantiate()
		if scene == null:
			error = "cannot instance " + path
			continue
		if host != null:
			scene.name = "CombatClips_%s" % str(rel).get_file().get_basename()
			host.add_child(scene)
		var skeleton: Skeleton3D = _find_skeleton(scene)
		var player: AnimationPlayer = _find_player(scene)
		if skeleton == null or player == null:
			error = "no skeleton/player in " + path
			if host != null:
				scene.queue_free()
			continue
		# Сам меш-маркер не рисуем: он нужен только чтобы Godot собрал
		# `Skeleton3D` со скином. Анимация идёт по костям, не по мешу.
		var marker: Node3D = scene as Node3D
		if marker != null:
			marker.visible = false
		var entry: Dictionary = {
			"root": scene,
			"path": path,
			"skeleton": skeleton,
			"player": player,
			"bones": _bone_indices(skeleton),
			"clips": {},
			"animated": {},
		}
		# словари в GDScript — ссылки: правки локального вида видны в наборе
		var set_clips: Dictionary = entry["clips"]
		var set_animated: Dictionary = entry["animated"]
		var names: PackedStringArray = player.get_animation_list()
		for clip_name in names:
			var anim: Animation = player.get_animation(clip_name)
			if anim == null:
				continue
			set_clips[str(clip_name)] = anim.length
			set_animated[str(clip_name)] = _animated_bones(anim)
			clip_index[str(clip_name)] = sets.size()
		sets.append(entry)
	if sets.is_empty():
		return false
	_build_bone_map()
	return clip_index.size() > 0


## Профиль-ретаргет: человеческие кости из `SkeletonProfileHumanoid` ложатся на
## одноимённые кости скелета. Имена в `.glb` уже профильные, поэтому карта
## выходит тождественной, — но именно она, а не константы, решает, что с чем
## связано.
func _build_bone_map() -> void:
	profile = SkeletonProfileHumanoid.new()
	bone_map = BoneMap.new()
	bone_map.profile = profile
	mapped_bones = 0
	unmapped_bones.clear()
	var skeleton: Skeleton3D = null
	if not sets.is_empty():
		skeleton = sets[0]["skeleton"]
	for profile_bone in PROFILE_TO_RIG:
		var bone_name: String = str(profile_bone)
		if profile.find_bone(bone_name) < 0:
			unmapped_bones.append(bone_name)
			continue
		if skeleton != null and skeleton.find_bone(bone_name) < 0:
			unmapped_bones.append(bone_name)
			continue
		# `BoneMap.set_skeleton_bone_name()` ничего не возвращает, поэтому
		# карту проверяем обратным чтением, а не кодом ошибки.
		bone_map.set_skeleton_bone_name(bone_name, bone_name)
		var read_back: StringName = bone_map.get_skeleton_bone_name(bone_name)
		if str(read_back) == bone_name:
			mapped_bones += 1
		else:
			unmapped_bones.append(bone_name)


## Какие кости реально двигает клип: у импортированной glTF дорожки лежат на
## `Skeleton3D` с подписью-именем кости (`Skeleton3D:Hips`).
func _animated_bones(anim: Animation) -> Dictionary:
	var out: Dictionary = {}
	for track in anim.get_track_count():
		if anim.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var path: NodePath = anim.track_get_path(track)
		var bone: String = str(path.get_concatenated_subnames())
		if bone != "":
			out[bone] = true
	return out


func _bone_indices(skeleton: Skeleton3D) -> Dictionary:
	var out: Dictionary = {}
	for i in skeleton.get_bone_count():
		out[skeleton.get_bone_name(i)] = i
	return out


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found: Skeleton3D = _find_skeleton(child)
		if found != null:
			return found
	return null


func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found: AnimationPlayer = _find_player(child)
		if found != null:
			return found
	return null


func has(clip: String) -> bool:
	return clip_index.has(clip)


func clip_names() -> Array:
	return clip_index.keys()


func duration(clip: String) -> float:
	if not clip_index.has(clip):
		return 0.0
	var entry: Dictionary = sets[int(clip_index[clip])]
	return float((entry["clips"] as Dictionary).get(clip, 0.0))


func bone_count() -> int:
	if sets.is_empty():
		return 0
	var skeleton: Skeleton3D = sets[0]["skeleton"]
	return skeleton.get_bone_count()


## Скелет первого файла — для проверок: у обоих файлов он общий по именам.
func skeleton() -> Skeleton3D:
	if sets.is_empty():
		return null
	return sets[0]["skeleton"]


## Поза клипа в момент `t`: `{узел рига: Quaternion}`.
func sample(clip: String, t: float) -> Dictionary:
	var out: Dictionary = {}
	if not clip_index.has(clip):
		return out
	var entry: Dictionary = sets[int(clip_index[clip])]
	var player: AnimationPlayer = entry["player"]
	var skeleton: Skeleton3D = entry["skeleton"]
	var bones: Dictionary = entry["bones"]
	var length: float = float((entry["clips"] as Dictionary).get(clip, 0.0))
	var allow: Dictionary = (entry["animated"] as Dictionary).get(clip, {})
	player.play(clip)
	player.seek(clampf(t, 0.0, length), true)
	player.pause()
	for profile_bone in PROFILE_TO_RIG:
		var bone_name: String = str(profile_bone)
		var skeleton_bone: String = bone_name
		if bone_map != null:
			var mapped: String = bone_map.get_skeleton_bone_name(bone_name)
			if mapped != "":
				skeleton_bone = mapped
		if not bones.has(skeleton_bone):
			continue
		# Кость, которую клип НЕ трогает, остаётся аниматору: у импортированного
		# скелета её поза — rest, и подмешивать её было бы сбросом в ноль.
		if not allow.is_empty() and not allow.has(skeleton_bone):
			continue
		out[str(PROFILE_TO_RIG[profile_bone])] = skeleton.get_bone_pose_rotation(int(bones[skeleton_bone]))
	return out


## Подмешивает позу клипа в узлы рига: `weight` 0 — чистый аниматор, 1 — чистый
## клип. Возвращает число сдвинутых узлов (проверки любят конкретику).
func apply(rig: Dictionary, clip: String, t: float, weight: float) -> int:
	var w: float = clampf(weight, 0.0, 1.0)
	if w <= 0.0:
		return 0
	var pose: Dictionary = sample(clip, t)
	var moved: int = 0
	for key in pose:
		var node = rig.get(key, null)
		if node is Node3D:
			var pivot: Node3D = node
			pivot.quaternion = pivot.quaternion.slerp(pose[key], w)
			moved += 1
	return moved


## Убирает за собой узлы клипов (бойца удаляют — скелеты тоже).
func dispose() -> void:
	for entry in sets:
		var root = entry.get("root", null)
		if root != null and is_instance_valid(root):
			root.queue_free()
	sets.clear()
	clip_index.clear()
