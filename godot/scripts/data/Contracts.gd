extends RefCounted
## Crowd contracts: a bonus objective for the current run.

const LIST := [
	{
		"id": "backstab", "kind": "backstab", "goal": 2, "denarii": 60, "laurels": 12,
		"name": {"ru": "Кинжал в темноте", "en": "Dagger in the Dark"},
		"desc": {
			"ru": "Бейте гладиаторов в спину. Каждый удар в спину — шаг к награде.",
			"en": "Strike gladiators from behind. Every backstab is a step to the reward.",
		},
	},
	{
		"id": "parry", "kind": "parry", "goal": 3, "denarii": 70, "laurels": 14,
		"name": {"ru": "Стальной вал", "en": "Iron Wall"},
		"desc": {
			"ru": "Парируйте зелёные атаки: поднимайте щит ровно в момент удара.",
			"en": "Parry green strikes: raise the shield right at the moment of impact.",
		},
	},
	{
		"id": "series", "kind": "series", "goal": 10, "denarii": 80, "laurels": 16,
		"name": {"ru": "Хлеба и зрелищ", "en": "Bread and Circuses"},
		"desc": {
			"ru": "Доведите серию убийств до 10, не получив урона.",
			"en": "Reach a 10-kill series without taking damage.",
		},
	},
	{
		"id": "kills", "kind": "kills", "goal": 14, "denarii": 75, "laurels": 12,
		"name": {"ru": "Кровь для толпы", "en": "Blood for the Crowd"},
		"desc": {
			"ru": "Убейте 14 гладиаторов за один забег.",
			"en": "Kill 14 gladiators in a single run.",
		},
	},
]


static func roll() -> Dictionary:
	var pick := LIST[randi() % LIST.size()]
	return (pick as Dictionary).duplicate(true)


static func by_id(id: String) -> Dictionary:
	for c in LIST:
		if str(c["id"]) == id:
			return c
	return LIST[0]


static func progress(contract: Dictionary, stats: Dictionary) -> int:
	if contract.is_empty():
		return 0
	var kind := str(contract.get("kind", ""))
	if kind == "backstab":
		return int(stats.get("backstabs", 0))
	if kind == "parry":
		return int(stats.get("parries", 0))
	if kind == "series":
		return int(stats.get("best_series", 0))
	if kind == "kills":
		return int(stats.get("kills", 0))
	return 0


static func is_done(contract: Dictionary, stats: Dictionary) -> bool:
	if contract.is_empty():
		return false
	return progress(contract, stats) >= int(contract.get("goal", 1))
