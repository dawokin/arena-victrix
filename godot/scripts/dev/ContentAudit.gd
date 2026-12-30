extends RefCounted
## Round 43 — аудит контента. Один и тот же код работает в трёх местах:
##
##   * `--audit` в CI и на машине разработчика: полный отчёт, код выхода 1 при
##     ошибках (см. `tools/AuditTool.gd`);
##   * клавиша **F9** в самой игре: короткая сводка в консоль и панель поверх
##     любого экрана (см. `scripts/dev/DevTools.gd`);
##   * автотест: `SmokeTest.gd` проверяет, что на текущем контенте аудит чист,
##     и что подсунутый брак он действительно ловит.
##
## Проверки — это не «компилируется ли», а «есть ли смысл»: повторяющиеся id,
## отрицательное hp, цвет не в hex, `{"ru": …}` без английского, разное число
## `%s` в двух переводах, тип врага из волны, которого нет в таблице, путь
## `res://…`, которого нет на диске.
##
## Две группы проверок:
##   * `run()` — только данные в памяти (таблицы + Loc). Работает и в
##     экспортированной сборке, где исходников `.gd` уже нет;
##   * `run(true)` — плюс чтение `.gd` как текста (ключи Loc, пути res://).
##     В экспортированной игре этот слой сам себя отключает с пометкой в отчёте.

const EnemiesData = preload("res://scripts/data/Enemies.gd")
const BoonsData = preload("res://scripts/data/Boons.gd")
const TalentsData = preload("res://scripts/data/TalentsData.gd")
const UpgradesData = preload("res://scripts/data/Upgrades.gd")
const LocationsData = preload("res://scripts/data/Locations.gd")
const ArsenalData = preload("res://scripts/data/Arsenal.gd")
const WavesData = preload("res://scripts/data/Waves.gd")
const StepsData = preload("res://scripts/game/TutorialSteps.gd")
const RigData = preload("res://scripts/game/CharacterRigBuilder.gd")
const CreditsData = preload("res://scripts/data/Credits.gd")
const LocData = preload("res://scripts/core/Loc.gd")

const SCAN_DIRS := ["res://scripts", "res://tools", "res://scenes"]
const HAZARD_KINDS := ["fire", "slow", "solid"]
## Round 51: пул наград переехал с процентных статов на механики. `stat`
## остался в списке только для совместимости со старыми сохранениями —
## карточек такого вида в `Boons.LIST` больше нет.
const BOON_KINDS := ["stat", "weapon", "ability", "special", "modifier"]
## Сколько находок показывает панель F9 (в консоль и в CI идут все).
const PANEL_LIMIT := 12
## Ключи, которым положено совпадать в двух языках: название игры и пример
## адреса для кооператива. Всё остальное совпадение — повод посмотреть глазами.
const SAME_OK := ["app.title", "coop.ip.hint"]
## Расширения, которые аудитор считает файлами при поиске путей res://.
const FILE_EXT := "gd|tscn|tres|escn|res|png|svg|jpg|jpeg|ogg|wav|mp3|woff2|woff|ttf|otf|json|gdshader|import|cfg"


## ------------------------------------------------------------------ report

## Копилка находок. Уровни: "error" (аудит красный) и "warn" (просто замечание).
class Report:
	var checks := 0
	var findings: Array = []
	var skipped: Array = []
	var sections := {}

	func _bump(section: String) -> void:
		if not sections.has(section):
			sections[section] = {"checks": 0, "errors": 0, "warnings": 0}
		var s: Dictionary = sections[section]
		s["checks"] = int(s["checks"]) + 1

	func check(section: String) -> void:
		checks += 1
		_bump(section)

	func error(section: String, code: String, where: String, text: String) -> void:
		check(section)
		findings.append({"level": "error", "code": code, "section": section,
			"where": where, "text": text})
		var s: Dictionary = sections[section]
		s["errors"] = int(s["errors"]) + 1

	func warn(section: String, code: String, where: String, text: String) -> void:
		check(section)
		findings.append({"level": "warn", "code": code, "section": section,
			"where": where, "text": text})
		var s: Dictionary = sections[section]
		s["warnings"] = int(s["warnings"]) + 1

	func skip(section: String, text: String) -> void:
		skipped.append({"section": section, "text": text})

	func count_errors() -> int:
		var n := 0
		for f in findings:
			if str(f["level"]) == "error":
				n += 1
		return n

	func pack() -> Dictionary:
		var errors := count_errors()
		return {
			"checks": checks,
			"errors": errors,
			"warnings": findings.size() - errors,
			"findings": findings,
			"skipped": skipped,
			"sections": sections,
			"ok": errors == 0,
		}


## ---------------------------------------------------------------- public api

## Полный аудит. `with_source` добавляет проверки по исходникам (ключи Loc,
## пути res://). Возвращает словарь из `Report.pack()`.
static func run(with_source: bool = true) -> Dictionary:
	var r := Report.new()
	_tables(r)
	_text(r)
	_waves(r)
	_project(r)
	_packs(r)
	if with_source:
		_source(r)
	else:
		r.skip("source", "исходники не читались: только данные в памяти")
	return r.pack()


