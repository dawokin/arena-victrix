extends RefCounted
## Weapons, their Q specials, and the abilities drafted during a run.

## Round 35 — АРСЕНАЛ.
##
## Каждое оружие — это не только цифры урона, но и характер: профиль несёт
## темп серии (`combo`), тип замаха (`pattern`), хват в сокете (`grip`),
## роль левой руки (`left`: shield / grip / fist), шлейф (`trail`), свой
## спецудар `Q` и звуки. Аниматор, контроллер и HUD читают один и тот же
## словарь, поэтому картинка, числа и панель способностей не расходятся.
##
## `pattern` — какой класс движения берёт оружие, если у него нет своей позы:
##   slash — диагональный рубящий, chop — тяжёлый размах сверху,
##   thrust — колющий выпад, fist — кулачная серия.
## `left`:
##   shield — левая рука держит скутум/парму и работает противовесом;
##   grip   — двуручный хват: обе руки на древке, щита нет;
##   fist   — вторая рука — второй кулак (цестус).
## `combo` — пять тактов стейт-машины
##   IDLE → WINDUP → STRIKE → RECOVERY_HOLD → COMBO_WINDOW → RETURN_TO_IDLE.
const WEAPONS := [
	{
		"id": "falcata",
		"name": {"ru": "Дакийская фальката", "en": "Dacian Falcata"},
		"latin": "Falcata Dacica",
		"desc": {
			"ru": "Изогнутый рубяще-крюковой клинок: секущая дуга сверху и обратный подхват снизу.",
			"en": "A hooked cutting blade: a shearing arc from above, an upward snatch on the return.",
		},
		"damage": 19.0, "range": 2.6, "arc": 120.0, "cooldown": 0.42,
		"crit": 0.10, "bleed": 0.0, "shield": true, "two_hand": false,
		"shove": 4.5,
		"blade": 0.95, "blade_w": 0.09, "color": "d9c27a",
		"pattern": "slash", "left": "shield",
		"grip": {"pitch": -12.0, "yaw": 4.0, "roll": -14.0},
		"combo": {"windup": 0.10, "strike": 0.06, "hold": 0.18, "window": 0.32, "return": 0.20},
		"trail": {"color": "ffd08a", "length": 0.95, "life": 0.15},
		"special": "hook_rend",
		"sfx": {"swing": "swing_light", "hit": "hit_slash"},
	},
	{
		"id": "hasta",
		"name": {"ru": "Копьё-хаста", "en": "Hasta Spear"},
		"latin": "Hasta Longa",
		"desc": {
			"ru": "Длинное копьё фаланги: щит выдвинут вперёд, выпад бьёт узко и далеко.",
			"en": "A phalanx spear: the board leads, the thrust hits narrow and long.",
		},
		"damage": 20.0, "range": 4.1, "arc": 45.0, "cooldown": 0.62,
		"crit": 0.10, "bleed": 0.0, "shield": true, "two_hand": false,
		"shove": 5.0,
		"blade": 2.3, "blade_w": 0.06, "color": "c9b28c",
		"pattern": "thrust", "left": "shield",
		"grip": {"pitch": 2.0, "yaw": 0.0, "roll": 0.0},
		"combo": {"windup": 0.09, "strike": 0.06, "hold": 0.16, "window": 0.30, "return": 0.18},
		"trail": {"color": "e8f0ff", "length": 2.15, "life": 0.12},
		"special": "spear_wall",
		"sfx": {"swing": "swing_light", "hit": "hit_pierce"},
	},
	{
		"id": "trident",
		"name": {"ru": "Трезубец ретиария", "en": "Retiarius Trident"},
		"latin": "Fuscina Retiarii",
		"desc": {
			"ru": "Двуручное древко с тремя зубцами: колющий выпад и отталкивающий подхват сетью.",
			"en": "A two-handed shaft with three prongs: a piercing lunge and a net that shoves.",
		},
		"damage": 22.0, "range": 3.6, "arc": 70.0, "cooldown": 0.58,
		"crit": 0.09, "bleed": 0.0, "shield": false, "two_hand": true,
		"shove": 6.0,
		"blade": 2.2, "blade_w": 0.08, "color": "b8c6d6",
		"pattern": "thrust", "left": "grip",
		"grip": {"pitch": 0.0, "yaw": 0.0, "roll": 0.0},
		"combo": {"windup": 0.11, "strike": 0.07, "hold": 0.20, "window": 0.34, "return": 0.22},
		"trail": {"color": "cfe4ff", "length": 2.05, "life": 0.13},
		"special": "net_catch",
		"sfx": {"swing": "swing_light", "hit": "hit_pierce"},
	},
	{
		"id": "labrys",
		"name": {"ru": "Двуручный лабрис", "en": "Two-Handed Labrys"},
		"latin": "Labrys Bipennis",
		"desc": {
			"ru": "Тяжёлая секира прорыва: полное скручивание торса и сметающий обратный удар.",
			"en": "A breakthrough axe: a full torso coil and a sweeping reverse blow.",
		},
		"damage": 32.0, "range": 2.9, "arc": 210.0, "cooldown": 0.92,
		"crit": 0.06, "bleed": 0.0, "shield": false, "two_hand": true,
		"shove": 7.5,
		"blade": 1.6, "blade_w": 0.16, "color": "9fb0c0",
		"pattern": "chop", "left": "grip",
		"grip": {"pitch": -4.0, "yaw": 0.0, "roll": 0.0},
		"combo": {"windup": 0.20, "strike": 0.09, "hold": 0.30, "window": 0.44, "return": 0.30},
		"trail": {"color": "ffcf8a", "length": 1.5, "life": 0.20},
		"special": "hangman_whirl",
		"sfx": {"swing": "swing_heavy", "hit": "hit_slash"},
	},
	{
		"id": "mace",
		"name": {"ru": "Боевая булава", "en": "War Mace"},
		"latin": "Clava Ferrea",
		"desc": {
			"ru": "Дробитель брони: тяжёлый хват у конца рукояти, навершие тянет плечо вниз.",
			"en": "An armour breaker: a long grip, the head dragging the shoulder down.",
		},
		"damage": 30.0, "range": 2.7, "arc": 130.0, "cooldown": 0.84,
		"crit": 0.05, "bleed": 0.0, "shield": true, "two_hand": false,
		"shove": 6.5,
		"blade": 1.0, "blade_w": 0.14, "color": "9aa3ad",
		"pattern": "chop", "left": "shield",
		"grip": {"pitch": -6.0, "yaw": 0.0, "roll": 0.0},
		"combo": {"windup": 0.17, "strike": 0.08, "hold": 0.26, "window": 0.40, "return": 0.28},
		"trail": {"color": "ffdf9a", "length": 1.0, "life": 0.18},
		"special": "seismic_slam",
		"sfx": {"swing": "swing_heavy", "hit": "hit_blunt"},
	},
	{
		"id": "cestus",
		"name": {"ru": "Кулаки и цестус", "en": "Fists and Cestus"},
		"latin": "Cestus Pugnatoris",
		"desc": {
			"ru": "Боксёрская стойка и свинцовые накладки: джеб, кросс и апперкот без стали.",
			"en": "A boxer's stance with leaded knuckles: jab, cross and uppercut, no steel.",
		},
		"damage": 12.0, "range": 1.9, "arc": 90.0, "cooldown": 0.26,
		"crit": 0.20, "bleed": 0.0, "shield": false, "two_hand": false,
		"shove": 2.5,
		"blade": 0.34, "blade_w": 0.10, "color": "c9a06a",
		"pattern": "fist", "left": "fist",
		"grip": {"pitch": 0.0, "yaw": 0.0, "roll": 0.0},
		"combo": {"windup": 0.07, "strike": 0.05, "hold": 0.12, "window": 0.26, "return": 0.14},
		"trail": {"color": "ffd2b0", "length": 0.38, "life": 0.10},
		"special": "uppercut",
		"sfx": {"swing": "swing_light", "hit": "hit_blunt"},
	},
	{
		"id": "gladius",
		"name": {"ru": "Легионерский гладиус", "en": "Legionary Gladius"},
		"latin": "Gladius Hispaniensis",
		"desc": {
			"ru": "Сбалансированный короткий меч для чётких парирований и связок из трёх ударов.",
			"en": "A balanced short sword for crisp parries and three-hit chains.",
		},
		"damage": 17.0, "range": 2.5, "arc": 110.0, "cooldown": 0.44,
		"crit": 0.08, "bleed": 0.0, "shield": true, "two_hand": false,
		"blade": 0.95, "blade_w": 0.08, "color": "cfd8e6",
		"pattern": "slash", "left": "shield",
		"grip": {"pitch": 0.0, "yaw": 0.0, "roll": 0.0},
		"combo": {"windup": 0.10, "strike": 0.06, "hold": 0.18, "window": 0.35, "return": 0.22},
		"trail": {"color": "fff3c4", "length": 0.95, "life": 0.16},
		"special": "legion_thrust",
		"sfx": {"swing": "swing_light", "hit": "hit_slash"},
	},
	{
		"id": "twin_blades",
		"name": {"ru": "Парные сики димахера", "en": "Dimachaerus Twin Sicae"},
		"latin": "Sicae Geminae",
		"desc": {
			"ru": "Два изогнутых клинка с молниеносной скоростью атаки и высоким критом.",
			"en": "Two curved blades with lightning attack speed and high crit.",
		},
		"damage": 11.0, "range": 2.1, "arc": 95.0, "cooldown": 0.26,
		"crit": 0.24, "bleed": 0.0, "shield": false, "two_hand": false,
		"blade": 0.75, "blade_w": 0.06, "color": "e2c9ff",
		"pattern": "slash", "left": "shield",
		"grip": {"pitch": -4.0, "yaw": 0.0, "roll": -8.0},
		"combo": {"windup": 0.08, "strike": 0.05, "hold": 0.14, "window": 0.28, "return": 0.16},
		"trail": {"color": "f0d8ff", "length": 0.78, "life": 0.12},
		"special": "blade_flurry",
		"sfx": {"swing": "swing_light", "hit": "hit_slash"},
	},
	{
		"id": "war_hammer",
		"name": {"ru": "Гигантский маллеус", "en": "Colossal Malleus"},
		"latin": "Malleus Ferreus",
		"desc": {
			"ru": "Сокрушительная кувалда: огромный урон и толчок до самой стены.",
			"en": "A crushing maul: huge damage and a shove all the way to the wall.",
		},
		"damage": 34.0, "range": 2.9, "arc": 130.0, "cooldown": 0.92,
		"crit": 0.05, "bleed": 0.0, "shield": false, "two_hand": true,
		"blade": 1.1, "blade_w": 0.16, "color": "9aa3ad",
		"pattern": "chop", "left": "grip",
		"grip": {"pitch": -6.0, "yaw": 0.0, "roll": 0.0},
		"combo": {"windup": 0.22, "strike": 0.09, "hold": 0.30, "window": 0.45, "return": 0.32},
		"trail": {"color": "ffd7a0", "length": 1.05, "life": 0.18},
		"special": "quake_slam",
		"sfx": {"swing": "swing_heavy", "hit": "hit_blunt"},
	},
	{
		"id": "great_falx",
		"name": {"ru": "Дакийская фалькс", "en": "Dacian Great Falx"},
		"latin": "Falx Supina",
		"desc": {
			"ru": "Широкий двуручный серп: режет круги врагов и вызывает кровотечение.",
			"en": "A wide two-handed scythe: cuts circles of foes and causes bleeding.",
		},
		"damage": 26.0, "range": 2.9, "arc": 220.0, "cooldown": 0.74,
		"crit": 0.08, "bleed": 9.0, "shield": false, "two_hand": true,
		"blade": 1.5, "blade_w": 0.12, "color": "d8b06a",
		"pattern": "chop", "left": "grip",
		"grip": {"pitch": -6.0, "yaw": 0.0, "roll": 0.0},
		"combo": {"windup": 0.20, "strike": 0.09, "hold": 0.28, "window": 0.42, "return": 0.30},
		"trail": {"color": "ffc27a", "length": 1.45, "life": 0.19},
		"special": "reaper_sweep",
		"sfx": {"swing": "swing_heavy", "hit": "hit_slash"},
	},
]

