extends Node
## `--bench`: замер производительности, памяти и загрузки на настоящем движке.
##
##   /tmp/godot-bin --headless --path godot -- --bench
##
## Зачем. До этого раунда в проекте не было ни одного обращения к
## `Performance`: ни времени кадра, ни физики, ни числа узлов, ни памяти.
## Headless-прогон smoke проверяет «работает ли», но не «сколько это стоит»,
## поэтому регресс вида «стало в два раза дороже» ловился только на глаз.
##
## Что меряет. Для каждой арены: время загрузки боя (от `App.start_run` до
## готового игрока), затем 6 секунд боя с шестью врагами — время process и
## физики (p50/p95/max), число узлов и объектов, draw calls, примитивы,
## видеопамять и статическая память. Времени рендера в `Performance` нет, а в
## headless он и не считается, поэтому кадр описывают счётчики отрисовки.
## После арены — возврат в лобби и проверка, что узлы и объекты вернулись к
## исходному уровню (утечка видна сразу, а не «на выходе»).
##
## Порог. Сравнение с `res://docs/perf/baseline.json` (его пишет первый прогон,
## дальше файл лежит в репозитории) и жёсткие бюджеты ниже. Провал — код 1.
##
## Отчёт: `.ci/perf.txt` (человеку) и `.ci/perf.json` (база для следующего
## сравнения). В CI шаг идёт сразу после аудита и до публикации сводки.

## Сколько секунд греть сцену и сколько мерить.
const WARMUP := 1.0
const MEASURE := 6.0
## Сколько врагов держим на арене во время замера.
const FIGHTERS := 6
const ARENAS := ["colosseum", "carthage", "germania"]

## Отчёт пишется в `user://`, а CI забирает его в `.ci/perf.txt` и `.ci/perf.json`:
## писать в `res://` из игры нельзя (в экспортированной сборке он только на чтение).
const REPORT_TXT := "user://perf.txt"
const REPORT_JSON := "user://perf.json"
const BASELINE_JSON := "res://docs/perf/baseline.json"

## Жёсткие бюджеты: провал независимо от базы. Опираются на медиану кадра, а не
## на p95. Godot считает `TIME_PROCESS` по стенным часам, поэтому вытеснение
## процесса соседом по железу попадает в замер целиком: на неизменном коде p95
## четырёх прогонов — 14, 58, 200 и 508 мс при медиане 8 мс и 145 fps. Медиана
## вытеснение не замечает, p95 остаётся в отчёте справочно.
const BUDGET_PROCESS_P50 := 40.0      # мс на кадр (process, медиана)
const BUDGET_PHYSICS_P95 := 10.0      # мс на кадр (физика)
const BUDGET_NODES := 45000
const BUDGET_OBJECTS := 60000
const BUDGET_MEMORY_MB := 900.0
const BUDGET_LOAD_MS := 6000.0        # загрузка боя
const BUDGET_DRAW_CALLS := 5000       # в GL-прогоне их ~4.5 тыс.

## Формат базы. Версия нужна, чтобы старый файл без калибровки не сравнивался
## с новым форматом: база без `version` считается «ещё не измеряли».
const BASELINE_VERSION := 2

## Допуск к базе по счётчикам. Структура (узлы, объекты, память) почти не
## плавает — её держим узко, время на общем раннере гуляет в разы, поэтому
## нормируется калибровкой и всё равно имеет широкий допуск.
const REGRESSION_PCT := {
	"process_p50": 100.0,
	"physics_p95": 200.0,
	"load_ms": 100.0,
	"nodes": 20.0,
	"objects": 20.0,
	"draw_calls": 25.0,
	"primitives": 25.0,
	"memory_mb": 25.0,
}