## Текст отчёта. `verbose = false` — сводка для панели F9.
static func format_text(report: Dictionary, verbose: bool = true) -> String:
	var findings: Array = report.get("findings", [])
	var lines: Array = []
	var errors := int(report.get("errors", 0))
	var warnings := int(report.get("warnings", 0))
	if errors == 0:
		lines.append("АУДИТ КОНТЕНТА: чисто — %d проверок, 0 ошибок, %d замечаний" %
			[int(report.get("checks", 0)), warnings])
	else:
		lines.append("АУДИТ КОНТЕНТА: %d ошибок, %d замечаний (%d проверок)" %
			[errors, warnings, int(report.get("checks", 0))])
	var sections: Dictionary = report.get("sections", {})
	var names: Array = sections.keys()
	names.sort()
	for name_v in names:
		var name := str(name_v)
		var s: Dictionary = sections[name]
		var e := int(s["errors"])
		var w := int(s["warnings"])
		if e == 0 and w == 0:
			if verbose:
				lines.append("  ok   %-8s %d проверок, без замечаний" % [name, int(s["checks"])])
		else:
			lines.append("  ..   %-8s %d проверок, %d ошибок, %d замечаний" %
				[name, int(s["checks"]), e, w])
	var shown := 0
	for f_v in findings:
		var f: Dictionary = f_v
		var level := str(f["level"])
		if not verbose and level != "error":
			continue
		if not verbose and shown >= PANEL_LIMIT:
			lines.append("  … ещё %d находок: полный список в консоли" % (findings.size() - shown))
			break
		lines.append("  %s [%s] %s %s: %s" % [
			"FAIL" if level == "error" else "warn", str(f["code"]),
			str(f["section"]), str(f["where"]), str(f["text"])])
		shown += 1
	for sk_v in report.get("skipped", []):
		var sk: Dictionary = sk_v
		lines.append("  skip [%s] %s" % [str(sk["section"]), str(sk["text"])])
	return "\n".join(lines)


## Сводка одной строкой — для HUD-плашки и логов.
static func headline(report: Dictionary) -> String:
	var checks := int(report.get("checks", 0))
	var errors := int(report.get("errors", 0))
	var warnings := int(report.get("warnings", 0))
	if errors > 0:
		return "АУДИТ: %d ошибок, %d замечаний" % [errors, warnings]
	if warnings > 0:
		return "АУДИТ: чисто, %d проверок, %d замечаний" % [checks, warnings]
	return "АУДИТ: чисто, %d проверок" % checks


## ------------------------------------------------------------ примитивы

## Строка — цвет в hex (`8a6b4a`), как его понимает Color.html.
static func hex_ok(value: Variant) -> bool:
	if typeof(value) != TYPE_STRING:
		return false
	var s := str(value)
	if s.length() != 6 and s.length() != 8:
		return false
	return Color.html_is_valid(s)


static func _is_num(value: Variant) -> bool:
	var t := typeof(value)
	return t == TYPE_INT or t == TYPE_FLOAT


## Форматные спецификаторы строки: `%s`, `%d`, `%.1f`. `%%` не считается.
static func formats_in(text: String) -> Array:
	# пробел в спецификаторе не допускается: иначе «+28% скорости» читается как
	# подстановка «% с», и аудит ругается на обычный знак процента
	var out: Array = []
	var re := RegEx.new()
	re.compile("%[-+0-9.]*[a-zA-Z]")
	for m in re.search_all(text):
		var token := m.get_string()
		if token != "%%":
			out.append(token)
	return out


static func has_cyrillic(text: String) -> bool:
	var re := RegEx.new()
	re.compile("[А-Яа-яЁё]")
	return re.search(text) != null


## Пара переводов из таблицы Loc: [ru, en].
static func audit_pair(r: Report, section: String, where: String, row: Variant,
		key: String = "") -> void:
	if typeof(row) != TYPE_ARRAY:
		r.error(section, "loc.row", where, "перевод должен быть парой [ru, en]")
		return
	var arr: Array = row
	if arr.size() != 2:
		r.error(section, "loc.row", where, "в паре %d строк, а нужно ровно 2" % arr.size())
		return
	var ru := str(arr[0])
	var en := str(arr[1])
	if ru.strip_edges() == "":
		r.error(section, "loc.empty", where, "пустой русский текст")
	if en.strip_edges() == "":
		r.error(section, "loc.empty", where, "пустой английский текст")
	if has_cyrillic(en):
		r.error(section, "loc.cyrillic_en", where,
			"в английском переводе кириллица: «%s»" % en)
	if ru.strip_edges() == en.strip_edges() and ru.length() > 2 and not has_cyrillic(ru) \
			and not SAME_OK.has(key):
		r.warn(section, "loc.same", where, "русский и английский совпадают: «%s»" % ru)
	var fr := formats_in(ru)
	var fe := formats_in(en)
	if fr != fe:
		r.error(section, "loc.formats", where,
			"разные подстановки: ru %s / en %s" % [str(fr), str(fe)])
	if ru != ru.strip_edges() or en != en.strip_edges():
		r.warn(section, "loc.spaces", where, "пробел по краю перевода")
	r.check(section)


