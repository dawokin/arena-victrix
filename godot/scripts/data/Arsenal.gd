extends RefCounted
## Weapons, their Q specials, and the abilities drafted during a run.

const WEAPONS := [
	{
		"id": "gladius",
		"name": {"ru": "Легионерский гладиус", "en": "Legionary Gladius"},
		"latin": "Gladius Hispaniensis",
		"desc": {
			"ru": "Сбалансированный короткий меч для чётких парирований и связок из трёх ударов.",
			"en": "A balanced short sword for crisp parries and three-hit chains.",
		},
		"damage": 17.0, "range": 2.5, "arc": 110.0, "cooldown": 0.44,
		"crit": 0.08, "bleed": 0.0, "shield": true, "blade": 0.95, "blade_w": 0.08,
		"color": "cfd8e6", "special": "shield_bash",
	},
	{
		"id": "hasta",
		"name": {"ru": "Копьё-хаста", "en": "Hasta Spear"},
		"latin": "Hasta Longa",
		"desc": {
			"ru": "Длинное двуручное копьё. Держит врагов на расстоянии, но бьёт узко.",
			"en": "A long two-handed spear. Holds foes at range but strikes narrowly.",
		},
		"damage": 20.0, "range": 4.1, "arc": 45.0, "cooldown": 0.62,
		"crit": 0.1, "bleed": 0.0, "shield": false, "blade": 2.3, "blade_w": 0.06,
		"color": "c9b28c", "special": "spear_sweep",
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
		"crit": 0.24, "bleed": 0.0, "shield": false, "blade": 0.75, "blade_w": 0.06,
		"color": "e2c9ff", "special": "blade_flurry",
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
		"crit": 0.05, "bleed": 0.0, "shield": false, "blade": 1.1, "blade_w": 0.16,
		"color": "9aa3ad", "special": "quake_slam",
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
		"crit": 0.08, "bleed": 9.0, "shield": false, "blade": 1.5, "blade_w": 0.12,
		"color": "d8b06a", "special": "reaper_sweep",
	},
]

const SPECIALS := {
	"shield_bash": {
		"name": {"ru": "Удар щитом", "en": "Shield Bash"},
		"desc": {"ru": "Щит вперёд: оглушает и отбрасывает всё перед вами.", "en": "Shield forward: stuns and shoves everything ahead."},
		"cooldown": 6.0, "damage": 12.0, "arc": 130.0, "range": 2.9, "stun": 1.5, "knock": 11.0,
	},
	"spear_sweep": {
		"name": {"ru": "Круговой удар копьём", "en": "Spear Sweep"},
		"desc": {"ru": "Широкий разворот древка вокруг вас.", "en": "A wide spin of the shaft around you."},
		"cooldown": 7.0, "damage": 18.0, "arc": 230.0, "range": 3.7, "stun": 0.5, "knock": 8.0,
	},
	"blade_flurry": {
		"name": {"ru": "Шквал клинков", "en": "Blade Flurry"},
		"desc": {"ru": "Три молниеносных пореза подряд.", "en": "Three lightning-fast cuts in a row."},
		"cooldown": 6.0, "damage": 9.0, "arc": 110.0, "range": 2.4, "stun": 0.25, "knock": 3.0,
	},
	"quake_slam": {
		"name": {"ru": "Землетряс", "en": "Quake Slam"},
		"desc": {"ru": "Удар о землю: круг вокруг вас, оглушение.", "en": "Slam the ground: a circle around you, stunning."},
		"cooldown": 9.0, "damage": 28.0, "arc": 360.0, "range": 3.4, "stun": 1.4, "knock": 14.0,
	},
	"reaper_sweep": {
		"name": {"ru": "Взмах жнеца", "en": "Reaper Sweep"},
		"desc": {"ru": "Почти полный оборот серпа с кровотечением.", "en": "An almost full scythe turn that bleeds."},
		"cooldown": 8.0, "damage": 24.0, "arc": 270.0, "range": 3.1, "stun": 0.6, "knock": 9.0,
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


static func get_weapon(id: String) -> Dictionary:
	for w in WEAPONS:
		if str(w["id"]) == id:
			return w
	return WEAPONS[0]


static func get_special(id: String) -> Dictionary:
	if SPECIALS.has(id):
		return SPECIALS[id]
	return SPECIALS["shield_bash"]


static func get_ability(id: String) -> Dictionary:
	for a in ABILITIES:
		if str(a["id"]) == id:
			return a
	return {}


static func weapon_name(id: String) -> String:
	return Loc.l(get_weapon(id)["name"])


static func ability_name(id: String) -> String:
	var a := get_ability(id)
	if a.is_empty():
		return id
	return Loc.l(a["name"])
