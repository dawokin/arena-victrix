extends Node
## Runs the wave loop: announces waves, staggers spawns, checks clears.
##
## Round 42 — учебный полигон больше не живёт здесь: волны в обучении не
## идут вообще, а шаги ведёт `TutorialDirector`. Здесь осталась одна строчка
## «в обучении волн нет», и никакого счётчика убийств.

const Waves = preload("res://scripts/data/Waves.gd")

var arena = null
var wave: int = 1
var state: String = "prep"
var timer: float = 2.0
var spawn_queue: Array = []
var spawn_timer: float = 0.0

## Round 23: 2.2 s between waves — enough to breathe, not enough to get bored.
const PREP_TIME := 2.2


## Round 38 — волны, враги и дроп принадлежат ХОСТУ. Гость ничего не считает:
## он получает врагов через `MultiplayerSpawner`, а их состояние — синхронизатором.
func is_host_side() -> bool:
	return not NetworkManager.coop_active() or NetworkManager.is_host()


func begin() -> void:
	if arena == null or not is_host_side():
		return
	wave = 1
	if bool(arena.run.training):
		# Round 42: обучение ведёт режиссёр шагов — волн и спавна здесь нет
		state = "off"
		return
	_start_wave(1)


func _process(delta: float) -> void:
	if arena == null or bool(arena.ended) or not is_host_side():
		return
	if state == "fight":
		_tick_fight(delta)
	elif state == "prep":
		timer -= delta
		if timer <= 0.0:
			# _clear_wave() already advanced `wave` to the wave that comes next
			_start_wave(wave)



func _start_wave(n: int) -> void:
	wave = n
	arena.run.wave = n
	spawn_queue = []
	var comp: Array = Waves.composition(n, arena.run.loc)
	var affixes: Array = Waves.affixes(n)
	var elite_chance = Waves.elite_chance(n, arena.run.loc)
	for entry in comp:
		var def: Dictionary = entry
		var count = int(def["count"])
		var type_id = str(def["type"])
		var i = 0
		while i < count:
			var elite = false
			var trait_key = ""
			if type_id != "champion" and affixes.size() > 0 and randf() < elite_chance:
				elite = true
				trait_key = str(affixes[randi() % affixes.size()])
			spawn_queue.append({"type": type_id, "elite": elite, "trait_key": trait_key})
			i += 1
	spawn_queue.shuffle()
	# roles deploy in reading order: fodder first, then the armoured wall, and
	# the throwers last so their glowing steel arrives against a live crowd
	spawn_queue.sort_custom(func(a, b): return _role_rank(a) < _role_rank(b))
	state = "fight"
	spawn_timer = 0.30
	arena.banner(Loc.tf("wave.set", [Waves.roman(n), Waves.title(n)]))
	SFXManager.play_at("crowd_cheer", Vector3.ZERO, -6.0, 1.0)
	arena.on_wave_started(n)


func _tick_fight(delta: float) -> void:
	if spawn_queue.size() > 0:
		# still deploying: never call the wave cleared while enemies are queued
		spawn_timer -= delta
		if spawn_timer <= 0.0:
			spawn_timer = maxf(0.09, 0.30 - float(wave) * 0.010)
			var item: Dictionary = spawn_queue.pop_front()
			arena.spawn_enemy(str(item["type"]), bool(item["elite"]), str(item["trait_key"]), "enemy")
		return
	if arena.hostile_count() == 0:
		_clear_wave()


func _clear_wave() -> void:
	var cleared = wave
	arena.run.add_denarii(18 + cleared * 6)
	arena.run.add_xp(10 + cleared * 3)
	arena.on_wave_cleared(cleared)
	if bool(arena.ended):
		return
	state = "prep"
	timer = PREP_TIME
	wave = cleared + 1
	arena.banner(Loc.t("wave.clear") + "\n" + Loc.tf("wave.bonus", [12 + cleared * 4]))
	# денарии за зачищенную волну
	SFXManager.play_ui("ui_economy", -6.0, 1.06)
	if not arena.level_up_pending:
		arena.run.add_laurels_bonus(12 + cleared * 4)


## 0 = fodder, 1 = heavies, 2 = throwers.
func _role_rank(item: Dictionary) -> int:
	var t := str(item.get("type", ""))
	if t == "sagittarius":
		return 2
	if t == "murmillo" or t == "champion":
		return 1
	return 0


func time_to_next() -> float:
	if state == "prep":
		return maxf(0.0, timer)
	return 0.0


func remaining() -> int:
	return spawn_queue.size() + arena.hostile_count()