## Встроенный в данные перевод `{"ru": ..., "en": ...}`.
static func audit_inline(r: Report, section: String, where: String, value: Variant) -> void:
	if typeof(value) != TYPE_DICTIONARY:
		r.error(section, "loc.inline", where, "ожидался словарь {\"ru\": …, \"en\": …}")
		return
	var d: Dictionary = value
	for key in ["ru", "en"]:
		if not d.has(key):
			r.error(section, "loc.inline", where, "нет ключа «%s»" % key)
			return
		if str(d[key]).strip_edges() == "":
			r.error(section, "loc.inline", where, "пустой «%s»" % key)
			return
	for key in d.keys():
		if key != "ru" and key != "en":
			r.warn(section, "loc.inline_extra", where, "лишний язык «%s»" % str(key))
	var ru := str(d["ru"])
	var en := str(d["en"])
	if has_cyrillic(en):
		r.error(section, "loc.cyrillic_en", where, "в английском тексте кириллица: «%s»" % en)
	var fr := formats_in(ru)
	var fe := formats_in(en)
	if fr != fe:
		r.error(section, "loc.formats", where,
			"разные подстановки: ru %s / en %s" % [str(fr), str(fe)])
	r.check(section)


## ------------------------------------------------------------ таблицы

## Описание таблиц: что обязано быть в каждой строке и что из этого — числа.
static func _specs() -> Array:
	var DifficultyData = load("res://scripts/data/Difficulty.gd")
	return [
		{
			# Round 46 — четыре уровня сложности: множители и подписи проверяются
			# той же табличной машиной, что и враги с талантами
			"table": "Difficulty.LIST", "id": "id", "rows": DifficultyData.LIST,
			"required": ["id", "name", "blurb", "reward", "hp", "damage", "speed",
				"cooldown", "telegraph", "flank", "ability", "accent", "parry_hint"],
			"positive": ["reward", "hp", "damage", "speed", "cooldown", "telegraph",
				"flank", "ability"],
			"colors": ["accent"],
			"bools": ["step_back", "parry_hint"],
			"texts": ["name", "blurb"],
		},
		{
			"table": "Enemies.LIST", "id": "id", "rows": EnemiesData.LIST,
			"required": ["id", "name", "hp", "damage", "speed", "range", "arc",
				"windup", "recover", "cooldown", "radius", "xp", "denarii",
				"shield", "ranged", "color", "trim", "weapon", "weapon_len", "kit"],
			"positive": ["hp", "damage", "speed", "range", "arc", "windup",
				"recover", "cooldown", "radius", "weapon_len"],
			"non_negative": ["xp", "denarii"],
			"colors": ["color", "trim"],
			"bools": ["shield", "ranged"],
			"texts": ["name"],
		},
		{
			"table": "Enemies.TRAITS", "id": "id", "rows": EnemiesData.TRAITS,
			"required": ["id", "name", "desc", "color", "speed", "hp", "damage", "scale"],
			"positive": ["speed", "hp", "damage", "scale"],
			"colors": ["color"],
			"texts": ["name", "desc"],
		},
		{
			"table": "Boons.LIST", "id": "id", "rows": BoonsData.LIST,
			"required": ["id", "kind", "max", "accent", "title", "desc"],
			"positive": ["max"],
			"colors": ["accent"],
			"texts": ["title", "desc"],
			"enums": {"kind": BOON_KINDS},
		},
		{
			"table": "TalentsData.LIST", "id": "id", "rows": TalentsData.LIST,
			"required": ["id", "name", "category", "cost", "max_level", "accent", "effect"],
			"positive": ["cost", "max_level"],
			"colors": ["accent"],
			"texts": ["name", "effect"],
			"bools": ["is_keystone"],
		},
		{
			"table": "Upgrades.LIST", "id": "id", "rows": UpgradesData.LIST,
			"required": ["id", "name", "latin", "category", "max_level", "base_cost",
				"cost_growth", "effect", "accent"],
			"positive": ["max_level", "base_cost", "cost_growth"],
			"colors": ["accent"],
			"texts": ["name", "effect"],
		},
		{
			"table": "Locations.LIST", "id": "id", "rows": LocationsData.LIST,
			"required": ["id", "order", "name", "region", "description", "gimmick",
				"goal_wave", "difficulty", "laurel_mult", "denarii_mult", "accent", "env"],
			"positive": ["goal_wave", "difficulty", "laurel_mult", "denarii_mult"],
			"colors": ["accent"],
			"texts": ["name", "region", "description", "gimmick"],
		},
		{
			"table": "Arsenal.WEAPONS", "id": "id", "rows": ArsenalData.WEAPONS,
			"required": ["id", "name", "desc", "damage", "range", "arc", "cooldown",
				"crit", "shield", "two_hand", "blade", "color", "left", "special", "combo"],
			"positive": ["damage", "range", "arc", "cooldown", "blade"],
			"colors": ["color"],
			"texts": ["name", "desc"],
			"bools": ["shield", "two_hand"],
			"enums": {"left": ArsenalData.LEFT_MODES},
		},
		{
			"table": "Arsenal.ABILITIES", "id": "id", "rows": ArsenalData.ABILITIES,
			"required": ["id", "kind", "name", "desc", "cooldown"],
			"positive": ["cooldown"],
			"texts": ["name", "desc"],
		},
		{
			"table": "TutorialSteps.LIST", "id": "id", "rows": StepsData.LIST,
			"required": ["id", "keys", "need", "enemy"],
			"positive": ["need"],
			"bools": ["marker", "immortal", "green", "red", "guard", "weaken", "duel"],
		},
	]