## Round 35 — ТАЙМЛАЙН СПЕЦУДАРА. Один и тот же скелет, что у серии:
##   charge  — замах/заряд (аналог WINDUP),
##   strike  — сама атака (аналог STRIKE),
##   recover — выход в стойку (аналог RECOVERY_HOLD/RETURN_TO_IDLE).
## Урон, отбрасывание, частицы и звук всегда срабатывают в СЕРЕДИНЕ `strike`,
## то есть `hit_at = charge + strike * 0.5` — поэтому кнопка никогда не бьёт
## раньше картинки. Аниматор и контроллер читают эти числа отсюда.
const SPECIAL_TIMELINES := {
	"whirl": {"charge": 0.16, "strike": 0.17, "recover": 0.22},
	"lunge": {"charge": 0.16, "strike": 0.17, "recover": 0.22},
	# Round 36 — у каждого Q свой ритм из брифа: замах всегда короче удара, а
	# «остановка» (recover) длиннее у тяжёлого оружия. Урон встаёт в середину
	# strike, поэтому один и тот же набор чисел кормит и анимацию, и бой.
	"legion": {"charge": 0.10, "strike": 0.14, "recover": 0.18},
	"hook": {"charge": 0.14, "strike": 0.11, "recover": 0.20},
	"charge": {"charge": 0.12, "strike": 0.14, "recover": 0.20},
	"net": {"charge": 0.10, "strike": 0.10, "recover": 0.22},
	"whirl2": {"charge": 0.20, "strike": 0.36, "recover": 0.30},
	"slam": {"charge": 0.22, "strike": 0.10, "recover": 0.30},
	"uppercut": {"charge": 0.08, "strike": 0.09, "recover": 0.16},
	# Round 37 — «Стена копий»: полсекунды на серию из шести выпадов. Урон и
	# хитстан идут НЕ в середину, а тиками по всему STRIKE (см. `_wall_tick`),
	# поэтому заряд короткий, а удар длинный.
	"spearwall": {"charge": 0.08, "strike": 0.52, "recover": 0.18},
}

