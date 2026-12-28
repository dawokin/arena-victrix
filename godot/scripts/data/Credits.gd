extends RefCounted
## Round 44 — авторы сторонних ассетов. Одна таблица на всё: окно «АВТОРЫ» в
## лобби, `CREDITS.md` и контент-аудит читают её же, чтобы имя автора и ссылка
## не разъехались между документацией и игрой.
##
## Поля строки:
##   id      — короткий ключ (совпадает с папкой пака в `res://assets/…`);
##   title   — как пак называется у автора;
##   author  — кто сделал;
##   url     — страница пака;
##   source  — где он лежит (itch.io и т.п.);
##   note    — что именно взято из пака, {"ru": …, "en": …}.
##
## Лицензию пака игра не выдумывает: она лежит на странице автора, и в окне об
## этом сказано одной строкой. Перед публикацией сборки её надо прочитать.

const LIST := [
	{
		"id": "obilis",
		"title": "Roman Gladiator 3D Asset Pack",
		"author": "Obilis",
		"url": "https://obilis.itch.io/roman-gladiator-3d-asset-pack",
		"source": "itch.io",
		"note": {
			"ru": "Римские гладиаторы, броня, шлемы и оружие: трёхмерные модели бойцов.",
			"en": "Roman gladiators, armour, helmets and weapons: the 3D fighter models.",
		},
	},
	{
		"id": "shortsolutions",
		"title": "Roman Gladiator 3D Sample Pack",
		"author": "ShortSolutions",
		"url": "https://shortsolutions.itch.io/roman-gladiator-3d-sample-pack",
		"source": "itch.io",
		"note": {
			"ru": "Образцы моделей для сверки масштаба и посадки оружия в кисти.",
			"en": "Sample models used to check scale and how a weapon sits in the hand.",
		},
	},
	{
		"id": "ancient_rome",
		"title": "Free Ancient Rome / Roman Empire Game Icon Pack (46 Icons, Grayscale)",
		"author": "sownddddd",
		"url": "https://sownddddd.itch.io/free-ancient-rome-roman-empire-game-icon-pack-46-icons-grayscale",
		"source": "itch.io",
		"note": {
			"ru": "46 серых иконок: оружие, щиты, шлемы, удары, защита, монеты, лавры и символы интерфейса.",
			"en": "46 grayscale icons: weapons, shields, helmets, attacks, defence, coins, laurels and UI symbols.",
		},
	},
]


static func count() -> int:
	return LIST.size()


static func get_entry(id: String) -> Dictionary:
	for row in LIST:
		var d: Dictionary = row
		if str(d.get("id", "")) == id:
			return d
	return {}