## Проверка строк одной таблицы по её описанию. Вынесена отдельно, чтобы
## автотест мог подсунуть заведомо битую таблицу и убедиться, что аудит её ловит.
static func audit_rows(r: Report, section: String, table: String, rows: Array,
		spec: Dictionary) -> void:
	var required: Array = spec.get("required", [])
	var positive: Array = spec.get("positive", [])
	var non_negative: Array = spec.get("non_negative", [])
	var colors: Array = spec.get("colors", [])
	var bools: Array = spec.get("bools", [])
	var texts: Array = spec.get("texts", [])
	var enums: Dictionary = spec.get("enums", {})
	var id_key := str(spec.get("id", "id"))
	var seen: Dictionary = {}
	for i in rows.size():
		var row_v: Variant = rows[i]
		var where := "%s[%d]" % [table, i]
		if typeof(row_v) != TYPE_DICTIONARY:
			r.error(section, "row.type", where, "строка таблицы — не словарь")
			continue
		var row: Dictionary = row_v
		if not row.has(id_key):
			r.error(section, "row.no_id", where, "у строки нет id")
		else:
			var id := str(row[id_key])
			where = "%s «%s»" % [table, id]
			if id.strip_edges() == "":
				r.error(section, "row.id_empty", where, "пустой id")
			elif seen.has(id):
				r.error(section, "row.id_dup", where, "id повторяется")
			else:
				seen[id] = true
		for key in required:
			if not row.has(key):
				r.error(section, "row.missing", where, "нет поля «%s»" % key)
		for key in positive:
			if not row.has(key):
				continue
			if not _is_num(row[key]):
				r.error(section, "row.type", where, "«%s» — не число" % key)
			elif float(row[key]) <= 0.0:
				r.error(section, "row.not_positive", where,
					"«%s» = %s, а должно быть больше нуля" % [key, str(row[key])])
		for key in non_negative:
			if not row.has(key):
				continue
			if not _is_num(row[key]):
				r.error(section, "row.type", where, "«%s» — не число" % key)
			elif float(row[key]) < 0.0:
				r.error(section, "row.negative", where,
					"«%s» = %s, а не может быть отрицательным" % [key, str(row[key])])
		for key in colors:
			if row.has(key) and not hex_ok(row[key]):
				r.error(section, "row.color", where,
					"«%s» = «%s» — не цвет в hex" % [key, str(row[key])])
		for key in bools:
			if row.has(key) and typeof(row[key]) != TYPE_BOOL:
				r.error(section, "row.type", where, "«%s» — не true/false" % key)
		for key in texts:
			if row.has(key):
				audit_inline(r, section, where + " · " + key, row[key])
		for key in enums.keys():
			if not row.has(key):
				continue
			var allowed: Array = enums[key]
			if not allowed.has(str(row[key])):
				r.error(section, "row.enum", where,
					"«%s» = «%s» вне списка %s" % [key, str(row[key]), str(allowed)])
		if row.has("arc") and _is_num(row["arc"]) and float(row["arc"]) > 360.0:
			r.error(section, "row.arc", where,
				"arc = %.1f° — больше полного круга" % float(row["arc"]))
		if row.has("windup") and row.has("recover") and row.has("cooldown") \
				and _is_num(row["windup"]) and _is_num(row["recover"]) \
				and _is_num(row["cooldown"]):
			# замах и возврат обязаны укладываться в перезарядку, иначе враг
			# физически не успевает ударить второй раз
			var span := float(row["windup"]) + float(row["recover"])
			if span > float(row["cooldown"]) + 0.001:
				r.error(section, "row.timing", where,
					"windup + recover (%.2f) больше cooldown (%.2f)" % [span, float(row["cooldown"])])
		r.check(section)
	r.check(section)