const SPECIALS := {
	"hook_rend": {
		"kind": "hook",
		"name": {"ru": "Крюк разрыва", "en": "Rending Hook"},
		"desc": {
			"ru": "Шаг вперёд и широкий зацеп: пробивает щиты, подтягивает врагов ближе и рвёт их на кровотечение.",
			"en": "A step in and a wide hook: pierces shields, drags foes closer and opens a bleed.",
		},
		"cooldown": 7.0, "damage": 24.0, "arc": 170.0, "range": 3.1,
		"stun": 0.35, "knock": 6.0, "dash": 1.1, "pierce_block": true,
		"pull": 1.1, "bleed": {"dps": 7.0, "sec": 4.0},
		"ring": "ff8a5a", "trail": "e8b04a",
		"sfx": {"cast": "swing_heavy", "hit": "hit_slash"},
	},
	"lance_charge": {
		"kind": "charge",
		"name": {"ru": "Сокрушительный натиск", "en": "Shattering Onslaught"},
		"desc": {
			"ru": "Спринт-выпад на три метра: пронзает всех на линии и отбрасывает их. Без кругового урона.",
			"en": "A three-metre sprint-thrust: skewers everyone on the line and shoves them. No circular damage.",
		},
		"cooldown": 8.0, "damage": 30.0, "arc": 26.0, "range": 3.9,
		"stun": 0.6, "knock": 12.0, "dash": 3.0, "line": true, "pierce_block": true,
		"ring": "ffd98a", "trail": "fff0b8",
		"sfx": {"cast": "swing_light", "hit": "hit_pierce"},
	},
	"spear_wall": {
		"kind": "spearwall",
		"name": {"ru": "Стена копий", "en": "Wall of Spears"},
		"desc": {
			"ru": "Гладиатор встаёт на месте и за полсекунды выпускает шесть выпадов в узкий конус. Каждый укол обездвиживает — враги не успевают ни шагнуть, ни ответить.",
			"en": "The gladiator plants his feet and fires six thrusts into a narrow cone in half a second. Each jab pins the foe — no step, no counter.",
		},
		"cooldown": 9.0, "damage": 8.0, "arc": 34.0, "range": 3.6,
		"stun": 0.20, "knock": 1.2, "dash": 0.0, "pierce_block": true,
		# серия: сколько выпадов и через какой интервал они идут
		"thrusts": 6, "thrust_span": 0.92,
		# часы спецудара повторяют SPECIAL_TIMELINES["spearwall"] (0.08+0.52+0.18):
		# серия из шести выпадов должна успеть пройти целиком, а выход — доиграть
		"time": 0.78, "hit_at": 0.34,
		"ring": "ffd98a", "trail": "fff0b8",
		"sfx": {"cast": "swing_light", "hit": "hit_pierce"},
	},
	"net_catch": {
		"kind": "net",
		"name": {"ru": "Бросок сети", "en": "Net Cast"},
		"desc": {
			"ru": "Левая рука бросает сеть по курсору: два спутанных врага на месте, а трезубец уже идёт в добивающий выпад.",
			"en": "The left hand casts a net at the cursor: two tangled foes held fast while the trident finishes.",
		},
		"cooldown": 9.0, "damage": 26.0, "arc": 90.0, "range": 3.4,
		"stun": 0.5, "knock": 3.0,
		"slow": {"sec": 2.0, "factor": 0.25}, "net_radius": 1.9,
		"ring": "cfd8e6", "trail": "d8ecff",
		"sfx": {"cast": "net_grapple", "hit": "hit_pierce"},
	},
	"hangman_whirl": {
		"kind": "whirl2",
		"name": {"ru": "Вихрь палача", "en": "Hangman's Whirl"},
		"desc": {
			"ru": "Два полных оборота лабриса вокруг вас: тяжёлое багрово-золотое кольцо и отбрасывание на 3.5 м.",
			"en": "Two full turns of the labrys: a heavy crimson-gold ring that throws everyone back 3.5 m.",
		},
		"cooldown": 9.5, "damage": 36.0, "arc": 360.0, "range": 3.5,
		"stun": 0.9, "knock": 16.0, "turns": 2.0,
		"ring": "ff7a4a", "trail": "9c1b2a",
		"sfx": {"cast": "swing_heavy", "hit": "hit_blunt"},
	},
	"seismic_slam": {
		"kind": "slam",
		"name": {"ru": "Сейсмический удар", "en": "Seismic Slam"},
		"desc": {
			"ru": "Булава обеими руками обрушивается на песок: кольцо пыли и трещин подбрасывает и оглушает всех в 3 м.",
			"en": "The mace comes down two-handed: a ring of dust and cracks launches and stuns everyone within 3 m.",
		},
		"cooldown": 9.0, "damage": 34.0, "arc": 360.0, "range": 3.0,
		"stun": 1.3, "knock": 9.0, "launch": 4.0, "ground": 1.9,
		"ring": "ffd98a", "trail": "c8a26a",
		"sfx": {"cast": "swing_heavy", "hit": "hit_blunt"},
	},
	"uppercut": {
		"kind": "uppercut",
		"name": {"ru": "Гладиаторский апперкот", "en": "Gladiator's Uppercut"},
		"desc": {
			"ru": "Подшаг и взрывной удар снизу вверх: врага подбрасывает и откидывает назад.",
			"en": "A short step and an explosive blow from below: the foe is launched up and back.",
		},
		"cooldown": 6.0, "damage": 26.0, "arc": 70.0, "range": 2.2,
		"stun": 0.8, "knock": 10.0, "launch": 7.5, "dash": 0.7,
		"ring": "ffd2b0", "trail": "fff0d0",
		"sfx": {"cast": "swing_light", "hit": "hit_blunt"},
	},
	"whirl_edge": {
		"kind": "whirl",
		"name": {"ru": "Вихрь клинка", "en": "Blade Whirl"},
		"desc": {"ru": "Полный оборот с клинком на уровне бедра.", "en": "A full turn with the blade at hip height."},
		"cooldown": 6.5, "damage": 16.0, "arc": 360.0, "range": 2.8,
		"stun": 0.4, "knock": 10.0,
		"ring": "ffd98a", "trail": "ffd27a",
		"sfx": {"cast": "brazier_burn", "hit": "hit_slash"},
	},
	# Round 36 — гладиус больше не бьёт щитом: у него свой двойной приём.
	# Первый такт — узкий выпад из-за щита, второй — мгновенный косой росчерк.
	"legion_thrust": {
		"kind": "legion",
		"name": {"ru": "Выпад легионера", "en": "Legionary Thrust"},
		"desc": {
			"ru": "Шаг за щитом, прямой укол из-за доски и сразу косой росчерк сбоку: два такта, крест на песке.",
			"en": "A step behind the board, a straight thrust past it and an instant diagonal slash: two beats, a cross in the sand.",
		},
		"cooldown": 7.0, "damage": 15.0, "arc": 34.0, "range": 3.0,
		"stun": 0.45, "knock": 5.0, "dash": 0.55, "pierce_block": true,
		"second_damage": 13.0, "second_arc": 110.0, "second_range": 2.6,
		"ring": "ffd98a", "trail": "fff3c4",
		"sfx": {"cast": "swing_light", "hit": "hit_slash"},
	},
	"shield_bash": {
		"kind": "whirl",
		"name": {"ru": "Удар щитом", "en": "Shield Bash"},
		"desc": {"ru": "Щит вперёд: оглушает и отбрасывает всё перед вами.", "en": "Shield forward: stuns and shoves everything ahead."},
		"cooldown": 6.0, "damage": 12.0, "arc": 130.0, "range": 2.9, "stun": 1.5, "knock": 11.0,
		"ring": "ffd98a", "trail": "ffd27a",
		"sfx": {"cast": "brazier_burn", "hit": "hit_slash"},
	},
	"spear_sweep": {
		"kind": "lunge",
		"name": {"ru": "Круговой удар копьём", "en": "Spear Sweep"},
		"desc": {"ru": "Широкий разворот древка вокруг вас.", "en": "A wide spin of the shaft around you."},
		"cooldown": 7.0, "damage": 18.0, "arc": 230.0, "range": 3.7, "stun": 0.5, "knock": 8.0,
		"ring": "ffb066", "trail": "ffd7a0",
		"sfx": {"cast": "swing_heavy", "hit": "hit_pierce"},
	},
	"blade_flurry": {
		"kind": "lunge",
		"name": {"ru": "Шквал клинков", "en": "Blade Flurry"},
		"desc": {"ru": "Три молниеносных пореза подряд.", "en": "Three lightning-fast cuts in a row."},
		"cooldown": 6.0, "damage": 9.0, "arc": 110.0, "range": 2.4, "stun": 0.25, "knock": 3.0,
		"ring": "e2c9ff", "trail": "f0d8ff",
		"sfx": {"cast": "swing_light", "hit": "hit_slash"},
	},
	"quake_slam": {
		"kind": "slam",
		"name": {"ru": "Землетряс", "en": "Quake Slam"},
		"desc": {"ru": "Удар о землю: круг вокруг вас, оглушение.", "en": "Slam the ground: a circle around you, stunning."},
		"cooldown": 9.0, "damage": 28.0, "arc": 360.0, "range": 3.4, "stun": 1.4, "knock": 14.0,
		"launch": 3.0, "ground": 1.6,
		"ring": "ffd98a", "trail": "c8a26a",
		"sfx": {"cast": "swing_heavy", "hit": "hit_blunt"},
	},
	"reaper_sweep": {
		"kind": "whirl",
		"name": {"ru": "Взмах жнеца", "en": "Reaper Sweep"},
		"desc": {"ru": "Почти полный оборот серпа с кровотечением.", "en": "An almost full scythe turn that bleeds."},
		"cooldown": 8.0, "damage": 24.0, "arc": 270.0, "range": 3.1, "stun": 0.6, "knock": 9.0,
		"bleed": {"dps": 6.0, "sec": 3.0},
		"ring": "ffc27a", "trail": "9c1b2a",
		"sfx": {"cast": "swing_heavy", "hit": "hit_slash"},
	},
}

