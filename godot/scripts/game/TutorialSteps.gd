extends RefCounted
## Round 42 — учебный полигон: семь коротких шагов вместо счётчика «убей 12».
##
## Каждый шаг — это одна механика и один (или три) подобранных противника.
## Шаг засчитывается только после РЕАЛЬНОГО выполнения: событие приходит из
## боевого кода игрока (рывок, попадание, парирование, таран, Q), а не из
## таймера и не из числа убийств.
##
## Поля шага:
##   id       — ключ механики, по нему режиссёр проверяет событие;
##   keys     — клавиши, которые подсвечиваются в подсказке;
##   need     — сколько раз выполнить механику (2 парирования, 3 удара…);
##   marker   — поставить золотое кольцо на песке (шаг движения);
##   enemy    — архетип противника шага ("" — шаг без противника);
##   group    — сколько противников сразу (0/1 — один);
##   immortal — манекен не умирает: hp подкачивается, пока шаг не закрыт;
##   green    — враг обязан бить ЗЕЛЁНЫМ (парируемым) ударом;
##   red      — враг обязан бить КРАСНЫМ (непарируемым) ударом;
##   guard    — враг держит глухой блок, пока его не сломают тараном
##              (сейчас ни один шаг его не просит: шаг тарана заменён связкой
##              «парирование → удар в спину», но флаг оставлен для сценариев);
##   weaken   — слабые противники (для шага Q);
##   duel     — финальный бой: шаг закрывается смертью противника.

const LIST := [
	{
		"id": "move",
		"keys": ["W", "A", "S", "D", "SHIFT"],
		"need": 1,
		"marker": true,
		"enemy": "",
		"group": 0,
		"immortal": false,
		"green": false,
		"red": false,
		"guard": false,
		"weaken": false,
		"duel": false,
	},
	{
		"id": "combo",
		"keys": ["LMB"],
		"need": 3,
		"marker": false,
		"enemy": "pit_fighter",
		"group": 0,
		"immortal": true,
		"green": false,
		"red": false,
		"guard": false,
		"weaken": false,
		"duel": false,
	},
	{
		"id": "parry",
		"keys": ["RMB"],
		"need": 2,
		"marker": false,
		"enemy": "pit_fighter",
		"group": 0,
		"immortal": true,
		"green": true,
		"red": false,
		"guard": false,
		"weaken": false,
		"duel": false,
	},
	# Round 47 — вместо «толкни и зайди за спину» (это требование не читалось
	# игроком и не проверялось кодом) шаг стал боевой связкой:
	# ПКМ парирует ЗЕЛЁНЫЙ удар → враг оглушён на 2.2 с → удар в спину.
	{
		"id": "parry_backstab",
		"keys": ["RMB", "LMB"],
		"need": 1,
		"marker": false,
		"enemy": "pit_fighter",
		"group": 0,
		"immortal": true,
		"green": true,
		"red": false,
		"guard": false,
		"weaken": false,
		"duel": false,
	},
	{
		"id": "dodge",
		"keys": ["SHIFT"],
		"need": 1,
		"marker": false,
		"enemy": "retiarius",
		"group": 0,
		"immortal": true,
		"green": false,
		"red": true,
		"guard": false,
		"weaken": false,
		"duel": false,
	},
	{
		"id": "ability",
		"keys": ["Q"],
		"need": 2,
		"marker": false,
		"enemy": "pit_fighter",
		"group": 3,
		"immortal": false,
		"green": false,
		"red": false,
		"guard": false,
		"weaken": true,
		"duel": false,
	},
	{
		"id": "duel",
		"keys": ["LMB", "RMB", "G", "SHIFT", "Q"],
		"need": 1,
		"marker": false,
		"enemy": "murmillo",
		"group": 0,
		"immortal": false,
		"green": false,
		"red": false,
		"guard": false,
		"weaken": false,
		"duel": true,
	},
]


static func count() -> int:
	return LIST.size()


static func get_step(index: int) -> Dictionary:
	if index < 0 or index >= LIST.size():
		return {}
	return LIST[index]


## Ключ подписи шага: `tutorial.step.3.title` / `tutorial.step.3.hint`.
static func title_key(index: int) -> String:
	return "tutorial.step.%d.title" % (index + 1)


static func hint_key(index: int) -> String:
	return "tutorial.step.%d.hint" % (index + 1)


static func id_of(index: int) -> String:
	var st: Dictionary = get_step(index)
	return str(st.get("id", ""))