static func _tables(r: Report) -> void:
	var section := "tables"
	var enemy_ids: Array = []
	var school_ids: Array = TalentsData.school_ids()
	for spec_v in _specs():
		var spec: Dictionary = spec_v
		var table := str(spec["table"])
		var rows: Array = spec["rows"]
		if rows.is_empty():
			r.error(section, "table.empty", table, "таблица пуста")
			continue
		if table == "Enemies.LIST":
			for e_v in rows:
				var e: Dictionary = e_v
				enemy_ids.append(str(e.get("id", "")))
		audit_rows(r, section, table, rows, spec)
	# --- сложность: ровно четыре уровня и обещанные множители наград
	var diff_rows = (load("res://scripts/data/Difficulty.gd")).LIST
	if diff_rows.size() != 4:
		r.error(section, "difficulty.count", "Difficulty.LIST",
			"уровней сложности %d, а меню обещает четыре" % diff_rows.size())
	r.check(section)
	var want_rewards: Array = [0.75, 1.0, 1.35, 1.75]
	var got_rewards: Array = []
	for dv in diff_rows:
		got_rewards.append(float((dv as Dictionary).get("reward", 0.0)))
	if got_rewards != want_rewards:
		r.error(section, "difficulty.reward", "Difficulty.LIST",
			"множители наград %s вместо %s" % [str(got_rewards), str(want_rewards)])
	r.check(section)
	# Round 47: подсказка окна парирования — только на двух нижних уровнях
	var want_hints: Array = [true, true, false, false]
	var got_hints: Array = []
	for dv2 in diff_rows:
		got_hints.append(bool((dv2 as Dictionary).get("parry_hint", false)))
	if got_hints != want_hints:
		r.error(section, "difficulty.parry_hint", "Difficulty.LIST",
			"подсказка парирования %s вместо %s" % [str(got_hints), str(want_hints)])
	r.check(section)

	# --- межтабличные ссылки
	for row_v in EnemiesData.LIST:
		var e: Dictionary = row_v
		var kit := str(e.get("kit", ""))
		if kit != "" and not RigData.KITS.has(kit):
			r.error(section, "kit.unknown", "Enemies «%s»" % str(e.get("id", "?")),
				"kit «%s» без профиля в CharacterRigBuilder: враг молча станет легионером" % kit)
		r.check(section)
	for row_v in TalentsData.LIST:
		var t: Dictionary = row_v
		var cat := str(t.get("category", ""))
		var tid := str(t.get("id", "?"))
		if not school_ids.has(cat):
			r.error(section, "talent.school", "Talents «%s»" % tid,
				"школа «%s» не объявлена в SCHOOLS" % cat)
		# `requires` — сколько талантов ШКОЛЫ надо уже иметь (см. TalentsData.gate_ok),
		# а не уровень: гейт выше числа талантов в школе недостижим
		var in_school := 0
		for other_v in TalentsData.LIST:
			var other: Dictionary = other_v
			if str(other.get("category", "")) == cat:
				in_school += 1
		var requires := int(t.get("requires", 0))
		if requires < 0 or requires > in_school:
			r.error(section, "talent.requires", "Talents «%s»" % tid,
				"requires = %d, а в школе «%s» всего %d талантов" % [requires, cat, in_school])
		r.check(section)
	for row_v in UpgradesData.LIST:
		var u: Dictionary = row_v
		if not UpgradesData.CATEGORIES.has(str(u.get("category", ""))):
			r.error(section, "upgrade.category", "Upgrades «%s»" % str(u.get("id", "?")),
				"категория «%s» вне CATEGORIES" % str(u.get("category", "")))
		var growth := float(u.get("cost_growth", 1.0))
		if growth < 1.0:
			r.error(section, "upgrade.growth", "Upgrades «%s»" % str(u.get("id", "?")),
				"cost_growth = %.2f: цена падает с уровнем" % growth)
		r.check(section)
	for school_v in TalentsData.SCHOOLS:
		var sch: Dictionary = school_v
		var sid := str(sch.get("id", ""))
		var used := false
		for t_v in TalentsData.LIST:
			var t2: Dictionary = t_v
			if str(t2.get("category", "")) == sid:
				used = true
				break
		if not used:
			r.warn(section, "school.empty", "Talents «%s»" % sid, "в школе нет ни одного таланта")
		if not sch.has("name"):
			r.error(section, "row.missing", "Talents.SCHOOLS «%s»" % sid, "нет поля «name»")
		else:
			audit_inline(r, section, "Talents.SCHOOLS «%s» name" % sid, sch["name"])
		r.check(section)
	# --- особые удары, способности, оружие
	var special_ids: Array = ArsenalData.SPECIALS.keys()
	for row_v in ArsenalData.WEAPONS:
		var w: Dictionary = row_v
		var special := str(w.get("special", ""))
		if special != "" and not special_ids.has(special):
			r.error(section, "weapon.special", "Arsenal «%s»" % str(w.get("id", "?")),
				"особый удар «%s» не описан в SPECIALS" % special)
		if typeof(w.get("combo", null)) != TYPE_DICTIONARY:
			r.error(section, "weapon.combo", "Arsenal «%s»" % str(w.get("id", "?")),
				"нет словаря combo")
		r.check(section)
	for key_v in special_ids:
		var key := str(key_v)
		var sp: Dictionary = ArsenalData.SPECIALS[key_v]
		for field in ["kind", "name", "desc", "cooldown", "damage", "range"]:
			if not sp.has(field):
				r.error(section, "special.missing", "Specials «%s»" % key,
					"нет поля «%s»" % field)
		if sp.has("name"):
			audit_inline(r, section, "Specials «%s» name" % key, sp["name"])
		if sp.has("desc"):
			audit_inline(r, section, "Specials «%s» desc" % key, sp["desc"])
		if sp.has("cooldown") and float(sp["cooldown"]) <= 0.0:
			r.error(section, "special.cooldown", "Specials «%s»" % key,
				"cooldown должен быть больше нуля")
		r.check(section)
	# --- титулы волн
	if WavesData.TITLES.is_empty():
		r.error(section, "waves.titles", "Waves.TITLES", "список титулов волн пуст")
	for t in WavesData.TITLES:
		if str(t).strip_edges() == "":
			r.error(section, "waves.title_empty", "Waves.TITLES", "пустой титул волны")
		r.check(section)
	if WavesData.ROMAN.size() < 20:
		r.warn(section, "waves.roman", "Waves.ROMAN",
			"римских чисел всего %d — имена волн кончатся" % WavesData.ROMAN.size())
	r.check(section)
	# --- шаги обучения
	if StepsData.count() != 7:
		r.error(section, "tutorial.count", "TutorialSteps.LIST",
			"шагов %d, а полигон рассчитан на 7" % StepsData.count())
	for i in StepsData.count():
		var step: Dictionary = StepsData.get_step(i)
		var sid := str(step.get("id", ""))
		var enemy := str(step.get("enemy", ""))
		if enemy != "" and not enemy_ids.has(enemy):
			r.error(section, "tutorial.enemy", "TutorialSteps «%s»" % sid,
				"противник «%s» не описан в Enemies" % enemy)
		if enemy == "" and bool(step.get("duel", false)):
			r.error(section, "tutorial.duel", "TutorialSteps «%s»" % sid, "дуэль без противника")
		var keys: Array = step.get("keys", [])
		if keys.is_empty():
			r.error(section, "tutorial.keys", "TutorialSteps «%s»" % sid,
				"в подсказке нечего подсветить")
		if int(step.get("need", 0)) <= 0:
			r.error(section, "tutorial.need", "TutorialSteps «%s»" % sid,
				"need = 0: шаг нельзя закрыть")
		r.check(section)
	# --- авторы сторонних ассетов (окно «АВТОРЫ» и CREDITS.md живут по этой таблице)
	if CreditsData.count() == 0:
		r.error(section, "credits.empty", "Credits.LIST", "таблица авторов пуста")
	for row_v in CreditsData.LIST:
		var cr: Dictionary = row_v
		var cid := str(cr.get("id", "?"))
		var where := "Credits «%s»" % cid
		for field in ["id", "title", "author", "url", "source", "note"]:
			if not cr.has(field) or str(cr.get(field, "")).strip_edges() == "":
				r.error(section, "credits.field", where, "нет поля «%s»" % field)
		var url := str(cr.get("url", ""))
		if url != "" and not url.begins_with("https://"):
			r.error(section, "credits.url", where, "ссылка должна быть https://, а не «%s»" % url)
		if cr.has("note"):
			audit_inline(r, section, where + " note", cr["note"])
		r.check(section)