const ABILITIES := [
	{
		"id": "whirlwind", "kind": "burst",
		"name": {"ru": "Вихрь клинков", "en": "Whirlwind"},
		"desc": {"ru": "Круговой шквал 360°, режущий и расталкивающий всех вокруг.", "en": "A 360° storm that cuts and shoves everyone around you."},
		"cooldown": 9.0, "damage": 20.0, "radius": 3.3, "knock": 9.0,
	},
	{
		"id": "war_cry", "kind": "buff",
		"name": {"ru": "Боевой клич Цезаря", "en": "Caesar's War Cry"},
		"desc": {"ru": "Рёв-шоквейв: +30% урона и +25% скорости атаки на 6 с, +40 ярости.", "en": "A roaring shockwave: +30% damage and +25% attack speed for 6s, +40 fury."},
		"cooldown": 16.0, "damage": 4.0, "radius": 3.8, "knock": 7.0,
	},
	{
		"id": "seismic_slam", "kind": "leap",
		"name": {"ru": "Сейсмический удар", "en": "Seismic Slam"},
		"desc": {"ru": "Прыжок к курсору и удар о землю, разбрасывающий врагов.", "en": "Leap to the cursor and slam the ground, scattering foes."},
		"cooldown": 12.0, "damage": 26.0, "radius": 3.4, "knock": 12.0, "stun": 0.9, "leap": 9.0,
	},
	{
		"id": "pilum_volley", "kind": "proj",
		"name": {"ru": "Залп пилумов", "en": "Pilum Volley"},
		"desc": {"ru": "Бросает 3 пробивающих копья к курсору.", "en": "Throws 3 piercing javelins at the cursor."},
		"cooldown": 10.0, "damage": 14.0, "count": 3, "speed": 26.0,
	},
	{
		"id": "testudo", "kind": "guard",
		"name": {"ru": "Строй «Черепаха»", "en": "Testudo"},
		"desc": {"ru": "На 3,5 с: на 60% меньше урона и иммунитет к оглушению.", "en": "For 3.5s: 60% less damage and immunity to stuns."},
		"cooldown": 18.0, "duration": 3.5,
	},
	{
		"id": "bloodthirst", "kind": "heal",
		"name": {"ru": "Жажда гладиатора", "en": "Gladiator's Thirst"},
		"desc": {"ru": "Лечит 18% здоровья и даёт +30% вампиризма на 5 с.", "en": "Heals 18% health and grants +30% lifesteal for 5s."},
		"cooldown": 20.0, "heal": 0.18, "duration": 5.0,
	},
	{
		"id": "sand_blast", "kind": "cone",
		"name": {"ru": "Горсть песка", "en": "Fistful of Sand"},
		"desc": {"ru": "Конус песка: враги впереди оглушены на 0,9 с и замедлены.", "en": "A cone of sand: foes ahead are stunned 0.9s and slowed."},
		"cooldown": 11.0, "damage": 6.0, "arc": 100.0, "range": 4.2, "stun": 0.9,
	},
	{
		"id": "greek_fire", "kind": "bomb",
		"name": {"ru": "Сосуд греческого огня", "en": "Greek Fire Flask"},
		"desc": {"ru": "Бросок к курсору: взрыв на 40 урона и поджог. Вам не вредит.", "en": "Throw at the cursor: a 40 damage blast that ignites. Harmless to you."},
		"cooldown": 14.0, "damage": 40.0, "radius": 2.6, "burn": 12.0,
	},
	{
		"id": "rally_conscripts",
		"name": {"ru": "Клич ланисты", "en": "Lanista's Rally"},
		"kind": "summon",
		"desc": {"ru": "Призывает двух союзников-плебеев на 25 с.", "en": "Summons two plebeian allies for 25s."},
		"cooldown": 24.0, "count": 2, "duration": 25.0,
	},
]


