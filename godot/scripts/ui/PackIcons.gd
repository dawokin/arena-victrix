extends RefCounted
## Round 45 — серые иконки древнего Рима в интерфейсе.
##
## Пак `ancient_rome` — 46 картинок 256×256 в оттенках серого. В игре они не
## перекрашиваются на диск: цвет даёт `modulate`, поэтому исходники остаются
## серыми (пакет обновляется без пересборки), а одна и та же картинка живёт в
## нескольких ролях — золотая «атака» в HUD, рубиновая «атака» в карточке.
##
## Палитра (одна на весь UI):
##   золото  #e6c15c — оружие и активные слоты;
##   рубин   #d94a3d — атака и криты;
##   сталь   #5fa8c4 — защита и щиты;
##   серый   #6b655a — откат, недоступное, «прочее».

const PackAssets = preload("res://scripts/game/PackAssets.gd")

const GOLD := Color("e6c15c")
const RUBY := Color("d94a3d")
const STEEL := Color("5fa8c4")
const MUTED := Color("6b655a")

## Слот HUD → [иконка пака, цвет]. Ключи — те же, что в `ArenaHUD` specs.
const SLOTS := {
	"attack": ["ui_attack", RUBY],
	"block": ["item_lightning_scutum", STEEL],
	"dash": ["item_racing_chariot", STEEL],
	"shove": ["item_roman_ballista", MUTED],
	"berserk": ["item_jupiter_bolt", RUBY],
	"special": ["item_gladius", GOLD],
	"ability": ["ui_divine_power", GOLD],
	"pause": ["ui_settings", GOLD],
	"denarii": ["item_denarius_coin", GOLD],
	"laurels": ["item_roman_laurel_crown", GOLD],
	"health": ["ui_health", RUBY],
	"divine": ["ui_divine_power", GOLD],
	"confirm": ["ui_confirm", GOLD],
	"shop": ["ui_shop", GOLD],
	"map": ["ui_map", STEEL],
	"inventory": ["ui_inventory", MUTED],
	"daily": ["ui_daily_reward", GOLD],
	"rebirth": ["ui_rebirth", GOLD],
	"friends": ["ui_friends", STEEL],
	"build": ["ui_build", MUTED],
	"up": ["ui_arrow_up", GOLD],
	# карточки казармы и наград
	"offense": ["item_gladius", RUBY],
	"defense": ["item_segmented_armor", STEEL],
	"utility": ["ui_arrow_up", GOLD],
	"economy": ["item_denarius_coin", GOLD],
	"legend": ["item_roman_laurel_crown", GOLD],
	# лобби: режимы и арены
	"lobby_solo": ["item_legionary_character", GOLD],
	"lobby_coop": ["ui_friends", STEEL],
	"lobby_duel": ["item_arena_trident", RUBY],
	"lobby_training": ["item_roman_leaf_column", MUTED],
	"loc_colosseum": ["item_colosseum", GOLD],
	"loc_carthage": ["item_roman_leaf_column", STEEL],
	"loc_germania": ["item_roman_olive_tree", MUTED],
	"loc_training": ["item_roman_wax_tablet", GOLD],
}

## Спецудар (Q-слот) → [иконка, цвет]. Слот переодевается вместе с оружием:
## взял трезубец — увидел трезубец, взял скутум — увидел молнию на щите.
const SPECIALS := {
	"hook_rend": ["item_gladius", RUBY],
	"lance_charge": ["item_arena_trident", GOLD],
	"net_catch": ["item_roman_ballista", STEEL],
	"shield_bash": ["item_lightning_scutum", STEEL],
	"whirl_edge": ["item_roman_smith_hammer", GOLD],
	"spear_sweep": ["item_arena_trident", GOLD],
	"blade_flurry": ["item_gladius", RUBY],
	"quake_slam": ["item_roman_marble_block", MUTED],
	"uppercut": ["ui_attack", RUBY],
	"legion_thrust": ["item_legionary_helmet", GOLD],
	"hangman_whirl": ["item_roman_smith_hammer", GOLD],
	"seismic_slam": ["item_roman_marble_block", MUTED],
	"reaper_sweep": ["item_roman_smith_hammer", STEEL],
}


static func texture(slot_id: String) -> Texture2D:
	if not SLOTS.has(slot_id):
		return null
	return PackAssets.icon_texture(str(SLOTS[slot_id][0]))


static func tint(slot_id: String) -> Color:
	if not SLOTS.has(slot_id):
		return Color.WHITE
	return SLOTS[slot_id][1]


static func special_texture(special_id: String) -> Texture2D:
	if not SPECIALS.has(special_id):
		return null
	return PackAssets.icon_texture(str(SPECIALS[special_id][0]))


static func special_tint(special_id: String) -> Color:
	if not SPECIALS.has(special_id):
		return GOLD
	return SPECIALS[special_id][1]


## Готовая картинка под слот: `null`, если пака нет (тогда HUD берёт свою).
static func picture(slot_id: String, side: int) -> TextureRect:
	return PackAssets.icon_picture(str(SLOTS[slot_id][0]), side, SLOTS[slot_id][1]) \
		if SLOTS.has(slot_id) else null


## Все иконки, которые игра реально показывает, — для контент-аудита.
static func used_ids() -> Array:
	var out: Array = []
	for key in SLOTS.keys():
		var id := str(SLOTS[key][0])
		if not out.has(id):
			out.append(id)
	for key in SPECIALS.keys():
		var id2 := str(SPECIALS[key][0])
		if not out.has(id2):
			out.append(id2)
	return out