## ============================================================== тексты ====

static func _text(r: Report) -> void:
	var section := "text"
	var table: Dictionary = LocData.STR
	if table.is_empty():
		r.error(section, "loc.empty_table", "Loc.STR", "таблица переводов пуста")
		return
	var keys: Array = table.keys()
	keys.sort()
	var dynamic: Array = []
	var re := RegEx.new()
	re.compile("%[-+0-9.]*[a-zA-Z]")
	for key_v in keys:
		var key := str(key_v)
		audit_pair(r, section, "Loc «%s»" % key, table[key_v], key)
		if re.search(key) != null:
			dynamic.append(key)
	if not dynamic.is_empty():
		r.warn(section, "loc.dynamic_keys", "Loc.STR",
			"в имени ключа подстановка: %s" % str(dynamic))
	# у каждого шага обучения обязана быть пара строк
	for i in StepsData.count():
		for kind in ["title", "hint"]:
			var key := "tutorial.step.%d.%s" % [i + 1, kind]
			if not table.has(key):
				r.error(section, "loc.missing_key", "Loc «%s»" % key,
					"у шага %d нет перевода (%s)" % [i + 1, kind])
			r.check(section)
	if not table.has("tutorial.kicker"):
		r.error(section, "loc.missing_key", "Loc «tutorial.kicker»",
			"нет подписи карточки обучения")
	r.check(section)


## ============================================================== волны =====