## Профиль оружия — это ВСЕГДА полный словарь: недописанные поля получают
## разумные значения прямо здесь, поэтому ни аниматор, ни контроллер, ни HUD
## не обязаны проверять `has()` и не расходятся в трактовке «пусто = по умолчанию».
const DEFAULT_COMBO := {"windup": 0.12, "strike": 0.07, "hold": 0.20, "window": 0.34, "return": 0.22}
const DEFAULT_TRAIL := {"color": "fff3c4", "length": 0.95, "life": 0.16}
const DEFAULT_SFX := {"swing": "swing_light", "hit": "hit_slash"}
const LEFT_MODES := ["shield", "grip", "fist"]
const PATTERNS := ["slash", "chop", "thrust", "fist"]


static func get_weapon(id: String) -> Dictionary:
	for w in WEAPONS:
		if str(w["id"]) == id:
			return profile(w)
	return profile(WEAPONS[0])


static func profile(raw: Dictionary) -> Dictionary:
	var out: Dictionary = raw.duplicate(true)
	var combo: Dictionary = DEFAULT_COMBO.duplicate()
	if raw.has("combo"):
		for k in raw["combo"]:
			combo[k] = raw["combo"][k]
	out["combo"] = combo
	var trail: Dictionary = DEFAULT_TRAIL.duplicate()
	if raw.has("trail"):
		for k in raw["trail"]:
			trail[k] = raw["trail"][k]
	out["trail"] = trail
	var sfx: Dictionary = DEFAULT_SFX.duplicate()
	if raw.has("sfx"):
		for k in raw["sfx"]:
			sfx[k] = raw["sfx"][k]
	out["sfx"] = sfx
	var grip: Dictionary = {"pitch": 0.0, "yaw": 0.0, "roll": 0.0}
	if raw.has("grip"):
		for k in raw["grip"]:
			grip[k] = raw["grip"][k]
	out["grip"] = grip
	if not out.has("pattern"):
		out["pattern"] = "slash"
	if not out.has("left"):
		out["left"] = "shield" if bool(out.get("shield", true)) else "grip"
	if str(out.get("left", "shield")) == "grip":
		out["two_hand"] = true
	out["two_hand"] = bool(out.get("two_hand", false))
	out["shield"] = bool(out.get("shield", false)) and str(out["left"]) == "shield"
	if not out.has("special"):
		out["special"] = "shield_bash"
	return out