var _samples: Array = []
var _headless: bool = true
var _calibration_ms: float = 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# В headless счётчики отрисовки нулевые (рендерера нет), поэтому тот же
	# замер гоняется ещё и под Xvfb: там видны draw calls, примитивы, видеопамять.
	_headless = DisplayServer.get_name() == "headless"
	print("=== Arena Victrix bench === %s, %d арены, %d врагов, %.0f с боя"
		% ["headless" if _headless else str(DisplayServer.get_name()),
			ARENAS.size(), FIGHTERS, MEASURE])
	seed(1337)
	_calibration_ms = _calibrate_ms()
	var watchdog := Timer.new()
	watchdog.one_shot = true
	watchdog.wait_time = 420.0
	watchdog.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(watchdog)
	watchdog.timeout.connect(_on_watchdog)
	watchdog.start()
	_run()


func _on_watchdog() -> void:
	print("BENCH WATCHDOG")
	get_tree().quit(2)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _screen() -> Node:
	if App.host == null or App.host.get_child_count() == 0:
		return null
	return App.host.get_child(0)


## Экран боя, а не лобби/казармы: у арены есть `hostiles_of`, у меню — нет.
## Без этой проверки `arena.player` падал на `LudusMenu` в первом же кадре.
func _is_arena(node: Node) -> bool:
	return node != null and node.has_method("hostiles_of")


func _mon(key: int) -> float:
	return float(Performance.get_monitor(key))


func _nodes() -> int:
	return int(_mon(Performance.OBJECT_NODE_COUNT))


func _objects() -> int:
	return int(_mon(Performance.OBJECT_COUNT))


func _memory_mb() -> float:
	return _mon(Performance.MEMORY_STATIC) / (1024.0 * 1024.0)


## Ждёт, пока арена поднимется и соберёт игрока. Возвращает время ожидания в мс.
func _await_arena(timeout: float = 8.0) -> float:
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < int(timeout * 1000.0):
		var arena = _screen()
		if _is_arena(arena) and arena.player != null:
			return float(Time.get_ticks_msec() - started)
		await get_tree().process_frame
	return -1.0


## Мерит одну арену: загрузка, бой, уборка. Возвращает срез.
func _bench_arena(loc_id: String, idle_nodes: int, idle_objects: int) -> Dictionary:
	_clear_samples()
	var load_ms: float = -1.0
	App.start_run(loc_id, false)
	load_ms = await _await_arena()
	var arena = _screen()
	if not _is_arena(arena):
		print("  %-10s НЕ ЗАПУСТИЛАСЬ" % loc_id)
		return {}
	if arena.director != null:
		arena.director.state = "off"
	await _wait(0.2)
	# ровный состав: одинаковое число врагов на каждой арене
	var i := 0
	while i < FIGHTERS:
		arena.spawn_enemy("pit_fighter", false, "", "enemy")
		i += 1
	await _wait(WARMUP)
	_clear_samples()
	var started := Time.get_ticks_msec()
	var frames := 0
	while Time.get_ticks_msec() - started < int(MEASURE * 1000.0):
		await get_tree().process_frame
		_sample()
		frames += 1
	var slice := _summarise(loc_id, load_ms, frames, arena)
	# уборка: лобби — это состояние покоя, по нему видно утечку тел и мешей
	App.show_lobby()
	await _wait(0.6)
	slice["nodes_after"] = _nodes()
	slice["objects_after"] = _objects()
	slice["nodes_idle"] = idle_nodes
	slice["objects_idle"] = idle_objects
	return slice


func _clear_samples() -> void:
	_samples.clear()