static func _waves(r: Report) -> void:
	var section := "waves"
	if LocationsData.LIST.is_empty():
		r.error(section, "waves.no_locations", "Locations.LIST", "нет ни одной арены")
		return
	var enemy_ids: Array = []
	for e in EnemiesData.LIST:
		var d: Dictionary = e
		enemy_ids.append(str(d.get("id", "")))
	for row_v in LocationsData.LIST:
		var loc: Dictionary = row_v
		var lid := str(loc.get("id", "?"))
		var where := "Locations «%s»" % lid
		var env: Dictionary = loc.get("env", {})
		for key in ["sky", "fog", "ground", "ground_dark", "wall", "tier"]:
			if not env.has(key):
				r.error(section, "loc.env", where, "в env нет цвета «%s»" % key)
			elif not hex_ok(env[key]):
				r.error(section, "loc.env", where,
					"env.%s = «%s» — не hex" % [key, str(env[key])])
			r.check(section)
		for key in ["fog_density", "sun_energy", "crowd"]:
			if not env.has(key):
				r.error(section, "loc.env", where, "в env нет числа «%s»" % key)
			r.check(section)
		var hazards: Array = loc.get("hazards", [])
		if hazards.is_empty():
			r.warn(section, "loc.no_hazard", where, "на арене нет ни одной опасности")
		for hz_v in hazards:
			if typeof(hz_v) != TYPE_DICTIONARY:
				r.error(section, "loc.hazard", where, "опасность — не словарь")
				continue
			var hz: Dictionary = hz_v
			var kind := str(hz.get("kind", ""))
			if not HAZARD_KINDS.has(kind):
				r.error(section, "loc.hazard_kind", where,
					"опасность «%s» вне списка %s" % [kind, str(HAZARD_KINDS)])
			if kind == "fire" and not hz.has("dps"):
				r.error(section, "loc.hazard", where, "у огня нет dps")
			if kind == "slow" and not hz.has("slow"):
				r.error(section, "loc.hazard", where, "у замедления нет slow")
			if int(hz.get("count", 0)) <= 0:
				r.error(section, "loc.hazard", where, "count опасности = 0")
			r.check(section)
		var bias: Array = loc.get("bias", [])
		for b in bias:
			if not enemy_ids.has(str(b)):
				r.error(section, "loc.bias", where, "в bias враг «%s», которого нет" % str(b))
			r.check(section)
		r.check(section)
		# волны 1..40 — полный круг цикла, боссы каждые пять
		for wave in range(1, 41):
			var comp: Array = WavesData.composition(wave, loc)
			var label := "%s, волна %d" % [where, wave]
			if comp.is_empty():
				r.error(section, "wave.empty", label, "пустой состав волны")
			var has_boss := false
			for entry_v in comp:
				var entry: Dictionary = entry_v
				var type_id := str(entry.get("type", ""))
				if not enemy_ids.has(type_id):
					r.error(section, "wave.type", label, "враг «%s» не описан в Enemies" % type_id)
				if int(entry.get("count", 0)) <= 0:
					r.error(section, "wave.count", label,
						"у «%s» count = %d" % [type_id, int(entry.get("count", 0))])
				if type_id == "champion":
					has_boss = true
				r.check(section)
			if WavesData.is_boss(wave) and not has_boss:
				r.error(section, "wave.boss", label, "босс-волна без чемпиона")
			if WavesData.hp_scale(wave) <= 0.0:
				r.error(section, "wave.scale", label,
					"hp_scale = %.2f" % WavesData.hp_scale(wave))
			r.check(section)


## ============================================================== проект ====

static func _project(r: Report) -> void:
	var section := "project"
	var autoloads := ["res://scripts/core/SaveManager.gd", "res://scripts/core/Loc.gd",
		"res://scripts/core/SFXManager.gd", "res://scripts/core/MusicManager.gd",
		"res://scripts/combat/AttackTokenManager.gd", "res://scripts/core/App.gd",
		"res://scripts/autoload/NetworkManager.gd"]
	for path in autoloads:
		if not ResourceLoader.exists(path):
			r.error(section, "project.autoload", path, "автозагрузка не найдена")
		r.check(section)
	if not ResourceLoader.exists("res://scenes/Boot.tscn"):
		r.error(section, "project.main_scene", "res://scenes/Boot.tscn", "главной сцены нет")
	r.check(section)
	for path in ["res://ArenaTheme.tres", "res://assets/audio/sfx_mapping.json"]:
		if not FileAccess.file_exists(path):
			r.error(section, "project.file", path, "файла нет")
		r.check(section)


## ------------------------------------------------------------ сторонние паки
## Каждый файл манифеста `PackAssets` обязан существовать, а любая иконка,
## которую просит интерфейс, — быть в манифесте и на диске. Так «пропавший
## пак» виден в аудите и в CI, а не в консоли Godot как pink-материал.
static func _packs(r: Report) -> void:
	var section := "packs"
	var PackAssetsData = load("res://scripts/game/PackAssets.gd")
	var PackIconsData = load("res://scripts/ui/PackIcons.gd")
	if PackAssetsData == null or PackIconsData == null:
		r.error(section, "packs.script", "res://scripts/game/PackAssets.gd", "манифеста паков нет")
		r.check(section)
		return
	for path in PackAssetsData.model_paths():
		if not ResourceLoader.exists(str(path)):
			r.error(section, "packs.model", str(path), "модели пака нет по манифесту")
		r.check(section)
	for path in PackAssetsData.icon_paths():
		if not ResourceLoader.exists(str(path)):
			r.error(section, "packs.icon", str(path), "иконки пака нет по манифесту")
		r.check(section)
	var listed: Array = PackAssetsData.ICON_FILES
	for id in PackIconsData.used_ids():
		if PackAssetsData.icon_texture(str(id)) == null:
			r.error(section, "packs.icon_role", str(id), "роль UI просит отсутствующую иконку")
		r.check(section)
		if not listed.has(str(id)):
			r.error(section, "packs.icon_unlisted", str(id), "иконка не объявлена в манифесте")
		r.check(section)
	var counts: Dictionary = PackAssetsData.counts()
	if int(counts["icons"]) != 46:
		r.error(section, "packs.icon_count", "PackAssets.ICON_FILES",
			"в паке 46 иконок, в манифесте %d" % int(counts["icons"]))
	r.check(section)
	if int(counts["armour"]) < 14:
		r.error(section, "packs.armour", "PackAssets.ARMOUR", "не все доспехи пака в манифесте")
	r.check(section)