## Таймлайн спецудара по его виду: заряд → удар → выход. `hit_at` — середина
## удара, тот самый кадр, в котором срабатывают урон, отбрасывание и звук.
static func special_timeline(kind: String) -> Dictionary:
	var base: Dictionary = SPECIAL_TIMELINES.get(kind, SPECIAL_TIMELINES["whirl"])
	var charge := float(base["charge"])
	var strike := float(base["strike"])
	var recover := float(base["recover"])
	return {
		"charge": charge, "strike": strike, "recover": recover,
		"hit_at": charge + strike * 0.5,
		"time": charge + strike + recover,
	}


## Round 37 — расписание выпадов «Стены копий»: момент каждого укола отсчитывается
## от начала кадра, а не от нажатия Q. Чистая функция: её читают и контроллер, и
## смоук-тест, поэтому картинка и урон не могут разъехаться.
static func wall_beats(special: Dictionary) -> Array:
	var charge := float(special.get("charge", 0.08))
	var strike := float(special.get("strike", 0.52))
	var span := clampf(float(special.get("thrust_span", 0.92)), 0.2, 1.0)
	var count := maxi(2, int(special.get("thrusts", 6)))
	var out: Array = []
	var i := 0
	while i < count:
		out.append(charge + strike * span * (float(i) + 0.5) / float(count))
		i += 1
	return out