func _sample() -> void:
	_samples.append({
		"process": _mon(Performance.TIME_PROCESS) * 1000.0,
		"physics": _mon(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
	})


func _percentile(values: Array, pct: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	var idx := int(clampf(round(pct / 100.0 * float(sorted.size() - 1)), 0.0,
		float(sorted.size() - 1)))
	return float(sorted[idx])


func _summarise(loc_id: String, load_ms: float, frames: int, arena) -> Dictionary:
	var proc: Array = []
	var phys: Array = []
	for s in _samples:
		proc.append(float(s["process"]))
		phys.append(float(s["physics"]))
	var fighters: int = arena.fighters.size() if arena != null else 0
	var out := {
		"arena": loc_id,
		"load_ms": load_ms,
		"frames": frames,
		"fighters": fighters,
		"process_p50": _percentile(proc, 50.0),
		"process_p95": _percentile(proc, 95.0),
		"process_max": _percentile(proc, 100.0),
		"physics_p95": _percentile(phys, 95.0),
		"nodes": _nodes(),
		"objects": _objects(),
		"draw_calls": int(_mon(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(_mon(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"video_mem_mb": _mon(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0),
		"memory_mb": _memory_mb(),
		"fps": _mon(Performance.TIME_FPS),
	}
	print("  %-10s load %6.1f ms | process p95 %5.2f | physics p95 %5.2f | nodes %6d | objects %6d | draws %5d | prims %7d | mem %6.1f MB | %d кадров, %d бойцов"
		% [loc_id, load_ms, out["process_p95"], out["physics_p95"], out["nodes"],
			out["objects"], out["draw_calls"], out["primitives"], out["memory_mb"],
			frames, fighters])
	return out


## Калибровка машины: один и тот же кусок GDScript на любом раннере. Замер
## времени делится на этот множитель, иначе «медленный раннер» выглядит как
## регресс кода (наблюдали 58 → 200 мс на неизменном коде).
func _calibrate_ms() -> float:
	var acc := 0.0
	var started := Time.get_ticks_usec()
	for i in 300000:
		acc += sqrt(float(i) + 1.0) * 1.000001
	var ms := float(Time.get_ticks_usec() - started) / 1000.0
	# без этого «побочного» чтения цикл может быть выброшен оптимизатором
	if acc < 0.0:
		print("bench: калибровка подозрительна (%f)" % acc)
	return maxf(ms, 0.001)


## Итог по всем аренам: худшее, а не среднее — просадка одной арены уже регресс.
func _totals(slices: Array) -> Dictionary:
	var totals := {
		"process_p50": 0.0, "process_p95": 0.0, "physics_p95": 0.0,
		"nodes": 0, "objects": 0, "draw_calls": 0, "primitives": 0,
		"video_mem_mb": 0.0, "memory_mb": 0.0, "load_ms": 0.0,
	}
	for s in slices:
		if s.is_empty():
			continue
		for key in totals:
			if float(s.get(key, 0.0)) > float(totals[key]):
				totals[key] = float(s[key])
	totals["calibration_ms"] = _calibration_ms
	totals["version"] = BASELINE_VERSION
	return totals


func _check_budgets(totals: Dictionary) -> Array:
	var fails: Array = []
	if float(totals["process_p50"]) > BUDGET_PROCESS_P50:
		fails.append("process p50 %.1f мс > %.1f" % [totals["process_p50"], BUDGET_PROCESS_P50])
	if float(totals["physics_p95"]) > BUDGET_PHYSICS_P95:
		fails.append("physics p95 %.1f мс > %.1f" % [totals["physics_p95"], BUDGET_PHYSICS_P95])
	if int(totals["nodes"]) > BUDGET_NODES:
		fails.append("узлов %d > %d" % [totals["nodes"], BUDGET_NODES])
	if int(totals["objects"]) > BUDGET_OBJECTS:
		fails.append("объектов %d > %d" % [totals["objects"], BUDGET_OBJECTS])
	if float(totals["memory_mb"]) > BUDGET_MEMORY_MB:
		fails.append("память %.0f МБ > %.0f" % [totals["memory_mb"], BUDGET_MEMORY_MB])
	if float(totals["load_ms"]) > BUDGET_LOAD_MS:
		fails.append("загрузка боя %.0f мс > %.0f" % [totals["load_ms"], BUDGET_LOAD_MS])
	if int(totals["draw_calls"]) > BUDGET_DRAW_CALLS:
		fails.append("draw calls %d > %d" % [totals["draw_calls"], BUDGET_DRAW_CALLS])
	return fails


## База считается пустой, пока в ней нет настоящих чисел: файл лежит в
## репозитории с нулями (иначе аудит справедливо ругается на путь `res://`,
## которого нет), а заполняет его первый прогон `--bench`.
func _baseline_totals() -> Dictionary:
	if not FileAccess.file_exists(BASELINE_JSON):
		return {}
	var parsed: Dictionary = _read_json(BASELINE_JSON)
	if parsed.is_empty():
		return {}
	var totals = parsed.get("totals", {})
	if typeof(totals) != TYPE_DICTIONARY:
		return {}
	if int((parsed as Dictionary).get("version", 0)) != BASELINE_VERSION:
		return {}
	if float((totals as Dictionary).get("process_p50", 0.0)) <= 0.0:
		return {}
	return totals


func _check_regressions(totals: Dictionary) -> Array:
	var fails: Array = []
	var base: Dictionary = _baseline_totals()
	if base.is_empty():
		return fails
	# Время пересчитывается на скорость машины: измеренное умножается на
	# base_cal / now_cal, то есть медленный раннер не выглядит регрессом.
	var base_cal := float(base.get("calibration_ms", 0.0))
	var now_cal := float(totals.get("calibration_ms", 0.0))
	var speed := 1.0
	if base_cal > 0.0 and now_cal > 0.0:
		speed = base_cal / now_cal
	for key in ["process_p50", "physics_p95", "nodes", "objects", "draw_calls",
			"primitives", "memory_mb", "load_ms"]:
		var was: float = float(base.get(key, 0.0))
		var now: float = float(totals.get(key, 0.0))
		if was <= 0.0:
			continue
		var norm := now
		if key == "process_p50":
			norm = now * speed
		var limit: float = float(REGRESSION_PCT.get(key, 25.0))
		var pct := (norm - was) / was * 100.0
		if pct > limit:
			fails.append("%s +%.0f %% к базе (%.2f → %.2f%s, допуск +%.0f %%)"
				% [key, pct, was, norm,
					"" if key != "process_p50" else " (норм. по калибровке)",
					limit])
	return fails


func _check_leaks(slices: Array) -> Array:
	var fails: Array = []
	for s in slices:
		if s.is_empty():
			continue
		var idle_nodes := int(s.get("nodes_idle", 0))
		var after_nodes := int(s.get("nodes_after", 0))
		if idle_nodes > 0 and after_nodes > idle_nodes + int(float(idle_nodes) * 0.10):
			fails.append("%s: после боя узлов %d при покое %d (утечка?)"
				% [s["arena"], after_nodes, idle_nodes])
	return fails


func _read_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


func _write_text(path: String, text: String) -> void:
	var dir := path.get_base_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		print("bench: не могу записать ", path)
		return
	f.store_string(text)
	f.close()


func _run() -> void:
	App.show_lobby()
	await _wait(1.0)
	var idle_nodes := _nodes()
	var idle_objects := _objects()
	var idle_mem := _memory_mb()
	print("  покой (лобби): узлов %d, объектов %d, память %.1f МБ" % [idle_nodes, idle_objects, idle_mem])

	var slices: Array = []
	for loc_id in ARENAS:
		var slice: Dictionary = await _bench_arena(str(loc_id), idle_nodes, idle_objects)
		if not slice.is_empty():
			slices.append(slice)
	if slices.is_empty():
		print("BENCH FAILED: ни одна арена не поднялась")
		get_tree().quit(1)
		return

	var totals := _totals(slices)
	var fails: Array = []
	# Гейты — только в headless: там нет рендера, числа стабильны, и именно этот
	# прогон лежит в базе. Прогон под Xvfb (llvmpipe) даёт draw calls и
	# видеопамять, но его время кадра зависит от софтверного GL, а не от кода.
	if _headless:
		fails.append_array(_check_budgets(totals))
		fails.append_array(_check_regressions(totals))
		fails.append_array(_check_leaks(slices))

	var lines: Array = []
	lines.append("=== perf: %d арены, %d бойцов, %.0f с боя на арену ===" % [
		ARENAS.size(), FIGHTERS, MEASURE])
	lines.append("калибровка машины: %.1f мс на фиксированный цикл (база нормируется на неё)"
		% _calibration_ms)
	lines.append("godot %s, %s%s" % [str(Engine.get_version_info().get("string", "?")),
		"headless (гейт)" if _headless else str(DisplayServer.get_name()),
		"" if _headless else " (только числа: софтверный GL)"])

	var report_txt := REPORT_TXT if _headless else "user://perf-gl.txt"
	var report_json := REPORT_JSON if _headless else "user://perf-gl.json"
	for s in slices:
		lines.append("%-10s load %6.1f ms | process p95 %5.2f (%5.2f max) | physics p95 %5.2f | nodes %6d | objects %6d | draws %5d | prims %7d | video %6.1f MB | mem %6.1f MB | fps %5.1f"
			% [s["arena"], s["load_ms"], s["process_p95"], s["process_max"],
				s["physics_p95"], s["nodes"], s["objects"], s["draw_calls"],
				s["primitives"], s["video_mem_mb"], s["memory_mb"], s["fps"]])
	lines.append("worst: process p50 %.2f / p95 %.2f ms, physics p95 %.2f ms, nodes %d, objects %d, draws %d, mem %.1f MB, load %.0f ms"
		% [totals["process_p50"], totals["process_p95"], totals["physics_p95"],
			totals["nodes"], totals["objects"], totals["draw_calls"],
			totals["memory_mb"], totals["load_ms"]])
	lines.append("budgets: process p50 %.0f ms (p95/max — справочно), physics %.0f ms, nodes %d, objects %d, draws %d, mem %.0f MB, load %.0f ms"
		% [BUDGET_PROCESS_P50, BUDGET_PHYSICS_P95, BUDGET_NODES, BUDGET_OBJECTS,
			BUDGET_DRAW_CALLS, BUDGET_MEMORY_MB, BUDGET_LOAD_MS])
	if not _headless:
		lines.append("baseline: не сравнивается (прогон под GL)")
	elif _baseline_totals().is_empty():
		lines.append("baseline: ещё не измеряли — этот прогон записывает базу, сравнение со следующего")
	else:
		lines.append("baseline: %s (допуски: время +%.0f %%, структура +%.0f %%)"
			% [BASELINE_JSON, float(REGRESSION_PCT["process_p50"]),
				float(REGRESSION_PCT["nodes"])])
	for f in fails:
		lines.append("FAIL: " + str(f))
	lines.append("BENCH PASSED" if fails.is_empty() else "BENCH FAILED")
	var text := "\n".join(lines) + "\n"
	print(text)

	_write_text(report_txt, text)
	var json_text := JSON.stringify({
		"totals": totals,
		"arenas": slices,
		"budgets": {
			"process_p50": BUDGET_PROCESS_P50,
			"physics_p95": BUDGET_PHYSICS_P95,
			"nodes": BUDGET_NODES, "objects": BUDGET_OBJECTS,
			"draw_calls": BUDGET_DRAW_CALLS,
			"memory_mb": BUDGET_MEMORY_MB, "load_ms": BUDGET_LOAD_MS,
		},
	}, "  ")
	_write_text(report_json, json_text)
	if _headless and fails.is_empty() and _baseline_totals().is_empty():
		# в базе обязана быть версия формата: без неё следующий прогон решит,
		# что базу никто не мерил, и перезапишет её снова
		var base_text := JSON.stringify({
			"version": BASELINE_VERSION,
			"note": "База производительности (headless, гейт). Пишется первым зелёным прогоном --bench; время сравнивается с поправкой на калибровку машины.",
			"totals": totals,
			"arenas": slices,
		}, "  ")
		_write_text(BASELINE_JSON, base_text)
		print("bench: база записана в ", BASELINE_JSON, " — закоммитьте её")
	get_tree().quit(0 if fails.is_empty() else 1)