## ============================================================ исходники ====

static func _source(r: Report) -> void:
	var section := "source"
	var files: Array = []
	for dir in SCAN_DIRS:
		_collect(dir, files)
	if files.is_empty():
		r.skip(section, "исходники не читаются — похоже на экспортированную сборку")
		return
	var table: Dictionary = LocData.STR
	var used: Dictionary = {}
	var dynamic: Array = []
	var file_re := RegEx.new()
	file_re.compile("\"(res://[^\"\\n]*?\\.(?:%s))\"" % FILE_EXT)
	var fmt_re := RegEx.new()
	fmt_re.compile("%[-+0-9.]*[a-zA-Z]")
	var scanned := 0
	for path_v in files:
		var path := str(path_v)
		var text := _read(path)
		if text == "":
			continue
		scanned += 1
		# --- ключи Loc.* в коде
		# ключ берётся только целиком: `Loc.t("mode." + key)` — собранный кодом,
		# его проверяет ветка ниже, а не эта
		for key in _search_all(text, "Loc\\.t\\(\\s*\"([^\"]+)\"\\s*\\)"):
			used[key] = true
			if not table.has(key):
				r.error(section, "loc.unknown_key", path, "нет перевода для «%s»" % key)
			r.check(section)
		for key2 in _search_all(text, "Loc\\.tf\\(\\s*\"([^\"]+)\"\\s*,"):
			used[key2] = true
			if not table.has(key2):
				r.error(section, "loc.unknown_key", path, "нет перевода для «%s»" % key2)
			r.check(section)
		# --- пути res:// (только то, что похоже на файл с расширением)
		for m in file_re.search_all(text):
			var res_path := m.get_string(1)
			if not FileAccess.file_exists(res_path) and not DirAccess.dir_exists_absolute(res_path):
				r.error(section, "asset.missing", path, "путь «%s» никуда не ведёт" % res_path)
			r.check(section)
		# --- строки с подстановкой: по ним ищутся ключи, собранные кодом
		for lit_v in _search_all(text, "\"([^\"\\n]*%[-+0-9.]*[a-zA-Z][^\"\\n]*)\""):
			var lit := str(lit_v)
			if lit.contains("res://"):
				continue
			var rx := RegEx.new()
			var escaped := lit.replace(".", "\\.").replace("/", "\\/").replace("+", "\\+")
			escaped = escaped.replace("(", "\\(").replace(")", "\\)").replace("[", "\\[")
			escaped = escaped.replace("]", "\\]").replace("?", "\\?").replace("*", "\\*")
			escaped = escaped.replace("^", "\\^").replace("$", "\\$").replace("|", "\\|")
			if rx.compile("^" + fmt_re.sub(escaped, ".+", true) + "$") == OK:
				dynamic.append(rx)
	# --- неиспользуемые ключи (только замечание: ключ может собираться кодом)
	var keys: Array = table.keys()
	keys.sort()
	for key_v in keys:
		var key := str(key_v)
		if used.has(key):
			continue
		var matched := false
		for rx_v in dynamic:
			var rx: RegEx = rx_v
			if rx.search(key) != null:
				matched = true
				break
		if matched:
			continue
		r.warn(section, "loc.unused", "Loc «%s»" % key, "ключ нигде не используется в коде")
		r.check(section)
	# --- дубликаты ключей в самом Loc.STR (в словаре побеждает последний)
	var loc_text := _read("res://scripts/core/Loc.gd")
	if loc_text != "":
		var seen: Dictionary = {}
		for key3 in _search_all(loc_text, "(?m)^\\t\"([^\"]+)\":\\s*\\["):
			if seen.has(key3):
				r.error(section, "loc.dup_key", "Loc.STR", "ключ «%s» объявлен дважды" % key3)
			else:
				seen[key3] = true
			r.check(section)
	if scanned == 0:
		r.skip(section, "ни один исходник не прочитался")


static func _collect(dir: String, out: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	d.list_dir_begin()
	var name := d.get_next()
	while name != "":
		if name.begins_with("."):
			name = d.get_next()
			continue
		var path := dir + "/" + name
		if d.current_is_dir():
			_collect(path, out)
		elif name.ends_with(".gd") or name.ends_with(".tscn"):
			out.append(path)
		name = d.get_next()
	d.list_dir_end()


static func _read(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var text := f.get_as_text()
	f.close()
	return text


static func _search_all(text: String, pattern: String) -> Array:
	var re := RegEx.new()
	if re.compile(pattern) != OK:
		return []
	var out: Array = []
	for m in re.search_all(text):
		out.append(m.get_string(1))
	return out