## Полное описание спецудара: параметры из SPECIALS + скелет времени по виду.
static func special_profile(id: String) -> Dictionary:
	var raw: Dictionary = SPECIALS.get(id, SPECIALS["shield_bash"])
	var out: Dictionary = raw.duplicate(true)
	if not out.has("kind"):
		out["kind"] = "whirl"
	var tl := special_timeline(str(out["kind"]))
	for k in tl:
		out[k] = tl[k]
	out["id"] = id
	if not out.has("ring"):
		out["ring"] = "ffd98a"
	if not out.has("trail"):
		out["trail"] = "ffd27a"
	if not out.has("sfx"):
		out["sfx"] = {"cast": "swing_heavy", "hit": "hit_slash"}
	return out


## Спецудар конкретного оружия (то, что HUD показывает на слоте Q).
static func weapon_special(weapon_id: String) -> Dictionary:
	return special_profile(str(get_weapon(weapon_id).get("special", "shield_bash")))


static func get_special(id: String) -> Dictionary:
	return special_profile(id)


static func get_ability(id: String) -> Dictionary:
	for a in ABILITIES:
		if str(a["id"]) == id:
			return a
	return {}


static func weapon_name(id: String) -> String:
	return Loc.l(get_weapon(id)["name"])


static func ability_name(id: String) -> String:
	var a = get_ability(id)
	if a.is_empty():
		return id
	return Loc.l(a["name"])
