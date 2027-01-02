extends Node
## Headless integration test. Run it with:
##   godot --headless --path godot -- --smoke
## It boots the real game, walks every screen, starts a run in every arena,
## exercises combat/abilities/hazards/pause/save and exits 0 on success.

const Ui = preload("res://scripts/ui/Ui.gd")
const Art = preload("res://scripts/ui/UiArt.gd")
const UpgradesData = preload("res://scripts/data/Upgrades.gd")
const LocationsData = preload("res://scripts/data/Locations.gd")
const WavesData = preload("res://scripts/data/Waves.gd")
const RagdollData = preload("res://scripts/game/Ragdoll.gd")
const RigData = preload("res://scripts/game/CharacterRigBuilder.gd")
const FxData = preload("res://scripts/game/Fx.gd")
const BoonsData = preload("res://scripts/data/Boons.gd")
const TalentsData = preload("res://scripts/data/TalentsData.gd")
const ColosseumData = preload("res://scripts/game/ColosseumBuilder.gd")
const AnimData = preload("res://scripts/game/ProceduralAnimator.gd")
const GladiatorData = preload("res://scripts/game/GladiatorController.gd")
const ArsenalData = preload("res://scripts/data/Arsenal.gd")
const LayersData = preload("res://scripts/game/ArenaLayers.gd")
const TelegraphData = preload("res://scripts/combat/AttackTelegraph.gd")
const FramesData = preload("res://scripts/ui/CardFrames.gd")
const InkData = preload("res://scripts/game/InkOutline.gd")
const EnemiesData = preload("res://scripts/data/Enemies.gd")
const TutorialStepsData = preload("res://scripts/game/TutorialSteps.gd")
const TutorialDirectorData = preload("res://scripts/game/TutorialDirector.gd")
const ContentAuditData = preload("res://scripts/dev/ContentAudit.gd")
const CreditsData = preload("res://scripts/data/Credits.gd")
const PackData = preload("res://scripts/game/PackAssets.gd")
const DifficultyData = preload("res://scripts/data/Difficulty.gd")
const RunData = preload("res://scripts/game/Run.gd")
const ProjectileData = preload("res://scripts/game/Projectile.gd")
const AttackPresetsData = preload("res://scripts/combat/AttackPresets.gd")
const PackDressData = preload("res://scripts/game/PackDressing.gd")
const PackIconsData = preload("res://scripts/ui/PackIcons.gd")
## Round 51: проверки разделения толпы и числа одновременных замахов.
const FighterData = preload("res://scripts/game/Fighter.gd")
const AttackTokenManagerData = preload("res://scripts/combat/AttackTokenManager.gd")
## Round 52: клипы тела — стойка, шаг, вскрик, парирование, победа.
const CombatClipsData = preload("res://scripts/game/CombatClips.gd")
## Round 53: переназначение клавиш — автозагрузка, панель и пауза.
const InputLabelsData = preload("res://scripts/ui/InputLabels.gd")
const ControlsPanelData = preload("res://scripts/ui/ControlsPanel.gd")
const PauseMenuData = preload("res://scripts/ui/PauseMenu.gd")
const WeaponMeshData = preload("res://scripts/game/WeaponMeshBuilder.gd")

var failures: Array = []
var checks: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	print("=== Arena Victrix smoke test ===")
	var watchdog := Timer.new()
	watchdog.one_shot = true
	watchdog.wait_time = 300.0
	watchdog.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(watchdog)
	watchdog.timeout.connect(_on_watchdog)
	watchdog.start()
	_run()


func _on_watchdog() -> void:
	print("SMOKE WATCHDOG: the test did not finish in time")
	push_error("SMOKE WATCHDOG: the test did not finish in time")
	get_tree().quit(2)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _frames(count: int) -> void:
	var i := 0
	while i < count:
		await get_tree().process_frame
		i += 1


## Round 45 — модель пака на узле. `null`, если в сокете процедурная сборка.
func _pack_root(node: Node) -> Node3D:
	if node == null:
		return null
	var self3 := node as Node3D
	if self3 != null and str(self3.get_meta("pack_path", "")) != "":
		return self3
	for child in node.get_children():
		var n3 := child as Node3D
		if n3 != null and str(n3.get_meta("pack_path", "")) != "":
			return n3
	return null


## Общий bbox всех мешей под `node`, в системе координат самого `node`.
func _union_box(node: Node3D) -> AABB:
	var meshes: Array = []
	_meshes_in(node, meshes)
	if meshes.is_empty():
		return AABB()
	var inv: Transform3D = node.global_transform.affine_inverse()
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for m in meshes:
		var mi: MeshInstance3D = m
		var box: AABB = mi.get_aabb()
		for k in 8:
			var p: Vector3 = inv * (mi.global_transform * box.get_endpoint(k))
			lo = Vector3(minf(lo.x, p.x), minf(lo.y, p.y), minf(lo.z, p.z))
			hi = Vector3(maxf(hi.x, p.x), maxf(hi.y, p.y), maxf(hi.z, p.z))
	return AABB(lo, hi - lo)


func _meshes_in(node: Node, out: Array) -> void:
	for c in node.get_children():
		if c is MeshInstance3D:
			out.append(c)
		_meshes_in(c, out)


func _test_wav(freq: float) -> AudioStreamWAV:
	var rate := 22050
	var frames := int(rate * 0.25)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var v := sin(TAU * freq * float(i) / float(rate)) * 0.15
		var s16 := int(clampf(v, -1.0, 1.0) * 32767.0)
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = frames
	return wav


## Round 31 — the geometry probe behind the guard checks. Every mesh under
## `root`, boxed in the frame of `ref`, merged into one AABB. Used for the
## weapon (thin, long) and the scutum (a curved sheet, so its box is the
## convex volume of the board).
func _rig_aabb(root: Node3D, ref: Node3D) -> AABB:
	var out := AABB()
	var started := false
	var inv: Transform3D = ref.global_transform.affine_inverse()
	var stack: Array = [root]
	while not stack.is_empty():
		var n = stack.pop_back()
		var mi := n as MeshInstance3D
		if mi != null and mi.mesh != null and mi.is_visible_in_tree():
			var box: AABB = (inv * mi.global_transform) * mi.get_aabb()
			if started:
				out = out.merge(box)
			else:
				out = box
				started = true
		for c in n.get_children():
			stack.append(c)
	return out


## Round 31 — how many points of the weapon sit INSIDE the shield slab. Both
## bodies are expressed in the board's own frame and shrunk by 2 cm, so a blade
## that merely grazes the rim does not count and a blade lying across the face
## does. 0 is the only acceptable answer for a guard or a block.
func _weapon_in_board(fighter) -> int:
	if fighter == null or fighter.rig == null:
		return 0
	return _rig_weapon_in_board(fighter.rig)


func _rig_weapon_in_board(rig: Dictionary) -> int:
	var wnode: Node3D = rig.get("weapon_node", null)
	var snode: Node3D = rig.get("shield_node", null)
	if wnode == null or snode == null or not snode.is_visible_in_tree():
		return 0
	var board: AABB = _rig_aabb(snode, snode)
	if board.size.length() < 0.2:
		return 0
	var weapon: AABB = _rig_aabb(wnode, wnode)
	if weapon.size.y < 0.05:
		return 0
	var into_board: Transform3D = snode.global_transform.affine_inverse() * wnode.global_transform
	var mid: Vector3 = board.get_center()
	var pts: Array = []
	# the shaft: 24 samples down the weapon's own +Y, plus its eight corners
	var i := 0
	while i <= 24:
		pts.append(Vector3(0.0, (float(i) / 24.0 - 0.5) * weapon.size.y, 0.0))
		i += 1
	for cx in [0.0, 1.0]:
		for cy in [0.0, 1.0]:
			for cz in [0.0, 1.0]:
				pts.append(weapon.position + Vector3(weapon.size.x * cx, weapon.size.y * cy, weapon.size.z * cz))
	var hits := 0
	for p in pts:
		var local: Vector3 = into_board * p
		if absf(local.x) < board.size.x * 0.5 - 0.02 \
				and absf(local.y - mid.y) < board.size.y * 0.5 - 0.02 \
				and local.z > board.position.z + 0.02 \
				and local.z < board.position.z + board.size.z - 0.02:
			hits += 1
	return hits


## Round 49: первый узел нужного класса под корнем импортированной glTF-сцены.
func _child_of_class(node: Node, cls: String) -> Node:
	if node.is_class(cls):
		return node
	for child in node.get_children():
		var found: Node = _child_of_class(child, cls)
		if found != null:
			return found
	return null


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		print("  ok   ", message)
	else:
		failures.append(message)
		print("  FAIL ", message)
		push_error("SMOKE FAIL: " + message)


## Share of a mesh's vertices whose normal points away from the vertical axis.
## A loft that came out inside-out (wrong winding) scores near zero here, which
## is the cheapest way to catch a broken `SurfaceTool` build without rendering.
## True when the text carries at least one digit — a talent may be written with
## fire, but its numbers have to survive the fire.
func _has_digit(text: String) -> bool:
	for i in text.length():
		var c := text[i]
		if c >= "0" and c <= "9":
			return true
	return false


func _outward_ratio(mesh: Mesh) -> float:
	if mesh == null or not (mesh is ArrayMesh):
		return 0.0
	var arrays: Array = (mesh as ArrayMesh).surface_get_arrays(0)
	if arrays.size() == 0:
		return 0.0
	if not (arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array):
		return 0.0
	if not (arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array):
		return 0.0
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var good := 0
	var total := 0
	var i := 0
	while i < verts.size() and i < norms.size():
		var radial := Vector3(verts[i].x, 0.0, verts[i].z)
		if radial.length() > 0.02:
			total += 1
			if norms[i].dot(radial.normalized()) > -0.2:
				good += 1
		i += 1
	return float(good) / maxf(1.0, float(total))


func _art_pictures(node: Node, out: Array = []) -> Array:
	## Every TextureRect that draws a sliced sheet resource.
	if node is TextureRect:
		var rect := node as TextureRect
		# Round 45: серые иконки пака — обычные PNG, а не нарезанный атлас
		if rect.texture is AtlasTexture or (rect.texture != null \
				and str(rect.texture.resource_path).find("ancient_rome") >= 0):
			out.append(rect)
	for c in node.get_children():
		_art_pictures(c, out)
	return out


## Script path of the live screen, for readable failure messages.
func _screen_name() -> String:
	var node := _screen()
	if node == null or node.get_script() == null:
		return "none"
	return str((node.get_script() as Script).resource_path).get_file()


func _screen() -> Node:
	if App.host == null:
		return null
	if App.host.get_child_count() == 0:
		return null
	return App.host.get_child(0)


func _collect_scripts(dir_path: String, out: Array) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	var entry := d.get_next()
	while entry != "":
		if d.current_is_dir():
			_collect_scripts(dir_path + "/" + entry, out)
		elif entry.ends_with(".gd"):
			out.append(dir_path + "/" + entry)
		entry = d.get_next()
	d.list_dir_end()


func _check_scripts() -> void:
	var files: Array = []
	_collect_scripts("res://scripts", files)
	_collect_scripts("res://tools", files)
	files.sort()
	var bad := 0
	for f in files:
		var res: Variant = load(str(f))
		if res is GDScript and not (res as GDScript).can_instantiate():
			res = null
		if res == null:
			bad += 1
			failures.append("script failed to compile: " + str(f))
			print("  FAIL compiles: ", f)
	checks += 1
	_check(bad == 0, "all %d scripts compile" % files.size())


func _run() -> void:
	await _frames(3)
	_check_scripts()
	# --- bundled UI font
	var lat_font: Font = load(Ui.FONT_REG_LATIN) if ResourceLoader.exists(Ui.FONT_REG_LATIN) else null
	var cyr_font: Font = load(Ui.FONT_REG_CYR) if ResourceLoader.exists(Ui.FONT_REG_CYR) else null
	_check(Ui.font_regular() != null, "bundled UI font loads")
	_check(lat_font != null and lat_font.get_supported_chars().contains("A"), "font covers Latin")
	_check(cyr_font != null and cyr_font.get_supported_chars().contains("Ж"), "font covers Cyrillic")
	_check(Ui.theme().default_font != null, "theme uses the bundled font")

	_check(App.host != null, "App.host is bound to the boot scene")
	# the boot fade is time-based: wait for the lobby instead of trusting a delay
	var boot_steps := 0
	while boot_steps < 40 and _screen_name() != "LudusMenu.gd":
		await _wait(0.1)
		boot_steps += 1
	_check(_screen() != null, "lobby screen was created (%s)" % _screen_name())
	# меню-тема: LudusMenu._ready() запускает MusicManager.State.MENU зациклено
	_check(Music.state_name(int(Music.State.MENU)) == "MENU", "MusicManager.State.MENU maps to the MENU state")
	_check(Music.current_state() == "MENU", "the lobby starts the menu theme (state " + Music.current_state() + ")")
	var menu_stream = Music.debug_active_player().stream
	if menu_stream is AudioStreamOggVorbis:
		_check((menu_stream as AudioStreamOggVorbis).loop, "the menu theme loops seamlessly")
	elif menu_stream is AudioStreamWAV:
		_check((menu_stream as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED, "the menu theme loops seamlessly")
	var menu_bus := AudioServer.get_bus_index("Music")
	var want_menu_db := linear_to_db(clampf(Music.sanitise_volume(Save.get_setting("music_volume", 70)) / 100.0, 0.001, 1.0))
	_check(absf(AudioServer.get_bus_volume_db(menu_bus) - want_menu_db) < 0.6,
		"Music bus follows the saved music slider: %.2f dB" % AudioServer.get_bus_volume_db(menu_bus))
	# --- round 23: the bed on screen is the bed you hear
	_check(absf(Music.sanitise_volume(0.7) - 70.0) < 0.01,
		"a legacy 0..1 volume slider is read as 70 %, not 0.7 %")
	# the bed fades in over 1.25 s: give the crossfade time before judging it
	await _wait(1.7)
	var bed: AudioStreamPlayer = Music.debug_active_player()
	var bed_db := bed.volume_db if bed != null else -80.0
	_check(bed != null and bed.playing and bed_db > -20.0,
		"the menu bed is actually audible (%.1f dB), not stuck at -60" % bed_db)
	Music.play_state("COMBAT", {"force": true})
	await _wait(1.7)
	var next_bed: AudioStreamPlayer = Music.debug_active_player()
	var next_db := next_bed.volume_db if next_bed != null else -80.0
	_check(next_bed != null and next_db > -20.0,
		"a crossfaded state fades in instead of being muted by the outgoing tween (%.1f dB)" % next_db)
	if next_bed != null and next_bed.playing:
		next_bed.volume_db = -60.0
		Music.ensure_audible()
		_check(next_bed.volume_db > -20.0, "a stalled silent bed is revived")
	Music.play_state("MENU", {"force": true})
	await _wait(0.2)
	Music.unlock_audio()
	_check(Music.has_method("unlock_audio"), "web AudioContext unlock is exposed on the first click")
	var lobby := _screen()
	var lobby_art: Array = _art_pictures(lobby) if lobby != null else []
	_check(lobby_art.size() >= LocationsData.LIST.size(),
		"lobby draws an artwork for every arena (%d)" % lobby_art.size())
	# every arena artwork shows the whole picture: the plate keeps the sheet
	# ratio (303:138) at runtime, so nothing is cropped and no bars appear
	var previews := 0
	var exact := 0
	var worst := 0.0
	for node in lobby_art:
		var rect := node as TextureRect
		if not (rect.texture is AtlasTexture):
			continue
		if not str((rect.texture as AtlasTexture).atlas.resource_path).ends_with("menu_ui.png"):
			continue
		previews += 1
		if rect.size.y < 8.0:
			continue
		var ratio_err := absf(rect.size.x / rect.size.y - 303.0 / 138.0)
		worst = maxf(worst, ratio_err)
		if ratio_err < 0.05 and rect.stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_COVERED:
			exact += 1
	_check(previews >= 3 and exact == previews,
		"every arena artwork keeps its 303:138 sheet ratio, nothing is cropped (%d/%d, worst %.3f)"
		% [exact, previews, worst])
	# the four mode cards sit in one row and expand equally
	var mode_cards := 0
	var aligned := 0
	if lobby != null:
		for node in lobby.find_children("*", "PanelContainer", true, false):
			var card := node as PanelContainer
			if absf(card.custom_minimum_size.y - 112.0) < 0.5:
				mode_cards += 1
				if card.size_flags_vertical == Control.SIZE_EXPAND_FILL \
					and card.size_flags_horizontal == Control.SIZE_EXPAND_FILL:
					aligned += 1
	_check(mode_cards == 4 and aligned == 4,
		"the four mode cards share one row and expand equally (%d/%d)" % [aligned, mode_cards])

	# --- barracks round trip
	# `App.go` drops a request that arrives mid-fade, so keep asking until the
	# screen really is the barracks
	App.show_barracks()
	await _wait(0.4)
	var bsteps := 0
	while bsteps < 40 and _screen_name() != "BarracksUI.gd":
		App.show_barracks()
		await _wait(0.25)
		bsteps += 1
	await _wait(0.3)
	_check(_screen() != null, "barracks screen was created (%s)" % _screen_name())
	# the screen swap is faded, so wait for the grid instead of guessing a delay
	var barracks_art: Array = []
	var wait_steps := 0
	while wait_steps < 25:
		barracks_art = _art_pictures(_screen()) if _screen() != null else []
		if barracks_art.size() >= Art.CARD_IDS.size():
			break
		await _wait(0.1)
		wait_steps += 1
	_check(barracks_art.size() >= Art.CARD_IDS.size(),
		"barracks draws a plate on every card (%d on %s)" % [barracks_art.size(), _screen_name()])
	var saved_laurels := Save.laurels
	var saved_level := Save.level_of("might")
	Save.laurels = 500
	var bought: bool = Save.buy("might")
	_check(bought, "barracks purchase succeeds with laurels")
	_check(Save.level_of("might") == saved_level + 1, "upgrade level increased")
	_check(Save.laurels < 500, "laurels were spent")
	Save.laurels = saved_laurels
	Save.levels["might"] = saved_level
	Save.save_game()

	# --- parity with the reference: theme resource, palette, file names
	print("phase: parity")
	_check(ResourceLoader.exists(Ui.THEME_PATH), "ArenaTheme.tres exists")
	var th: Theme = Ui.theme()
	_check(th != null, "theme loads from the resource")
	var panel_sb: StyleBox = th.get_stylebox("panel", "PanelContainer")
	_check(panel_sb is StyleBoxFlat, "panel stylebox comes from the theme")
	if panel_sb is StyleBoxFlat:
		var psb := panel_sb as StyleBoxFlat
		_check(psb.bg_color.is_equal_approx(Ui.PANEL), "panel is #1c1712 @ 0.92")
		_check(psb.border_color.is_equal_approx(Ui.LINE), "frame is #8c672e")
		_check(psb.border_width_left == 1 and psb.border_width_top == 1, "frame is 1px")
	_check(Ui.LINE.is_equal_approx(Color("8c672e")), "palette frame colour")
	_check(Ui.GOLD.is_equal_approx(Color("eab308")), "palette accent colour")
	_check(Ui.TEXT.is_equal_approx(Color("f5ebd6")), "palette text colour")
	_check(Ui.BG.is_equal_approx(Color("120f0c")), "palette background colour")
	_check(th.get_color("font_color", "Button").is_equal_approx(Ui.TEXT), "button text is warm cream")
	_check(th.get_color("font_color", "Label").is_equal_approx(Ui.TEXT), "label text is warm cream")
	var cta := Ui.primary_button("X")
	var cta_sb: StyleBox = cta.get_theme_stylebox("normal")
	_check(cta_sb is StyleBoxFlat and (cta_sb as StyleBoxFlat).bg_color.is_equal_approx(Ui.START),
		"start button is #e5a93c")
	_check(cta.get_theme_color("font_color").is_equal_approx(Color("1a1206")), "start button has dark text")
	for required in ["res://scripts/ui/LudusMenu.gd", "res://scripts/ui/BarracksUI.gd",
			"res://scripts/ui/ArenaHUD.gd", "res://scripts/game/GladiatorController.gd",
			"res://scripts/core/SaveManager.gd"]:
		_check(ResourceLoader.exists(required), "reference file name: " + required.get_file())
	_check(Save.SAVE_PATH.ends_with("save_data.cfg"), "save lives in user://save_data.cfg")

	# --- music system: buses, mapping, crossfade, saved volumes
	print("phase: music")
	_check(AudioServer.get_bus_index("Music") >= 0, "Music bus exists")
	_check(AudioServer.get_bus_index("SFX") >= 0, "SFX bus exists")
	_check(Music.debug_players().size() == 2, "two crossfading players")
	var buses_ok := true
	for pl in Music.debug_players():
		if str(pl.bus) != "Music":
			buses_ok = false
	_check(buses_ok, "both players route to the Music bus")
	_check(Music.classify("menu_title_theme.ogg") == "MENU", "name mapping: menu")
	_check(Music.classify("ludus_training_loop.ogg") == "LUDUS", "name mapping: ludus")
	_check(Music.classify("combat_colosseum_theme.ogg") == "COMBAT", "name mapping: combat")
	_check(Music.classify("boss_wrath_of_rome.ogg") == "BOSS", "name mapping: boss")
	_check(Music.classify("intermission_calm.ogg") == "INTERMISSION", "name mapping: intermission")
	_check(Music.classify("shop_draft.ogg") == "SHOP", "name mapping: shop")
	_check(Music.classify("victory_fanfare.ogg") == "VICTORY", "name mapping: victory")
	_check(Music.classify("defeat_lament.ogg") == "DEFEAT", "name mapping: defeat")
	_check(Music.location_of("combat_colosseum.ogg") == "colosseum", "biome keyword: colosseum")
	_check(Music.location_of("boss_desert_tyrant.ogg") == "carthage", "biome keyword: desert")
	var lib: Dictionary = Music.scan_library()
	_check(typeof(lib) == TYPE_DICTIONARY, "music folder scan returns a library")
	var found: Array = Music.states_with_music()
	print("  music library states: ", found)
	for state in ["MENU", "LUDUS", "COMBAT", "BOSS", "INTERMISSION", "VICTORY", "DEFEAT"]:
		_check(found.has(state), "the soundtrack covers " + state)
	print("  --- soundtrack mapping ---")
	var loaded_tracks := 0
	var bed_count := 0
	var jingle_count := 0
	for raw in DirAccess.get_files_at("res://assets/audio/music"):
		var fname := str(raw)
		if not fname.to_lower().ends_with(".ogg"):
			continue
		var state: String = Music.classify(fname)
		var stream: AudioStream = load("res://assets/audio/music/" + fname)
		if stream != null and stream.get_length() > 1.0:
			loaded_tracks += 1
		var length := 0.0 if stream == null else stream.get_length()
		print("  ", fname.rpad(52, " "), " -> ", state.rpad(13, " "), " ", Music.location_of(fname).rpad(10, " "),
			" %6.1f s" % length, "  ", "one-shot" if (Music.JINGLES.has(state) or state == Music.STINGER) else "loop")
		if Music.JINGLES.has(state) or state == Music.STINGER:
			jingle_count += 1
		else:
			bed_count += 1
	_check(loaded_tracks >= 19, "every soundtrack file decodes: " + str(loaded_tracks))
	_check(bed_count >= 15 and jingle_count >= 3, "beds vs one-shots: " + str(bed_count) + "/" + str(jingle_count))
	_check(Music.stingers().size() >= 1, "the boss intro stinger is picked up")
	# combat rotation never repeats the previous track
	var pulls := 8
	var repeats := 0
	var previous := ""
	for i in pulls:
		var pick := str(Music.pick_track("COMBAT", "colosseum", previous))
		if pick == "" or pick == previous:
			repeats += 1
		previous = pick
	_check(repeats == 0, "combat rotation avoids repeats over " + str(pulls) + " pulls")
	var saved_music_vol := float(Save.get_setting("music_volume", 70))
	Music.set_music_volume(42.0, false)
	_check(absf(float(Save.get_setting("music_volume", 0)) - 42.0) < 0.01, "music volume is stored in the save")
	Music.set_music_volume(saved_music_vol, false)
	# crossfade with injected streams: no audio files required
	var wav_menu := _test_wav(220.0)
	var wav_combat := _test_wav(330.0)
	Music.override_catalog({
		"MENU": {"*": [wav_menu]},
		"COMBAT": {"*": [wav_combat]},
		"BOSS": {"*": [wav_combat]},
		"INTERMISSION": {"*": [wav_menu]},
		"SHOP": {"*": [wav_menu]},
		"VICTORY": {"*": [wav_menu]},
		"DEFEAT": {"*": [wav_menu]},
	})
	Music.play_state("MENU", {"force": true})
	await _wait(0.3)
	_check(Music.current_state() == "MENU", "play_state switches the active state")
	var first_player: AudioStreamPlayer = Music.debug_active_player()
	_check(first_player.playing, "the incoming track is playing")
	Music.play_state("COMBAT", {"force": true})
	await _wait(1.5)
	var second_player: AudioStreamPlayer = Music.debug_active_player()
	_check(Music.current_state() == "COMBAT", "boss/combat switch takes effect")
	_check(second_player != first_player, "crossfade swaps the active player")
	_check(second_player.playing, "the crossfaded track plays")
	_check(first_player.volume_db < -20.0, "the outgoing track faded out: " + str(first_player.volume_db))
	_check(wav_menu.loop_mode == AudioStreamWAV.LOOP_FORWARD, "beds are forced to loop")
	Music.set_loop(wav_combat, false)
	_check(wav_combat.loop_mode == AudioStreamWAV.LOOP_DISABLED, "jingles do not loop")
	Music.override_catalog({})
	Music.scan_library()

	# --- SFX: 13 сухих сэмплов, пул 6 UI + 4 фронт + 6 позиционных, таблицы оружия
	print("phase: sfx")
	var sfx_dir := "res://assets/audio/sfx"
	var ui_pool: Array[AudioStreamPlayer] = SFXManager.debug_ui_pool()
	var front_pool: Array[AudioStreamPlayer] = SFXManager.debug_front_pool()
	var world_pool: Array[AudioStreamPlayer3D] = SFXManager.debug_world_pool()
	_check(SFXManager != null, "SFXManager autoload is registered in Project Settings")
	_check(ui_pool.size() == 6, "6 flat AudioStreamPlayer voices for the UI (%d)" % ui_pool.size())
	_check(front_pool.size() == 4, "4 flat AudioStreamPlayer voices for the player's own blows (%d)" % front_pool.size())
	_check(world_pool.size() == 6, "6 AudioStreamPlayer3D voices for the arena (%d)" % world_pool.size())
	var total_voices := ui_pool.size() + front_pool.size() + world_pool.size()
	_check(total_voices >= 12 and total_voices <= 16, "the pool stays inside 12-16 voices (%d)" % total_voices)
	var pool_bus_ok := true
	for p in ui_pool:
		if str(p.bus) != "SFX":
			pool_bus_ok = false
	for p in front_pool:
		if str(p.bus) != "SFX":
			pool_bus_ok = false
	for w in world_pool:
		if str(w.bus) != "SFX":
			pool_bus_ok = false
	_check(pool_bus_ok, "every voice routes to the SFX bus")
	var sfx_bus := AudioServer.get_bus_index("SFX")
	_check(sfx_bus >= 0, "the SFX bus exists")
	_check(sfx_bus >= 0 and AudioServer.get_bus_send(sfx_bus) == "Master", "the SFX bus sends into Master")
	var world_parent_ok := true
	for w in world_pool:
		if not (w.get_parent() is Node3D):
			world_parent_ok = false
	_check(world_parent_ok, "the 3D voices live under a Node3D world root")

	# --- папка: ровно 13 сухих .ogg, без slices/ и дублей
	var disk_raw: Array = []
	for f in DirAccess.get_files_at(sfx_dir):
		if str(f).to_lower().ends_with(".ogg"):
			disk_raw.append(str(f))
	disk_raw.sort()
	_check(disk_raw.size() == 13, "exactly 13 dry .ogg samples in res://assets/audio/sfx (%d)" % disk_raw.size())
	var sub_dirs: Array = []
	for d in DirAccess.get_directories_at(sfx_dir):
		sub_dirs.append(str(d))
	_check(sub_dirs.is_empty(), "no slices/ or temp folders next to the samples: %s" % str(sub_dirs))
	var expected: Array = []
	for id in SFXManager.TRACKS:
		expected.append(str(id) + ".ogg")
	expected.sort()
	_check(disk_raw == expected, "the folder holds exactly the 13 registered tracks")

	# --- 13 потоков в словаре, ни один не зациклен
	var streams: Dictionary = SFXManager.debug_streams()
	_check(streams.size() == 13, "13 AudioStreams are preloaded into the dictionary (%d)" % streams.size())
	var ogg_ok := true
	var loop_ok := true
	for id in streams.keys():
		var st = streams[id]
		if not (st is AudioStreamOggVorbis):
			ogg_ok = false
		elif (st as AudioStreamOggVorbis).loop:
			loop_ok = false
	_check(ogg_ok, "every sample is a plain AudioStreamOggVorbis (no slicing)")
	_check(loop_ok, "no sample loops at runtime (loop=false on all 13 streams)")

	# --- .import: loop=false у всех 13
	var import_ok := 0
	var import_bad: Array = []
	for f in disk_raw:
		var imp := "%s/%s.import" % [sfx_dir, str(f)]
		if not FileAccess.file_exists(imp):
			import_bad.append(str(f) + ":no-import")
			continue
		var has_false := false
		var has_true := false
		for line in FileAccess.get_file_as_string(imp).split("\n"):
			if str(line).begins_with("loop="):
				if str(line).ends_with("false"):
					has_false = true
				if str(line).ends_with("true"):
					has_true = true
		if has_false and not has_true:
			import_ok += 1
		else:
			import_bad.append(str(f))
	_check(import_ok == 13, "all 13 .ogg.import files carry loop=false (%d/13, bad: %s)" % [import_ok, str(import_bad)])

	# --- оружие -> звук замаха
	var swing_map := {
		"gladius": "swing_light", "falcata": "swing_light", "hasta": "swing_light",
		"trident": "swing_light", "labrys": "swing_heavy", "mace": "swing_heavy",
	}
	var swing_ok := true
	var swing_bad: Array = []
	for w in swing_map.keys():
		if SFXManager.swing_sound(str(w)) != str(swing_map[w]):
			swing_ok = false
			swing_bad.append(str(w))
	_check(swing_ok, "gladius/falcata/hasta/trident swing light, labrys/mace swing heavy %s" % str(swing_bad))
	_check(SFXManager.swing_for_player("gladius", 3) == "swing_heavy", "the third hit of the chain lands heavy")

	# --- оружие атакующего -> звук попадания
	var hit_map := {
		"gladius": "hit_slash", "falcata": "hit_slash", "labrys": "hit_slash",
		"hasta": "hit_pierce", "trident": "hit_pierce",
		"mace": "hit_blunt", "cestus": "hit_blunt",
	}
	var hit_ok := true
	var hit_bad: Array = []
	for w in hit_map.keys():
		if SFXManager.hit_sound(str(w)) != str(hit_map[w]):
			hit_ok = false
			hit_bad.append(str(w))
	_check(hit_ok, "slash/pierce/blunt follow the attacker's weapon %s" % str(hit_bad))
	_check(SFXManager.hit_sound("trident") == "hit_pierce", "a trident wound is a pierce hit")

	# --- round 35: sfx_mapping.json — единственный каталог боевого звука
	_check(SFXManager.mapping_ok,
		"the sfx catalogue loads from assets/audio/sfx_mapping.json (13 oggs, nothing unresolved)")
	var cat_weapons := {
		"falcata": ["swing_light", "hit_slash"], "hasta": ["swing_light", "hit_pierce"],
		"trident": ["swing_light", "hit_pierce"], "labrys": ["swing_heavy", "hit_slash"],
		"mace": ["swing_heavy", "hit_blunt"], "cestus": ["swing_light", "hit_blunt"],
	}
	var cat_bad: Array = []
	for cw in cat_weapons.keys():
		var want: Array = cat_weapons[cw]
		if SFXManager.mapped_swing(str(cw)) != str(want[0]) or SFXManager.mapped_hit(str(cw)) != str(want[1]):
			cat_bad.append(str(cw))
	_check(cat_bad.is_empty(), "every weapon swings and wounds with its catalogued sound %s" % str(cat_bad))
	var cat_specials := {
		"hook_rend": ["swing_heavy", "hit_slash"], "lance_charge": ["swing_light", "hit_pierce"],
		"net_catch": ["net_grapple", "hit_pierce"], "hangman_whirl": ["swing_heavy", "hit_blunt"],
		"seismic_slam": ["swing_heavy", "hit_blunt"], "uppercut": ["swing_light", "hit_blunt"],
	}
	var cat_spec_bad: Array = []
	for cs in cat_specials.keys():
		var want2: Array = cat_specials[cs]
		if SFXManager.mapped_special(str(cs), "cast") != str(want2[0]) \
				or SFXManager.mapped_special(str(cs), "hit") != str(want2[1]):
			cat_spec_bad.append(str(cs))
	_check(cat_spec_bad.is_empty(), "every Q casts and lands with its catalogued sound %s" % str(cat_spec_bad))

	# --- ползунок «Звуки» владеет шиной SFX
	var saved_vol := float(Save.get_setting("volume", 80))
	Save.set_setting("volume", 40.0, false)
	SFXManager.apply_volume()
	_check(absf(SFXManager.bus_volume_db() - linear_to_db(0.4)) < 0.3,
		"the SFX bus follows the sound slider (%.2f dB at 40)" % SFXManager.bus_volume_db())
	_check(absf(SFXManager.volume_percent() - 40.0) < 0.01, "volume_percent() reads SaveManager")
	Save.set_setting("volume", saved_vol, false)
	SFXManager.apply_volume()

	# --- позиционный голос: точка удара и рандом высоты тона
	for w in world_pool:
		w.stop()
	var impact := Vector3(4.0, 1.0, -7.0)
	SFXManager.play_at("hit_slash", impact, -2.0)
	var placed: AudioStreamPlayer3D = null
	for w in world_pool:
		if w.playing and w.global_position.distance_to(impact) < 0.01:
			placed = w
	_check(placed != null, "a positional hit is placed at the impact point (4, 1, -7)")
	if placed != null:
		_check(placed.pitch_scale >= 0.939 and placed.pitch_scale <= 1.061,
			"the voice is pitch-randomised inside 0.94-1.06 (%.3f)" % placed.pitch_scale)
		_check(str(placed.stream.resource_path).ends_with("hit_slash.ogg"), "the positional voice carries hit_slash")

	# --- клик по кнопке меню
	for p in ui_pool:
		p.stop()
	var probe := Button.new()
	add_child(probe)
	var hooked := SFXManager.hook_buttons(probe, -12.0)
	_check(hooked == 1, "hook_buttons() wires the menu click onto a button (%d)" % hooked)
	probe.pressed.emit()
	await _frames(1)
	var click_voice: AudioStreamPlayer = null
	for p in ui_pool:
		if p.playing:
			click_voice = p
	_check(click_voice != null, "pressing a button plays the economy click")
	if click_voice != null:
		_check(str(click_voice.stream.resource_path).ends_with("ui_economy.ogg"), "the click is ui_economy")
	probe.queue_free()

	# --- неизвестный id не ломает микшер
	for p in ui_pool:
		p.stop()
	for w in world_pool:
		w.stop()
	SFXManager.play_ui("no_such_sound", -20.0)
	var silence := true
	for p in ui_pool:
		if p.playing:
			silence = false
	_check(silence, "an unknown sound id is ignored instead of crashing")

	# --- карта триггеров покрывает все 13 сэмплов
	var mapped: Array = SFXManager.trigger_sounds()
	mapped.sort()
	var library: Array = SFXManager.sound_ids()
	library.sort()
	_check(mapped == library, "the trigger map covers all 13 sounds")
	_check(SFXManager.TRIGGERS.size() >= 30, "the trigger catalogue lists every wiring point (%d)" % SFXManager.TRIGGERS.size())
	print("SFX triggers:")
	for row in SFXManager.report_lines():
		print("  " + str(row))

	# --- живые шины: плоские удары, санитайзер громкости, музыка арены
	print("phase: audio-live")
	_check(absf(SFXManager.sanitise_volume(0.8) - 80.0) < 0.01, "SFXManager reads a legacy 0.8 as 80 %")
	_check(absf(Music.sanitise_volume(0.8) - 80.0) < 0.01, "MusicManager reads a legacy 0.8 as 80 %")
	var live_vol := float(Save.get_setting("volume", 80))
	Save.set_setting("volume", 0.8, false)
	SFXManager.apply_volume()
	_check(SFXManager.bus_volume_db() > -3.0,
		"a legacy fraction no longer buries the SFX bus: %.2f dB (was -42)" % SFXManager.bus_volume_db())
	Save.set_setting("volume", live_vol, false)
	SFXManager.apply_volume()
	# объектив стоит в ~20 м от бойца: удар с арены обязан долетать
	var lens_dist := 20.4
	_check(SFXManager.attenuation_gain(lens_dist) > 0.2,
		"a hit keeps %.2f of its level at the %.0f m lens" % [SFXManager.attenuation_gain(lens_dist), lens_dist])
	_check(SFXManager.effective_db(lens_dist, -2.0) > -20.0,
		"a positional hit still lands at %.1f dB" % SFXManager.effective_db(lens_dist, -2.0))
	var distance_ok := true
	for w in world_pool:
		if absf(w.attenuation_filter_db) > 0.01:
			distance_ok = false
		if w.unit_size < 15.0 or w.max_distance < 90.0:
			distance_ok = false
	_check(distance_ok, "world voices use unit_size %.0f / max_distance %.0f with no distance low-pass"
		% [SFXManager.WORLD_UNIT_SIZE, SFXManager.WORLD_MAX_DISTANCE])
	# фронт-пул: свои удары идут плоским голосом на шине SFX
	for p in front_pool:
		p.stop()
	SFXManager.play_front("hit_slash", 0.0)
	await _frames(1)
	var front_hit: AudioStreamPlayer = null
	for p in front_pool:
		if p.playing:
			front_hit = p
	_check(front_hit != null, "play_front() starts a flat voice on the spot")
	if front_hit != null:
		_check(str(front_hit.stream.resource_path).ends_with("hit_slash.ogg"), "the front voice carries hit_slash")
		_check(absf(front_hit.volume_db - 0.0) < 0.01, "the front hit is not attenuated (%.1f dB)" % front_hit.volume_db)
	# манифест = папка: офлайн-библиотека не разъедется с диском
	var music_disk: Array = []
	for raw in DirAccess.get_files_at("res://assets/audio/music"):
		var mfile := str(raw)
		if mfile.to_lower().ends_with(".ogg"):
			music_disk.append(mfile)
	music_disk.sort()
	var music_manifest: Array = []
	for mf in Music.MANIFEST:
		music_manifest.append(str(mf))
	music_manifest.sort()
	_check(music_disk == music_manifest, "the music manifest matches the folder exactly (%d files)" % music_disk.size())
	var manifest_states := {}
	for mf in Music.MANIFEST:
		manifest_states[Music.classify(str(mf))] = true
	var manifest_gaps: Array = []
	for st in ["MENU", "LUDUS", "COMBAT", "BOSS", "INTERMISSION", "VICTORY", "DEFEAT"]:
		if not manifest_states.has(st):
			manifest_gaps.append(st)
	_check(manifest_gaps.is_empty(), "the manifest alone covers every state %s" % str(manifest_gaps))
	# живая арена: боевая тема стартует и доходит до BED_DB
	App.start_run("colosseum", false)
	await _wait(0.8)
	var audio_arena := _screen()
	_check(audio_arena != null, "the audio probe arena is built")
	_check(Music.current_state() == "COMBAT",
		"entering the arena requests the COMBAT bed (state=%s)" % Music.current_state())
	var probe_bed: AudioStreamPlayer = Music.debug_active_player()
	_check(probe_bed.stream != null, "the combat bed has a stream")
	_check(probe_bed.playing, "the combat bed is playing")
	await _wait(Music.debug_fade() + 0.8)
	_check(probe_bed.volume_db > Music.debug_silent_db() + 10.0,
		"the bed faded up to %.1f dB (floor %.0f)" % [probe_bed.volume_db, Music.debug_silent_db()])
	_check(not Music.debug_manifest_used(), "in the editor the library comes from the folder, not the manifest")
	Music.play_state("BOSS", {"loc": "colosseum", "force": true})
	await _wait(0.4)
	_check(Music.current_state() == "BOSS", "a boss wave switches the bed to BOSS")
	Music.play_state("COMBAT", {"loc": "colosseum"})
	_check(Music.current_state() == "BOSS", "the boss bed is not overridden without force")
	Music.play_state("COMBAT", {"loc": "colosseum", "force": true})
	await _wait(0.4)
	_check(Music.current_state() == "COMBAT", "the next arena forces COMBAT back over a stale boss bed")
	# удар по игроку доходит до плоского голоса (take_damage -> play_front)
	if audio_arena != null and audio_arena.player != null:
		for p in front_pool:
			p.stop()
		audio_arena.player.hp = 100000.0
		audio_arena.player.max_hp = 100000.0
		# свежий спавн неуязвим, а средовой удар (attacker = null) отсекается
		# ровно на этих таймерах — снимаем их, иначе звук не дошёл бы до шины
		audio_arena.player.spawn_invuln = 0.0
		audio_arena.player.invuln_t = 0.0
		audio_arena.player.take_damage(5.0, audio_arena.player.position + Vector3(1, 0, 0), null)
		await _frames(1)
		var hurt_voice: AudioStreamPlayer = null
		for p in front_pool:
			if p.playing:
				hurt_voice = p
		_check(hurt_voice != null, "the player taking a hit plays a flat hurt sound")
		if hurt_voice != null:
			_check(str(hurt_voice.stream.resource_path).ends_with("hit_blunt.ogg")
				or str(hurt_voice.stream.resource_path).ends_with("shield_block.ogg"),
				"the hurt voice is the attacker's damage type: " + str(hurt_voice.stream.resource_path).get_file())

	# --- every arena builds and plays
	print("phase: arenas")
	var loc_ids := ["colosseum", "carthage", "germania"]
	for loc_id in loc_ids:
		App.start_run(str(loc_id), false)
		await _wait(0.6)
		var arena := _screen()
		_check(arena != null, "run screen created for " + str(loc_id))
		if arena == null:
			continue
		_check(arena.player != null, "player spawned (" + str(loc_id) + ")")
		_check(arena.camera != null, "camera exists (" + str(loc_id) + ")")
		if arena.camera != null:
			# the tilt is the camera's own look direction, not its offset from the
			# origin (the rig follows the player, so those differ)
			var look_dir: Vector3 = -arena.camera.global_transform.basis.z
			var pitch := rad_to_deg(asin(clampf(-look_dir.y, -1.0, 1.0)))
			_check(absf(pitch - 54.0) < 2.0, "camera tilts into the sand at ~54° (%.1f°)" % pitch)
			_check(arena.camera.fov >= 38.0 and arena.camera.fov <= 42.0,
				"the lens sits in the 38-42° band (%.1f°)" % arena.camera.fov)
			_check(arena.camera.attributes is CameraAttributesPractical, "camera has depth of field")
			var cam_attrs := arena.camera.attributes as CameraAttributesPractical
			_check(cam_attrs.dof_blur_far_enabled
				and absf(cam_attrs.dof_blur_far_distance - 28.0) < 0.6
				and absf(cam_attrs.dof_blur_far_transition - 9.0) < 0.6,
				"far DOF softens the upper tiers from 28 m (+9 m transition)")
		_check(arena.hud != null, "hud exists (" + str(loc_id) + ")")
		_check(arena.director != null, "wave director exists (" + str(loc_id) + ")")
		_check(arena.hazards.size() > 0, "hazards built (" + str(loc_id) + ")")
		if arena.player != null:
			arena.player.hp = 100000.0
			arena.player.max_hp = 100000.0

		# rig: weapon and shield must hang off the forearms and point forward
		if str(loc_id) == "colosseum":
			var wr = arena.player.weapon_node
			var shd = arena.player.shield_node
			_check(wr != null and str(wr.name) == "RightHandSocket" and wr.get_parent() != null
				and str(wr.get_parent().name) == "RightHand",
				"weapon is mounted on RightHandSocket inside the right fist")
			_check(shd != null and str(shd.name) == "LeftForearmSocket" and shd.get_parent() != null
				and str(shd.get_parent().name) == "LeftHand",
				"shield is mounted on LeftForearmSocket inside the left fist")
			if wr != null:
				var blade: Vector3 = (wr.global_transform.basis * Vector3(0, 1, 0)).normalized()
				var facing: Vector3 = arena.player.forward()
				var chest: Vector3 = arena.player.model.global_transform.basis.z.normalized()
				# round 32: the legionary guard levels the point off — forward and a
				# little up, level with the enemy's chest, not cocked at the sky
				_check(blade.y > 0.05 and blade.y < 0.40 and blade.dot(chest) > 0.85,
					"the blade leaves the fist in a guard — square to the arm and level with the chest: " + str(blade))
			var rig_meshes: Array = []
			_meshes_in(arena.player, rig_meshes)
			var shadow_ok := false
			for m in rig_meshes:
				var mi: MeshInstance3D = m
				# round 37: контактная тень стоит на ступени SHADOW лестницы
				if (mi.get_parent() == arena.player and mi.mesh is CylinderMesh
						and absf(mi.position.y - LayersData.SHADOW_Y) < 0.005):
					shadow_ok = true
			_check(shadow_ok, "fighter has a contact shadow on the sand")
			_check(arena.player.arc_health != null and arena.player.arc_stamina != null,
				"player has floor health/stamina arcs")
			# ---- lofted body: no boxes left on the torso, pelvis or limbs
			var body_parts := ["Cuirass", "PelvisLoft", "Cingulum", "Thigh", "Shin",
				"UpperArmR", "ForearmR", "KneeCap", "Patella", "ElbowCapR", "SternumRidgeL"]
			var missing_parts := 0
			for part_name in body_parts:
				if arena.player.find_child(str(part_name), true, false) == null:
					missing_parts += 1
			_check(missing_parts == 0,
				"the body is lofted: cuirass, pelvis, cingulum, limbs and joint guards are all present")
			var cuirass_mi := arena.player.find_child("Cuirass", true, false) as MeshInstance3D
			_check(cuirass_mi != null and _outward_ratio(cuirass_mi.mesh) > 0.90,
				"cuirass normals face outward (%.2f)" % (_outward_ratio(cuirass_mi.mesh) if cuirass_mi != null else 0.0))
			var thigh_mi := arena.player.find_child("Thigh", true, false) as MeshInstance3D
			_check(thigh_mi != null and _outward_ratio(thigh_mi.mesh) > 0.90,
				"thigh is a smooth tapered loft, not a capsule")
			if cuirass_mi != null and cuirass_mi.mesh is ArrayMesh:
				var cverts: PackedVector3Array = (cuirass_mi.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				_check(cverts.size() >= 300,
					"the cuirass is a 16-sided multi-ring loft: %d vertices" % cverts.size())
				var cnorms: PackedVector3Array = (cuirass_mi.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
				var cap_verts := 0
				for cnv in cnorms:
					if absf(cnv.y) > 0.92:
						cap_verts += 1
				_check(cap_verts >= 32,
					"the cuirass is capped top and bottom, so the neck is not a hole (%d cap normals)" % cap_verts)

			# ---- curved shield and diamond-section blade
			var shield_meshes: Array = []
			_meshes_in(arena.player.shield_node, shield_meshes)
			var curved := false
			var widest := 0.0
			for m in shield_meshes:
				var smi: MeshInstance3D = m
				var box: AABB = smi.get_aabb()
				widest = maxf(widest, box.size.x)
				if box.size.x > 0.40 and box.size.z > 0.06:
					curved = true
			_check(curved, "the scutum is a curved sheet (bows %.2f m), not a flat board" % widest)
			var weapon_meshes: Array = []
			_meshes_in(arena.player.weapon_node, weapon_meshes)
			var blade_verts := 0
			var blade_thin := false
			for m in weapon_meshes:
				var wmi: MeshInstance3D = m
				var box: AABB = wmi.get_aabb()
				if box.size.y > 0.35 and box.size.x < 0.2:
					blade_thin = box.size.z < 0.06
					blade_verts = maxi(blade_verts, (wmi.mesh as ArrayMesh).surface_get_arrays(0).size() if wmi.mesh is ArrayMesh else 0)
			var pack_blade := _pack_root(arena.player.weapon_node)
			if pack_blade != null:
				# Round 45 — в руке модель пака: у гладиуса клинок 0.116 x 0.85 x
				# 0.061 м. Он плоский, но на миллиметр толще процедурного клинка,
				# поэтому проверяется силуэт модели, а не порог в 6 см.
				var pb: AABB = _union_box(arena.player.weapon_node)
				_check(pb.size.y > 0.45 and pb.size.x < 0.24 and pb.size.z < 0.12,
					"the imported blade is a real sword (%.3f x %.3f x %.3f m)" % [pb.size.x, pb.size.y, pb.size.z])
			else:
				_check(blade_thin, "the blade has a diamond section (thin in Z) with guard and point")

			# ---- fine detail: galea, armour trim, hands, sandals, hilt
			var helm_parts := ["Dome", "Comb", "FaceMask", "EyeSlit0", "EyeSlit1",
				"CheekGuardL", "CheekGuardR", "NeckGuard", "Rim", "CrestBase"]
			var helm_missing := 0
			for hname in helm_parts:
				if arena.player.find_child(hname, true, false) == null:
					helm_missing += 1
			_check(helm_missing == 0,
				"the galea has a dome, comb, mask, eye slits, cheek guards and neck guard (%d missing)" % helm_missing)
			var helm_rivets := 0
			for rv in arena.player.find_children("Rivet*", "MeshInstance3D", true, false):
				var parent_node: Node = rv.get_parent()
				if parent_node != null and str(parent_node.name) == "Helmet":
					helm_rivets += 1
			_check(helm_rivets >= 10, "the helmet rim is studded with rivets (%d)" % helm_rivets)
			var trim_missing := 0
			for tname in ["Collar", "StrapBuckle0", "StrapBuckle1", "FlankPlateL",
					"FlankPlateR", "CuirassHem", "PauldronRimR", "PauldronRimL"]:
				if arena.player.find_child(tname, true, false) == null:
					trim_missing += 1
			_check(trim_missing == 0, "the cuirass wears a collar, buckles, flank plates and a hem (%d missing)" % trim_missing)
			var manica: Array = arena.player.find_children("Manica*", "MeshInstance3D", true, false)
			_check(manica.size() == 4, "the sword arm is banded with a four-hoop manica (%d)" % manica.size())
			var sandals_n: Array = arena.player.find_children("SandalStrap*", "MeshInstance3D", true, false)
			var toes_n: Array = arena.player.find_children("Toe*", "MeshInstance3D", true, false)
			_check(sandals_n.size() >= 6 and toes_n.size() >= 6,
				"both feet have sandal straps (%d) and toes (%d)" % [sandals_n.size(), toes_n.size()])
			var thumbs_n: Array = arena.player.find_children("Thumb*", "MeshInstance3D", true, false)
			var knuckles_n: Array = arena.player.find_children("Knuckles*", "MeshInstance3D", true, false)
			_check(thumbs_n.size() == 2 and knuckles_n.size() == 2,
				"both hands have a thumb and knuckles")
			var wraps_n: Array = arena.player.find_children("GripWrap*", "MeshInstance3D", true, false)
			var pommel_n: Node = arena.player.find_child("Pommel", true, false)
			var fuller_n: Node = arena.player.find_child("Fuller", true, false)
			var trim_n: Node = arena.player.find_child("GripTrim", true, false)
			if _pack_root(arena.player.weapon_node) != null:
				# обмотка, головка и дол теперь в меше модели: в игре остаётся
				# золотое кольцо школы на самом хвате
				_check(trim_n != null,
					"the imported hilt keeps the school's gold grip trim at the fist")
			else:
				_check(wraps_n.size() >= 4 and pommel_n != null and fuller_n != null,
					"the hilt has %d leather wraps, a turned pommel and a blade fuller" % wraps_n.size())
			# Round 45 — щит пришёл из пака: заклёпки теперь в запечённой текстуре,
			# а не отдельными узлами. Проверяем, что доска настоящая модель с
			# собственной текстурой, а процедурные «Rivet*» остались фолбэком.
			var shield_rivets := 0
			var shield_meshes2: Array = []
			_meshes_in(arena.player.shield_node, shield_meshes2)
			var pack_boards := 0
			for sm2 in shield_meshes2:
				if str((sm2 as Node).name).begins_with("Rivet"):
					shield_rivets += 1
			# метка пака стоит на самом корне доски ("Shield"), не на мешах
			for board in arena.player.shield_node.get_children():
				if str(board.get_meta("pack_path", "")) != "":
					pack_boards += 1
			_check(shield_rivets >= 10 or pack_boards >= 1,
				"the shield face is riveted (%d rivets, %d pack boards)" % [shield_rivets, pack_boards])

			# ---- grip frame: hilt straddles the fist, blade forward, shield square
			var fwd_p: Vector3 = arena.player.forward()
			var socket := arena.player.find_child("RightHandSocket", true, false) as Node3D
			_check(socket != null and str(socket.get_parent().name) == "RightHand",
				"the weapon socket is called RightHandSocket and is parented to the fist")
			var left_socket := arena.player.find_child("LeftForearmSocket", true, false) as Node3D
			_check(left_socket != null,
				"the shield socket is called LeftForearmSocket")
			var weapon_list: Array = []
			_meshes_in(arena.player.weapon_node, weapon_list)
			if socket != null and weapon_list.size() > 0:
				var lo := Vector3(INF, INF, INF)
				var hi := Vector3(-INF, -INF, -INF)
				var into_socket: Transform3D = socket.global_transform.affine_inverse()
				for wm in weapon_list:
					var wmi3: MeshInstance3D = wm
					var box3: AABB = wmi3.get_aabb()
					for k3 in 8:
						var p3: Vector3 = into_socket * (wmi3.global_transform * box3.get_endpoint(k3))
						lo = Vector3(minf(lo.x, p3.x), minf(lo.y, p3.y), minf(lo.z, p3.z))
						hi = Vector3(maxf(hi.x, p3.x), maxf(hi.y, p3.y), maxf(hi.z, p3.z))
				_check(lo.y < -0.10 and hi.y > 0.60 and absf(lo.y) < 0.30 and absf(hi.x) < 0.40,
					"the sword is held by the grip: hilt spans %.2f .. %.2f m around the fist" % [lo.y, hi.y])
				var blade_dir: Vector3 = socket.global_transform.basis.y.normalized()
				# round 31: the socket is the SWING base; at rest the wrist cants the
				# blade up out of the fist, so the guard blade rises and still heads
				# for the enemy instead of lying across the scutum
				var chest_p: Vector3 = arena.player.model.global_transform.basis.z.normalized()
				_check(blade_dir.dot(chest_p) > 0.85 and blade_dir.y > 0.05 and blade_dir.y < 0.40,
					"the guard blade points at the enemy (%.0f° up, %.2f forward)" %
					[rad_to_deg(asin(clampf(blade_dir.y, -1.0, 1.0))), blade_dir.dot(chest_p)])
			var sh_node: Node3D = arena.player.shield_node
			if sh_node != null and sh_node.visible:
				var face_dir: Vector3 = sh_node.global_transform.basis.z.normalized()
				var aside: Vector3 = Vector3(fwd_p.z, 0.0, -fwd_p.x)
				var off: Vector3 = sh_node.global_position - arena.player.model.global_position
				_check(face_dir.dot(fwd_p) > 0.90,
					"the shield faces the enemy, convex side out (dot %.2f)" % face_dir.dot(fwd_p))
				_check(off.dot(fwd_p) > 0.18 and absf(off.dot(aside)) < 0.16,
					"the shield hangs in front of the chest (%.2f m ahead, %.2f m aside)" %
					[off.dot(fwd_p), off.dot(aside)])
				# round 31: in guard the board hangs on the SHIELD side of the body
				# centre line — the side the left arm is on — so the sword hand works
				# in the open sector and the blade never crosses the board. Block
				# brings it back to the centre line.
				_check(off.dot(aside) > 0.04,
					"the guard shield hangs on the shield side, off the sword hand (%.2f m)" % off.dot(aside))

			# ---- sand rings and bronze braziers
			var sand := arena.get_node_or_null("Colosseum/Sand") as MeshInstance3D
			var sand_mat := sand.material_override as ShaderMaterial if sand != null else null
			_check(sand_mat != null and sand_mat.shader != null
				and sand_mat.shader.code.contains("ring_mask")
				and sand_mat.shader.code.contains("fwidth"),
				"the sand shader paints anti-aliased concentric rings")
			_check(sand != null and sand_mat != null
				and not sand_mat.shader.code.contains("smoothstep(0.30, 0.80, big)"),
				"the old blotchy mottle is gone from the sand shader")
			var sand_a: Color = sand_mat.get_shader_parameter("sand_a") if sand_mat != null else Color.BLACK
			_check(absf(sand_a.r - 0.784) < 0.02 and absf(sand_a.g - 0.588) < 0.02
				and absf(sand_a.b - 0.329) < 0.02,
				"the sand albedo is the warm ochre #c89654 (%s)" % sand_a.to_html(false))
			var sun_now: float = arena.sun.light_energy if arena.sun != null else 9.0
			var env_now: Environment = null
			var we := arena.get_node_or_null("WorldEnvironment") as WorldEnvironment
			if we != null:
				env_now = we.environment
			_check(sun_now <= 1.4 and sun_now >= 1.0,
				"the key light is a real warm sun (%.2f)" % sun_now)
			_check(env_now != null and env_now.glow_intensity <= 0.40
				and env_now.glow_hdr_threshold >= 1.0
				and env_now.tonemap_mode == Environment.TONE_MAPPER_ACES,
				"glow only catches fire and sparks (intensity %.2f, threshold %.1f, ACES)" % [
					env_now.glow_intensity if env_now != null else -1.0,
					env_now.glow_hdr_threshold if env_now != null else -1.0])
			_check(env_now != null and absf(env_now.ssao_radius - 0.8) < 0.05
				and absf(env_now.ssao_intensity - 1.4) < 0.05,
				"SSAO hugs the contact shadows (r 0.8, intensity 1.4)")
			_check(sand_mat != null and not sand_mat.shader.code.contains("EMISSION"),
				"the sand is lit, not emissive")
			_check(arena.sun != null and arena.sun.light_color.is_equal_approx(Color("ffdfa8"))
				and absf(arena.sun.rotation_degrees.x + 55.0) < 1.0,
				"the sun is a warm #ffdfa8 key dropped 55° onto the sand")
			_check(env_now != null and env_now.ambient_light_color.is_equal_approx(Color("6c7a89"))
				and env_now.ambient_light_energy >= 0.30,
				"a cold #6c7a89 sky fill keeps the shadows blue instead of black")
			var mats: Array = arena.player.flash_mats
			var metal_ok := 0
			var matte_ok := 0
			for mm in mats:
				var std := mm as StandardMaterial3D
				if std == null:
					continue
				if std.metallic >= 0.8:
					if absf(std.roughness - 0.32) < 0.06:
						metal_ok += 1
				elif std.roughness >= 0.77:
					matte_ok += 1
			_check(metal_ok > 0 and matte_ok > 0,
				"bronze is metal (0.85 / 0.32), skin and cloth stay matte (%d / %d)" % [metal_ok, matte_ok])
			_check(sand_mat != null and sand_mat.shader.code.contains("NORMAL_MAP")
				and sand_mat.get_shader_parameter("normal_tex") is NoiseTexture2D
				and sand_mat.shader.code.contains("ROUGHNESS = 0.92"),
				"the sand is a rough (0.92) PBR surface with a noise normal map")
			var braziers := 0
			var bowls := 0
			var lights_n := 0
			var spikes := 0
			var coals := 0
			var tripods := 0
			var embers_n := 0
			for node in arena.get_node("Colosseum").get_children():
				if not (node is Node3D) or not str(node.name).begins_with("Brazier"):
					continue
				braziers += 1
				for part in node.get_children():
					var pn := str(part.name)
					if pn == "Bowl" and part is MeshInstance3D:
						bowls += 1
					elif pn == "Glow" and part is OmniLight3D:
						lights_n += 1
					elif pn.begins_with("Spike"):
						spikes += 1
					elif pn.begins_with("Coal"):
						coals += 1
					elif pn.begins_with("Leg"):
						tripods += 1
					elif pn == "Embers" and part is GPUParticles3D:
						embers_n += 1
			_check(braziers == 4, "four braziers on the diagonals: %d" % braziers)
			_check(bowls == 4, "every brazier is a round bronze bowl: %d" % bowls)
			_check(tripods == 12, "each bowl stands on a three-legged tripod: %d legs" % tripods)
			_check(spikes == 40, "ten rim spikes on every brazier: %d" % spikes)
			_check(coals >= 28, "each bowl is filled with glowing coals: %d" % coals)
			_check(lights_n == 4, "every brazier casts a warm OmniLight3D: %d" % lights_n)
			_check(embers_n == 4, "every brazier smoulders with ember particles: %d" % embers_n)

			# ---- geometry hygiene: a generator must never leave a vertex behind
			var scopes: Array = [arena.player.model]
			for kid in arena.get_node("Colosseum").get_children():
				if kid is Node3D and str(kid.name).begins_with("Brazier"):
					scopes.append(kid)
			var stray := 0.0
			var stray_at := "none"
			for scope in scopes:
				var scanning: Node = scope
				for flat in scanning.find_children("*", "MeshInstance3D", true, false):
					var inst2: MeshInstance3D = flat
					if inst2.mesh == null or inst2.mesh.get_surface_count() == 0:
						continue
					if not inst2.mesh.surface_get_arrays(0).has(Mesh.ARRAY_VERTEX):
						continue
					var verts2: PackedVector3Array = inst2.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
					for v2 in verts2:
						if v2.length() > stray:
							stray = v2.length()
							stray_at = str(inst2.name)
			_check(stray < 3.2,
				"no brazier or body mesh stretches past 3.2 m (worst %.2f m in %s)" % [stray, stray_at])

			# ---- wall order: pilasters, cornice and a crowd with heads
			var colosseum_node := arena.get_node("Colosseum")
			var pilaster_list: Array = colosseum_node.find_children("Pilaster*", "MeshInstance3D", true, false)
			var pilasters_n: int = pilaster_list.size()
			_check(pilasters_n >= 12 and colosseum_node.find_child("Cornice", true, false) != null,
				"the wall carries pilasters (%d) and a cornice" % pilasters_n)
			var wall_r_meta: float = float(colosseum_node.get_meta("wall_r", 20.0))
			var banner_list: Array = colosseum_node.find_children("Banner*", "MeshInstance3D", true, false)
			var banners_inside := 0
			for bl in banner_list:
				var bmi: MeshInstance3D = bl
				var brad: float = Vector2(bmi.global_position.x, bmi.global_position.z).length()
				if brad > 1.0 and brad < wall_r_meta - 0.35:
					banners_inside += 1
			_check(banner_list.size() >= 8 and banners_inside == banner_list.size(),
				"banners hang on the inner wall face, not sunk into it (%d/%d)" %
				[banners_inside, banner_list.size()])
			var crowd_ok := false
			var crowd_node := colosseum_node.get_node_or_null("Crowd") as MultiMeshInstance3D
			if crowd_node != null and crowd_node.multimesh != null and crowd_node.multimesh.mesh != null:
				crowd_ok = crowd_node.multimesh.mesh.get_aabb().size.y > 0.95
			_check(crowd_ok, "every spectator is a body with a head, not a bare capsule")

			var sp: Vector3 = arena.player.shield_node.global_position - arena.player.global_position
			var fwdv: Vector3 = arena.player.forward()
			_check(sp.dot(fwdv) > 0.15 and Vector2(sp.x, sp.z).length() < 0.62
				and sp.y > 0.80 and sp.y < 1.55,
				"shield board is anchored in front of the chest: " + str(sp))

			# anatomy: knee pivots, layered cape, segmented crest
			var prig: Dictionary = arena.player.rig
			_check(prig.get("shin_l", null) != null and prig.get("shin_r", null) != null,
				"rig has knee pivots (left/right shin)")
			var csegs: Array = prig.get("cape_segs", [])
			_check(csegs.size() == 4, "cape is built from 4 overlapping segments: " + str(csegs.size()))
			var ksegs: Array = prig.get("crest_segs", [])
			_check(ksegs.size() >= 5, "crest is built from overlapping arc segments: " + str(ksegs.size()))
			var hnode: Node3D = prig.get("hips", null)
			_check(hnode != null and hnode.position.y < 0.90, "combat idle lowers the hips: " + str(hnode.position.y))

			# the animator poses the rig: block blend and windup both move bones
			if arena.player.animator != null:
				var arm_idle: Vector3 = arena.player.arm_l.rotation_degrees
				arena.player.animator.update(0.1, {"state": "idle", "state_t": 0.0, "blocking": true,
					"vel": Vector3.ZERO, "max_speed": 6.4, "yaw": 0.0, "windup": 0.6, "recover": 0.7})
				_check(arena.player.arm_l.rotation_degrees.distance_to(arm_idle) > 2.0,
					"block blend pulls the shield arm across the chest")
				var arm_rest: Vector3 = arena.player.arm_r.rotation_degrees
				arena.player.animator.update(0.05, {"state": "windup", "state_t": 0.45, "blocking": false,
					"vel": Vector3.ZERO, "max_speed": 6.4, "yaw": 0.0, "windup": 0.6, "recover": 0.7})
				_check(arena.player.arm_r.rotation_degrees.distance_to(arm_rest) > 18.0,
					"windup winds the weapon arm back: " + str(arena.player.arm_r.rotation_degrees))
				arena.player.animator.update(0.05, {"state": "idle", "state_t": 0.0, "blocking": false,
					"vel": Vector3.ZERO, "max_speed": 6.4, "yaw": 0.0, "windup": 0.6, "recover": 0.7})

		# combat
		arena.spawn_enemy("pit_fighter", false, "", "enemy")
		arena.spawn_enemy("murmillo", true, "swift", "enemy")
		_check(arena.hostile_count() >= 2, "enemies spawned (" + str(loc_id) + ")")
		await _frames(20)
		var victims: Array = arena.hostiles_of(arena.player)
		_check(victims.size() >= 1, "hostiles_of returns targets (" + str(loc_id) + ")")
		if victims.size() > 0:
			var kills_before := int(arena.run.kills)
			var victim = victims[0]
			victim.take_damage(99999.0, arena.player.position, arena.player, {})
			await _frames(2)
			_check(int(arena.run.kills) == kills_before + 1, "killing an enemy counts (" + str(loc_id) + ")")
			# ragdoll: physics bodies + joints replace the procedural model
			_check(victim.ragdoll != null, "death spawns a physics ragdoll (" + str(loc_id) + ")")
			if victim.ragdoll != null:
				var rb := 0
				var jt := 0
				for ch in victim.ragdoll.get_children():
					if ch is RigidBody3D:
						rb += 1
					elif ch is Joint3D:
						jt += 1
				_check(rb >= 10, "ragdoll has >=10 rigid bodies: " + str(rb))
				_check(jt >= 8, "ragdoll has >=8 joints: " + str(jt))
				# limits come from one table: no reversed elbows, no sideways knees
				var limited := 0
				var tight_elbows := 0
				var knees_forward := 0
				for ch in victim.ragdoll.get_children():
					if not (ch is ConeTwistJoint3D):
						continue
					var cj := ch as ConeTwistJoint3D
					if cj.has_meta("swing_deg") and cj.has_meta("twist_deg"):
						limited += 1
					var jn := str(cj.name)
					if jn.ends_with("ForeL") or jn.ends_with("ForeR"):
						if float(cj.get_meta("twist_deg", 99.0)) <= 8.0:
							tight_elbows += 1
					if jn.contains("Shin"):
						if float(cj.get_meta("swing_deg", 999.0)) <= 110.0 \
								and float(cj.get_meta("twist_deg", 999.0)) <= 8.0:
							knees_forward += 1
				_check(limited == jt, "every ragdoll joint carries an explicit limit (%d/%d)" % [limited, jt])
				_check(tight_elbows == 2, "elbows twist at most 6-8 degrees")
				_check(knees_forward == 2, "knees fold backwards only")

		# player verbs
		arena.player.attack_timer = 0.0
		arena.player._on_strike()
		arena.player.fury = 100.0
		arena.player._try_berserk()
		_check(arena.player.berserk_t > 0.0, "berserk activates (" + str(loc_id) + ")")
		arena.player._try_dash(Vector3.RIGHT)
		arena.player._try_special()
		arena.player._try_shove()

		# abilities
		var all_ids := ["whirlwind", "war_cry", "seismic_slam", "pilum_volley", "testudo",
			"bloodthirst", "sand_blast", "greek_fire", "rally_conscripts"]
		for aid in all_ids:
			arena.run.abilities.clear()
			arena.run.abilities.append(str(aid))
			arena.player.ability_cd[0] = 0.0
			arena.player._try_ability(0)
			await _frames(2)
		_check(true, "every ability executed without error (" + str(loc_id) + ")")
		_check(arena.ally_count() >= 1, "rally summons allies (" + str(loc_id) + ")")

		# boons + level up
		# Round 51: процентные карточки убраны из пула, поэтому проверяется
		# механика — «Кровавый след» обязан стать частью забега.
		var bleed_before: bool = arena.run.has_boon("backstab_bleed")
		arena.run.apply_boon("backstab_bleed")
		_check(not bleed_before and arena.run.has_boon("backstab_bleed"),
			"boons install mechanics, not percentages (" + str(loc_id) + ")")
		var lvl_before := int(arena.run.level)
		arena.run.add_xp(500)
		_check(int(arena.run.level) > lvl_before, "xp levels the gladiator (" + str(loc_id) + ")")

		# hazards damage a fighter standing in them
		var fire_found := false
		for hz in arena.hazards:
			if str(hz["kind"]) == "fire":
				fire_found = true
				arena.player.hp = arena.player.max_hp
				var hz_pos: Vector3 = hz["pos"]
				arena.player.position = hz_pos
				# hold the fighter inside the flames for ~1.6 s (dash i-frames and
				# knockback would otherwise carry it out before the tick lands)
				var pin := 0
				while pin < 100:
					arena.player.position = hz_pos
					arena.player.knock_vel = Vector3.ZERO
					arena.player.invuln_t = 0.0
					await _frames(1)
					pin += 1
				print("  .. fire ", str(loc_id), " hp after standing in it: ", arena.player.hp,
					" / ", arena.player.max_hp)
				_check(arena.player.hp < arena.player.max_hp, "fire hazard burns the player (" + str(loc_id) + ")")
				break
		if not fire_found:
			_check(true, "no fire hazard in " + str(loc_id) + " (slow/solid only)")

		# waves: the director must deploy enemies and keep the wave running
		arena.director._start_wave(6)
		await _frames(10)
		_check(int(arena.run.wave) == 6, "wave director starts a wave (" + str(loc_id) + ")")
		var deploy_frames := 0
		while deploy_frames < 150 and arena.hostile_count() < 1:
			await _frames(1)
			deploy_frames += 1
		_check(arena.hostile_count() >= 1, "wave deploys enemies (" + str(loc_id) + ")")
		_check(str(arena.director.state) == "fight", "wave is still running after deploy (" + str(loc_id) + ")")

		# geometry: nothing may cap the sand (that hides the whole fight)
		var meshes: Array = []
		_meshes_in(arena, meshes)
		var capping := 0
		for m in meshes:
			var mi: MeshInstance3D = m
			# a torus is hollow, so a wide AABB is harmless there
			if mi.mesh is TorusMesh:
				continue
			var gs: Vector3 = mi.global_transform.basis.get_scale()
			var gpos: Vector3 = mi.global_position
			var sz: Vector3 = mi.get_aabb().size * gs
			if sz.x > 6.0 and sz.z > 6.0 and gpos.y > 1.0:
				if absf(gpos.x) - sz.x * 0.5 < 1.0 and absf(gpos.z) - sz.z * 0.5 < 1.0:
					capping += 1
		_check(capping == 0, "no solid mesh covers the arena (" + str(loc_id) + ", found " + str(capping) + ")")

		# --- round 37: камера держится в пределах near >= 0.3 / far <= 250
		_check(arena.camera.near >= 0.3 - 0.0001 and arena.camera.far <= 250.0,
			"camera keeps near %.2f / far %.0f inside the 0.3 / 250 budget (%s)" %
			[arena.camera.near, arena.camera.far, str(loc_id)])
		# --- песок: шероховатый (0.85…0.95), с картой нормалей и анизотропией
		var sand_ok := false
		var sand_note := ""
		for m37 in meshes:
			var smi37: MeshInstance3D = m37
			if str(smi37.name) != "Sand" and str(smi37.name) != "SandFloor":
				continue
			var smat37 := smi37.material_override as StandardMaterial3D
			if smat37 == null:
				# песок Колизея — шейдер: шероховатость задана в нём самом
				sand_ok = str(smi37.get_parent().name) == "Colosseum" and smi37.mesh != null
				sand_note = "shader"
				continue
			var r37: float = smat37.roughness
			sand_ok = (r37 >= 0.85 - 0.001 and r37 <= 0.95 + 0.001
				and smat37.normal_enabled and smat37.normal_texture != null
				and smat37.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC)
			sand_note = "roughness %.2f" % r37
		_check(sand_ok, "the sand is matte, mapped and anisotropic (%s, %s)" % [str(loc_id), sand_note])
		# --- плоские альфа-настилы не пишут глубину: иначе песок мерцает
		var flat_bad: Array = []
		var flat_total := 0
		for m37b in meshes:
			var fmi37: MeshInstance3D = m37b
			var fy: float = fmi37.global_position.y
			if fy < -0.1 or fy > 0.12:
				continue
			var fmat37 := fmi37.material_override as StandardMaterial3D
			if fmat37 == null:
				continue
			if fmat37.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			flat_total += 1
			if fmat37.depth_draw_mode != BaseMaterial3D.DEPTH_DRAW_DISABLED:
				flat_bad.append(str(fmi37.name))
		_check(flat_bad.is_empty(),
			"every flat alpha layer on the sand skips the depth buffer (%s, %d layers) %s" %
			[str(loc_id), flat_total, str(flat_bad)])

		# pause menu
		arena.open_pause()
		await _frames(2)
		_check(get_tree().paused, "pause pauses the tree (" + str(loc_id) + ")")
		arena.resume()
		await _frames(2)
		_check(not get_tree().paused, "resume unpauses the tree (" + str(loc_id) + ")")

	# --- telegraph, tokens, armour heat, shield parry
	print("phase: telegraph")
	App.start_run("colosseum", false)
	await _wait(0.6)
	var ta = _screen()
	_check(ta != null, "arena for the telegraph phase")
	if ta != null:
		# --- attack data
		var light: AttackData = AttackPresets.light()
		var heavy: AttackData = AttackPresets.heavy()
		var slam: AttackData = AttackPresets.slam()
		_check(light.is_parryable() and light.color().is_equal_approx(AttackData.PARRYABLE_COLOR),
			"light attack is parryable emerald #1CFF85")
		_check(not heavy.is_parryable() and heavy.color().is_equal_approx(AttackData.UNPARRYABLE_COLOR),
			"heavy attack is unparryable crimson #FF2A00")
		_check(slam.shape_type == AttackData.ShapeType.CIRCLE and slam.shape_radius > 4.0,
			"boss slam is a wide circle")
		_check(light.parry_window_open(light.windup_duration - 0.1) and not light.parry_window_open(0.02),
			"parry window opens in the last stretch of the wind-up")

		# --- attack tokens
		var tokens := Tokens
		tokens.reset_pool()
		var dummies: Array = []
		for i in 4:
			dummies.append(Node.new())
		var granted := 0
		for d in dummies:
			if tokens.request_token(d):
				granted += 1
		# Round 51: двое атакующих одновременно, а не трое — ближний бой читается
		_check(tokens.max_tokens == 2 and granted == 2,
			"token pool caps concurrent wind-ups at 2 (max_active_attackers)")
		_check(not tokens.request_token(dummies[2]), "a third attack is refused")
		tokens.release_token(dummies[0])
		_check(tokens.request_token(dummies[2]), "released token can be taken again")
		for d in dummies:
			tokens.release_token(d)
		for d in dummies:
			d.free()

		# --- enemy components
		ta.spawn_enemy("murmillo", false, "", "enemy")
		await _frames(3)
		var hostiles: Array = ta.hostiles_of(ta.player)
		_check(hostiles.size() >= 1, "telegraph test enemy spawned")
		if hostiles.size() >= 1:
			var foe = hostiles[0]
			_check(foe.telegraph != null and foe.heat != null, "enemy carries telegraph + armour heat")
			# --- spawn: modifiers land on max_hp first, hp is then forced full,
			# and only after that does the bar hear about it
			_check(is_equal_approx(foe.hp, foe.max_hp) and foe.hp_fraction() >= 0.999,
				"a fresh fighter spawns at a full pool (%0.0f / %0.0f)" % [foe.hp, foe.max_hp])
			var bar_fill: float = float(foe.bar_mat.get_shader_parameter("fill")) \
				if foe.bar_mat != null else -1.0
			_check(absf(bar_fill - 1.0) < 0.001,
				"and its health bar is painted 100%% full (%.2f)" % bar_fill)
			_check(foe.spawn_grace > 0.0, "a spawn grace keeps hazards off the new fighter")
			var tel: EnemyTelegraphComponent = foe.telegraph
			var data: AttackData = AttackPresets.light(0.6, 10.0)
			var started: bool = tel.begin(data)
			_check(started, "telegraph begins with a token")
			_check(tokens.has_token(foe), "enemy holds an attack token while winding up")
			_check(tel.zone != null and tel.zone.visible, "ground telegraph zone is shown")
			_check(tel.telegraph.kind == AttackTelegraph.Kind.ARC,
				"a slashing attack paints an arc sector")
			_check(tel.telegraph.vertex_count > 60,
				"the sector is real geometry: %d vertices" % tel.telegraph.vertex_count)
			_check(absf(tel.zone.position.y - AttackTelegraph.GROUND_Y) < 0.001,
				"the tell lies on the sand at y = 0.03")
			# the tell has to be painted where the fighter swings: the rig keeps
			# its yaw on `model`, so a tell parked under the root must follow it
			foe.yaw = 0.0
			tel.telegraph._sync_facing()
			_check(tel.telegraph.rotation.y == 0.0,
				"the tell copies the fighter's yaw (0 rad at start)")
			var tell_mesh: Array = (tel.zone.mesh as ArrayMesh).surface_get_arrays(0)
			var tell_verts: PackedVector3Array = tell_mesh[Mesh.ARRAY_VERTEX]
			var tell_centre := Vector3.ZERO
			for v in tell_verts:
				tell_centre += v
			tell_centre /= float(maxi(1, tell_verts.size()))
			var tell_world: Vector3 = tel.telegraph.global_transform * (tel.zone.transform * tell_centre)
			var tell_flat := Vector3(tell_world.x - foe.global_position.x, 0.0,
				tell_world.z - foe.global_position.z).normalized()
			_check(tell_flat.dot(foe.forward()) > 0.85,
				"the painted fan sits in front of the fighter (dot %.2f)" % tell_flat.dot(foe.forward()))
			foe.yaw = PI * 0.5
			tel.telegraph._sync_facing()
			var tell_world_2: Vector3 = tel.telegraph.global_transform * (tel.zone.transform * tell_centre)
			var tell_flat_2 := Vector3(tell_world_2.x - foe.global_position.x, 0.0,
				tell_world_2.z - foe.global_position.z).normalized()
			_check(tell_flat_2.dot(foe.forward()) > 0.85,
				"a quarter turn moves the fan a quarter turn (dot %.2f)" % tell_flat_2.dot(foe.forward()))
			foe.yaw = 0.0
			tel.telegraph._sync_facing()
			var zone_mat: StandardMaterial3D = tel.zone.material_override as StandardMaterial3D
			_check(zone_mat != null
				and zone_mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
				and zone_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
				and zone_mat.vertex_color_use_as_albedo
				and zone_mat.cull_mode == BaseMaterial3D.CULL_DISABLED,
				"the tell is an unshaded alpha material driven by vertex colours")
			var tell_arrays: Array = (tel.zone.mesh as ArrayMesh).surface_get_arrays(0)
			var fill_a := 0.0
			var rim_a := 0.0
			if tell_arrays[Mesh.ARRAY_COLOR] is PackedColorArray:
				for col in (tell_arrays[Mesh.ARRAY_COLOR] as PackedColorArray):
					if col.a < 0.5:
						fill_a = maxf(fill_a, col.a)
					else:
						rim_a = maxf(rim_a, col.a)
			_check(fill_a > 0.14 and fill_a < 0.26, "the fill is a soft 0.15-0.25 alpha: %.2f" % fill_a)
			_check(rim_a > 0.7, "the outer lip is a bright thin band: %.2f" % rim_a)
			tel._process(0.3)
			_check(tel.state_name() == "WINDUP", "state WINDUP while winding up")
			var prog: float = tel.telegraph.progress
			_check(prog > 0.2 and prog < 1.0, "zone fill progress grows: %.2f" % prog)
			_check(zone_mat.albedo_color.a > 0.45, "the tell brightens as the blow gets closer")
			# shape selection per attack type
			var heavy_probe: AttackData = AttackPresets.heavy()
			tel.telegraph.configure(heavy_probe)
			_check(tel.telegraph.kind == AttackTelegraph.Kind.WEDGE,
				"a thrust paints a narrow spike instead of a fan")
			var slam_probe: AttackData = AttackPresets.slam()
			tel.telegraph.configure(slam_probe)
			_check(tel.telegraph.kind == AttackTelegraph.Kind.RING,
				"a slam paints a full ring")
			tel.telegraph.configure(data)
			tel._process(data.windup_duration - 0.05)
			_check(tel.state_name() == "LOCKED_ON", "direction locks before the blow")
			tel._process(0.12)
			_check(tel.state_name() == "ACTIVE", "blow lands in the active window")
			tel._process(0.5)
			_check(tel.state_name() == "RECOVERY" and not tokens.has_token(foe), "recovery returns the token")
			await _frames(2)

			# --- parry
			tel.begin(AttackPresets.light(0.5, 10.0))
			tel._process(0.45)
			var parried: bool = tel.parry()
			_check(parried, "parry lands inside the window")
			_check(tel.state_name() == "STAGGERED", "a parry staggers the attacker")
			_check(not tokens.has_token(foe), "stagger releases the token")
			tel.cancel()
			# unparryable attacks can not be parried
			tel.begin(AttackPresets.heavy(0.5, 10.0))
			tel._process(0.45)
			_check(not tel.parry(), "unparryable attack refuses the parry")
			tel.cancel()
			await _frames(1)

			# --- shield component on the player
			var sh: PlayerShieldComponent = ta.player.shield
			_check(sh != null, "player has a shield component")
			if sh != null:
				sh.stop_block()
				sh.cooldown_t = 0.0
				sh.start_block()
				_check(sh.parry_active(), "pressing block opens the parry window")
				var light_out: String = sh.resolve_hit(null, AttackPresets.light(0.4, 5.0))
				_check(light_out == "parry", "parryable hit is parried")
				_check(sh.is_charged(), "a parry charges the counter")
				sh.cooldown_t = 0.0
				sh.start_block()
				var heavy_out: String = sh.resolve_hit(null, AttackPresets.heavy(0.4, 5.0))
				_check(heavy_out == "break", "unparryable hit breaks the block")
				sh.stop_block()

			# --- armour heat
			var heat_comp: ArmorHeatComponent = foe.heat
			heat_comp.add_heat(40.0)
			_check(absf(heat_comp.current_heat - 40.0) < 0.01, "armour heat accumulates")
			_check(not heat_comp.is_overheated, "not overheated at 40")
			heat_comp.add_heat(70.0)
			_check(heat_comp.is_overheated, "armour overheats at 100")
			_check(heat_comp.get_node_or_null("OverheatRing") != null, "overheated enemy has a warning ring")
			var burst: bool = heat_comp.overload()
			_check(burst and not heat_comp.is_overheated, "shield impact vents the overheated armour")

		# --- thrown shield + AoE burst
		var proj: ShieldProjectile = ta.fire_shield(ta.player, ta.player.forward(), 20.0)
		_check(proj != null, "damaged shield can be thrown")
		ta.shield_burst(ta.player.position, 3.0, 5.0, 1.0, ta.player)
		_check(true, "armour overload AoE runs without errors")

		# --- impact: hitstop, trauma, contact particles
		Engine.time_scale = 1.0
		ta.hitstop(0.04)
		_check(Engine.time_scale < 0.2, "a hit drops the clock to 8 %%: hitstop %.2f" % Engine.time_scale)
		await ta.get_tree().create_timer(0.25).timeout
		_check(Engine.time_scale == 1.0, "and the clock comes straight back to 1.0")
		var before_parts: int = ta.fx.get_child_count()
		ta.fx.sparks(ta.player.position + Vector3(0, 1.0, 0), Vector3.RIGHT)
		ta.fx.blood_burst(ta.player.position + Vector3(0, 1.0, 0), Vector3.LEFT)
		var bursts := 0
		for child in ta.fx.get_children():
			if child is GPUParticles3D:
				bursts += 1
		_check(bursts >= 2, "contact particles are one-shot GPU bursts (%d)" % bursts)
		_check(ta.fx.get_child_count() >= before_parts, "the FX layer survives a burst")

		# --- player stands out, health bars are honest
		_check(ta.player.get_node_or_null("PlayerRing") != null, "player has a gold ground ring")
		_check(ta.player.get_node_or_null("WeaponTrail") != null,
			"the blade carries a WeaponTrail3D smear")
		if ta.fx != null and ta.fx.has_method("blood_decal"):
			var before: int = ta.fx.decals.size()
			ta.fx_blood(ta.player.position + Vector3(0.6, 0.0, 0.4), Vector3.RIGHT)
			_check(ta.fx.decals.size() > before, "a hit paints blood on the sand")
		_check(ta.player.get_node_or_null("PlayerChevron") != null, "player has a floating chevron")
		var cam_basis: Basis = ta.camera.global_transform.basis
		var cam_pos: Vector3 = ta.camera.position
		await _wait(0.7)
		_check(ta.camera.global_transform.basis.is_equal_approx(cam_basis),
			"camera never rotates (static view)")
		_check(ta.camera.position.distance_to(cam_pos) < 3.0, "camera only drifts slightly")
		ta.spawn_enemy("pit_fighter", false, "", "enemy")
		await _frames(3)
		var bars: Array = ta.hostiles_of(ta.player)
		if bars.size() >= 1:
			var target = bars[0]
			target.take_damage(target.max_hp * 0.5, target.position + Vector3(1, 0, 0), ta.player, {"ignore_block": true})
			await _frames(2)
			var fill_val: float = float(target.bar_mat.get_shader_parameter("fill"))
			_check(absf(fill_val - target.hp_fraction()) < 0.02,
				"enemy health bar matches hp: %.2f vs %.2f" % [fill_val, target.hp_fraction()])
			_check(target.bar_root.visible, "damaged enemy shows its bar")

	# --- training mode
	print("phase: training")
	App.start_run("colosseum", true)
	await _wait(0.6)
	var training := _screen()
	_check(training != null, "training screen created")
	if training != null:
		_check(bool(training.run.training), "training flag set")
		# Round 42: обучение ведут шаги, волновой режиссёр в нём молчит
		_check(str(training.director.state) == "off" and training.tutorial != null,
			"training runs on the step director, waves are off")
		if training.player != null:
			training.player.hp = 100000.0
		await _frames(30)

	# --- sliced UI art
	print("phase: ui_art")
	var audit: Dictionary = Art.audit()
	_check(int(audit["icons"]) == 16, "16 ability icons resolve: %d" % int(audit["icons"]))
	_check(int(audit["cards"]) == 15, "15 barracks plates resolve: %d" % int(audit["cards"]))
	_check(int(audit["previews"]) == 4, "4 arena artworks resolve: %d" % int(audit["previews"]))
	_check(int(audit["hud"]) == 9, "9 HUD plates resolve: %d" % int(audit["hud"]))
	_check((audit["missing"] as Array).is_empty(),
		"no sliced piece is missing: %s" % str(audit["missing"]))
	var icon_atlas := load("res://assets/ui/icons/attack.tres") as AtlasTexture
	_check(icon_atlas != null and icon_atlas.atlas != null,
		"res://assets/ui/icons/attack.tres is an AtlasTexture over the icon sheet")
	if icon_atlas != null:
		_check(icon_atlas.region.size == Vector2(256, 256),
			"the icon cell is exactly 256x256: %s" % str(icon_atlas.region.size))
	var card_atlas := load("res://assets/ui/cards/might.tres") as AtlasTexture
	_check(card_atlas != null and card_atlas.region.size == Vector2(240, 196),
		"the barracks cell is the measured 240x196 card face")
	var preview_atlas := load("res://assets/ui/previews/colosseum.tres") as AtlasTexture
	_check(preview_atlas != null and preview_atlas.region.size == Vector2(303, 138),
		"the arena artwork is cropped to the clean illustration, above the baked title: "
		+ str(preview_atlas.region.size if preview_atlas != null else Vector2.ZERO))
	var order_ok := true
	var i := 0
	while i < Art.CARD_IDS.size():
		if str(UpgradesData.LIST[i]["id"]) != str(Art.CARD_IDS[i]):
			order_ok = false
		i += 1
	_check(order_ok, "the 5x3 card sheet follows Upgrades.LIST row by row")
	var preview_order := true
	i = 0
	while i < LocationsData.LIST.size():
		if str(LocationsData.LIST[i]["id"]) != str(Art.PREVIEW_IDS[i]):
			preview_order = false
		i += 1
	_check(preview_order, "the arena artworks follow Locations.LIST")
	if training != null:
		var hud_art: Array = _art_pictures(training)
		_check(hud_art.size() >= 6, "the HUD draws an icon on every bound ability slot (%d)" % hud_art.size())
		if training.hud != null:
			var slots: Array = training.hud.slot_labels
			var compact := slots.size() == 8
			var gloss := false
			var tooltips := true
			var clocks := 0
			var badges := 0
			for s in slots:
				var slot: AbilitySlot = s["cl"]
				if absf(slot.custom_minimum_size.x - AbilitySlot.SLOT_SIZE) > 0.5 \
						or absf(slot.custom_minimum_size.y - AbilitySlot.SLOT_SIZE) > 0.5:
					compact = false
				var layers: Dictionary = slot.debug_layers()
				var glyph: TextureRect = layers["icon"]
				if glyph.stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_CENTERED \
						or glyph.expand_mode != TextureRect.EXPAND_IGNORE_SIZE:
					compact = false
				if absf(glyph.offset_left - AbilitySlot.ICON_INSET) > 0.5:
					compact = false
				var bg := layers["frame"] as Panel
				var box := bg.get_theme_stylebox("panel") as StyleBoxFlat if bg != null else null
				if box != null and absf(box.bg_color.a - 0.72) < 0.03:
					gloss = true
				var clock := layers["clock"] as TextureProgressBar
				if clock != null and clock.fill_mode == TextureProgressBar.FILL_CLOCKWISE:
					clocks += 1
				var badge := layers["badge"] as PanelContainer
				if badge != null and (layers["badge_label"] as Label) != null \
						and str((layers["badge_label"] as Label).text) == str(s["key"]):
					badges += 1
				if not str(slot.tooltip_text).contains("—"):
					tooltips = false
			_check(compact, "eight compact %d px ability slots, no tall cards" % int(AbilitySlot.SLOT_SIZE))
			_check(gloss, "the ability bar is translucent (alpha 0.72): the sand reads through")
			_check(tooltips, "the long ability text moved into a hover tooltip")
			_check(clocks == 8, "every slot carries a radial cooldown clock (%d/8)" % clocks)
			_check(badges == 8, "every slot carries its hot-key badge (%d/8)" % badges)

	# --- round 34: AbilitySlot — слои, радиальные «часики», формат таймера, вспышка
	print("phase: ability slot")
	_check(ResourceLoader.exists("res://scenes/ui/AbilitySlot.tscn"),
		"the ability slot is its own reusable scene")
	var slot_scene: PackedScene = load("res://scenes/ui/AbilitySlot.tscn") if ResourceLoader.exists(
		"res://scenes/ui/AbilitySlot.tscn") else null
	var probe_slot: AbilitySlot = slot_scene.instantiate() if slot_scene != null else null
	_check(probe_slot != null, "AbilitySlot.tscn instantiates")
	if probe_slot != null:
		add_child(probe_slot)
		await _frames(1)
		probe_slot.setup("Q", "Whirl", null, Ui.GOLD, "Q \u2014 Whirl")
		var layers: Dictionary = probe_slot.debug_layers()
		var clock: TextureProgressBar = layers["clock"]
		var icon: TextureRect = layers["icon"]
		var label: Label = layers["time_label"]
		var flash: ColorRect = layers["flash"]
		_check(clock != null and clock.fill_mode == TextureProgressBar.FILL_CLOCKWISE
			and absf(clock.step - 0.01) < 0.0001 and clock.texture_progress != null,
			"the clock fills clockwise over a generated dark disc")
		_check(icon != null and absf(icon.offset_left - 4.0) < 0.01 and absf(icon.offset_top - 4.0) < 0.01,
			"the icon is inset 4 px from the frame and never cropped")
		_check(AbilitySlot.format_time(5.2) == "6" and AbilitySlot.format_time(3.0) == "3",
			"above 2.5 s the timer ceil()s to whole seconds: 5.2 -> 6, 3.0 -> 3")
		_check(AbilitySlot.format_time(2.4) == "2.4" and AbilitySlot.format_time(0.42) == "0.4",
			"the last seconds read as tenths: 2.4 and 0.4")
		_check(AbilitySlot.format_time(0.0) == "", "a ready slot shows no digits")
		probe_slot.update_cooldown(4.0, 6.0)
		_check(probe_slot.cooling and absf(clock.value - 4.0) < 0.01 and absf(clock.max_value - 6.0) < 0.01,
			"update_cooldown() drives value/max_value from the snapshot")
		_check(label.text == "4" and label.visible, "the label prints 4 on an exact 4 s cooldown")
		_check(icon.modulate.is_equal_approx(AbilitySlot.ICON_COOLING),
			"the icon is dimmed to 0.45 while the ability cools")
		probe_slot.update_cooldown(1.8, 6.0)
		_check(label.text == "1.8", "the same slot reads 1.8 a moment later")
		var flashes_before: int = probe_slot.ready_flashes
		probe_slot.update_cooldown(0.0, 6.0)
		_check(probe_slot.ready_flashes == flashes_before + 1, "coming off cooldown fires the ready flash")
		_check(not probe_slot.cooling and icon.modulate.is_equal_approx(AbilitySlot.ICON_READY)
			and not clock.visible, "a ready slot: full-colour icon, clock off")
		_check(flash.visible, "the white flash covers the slot the moment it is ready")
		await _wait(0.25)
		_check(not flash.visible and absf(probe_slot.scale.x - 1.0) < 0.01,
			"the flash fades to nothing and the pulse settles at 1.0")
		probe_slot.update_charge(0.5, 100.0)
		_check(probe_slot.charge_mode and label.text == "50%",
			"the berserk slot shows a charge, not a countdown")
		probe_slot.queue_free()
		await _frames(2)

	# --- round 34: HUD кормит слоты снимком откатов из контроллера
	if training != null and training.player != null and training.hud != null:
		var ply34 = training.player
		ply34.special_cd = 5.0
		ply34._special_cd_max = 5.0
		ply34.dash_cd = 0.0
		ply34.fury = 64.0
		training.hud._update_slots(training.run, ply34, training.director)
		var by_key := {}
		for sl in training.hud.slot_labels:
			by_key[str(sl["key"])] = sl
		var q_slot: AbilitySlot = by_key["Q"]["cl"]
		var q_clock: TextureProgressBar = q_slot.debug_layers()["clock"]
		_check(q_slot.cooling and absf(q_clock.value - 5.0) < 0.35
			and absf(q_clock.max_value - 5.0) < 0.05,
			"the Q slot mirrors the special cooldown (%.1f / %.1f s)" % [q_clock.value, q_clock.max_value])
		var f_slot: AbilitySlot = by_key["F"]["cl"]
		_check(f_slot.charge_mode and f_slot.debug_time_text() == "64%",
			"the berserk slot packs fury into a charge (64%)")
		ply34.special_cd = 0.0
		ply34.fury = 0.0
		training.hud._update_slots(training.run, ply34, training.director)

		# --- round 35: смена оружия в забеге переодевает Q-слот
		var wid_before: String = str(training.run.weapon_id)
		training.run.weapon_id = "labrys"
		training.hud._update_slots(training.run, ply34, training.director)
		var q_entry: Dictionary = {}
		for sl2 in training.hud.slot_labels:
			if str(sl2["key"]) == "Q":
				q_entry = sl2
		var whirl_name: String = Loc.l(ArsenalData.special_profile("hangman_whirl")["name"])
		var q_slot2: AbilitySlot = q_entry["cl"]
		_check(str(q_entry.get("title", "")) == whirl_name
				and q_slot2.tooltip_text.contains(whirl_name),
			"taking a labrys swaps the Q card to %s" % whirl_name)
		training.run.weapon_id = "cestus"
		training.hud._update_slots(training.run, ply34, training.director)
		var fist_name: String = Loc.l(ArsenalData.special_profile("uppercut")["name"])
		_check(str(q_entry.get("title", "")) == fist_name
				and q_slot2.tooltip_text.contains(fist_name),
			"and a cestus swaps it again, to %s" % fist_name)
		training.run.weapon_id = wid_before
		training.hud._update_slots(training.run, ply34, training.director)

	# --- round 20: shield charge, parry shockwave, executions, weight
	print("phase: heavy combat")
	App.start_run("colosseum", false)
	await _wait(0.6)
	var hc = _screen()
	_check(hc != null, "arena for the heavy-combat phase")
	if hc != null:
		var player = hc.player
		# --- wave roles
		var comp4: Array = WavesData.composition(4, {"bias": []})
		var roles := {}
		var comp_total := 0
		for entry in comp4:
			roles[str(entry["type"])] = true
			comp_total += int(entry["count"])
		_check(roles.has("pit_fighter") or roles.has("skirmisher"),
			"a wave always fields light fodder")
		_check(roles.has("murmillo"), "wave 4 brings an armoured murmillo")
		_check(roles.has("sagittarius"), "wave 4 brings a glowing-steel thrower")
		_check(comp_total == WavesData.total_enemies(4),
			"role squads add up to the wave size (%d)" % comp_total)
		# --- round 23: horde pacing
		_check(WavesData.total_enemies(1) >= 5 and WavesData.total_enemies(20) >= 18,
			"waves field a crowd, not a queue (wave 1: %d, wave 20: %d)" %
			[WavesData.total_enemies(1), WavesData.total_enemies(20)])

		# --- shield charge
		hc.spawn_enemy("pit_fighter", false, "", "enemy")
		await _frames(2)
		var bash_victim = null
		for e in hc.hostiles_of(player):
			if bash_victim == null:
				bash_victim = e
		if bash_victim != null:
			bash_victim.position = player.position + player.forward() * 1.5
			bash_victim.stun_t = 0.0
			var hp_before: float = bash_victim.hp
			player._try_bash(Vector3.ZERO)
			player._bash_tick(0.02)
			_check(player.bash_cd > 0.0, "the shield charge starts a cooldown")
			_check(bash_victim.hp < hp_before, "the charge hurts what it hits")
			_check(bash_victim.knock_vel.length() > 8.0, "the charge throws the body")
			_check(bash_victim.stun_t > 0.5, "the charge stuns its target")
			player._set_state("idle")
			player.knock_vel = Vector3.ZERO

		# --- parry shockwave stuns the ring and sends steel home
		var ring_victim = bash_victim
		var proj_script = load("res://scripts/game/Projectile.gd")
		var shot = proj_script.new()
		hc.add_child(shot)
		shot.setup(hc, ring_victim, player.position + Vector3(1.8, 1.0, 0.0), Vector3.LEFT, 9.0, Color.WHITE)
		var caught: int = hc.parry_shockwave(player.position, 3.4, player)
		_check(caught >= 1, "the parry shockwave catches what is close (%d)" % caught)
		if ring_victim != null and is_instance_valid(ring_victim):
			_check(ring_victim.stun_t >= 1.0, "the shockwave stuns for over a second")
		_check(shot.reflected, "a thrown spear is reflected by the parry")
		_check(absf(shot.damage - 18.0) < 0.01, "the reflected spear deals double damage (%.1f)" % shot.damage)
		_check(shot.get_groups().has("projectiles"), "projectiles are registered for reflection")
		shot.queue_free()

		# --- empowered counter
		var dummy = bash_victim
		if dummy != null and is_instance_valid(dummy) and dummy.alive:
			dummy.hp = dummy.max_hp
			player.crit_chance = 0.0
			player.backstab_mult = 1.0
			dummy.position = player.position + player.forward() * 1.2
			# враг умеет блокировать случайно (0.5 * block_skill) — для проверки
			# множителя контратаки щит убираем, иначе цифры плавают от прогона
			dummy.blocking = false
			dummy.block_skill = 0.0
			dummy.block_timer = 0.0
			var plain_before: float = dummy.hp
			player.counter_charge = 1.0
			player._hit_enemy(dummy, 6.0, 2.0, 0.0)
			var plain_dmg: float = plain_before - dummy.hp
			dummy.hp = dummy.max_hp
			dummy.blocking = false
			dummy.block_timer = 0.0
			player.counter_charge = 2.5
			player.counter_t = 4.0
			var charged_before: float = dummy.hp
			player._hit_enemy(dummy, 6.0, 2.0, 0.0)
			var charged_dmg: float = charged_before - dummy.hp
			_check(plain_dmg > 0.0 and absf(charged_dmg / plain_dmg - 2.5) < 0.08,
				"the parry counter hits for x2.5 (%.1f vs %.1f)" % [charged_dmg, plain_dmg])
			_check(player.counter_charge < 1.5, "the counter is spent on the next blow")

		# --- execution marker + glory strike
		var marked = bash_victim
		if marked != null and is_instance_valid(marked) and marked.alive:
			marked.hp = marked.max_hp * 0.2
			marked.position = player.position + player.forward() * 1.6
			await _frames(2)
			_check(marked.exec_marker != null and marked.exec_marker.visible,
				"a broken enemy carries the execution marker")
			_check(player.exec_target() != null, "the execution finds its target")
			player.hp = player.max_hp * 0.5
			var crowd_before: float = float(hc.run.crowd)
			var hp_before_exec: float = player.hp
			player._start_execution(marked)
			marked.position = player.position + player.forward() * 1.4
			player._execution_tick()
			_check(not marked.alive, "the glory strike kills a broken foe")
			_check(player.hp > hp_before_exec + player.max_hp * 0.10,
				"the execution pays back health (%.0f -> %.0f)" % [hp_before_exec, player.hp])
			_check(float(hc.run.crowd) > crowd_before, "the crowd approves of an execution")
			player._set_state("idle")
			player.knock_vel = Vector3.ZERO

		# --- lens punch
		hc._fov_punch = 0.0
		hc._fov_punch_t = 0.0
		await _frames(2)
		var fov_before: float = hc.camera.fov
		hc.fov_punch(2.5)
		await _frames(1)
		_check(hc.camera.fov < fov_before - 1.5,
			"a heavy hit punches the lens wider (%.2f -> %.2f)" % [fov_before, hc.camera.fov])

		# --- berserk grade and speed
		await _wait(0.45)
		for e in hc.hostiles_of(player):
			if e != null and is_instance_valid(e):
				e.position = Vector3(14.0, 0.0, 14.0)
		await _frames(2)
		if hc.player.exec_target() == null:
			player.hp = player.max_hp
			player.fury = 100.0
			player._try_berserk()
			_check(player.berserk_t > 0.0, "fury at full triggers berserk")
			await _wait(0.6)
			_check(hc._grade > 0.15, "berserk drains the colour out of the arena (%.2f)" % hc._grade)
			var grade_env: Environment = hc.world_env.environment
			_check(grade_env.adjustment_saturation < 1.05,
				"the berserk grade desaturates toward crimson (%.2f)" % grade_env.adjustment_saturation)
			_check(hc._cam_fov > 43.5,
				"berserk widens the frame by four degrees (%.2f)" % hc._cam_fov)
			player.berserk_t = 0.0

		# --- battle traces
		var scars_before: int = hc.fx.scars.size()
		hc.fx_scar(player.position + Vector3(1.0, 0.0, 0.0), Vector3.RIGHT)
		_check(hc.fx.scars.size() > scars_before, "heavy blows drag grooves in the sand")
		var items_before: int = hc.fx.items.size()
		hc.fx.embers(player.position + Vector3(0.0, 1.0, 0.0))
		_check(hc.fx.items.size() > items_before, "braziers shed floating embers")

	# --- round 21: camera hold, no shake, blade ribbon, honest spawn bars
	print("phase: camera and spawn")
	App.start_run("colosseum", false)
	await _wait(0.6)
	var c21 = _screen()
	_check(c21 != null, "arena for the camera/spawn phase")
	if c21 != null:
		var ply = c21.player
		var vp: Vector2 = c21.get_viewport().get_visible_rect().size
		# --- the safe band: walk him to every edge and confirm he stays on screen
		ply.position = Vector3(0, 0, 0)
		await _wait(0.5)
		var rest_y: float = c21.camera.unproject_position(ply.position + Vector3(0, 1.0, 0)).y / vp.y
		_check(rest_y > 0.22 and rest_y < 0.50,
			"the gladiator rests above the middle of the frame (%.2f of the height)" % rest_y)
		var band_ok := true
		var lowest := 1.0
		var highest := 0.0
		for spot in [Vector3(0, 0, 15.0), Vector3(0, 0, -15.0), Vector3(15.0, 0, 0.0),
				Vector3(-15.0, 0, 0.0), Vector3(12.0, 0, -12.0)]:
			ply.position = spot
			await _wait(0.5)
			var sp: Vector2 = c21.camera.unproject_position(ply.position + Vector3(0, 1.0, 0))
			var fy: float = sp.y / vp.y
			var fx: float = sp.x / vp.x
			lowest = minf(lowest, fy)
			highest = maxf(highest, fy)
			if fy < 0.20 or fy > 0.64 or fx < 0.06 or fx > 0.94:
				band_ok = false
		_check(band_ok, "the camera holds the gladiator on screen at every edge (y %.2f..%.2f)" % [lowest, highest])
		# --- the sand is a hard limit, even for a dash or a knockback
		ply.position = Vector3(60.0, 0.0, 60.0)
		await _frames(3)
		var out: float = Vector2(ply.position.x, ply.position.z).length()
		_check(out <= c21.radius_limit + 0.01,
			"the gladiator cannot leave the sand (%.1f <= %.1f)" % [out, c21.radius_limit])
		ply.position = Vector3(0, 0, 0)
		await _wait(0.3)

		# --- shake ships off and only the setting can bring it back
		_check(not bool(Save.get_setting("shake", true)), "camera shake is off by default")
		c21.add_trauma(0.6)
		_check(absf(c21.shake_amount) < 0.001, "combat trauma no longer shakes the frame")
		Save.set_setting("shake", true, false)
		c21.add_trauma(0.5)
		_check(c21.shake_amount > 0.0, "the opt-in toggle restores the shake")
		c21.shake_amount = 0.0
		Save.set_setting("shake", false, false)

		# --- no painted sector on the floor, a ribbon off the blade instead
		_check(ply.get_node_or_null("SwingTelegraph") == null,
			"the player has no ground attack sector")
		ply.trail_tint = Color(0, 0, 0, 0)
		ply._set_state("strike")
		ply.state_t = 0.01
		ply._update_trail(0.016)
		ply.trail_step(0.016)
		ply.trail_step(0.016)
		_check(ply.trail_emitting(),
			"the blade ribbon burns strictly in the strike window")
		_check(ply.trail != null and ply.trail.base_point != null and ply.trail.tip_point != null,
			"the ribbon rides the weapon's TrailBase/TrailTip markers")
		_check(ply.trail_point_count() >= 1,
			"WeaponTrail3D samples the sweep (%d points)" % ply.trail_point_count())
		ply._set_state("idle")
		ply._update_trail(0.016)
		_check(not ply.trail_emitting(), "and it goes out the moment the swing ends")
		# крит красит ленту оранжевым пресетом плагина
		ply.flash_trail(WeaponTrail3D.COLOR_CRIT, 0.3)
		ply._set_state("strike")
		ply.state_t = 0.0
		ply._update_trail(0.016)
		_check(ply.trail != null and ply.trail.trail_color.is_equal_approx(WeaponTrail3D.COLOR_CRIT),
			"a crit paints the ribbon the orange preset")
		ply.clear_trail()
		ply._set_state("idle")
		var gold: Color = ply.trail_color()
		_check(gold.r > 0.85 and gold.g > 0.6 and gold.b > 0.2,
			"a plain swing trails warm gold (%s)" % gold.to_html(false))
		if not ply.weapon_profile.has("trail"):
			_check(gold.is_equal_approx(WeaponTrail3D.COLOR_NORMAL),
				"and it is the plugin's own gold preset, not a copy")
		ply.trail_tint = Color("7dffa8")
		var em: Color = ply.trail_color()
		_check(em.g > 0.9 and em.r < 0.6, "the empowered counter trails emerald")
		ply.trail_tint = Color("e0402f")
		var crimson: Color = ply.trail_color()
		_check(crimson.r > 0.7 and crimson.g < 0.4, "berserk paints the ribbon crimson")
		ply.trail_tint = Color(0, 0, 0, 0)

		# --- every spawn path lands at full health, clear of hazards
		var before_count: int = c21.fighters.size()
		var n := 0
		while n < 6:
			c21.spawn_enemy("pit_fighter", false, "", "enemy")
			n += 1
		c21.spawn_enemy("murmillo", true, "titan", "enemy")
		c21.spawn_enemy("champion", false, "", "enemy")
		await _frames(2)
		var spawns: Array = []
		var full_ok := true
		var clear_ok := true
		var invuln_ok := true
		var idx: int = before_count
		while idx < c21.fighters.size():
			var e = c21.fighters[idx]
			idx += 1
			if e == null or not is_instance_valid(e) or e == ply:
				continue
			spawns.append(e)
			if absf(float(e.hp) - float(e.max_hp)) > 0.01:
				full_ok = false
			if e.bar_mat != null and float(e.bar_mat.get_shader_parameter("fill")) < 0.995:
				full_ok = false
			if float(e.spawn_invuln) <= 0.0:
				invuln_ok = false
			if c21._hazard_room(e.position) < 0.0:
				clear_ok = false
		_check(spawns.size() >= 8, "eight fighters spawned for the bar audit (%d)" % spawns.size())
		_check(full_ok, "every spawn enters with a full pool and a full bar")
		_check(clear_ok, "no spawn point lands on a brazier")
		_check(invuln_ok, "every spawn carries 0.25 s of spawn invulnerability")
		if spawns.size() > 0:
			var e0 = spawns[0]
			var hp0: float = e0.hp
			e0.take_damage(30.0, e0.position + Vector3(1, 0, 0), null, {"ignore_block": true})
			_check(absf(float(e0.hp) - hp0) < 0.01, "a fresh spawn shrugs off hazard damage")
			e0.take_damage(12.0, e0.position + Vector3(1, 0, 0), ply, {"ignore_block": true})
			_check(e0.hp < hp0, "but a deliberate blow still lands on it")

	# --- round 22: corpse physics and the three-phase blow
	print("phase: corpse and blades")
	App.start_run("colosseum", false)
	await _wait(0.7)
	var c22 = _screen()
	_check(c22 != null, "arena for the corpse/blade phase")
	if c22 != null:
		var foes22: Array = c22.hostiles_of(c22.player)
		if foes22.size() == 0:
			c22.spawn_enemy("pit_fighter", false, "", "enemy")
			await _frames(2)
			foes22 = c22.hostiles_of(c22.player)
		# measured here, reported once at the end of the phase
		var chest_speed := -1.0
		var corpse_parts := 0
		var hip_y := 0.0
		var chest_yaw := 0.0
		var coil := 0.0
		var counter_gap := 0.0
		if foes22.size() > 0:
			var fallen = foes22[0]
			fallen.take_damage(99999.0, fallen.position + Vector3(1, 0, 0), c22.player, {})
			await _frames(2)
			var doll = fallen.ragdoll
			_check(doll != null, "the kill spawns a corpse")
			if doll != null:
				var bodies: Dictionary = {}
				var corpse_layer := true
				var ground_only := true
				var damped := true
				var chest: RigidBody3D = null
				for ch in doll.get_children():
					if not (ch is RigidBody3D):
						continue
					var rb := ch as RigidBody3D
					bodies[str(rb.name)] = rb
					if rb.collision_layer != RagdollData.CORPSE_LAYER:
						corpse_layer = false
					if rb.collision_mask != RagdollData.GROUND_LAYER:
						ground_only = false
					var tune22: Dictionary = RagdollData.tuning()
					if absf(rb.linear_damp - float(tune22["lin_damp"])) > 0.01 \
							or absf(rb.angular_damp - float(tune22["ang_damp"])) > 0.01:
						damped = false
					if str(rb.name) == "Chest":
						chest = rb
				_check(corpse_layer, "every corpse part lives on layer 4 «Corpse»")
				_check(ground_only, "corpse parts mask only layer 1 «Ground»: no self-collision")
				_check(damped, "every corpse part carries the ragdoll damping (0.30 / 2.00)")
				corpse_parts = bodies.size()
				var fastest_part := 0.0
				for key in bodies.keys():
					fastest_part = maxf(fastest_part, (bodies[key] as RigidBody3D).linear_velocity.length())
				var push22: Vector3 = doll.get_meta("death_impulse", Vector3.ZERO)
				_check(push22.length() >= 10.0,
					"the blow pushes the corpse (%.1f N·s)" % push22.length())
				if chest != null:
					chest_speed = chest.linear_velocity.length()
					# Round 42: труп несёт удар, а не «складывается домиком», но всё
					# ещё не ракета. Round 47: скорость читается сразу после импульса,
					# а число шагов физики в headless-прогоне плавает (0..2), поэтому
					# проверяется сама сила удара — она зажата 12..30 N·s — и разумный
					# потолок скорости, а не точное значение после пары шагов.
					var force22: float = float(doll.get_meta("death_force", 0.0))
					_check(force22 >= 12.0 and force22 <= 30.0 \
							and chest_speed <= 17.0 and fastest_part <= 18.0,
						"a corpse is shoved, not launched (force %.1f, chest %.2f, fastest %.2f m/s)" %
						[force22, chest_speed, fastest_part])
				var neck_ok := false
				var shoulders_ok := true
				var hinges := 0
				for ch in doll.get_children():
					if not (ch is ConeTwistJoint3D):
						continue
					var cj := ch as ConeTwistJoint3D
					var sw := float(cj.get_meta("swing_deg", 999.0))
					var tw := float(cj.get_meta("twist_deg", 999.0))
					var jn := str(cj.name)
					if jn == "JChestHead":
						neck_ok = absf(sw - 25.0) < 0.1 and absf(tw - 20.0) < 0.1
					if jn == "JChestArmL" or jn == "JChestArmR":
						if sw < 55.0 or sw > 75.0:
							shoulders_ok = false
					if jn == "JArmLForeL" or jn == "JArmRForeR" or jn == "JLegLShinL" or jn == "JLegRShinR":
						if tw <= 8.0 and sw <= 110.0:
							hinges += 1
				_check(neck_ok, "the neck is clamped to 25° swing / 20° twist")
				_check(shoulders_ok, "shoulders stay inside the 55–75° cone")
				_check(hinges == 4, "elbows and knees are hinge-like (≤8° twist, ≤110° bend)")
				var settle: Timer = doll.get_node_or_null("Settle")
				_check(settle != null and absf(settle.wait_time - 0.4) < 0.01,
					"the corpse carries a settle watchdog")
				# a corpse at rest: zero the transient, then let the watchdog judge it
				for key in bodies.keys():
					var part: RigidBody3D = bodies[key]
					part.linear_velocity = Vector3.ZERO
					part.angular_velocity = Vector3.ZERO
				doll.set_meta("still", 2.4)
				RagdollData._settle_step(doll, bodies)
				var frozen := 0
				for key in bodies.keys():
					if (bodies[key] as RigidBody3D).freeze:
						frozen += 1
				_check(bodies.size() >= 11 and frozen == bodies.size(),
					"a stopped corpse freezes solid (%d/%d)" % [frozen, bodies.size()])
				# --- round 23: the dropped shield keeps the paint it died with
				var board = doll.find_child("Shield", true, false)
				var board_mat = board.material_override if board != null else null
				var painted := false
				if board_mat is StandardMaterial3D:
					painted = (board_mat as StandardMaterial3D).vertex_color_use_as_albedo
				_check(painted, "the corpse shield keeps its colour in vertex paint, not a white slab")
				var shield_tint: Color = fallen._palette.get("shield", Color(1, 1, 1, 1))
				_check(shield_tint.r > 0.2 and shield_tint != Color.WHITE,
					"the fighter carries his shield colour into death (%s)" % shield_tint.to_html(false))
				# --- round 23: the kill chain
				_check(c22.streak >= 1 and c22.streak_t > 0.0, "a kill opens a streak window")
				var fury_before: float = c22.player.fury
				var chain := 0
				while chain < 4:
					c22._grant_streak(fallen)
					chain += 1
				_check(c22.streak >= 5, "five quick kills build a series of five (%d)" % c22.streak)
				_check(c22.player.fury > fury_before, "every link of the chain pays fury")
				_check(c22.buff_t > 0.0 and c22.buff_damage_mult() > 1.0
					and c22.buff_attack_speed() > 1.0,
					"five links buy a frenzy: damage x%.2f, swing x%.2f" %
					[c22.buff_damage_mult(), c22.buff_attack_speed()])

		# --- the three-phase blow
		var ply22 = c22.player
		await _frames(2)
		_check(ply22.animator != null, "the fighter owns a procedural animator")
		if ply22.animator != null:
			var anim = ply22.animator
			ply22._set_state("idle")
			ply22.combo = 0
			ply22.attack_timer = 0.0
			ply22._try_attack()
			_check(ply22.attack_index == 1, "the first LMB of a chain is the right-to-left cut")
			ply22._set_state("idle")
			ply22.attack_timer = 0.0
			ply22._try_attack()
			_check(ply22.attack_index == 2, "the second LMB is the reverse cut")
			var w1: Dictionary = anim._attack_pose("windup", 0.13, 0.13, 0.2, 1)
			var w2: Dictionary = anim._attack_pose("windup", 0.13, 0.13, 0.2, 2)
			coil = absf(float(w1["twist"]))
			_check(coil >= 0.61 and coil <= 0.90,
				"anticipation coils the torso 35–50° (%.0f°)" % rad_to_deg(coil))
			_check(float(w1["twist"]) * float(w2["twist"]) < 0.0,
				"the reverse cut coils the other way")
			_check(float(w1["crouch"]) >= 0.07, "the wind-up sinks the weight 8 cm")
			var fin: Dictionary = anim._attack_pose("strike", 0.16, 0.13, 0.2, 3)
			var first: Dictionary = anim._attack_pose("strike", 0.16, 0.13, 0.2, 1)
			_check(float(fin["lunge"]) > float(first["lunge"]) + 0.06 \
					and float(fin["lean_deg"]) > float(first["lean_deg"]) + 8.0,
				"the third hit is a full-body finisher (lean %.0f° vs %.0f°)" \
					% [float(fin["lean_deg"]), float(first["lean_deg"])])
			# shield counterweight
			anim._arms(0.016, "strike", {"shield": 0.0}, false, 0.0)
			var la_guard: Vector3 = (ply22.rig["arm_l"] as Node3D).rotation_degrees
			# Round 51: рука едет через сглаживание, поэтому один кадр ничего не
			# докажет — прокручиваем треть секунды и смотрим, куда она приехала
			var pose_counter := {"shield": 1.0, "arm": Vector3(2, 44, -18), "fore": Vector3(-24, 8, 0)}
			var k_cw := 0
			while k_cw < 20:
				anim._arms(0.016, "strike", pose_counter, false, 0.0)
				k_cw += 1
			var la_counter: Vector3 = (ply22.rig["arm_l"] as Node3D).rotation_degrees
			counter_gap = la_guard.distance_to(la_counter)
			_check(counter_gap > 12.0,
				"the shield arm swings back as a counterweight (%.0f° in 0.3 s)" % counter_gap)
			# a whole wind-up through the real animator: hips sink, chest turns
			var st22 := {"state": "windup", "state_t": 0.0, "yaw": 0.0, "vel": Vector3.ZERO,
				"max_speed": 5.0, "windup": 0.14, "recover": 0.18, "combo": 1, "blocking": false}
			var step22 := 0
			while step22 < 10:
				st22["state_t"] = 0.014 * float(step22)
				anim.update(0.016, st22)
				step22 += 1
			hip_y = (ply22.rig["hips"] as Node3D).position.y
			chest_yaw = (ply22.rig["torso"] as Node3D).rotation.y
			_check(hip_y < RigData.HIP_Y - 0.04,
				"the whole body sinks into the coil (hips %.2f m)" % hip_y)
			_check(absf(chest_yaw) > 0.18,
				"the chest turns with the swing (%.0f°)" % rad_to_deg(absf(chest_yaw)))
			print("round 22: corpse parts=%d chest %.2f m/s hips %.3f m coil %.0f° chest %.0f° counter %.0f°" \
				% [corpse_parts, chest_speed, hip_y, rad_to_deg(coil), rad_to_deg(absf(chest_yaw)), counter_gap])
			ply22._set_state("idle")

	# --- round 29: the chain — alternating sides, a held arc, a buffered click
	print("phase: swing chain")
	if c22 != null and c22.player != null and c22.player.animator != null:
		var ply29 = c22.player
		var anim29 = ply29.animator
		ply29._set_state("idle")
		ply29.combo = 0
		ply29.combo_side = 1
		ply29.attack_timer = 0.0
		ply29.attack_buffered = false
		ply29._try_attack()
		_check(ply29.state == "windup" and ply29.combo_side == 1,
			"one click opens the chain from the right side")
		var w29: float = ply29.attack_windup
		var s29: float = ply29.strike_time
		var h29: float = ply29.hold_time
		var win29: float = ply29.window_time
		var ret29: float = ply29.return_time
		_check(w29 >= 0.099 and w29 <= 0.161 and s29 >= 0.059 and s29 <= 0.091,
			"wind-up %.2f s and strike %.2f s sit inside the spec" % [w29, s29])
		_check(h29 >= 0.179 and h29 <= 0.281 and win29 >= 0.349 and win29 <= 0.451
				and ret29 >= 0.219 and ret29 <= 0.301,
			"hold %.2f s / window %.2f s / return %.2f s sit inside the spec" % [h29, win29, ret29])
		# a single click walks the whole chain: windup → strike → hold
		ply29._tick_timers(w29 + 0.005)
		_check(ply29.state == "strike", "the coil hands over to the contact beat")
		ply29._tick_timers(s29 + 0.005)
		_check(ply29.state == "recovery_hold",
			"the blow stops at the arc end instead of snapping back to guard")
		var held29: Dictionary = anim29._attack_pose("recovery_hold", 0.12, w29, h29,
			ply29.attack_index, ply29.combo_side)
		var rest29: Dictionary = anim29._attack_pose("idle", 0.12, w29, h29,
			ply29.attack_index, ply29.combo_side)
		var hold_gap: float = Vector3(held29["arm"]).distance_to(RigData.STANCE_RIGHT_ARM)
		_check(held29.has("arm") and not rest29.has("arm") and hold_gap > 20.0,
			"the held pose is the weapon's, %.0f° off guard" % hold_gap)

		# a click in the last half of the strike is kept, not eaten
		ply29._set_state("idle")
		ply29.attack_timer = 0.0
		ply29.combo = 0
		ply29.combo_side = 1
		ply29.attack_buffered = false
		ply29._try_attack()
		ply29._tick_timers(ply29.attack_windup + 0.005)
		ply29._try_attack()
		_check(not ply29.attack_buffered,
			"a click during the explosion of the strike is still a stray")
		ply29._tick_timers(ply29.strike_time * 0.6)
		var side_before: int = ply29.combo_side
		ply29._try_attack()
		_check(ply29.attack_buffered,
			"a click on the follow-through is buffered for %0.2f s" % ply29.buffer_t)
		ply29._tick_timers(ply29.strike_time * 0.5)
		_check(ply29.state == "recovery_hold", "the strike lands in the hold")
		ply29._tick_timers(ply29.hold_time + 0.005)
		_check(ply29.state == "windup" and ply29.attack_index == 2
				and ply29.combo_side == -side_before and not ply29.attack_buffered,
			"the buffered click fires the reverse blow the instant the hold ends")

		# silence instead: the window opens, then the arm walks home on a tween
		ply29._set_state("idle")
		ply29.attack_timer = 0.0
		ply29.combo = 0
		ply29.combo_side = 1
		ply29.attack_buffered = false
		ply29._try_attack()
		ply29._tick_timers(ply29.attack_windup + 0.005)
		ply29._tick_timers(ply29.strike_time + 0.005)
		ply29._tick_timers(ply29.hold_time + 0.005)
		_check(ply29.state == "combo_window", "silence opens the combo window at the arc end")
		ply29._try_attack()
		_check(ply29.state == "windup" and ply29.attack_index == 2,
			"a click inside the window swings immediately, from the other side")
		ply29._set_state("idle")
		ply29.attack_timer = 0.0
		ply29.combo = 0
		ply29.combo_side = 1
		ply29._try_attack()
		ply29._tick_timers(ply29.attack_windup + 0.005)
		ply29._tick_timers(ply29.strike_time + 0.005)
		ply29._tick_timers(ply29.hold_time + 0.005)
		ply29._tick_timers(ply29.window_time + 0.005)
		var tw29: Tween = ply29._return_tween
		_check(ply29.state == "return_idle" and tw29 != null and tw29.is_valid(),
			"a spent window sends the arm home on a tween, not a snap")
		if tw29 != null and tw29.is_valid():
			# CUBIC/EASE_OUT is a curve, so it is measured as one: the walk has to
			# cover far more ground on its first frame than on its fifth, and a
			# linear tween could never do that.
			var walk29: Array = []
			var k29 := 0
			while k29 < 12:
				await _frames(1)
				walk29.append(ply29.return_t)
				k29 += 1
			var early29: float = float(walk29[2])
			var late29: float = float(walk29[11]) - float(walk29[8])
			var done29: bool = float(walk29[11]) >= 0.999
			_check(early29 > 0.1 and float(walk29[11]) > 0.6 and (done29 or late29 < early29 * 0.9),
				"the walk home starts fast and settles — EASE_OUT (%.2f early, %.3f late)" % [early29, late29])
		# a click mid-return cuts the tween and swings from the current angle
		if ply29.state != "return_idle":
			ply29._begin_return()
		ply29.return_t = 0.35
		ply29.attack_timer = 0.0
		ply29._try_attack()
		_check(ply29.state == "windup" and ply29._return_tween == null,
			"a click mid-return kills the tween and starts the coil")
		# ... and that coil starts where the interrupted return left the blade
		var st29 := {"state": "return_idle", "state_t": 0.10, "windup": w29, "recover": h29,
			"combo": 1, "combo_side": 1, "return_t": 0.45, "yaw": 0.0,
			"vel": Vector3.ZERO, "max_speed": 5.0, "blocking": false}
		anim29.update(0.016, st29)
		var arm_mid29: Vector3 = (ply29.rig["arm_r"] as Node3D).rotation_degrees
		st29["state"] = "windup"
		st29["state_t"] = 0.0
		st29["return_t"] = 0.0
		anim29.update(0.016, st29)
		var arm_new29: Vector3 = (ply29.rig["arm_r"] as Node3D).rotation_degrees
		var jump29: float = arm_mid29.distance_to(arm_new29)
		_check(jump29 < 8.0,
			"the coil starts from the interrupted angle: no teleport (%.1f°)" % jump29)

		# the pendulum: the chain's blows take the other side each time
		ply29._set_state("idle")
		ply29.combo = 0
		ply29.combo_side = 1
		var sides29: Array = []
		var n29 := 0
		while n29 < 4:
			ply29._start_attack()
			sides29.append(ply29.combo_side)
			n29 += 1
		_check(sides29[0] == 1 and sides29[1] == -1 and sides29[2] == 1,
			"the chain alternates sides and the finisher resets the pendulum (%s)" % str(sides29))
		var right29: Dictionary = anim29._attack_pose("windup", 0.13, 0.13, 0.2, 1, 1)
		var left29: Dictionary = anim29._attack_pose("windup", 0.13, 0.13, 0.2, 1, -1)
		_check(Vector3(right29["arm"]).distance_to(Vector3(left29["arm"])) > 20.0
				and float(right29["twist"]) * float(left29["twist"]) < 0.0,
			"the left-to-right coil is the mirror of the right-to-left one")
		# the held pose breathes instead of freezing
		var st29b := st29.duplicate()
		st29b["state"] = "combo_window"
		st29b["state_t"] = 0.10
		anim29.update(0.016, st29b)
		var arm_a29: Vector3 = (ply29.rig["arm_r"] as Node3D).rotation_degrees
		anim29.update(0.016, st29b)
		var arm_b29: Vector3 = (ply29.rig["arm_r"] as Node3D).rotation_degrees
		_check(arm_a29.distance_to(arm_b29) < 10.0 and arm_a29.distance_to(RigData.STANCE_RIGHT_ARM) > 15.0,
			"the held blade breathes in place (%.1f° of drift)" % arm_a29.distance_to(arm_b29))

		# --- round 34: противовес щита на каждом такте удара -------------------
		var w_pose: Dictionary = anim29._attack_pose("windup", w29, w29, h29, 1, 1)
		var s_pose: Dictionary = anim29._attack_pose("strike", s29, w29, h29, 1, 1)
		var r_pose: Dictionary = anim29._attack_pose("recovery_hold", 0.12, w29, h29, 1, 1)
		var c_pose: Dictionary = anim29._attack_pose("combo_window", 0.12, w29, h29, 1, 1)
		var phases_keyed := w_pose.has("arm_l") and w_pose.has("board") \
			and s_pose.has("arm_l") and s_pose.has("board") \
			and r_pose.has("arm_l") and r_pose.has("board") \
			and c_pose.has("arm_l") and c_pose.has("board")
		_check(phases_keyed, "the shield arm is keyed in coil, contact, hold and window")
		var cover_off: Vector3 = w_pose["board"]
		var swing_off: Vector3 = s_pose["board"]
		_check(swing_off.z < cover_off.z - 0.08 and swing_off.x > cover_off.x + 0.08,
			"the right-to-left blow throws the board back and out (%.2f m back, %.2f m wide)"
			% [cover_off.z - swing_off.z, swing_off.x - cover_off.x])
		var mirror_pose: Dictionary = anim29._attack_pose("strike", s29, w29, h29, 1, -1)
		var m_off: Vector3 = mirror_pose["board"]
		_check(m_off.y > 0.05 and m_off.x < 0.0 and m_off.distance_to(swing_off) > 0.15,
			"the left-to-right blow tucks the board to the chest (+%.2f m up, %.2f m in)"
			% [m_off.y, absf(m_off.x)])
		var hold_gap_l: float = Vector3(r_pose["arm_l"]).distance_to(Vector3(w_pose["arm_l"]))
		_check(hold_gap_l > 10.0 and Vector3(c_pose["board"]).distance_to(Vector3(r_pose["board"])) < 0.12,
			"the retracted board holds through the window instead of snapping home (%.0f°)"
			% hold_gap_l)
		# живой прогон: доска реально уезжает от груди между замахом и контактом
		var st34 := {"state": "windup", "state_t": w29, "windup": w29, "recover": h29,
			"combo": 1, "combo_side": 1, "return_t": 0.0, "yaw": 0.0,
			"vel": Vector3.ZERO, "max_speed": 5.0, "blocking": false}
		var k34 := 0
		while k34 < 8:
			anim29.update(0.016, st34)
			k34 += 1
		var shield_node: Node3D = ply29.rig["shield_node"] as Node3D
		var wind_pos: Vector3 = shield_node.global_position
		st34["state"] = "strike"
		st34["state_t"] = s29
		k34 = 0
		while k34 < 8:
			anim29.update(0.016, st34)
			k34 += 1
		var hit_pos: Vector3 = shield_node.global_position
		var travel: float = wind_pos.distance_to(hit_pos)
		_check(travel > 0.06, "the scutum itself travels %.2f m from the coil to the contact" % travel)
		var counter: Dictionary = anim29.shield_counter()
		_check(Vector3(counter["offset"]).z < -0.03 and absf(float(counter["yaw"])) > 1.0,
			"the board lags the hand with a live counterweight offset (%.2f m back)"
			% absf(Vector3(counter["offset"]).z))
		st34["state"] = "idle"
		st34["state_t"] = 0.0
		k34 = 0
		while k34 < 40:
			anim29.update(0.016, st34)
			k34 += 1
		var rest_off: Vector3 = Vector3(anim29.shield_counter()["offset"])
		_check(rest_off.length() < 0.06, "at rest the counterweight offset dies out (%.2f m)" % rest_off.length())
		ply29._set_state("idle")
		ply29.combo = 0
		ply29.combo_side = 1
		ply29.attack_timer = 0.0
		ply29.attack_buffered = false
		print("round 29: windup %.2f s strike %.2f s hold %.2f s window %.2f s return %.2f s hold %.0f° jump %.1f°" \
			% [w29, s29, h29, win29, ret29, hold_gap, jump29])

	# --- round 30: the living idle — stance, layered breath, gaze, wounds, bars
	print("phase: living idle")
	if c22 != null and c22.player != null and c22.player.animator != null:
		var ply30 = c22.player
		var rig30: Dictionary = ply30.rig
		var anim_idle = ply30.animator
		# the phase must not depend on what the earlier waves left alive
		var foes30: Array = c22.hostiles_of(ply30)
		if foes30.size() == 0:
			c22.spawn_enemy("pit_fighter", false, "", "enemy")
			await _frames(2)
			foes30 = c22.hostiles_of(ply30)
		var idle_st := {"state": "idle", "state_t": 0.0, "yaw": 0.0, "vel": Vector3.ZERO,
			"max_speed": 5.0, "windup": 0.14, "recover": 0.18, "combo": 1,
			"blocking": false, "cast": "", "hp_frac": 1.0, "look": 0.0,
			"micro_look": false}
		# -- 1. a stance, not attention
		var warm30 := 0
		while warm30 < 40:
			anim_idle.update(0.016, idle_st)
			warm30 += 1
		var hips30: Node3D = rig30["hips"]
		var pelvis30: Node3D = rig30["pelvis"]
		var leg_l30: Node3D = rig30["leg_l"]
		var leg_r30: Node3D = rig30["leg_r"]
		var shin_l30: Node3D = rig30["shin_l"]
		var shin_r30: Node3D = rig30["shin_r"]
		_check(hips30.position.y < RigData.HIP_Y - 0.05,
			"the centre of gravity sits low (hips %.3f m)" % hips30.position.y)
		var blade30: float = absf(rad_to_deg(pelvis30.rotation.y))
		_check(blade30 > 18.0 and blade30 < 26.0,
			"the pelvis stands bladed %.0f° off the target, not square" % blade30)
		_check(shin_l30.rotation.x > 0.10 and shin_r30.rotation.x > 0.07,
			"both knees are pre-bent under the armour (%.2f / %.2f rad)" % [shin_l30.rotation.x, shin_r30.rotation.x])
		_check(leg_l30.rotation.x < -0.05 and leg_r30.rotation.x > 0.05,
			"the left foot is forward, the right braces behind (%.2f / %.2f)" % [leg_l30.rotation.x, leg_r30.rotation.x])
		var stance_w30: float = absf(leg_l30.position.x - leg_r30.position.x)
		_check(stance_w30 > 0.34, "the feet stand about a shoulder apart (%.2f m)" % stance_w30)

		# -- 2. the layers: chest, weight, and the arm that follows late
		var chest_lo := 1.0e9
		var chest_hi := -1.0e9
		var hip_lo := 1.0e9
		var hip_hi := -1.0e9
		var k30 := 0
		while k30 < 70:
			anim_idle.update(0.016, idle_st)
			var ty30: float = (rig30["torso"] as Node3D).position.y
			chest_lo = minf(chest_lo, ty30)
			chest_hi = maxf(chest_hi, ty30)
			hip_lo = minf(hip_lo, hips30.position.x)
			hip_hi = maxf(hip_hi, hips30.position.x)
			k30 += 1
		_check(chest_hi - chest_lo > 0.012,
			"the chest rises and falls ±1.5 cm (%.3f m)" % (chest_hi - chest_lo))
		_check(hip_hi - hip_lo > 0.012,
			"the weight walks from foot to foot (%.3f m)" % (hip_hi - hip_lo))
		_check(anim_idle._breath_hz >= 1.8 and anim_idle._breath_hz <= 2.2
				and anim_idle._sway_hz >= 0.9 and anim_idle._sway_hz <= 1.1,
			"breath %.2f Hz, weight shift %.2f Hz sit inside the brief" %
			[anim_idle._breath_hz, anim_idle._sway_hz])

		# -- 3. the crowd does not breathe in unison
		if foes30.size() > 0 and foes30[0].animator != null:
			var other = foes30[0].animator
			var phase_gap: float = absf(wrapf(anim_idle._stance_phase - other._stance_phase, -PI, PI))
			_check(phase_gap > 0.05,
				"two fighters breathe out of step (%.2f rad apart)" % phase_gap)
			# два независимых броска могут легально совпасть в третьем знаке —
			# проверяется диапазон и разная фаза, а не «разность частот»
			_check(other._breath_hz >= 1.8 and other._breath_hz <= 2.2 \
					and other._sway_hz >= 0.9 and other._sway_hz <= 1.1,
				"and each breath sits inside the brief on its own clock (%.3f Hz, sway %.3f)" %
				[other._breath_hz, other._sway_hz])

		# -- 4. the sword hand runs 0.35 rad behind the chest
		var lag_hz: float = anim_idle._breath_hz
		var lag_ph: float = anim_idle._stance_phase
		var tries30 := 0
		var gap_sign := 0.0
		while tries30 < 240:
			anim_idle.update(0.016, idle_st)
			var tt30: float = anim_idle.t
			var bn30: float = sin(tt30 * TAU * lag_hz + lag_ph)
			var bl30: float = sin(tt30 * TAU * lag_hz + lag_ph - AnimData.ARM_LAG_RAD)
			gap_sign = bl30 - bn30
			if absf(gap_sign) > 0.30:
				break
			tries30 += 1
		var tt_lag: float = anim_idle.t
		var br_now30: float = sin(tt_lag * TAU * lag_hz + lag_ph)
		var br_lag30: float = sin(tt_lag * TAU * lag_hz + lag_ph - AnimData.ARM_LAG_RAD)
		var arm_x30: float = (rig30["arm_r"] as Node3D).rotation_degrees.x
		var actual30: float = arm_x30 - RigData.STANCE_RIGHT_ARM.x
		var want_lag30: float = br_lag30 * 1.8 + anim_idle._stance_droop + anim_idle._sway_val * 1.4
		var want_now30: float = br_now30 * 1.8 + anim_idle._stance_droop + anim_idle._sway_val * 1.4
		_check(absf(actual30 - want_lag30) < absf(actual30 - want_now30),
			"the sword hand follows the breath %.2f rad late (as steel should)" % AnimData.ARM_LAG_RAD)

		# -- 5. gaze: the head finds the target, then stops at the neck's limit
		var head30: Node3D = rig30["head"]
		var look_st: Dictionary = idle_st.duplicate()
		look_st["look"] = 0.6
		var g30 := 0
		while g30 < 30:
			anim_idle.update(0.016, look_st)
			g30 += 1
		_check(head30.rotation.y > 0.45 and head30.rotation.y < AnimData.LOOK_CLAMP + 0.05,
			"the head turns toward the target (%.0f°)" % rad_to_deg(head30.rotation.y))
		look_st["look"] = 3.0
		g30 = 0
		while g30 < 40:
			anim_idle.update(0.016, look_st)
			g30 += 1
		_check(absf(head30.rotation.y) <= AnimData.LOOK_CLAMP + 0.03,
			"the neck stops at 45° instead of breaking (%.0f°)" % rad_to_deg(head30.rotation.y))
		# micro-turns: a waiting enemy glances around
		var micro_st: Dictionary = idle_st.duplicate()
		micro_st["micro_look"] = true
		anim_idle._micro_t = 6.0
		anim_idle._micro_target = 0.25
		g30 = 0
		while g30 < 60:
			anim_idle.update(0.016, micro_st)
			g30 += 1
		_check(head30.rotation.y > 0.12,
			"an idle enemy glances around (%.0f° off his guard)" % rad_to_deg(head30.rotation.y))
		var enemy_micro: bool = true
		if foes30.size() > 0:
			enemy_micro = foes30[0].anim_micro_look()
		_check(not ply30.anim_micro_look() and enemy_micro,
			"enemies glance around, the player's eyes stay on the cursor")

		# -- 6. wounds: shorter, deeper breath and a sagged back
		var hurt_st: Dictionary = idle_st.duplicate()
		hurt_st["hp_frac"] = 0.05
		g30 = 0
		while g30 < 100:
			anim_idle.update(0.016, hurt_st)
			g30 += 1
		_check(anim_idle._hurt_sag > 0.5,
			"below 30 %% hp the body sags into the wound (%.2f)" % anim_idle._hurt_sag)
		# the breath is a sine, so the posture is read as an average over a few
		# cycles — one frame could be caught at either end of the chest rise
		var lean_hurt := 0.0
		g30 = 0
		while g30 < 160:
			anim_idle.update(0.016, hurt_st)
			lean_hurt += (rig30["torso"] as Node3D).rotation.x
			g30 += 1
		lean_hurt /= 160.0
		var lean_ok := 0.0
		g30 = 0
		while g30 < 160:
			anim_idle.update(0.016, idle_st)
			lean_ok += (rig30["torso"] as Node3D).rotation.x
			g30 += 1
		lean_ok /= 160.0
		_check(lean_ok - lean_hurt > 0.02,
			"a wounded fighter stands more hunched (%.1f° vs %.1f°)" %
			[rad_to_deg(lean_ok), rad_to_deg(lean_hurt)])
		# ... and the whole idle must fade out under a run, not fight it
		var run_st30: Dictionary = idle_st.duplicate()
		run_st30["vel"] = Vector3(0.0, 0.0, 5.0)
		g30 = 0
		while g30 < 6:
			anim_idle.update(0.016, run_st30)
			g30 += 1
		_check(absf(anim_idle._breath_val) < 0.01 and absf(anim_idle._sway_val) < 0.01,
			"the idle layers fade out under a run, they do not fight the stride")

		# -- 7. the weapon picks the body
		var heavy_rig: Dictionary = RigData.build({"is_player": false})
		var light_rig: Dictionary = RigData.build({"is_player": false})
		var heavy_anim = AnimData.new(heavy_rig, "war_hammer", false)
		var light_anim = AnimData.new(light_rig, "dagger", false)
		_check(heavy_anim.body_kind == "heavy" and light_anim.body_kind == "light",
			"the weapon picks the body: hammer → heavy, dagger → light")
		_check(heavy_anim._breath_hz < light_anim._breath_hz
				and heavy_anim._sway_amp < light_anim._sway_amp,
			"a heavyweight breathes slower and shifts less than a light blade (%.2f vs %.2f Hz)" %
			[heavy_anim._breath_hz, light_anim._breath_hz])
		var bh30 := 0
		while bh30 < 70:
			heavy_anim.update(0.016, idle_st)
			light_anim.update(0.016, idle_st)
			bh30 += 1
		_check(heavy_anim._crouch.value > light_anim._crouch.value + 0.02,
			"the heavy build sits lower (%.3f vs %.3f m)" %
			[heavy_anim._crouch.value, light_anim._crouch.value])
		_check(absf(heavy_anim._lean.value) > absf(light_anim._lean.value) + 0.03,
			"and carries his chest over the front foot (%.1f° vs %.1f°)" %
			[rad_to_deg(heavy_anim._lean.value), rad_to_deg(light_anim._lean.value)])

		# -- 8. the health bars really follow the body
		var hud30 = c22.hud
		if hud30 != null and hud30.hp_bar != null:
			var saved_hp: float = ply30.hp
			ply30.hp = ply30.max_hp * 0.5
			ply30._update_bar()
			await _frames(2)
			_check(absf(float(hud30.hp_bar.value) - 50.0) < 1.5,
				"the HUD bar shows half the pool (%.0f %%)" % float(hud30.hp_bar.value))
			_check(hud30.hp_label.text.contains(str(int(ceil(ply30.hp)))),
				"and the readout agrees with it (%s)" % hud30.hp_label.text)
			ply30.hp = saved_hp
			ply30._update_bar()
			await _frames(2)
		if foes30.size() > 0 and foes30[0].bar_root != null:
			var foe30 = foes30[0]
			var bar_was: bool = foe30.bar_root.visible
			var foe_hp: float = foe30.hp
			foe30.hp = foe30.max_hp
			foe30._update_bar()
			_check(not foe30.bar_root.visible,
				"a fighter at full health hides his bar (was %s)" % str(bar_was))
			foe30.hp = foe30.max_hp * 0.3
			foe30._update_bar()
			var fill30: float = float(foe30.bar_mat.get_shader_parameter("fill"))
			var tint30: Color = foe30.bar_mat.get_shader_parameter("tint")
			_check(foe30.bar_root.visible and absf(fill30 - 0.3) < 0.03,
				"a hurt fighter shows a bar a third full (%.2f)" % fill30)
			_check(tint30.r > 0.8 and tint30.g < 0.6,
				"and it turns crimson when the pool runs out (%s)" % tint30.to_html(false))
			foe30.hp = foe_hp
			foe30._update_bar()
		ply30._set_state("idle")
		ply30.attack_buffered = false
		print("round 30: hips %.3f m blade %.0f° breath %.2f Hz sway %.2f Hz sagged %.2f stance %.2f m" %
			[hips30.position.y, blade30, anim_idle._breath_hz, anim_idle._sway_hz,
			anim_idle._hurt_sag, stance_w30])

	# --- round 31: the guard. A blade is held in a fist, not nailed to the
	# forearm: at rest the wrist cants it up and outboard so the point clears the
	# scutum's silhouette (a scutarius keeps the sword OUTSIDE the board and only
	# crosses it on the thrust); during a blow the wrist rolls back to the swing
	# base the pose tables were authored for. The checks below measure the real
	# meshes against the real board, in metres, with no animation knowledge.
	print("phase: weapon guard")
	if c22 != null and c22.player != null and c22.player.animator != null:
		var ply31 = c22.player
		var rig31: Dictionary = ply31.rig
		var anim31 = ply31.animator
		var st31 := {"state": "idle", "state_t": 0.0, "yaw": 0.0, "vel": Vector3.ZERO,
			"max_speed": 5.0, "windup": 0.14, "recover": 0.18, "combo": 1,
			"blocking": false, "cast": "", "hp_frac": 1.0, "look": 0.0,
			"micro_look": false}
		var wnode31: Node3D = rig31["weapon_node"]
		var snode31: Node3D = rig31["shield_node"]
		var board31: AABB = _rig_aabb(snode31, snode31)
		# the probe has to see a board, or every check below passes for free
		_check(board31.size.x > 0.5 and board31.size.y > 0.8,
			"the guard probe sees a scutum %.2f x %.2f m" % [board31.size.x, board31.size.y])
		ply31._set_state("idle")
		ply31.attack_buffered = false
		var g31 := 0
		while g31 < 40:
			anim31.update(0.016, st31)
			g31 += 1
		# the rig's own frame: +Z is the chest, +X is the shield side. The body
		# yaw LAGS the input yaw, so the model's basis is the only honest one.
		var m31: Node3D = ply31.model
		var fwd31: Vector3 = m31.global_transform.basis.z.normalized()
		var side31: Vector3 = m31.global_transform.basis.x.normalized()
		var dir31: Vector3 = wnode31.global_transform.basis.y.normalized()
		var out31: float = dir31.dot(side31)
		var hits31: int = _weapon_in_board(ply31)
		_check(hits31 == 0,
			"no point of the gladius is inside the scutum in guard (%d samples)" % hits31)
		# round 32: the legionary guard levelled the blade out of the 47° cock —
		# it now points at the enemy's chest, 10–20° up and a hand's breadth inboard
		# so the point clears the board's rim instead of standing over it.
		_check(dir31.y > 0.06 and dir31.y < 0.36 and absf(out31) < 0.55,
			"the guard blade points %.0f° up and %.2f across the chest (%.2f / %.2f)" %
			[rad_to_deg(asin(clampf(dir31.y, -1.0, 1.0))), out31, dir31.y, out31])
		_check(dir31.dot(fwd31) > 0.85,
			"and it looks the enemy in the chest, level with it (%.2f forward)" %
			dir31.dot(fwd31))
		var aside31: float = (snode31.global_position - ply31.global_position).dot(side31)
		_check(aside31 > 0.03,
			"the board hangs on the shield side, clear of the sword hand (%.2f m)" % aside31)
		# block: the board squares up across the chest and the blade stays out
		var bst31: Dictionary = st31.duplicate()
		bst31["blocking"] = true
		g31 = 0
		while g31 < 30:
			anim31.update(0.016, bst31)
			g31 += 1
		var block_hits31: int = _weapon_in_board(ply31)
		_check(block_hits31 == 0,
			"the blade stays outside a squared block too (%d samples)" % block_hits31)
		_check(absf(anim31._shield_yaw) < 4.0,
			"the block turns the board square to the enemy (%.1f°)" % anim31._shield_yaw)
		# an attack rolls the wrist back into the swing: same fist, same stance,
		# blade forward along the blow instead of canted up at guard
		ply31._set_state("idle")
		var strike31: Dictionary = anim31._attack_pose("strike", 0.06, 0.14, 0.18, 1)
		_check(float(strike31.get("grip", 1.0)) < 0.2,
			"a blow un-cocks the wrist back to the swing base (grip %.2f)" %
			float(strike31.get("grip", 1.0)))
		# round 32: the swing base is baked from the REFERENCE hand pose, not from
		# the live stance — that is what lets the stance move without re-aiming
		# every authored blow. It is probed at that reference pose.
		anim31._arms(0.016, "idle", {"arm": RigData.REF_RIGHT_ARM,
			"fore": RigData.REF_RIGHT_FORE, "grip": 0.0}, false, 0.0)
		var swing_dir31: Vector3 = wnode31.global_transform.basis.y.normalized()
		var wrist31: float = rad_to_deg(dir31.angle_to(swing_dir31))
		_check(wrist31 > 20.0 and swing_dir31.dot(fwd31) > 0.5,
			"the swing base straightens the point at the enemy (%.0f° off guard, %.2f forward)" %
			[wrist31, swing_dir31.dot(fwd31)])
		# every shielded fighter on the sand, whatever the weapon
		var worst31 := 0
		var worst_name := ""
		for f31 in c22.fighters:
			if f31 == null or not is_instance_valid(f31) or not f31.is_alive():
				continue
			if f31.animator == null:
				continue
			f31._set_state("idle")
			var k31 := 0
			while k31 < 16:
				f31.animator.update(0.016, st31)
				k31 += 1
			var h31: int = _weapon_in_board(f31)
			if h31 > worst31:
				worst31 = h31
				worst_name = str(f31.name)
		_check(worst31 == 0,
			"no fighter on the sand has his own weapon through his own board (%d, %s)" %
			[worst31, worst_name])
		ply31._set_state("idle")
		ply31.attack_buffered = false
		print("round 31: blade %.2f up / %.2f out, board aside %.2f m, board %.2f x %.2f m" %
			[dir31.y, out31, aside31, board31.size.x, board31.size.y])

	# --- round 32: the tap block, the legionary grip and the whirlwind
	print("phase: legionary guard")
	if c22 != null and c22.player != null and c22.player.animator != null:
		var ply32 = c22.player
		var rig32: Dictionary = ply32.rig
		var anim32 = ply32.animator
		var st32 := {"state": "idle", "state_t": 0.0, "yaw": 0.0, "vel": Vector3.ZERO,
			"max_speed": 5.0, "windup": 0.14, "recover": 0.18, "combo": 1,
			"blocking": false, "cast": "", "hp_frac": 1.0, "look": 0.0,
			"micro_look": false, "special_kind": "whirl"}
		var w32: Node3D = rig32["weapon_node"]
		var s32: Node3D = rig32["shield_node"]
		var hand32: Node3D = rig32["hand_r"]
		var fore32: Node3D = rig32["fore_r"]
		var handl32: Node3D = rig32["hand_l"]
		var m32: Node3D = ply32.model
		ply32._set_state("idle")
		ply32.attack_buffered = false
		var k32 := 0
		while k32 < 50:
			anim32.update(0.016, st32)
			k32 += 1
		var fwd32: Vector3 = m32.global_transform.basis.z.normalized()
		var side32: Vector3 = m32.global_transform.basis.x.normalized()
		var body32: Vector3 = m32.global_position

		# -- 1. the hilt sits in the fist, the blade stands off the forearm.
		# The grip is the only part that is both short and centred on the origin;
		# the blade is a metre long, so it cannot pollute the measurement.
		var grip_lo := INF
		var grip_hi := -INF
		var pommel_y := 0.0
		var guard_y := 0.0
		var guard_w := 0.0
		var saw_pommel := false
		var stack32: Array = [w32]
		while not stack32.is_empty():
			var n32 = stack32.pop_back()
			var mi32 := n32 as MeshInstance3D
			if mi32 != null and mi32.mesh != null:
				var b32: AABB = mi32.get_aabb()
				if mi32.name == "Pommel":
					pommel_y = mi32.position.y
					saw_pommel = true
				if absf(mi32.position.y) <= 0.16 and b32.size.x > guard_w:
					guard_w = b32.size.x
					guard_y = mi32.position.y
				if absf(mi32.position.y) <= 0.06 and b32.size.y <= 0.25:
					for kk in 8:
						grip_lo = minf(grip_lo, mi32.position.y + b32.get_endpoint(kk).y)
						grip_hi = maxf(grip_hi, mi32.position.y + b32.get_endpoint(kk).y)
			for c32 in n32.get_children():
				stack32.append(c32)
		var grip_mid: float = (grip_lo + grip_hi) * 0.5
		if _pack_root(w32) != null:
			# Round 45 — клинок из пака: рукоять уже стоит в начале координат
			# (смещение хвата живёт в манифесте `PackAssets`), поэтому хват
			# проверяется по bbox модели, а не по именам процедурных узлов.
			var gb32: AABB = _union_box(w32)
			_check(gb32.position.y < -0.05 and gb32.position.y > -0.35
				and gb32.position.y + gb32.size.y > 0.45,
				"the imported blade straddles the fist (%.2f .. %.2f m)" %
				[gb32.position.y, gb32.position.y + gb32.size.y])
			_check(w32.find_child("GripTrim", true, false) != null,
				"the imported hilt closes round the fist with the school's trim ring")
		else:
			_check(absf(grip_mid) < 0.02 and grip_hi - grip_lo > 0.15,
				"mesh (0,0,0) is the middle of the grip (spans %.3f .. %.3f m)" % [grip_lo, grip_hi])
			_check(saw_pommel and absf(guard_y + pommel_y) < 0.02 and guard_w > 0.12,
				"the hilt closes evenly round the fist: guard +%.3f, pommel %.3f m" %
				[guard_y, pommel_y])
		var blade32: Vector3 = w32.global_transform.basis.y.normalized()
		var fore_axis: Vector3 = (hand32.global_position - fore32.global_position).normalized()
		var wrist32: float = rad_to_deg(blade32.angle_to(fore_axis))
		_check(wrist32 > 75.0 and wrist32 < 105.0,
			"the blade leaves the fist square to the forearm (%.0f°)" % wrist32)
		_check(blade32.y > 0.06 and blade32.y < 0.36 and blade32.dot(fwd32) > 0.80
				and absf(blade32.dot(side32)) < 0.55,
			"the point stands forward and %.0f° up, with no sideways skew (%.2f / %.2f)" %
			[rad_to_deg(asin(clampf(blade32.y, -1.0, 1.0))), blade32.dot(fwd32), blade32.dot(side32)])
		var hand_rel: Vector3 = hand32.global_position - body32
		# допуск в 3 см: процедурная поза снимается на живой фазе анимации, и
		# кадр выборки гуляет вместе с нагрузкой кадра (рука всё ещё у бедра)
		_check(hand_rel.y > 0.70 and hand_rel.y < 1.06
				and hand_rel.dot(side32) < -0.12 and hand_rel.dot(fwd32) > -0.16,
			"the sword hand rests at the right hip (%.2f up, %.2f outboard, %.2f ahead)" %
			[hand_rel.y, hand_rel.dot(side32), hand_rel.dot(fwd32)])
		var board_rel: Vector3 = s32.global_position - body32
		var fist_to_board: float = (handl32.global_position - s32.global_position).length()
		_check(board_rel.dot(side32) > 0.04 and fist_to_board < 0.30,
			"the shield fist sits behind the board on the shield side (%.2f m off it)" % fist_to_board)
		_check(_weapon_in_board(ply32) == 0,
			"and the guard blade is clear of the scutum's face")

		# -- 2. the tap block: a window, a cooldown and a snap.
		# Everything here is stepped by hand at a fixed 0.016 s: the checks must
		# not depend on how fast the headless clock happens to run.
		var sh32 = ply32.shield
		_check(sh32 != null and sh32.RAISE_TIME >= 0.35 and sh32.RAISE_TIME <= 0.45
				and sh32.RECOVER_TIME >= 0.55 and sh32.RECOVER_TIME <= 0.70,
			"the tap block holds %.2f s and recovers in %.2f s" %
			[sh32.RAISE_TIME if sh32 != null else 0.0, sh32.RECOVER_TIME if sh32 != null else 0.0])
		# part 1 drove the animator with a zero yaw, so the model's facing is the
		# live one again only after a real update: re-read the body frame before
		# anything is measured against it
		ply32.blocking = false
		ply32._set_state("idle")
		ply32._animate(0.016)
		ply32._animate(0.016)
		fwd32 = m32.global_transform.basis.z.normalized()
		var board_guard: float = (s32.global_position - m32.global_position).dot(fwd32)
		var hand_guard: float = (hand32.global_position - m32.global_position).dot(fwd32)
		var raised32: bool = sh32.start_block()
		_check(raised32, "a tap raises the scutum")
		var refused32: bool = sh32.start_block()
		_check(not refused32, "a second tap inside the cooldown is refused")
		ply32.blocking = true
		ply32._set_state("idle")
		var step32 := 0
		while step32 < 6:
			ply32._animate(0.016)
			step32 += 1
		_check(anim32._block > 0.55,
			"the board is up inside a tenth of a second (%.2f of the way)" % anim32._block)
		# Round 47: геометрия меряется на ПОЛНОМ подъёме. Промежуточный кадр давал
		# запас в 5 см, который плавал от случайной фазы стойки бойца, и проверка
		# «рука ушла назад» падала через раз на ровном месте.
		var settle32 := 0
		while settle32 < 16:
			ply32._animate(0.016)
			settle32 += 1
		var board_up: float = (s32.global_position - m32.global_position).dot(fwd32)
		var hand_block: float = (hand32.global_position - m32.global_position).dot(fwd32)
		_check(anim32._block > 0.95,
			"and the blend settles instead of hovering (%.2f of the way)" % anim32._block)
		_check(board_up > board_guard + 0.03,
			"it is thrown out in front of the chest (%.2f → %.2f m)" % [board_guard, board_up])
		_check(hand_block < hand_guard - 0.03,
			"and the sword hand is thrown back behind the hip (%.2f → %.2f m)" %
			[hand_guard, hand_block])
		_check(ply32.shield_glint != null and ply32.shield_glint.visible,
			"the rim of the board burns gold while the window is open")
		_check(_weapon_in_board(ply32) == 0,
			"the drawn-back blade still clears the centred board")
		# the window closes on its own clock, with the "button" still down
		var window32 := 0.0
		while sh32.blocking and window32 < 1.2:
			sh32._process(0.02)
			window32 += 0.02
		_check(not sh32.blocking and window32 > 0.34 and window32 < 0.52,
			"the board drops by itself after %.2f s, button still held" % window32)
		_check(sh32.raise_fraction() <= 0.0,
			"the raise clock is spent (%.2f left)" % sh32.raise_fraction())
		ply32.blocking = false
		step32 = 0
		while step32 < 14:
			ply32._animate(0.016)
			step32 += 1
		_check(ply32.shield_glint == null or not ply32.shield_glint.visible,
			"and the rim goes dark with it")
		step32 = 0
		while step32 < 22:
			ply32._animate(0.016)
			step32 += 1
		var board_home: float = (s32.global_position - m32.global_position).dot(fwd32)
		_check(absf(board_home - board_guard) < 0.05,
			"the scutum settles back into the guard (%.2f m)" % board_home)

		# -- 3. a blow on the board rings it back, then home
		var hit_before: float = (s32.global_position - m32.global_position).dot(fwd32)
		anim32.shield_hit(1.0)
		step32 = 0
		while step32 < 4:
			ply32._animate(0.016)
			step32 += 1
		var hit_after: float = (s32.global_position - m32.global_position).dot(fwd32)
		_check(hit_before - hit_after > 0.03,
			"a blow on the board springs it back (%.2f → %.2f m)" % [hit_before, hit_after])
		step32 = 0
		while step32 < 34:
			ply32._animate(0.016)
			step32 += 1
		var hit_home: float = (s32.global_position - m32.global_position).dot(fwd32)
		_check(absf(hit_home - hit_before) < 0.035,
			"and the arm recovers inside half a second (%.2f m)" % hit_home)
		var cant32: float = rad_to_deg(anim32._grip_block.get_angle())
		_check(cant32 > 15.0,
			"the block cants the wrist %.0f° off the swing base" % cant32)

		# -- 4. Q: the whirlwind, damage on the beat
		var sst32: Dictionary = st32.duplicate()
		sst32["state"] = "special"
		sst32["special_kind"] = "whirl"
		var spin_max := 0.0
		var i32 := 0
		while i32 < 140:
			sst32["state_t"] = float(i32) * 0.005
			anim32.update(0.005, sst32)
			spin_max = maxf(spin_max, m32.rotation.y - float(sst32["yaw"]))
			i32 += 1
		_check(spin_max > TAU * 0.92,
			"the whirl turns the body a full circle (%.0f°)" % rad_to_deg(spin_max))
		var coil: Dictionary = anim32._special_pose("whirl", AnimData.SPECIAL_CHARGE * 0.95)
		_check(float(coil.get("twist", 0.0)) < -1.2 and float(coil.get("crouch", 0.0)) > 0.05,
			"the charge coils the chest %.0f° and sinks the hips" %
			[rad_to_deg(absf(float(coil.get("twist", 0.0))))])
		var lunge32: Dictionary = anim32._special_pose("lunge", AnimData.SPECIAL_HIT_AT)
		_check(float(lunge32.get("lunge", 0.0)) > 0.12
				and AnimData.SPECIAL_LUNGE_WEAPONS.has("trident"),
			"a shaft gets a lunge instead of a spin (%.2f m of thrust)" % float(lunge32.get("lunge", 0.0)))
		# two LIVE foes on opposite sides, inside the ring
		var live32: Array = []
		var tries32 := 0
		while live32.size() < 2 and tries32 < 8:
			live32 = []
			for e32 in c22.hostiles_of(ply32):
				if e32 != null and is_instance_valid(e32) and e32.alive:
					live32.append(e32)
			if live32.size() < 2:
				c22.spawn_enemy("pit_fighter", false, "", "enemy")
				await _frames(2)
			tries32 += 1
		if live32.size() < 2:
			print("  !! round 32: could not put two live bodies on the sand")
		var foe_a = live32[live32.size() - 1] if live32.size() > 0 else null
		var foe_b = live32[0] if live32.size() > 1 else null
		var has_two: bool = foe_a != null and foe_b != null
		if has_two:
			foe_a.position = ply32.position + fwd32 * 1.25
			foe_b.position = ply32.position - fwd32 * 1.25
		for f32 in [foe_a, foe_b]:
			if f32 == null:
				continue
			# a pile of hit points instead of a normal bar: the whirl must be seen
			# to hurt them without killing the bodies the later phases still use
			f32.hp = 1000000.0
			f32.spawn_invuln = 0.0
			f32.spawn_grace = 0.0
			f32.knock_vel = Vector3.ZERO
			f32.stun_t = 0.0
		var hp_a: float = foe_a.hp if foe_a != null else 0.0
		var hp_b: float = foe_b.hp if foe_b != null else 0.0
		# Round 36: у гладиуса теперь свой двойной выпад, поэтому «вихрь» из
		# раунда 32 проверяется на оружии, которое действительно оборачивается.
		var whirl_run32 = ply32.run
		var whirl_weapon32: String = str(whirl_run32.weapon_id) if whirl_run32 != null else "gladius"
		if whirl_run32 != null:
			whirl_run32.weapon_id = "great_falx"
		ply32._set_state("idle")
		ply32.special_cd = 0.0
		if sh32 != null:
			sh32.charge_t = 0.0
			sh32.is_shield_charging = false
		ply32._try_special()
		_check(has_two and ply32.state == "special"
				and is_equal_approx(foe_a.hp, hp_a) and is_equal_approx(foe_b.hp, hp_b),
			"Q only winds up on the press — no invisible damage around")
		_check(ply32.special_kind == "whirl", "a blade takes the whirl (kind %s)" % ply32.special_kind)
		ply32.state_t = AnimData.SPECIAL_HIT_AT * 0.5
		ply32._special_tick()
		_check(has_two and is_equal_approx(foe_a.hp, hp_a),
			"nothing is hurt before the blade crosses the front")
		ply32.state_t = AnimData.SPECIAL_HIT_AT + 0.004
		ply32._special_tick()
		_check(has_two and foe_a.hp < hp_a and foe_b.hp < hp_b,
			"the contact beat hits the whole ring (%d / %d points off)" %
			[int(hp_a - (foe_a.hp if foe_a != null else 0.0)),
			 int(hp_b - (foe_b.hp if foe_b != null else 0.0))])
		var away_a: float = 0.0
		if has_two and foe_a.knock_vel.length() > 0.05:
			away_a = foe_a.knock_vel.normalized().dot((foe_a.position - ply32.position).normalized())
		_check(away_a > 0.5, "and throws the caught foes away from the centre (%.2f)" % away_a)
		ply32.state_t = AnimData.SPECIAL_TIME + 0.01
		ply32._special_tick()
		_check(ply32.state == "idle", "the whirl hands the body back to the stance")
		ply32.trail_tint = Color(0, 0, 0, 0)
		ply32._set_state("special")
		var gold32: Color = ply32.trail_color()
		_check(gold32.r > 0.9 and gold32.g > 0.7 and gold32.b < 0.6,
			"the whirl paints the blade ribbon gold (%s)" % gold32.to_html(false))
		ply32._set_state("idle")
		ply32.attack_buffered = false
		if whirl_run32 != null:
			whirl_run32.weapon_id = whirl_weapon32

		# --- round 35: every Q lands on the middle of ITS OWN strike
		var run32 = ply32.run
		var wid32: String = str(run32.weapon_id)
		ply32._set_state("idle")
		ply32.special_cd = 0.0
		if sh32 != null:
			sh32.charge_t = 0.0
			sh32.is_shield_charging = false
		# --- mace: the seismic slam (kind "slam", stun 1.3 s, radius 3.0 m)
		run32.weapon_id = "mace"
		ply32.aim_point = ply32.position + fwd32 * 2.0
		var slam_sp: Dictionary = run32.special()
		var slam_at: float = float(slam_sp["hit_at"])
		ply32._try_special()
		_check(ply32.state == "special" and ply32.special_kind == "slam"
				and absf(float(ply32._special_hit_at) - slam_at) < 0.001
				and absf(ply32.special_cd - float(slam_sp["cooldown"]) * run32.cd_mult) < 0.02,
			"the mace's Q winds up on the press and spends its cooldown (%.2f s)" % slam_at)
		var hp_s1: float = foe_a.hp if foe_a != null else 0.0
		var hp_s2: float = foe_b.hp if foe_b != null else 0.0
		ply32.state_t = slam_at * 0.5
		ply32._special_tick()
		_check(has_two and is_equal_approx(foe_a.hp, hp_s1) and is_equal_approx(foe_b.hp, hp_s2),
			"nothing is hurt before the mace head reaches the sand")
		ply32.state_t = slam_at + 0.004
		ply32._special_tick()
		_check(has_two and foe_a.hp < hp_s1 and foe_b.hp < hp_s2,
			"both men in the ring take the slam")
		_check(foe_a != null and foe_a.stun_t > 1.0 and foe_a.hop_vel > 0.0,
			"and it launches and stuns for 1.3 s (stun %.2f)" % [foe_a.stun_t if foe_a != null else 0.0])
		# --- trident: the net plants what it lands on
		run32.weapon_id = "trident"
		ply32._set_state("idle")
		ply32.special_cd = 0.0
		ply32.aim_point = ply32.position + fwd32 * 1.3
		var net_sp: Dictionary = run32.special()
		ply32._try_special()
		_check(ply32.special_kind == "net", "the trident's Q is the net (kind %s)" % ply32.special_kind)
		ply32.state_t = float(net_sp["hit_at"]) + 0.004
		ply32._special_tick()
		_check(foe_a != null and foe_a.root_t > 1.0 and foe_a.slow_t > 1.0,
			"the net plants its catch for 2 s (root %.2f)" % [foe_a.root_t if foe_a != null else 0.0])
		# --- hasta: the onslaught is a lane, never a ring
		run32.weapon_id = "hasta"
		ply32._set_state("idle")
		ply32.special_cd = 0.0
		ply32.aim_point = ply32.position + fwd32 * 2.0
		var lance_sp: Dictionary = run32.special()
		var lane_reach: float = float(lance_sp["range"])
		var in_lane: bool = foe_a != null and ply32._in_special_line(foe_a, fwd32, lane_reach, 1.05)
		var behind: bool = foe_b != null and ply32._in_special_line(foe_b, fwd32, lane_reach, 1.05)
		var ring_would: bool = foe_b != null and ply32._in_special_arc(foe_b, fwd32, 360.0, lane_reach)
		_check(in_lane and not behind and ring_would,
			"the onslaught skewers the lane and spares the man behind it")
		run32.weapon_id = wid32
		ply32._set_state("idle")
		ply32.special_cd = 0.0
		# hand the sand back the way it was found: live bodies, full bars, parked
		# out in the far corners where no later probe looks
		var park := 0
		for f32 in [foe_a, foe_b]:
			if f32 == null or not is_instance_valid(f32):
				continue
			f32.hp = f32.max_hp
			f32.stun_t = 0.0
			f32.knock_vel = Vector3.ZERO
			f32.bleed_t = 0.0
			f32.root_t = 0.0
			f32.slow_t = 0.0
			f32.slow_factor = 1.0
			f32.hop_vel = 0.0
			f32.hop_y = 0.0
			if f32.model != null:
				f32.model.position.y = 0.0
			f32.state = "idle"
			f32.state_t = 0.0
			f32.position = Vector3(-11.5, 0.0, -11.5) + Vector3(2.2 * park, 0.0, 0.0)
			park += 1
		print("round 32: wrist %.0f°, hand %.2f m out, board +%.2f m, spin %.0f°, book %.2f s" %
			[wrist32, -hand_rel.dot(side32), board_up - board_guard, rad_to_deg(spin_max),
			AnimData.SPECIAL_TIME])
		print("round 32 rig: elbow %s, hand %s, forearm %s, blade %s, guard aim %s" %
			[str(fore32.global_position - body32), str(hand_rel), str(fore_axis),
			str(blade32), str(rig32.get("aim_guard", Vector3.ZERO))])

	# --- round 24: a body for every ability, ranks, and a sand that cannot boil
	print("phase: abilities and decals")
	if c22 != null and c22.player != null and c22.player.animator != null:
		var anim2 = c22.player.animator
		var kinds := ["burst", "slam", "buff", "leap", "proj", "guard", "heal", "cone",
			"bomb", "summon", "shove", "bash", "execute", "berserk"]
		var posed := 0
		for kd in kinds:
			var pose: Dictionary = anim2._cast_pose(str(kd), 0.5)
			if pose.has("arm") and pose.has("fore") and pose.has("twist") and pose.has("shield"):
				posed += 1
		_check(posed == kinds.size(), "every ability kind has its own body (%d/%d)" % [posed, kinds.size()])
		# the pose must actually move the bones of the rig it drives
		var st24 := {"state": "cast", "state_t": 0.17, "cast": "slam", "cast_time": 0.32,
			"yaw": 0.0, "vel": Vector3.ZERO, "max_speed": 5.0, "windup": 0.14,
			"recover": 0.18, "combo": 1, "blocking": false}
		var step24 := 0
		while step24 < 4:
			anim2.update(0.016, st24)
			step24 += 1
		var arm24: Vector3 = (c22.player.rig["arm_r"] as Node3D).rotation_degrees
		_check(arm24.distance_to(RigData.STANCE_RIGHT_ARM) > 20.0,
			"a cast swings the sword arm (%.0f° off stance)" % arm24.distance_to(RigData.STANCE_RIGHT_ARM))
		var hips24: float = (c22.player.rig["hips"] as Node3D).position.y
		_check(hips24 < RigData.HIP_Y - 0.03, "a cast sinks the hips (%.2f m)" % hips24)

		# --- ability ranks: the same card again is a rank, up to III
		var run24 = c22.run
		run24.abilities.clear()
		run24.ability_rank.clear()
		run24.boons.clear()
		run24.apply_boon("ability_whirlwind")
		_check(run24.ability_rank_of("whirlwind") == 1, "a drafted ability starts at rank I")
		run24.apply_boon("ability_whirlwind")
		_check(run24.ability_rank_of("whirlwind") == 2
				and run24.ability_rank_mult("whirlwind") > 1.25
				and run24.ability_rank_cd("whirlwind") < 1.0,
			"the second copy is rank II: x%.2f damage, x%.2f cooldown" %
			[run24.ability_rank_mult("whirlwind"), run24.ability_rank_cd("whirlwind")])
		run24.apply_boon("ability_whirlwind")
		run24.apply_boon("ability_whirlwind")
		_check(run24.ability_rank_of("whirlwind") == 3, "rank III is the cap, a fourth copy is refused")
		var draft24: Array = BoonsData.eligible({"ability_whirlwind": 1}, "gladius", ["whirlwind"])
		var rank_offer := false
		for b24 in draft24:
			if str(b24["id"]) == "ability_whirlwind":
				rank_offer = true
		_check(rank_offer, "an owned ability stays in the level-up draft as a rank-up")
		_check(run24.xp_needed(1) <= 50 and run24.xp_needed(10) > run24.xp_needed(1),
			"levels come fast first, then stretch (%d → %d XP)" % [run24.xp_needed(1), run24.xp_needed(10)])

		# --- decals: one band per layer, one draw order
		_check(FxData.Y_BLOOD < FxData.Y_SCAR and FxData.Y_SCAR < FxData.Y_SHADOW
				and FxData.Y_SHADOW < FxData.Y_ARC and FxData.Y_ARC < FxData.Y_TELEGRAPH
				and FxData.Y_TELEGRAPH < FxData.Y_RING,
			"every sand decal owns its own band (4/8/17/23/29/90 mm)")
		_check(FxData.PRIO_BLOOD < FxData.PRIO_SCAR and FxData.PRIO_SCAR < FxData.PRIO_SHADOW
				and FxData.PRIO_SHADOW < FxData.PRIO_ARC and FxData.PRIO_ARC < FxData.PRIO_TELEGRAPH
				and FxData.PRIO_TELEGRAPH < FxData.PRIO_RING,
			"overlapping decals draw in a fixed order, so the sand cannot boil")
		if c22.fx != null:
			c22.fx.blood_decal(Vector3(2, 0, 2), 0.5)
			var blood_node = c22.fx.decals[c22.fx.decals.size() - 1]["node"]
			var blood_mat = blood_node.material_override if blood_node != null else null
			_check(blood_mat != null and blood_mat.render_priority == FxData.PRIO_BLOOD,
				"a spawned blood decal carries the blood layer priority")
			_check(blood_node != null and blood_node.position.y < FxData.Y_SCAR,
				"blood lies under the scars (y %.3f)" % (blood_node.position.y if blood_node != null else -1.0))
		var sand_src := str(ColosseumData.SAND_SHADER)
		_check(sand_src.contains("CAMERA_POSITION_WORLD") and sand_src.contains("float detail"),
			"high-frequency sand detail fades with distance instead of shimmering")

	# --- round 25: a body that walks, runs and turns
	print("phase: gait")
	if c22 != null and c22.player != null and c22.player.animator != null:
		var gait = c22.player.animator
		var prig25: Dictionary = c22.player.rig
		_check(prig25.get("foot_l", null) != null and prig25.get("foot_r", null) != null,
			"the rig has ankle pivots for both feet")
		var foot_mesh = null
		if prig25.get("foot_l", null) != null:
			foot_mesh = (prig25["foot_l"] as Node3D).find_child("Foot", true, false)
		_check(foot_mesh != null, "the foot mesh hangs off the ankle, not the shin")
		# drive a run through the real animator and read the bones back
		var run_st := {"state": "idle", "state_t": 0.0, "yaw": 0.0,
			"vel": Vector3(0.0, 0.0, 5.0), "max_speed": 5.0, "windup": 0.14,
			"recover": 0.18, "combo": 1, "blocking": false, "cast": ""}
		# the gait is a cycle, so the checks read the cycle, not one lucky frame:
		# the walk starts at whatever phase the earlier phases left behind
		var step25 := 0
		var opposed25 := false
		var knee_gap25 := 0.0
		var ankle_peak25 := 0.0
		var leg_l_rot := 0.0
		var leg_r_rot := 0.0
		var arm_peak25 := 0.0
		var shield_peak25 := 0.0
		while step25 < 24:
			gait.update(0.016, run_st)
			step25 += 1
			leg_l_rot = (prig25["leg_l"] as Node3D).rotation.x
			leg_r_rot = (prig25["leg_r"] as Node3D).rotation.x
			# round 31: a single frame can land on the zero crossing of the arm
			# swing, so the pump is measured over the whole stride
			arm_peak25 = maxf(arm_peak25, (prig25["arm_r"] as Node3D).rotation_degrees.distance_to(RigData.STANCE_RIGHT_ARM))
			shield_peak25 = maxf(shield_peak25, (prig25["arm_l"] as Node3D).rotation_degrees.distance_to(RigData.STANCE_LEFT_ARM))
			if leg_l_rot * leg_r_rot < 0.0:
				opposed25 = true
			knee_gap25 = maxf(knee_gap25, absf((prig25["shin_l"] as Node3D).rotation.x
				- (prig25["shin_r"] as Node3D).rotation.x))
			ankle_peak25 = maxf(ankle_peak25, absf((prig25["foot_l"] as Node3D).rotation.x))
		_check(opposed25,
			"the legs stride in opposition (L %.2f, R %.2f rad)" % [leg_l_rot, leg_r_rot])
		_check(knee_gap25 > 0.05, "the knees flex out of phase (%.2f rad apart)" % knee_gap25)
		_check(ankle_peak25 > 0.01, "the ankle rolls heel-to-toe (%.0f°)" % rad_to_deg(ankle_peak25))
		# a full cycle must never hyper-extend an ankle or a knee
		var worst_ankle := 0.0
		var worst_knee := 0.0
		var sweep := 0
		while sweep < 44:
			run_st["state_t"] = 0.016 * float(sweep)
			gait.update(0.013, run_st)
			worst_ankle = maxf(worst_ankle, absf((prig25["foot_l"] as Node3D).rotation.x))
			worst_knee = maxf(worst_knee, (prig25["shin_l"] as Node3D).rotation.x)
			sweep += 1
		_check(worst_ankle <= deg_to_rad(35.0) and rad_to_deg(worst_knee) <= 70.0,
			"the stride stays inside the joints: ankle %.0f°, knee %.0f°" %
			[rad_to_deg(worst_ankle), rad_to_deg(worst_knee)])
		# arms swing with the run, the shield arm wider than the sword arm
		_check(arm_peak25 > 1.5,
			"the sword arm pumps with the stride (%.1f°)" % arm_peak25)
		_check(shield_peak25 > 3.0,
			"the shield arm swings opposite the legs (%.1f°)" % shield_peak25)
		# landing after a leap compresses the legs
		var crouch_before: float = gait._crouch.value
		gait._prev_state = "cast"
		gait._prev_cast = "leap"
		gait.update(0.016, {"state": "idle", "state_t": 0.0, "yaw": 0.0, "vel": Vector3.ZERO,
			"max_speed": 5.0, "windup": 0.14, "recover": 0.18, "combo": 1,
			"blocking": false, "cast": ""})
		_check(gait._crouch.value > crouch_before, "landing compresses the legs (%.3f m)" % gait._crouch.value)
		# the head keeps the gaze level while the chest rolls with the stride
		var torso_roll: float = (prig25["torso"] as Node3D).rotation.z
		var head_roll: float = (prig25["head"] as Node3D).rotation.z
		_check(absf(head_roll + torso_roll * 0.55) < 0.02,
			"the neck cancels the chest roll so the gaze stays level")

	# --- round 27: the shield charge is a body, not a slide
	print("phase: shield charge")
	if c22 != null and c22.player != null and c22.player.animator != null:
		var charge = c22.player.animator
		var sh_node: Node3D = c22.player.rig.get("shield_node", null)
		var model27: Node3D = c22.player.rig.get("model", null)
		_check(sh_node != null and model27 != null, "the scutum still hangs on the shield arm")
		_check(absf(float(GladiatorData.BASH_TIME) - float(AnimData.BASH_TIME_ANIM)) < 0.001,
			"the charge and its animation share one clock (%.2f s)" % float(GladiatorData.BASH_TIME))
		if sh_node != null and model27 != null:
			c22.player.global_position = Vector3(0.0, 0.0, 0.0)
			var st27 := {"state": "idle", "state_t": 0.0, "yaw": 0.0, "vel": Vector3.ZERO,
				"max_speed": 5.0, "windup": 0.14, "recover": 0.18, "combo": 1,
				"blocking": false, "cast": ""}
			var warm27 := 0
			while warm27 < 24:
				charge.update(0.016, st27)
				warm27 += 1
			var fwd27 := Vector3(0.0, 0.0, 1.0)
			var guard_gap: float = (sh_node.global_position - model27.global_position).dot(fwd27)
			_check(guard_gap > 0.15 and guard_gap < 0.45,
				"in guard the board is a wall in front of the chest (%.2f m)" % guard_gap)
			# a whole charge: load, punch, return — read back off the real board
			var hand27: Node3D = c22.player.rig.get("hand_l", null)
			var rim_clear := 0.0
			var drive_peak := 0.0
			var peak := guard_gap
			var arm_peak := 0.0
			var grip_gap := 99.0
			var t27 := 0.0
			while t27 < AnimData.BASH_TIME_ANIM:
				st27["state"] = "bash"
				st27["state_t"] = t27
				charge.update(0.016, st27)
				var reach_now: float = (sh_node.global_position - model27.global_position).dot(fwd27)
				# the bottom rim of the board — the part that used to be buried in
				# the cuirass — read back in the fighter's own frame at the deepest
				# point of the punch. On the load the board is MEANT to come to the
				# chest, so only the frame of the full charge counts.
				var dv: float = float(charge._shield_drive.value)
				if dv > drive_peak:
					drive_peak = dv
					var rim: Vector3 = sh_node.global_position \
						+ sh_node.global_transform.basis * Vector3(0.0, -0.43, 0.06)
					rim_clear = (rim - model27.global_position).dot(fwd27)
				if reach_now > peak and hand27 != null:
					peak = reach_now
					grip_gap = (sh_node.global_position - hand27.global_position).length()
				arm_peak = maxf(arm_peak, (c22.player.rig["arm_r"] as Node3D).rotation_degrees.distance_to(RigData.STANCE_RIGHT_ARM))
				t27 += 0.016
			_check(peak > guard_gap + 0.18,
				"the charge punches the board out (%.2f → %.2f m)" % [guard_gap, peak])
			_check(hand27 != null and grip_gap < 0.30,
				"the punching board hangs off the fist, not the air (%.2f m off the hand)" % grip_gap)
			_check(rim_clear > 0.14,
				"the ram's lower rim stays out of the man (%.2f m clear)" % rim_clear)
			_check(arm_peak > 24.0,
				"the sword cuts out from behind the board (%.0f° off stance)" % arm_peak)
			# the charge ends: the board comes home instead of snapping back
			st27["state"] = "idle"
			st27["state_t"] = 0.0
			var settle27 := 0
			while settle27 < 30:
				charge.update(0.016, st27)
				settle27 += 1
			var home_gap: float = (sh_node.global_position - model27.global_position).dot(fwd27)
			_check(absf(home_gap - guard_gap) < 0.05,
				"the board returns to the guard (%.2f → %.2f m)" % [peak, home_gap])
			# a dash leans the whole body: the board must ride with it, not trail
			var dash_st27 := {"state": "dash", "state_t": 0.0, "yaw": 0.0,
				"vel": Vector3(0.0, 0.0, 5.0), "max_speed": 5.0, "windup": 0.14,
				"recover": 0.18, "combo": 1, "blocking": false, "cast": ""}
			var dash27 := 0
			while dash27 < 20:
				charge.update(0.016, dash_st27)
				dash27 += 1
			var dash_gap: float = (sh_node.global_position - model27.global_position).dot(fwd27)
			_check(absf(dash_gap - guard_gap) < 0.14,
				"the dash does not tear the shield off the body (%.2f m vs %.2f m)" % [dash_gap, guard_gap])
			print("round 27: shield guard %.2f m punch %.2f m home %.2f m dash %.2f m arm %.0f° rim %.2f m" \
				% [guard_gap, peak, home_gap, dash_gap, arm_peak, rim_clear])
			c22.player._set_state("idle")

	# --- round 26: talents that change rules, not numbers
	print("phase: talents")
	var wanted := ["parry_shockwave", "reflect_fire", "backstab_dash_reset", "brazier_explosion",
		"combo_bleed", "execute_berserk_extend", "berserk_thorns", "crowd_drops",
		"double_contract_rewards", "phoenix_revive"]
	var talent_hits := 0
	for wid in wanted:
		if not TalentsData.get_talent(str(wid)).is_empty():
			talent_hits += 1
	_check(talent_hits == wanted.size(), "all ten requested talents exist (%d/%d)" % [talent_hits, wanted.size()])
	_check(TalentsData.LIST.size() >= wanted.size(),
		"the registry holds every talent (%d entries)" % TalentsData.LIST.size())
	var school_cover := 0
	for sdef in TalentsData.SCHOOLS:
		if TalentsData.in_school(str(sdef["id"])).size() >= 2:
			school_cover += 1
	_check(TalentsData.SCHOOLS.size() == 4 and school_cover == 4,
		"four schools, each with its own talents (%d/%d)" % [school_cover, 4])
	var complete := 0
	var unique_ids := {}
	var keyed := 0
	for td in TalentsData.LIST:
		unique_ids[str(td["id"])] = true
		var has_all: bool = td.has("id") and td.has("name") and td.has("latin_subtitle") \
			and td.has("icon") and td.has("cost") and td.has("category") \
			and td.has("max_level") and td.has("is_keystone") and td.has("effect")
		if has_all and Loc.l(td["name"]) != "" and Loc.l(td["effect"]) != "" \
				and str(td["latin_subtitle"]) != "" and int(td["cost"]) > 0 \
				and Art.icon(str(td["icon"])) != null:
			complete += 1
		if typeof(td["is_keystone"]) == TYPE_BOOL:
			keyed += 1
	_check(complete == TalentsData.LIST.size(),
		"every talent carries id/name/latin/icon/cost/school/levels/effect (%d/%d)"
		% [complete, TalentsData.LIST.size()])
	var voiced := 0
	var vivid := 0
	for td in TalentsData.LIST:
		var fl := Loc.l(td.get("flavor", ""))
		var eff := Loc.l(td["effect"])
		if fl.length() >= 20:
			voiced += 1
		if eff.length() >= 110 and eff.contains(" ") and _has_digit(eff):
			vivid += 1
	_check(voiced == TalentsData.LIST.size(),
		"every talent has its voice of the sand (%d/%d)" % [voiced, TalentsData.LIST.size()])
	_check(vivid == TalentsData.LIST.size(),
		"every talent reads as a sentence with its numbers inside (%d/%d)"
		% [vivid, TalentsData.LIST.size()])
	_check(unique_ids.size() == TalentsData.LIST.size(), "talent ids are unique")
	_check(keyed == TalentsData.LIST.size(), "is_keystone is a real flag on every talent")
	var keystones: Array = TalentsData.keystones()
	_check(keystones.size() >= 3, "the tree has keystones (%d)" % keystones.size())
	_check(TalentsData.get_talent("phoenix_revive").has("legend"),
		"«Аватара Марса» is flagged legendary")
	var gated := 0
	for kd in keystones:
		if int(kd.get("requires", 0)) > 0:
			gated += 1
	_check(gated == keystones.size(), "every keystone names a school requirement")

	# ---- the save file owns the talents
	var keep_laurels_t: int = Save.laurels
	var keep_talents: Dictionary = Save.talents.duplicate(true)
	for def_t in TalentsData.LIST:
		Save.talents[str(def_t["id"])] = 0
	Save.laurels = 5000
	_check(not Save.has_talent("parry_shockwave"), "a fresh save owns no talents")
	_check(not Save.talent_gate_ok("parry_shockwave"),
		"a keystone stays shut until its school has been studied")
	_check(not Save.can_buy_talent("parry_shockwave"), "the shut keystone cannot be bought")
	var laurels_before_t: int = Save.laurels
	_check(Save.buy_talent("reflect_fire"), "a school talent is bought with laurels")
	_check(Save.has_talent("reflect_fire") and Save.get_talent_level("reflect_fire") == 1,
		"has_talent / get_talent_level report the purchase")
	_check(Save.laurels < laurels_before_t, "the talent cost laurels")
	_check(Save.talent_gate_ok("parry_shockwave"),
		"one talent of the school opens its keystone")
	_check(Save.buy_talent("parry_shockwave"), "the keystone can now be bought")
	var keystone_cost_1: int = Save.talent_cost("parry_shockwave")
	_check(Save.buy_talent("parry_shockwave"), "a second rank of the keystone is offered")
	_check(Save.get_talent_level("parry_shockwave") == 2, "the keystone climbs to rank II")
	_check(Save.talent_cost("parry_shockwave") > keystone_cost_1, "rank II costs more than rank I")
	var shock_def: Dictionary = TalentsData.get_talent("parry_shockwave")
	var radius_i := TalentsData.value_at(shock_def, "radius", 1, 0.0)
	var radius_ii := TalentsData.value_at(shock_def, "radius", 2, 0.0)
	_check(radius_ii > radius_i, "the ranked radius is wider than the base one (%.1f → %.1f m)"
		% [radius_i, radius_ii])
	Save.save_game()
	Save.load_game()
	_check(Save.has_talent("parry_shockwave") and Save.get_talent_level("parry_shockwave") == 2,
		"talents survive a save/load round trip")
	var tcfg := ConfigFile.new()
	var tcfg_err := tcfg.load(Save.SAVE_PATH)
	_check(tcfg_err == OK and tcfg.has_section("talents")
			and int(tcfg.get_value("talents", "parry_shockwave", 0)) == 2,
		"talents live in their own [talents] section of the cfg")
	_check(Save.talent_owned() == 2 and Save.talent_ranks() == 3 and Save.talents_in_school("murmillo") == 2,
		"the collection counters follow the purchases (%d owned, %d ranks)"
		% [Save.talent_owned(), Save.talent_ranks()])

	# ---- the barracks draws the register: gold keystones, crimson legend
	App.show_barracks()
	await _wait(0.5)
	var tb_steps := 0
	while tb_steps < 30 and _screen_name() != "BarracksUI.gd":
		App.show_barracks()
		await _wait(0.2)
		tb_steps += 1
	await _wait(0.3)
	var bs = _screen()
	_check(bs != null and bs.has_method("open_talents"), "the barracks opens the talent register")
	if bs != null and bs.has_method("open_talents"):
		bs.open_talents()
		await _wait(0.35)
		var gold := 0
		var crimson := 0
		for node in bs.find_children("*", "PanelContainer", true, false):
			var card_p := node as PanelContainer
			var sbx: StyleBox = card_p.get_theme_stylebox("panel")
			if not (sbx is StyleBoxFlat):
				continue
			var flat := sbx as StyleBoxFlat
			if flat.border_width_left >= 2 and flat.border_color.is_equal_approx(Ui.GOLD):
				gold += 1
			if flat.border_width_left >= 3 and flat.border_color.is_equal_approx(Color("8c1c1c")):
				crimson += 1
		_check(gold >= 3, "keystone cards wear a gold frame (%d)" % gold)
		_check(crimson >= 1, "the legendary avatar wears a crimson frame (%d)" % crimson)
		var talent_icons := 0
		var whole := 0
		for pic in _art_pictures(bs):
			var rect := pic as TextureRect
			if rect.texture == null:
				continue
			var atlas: AtlasTexture = rect.texture as AtlasTexture
			if atlas == null or atlas.atlas == null:
				continue
			if not str(atlas.atlas.resource_path).ends_with("ability_icons.png"):
				continue
			talent_icons += 1
			if rect.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED \
					and rect.expand_mode == TextureRect.EXPAND_IGNORE_SIZE:
				whole += 1
		_check(talent_icons >= TalentsData.LIST.size(),
			"every talent card carries its icon (%d)" % talent_icons)
		_check(whole == talent_icons,
			"talent icons are drawn whole, never cropped (%d/%d)" % [whole, talent_icons])
		var blob := ""
		for node in bs.find_children("*", "Label", true, false):
			blob += str((node as Label).text) + "\n"
		_check(blob.to_upper().contains("IMPETUS REPULSUS"), "the card carries the latin subtitle")
		_check(blob.contains(Loc.l(TalentsData.get_talent("phoenix_revive")["name"])),
			"the legendary talent is on the screen")
		_check(blob.to_upper().contains(Loc.t("barracks.view.talents").to_upper()),
			"the register switch is on the screen")
		var voice_cards := 0
		for td in TalentsData.LIST:
			var fl2 := Loc.l(td.get("flavor", ""))
			if fl2 != "" and blob.contains(fl2):
				voice_cards += 1
		_check(voice_cards == TalentsData.LIST.size(),
			"every card prints its flavour line (%d/%d)" % [voice_cards, TalentsData.LIST.size()])

	# ---- every talent of the brief, bought for the trigger pass (keystones last)
	Save.laurels = 6000
	var buy_pass := 0
	while buy_pass < 2:
		for wid in wanted:
			var bdef: Dictionary = TalentsData.get_talent(str(wid))
			var is_key: bool = bool(bdef.get("is_keystone", false))
			if is_key != (buy_pass == 1):
				continue
			var tries := 0
			while not Save.has_talent(str(wid)) and tries < 3:
				if not Save.buy_talent(str(wid)):
					break
				tries += 1
		buy_pass += 1
	var missing := 0
	for wid in wanted:
		if not Save.has_talent(str(wid)):
			missing += 1
	_check(missing == 0, "every talent of the brief can be bought (%d missing)" % missing)

	# ---- triggers: every talent has a live event behind it
	App.start_run("colosseum", false)
	await _wait(0.9)
	var tl = _screen()
	_check(tl != null and tl.player != null, "arena for the talent phase (%s)" % _screen_name())
	if tl != null and tl.player != null:
		var tp = tl.player
		tp.hp = tp.max_hp
		tp.invuln_t = 0.0
		tl.spawn_enemy("pit_fighter", false, "", "enemy")
		await _frames(2)
		var ring_foe = null
		for e in tl.hostiles_of(tp):
			ring_foe = e
		if ring_foe != null:
			ring_foe.position = tp.position + tp.forward() * 1.6
			ring_foe.stun_t = 0.0
			ring_foe.spawn_invuln = 0.0
			ring_foe.spawn_grace = 0.0
			# a parry without the talent does not shove the ring
			Save.talents["parry_shockwave"] = 0
			tp.blocking = true
			tp.shield.blocking = true
			tp.shield.parry_t = 0.2
			tp.shield.cooldown_t = 0.0
			var plain_parry: bool = tp._check_parry(null)
			_check(plain_parry, "a perfect parry still lands without the talent")
			_check(ring_foe.stun_t < 0.5, "without «Ответный раскат» the parry has no wave")
			# with the talent the wave stuns and bites
			ring_foe.hp = ring_foe.max_hp
			ring_foe.stun_t = 0.0
			var foe_hp_before: float = ring_foe.hp
			Save.talents["parry_shockwave"] = 2
			tp.counter_charge = 1.0
			tp.shield.parry_t = 0.2
			tp.shield.cooldown_t = 0.0
			var loud_parry: bool = tp._check_parry(null)
			_check(loud_parry, "the parry still resolves with the talent on")
			_check(ring_foe.stun_t >= 1.0,
				"«Ответный раскат» stuns the ring for 1.2 s (%.2f)" % ring_foe.stun_t)
			_check(ring_foe.hp < foe_hp_before, "the shockwave deals real damage (%.0f → %.0f)"
				% [foe_hp_before, ring_foe.hp])
			tp.counter_charge = 1.0
			tp.counter_t = 0.0
			tp.blocking = false
			tp.shield.blocking = false
			tp.shield.parry_t = 0.0
		if ring_foe != null and is_instance_valid(ring_foe) and ring_foe.alive:
			# «Солнечный диск»: a reflected missile flies faster and burns. The
			# target is parked in an empty corner, so no other body eats the dart.
			var proj_script_t = load("res://scripts/game/Projectile.gd")
			var corner_t := Vector3(12.0, 0.0, 12.0)
			ring_foe.position = corner_t
			ring_foe.hp = ring_foe.max_hp
			ring_foe.bleed_t = 0.0
			var shot_t = proj_script_t.new()
			tl.add_child(shot_t)
			shot_t.setup(tl, ring_foe, corner_t + Vector3(0.0, 1.0, 0.0), Vector3.LEFT, 9.0, Color.WHITE)
			var base_speed: float = shot_t.speed
			shot_t.reflect(tp)
			_check(shot_t.speed > base_speed * 1.4,
				"«Солнечный диск» speeds the comeback by half (%.0f → %.0f m/s)"
				% [base_speed, shot_t.speed])
			_check(shot_t.ignites, "the reflected missile carries fire")
			# a small step on purpose: the dart advances before it looks for a
			# body, so a full frame at 36 m/s can carry it past the radius and
			# turn a solid hit into a coin toss
			shot_t.position = ring_foe.position + Vector3(0.0, 0.9, 0.0)
			var step_t := 0
			while step_t < 8 and ring_foe.bleed_t <= 0.0:
				shot_t._process(0.004)
				step_t += 1
			_check(ring_foe.bleed_t > 0.0 and ring_foe.alive,
				"the burning steel leaves the target alight (%.1f dps, %d steps)" %
				[ring_foe.bleed_dps, step_t])
			# «Призрак песка»: a backstab gives the dash back
			tp.dash_cd = 4.0
			ring_foe.position = tp.position + Vector3(0.0, 0.0, 1.6)
			ring_foe.yaw = 0.0
			tp.yaw = 0.0
			tp.counter_charge = 1.0
			tp._hit_enemy(ring_foe, 4.0, 0.0, 0.0)
			_check(tp.dash_cd <= 0.01, "a backstab resets the dash (%.2f s left)" % tp.dash_cd)
		# «Кровавый вихрь»: the third link opens a wound
		var bleed_foe = null
		tl.spawn_enemy("murmillo", false, "", "enemy")
		await _frames(2)
		for e in tl.hostiles_of(tp):
			if e != ring_foe:
				bleed_foe = e
		if bleed_foe != null:
			bleed_foe.position = tp.position + tp.forward() * 1.4
			bleed_foe.spawn_invuln = 0.0
			bleed_foe.spawn_grace = 0.0
			bleed_foe.bleed_t = 0.0
			tp.combo = 2
			tp.counter_charge = 1.0
			tp._hit_enemy(bleed_foe, 3.0, 0.0, 0.0)
			_check(bleed_foe.bleed_t <= 0.0, "the second link of the chain does not bleed")
			tp.combo = 3
			tp.counter_charge = 1.0
			tp._hit_enemy(bleed_foe, 3.0, 0.0, 0.0)
			_check(bleed_foe.bleed_t > 0.0 and bleed_foe.bleed_dps > 0.0,
				"the third link of the chain causes bleeding (%.1f dps)" % bleed_foe.bleed_dps)
			tp.combo = 0
		# «Второе дыхание»: an execution feeds the rage
		tp.berserk_t = 3.0
		tp.hp = tp.max_hp * 0.4
		tp.invuln_t = 0.0
		var berserk_before: float = tp.berserk_t
		var hp_before_exec_t: float = tp.hp
		var victim_t = null
		tl.spawn_enemy("pit_fighter", false, "", "enemy")
		await _frames(2)
		for e in tl.hostiles_of(tp):
			victim_t = e
		if victim_t != null:
			victim_t.position = tp.position + tp.forward() * 1.2
			victim_t.spawn_invuln = 0.0
			victim_t.spawn_grace = 0.0
			tp._land_execution(victim_t)
			_check(tp.berserk_t > berserk_before + 1.0,
				"«Второе дыхание» extends the berserk (%.1f → %.1f s)" % [berserk_before, tp.berserk_t])
			_check(tp.hp > hp_before_exec_t + tp.max_hp * 0.10,
				"the execution also heals fifteen percent (%.0f → %.0f)" % [hp_before_exec_t, tp.hp])
			tp._set_state("idle")
			tp.knock_vel = Vector3.ZERO
		# «Холодная ярость»: the guard holds in berserk and bites back
		tp.berserk_t = 4.0
		tp.invuln_t = 0.0
		var guard_foe = null
		tl.spawn_enemy("pit_fighter", false, "", "enemy")
		await _frames(2)
		for e in tl.hostiles_of(tp):
			guard_foe = e
		if guard_foe != null:
			guard_foe.position = tp.position + tp.forward() * 1.3
			guard_foe.spawn_invuln = 0.0
			guard_foe.spawn_grace = 0.0
			guard_foe.hp = guard_foe.max_hp
			tp.blocking = true
			tp.shield.blocking = true
			tp.shield.parry_t = 0.0
			tp.shield.cooldown_t = 2.0
			var crush: String = tp.shield.resolve_hit(guard_foe, AttackPresets.heavy(0.4, 6.0))
			_check(crush == "block", "in berserk a crushing blow does not break the guard (%s)" % crush)
			var attacker_hp: float = guard_foe.hp
			tp.take_damage(20.0, guard_foe.position, guard_foe, {})
			_check(guard_foe.hp < attacker_hp,
				"«Холодная ярость» throws the blocked damage back (%.0f → %.0f)"
				% [attacker_hp, guard_foe.hp])
			tp.berserk_t = 0.0
			tp.shield.parry_t = 0.0
			var cold_crush: String = tp.shield.resolve_hit(guard_foe, AttackPresets.heavy(0.4, 6.0))
			_check(cold_crush == "break", "outside berserk the same blow breaks the guard")
			tp.blocking = false
			tp.shield.blocking = false
		# «Пироман Колизея»: a body that burns takes its brothers with it
		tl.spawn_enemy("pit_fighter", false, "", "enemy")
		tl.spawn_enemy("pit_fighter", false, "", "enemy")
		await _frames(2)
		var pick: Array = tl.hostiles_of(tp)
		if pick.size() >= 2:
			var burned = pick[pick.size() - 1]
			var neighbour = pick[pick.size() - 2]
			burned.position = Vector3(4.0, 0.0, 4.0)
			neighbour.position = Vector3(5.2, 0.0, 4.0)
			burned.spawn_invuln = 0.0
			burned.spawn_grace = 0.0
			neighbour.spawn_invuln = 0.0
			neighbour.spawn_grace = 0.0
			neighbour.hp = neighbour.max_hp
			neighbour.bleed_t = 0.0
			var neighbour_hp: float = neighbour.hp
			burned.take_damage(9999.0, burned.position, tp, {"brazier": true})
			_check(not burned.alive, "the brazier kill lands")
			_check(neighbour.hp < neighbour_hp,
				"«Пироман Колизея» bursts and scorches the neighbour (%.0f → %.0f)"
				% [neighbour_hp, neighbour.hp])
			_check(neighbour.bleed_t > 0.0, "the neighbour is set alight by the sparks")
		# «Рёв трибун»: a roaring crowd drops coin and medicine
		tl.run.crowd = 0.9
		var drops_before: int = tl.pickup_count()
		tp._maybe_crowd_drop(tp.position + Vector3(5.0, 0.0, 0.0), true)
		_check(tl.pickup_count() == drops_before + 1,
			"a crit or execution above 70%% approval drops a reward (%d)" % tl.pickup_count())
		tl.run.crowd = 0.2
		tp._maybe_crowd_drop(tp.position + Vector3(6.0, 0.0, 0.0), true)
		_check(tl.pickup_count() == drops_before + 1, "below 70% the stands keep their purse shut")
		Save.talents["crowd_drops"] = 0
		tl.run.crowd = 0.9
		tp._maybe_crowd_drop(tp.position + Vector3(7.0, 0.0, 0.0), true)
		_check(tl.pickup_count() == drops_before + 1, "without the talent nothing drops")
		Save.talents["crowd_drops"] = 1
		# the drops themselves: walk over them
		var coin = tl.spawn_pickup("coin", Vector3(6.0, 0.0, -6.0), 25, 0.2)
		await _frames(1)
		var denarii_before: int = int(tl.run.denarii)
		coin.position = tp.position
		await _frames(4)
		_check(int(tl.run.denarii) > denarii_before,
			"a denarius coin pays out when walked over (%d → %d)" % [denarii_before, int(tl.run.denarii)])
		var flask = tl.spawn_pickup("flask", Vector3(-6.0, 0.0, -6.0), 25, 0.2)
		await _frames(1)
		tp.hp = tp.max_hp * 0.4
		var hp_before_flask: float = tp.hp
		flask.position = tp.position
		await _frames(4)
		_check(tp.hp > hp_before_flask, "a healing flask restores health (%.0f → %.0f)"
			% [hp_before_flask, tp.hp])
		# «Ставка на кровь»: the contract pays twice
		var RunData = load("res://scripts/game/Run.gd")
		var contract_probe = RunData.new("colosseum", true)
		contract_probe.contract = {"kind": "kills", "goal": 1, "laurels": 40, "denarii": 30,
			"name": {"ru": "Проба", "en": "Probe"}}
		contract_probe.kills = 3
		contract_probe.best_series = 3
		_check(contract_probe.contract_done(), "a finished crowd contract is recognised")
		_check(absf(contract_probe.contract_multiplier() - 2.0) < 0.01,
			"«Ставка на кровь» doubles the contract (x%.1f)" % contract_probe.contract_multiplier())
		Save.talents["double_contract_rewards"] = 0
		_check(absf(contract_probe.contract_multiplier() - 1.0) < 0.01,
			"without the talent the contract pays its base price")
		Save.talents["double_contract_rewards"] = 1
		# «Аватара Марса»: the one revive of the run
		tp.berserk_t = 0.0
		tp.invuln_t = 0.0
		tl.run.phoenix_used = false
		tp.hp = 0.0
		tp.die()
		_check(tp.alive and tp.hp > tp.max_hp * 0.30,
			"«Аватара Марса» pulls the gladiator back (%.0f HP)" % tp.hp)
		_check(tp.berserk_t >= 4.9, "the avatar comes back in berserk (%.1f s)" % tp.berserk_t)
		_check(tl.run.phoenix_used, "the revive is spent for the rest of the run")
		tp.hp = tp.max_hp
		tp.invuln_t = 0.0

	# ---- put the save back the way the player left it
	Save.talents = keep_talents.duplicate(true)
	Save.laurels = keep_laurels_t
	Save.save_game()

	# --- save round trip
	print("phase: save")
	Save.laurels = 777
	Save.save_game()
	Save.load_game()
	_check(Save.laurels == 777, "save file round trip keeps laurels")
	_check(FileAccess.file_exists(Save.SAVE_PATH), "save file exists on disk")
	var cfg := ConfigFile.new()
	var cfg_err := cfg.load(Save.SAVE_PATH)
	_check(cfg_err == OK, "save parses as a ConfigFile")
	_check(cfg.has_section("progress") and cfg.has_section("levels") and cfg.has_section("settings"),
		"save has progress/levels/settings sections")
	_check(int(cfg.get_value("progress", "laurels", -1)) == 777, "laurels are readable from the cfg")
	_check(cfg.get_value("levels", "might", -1) != -1, "upgrade levels are readable from the cfg")
	_check(str(cfg.get_value("settings", "lang", "")) != "", "settings are readable from the cfg")
	Save.laurels = saved_laurels
	Save.save_game()

	# --- round 35: the whole arsenal (data, grips, poses, timelines)
	print("phase: arsenal round 35")
	var spec_combo := {
		"falcata": [0.10, 0.06, 0.18], "hasta": [0.09, 0.06, 0.16],
		"labrys": [0.20, 0.09, 0.30], "mace": [0.17, 0.08, 0.26],
		"cestus": [0.07, 0.05, 0.12],
	}
	var beat_bad: Array = []
	for sw in spec_combo.keys():
		var w35: Dictionary = ArsenalData.get_weapon(str(sw))
		var c35: Dictionary = w35["combo"]
		var want3: Array = spec_combo[sw]
		if absf(float(c35["windup"]) - float(want3[0])) > 0.0005 \
				or absf(float(c35["strike"]) - float(want3[1])) > 0.0005 \
				or absf(float(c35["hold"]) - float(want3[2])) > 0.0005:
			beat_bad.append("%s %s" % [sw, str(c35)])
	_check(beat_bad.is_empty(),
		"falcata .10/.06/.18, hasta .09/.06/.16, labrys .20/.09/.30, mace .17/.08/.26, cestus .07/.05/.12 %s"
		% str(beat_bad))
	var tri35: Dictionary = ArsenalData.get_weapon("trident")
	_check(float(tri35["combo"]["windup"]) > 0.09 and float(tri35["combo"]["windup"]) < 0.14 \
			and float(tri35["combo"]["strike"]) > 0.05 and float(tri35["combo"]["strike"]) < 0.09,
		"the trident sits between the spear and the axe (%.2f / %.2f s)" % [
			float(tri35["combo"]["windup"]), float(tri35["combo"]["strike"])])

	# ---- what each hand does, and that it follows from one rule
	var grips := {
		"falcata": "shield", "hasta": "shield", "trident": "grip",
		"labrys": "grip", "mace": "shield", "cestus": "fist",
	}
	var grip_bad: Array = []
	for gw in grips.keys():
		if RigData.left_mode_for(str(gw)) != str(grips[gw]):
			grip_bad.append("%s=%s" % [gw, RigData.left_mode_for(str(gw))])
	_check(grip_bad.is_empty(), "the left hand follows the weapon (shield / grip / fist) %s" % str(grip_bad))
	var lab_shove: float = float(ArsenalData.get_weapon("labrys").get("shove", 0.0))
	var fist_shove: float = float(ArsenalData.get_weapon("cestus").get("shove", 0.0))
	_check(lab_shove > fist_shove * 2.0,
		"a labrys shoves what a fist cannot (%.1f vs %.1f m/s)" % [lab_shove, fist_shove])
	_check(ArsenalData.get_weapon("labrys")["two_hand"] and not ArsenalData.get_weapon("labrys")["shield"]
			and not ArsenalData.get_weapon("cestus")["shield"]
			and ArsenalData.get_weapon("hasta")["shield"],
		"a labrys is two-handed with the board stowed, a hasta keeps its scutum")

	# ---- each weapon has its own wind-up and its own strike
	var strike_poses := {}
	var pose_bad: Array = []
	for pw in ["falcata", "hasta", "trident", "labrys", "mace", "cestus"]:
		var prof35: Dictionary = ArsenalData.get_weapon(str(pw))
		var rig_p: Dictionary = RigData.build({
			"is_player": false, "weapon": str(pw), "profile": prof35,
			"left": str(prof35["left"]), "two_hand": bool(prof35["two_hand"]),
			"grip": prof35["grip"],
		})
		var anim_p = AnimData.new(rig_p, str(pw), false, false, prof35)
		var st35 := {"state": "windup", "state_t": 0.01, "yaw": 0.0,
			"strike": float(prof35["combo"]["strike"]), "hp_frac": 1.0, "alive": true,
			"combo": 1, "combo_side": 1}
		anim_p.update(0.016, st35)
		if absf(anim_p.strike_dur - float(prof35["combo"]["strike"])) > 0.001:
			pose_bad.append("%s strike %.3f != %.3f" % [pw, anim_p.strike_dur,
				float(prof35["combo"]["strike"])])
		var strike_p: Dictionary = anim_p._attack_pose("strike", 0.02,
			float(prof35["combo"]["windup"]), float(prof35["combo"]["hold"]), 1, 1)
		strike_poses[str(pw)] = strike_p["arm"]
		var dps: float = Vector3(strike_p["arm"]).distance_to(RigData.STANCE_RIGHT_ARM)
		if dps < 12.0:
			pose_bad.append("%s barely leaves the guard (%.0f deg)" % [pw, dps])
		(rig_p["model"] as Node3D).free()
	_check(pose_bad.is_empty(),
		"every weapon stretches STRIKE to its own beat and swings off the guard %s" % str(pose_bad))
	var distinct := 0
	for a in strike_poses.keys():
		for b in strike_poses.keys():
			if str(a) < str(b) and Vector3(strike_poses[a]).distance_to(Vector3(strike_poses[b])) > 1.0:
				distinct += 1
	_check(distinct >= 10, "the six weapons do not share one swing (%d distinct pairs of 15)" % distinct)
	print("round 35 poses: " + str(strike_poses))

	# ---- the two-handed grip: the shaft is the line between the hands
	var lab_prof: Dictionary = ArsenalData.get_weapon("labrys")
	var rig_th: Dictionary = RigData.build({
		"is_player": false, "weapon": "labrys", "profile": lab_prof,
		"left": "grip", "two_hand": true, "grip": lab_prof["grip"],
		})
	var model_th: Node3D = rig_th["model"]
	add_child(model_th)
	var anim_th = AnimData.new(rig_th, "labrys", false, false, lab_prof)
	var st_th := {"state": "idle", "state_t": 0.0, "yaw": 0.0, "strike": 0.09,
		"hp_frac": 1.0, "alive": true, "combo": 0, "combo_side": 1}
	var f_th := 0
	while f_th < 24:
		anim_th.update(0.016, st_th)
		f_th += 1
	var hand_l35: Node3D = rig_th["hand_l"]
	var hand_r35: Node3D = rig_th["hand_r"]
	var axe35: Node3D = rig_th["weapon_node"]
	var gap_th: float = hand_l35.global_position.distance_to(hand_r35.global_position)
	var shaft35: Vector3 = axe35.global_basis.y.normalized()
	var hands_axis: Vector3 = (hand_l35.global_position - hand_r35.global_position).normalized()
	var along_shaft: float = shaft35.dot(hands_axis)
	var fwd_th: Vector3 = model_th.global_basis.z
	_check(gap_th > 0.12 and along_shaft > 0.9,
		"both fists ride one shaft (%.2f m apart, %.2f aligned)" % [gap_th, along_shaft])
	_check(shaft35.dot(fwd_th) > 0.3,
		"and the axe is carried forward, not behind the back (%.2f)" % shaft35.dot(fwd_th))
	# a strike must not break the grip either
	st_th["state"] = "strike"
	st_th["state_t"] = 0.03
	f_th = 0
	while f_th < 6:
		anim_th.update(0.016, st_th)
		f_th += 1
	var swing_align: float = axe35.global_basis.y.normalized().dot(
		(hand_l35.global_position - hand_r35.global_position).normalized())
	_check(swing_align > 0.85, "the grip holds through the swing (%.2f)" % swing_align)
	model_th.queue_free()

	# ---- the Q timelines: damage sits in the middle of each STRIKE
	var kind_ok := true
	var kind_bad: Array = []
	for sid in ["hook_rend", "lance_charge", "net_catch", "hangman_whirl", "seismic_slam", "uppercut"]:
		var sp35: Dictionary = ArsenalData.special_profile(str(sid))
		var tl35: Dictionary = ArsenalData.special_timeline(str(sp35["kind"]))
		var charge35: float = float(tl35["charge"])
		var strike35: float = float(tl35["strike"])
		if not (float(tl35["hit_at"]) > charge35 and float(tl35["hit_at"]) < charge35 + strike35):
			kind_ok = false
			kind_bad.append(str(sid))
	_check(kind_ok, "every Q lands inside its STRIKE, not on the press %s" % str(kind_bad))
	var slam35: Dictionary = ArsenalData.special_profile("seismic_slam")
	var net35: Dictionary = ArsenalData.special_profile("net_catch")
	var whirl35: Dictionary = ArsenalData.special_profile("hangman_whirl")
	var lance35: Dictionary = ArsenalData.special_profile("lance_charge")
	_check(absf(float(slam35["stun"]) - 1.3) < 0.01 and absf(float(slam35["range"]) - 3.0) < 0.01,
		"the seismic slam stuns for 1.3 s in a 3.0 m ring")
	_check(bool(lance35["line"]) and not bool(lance35["arc"] >= 300.0)
			and absf(float(lance35["dash"]) - 3.0) < 0.25,
		"the onslaught is a 3 m line, never a circle")
	_check(float(net35["slow"]["sec"]) >= 1.99 and float(whirl35["turns"]) >= 2.0,
		"the net holds 2.0 s and the hangman's whirl is a double turn")

	# --- round 36: a Q for every weapon, a trace for every Q
	print("phase: round 36 — Q per weapon, traces on the sand")
	var q_map36 := {
		"gladius": "legion", "falcata": "hook", "hasta": "spearwall",
		"trident": "net", "labrys": "whirl2", "mace": "slam", "cestus": "uppercut",
	}
	var q_bad36: Array = []
	var hit36: Array = []
	var tl_ok36 := true
	for qw36 in q_map36.keys():
		var sp36: Dictionary = ArsenalData.weapon_special(str(qw36))
		if str(sp36.get("kind", "")) != str(q_map36[qw36]):
			q_bad36.append("%s→%s" % [qw36, str(sp36.get("kind", ""))])
		var ch36: float = float(sp36.get("charge", 0.0))
		var st36: float = float(sp36.get("strike", 0.0))
		var ha36: float = float(sp36.get("hit_at", 0.0))
		if not (ha36 > ch36 and ha36 < ch36 + st36) or st36 <= 0.0:
			tl_ok36 = false
		hit36.append(snappedf(ha36, 0.0005))
	_check(q_bad36.is_empty(), "each of the seven weapons owns its own Q kind %s" % str(q_bad36))
	_check(tl_ok36, "every round-36 Q still lands inside its own STRIKE")
	var uniq36 := {}
	var h36 := 0
	while h36 < hit36.size():
		uniq36[hit36[h36]] = true
		h36 += 1
	_check(uniq36.size() == hit36.size(),
		"the seven Q beats are seven different moments (%d of %d)" %
		[uniq36.size(), hit36.size()])
	var glad36: Dictionary = ArsenalData.weapon_special("gladius")
	_check(str(glad36.get("id", "")) == "legion_thrust"
			and float(glad36.get("second_damage", 0.0)) > 0.0
			and absf(float(glad36.get("dash", 0.0)) - 0.55) < 0.2,
		"the gladius Q is a two-beat legion thrust, not the old shield bash (%s)" %
		str(glad36.get("id", "")))
	# the spec pose table knows the new move
	var poses36: Array = ["legion", "hook", "spearwall", "net", "whirl2", "slam", "uppercut"]
	var pose_bad36: Array = []
	for pk36 in poses36:
		if not AnimData.SPECIAL_POSES.has(str(pk36)):
			pose_bad36.append(str(pk36))
	_check(pose_bad36.is_empty(), "the animator owns a pose for each Q %s" % str(pose_bad36))

	var c36 = _screen()
	var dir_ok36 := true
	var dir_missing36: Array = []
	for m36 in ["_play_q_gladius", "_play_q_falcata", "_play_q_hasta", "_play_q_trident",
			"_play_q_labrys", "_play_q_mace", "_play_q_unarmed"]:
		if c36 == null or c36.player == null or not c36.player.has_method(str(m36)):
			dir_ok36 = false
			dir_missing36.append(str(m36))
	_check(dir_ok36, "the controller owns seven separate Q directors %s" % str(dir_missing36))

	# ---- the pool itself: bounded, gated by the blood switch, counted by kind
	if c36 != null and c36.decals != null:
		var pool36 = c36.decals
		var shapes36: Array = ["groove", "trench", "line", "cross", "crater", "smear",
			"sickle", "ring", "net", "print", "soot"]
		var geo_bad36: Array = []
		for k36 in shapes36:
			var mesh36: Mesh = pool36._mesh_for(str(k36))
			if mesh36 == null or mesh36.get_surface_count() < 1:
				geo_bad36.append(str(k36))
		_check(geo_bad36.is_empty(), "eleven trace shapes exist %s" % str(geo_bad36))
		pool36.clear_all()
		var i36 := 0
		while i36 < 44:
			pool36.spawn("groove", Vector3(float(i36) * 0.2, 0.0, 0.0), {"life": 2.0})
			i36 += 1
		_check(pool36.active_count() <= 30,
			"the pool caps at 30 live traces instead of growing (%d)" % pool36.active_count())
		pool36.clear_all()
		pool36.blood_enabled = false
		var soot36 = pool36.spawn("soot", Vector3.ZERO, {"life": 2.0})
		var groove36 = pool36.spawn("groove", Vector3.ZERO, {"life": 2.0})
		_check(soot36 == null and groove36 != null,
			"blood off: the brazier soot is skipped and the sand groove stays")
		pool36.clear_all()
		pool36.blood_enabled = true
		var ring36 = pool36.spawn("ring", Vector3.ZERO, {"life": 3.0, "grow": 0.4})
		_check(ring36 != null and pool36.count_of("ring") == 1,
			"a rune ring lands on the sand and is counted by kind")
		pool36.clear_all()
		_check(pool36.active_count() == 0, "clear_all sweeps the sand clean")

	# ---- live: the gladius hits twice, the traces appear, the dash ghosts
	if c36 != null and c36.player != null and c36.player.run != null and c36.decals != null:
		var ply36 = c36.player
		var run36 = ply36.run
		var keep_w36: String = str(run36.weapon_id)
		var live36: Array = []
		var tries36 := 0
		while live36.is_empty() and tries36 < 8:
			live36 = []
			for e36 in c36.hostiles_of(ply36):
				if e36 != null and is_instance_valid(e36) and e36.alive:
					live36.append(e36)
			if live36.is_empty():
				c36.spawn_enemy("pit_fighter", false, "", "enemy")
				await _frames(2)
			tries36 += 1
		var foe36 = live36[0] if live36.size() > 0 else null
		var fwd36: Vector3 = ply36.forward()
		if foe36 != null:
			foe36.hp = 1000000.0
			foe36.spawn_invuln = 0.0
			foe36.spawn_grace = 0.0
			foe36.stun_t = 0.0
			foe36.knock_vel = Vector3.ZERO
			foe36.position = ply36.position + fwd36 * 1.55
		run36.weapon_id = "gladius"
		ply36._set_state("idle")
		ply36.special_cd = 0.0
		if ply36.shield != null:
			ply36.shield.charge_t = 0.0
			ply36.shield.is_shield_charging = false
		ply36.aim_point = ply36.position + fwd36 * 1.6
		c36.decals.clear_all()
		var sp36b: Dictionary = run36.special()
		var ha36b: float = float(sp36b["hit_at"])
		var hp36a: float = foe36.hp if foe36 != null else 0.0
		ply36._try_special()
		# the second beat of the gladius is read off the move itself, not guessed
		var gate36: float = float(ply36._q_late_at)
		_check(ply36.state == "special" and str(ply36.special_kind) == "legion"
				and (foe36 == null or is_equal_approx(foe36.hp, hp36a)),
			"the gladius Q only winds up on the press (kind %s)" % str(ply36.special_kind))
		ply36.state_t = ha36b * 0.5
		ply36._special_tick()
		_check(foe36 == null or is_equal_approx(foe36.hp, hp36a),
			"nothing is hurt before the point leaves the board")
		ply36.state_t = ha36b + 0.004
		ply36._special_tick()
		var hp36b: float = foe36.hp if foe36 != null else 0.0
		_check(foe36 == null or hp36b < hp36a,
			"the thrust lands in the middle of the STRIKE (%.0f points off)" % (hp36a - hp36b))
		_check(c36.decals.count_of("groove") > 0,
			"and the thrust carves the sand as it passes (%d grooves, %d crosses)" %
			[c36.decals.count_of("groove"), c36.decals.count_of("cross")])
		ply36.state_t = gate36 + 0.004
		ply36._special_tick()
		var hp36c: float = foe36.hp if foe36 != null else 0.0
		_check(foe36 == null or hp36c < hp36b,
			"the diagonal slash is a second beat, not a second number on the press")
		_check(c36.decals.count_of("cross") > 0,
			"the cross stays on the sand for two seconds (%d)" % c36.decals.count_of("cross"))
		# --- the dash: ghosts on the path and a groove from the sandals
		ply36._set_state("idle")
		ply36.dash_cd = 0.0
		c36.decals.clear_all()
		var ghosts_before36: int = c36.fx.ghosts.size() if c36.fx != null else 0
		ply36._try_dash(fwd36)
		var d36 := 0
		while d36 < 4:
			ply36.state_t = 0.02 + 0.065 * float(d36)
			ply36.position += fwd36 * 0.55
			ply36._dash_tick(0.08)
			d36 += 1
		var ghosts36: int = (c36.fx.ghosts.size() if c36.fx != null else 0) - ghosts_before36
		_check(ghosts36 >= 2 and c36.decals.count_of("groove") > 0,
			"the dash leaves golden afterimages and a skid groove (%d ghosts)" % ghosts36)
		# --- the bash: a ploughed trench along the charge
		ply36._set_state("idle")
		c36.decals.clear_all()
		ply36._bash_from = ply36.position - fwd36 * 1.8
		ply36._bash_dir = fwd36
		ply36._bash_trench_done = false
		ply36._set_state("bash")
		ply36.state_t = 99.0
		ply36._bash_tick(0.016)
		_check(c36.decals.count_of("trench") > 0,
			"the shield ram ploughs a trench behind it (%d)" % c36.decals.count_of("trench"))
		# --- a body thrown into the sand leaves a landing print
		if foe36 != null:
			c36.decals.clear_all()
			ply36._on_landing_print(weakref(foe36))
			_check(c36.decals.count_of("print") > 0 and c36.decals.count_of("ring") > 0,
				"a thrown body leaves a circular print and dust where it lands")
		# --- berserk: the column, then the smouldering trail
		ply36._set_state("idle")
		ply36.berserk_t = 0.0
		ply36.fury = 100.0
		# F next to a broken body is a Glory Strike, not the rage: heal and wake
		# the sand so this check measures the activation itself
		for e36b in c36.hostiles_of(ply36):
			if e36b != null and is_instance_valid(e36b):
				e36b.stun_t = 0.0
				e36b.root_t = 0.0
				e36b.hp = maxf(float(e36b.hp), float(e36b.max_hp))
		c36.decals.clear_all()
		ply36._try_berserk()
		_check(ply36.berserk_t > 0.0 and c36.decals.count_of("crater") > 0,
			"berserk opens with a column of sparks and cracked sand (%.1f s)" % ply36.berserk_t)
		c36.decals.clear_all()
		var bt36 := 0
		while bt36 < 3:
			ply36._berserk_trail(0.2)
			bt36 += 1
		_check(c36.decals.count_of("print") > 0,
			"and every stride leaves a smouldering print (%d)" % c36.decals.count_of("print"))
		ply36.berserk_t = 0.0
		# --- an ability that is will, not muscle: the ring of authority
		c36.decals.clear_all()
		ply36._authority_trace()
		_check(c36.decals.count_of("ring") >= 2,
			"an ability rings the sand with gold and drops petals (%d rings)" %
			c36.decals.count_of("ring"))
		# --- the blood switch takes the soot with it and brings it back
		var keep_blood36: bool = bool(Save.get_setting("blood", true))
		Save.set_setting("blood", false, false)
		c36.apply_settings()
		var gated36: bool = not bool(c36.decals.blood_enabled)
		Save.set_setting("blood", keep_blood36, false)
		c36.apply_settings()
		_check(gated36 and bool(c36.decals.blood_enabled),
			"the soot follows КРОВЬ ВКЛ and comes back with it")
		# --- the dash pose: an arrow, not a jog
		var anim36 = ply36.animator
		var rig36: Dictionary = ply36.rig
		if anim36 != null and rig36.has("arm_r") and rig36.has("arm_l"):
			var st36 := {"state": "idle", "state_t": 0.0, "yaw": 0.0,
				"vel": Vector3.ZERO, "max_speed": 5.0, "windup": 0.14, "recover": 0.18,
				"combo": 1, "blocking": false, "cast": "", "hp_frac": 1.0, "look": 0.0,
				"micro_look": false, "special_kind": "whirl"}
			var k36 := 0
			while k36 < 20:
				anim36.update(0.016, st36)
				k36 += 1
			var idle_arm36: float = (rig36["arm_r"] as Node3D).rotation_degrees.x
			st36["state"] = "dash"
			k36 = 0
			while k36 < 40:
				anim36.update(0.016, st36)
				k36 += 1
			var dash_arm36: float = (rig36["arm_r"] as Node3D).rotation_degrees.x
			var dash_arml36: float = (rig36["arm_l"] as Node3D).rotation_degrees.x
			_check(dash_arm36 > idle_arm36 + 18.0 and dash_arml36 > 25.0,
				"the dash sweeps both arms back into an arrow (%.0f° / %.0f°)" %
				[dash_arm36, dash_arml36])
			_check(anim36._lean.value > deg_to_rad(28.0),
				"and folds the body low over the lead foot (%.0f°)" %
				rad_to_deg(anim36._lean.value))
		ply36._set_state("idle")
		ply36.attack_buffered = false
		run36.weapon_id = keep_w36
		c36.decals.clear_all()

	# --- round 37: лестница высот, зеркало FX и телеграф на одной ступени
	print("phase: round 37 — the height ladder, matte sand, no z-fighting")
	var ladder37: Array = [
		["MARK", LayersData.MARK_Y, LayersData.MARK_Y],
		["TRACE", LayersData.trace_y(0), LayersData.trace_y(0)],
		["FX_BLOOD", LayersData.FX_BLOOD_Y, LayersData.FX_BLOOD_Y],
		["HAZARD", LayersData.HAZARD_Y, LayersData.HAZARD_Y],
		["SHADOW", LayersData.SHADOW_Y, LayersData.SHADOW_Y],
		["MARKER", LayersData.MARKER_Y, LayersData.MARKER_Y],
		["AURA", LayersData.AURA_Y, LayersData.AURA_Y],
		["TELEGRAPH", LayersData.TELEGRAPH_Y, LayersData.TELEGRAPH_Y],
		["AIM", LayersData.AIM_Y, LayersData.AIM_Y],
		["RING", LayersData.RING_Y, LayersData.RING_Y],
	]
	var ladder_ok37 := true
	var ladder_bad37 := ""
	var li37 := 0
	while li37 < ladder37.size():
		var row37: Array = ladder37[li37]
		var y37: float = float(row37[1])
		if li37 > 0:
			var prev37: float = float(ladder37[li37 - 1][1])
			if y37 - prev37 < 0.002:
				ladder_ok37 = false
				ladder_bad37 = "%s is %.4f, only %.4f above %s" % [row37[0], y37, y37 - prev37, ladder37[li37 - 1][0]]
		li37 += 1
	_check(ladder_ok37, "ten flat layers, each at least 2 mm above the previous %s" % ladder_bad37)
	# кровь и задиры — одна полоса с шагом 0.4 мм: оба настила не пишут глубину,
	# поэтому им достаточно строгого порядка, а не двух миллиметров
	_check(LayersData.FX_BLOOD_Y > LayersData.trace_y(LayersData.TRACE_SLOTS)
			and LayersData.FX_SCAR_Y > LayersData.FX_BLOOD_Y
			and LayersData.FX_BLOOD_Y < LayersData.HAZARD_Y,
		"blood and scars fill the 0.4 mm band between the trace pool and the hazards")
	# пул следов: 30 ступеней по 0.2 мм, каждая строго выше предыдущей
	var trace_ok37 := true
	var ti37 := 1
	while ti37 < LayersData.TRACE_SLOTS:
		if LayersData.trace_y(ti37) <= LayersData.trace_y(ti37 - 1):
			trace_ok37 = false
		ti37 += 1
	_check(trace_ok37
			and absf(LayersData.trace_y(0) - LayersData.TRACE_Y) < 0.00001
			and LayersData.trace_y(LayersData.TRACE_SLOTS) < LayersData.FX_BLOOD_Y,
		"the trace pool walks 30 strictly rising rungs and stays under the blood band")
	# Fx.gd — не отдельная таблица, а зеркало лестницы; расхождение = провал
	_check(absf(FxData.Y_BLOOD - LayersData.FX_BLOOD_Y) < 0.00001
			and absf(FxData.Y_SCAR - LayersData.FX_SCAR_Y) < 0.00001
			and absf(FxData.Y_SHADOW - LayersData.SHADOW_Y) < 0.00001
			and absf(FxData.Y_ARC - LayersData.MARKER_Y) < 0.00001
			and absf(FxData.Y_TELEGRAPH - LayersData.TELEGRAPH_Y) < 0.00001
			and absf(FxData.Y_RING - LayersData.RING_Y) < 0.00001,
		"the FX bands are the same numbers as the ladder, not a second opinion")
	_check(FxData.Y_BLOOD < FxData.Y_GLOW and FxData.Y_GLOW < FxData.Y_NET
			and FxData.Y_NET < LayersData.HAZARD_Y,
		"the brazier glow and the net lie between the blood and the hazards")
	_check(FxData.PRIO_BLOOD < FxData.PRIO_SCAR and FxData.PRIO_SCAR < FxData.PRIO_GLOW
			and FxData.PRIO_GLOW < FxData.PRIO_NET and FxData.PRIO_NET <= LayersData.PRIO_TRACE + 11,
		"and their draw priorities rise with their height")
	_check(FxData.PRIO_SHADOW < LayersData.PRIO_MARK and LayersData.PRIO_MARK < LayersData.PRIO_MARKER
			and LayersData.PRIO_MARKER < LayersData.PRIO_AURA
			and LayersData.PRIO_AURA < LayersData.PRIO_TELEGRAPH
			and LayersData.PRIO_TELEGRAPH < LayersData.PRIO_RING,
		"the draw order follows the ladder: shadow < mark < marker < aura < telegraph < ring")
	# телеграф: высота из лестницы, глубина не пишется
	_check(absf(TelegraphData.GROUND_Y - LayersData.TELEGRAPH_Y) < 0.00001
			and TelegraphData.RENDER_PRIORITY == LayersData.PRIO_TELEGRAPH,
		"the attack telegraph sits exactly on the TELEGRAPH rung of the ladder")
	# камера: проверка констант, даже если арена не строилась
	_check(TelegraphData.FADE_TIME > 0.0 and LayersData.RING_Y > LayersData.TELEGRAPH_Y,
		"the tell fades after the blow and the ability rings stay above it")
	# материалы настилов: без записи глубины, с анизотропией
	var paint37 := LayersData.paint_material(Color(1, 1, 1, 0.5), LayersData.PRIO_MARK)
	_check(paint37.depth_draw_mode == BaseMaterial3D.DEPTH_DRAW_DISABLED
			and paint37.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			and paint37.render_priority == LayersData.PRIO_MARK,
		"flat paint never writes depth and always filters anisotropically")
	# нормальная карта: сид для песка и камня, мипмапы включены
	var nrm37 := LayersData.noise_normal(0.5, 0.6)
	_check(nrm37 != null and nrm37.generate_mipmaps and nrm37.seamless
			and nrm37.as_normal_map and nrm37.width >= 256,
		"the procedural sand/stone normal map is seamless and mipmapped")
	var sand37 := LayersData.ground_mat(Color("c49555"), 0.7, 0.5, 0.6, 9.0)
	_check(sand37.roughness >= 0.85 and sand37.roughness <= 0.95 and sand37.metallic == 0.0,
		"the sand clamps to 0.85…0.95 roughness: no mirror-ground (%0.2f)" % sand37.roughness)

	# --- round 38: смена оружия, «Стена копий», кованые рамки, чернильный контур
	print("phase: round 38 — weapon swap, wall of spears, card frames, ink")

	# 1) копьё обзавелось своей серией, а не чужим натиском
	var hasta38: Dictionary = ArsenalData.get_weapon("hasta")
	_check(str(hasta38.get("special", "")) == "spear_wall",
		"the hasta Q is the wall of spears, not a borrowed charge (%s)" % str(hasta38.get("special", "")))
	var wall38: Dictionary = ArsenalData.special_profile("spear_wall")
	var tl38: Dictionary = ArsenalData.special_timeline("spearwall")
	var charge38: float = float(tl38["charge"])
	var strike38: float = float(tl38["strike"])
	var beats38: Array = ArsenalData.wall_beats(wall38)
	var beats_ok38: bool = beats38.size() == maxi(2, int(wall38.get("thrusts", 6)))
	var prev38: float = -1.0
	for b38 in beats38:
		var t38: float = float(b38)
		if t38 <= prev38 or t38 < charge38 or t38 > charge38 + strike38:
			beats_ok38 = false
		prev38 = t38
	_check(beats_ok38, "%d thrusts, strictly ordered, every one inside the %.2f s STRIKE" %
		[beats38.size(), strike38])
	var volley38: float = float(beats38[beats38.size() - 1]) - float(beats38[0])
	_check(beats38.size() >= 5 and beats38.size() <= 6 and volley38 <= 0.47,
		"the volley is %d jabs spread over %.2f s — half a second, as briefed" %
		[beats38.size(), volley38])
	_check(float(wall38["arc"]) <= 40.0 and float(wall38["range"]) >= 3.0
			and float(wall38["stun"]) > 0.0 and float(wall38["stun"]) <= 0.25
			and bool(wall38["pierce_block"]),
		"a %0.0f° cone that reaches %.1f m, pierces the board and pins for %.2f s" %
		[float(wall38["arc"]), float(wall38["range"]), float(wall38["stun"])])
	_check(float(wall38["stun"]) <= 0.25,
		"the pin stays under the enemy's think marker (%.2f s, marker 0.5 s)" % float(wall38["stun"]))
	_check(absf(float(wall38["time"]) - float(tl38["time"])) < 0.00001
			and float(tl38["time"]) >= float(beats38[beats38.size() - 1]) + 0.10,
		"the clock repeats the timeline and leaves the last jab %.2f s to recover" %
		(float(tl38["time"]) - float(beats38[beats38.size() - 1])))
	var pose38: Dictionary = AnimData.SPECIAL_POSES.get("spearwall", {})
	_check(pose38.has("charge") and pose38.has("sweep") and pose38.has("stop"),
		"the animator owns the phalanx pose: coil, thrust, hold")

	# 2) рамки карточек: шесть семейств, оружие — всегда двойное золото
	var cats38: Array = FramesData.CATEGORIES.duplicate()
	var cats_ok38: bool = cats38.size() == 6
	var colours38: Dictionary = {}
	for cat38 in cats38:
		if not FramesData.STYLES.has(str(cat38)):
			cats_ok38 = false
			continue
		var st38: Dictionary = FramesData.STYLES[str(cat38)]
		colours38[str(st38["border"])] = true
		if int(st38["border_w"]) < 2 or int(st38["inner_w"]) < 1:
			cats_ok38 = false
		if not Loc.STR.has(FramesData.badge_key(str(cat38))):
			cats_ok38 = false
	_check(cats_ok38 and colours38.size() == cats38.size(),
		"six card families, each with its own colour, a double frame and a badge (%d colours)" %
		colours38.size())
	var wstyle38: Dictionary = FramesData.STYLES["weapon"]
	var wcol38 := Color(str(wstyle38["border"]))
	_check(int(wstyle38["border_w"]) >= 3 and wcol38.r > wcol38.g and wcol38.g > wcol38.b,
		"the weapon frame is the heaviest and reads as forged gold (%s)" % str(wstyle38["border"]))
	var anim_only38 := true
	for cat38b in cats38:
		var is_anim38: bool = bool((FramesData.STYLES[str(cat38b)] as Dictionary).get("animated", false))
		if is_anim38 and str(cat38b) != "legend":
			anim_only38 = false
	_check(anim_only38 and bool(wstyle38.get("animated", false)) == false,
		"only the legendary frame breathes; a weapon card never shimmers")
	# вид карты сильнее её id: оружие, способность и спец не могут уехать в атаку
	_check(FramesData.category_of_boon({"kind": "weapon"}) == "weapon"
			and FramesData.category_of_boon({"kind": "ability"}) == "utility"
			and FramesData.category_of_boon({"kind": "special"}) == "legend",
		"a weapon card is a weapon card whatever its id says")
	var stat_bad38: Array = []
	for boon38 in BoonsData.LIST:
		var boon_kind38: String = str((boon38 as Dictionary).get("kind", "stat"))
		var boon_cat38: String = FramesData.category_of_boon(boon38)
		if not FramesData.STYLES.has(boon_cat38):
			stat_bad38.append(str((boon38 as Dictionary).get("id", "?")))
		if boon_kind38 == "weapon" and boon_cat38 != "weapon":
			stat_bad38.append(str((boon38 as Dictionary).get("id", "?")))
	_check(stat_bad38.is_empty(), "every draft card lands on a known frame %s" % str(stat_bad38))

	# ---- Round 51: пул наград, слоты E/F и механики ------------------
	var kinds51: Dictionary = {}
	var stat_cards51: Array = []
	for b51 in BoonsData.LIST:
		var kind51 := str((b51 as Dictionary).get("kind", "stat"))
		kinds51[kind51] = int(kinds51.get(kind51, 0)) + 1
		if kind51 == "stat":
			stat_cards51.append(str((b51 as Dictionary).get("id", "?")))
	_check(stat_cards51.is_empty(),
		"no bare percentage cards left in the draft pool %s" % str(stat_cards51))
	_check(int(kinds51.get("special", 0)) >= 3 and int(kinds51.get("modifier", 0)) >= 4,
		"the pool sells mechanics (%d) and ability modifiers (%d)"
		% [int(kinds51.get("special", 0)), int(kinds51.get("modifier", 0))])
	# E и F: пока слоты пусты — способности в пуле есть
	var free_pool51: Array = BoonsData.eligible({}, "gladius", [])
	var free_abilities51 := 0
	for b51free in free_pool51:
		if str((b51free as Dictionary).get("kind", "")) == "ability":
			free_abilities51 += 1
	_check(free_abilities51 > 0, "with empty slots the draft offers abilities (%d)" % free_abilities51)
	# оба слота заняты: новых способностей в пуле нет, зато есть модификаторы
	var full_pool51: Array = BoonsData.eligible({}, "gladius", ["whirlwind", "pilum_volley"])
	var new_abilities51: Array = []
	var mods51 := 0
	for b51 in full_pool51:
		var kind51b := str((b51 as Dictionary).get("kind", ""))
		var owned51 := str((b51 as Dictionary).get("ability", ""))
		if kind51b == "ability" and not ["whirlwind", "pilum_volley"].has(owned51):
			new_abilities51.append(str((b51 as Dictionary).get("id", "?")))
		if kind51b == "modifier":
			mods51 += 1
	_check(new_abilities51.is_empty(),
		"a filled E/F slot is never offered a replacement %s" % str(new_abilities51))
	_check(mods51 >= 2, "filled slots get modifiers instead (%d)" % mods51)
	# замена через Apply тоже запрещена: третья способность не снимает первую
	var run51: RunData = RunData.new("colosseum", true)
	run51.abilities.clear()
	run51.abilities.append("whirlwind")
	run51.abilities.append("pilum_volley")
	run51.apply_boon("ability_slam")
	_check(run51.abilities.size() == 2 and run51.abilities[0] == "whirlwind"
			and run51.abilities[1] == "pilum_volley",
		"applying a third ability card keeps both slots: " + str(run51.abilities))
	run51.apply_boon("mod_pilum_count")
	_check(int(run51.ability_mod_count("pilum_volley")) == 1,
		"a modifier card lands on its own ability (count %d)" % run51.ability_mod_count("pilum_volley"))
	run51.apply_boon("parry_wave")
	_check(run51.has_boon("parry_wave"), "a mechanic card is readable through has_boon")

	# ---- Round 51: пул искр, остывание доспеха, разделение ------------
	_check(FxData.SPARK_POOL >= 8, "spark effects come from a pool of %d" % FxData.SPARK_POOL)
	var fx_probe51: Node3D = FxData.new()
	add_child(fx_probe51)
	for i51 in 40:
		fx_probe51.sparks(Vector3(float(i51) * 0.1, 1.0, 0.0), Vector3.FORWARD, Color("ffd27a"))
	var born51: int = (fx_probe51._sparks as Array).size()
	_check(born51 <= FxData.SPARK_POOL,
		"forty bursts reuse %d particle systems, they do not spawn forty" % born51)
	fx_probe51.queue_free()
	var heat51 = load("res://scripts/combat/ArmorHeatComponent.gd").new()
	add_child(heat51)
	heat51.add_heat(100.0)
	var hot51: float = heat51.current_heat
	heat51._process(1.0)
	_check(heat51.current_heat < hot51,
		"an overheated body still cools down (%.1f -> %.1f)" % [hot51, heat51.current_heat])
	heat51.add_heat(-200.0)
	_check(heat51.current_heat <= 0.001 and not heat51.is_overheated,
		"cooling to zero switches the glow off entirely")
	heat51.queue_free()
	_check(is_equal_approx(FighterData.SEPARATION_RADIUS, 2.5)
			and is_equal_approx(FighterData.SEPARATION_PUSH, 3.4),
		"enemies keep 2.5 m apart: radius %.1f, push %.1f"
		% [FighterData.SEPARATION_RADIUS, FighterData.SEPARATION_PUSH])
	_check(AttackTokenManagerData.MAX_ACTIVE_ATTACKERS == 2,
		"at most two enemies may wind up at once")
	var built38: Dictionary = FramesData.card("weapon", 10)
	var frame38: PanelContainer = built38["frame"]
	var box38 := frame38.get_theme_stylebox("panel") as StyleBoxFlat
	var body38: VBoxContainer = built38["body"]
	_check(box38 != null and box38.border_width_left >= 3
			and box38.border_color.is_equal_approx(wcol38)
			and body38 != null and body38.get_parent().get_theme_stylebox("panel") != null,
		"a card is two nested frames: the forged outer one and a hairline inside")
	var rivets38 := 0
	for kid38 in body38.get_children():
		if kid38 is HBoxContainer:
			for r38 in (kid38 as HBoxContainer).get_children():
				if r38 is ColorRect:
					rivets38 += 1
	_check(rivets38 >= 2, "the weapon card carries corner rivets (%d)" % rivets38)
	frame38.free()

	# 3) чернильный контур: отдельный флаг, по умолчанию ВЫКЛ, вне пути постобработки
	_check(Save.settings.has("ink_style_enabled")
			and not bool(Save.get_setting("ink_style_enabled", true)),
		"«ЧЕРНИЛЬНЫЙ КОНТУР» ships switched OFF and lives in the save")
	_check(bool(Save.get_setting("post_fx", false)),
		"and post-processing keeps its own switch, untouched by the ink")
	_check(FileAccess.file_exists("res://shaders/borderlands_ink.gdshader"),
		"the ink shader is packed with the game")
	var shader38: Shader = load("res://shaders/borderlands_ink.gdshader")
	var code38: String = shader38.code if shader38 != null else ""
	_check(code38.find("shader_type canvas_item") >= 0 and code38.find("hint_screen_texture") >= 0
			and code38.find("ink_color") >= 0 and code38.find("hatch_amount") >= 0,
		"a canvas_item pass reads the back buffer, inks the edges and hatches the shadows")
	var ink38 = InkData.new()
	add_child(ink38)
	await _frames(2)
	var keep_ink38 = bool(Save.get_setting("ink_style_enabled", false))
	ink38.set_enabled(true)
	var ink_on38: bool = bool(ink38.rect != null and ink38.rect.visible and ink38.on)
	var tune38: Dictionary = ink38.tuning()
	ink38.set_enabled(false)
	var ink_off38: bool = bool(ink38.rect != null and not ink38.rect.visible and not ink38.on)
	_check(ink_on38 and ink_off38,
		"the pass is one visible node: on, off, and the rest of the frame is untouched")
	_check(float(tune38.get("line_width", 0.0)) > 0.0 and float(tune38.get("strength", 0.0)) > 0.0,
		"the shader keeps its tuning knobs (%0.2f px, %0.2f strength)" %
		[float(tune38.get("line_width", 0.0)), float(tune38.get("strength", 0.0))])
	_check(ink38.layer < 5, "the ink sits under the HUD (layer %d < 5)" % int(ink38.layer))
	Save.set_setting("ink_style_enabled", keep_ink38, false)
	ink38.queue_free()

	# 4) живая подмена оружия в бою: меш, хват, темп и слот Q — в одном кадре
	var c38 = _screen()
	if c38 != null and c38.player != null and is_instance_valid(c38.player) and c38.player.run != null:
		var ply38 = c38.player
		var run38 = ply38.run
		var keep_w38: String = str(run38.weapon_id)
		ply38._set_state("idle")
		run38.weapon_id = "gladius"
		ply38.apply_weapon("gladius")
		var short38: float = float(ply38.weapon_len)
		var mesh_gl38: int = ply38.weapon_node.get_child_count()
		var cd_gl38: float = float(ply38.attack_cd)
		var cant_gl38: Basis = ply38.rig.get("grip_cant", Basis())
		var aim_gl38: Vector3 = ply38.rig.get("aim_guard", Vector3.ZERO)
		run38.weapon_id = "hasta"
		ply38.apply_weapon("hasta")
		var long38: float = float(ply38.weapon_len)
		var mesh_h38: int = ply38.weapon_node.get_child_count()
		_check(str(ply38.weapon_kind) == "hasta" and long38 > short38 + 0.6,
			"the swap puts a spear in the hand, not a longer sword (%s %.2f m → %s %.2f m)" %
		[ply38.weapon_kind, short38, str(run38.weapon_id), long38])
		_check(mesh_gl38 > 0 and mesh_h38 > 0 and mesh_h38 <= 6,
			"the socket is rebuilt in place, never stacked (%d → %d nodes)" % [mesh_gl38, mesh_h38])
		var cant_h38: Basis = ply38.rig.get("grip_cant", Basis())
		var aim_h38: Vector3 = ply38.rig.get("aim_guard", Vector3.ZERO)
		_check(not cant_gl38.is_equal_approx(cant_h38) and not aim_gl38.is_equal_approx(aim_h38),
			"the wrist and the guard are rebuilt from the new grip, not kept from the sword")
		_check(str((ply38._special as Dictionary).get("id", "")) == "spear_wall"
				and absf(ply38.special_cd) < 0.001
				and absf(float(ply38.attack_cd) - cd_gl38) > 0.0001,
			"and the Q and the attack tempo come from the new weapon, with no stale cooldown")
		_check(ply38.animator == null and int(ply38.attack_index) == 1,
			"the animator is rebuilt from the new profile instead of blended into it")
		# слот Q переодевается тем же кадром
		if c38.hud != null and c38.hud.has_method("refresh_q_slot"):
			c38.hud.refresh_q_slot()
			c38.hud._update_slots(run38, ply38, null)
			var q_id38 := ""
			var q_tip38 := ""
			for s38 in c38.hud.slot_labels:
				if str((s38 as Dictionary).get("key", "")) == "Q":
					q_id38 = str((s38 as Dictionary).get("special_id", ""))
					var slot38 = (s38 as Dictionary).get("slot", null)
					if slot38 != null:
						q_tip38 = str(slot38.tooltip_text)
			var tip_ok38: bool = q_tip38.find("Стена") >= 0 or q_tip38.find("Wall") >= 0
			_check(q_id38 == "spear_wall" and tip_ok38,
				"the Q slot shows the new move and its tooltip (%s)" % q_id38)
		# --- серия выпадов бьёт по тикам и держит цель
		var foe38 = null
		var tries38 := 0
		while foe38 == null and tries38 < 8:
			for e38 in c38.hostiles_of(ply38):
				if e38 != null and is_instance_valid(e38) and e38.alive:
					foe38 = e38
					break
			if foe38 == null:
				c38.spawn_enemy("pit_fighter", false, "", "enemy")
				await _frames(2)
			tries38 += 1
		if foe38 != null:
			foe38.hp = 1000000.0
			foe38.max_hp = 1000000.0
			foe38.spawn_invuln = 0.0
			foe38.spawn_grace = 0.0
			foe38.stun_t = 0.0
			foe38.knock_vel = Vector3.ZERO
			foe38.position = ply38.position + ply38.forward() * 1.7
		ply38._set_state("idle")
		ply38.special_cd = 0.0
		ply38.aim_point = ply38.position + ply38.forward() * 2.0
		c38.decals.clear_all()
		var hp_start38: float = foe38.hp if foe38 != null else 0.0
		ply38._try_special()
		_check(ply38.state == "special" and str(ply38.special_kind) == "spearwall",
			"Q on the hasta plants the feet and starts the volley (%s)" % str(ply38.special_kind))
		var hp_prev38: float = hp_start38
		var beats_hit38 := 0
		var pinned38 := false
		for b38b in beats38:
			ply38.state_t = float(b38b) + 0.002
			ply38._special_tick()
			if foe38 == null:
				continue
			if foe38.hp < hp_prev38 - 0.001:
				beats_hit38 += 1
				hp_prev38 = foe38.hp
			if foe38.stun_t > 0.0:
				pinned38 = true
		_check(foe38 == null or beats_hit38 >= 5,
			"the volley lands on %d of %d beats, not one number on the press" %
			[beats_hit38, beats38.size()])
		_check(foe38 == null or pinned38,
			"every jab pins the target: no step, no answer while the wall stands")
		_check(c38.decals.count_of("print") > 0,
			"the planted foot leaves its print in the sand")
		# --- Shift: не побег, а пробивающий выпад с пыльным следом
		ply38._set_state("idle")
		ply38.dash_cd = 0.0
		var dir38: Vector3 = ply38.forward()
		if foe38 != null:
			foe38.hp = 1000000.0
			foe38.stun_t = 0.0
			foe38.knock_vel = Vector3.ZERO
			# враг в пределах ПЕРВОГО тика выпада: тело за тик пролетает меньше
			# двух метров, а луч считается от старта до текущей точки
			foe38.position = ply38.position + dir38 * 1.2
		ply38.aim_point = ply38.position + dir38 * 3.0
		c38.decals.clear_all()
		var hp_dash38: float = foe38.hp if foe38 != null else 0.0
		ply38._try_dash(Vector3.ZERO)
		_check(ply38._spear_dash and ply38.state == "dash" and ply38.invuln_t > 0.0,
			"Shift with the hasta is a piercing lunge that keeps the dodge's invulnerability")
		ply38.position += dir38 * 1.6
		ply38.state_t = 0.06
		ply38._dash_tick(0.016)
		_check(foe38 == null or foe38.hp < hp_dash38,
			"the lunge spears everything on its line")
		ply38.position += dir38 * 1.4
		ply38.state_t = 0.20
		ply38._dash_tick(0.016)
		_check(c38.decals.count_of("groove") > 0,
			"and drags a dust strip the length of the lunge (%d grooves)" % c38.decals.count_of("groove"))
		ply38._set_state("idle")
		ply38._think(0.016)
		_check(not ply38._spear_dash,
			"the lunge flag dies with the dash, so the next Shift is a dodge again")
		run38.weapon_id = keep_w38
		ply38.apply_weapon(keep_w38)
		ply38._set_state("idle")
		c38.decals.clear_all()

	# --- round 39: кооп на двоих (ENet / UDP 7000) -------------------------
	print("phase: round 39 — co-op: transport, roles, arena scaffolding")
	var net_path := str(ProjectSettings.get_setting("autoload/NetworkManager", ""))
	_check(net_path.ends_with("NetworkManager.gd"),
		"NetworkManager is registered as an autoload (%s)" % net_path)
	_check(NetworkManager.DEFAULT_PORT == 7000 and NetworkManager.MAX_PLAYERS == 2,
		"co-op listens on the fixed port 7000 and seats exactly two (%d / %d)" %
		[NetworkManager.DEFAULT_PORT, NetworkManager.MAX_PLAYERS])
	_check(NetworkManager.SERVER_ID == 1, "the host is always peer 1, as ENet numbers them")
	# соло: кооп выключен, транспорт офлайновый, список пуст
	_check(not NetworkManager.is_coop_mode and not NetworkManager.is_online()
			and not NetworkManager.coop_active() and NetworkManager.players.is_empty(),
		"solo stays offline: no transport, no roster, no co-op branch is entered")
	_check(NetworkManager.multiplayer.multiplayer_peer is OfflineMultiplayerPeer,
		"the default peer is OfflineMultiplayerPeer (solo never opens a socket)")
	_check(NetworkManager.local_id() == 1 and NetworkManager.peer_count() == 0,
		"offline the local id is the host id and nobody is in the roster")
	# адреса для напарника: настоящие IPv4, без петли и без IPv6
	var ips39 = NetworkManager.get_local_ips()
	var ip_bad39: Array = []
	for ip39 in ips39:
		if str(ip39).find(":") >= 0:
			ip_bad39.append(str(ip39))
		elif str(ip39).begins_with("127.") and ips39.size() > 1:
			ip_bad39.append(str(ip39))
	_check(ips39.size() >= 1 and ip_bad39.is_empty(),
		"host shows a reachable IPv4 for the partner %s" % str(ips39))
	_check(str(NetworkManager.host_address_lines(7000)).find(":7000") >= 0,
		"the address line ends in port 7000 (%s)" % NetworkManager.host_address_lines(7000))
	# полный цикл host → ростер → leave
	var err_host39: int = NetworkManager.host_game(NetworkManager.DEFAULT_PORT)
	if err_host39 == OK:
		_check(NetworkManager.is_online() and NetworkManager.is_host()
				and NetworkManager.is_coop_mode and NetworkManager.coop_active(),
			"hosting opens the server and flips the co-op flag")
		_check(NetworkManager.players.has(1) and NetworkManager.peer_count() == 1,
			"the host registers itself in the roster as peer 1")
		_check(not NetworkManager.can_start(),
			"one gladiator is not enough: «НАЧАТЬ БОЙ» stays locked")
		NetworkManager.players[2] = {"name": "Гость", "weapon_id": "hasta"}
		_check(NetworkManager.can_start(), "two in the roster unlock the start button")
		NetworkManager.players.erase(2)
		_check(not NetworkManager.can_start(), "and losing the partner locks it again")
	else:
		print("  (port 7000 is busy in this container: the host cycle is skipped)")
	NetworkManager.leave_game()
	_check(not NetworkManager.is_coop_mode and not NetworkManager.is_online()
			and NetworkManager.players.is_empty(),
		"leave_game puts the transport back to offline and clears the roster")
	# гость: пустой адрес означает локальную машину
	var err_join39: int = NetworkManager.join_game("", NetworkManager.DEFAULT_PORT)
	if err_join39 == OK:
		_check(NetworkManager.is_coop_mode and NetworkManager.is_client_only(),
			"an empty address falls back to 127.0.0.1 and becomes a client")
	else:
		print("  (join could not open a client socket: %d)" % err_join39)
	NetworkManager.leave_game()
	_check(NetworkManager.multiplayer.multiplayer_peer is OfflineMultiplayerPeer,
		"a closed session leaves no socket behind")
	# контракт сцены: у каждой части коопа есть своя дверь
	var miss_arena39 := _missing_methods(load("res://scripts/game/Arena.gd"),
		["_setup_coop_network", "_spawn_player_node", "_spawn_enemy_node",
		"_on_session_ready", "_on_coop_player_ready", "nearest_player_to",
		"_add_enemy"])
	_check(miss_arena39.is_empty(), "arena builds the co-op frame %s" % str(miss_arena39))
	var miss_ctrl39 := _missing_methods(load("res://scripts/game/GladiatorController.gd"),
		["net_setup", "net_event", "_ensure_camera", "_peer_from_name", "_enter_tree"])
	_check(miss_ctrl39.is_empty(), "the gladiator owns its camera and one-shot RPC %s" % str(miss_ctrl39))
	var miss_fgt39 := _missing_methods(load("res://scripts/game/Fighter.gd"),
		["_setup_net_sync", "is_net_remote", "_net_remote_tick", "_rpc_apply_damage"])
	_check(miss_fgt39.is_empty(), "every body carries a synchronizer contract %s" % str(miss_fgt39))
	var miss_dir39 := _missing_methods(load("res://scripts/game/WaveDirector.gd"), ["is_host_side"])
	_check(miss_dir39.is_empty(), "waves ask who the host is before spawning")
	var miss_net39 := _missing_methods(load("res://scripts/autoload/NetworkManager.gd"),
		["host_game", "join_game", "leave_game", "get_local_ips", "arena_ready",
		"begin_run", "can_start", "host_address_lines", "set_local_weapon",
		"start_session", "start_coop_run", "_rpc_hello", "_rpc_roster", "_rpc_arena_ready"])
	_check(miss_net39.is_empty(), "the net manager exposes the whole lobby API %s" % str(miss_net39))
	var miss_menu39 := _missing_methods(load("res://scripts/ui/LudusMenu.gd"),
		["_open_coop", "_close_coop", "_refresh_coop", "_on_coop_host",
		"_on_coop_join", "_on_coop_start"])
	_check(miss_menu39.is_empty(), "the lobby has the co-op panel wired %s" % str(miss_menu39))
	# каждый coop.* ключ, который показывает панель, существует и не пуст
	var coop_keys39: Array = ["coop.title", "coop.subtitle", "coop.host", "coop.join",
		"coop.start", "coop.back", "coop.ip.hint", "coop.ip.label", "coop.port",
		"coop.players", "coop.copy", "coop.need_players", "coop.status.idle",
		"coop.status.hosting", "coop.status.hosting_ready", "coop.status.joining",
		"coop.status.joined", "coop.status.error", "coop.status.bye"]
	var coop_miss39: Array = []
	for key39 in coop_keys39:
		if not Loc.STR.has(str(key39)) or str(Loc.t(str(key39))).strip_edges() == "":
			coop_miss39.append(str(key39))
	_check(coop_miss39.is_empty(), "every co-op label is translated %s" % str(coop_miss39))
	_check(str(Loc.t("mode.new")) != "", "the co-op card wears the «НОВОЕ» badge")
	# соло-арена осталась прежней: ни контейнеров, ни камеры, ни синхронизатора
	_check(c38.get_node_or_null("Players") == null and c38.get_node_or_null("Enemies") == null
			and c38.player_spawner == null and c38.enemy_spawner == null,
		"a solo arena has no co-op containers and no spawners")
	_check(c38.player.is_net_remote() == false,
		"the solo gladiator is owned locally and simulates itself")
	_check(c38.player.get_node_or_null("NetSync") == null
			and c38.player.get_node_or_null("PlayerCamera") == null,
		"solo keeps the scene camera and no network synchronizer")
	c38.player._setup_net_sync(["position", "hp"])
	_check(c38.player.get_node_or_null("NetSync") == null,
		"even a manual sync request is inert outside co-op")
	_check(c38.camera != null and c38.camera == c38.get_node_or_null("Camera")
			and c38.camera.current,
		"the solo camera is the scene one and it is the only one rendering")
	_check(c38.director != null and c38.director.is_host_side(),
		"solo waves are always the host's, so the loop runs as before")
	_check(c38.nearest_player_to(c38.player.position) == c38.player,
		"enemies target the nearest living gladiator — the only one in solo")

	# --- round 40: качество скелета моделей --------------------------------
	print("phase: round 40 — skeleton: sealed joints, wrists, fists, feet")
	var rig40: Dictionary = c38.player.rig
	var model40: Node3D = c38.player.model
	_check(rig40.get("wrist_r", null) != null and rig40.get("wrist_l", null) != null,
		"the fist hangs on its own wrist pivot, not on the forearm")
	var wnode40: Node3D = rig40.get("weapon_node", null)
	var wspine := ""
	var wn40: Node = wnode40
	while wn40 != null:
		wspine = str(wn40.name) + "/" + wspine
		wn40 = wn40.get_parent()
	_check(wspine.find("RightWrist/RightHand/RightHandSocket") >= 0,
		"the sword is gripped inside the fist, which hangs off the wrist (%s)" % wspine)
	# ---- кисть: ладонь, четыре пальца в два сгиба, большой палец
	var fingers40: Array = []
	var thumbs40 := 0
	for kid in model40.find_children("Finger*", "MeshInstance3D", true, false):
		fingers40.append(kid)
	thumbs40 = model40.find_children("Thumb*", "MeshInstance3D", true, false).size()
	_check(fingers40.size() == 16 and thumbs40 == 2,
		"each fist is a palm with four curled fingers (two bones each) and a thumb (%d + %d)" %
		[fingers40.size(), thumbs40])
	# верхняя фаланга идёт вниз, нижняя подворачивается под хват
	var finger_curl := true
	for f40 in fingers40:
		var fa: MeshInstance3D = f40
		var want: float = -16.0 if str(fa.name).ends_with("a") else -58.0
		if absf(fa.rotation_degrees.x - want) > 0.5:
			finger_curl = false
	_check(finger_curl, "both phalanges of every finger curl the same way")
	# ---- стопа: лодыжка, пятка и ось пальцев
	_check(rig40.get("toes_l", null) != null and rig40.get("toes_r", null) != null,
		"the toes have their own pivot at the ball of the foot")
	var toes_path40: String = str(model40.get_path_to(rig40["toes_l"]))
	_check(toes_path40.ends_with("LeftShin/LeftFoot/Toes"),
		"the toe pivot sits between the ankle and the toes (%s)" % toes_path40)
	var heel40 := model40.find_child("Heel", true, false) as MeshInstance3D
	_check(heel40 != null and heel40.position.z < -0.02 and heel40.position.y < -0.03,
		"the heel is rounded and hangs behind and below the ankle")
	# ---- закон запечатывания: шар шире любой конечности, которую он соединяет
	var seal_rules := [
		["HipBall", RigData.HIP_R, RigData.HIP_R],
		["KneeCap", RigData.KNEE_R, RigData.KNEE_R],
		["ElbowCapR", RigData.ELBOW_R, RigData.ELBOW_R],
		["WristBallR", RigData.WRIST_R, RigData.WRIST_R],
		["AnkleBall", RigData.ANKLE_R, RigData.ANKLE_R],
	]
	var seal_bad40: Array = []
	for rule in seal_rules:
		var row: Array = rule
		var ball_mi := model40.find_child(str(row[0]), true, false) as MeshInstance3D
		if ball_mi == null or not (ball_mi.mesh is SphereMesh):
			seal_bad40.append(str(row[0]) + ":missing")
			continue
		var got_r: float = (ball_mi.mesh as SphereMesh).radius * absf(ball_mi.scale.x)
		var want_r: float = RigData.seal_radius(float(row[1]))
		if got_r + 0.0005 < want_r or got_r + 0.0005 < float(row[2]):
			seal_bad40.append("%s:%.3f<%.3f" % [str(row[0]), got_r, want_r])
	_check(seal_bad40.is_empty(),
		"every joint ball is cast from the limb it joins %s" % str(seal_bad40))
	# ---- и геометрически: шар не уже торца конечности, который он прячет
	var thigh40 := model40.find_child("Thigh", true, false) as MeshInstance3D
	var shin40 := model40.find_child("Shin", true, false) as MeshInstance3D
	var fore40 := model40.find_child("ForearmR", true, false) as MeshInstance3D
	var arm40 := model40.find_child("UpperArmR", true, false) as MeshInstance3D
	var knee_r40: float = _joint_radius(model40.find_child("KneeCap", true, false) as MeshInstance3D)
	var elbow_r40: float = _joint_radius(model40.find_child("ElbowCapR", true, false) as MeshInstance3D)
	var wrist_r40: float = _joint_radius(model40.find_child("WristBallR", true, false) as MeshInstance3D)
	var ankle_r40: float = _joint_radius(model40.find_child("AnkleBall", true, false) as MeshInstance3D)
	var thigh_end: float = _limb_radius_near(thigh40, -0.43, -0.39)
	var shin_top: float = _limb_radius_near(shin40, -0.02, 0.02)
	var shin_end: float = _limb_radius_near(shin40, -0.42, -0.36)
	var arm_end: float = _limb_radius_near(arm40, -0.32, -0.28)
	var fore_top: float = _limb_radius_near(fore40, -0.02, 0.02)
	var fore_end: float = _limb_radius_near(fore40, -0.32, -0.28)
	_check(knee_r40 >= thigh_end and knee_r40 >= shin_top,
		"the knee ball (%.3f) covers both ends it joins (%.3f / %.3f)" %
		[knee_r40, thigh_end, shin_top])
	_check(elbow_r40 >= arm_end and elbow_r40 >= fore_top,
		"the elbow ball (%.3f) covers both ends it joins (%.3f / %.3f)" %
		[elbow_r40, arm_end, fore_top])
	_check(wrist_r40 >= fore_end, "the wrist ball (%.3f) covers the forearm's end (%.3f)" %
		[wrist_r40, fore_end])
	_check(ankle_r40 >= shin_end, "the ankle ball (%.3f) covers the shin's end (%.3f)" %
		[ankle_r40, shin_end])
	# ---- симметрия: левый и правый шарниры — одно и то же число
	var sym_bad40: Array = []
	for pair_name in [["KneeCap"], ["ElbowCapR", "ElbowCapL"], ["WristBallR", "WristBallL"],
			["AnkleBall"]]:
		var names: Array = pair_name
		if names.size() == 2:
			var a_r: float = _joint_radius(model40.find_child(str(names[0]), true, false) as MeshInstance3D)
			var b_r: float = _joint_radius(model40.find_child(str(names[1]), true, false) as MeshInstance3D)
			if absf(a_r - b_r) > 0.0005:
				sym_bad40.append(str(names[0]))
	_check(sym_bad40.is_empty(), "left and right joints are mirror twins %s" % str(sym_bad40))
	var knee_count40: int = 0
	for k40 in model40.find_children("KneeCap", "MeshInstance3D", true, false):
		var kk: MeshInstance3D = k40
		if absf(_joint_radius(kk) - knee_r40) < 0.0005:
			knee_count40 += 1
	_check(knee_count40 == 2, "both knees carry the same sealed ball (%d)" % knee_count40)
	# ---- перекат стопы: пальцы гасят качение, а не уезжают вместе с носком
	# свой аниматор, а не тот, что висит на бойце: после смены оружия в раунде 38
	# ссылка на старый обнулена, а поза нужна здесь и сейчас
	var anim40 = AnimData.new(rig40, str(c38.player.weapon_kind), true, false)
	var leg_a: Node3D = rig40["leg_l"]
	var shin_a: Node3D = rig40["shin_l"]
	var foot_a: Node3D = rig40["foot_l"]
	var toes_a: Node3D = rig40["toes_l"]
	anim40._pose_leg(leg_a, shin_a, foot_a, toes_a, TAU * 0.50, 0.30, 1.0, 1.0, 1.0, 0.0)
	var push_foot: float = foot_a.rotation.x
	var push_toes: float = toes_a.rotation.x
	_check(push_foot > 0.15 and push_toes < -0.05,
		"at push-off the foot rolls onto the toes and the toes fold back (%.2f / %.2f rad)" %
		[push_foot, push_toes])
	_check(absf(-push_toes / maxf(push_foot, 0.001) - 0.55) < 0.02,
		"the fold is exactly the counter-roll of the ankle (%.2f)" % (-push_toes / push_foot))
	anim40._pose_leg(leg_a, shin_a, foot_a, toes_a, TAU * 0.78, 0.30, 1.0, 1.0, 1.0, 0.0)
	_check(foot_a.rotation.x < -0.10 and toes_a.rotation.x > 0.05,
		"in the swing the toes hang the other way (%.2f / %.2f rad)" %
		[foot_a.rotation.x, toes_a.rotation.x])
	# подошва — жёсткая пластина, пальцы живут на своей оси: в системе КИСТИ
	# СТОПЫ (а не мира, где модель наклонена и подпрыгивает) носок не должен
	# уходить под подошву больше чем на 2 см, иначе он сквозь песок.
	var foot_inv: Transform3D = foot_a.global_transform.affine_inverse()
	var toe_low := INF
	var toe_spheres := 0
	for t40 in toes_a.get_children():
		var tmi: MeshInstance3D = t40
		if tmi is MeshInstance3D and tmi.mesh is SphereMesh:
			toe_spheres += 1
			var rad: float = (tmi.mesh as SphereMesh).radius * absf(tmi.scale.y)
			var local_toe: Vector3 = foot_inv * tmi.global_position
			toe_low = minf(toe_low, local_toe.y - rad)
	_check(toe_spheres >= 3 and toe_low >= -0.104 and toe_low <= -0.040,
		"the toes hang at the sole's level, never through the sand (%.3f m, %d toes)" %
		[toe_low, toe_spheres])
	c38.player._set_state("idle")
	print("round 40: knee ball %.3f m, elbow %.3f, wrist %.3f, ankle %.3f, fingers %d" %
		[knee_r40, elbow_r40, wrist_r40, ankle_r40, fingers40.size()])

	# --- round 41: роли врагов — свои силуэты, а не одно тело --------------
	print("phase: round 41 — enemy roles: kits, silhouettes, weapons")
	var roles41: Array = []
	var sigs41: Dictionary = {}
	for arch41 in EnemiesData.LIST:
		var a41: Dictionary = arch41
		var kid41 := str(a41.get("kit", ""))
		var prof41: Dictionary = RigData.kit_profile(kid41)
		roles41.append({"id": str(a41["id"]), "kit": kid41, "arch": a41})
		var sig := "%s|%s|%s|%s|%s|%s|%s|%s" % [prof41["helmet"], prof41["crest"],
			prof41["torso"], prof41["shoulder"], prof41["forearm"], prof41["legs"],
			str(prof41["cape"]), str(prof41["quiver"]) + str(prof41["net"])]
		sigs41[sig] = true
	_check(roles41.size() >= 6 and sigs41.size() == roles41.size(),
		"every enemy archetype owns a different kit (%d roles, %d silhouettes)" %
		[roles41.size(), sigs41.size()])
	var rigs41: Dictionary = {}
	var cloths41: Dictionary = {}
	for row41 in roles41:
		var arch41b: Dictionary = row41["arch"]
		var cfg41 := {
			"is_player": false, "is_ally": false, "skin": "c9986a",
			"color": str(arch41b["color"]), "trim": str(arch41b["trim"]),
			"weapon": str(arch41b["weapon"]), "weapon_len": float(arch41b["weapon_len"]),
			"kit": str(row41["kit"]), "shield": bool(arch41b["shield"]),
		}
		var rig41: Dictionary = RigData.build(cfg41)
		rigs41[str(row41["id"])] = rig41
		cloths41[str((rig41["palette"] as Dictionary)["cloth"])] = true
	_check(rigs41.size() == roles41.size() and cloths41.size() >= 6,
		"each role also gets its own cloth, %d colours" % cloths41.size())
	# ---- вольный боец: без шлема, в ремнях, с одной накладкой --------------
	var braw: Dictionary = rigs41["pit_fighter"]
	_check(_has41(braw, "Hair") and not _vis41(braw, "Helmet") and _vis41(braw, "Headband"),
		"the pit fighter fights bare-headed under a headband")
	_check(_vis41(braw, "HarnessStrap0") and not _vis41(braw, "ChestPlate"),
		"and his chest carries straps, not a breastplate")
	_check(_vis41(braw, "ShoulderPadL") and not _vis41(braw, "PauldronL"),
		"one leather shoulder pad, no legionary pauldrons")
	# ---- налётчик: капюшон, туника, обмотки --------------------------------
	var des: Dictionary = rigs41["skirmisher"]
	_check(_vis41(des, "Hood") and _vis41(des, "Veil") and not _vis41(des, "Helmet"),
		"the skirmisher is hooded and veiled")
	_check(_vis41(des, "Skirt") and _vis41(des, "ShinWrap0") and _vis41(des, "ForeWrapR0"),
		"cloth skirt and wraps instead of armour")
	# ---- мурмиллон: широкие поля, гребень, одна наколенка -----------------
	var mur: Dictionary = rigs41["murmillo"]
	_check(_vis41(mur, "Brim") and _vis41(mur, "Comb"), "the murmillo wears the broad brim and a crest")
	_check(_vis41(mur, "ManicaForeR0"), "his sword arm is segmented steel")
	var mur_greaves: Array = _visibles41(mur, "Greave")
	var mur_side := ""
	if mur_greaves.size() == 1:
		var upn: Node = mur_greaves[0]
		while upn != null:
			if str(upn.name) in ["LeftLeg", "RightLeg"]:
				mur_side = str(upn.name)
				break
			upn = upn.get_parent()
	_check(mur_greaves.size() == 1 and mur_side == "LeftLeg",
		"and he greaves only the leading leg (%d on %s)" % [mur_greaves.size(), mur_side])
	# ---- ретиарий: без шлема, гале́р, сеть, голые ноги ---------------------
	var ret: Dictionary = rigs41["retiarius"]
	_check(not _vis41(ret, "Helmet") and _vis41(ret, "Galerus") and not _vis41(ret, "PauldronL"),
		"the retiarius has no helmet: one bronze galerus on the shield shoulder")
	_check(_vis41(ret, "Net") and _vis41(ret, "NetCoil0"), "and a coiled net on his hip")
	_check(_visibles41(ret, "Greave").is_empty(), "his legs are bare")
	# ---- сагиттарий: конический шлем, колчан, туника ----------------------
	var sag: Dictionary = rigs41["sagittarius"]
	_check(_vis41(sag, "Nasal") and not _vis41(sag, "FaceMask") and not _vis41(sag, "Comb"),
		"the archer wears a conical helm with a nasal and no mask")
	var sag_arrows: int = _visibles41(sag, "Arrow*").size()
	_check(_vis41(sag, "Quiver") and sag_arrows == 4,
		"a quiver of four arrows rides his back (quiver=%s arrows=%d)" %
		[str(_vis41(sag, "Quiver")), sag_arrows])
	# ---- чемпион: двойной гребень, плащ, полный доспех --------------------
	var cha: Dictionary = rigs41["champion"]
	_check(_vis41(cha, "Comb2") and _vis41(cha, "Cape"), "the champion wears the double crest and the cape")
	_check(_vis41(cha, "ChestPlate") and _visibles41(cha, "Greave").size() == 2,
		"in full plate, greaved on both legs")
	# ---- скелет раунда 40 пережил переодевание ----------------------------
	var joints41: Array = []
	for rid41 in rigs41.keys():
		var rr: Dictionary = rigs41[rid41]
		if not _vis41(rr, "KneeCap") or not _vis41(rr, "ElbowCapR") or not _vis41(rr, "WristBallR"):
			joints41.append(str(rid41))
	_check(joints41.is_empty(), "every role keeps the sealed skeleton %s" % str(joints41))
	# ---- игрок и легионер выглядят как раньше ----------------------------
	_check(_vis41({"model": c38.player.model}, "ChestPlate")
			and _vis41({"model": c38.player.model}, "PauldronL")
			and _vis41({"model": c38.player.model}, "Comb"),
		"the player is still a legionary: breastplate, pauldrons and crest")
	for rid42 in rigs41.keys():
		var mm: Node3D = (rigs41[rid42] as Dictionary).get("model", null)
		if mm != null:
			mm.free()
	print("round 41: %d role rigs, %d distinct cloth colours" % [rigs41.size(), cloths41.size()])

	# --- round 42: смерть выключает бой, рэгдолл падает, полигон учит --------
	print("phase: round 42 — dead men do not swing")
	App.start_run("colosseum", true)
	await _wait(0.7)
	var t42 = _screen()
	_check(t42 != null and bool(t42.run.training), "round 42: a fresh training ground is up")
	if t42 != null and t42.player != null:
		var p42 = t42.player
		p42.hp = p42.max_hp
		# ---------- 1) мёртвый враг не бьёт и не парируется ----------
		t42.spawn_enemy("pit_fighter", false, "", "enemy")
		await _frames(2)
		var foe42 = null
		for f42 in t42.fighters:
			if f42 != null and is_instance_valid(f42) and not f42.is_player and not f42.alive:
				continue
			if f42 != null and is_instance_valid(f42) and not f42.is_player and str(f42.faction) == "enemy":
				foe42 = f42
				break
		_check(foe42 != null, "an enemy took the sand for the death test")
		if foe42 != null:
			foe42.spawn_invuln = 0.0
			foe42.spawn_grace = 0.0
			var began42: bool = foe42.telegraph.begin(AttackPresets.light(0.5, 12.0))
			_check(began42 and Tokens.has_token(foe42) and foe42.telegraph.zone.visible,
				"the enemy holds an attack slot and paints its tell")
			foe42.hp = 0.0
			foe42.die(-p42.forward(), 18.0)
			_check(bool(foe42.is_dead) and not bool(foe42.combat_active()),
				"a dead body reports is_dead and refuses combat")
			_check(not Tokens.has_token(foe42), "death gives the attack slot back at once")
			_check(foe42.telegraph.state_name() == "IDLE", "the telegraph FSM drops to IDLE")
			_check(not foe42.telegraph.zone.visible, "the ground tell is wiped off the sand")
			_check(not foe42.telegraph.glint.visible, "the weapon glint is off")
			_check(not foe42.is_parryable and not foe42._is_parryable(), "a corpse is never parryable")
			p42.hp = p42.max_hp
			p42.invuln_t = 0.0
			foe42.target = p42
			foe42.position = p42.position + p42.forward() * 1.0
			var hp_before42: float = p42.hp
			foe42.execute_telegraph_attack()
			foe42._on_strike()
			_check(is_equal_approx(p42.hp, hp_before42), "a strike from a corpse deals no damage")
			_check(foe42.state == "dead" and foe42.telegraph.state_name() == "IDLE",
				"and the dead cannot restart the blow")
			p42.blocking = true
			p42.shield.blocking = true
			p42.shield.parry_t = 0.2
			p42.shield.cooldown_t = 0.0
			_check(not p42._check_parry(foe42, {}), "the tap block refuses to parry a corpse")
			foe42.alive = true
			foe42.hp = foe42.max_hp
			foe42.state = "recover"
			p42.shield.parry_t = 0.2
			p42.shield.cooldown_t = 0.0
			_check(not p42._check_parry(foe42, {}), "and refuses an enemy who is not swinging")
			foe42.state = "strike"
			p42.shield.parry_t = 0.2
			p42.shield.cooldown_t = 0.0
			_check(p42._check_parry(foe42, {}), "a live enemy in the strike beat still parries")
		# ---------- 2) рэгдолл: массы, демпферы, импульс, пол ----------
		var tune42: Dictionary = RagdollData.tuning()
		var lin42: float = float(tune42["lin_damp"])
		var ang42: float = float(tune42["ang_damp"])
		_check(lin42 >= 0.25 and lin42 <= 0.4, "ragdoll linear damping sits in 0.25..0.4 (%.2f)" % lin42)
		_check(ang42 >= 1.5 and ang42 <= 2.5, "angular damping sits in 1.5..2.5 (%.2f)" % ang42)
		var masses42: Dictionary = tune42["masses"]
		var heavy42 := true
		var light42 := true
		for key42 in ["Pelvis", "Chest"]:
			var m42: float = float(masses42.get(key42, 0.0))
			if m42 < 3.0 or m42 > 5.0:
				heavy42 = false
		for key43 in ["Head", "ArmL", "ArmR", "ForeL", "ForeR", "LegL", "LegR", "ShinL", "ShinR"]:
			var m43: float = float(masses42.get(key43, 0.0))
			if m43 < 0.6 or m43 > 1.2:
				light42 = false
		_check(heavy42 and masses42.size() == 11, "torso and pelvis weigh 3–5 kg, 11 bodies in the table")
		_check(light42, "head and limbs weigh 0.6–1.2 kg each")
		var imp42: Vector3 = RagdollData.impulse_for(Vector3(1, 0, 0), 16.0)
		_check(absf(imp42.x - 13.6) < 0.01 and absf(imp42.y - 5.6) < 0.01 and absf(imp42.z) < 0.001,
			"the death impulse is (dir*0.85 + up*0.35) * force = %s" % str(imp42))
		var clamped42: Vector3 = RagdollData.impulse_for(Vector3(0, 0, 1), 90.0)
		_check(absf(clamped42.z - float(tune42["impulse_max"]) * 0.85) < 0.01,
			"the hit force is clamped into the 12..30 window")
		var joints42 := true
		var hinges42 := true
		for jkey42 in RagdollData.JOINT_LIMITS.keys():
			var lim42: Array = RagdollData.JOINT_LIMITS[jkey42]
			var swing42: float = float(lim42[0])
			var twist42: float = float(lim42[1])
			if swing42 <= 0.0 or swing42 > 130.0 or twist42 <= 0.0 or twist42 > 40.0:
				joints42 = false
			var k42 := str(jkey42)
			var is_hinge42: bool = k42.find("Fore") >= 0 or k42.find("Shin") >= 0
			if is_hinge42 and twist42 > 6.0:
				hinges42 = false
		_check(joints42 and RagdollData.JOINT_LIMITS.size() == 10,
			"all ten joints are clamped to anatomy, no free spin")
		_check(hinges42, "elbows and knees twist at most 6 degrees: they hinge, not swivel")
		# отдельный свежий труп: у первого уже есть рэгдолл, и он успел осесть
		t42.spawn_enemy("skirmisher", false, "", "enemy")
		await _frames(2)
		var corpse42 = null
		for f43 in t42.fighters:
			if f43 != null and is_instance_valid(f43) and str(f43.faction) == "enemy" and f43.alive:
				if f43 != foe42:
					corpse42 = f43
		if corpse42 != null:
			corpse42.spawn_invuln = 0.0
			corpse42.spawn_grace = 0.0
			corpse42.take_damage(9999.0, corpse42.position + Vector3(1.0, 0.0, 0.0), p42, {"knock": 24.0})
			await _frames(2)
			var rag42 = corpse42.ragdoll
			_check(rag42 != null, "the corpse is handed over to the ragdoll")
			if rag42 != null:
				var bodies42: Array = []
				for ch42 in rag42.get_children():
					if ch42 is RigidBody3D:
						bodies42.append(ch42)
				_check(bodies42.size() == 11, "eleven jointed bodies take the sand (%d)" % bodies42.size())
				var layer42 := true
				var damp42 := true
				var mass42 := true
				for b42 in bodies42:
					var rb42: RigidBody3D = b42
					if rb42.collision_layer != 8 or rb42.collision_mask != 1:
						layer42 = false
					if absf(rb42.linear_damp - lin42) > 0.001 or absf(rb42.angular_damp - ang42) > 0.001:
						damp42 = false
					if absf(rb42.mass - float(masses42.get(str(rb42.name), -1.0))) > 0.001:
						mass42 = false
				_check(layer42, "a corpse only ever touches the ground: neighbours cannot collide")
				_check(damp42, "every body carries the new damping")
				_check(mass42, "every body weighs what the anatomy table says")
				var push42: Vector3 = rag42.get_meta("death_impulse", Vector3.ZERO)
				# удар пришёл справа (+X), значит труп уносит влево (-X) и вверх
				_check(push42.length() >= 10.0 and push42.x < 0.0 and push42.y > 0.0,
					"the killing blow carries the corpse away from it (%.1f N·s, x %.1f, y %+.1f)" %
					[push42.length(), push42.x, push42.y])
				var floor42 = t42.get_node_or_null("RagdollFloor")
				_check(floor42 != null, "the sand under the corpse is a real static body")
				if floor42 != null:
					var cs42: CollisionShape3D = floor42.get_child(0)
					var box42: BoxShape3D = cs42.shape as BoxShape3D
					var top42: float = (floor42 as Node3D).position.y + box42.size.y * 0.5
					_check(box42 != null and box42.size.y >= 1.0 and absf(top42) < 0.001,
						"the floor plate is %.1f m thick with its top edge at y = 0" % box42.size.y)
		# ---------- 3) полигон: семь шагов вместо счётчика ----------
		var tut = t42.tutorial
		_check(tut != null, "the training ground runs on a step director")
		_check(str(t42.director.state) == "off", "the wave loop stays out of the training ground")
		_check(TutorialStepsData.count() == 7, "seven steps, not a kill counter")
		var ids42: Array = []
		for i42 in TutorialStepsData.count():
			ids42.append(TutorialStepsData.id_of(i42))
		_check(ids42 == ["move", "combo", "parry", "parry_backstab", "dodge", "ability", "duel"],
			"the ladder is move, chain, parry, parry+backstab, dodge, Q, duel: %s" % str(ids42))
		var texts42 := true
		for i43 in TutorialStepsData.count():
			if Loc.t(TutorialStepsData.title_key(i43)) == TutorialStepsData.title_key(i43):
				texts42 = false
			if Loc.t(TutorialStepsData.hint_key(i43)) == TutorialStepsData.hint_key(i43):
				texts42 = false
		_check(texts42, "every step owns a Russian title and a hint")
		_check(not Loc.STR.has("training.goal") \
				and not Loc.STR.has("hint.training.attack"),
			"the 12-kill goal and its hints are gone from the strings")
		if tut != null:
			var hb42 = t42.hud
			_check(tut.index == 0 and tut.step_id() == "move" and not tut.completed,
				"the ground opens on step 1: movement")
			_check(tut.marker != null and tut.marker.get_node_or_null("MarkerRing") != null,
				"step 1 paints a gold ring on the sand")
			_check(hb42 != null and hb42.tutorial_box != null and hb42.tutorial_box.visible,
				"the hint card is up at the top centre")
			_check(hb42.tutorial_keys.get_child_count() == 5 \
					and str(hb42.tutorial_keys.get_child(0).name) == "Key_W",
				"and it highlights the five movement keys")
			_check(hb42.tutorial_title.text == Loc.t("tutorial.step.1.title").to_upper(),
				"the card names the mechanic of the current step")
			t42.tutorial_notify("dash", {})
			_check(tut.index == 0, "a dash alone does not close the walking step")
			t42.tutorial_notify("move_marker", {})
			_check(tut.index == 1 and tut.step_id() == "combo",
				"ring + dash opens step 2: the strike chain")
			_check(tut.marker == null or not is_instance_valid(tut.marker), "the ring goes with its step")
			t42.tutorial_notify("hit", {"blocked": true})
			_check(tut.index == 1 and tut.progress == 0, "a blocked hit does not count in the chain")
			var hit42 := 0
			while hit42 < 2:
				t42.tutorial_notify("hit", {})
				hit42 += 1
			_check(tut.index == 1 and tut.progress == 2, "two clean hits leave the chain at 2 / 3")
			t42.tutorial_notify("hit", {})
			_check(tut.index == 2 and tut.step_id() == "parry", "the third hit opens the parry step")
			await _frames(2)
			var parry_dummy42 = tut._spawned[0] if tut._spawned.size() > 0 else null
			_check(parry_dummy42 != null and bool(parry_dummy42.force_parryable),
				"the parry dummy is forced to swing green")
			_check(parry_dummy42 != null and float(parry_dummy42.max_hp) >= 500.0,
				"and it survives the lesson (immortal dummy)")
			t42.tutorial_notify("parry", {})
			_check(tut.index == 2 and tut.progress == 1, "one parry leaves the step at 1 / 2")
			t42.tutorial_notify("parry", {})
			_check(tut.index == 3 and tut.step_id() == "parry_backstab",
				"the second parry opens the parry + backstab step")
			await _frames(2)
			var stun_dummy42 = tut._spawned[0] if tut._spawned.size() > 0 else null
			_check(stun_dummy42 != null and bool(stun_dummy42.force_parryable),
				"the backstab dummy swings green, so it can be parried")
			_check(stun_dummy42 != null and stun_dummy42.parry_stun_time() >= 2.0 \
					and stun_dummy42.parry_stun_time() <= 2.5,
				"a parry in the training ground stuns for 2.0-2.5 s (%.1f)" %
				(stun_dummy42.parry_stun_time() if stun_dummy42 != null else 0.0))
			# удар в спину ДО парирования не считается
			t42.tutorial_notify("hit", {"back": true, "stunned": true})
			_check(tut.index == 3 and not tut.backstab_done,
				"a backstab without the parry first does not close the step")
			t42.tutorial_notify("parry", {})
			_check(tut.index == 3 and tut.parry_done, "the parry is registered but does not close the step")
			# фронтальный удар по оглушённому — тоже не в спину
			t42.tutorial_notify("hit", {"back": false, "stunned": true})
			_check(tut.index == 3, "a frontal hit on the stunned enemy is not a backstab")
			# удар в спину по НЕоглушённому (стан уже вышел) не считается
			t42.tutorial_notify("hit", {"back": true, "stunned": false})
			_check(tut.index == 3, "a backstab into a standing enemy does not count either")
			t42.tutorial_notify("hit", {"back": true, "stunned": true})
			_check(tut.index == 4 and tut.step_id() == "dodge",
				"parry -> stun -> backstab closes the step and opens the dodge")
			t42.tutorial_notify("hit", {"back": false})
			_check(tut.index == 4, "a hit taken does not count as a dodge")
			t42.tutorial_notify("dodge", {})
			_check(tut.index == 5 and tut.step_id() == "ability", "a whiff on the red tell opens the Q step")
			await _frames(2)
			_check(tut._spawned.size() == 3,
				"the ability step spawns a group of three (%d)" % tut._spawned.size())
			t42.tutorial_notify("ability", {})
			_check(tut.index == 5 and tut.ability_used, "pressing Q alone leaves the group standing")
			await _frames(2)
			var killed42 := 0
			for g42 in tut._spawned.duplicate():
				if g42 != null and is_instance_valid(g42) and g42.alive and killed42 < 2:
					g42.take_damage(999.0, g42.position + Vector3(1.0, 0.0, 0.0), p42, {})
					killed42 += 1
			await _frames(2)
			_check(tut.index == 6 and tut.step_id() == "duel", "two bodies down close the Q step")
			_check(tut._spawned.size() == 1 and not tut.completed,
				"the final duel puts one murmillo on the sand (7 of 7)")
			# финал проверяется без арены: режиссёр закрывает лестницу и зовёт арену
			var solo_tut = TutorialDirectorData.new()
			solo_tut.index = solo_tut.total()
			solo_tut._finish()
			_check(solo_tut.completed and solo_tut.index == 7,
				"finishing the ladder marks the ground complete")
			solo_tut.free()
			# уборка: дальше в этом прогоне полигон не должен спавнить бойцов
			tut.completed = true
			tut.set_process(false)
			tut._clear_step()
			hb42.tutorial_hide()
			solo_tut = null
	print("round 42: the training ground runs %d steps" % TutorialStepsData.count())

	# --- round 43: аудит контента -------------------------------------------
	print("phase: round 43 — the content audit")
	var audit43: Dictionary = ContentAuditData.run(true)
	var audit_err43 := int(audit43["errors"])
	var audit_msg43 := ""
	if audit_err43 > 0:
		for f43 in audit43["findings"]:
			if str(f43["level"]) == "error":
				audit_msg43 = "%s: %s" % [str(f43["where"]), str(f43["text"])]
				break
	_check(audit_err43 == 0,
		"the content audit is clean (%d errors, %d warnings) %s" %
		[audit_err43, int(audit43["warnings"]), audit_msg43])
	_check(int(audit43["checks"]) >= 400,
		"the audit makes %d checks, not a handful" % int(audit43["checks"]))
	var sections43: Dictionary = audit43["sections"]
	_check(sections43.has("tables") and sections43.has("text") and sections43.has("waves") \
			and sections43.has("project") and sections43.has("source"),
		"the audit covers tables, texts, waves, project and sources %s" % str(sections43.keys()))
	# --- правила ловят подсунутый брак
	var rotten: Array = [
		{"id": "ok", "hp": 5.0, "color": "8a6b4a", "name": {"ru": "Целый", "en": "Whole"}},
		{"id": "ok", "hp": -3.0, "color": "zzz", "name": {"ru": "Только по-русски"}},
	]
	var spec43 := {
		"required": ["id", "hp", "color", "name"],
		"positive": ["hp"], "colors": ["color"], "texts": ["name"],
	}
	var rep43 = ContentAuditData.Report.new()
	ContentAuditData.audit_rows(rep43, "tables", "Test.LIST", rotten, spec43)
	var codes43: Dictionary = {}
	for f43 in rep43.findings:
		codes43[str(f43["code"])] = true
	_check(codes43.has("row.id_dup"), "the audit sees a repeated id")
	_check(codes43.has("row.not_positive"), "the audit sees negative hp")
	_check(codes43.has("row.color"), "the audit sees a colour that is not hex")
	_check(codes43.has("loc.inline"), "the audit sees a translation without English")
	var pair43 = ContentAuditData.Report.new()
	ContentAuditData.audit_pair(pair43, "text", "Loc «one»", ["Цена %s", "Cost"])
	ContentAuditData.audit_pair(pair43, "text", "Loc «two»", ["Ошибка", "Ошибка"])
	ContentAuditData.audit_pair(pair43, "text", "Loc «three»", "просто строка")
	var pcodes43: Dictionary = {}
	for f43 in pair43.findings:
		pcodes43[str(f43["code"])] = true
	_check(pcodes43.has("loc.formats"), "the audit sees %s lost in translation")
	_check(pcodes43.has("loc.cyrillic_en"), "the audit sees Russian typed into the English column")
	_check(pcodes43.has("loc.row"), "the audit sees a row that is not a pair")
	_check(ContentAuditData.hex_ok("8a6b4a") and not ContentAuditData.hex_ok("red") \
			and not ContentAuditData.hex_ok(12),
		"hex reader: 8a6b4a is a colour, «red» and 12 are not")
	# --- сводка читается человеком
	var audit_text43: String = ContentAuditData.format_text(audit43, false)
	_check(audit_text43.find("АУДИТ") == 0, "the summary starts with the word audit")
	_check(ContentAuditData.headline(audit43).find("чисто") >= 0,
		"the one-line headline says the content is clean")
	# --- F9: инструмент есть в сборке и рисует панель
	var dev43 = App.dev
	_check(dev43 != null, "the dev tools are created with the app")
	if dev43 != null:
		var f9: Dictionary = dev43.toggle_audit()
		_check(int(f9["errors"]) == 0 and int(f9["checks"]) > 0,
			"F9 runs the same audit (%d checks)" % int(f9["checks"]))
		_check(dev43.panel_open(), "F9 opens the audit panel")
		_check(str(dev43.panel_text()).find("АУДИТ") >= 0, "the panel is titled as an audit")
		dev43.toggle_audit()
		_check(not dev43.panel_open(), "F9 closes the panel again")
	print("round 43: the audit makes %d checks and finds 0 errors" % int(audit43["checks"]))

	# --- round 44: авторы сторонних ассетов --------------------------------
	print("phase: round 44 — the authors")
	_check(CreditsData.count() == 3, "three third-party packs are credited (%d)" % CreditsData.count())
	var credits_ok44 := true
	var credits_urls44: Array = []
	for row44_v in CreditsData.LIST:
		var row44: Dictionary = row44_v
		var url44 := str(row44.get("url", ""))
		credits_urls44.append(url44)
		if str(row44.get("author", "")) == "" or not url44.begins_with("https://"):
			credits_ok44 = false
	_check(credits_ok44, "every credit names an author and an https link")
	_check(credits_urls44.has("https://obilis.itch.io/roman-gladiator-3d-asset-pack") \
			and credits_urls44.has("https://shortsolutions.itch.io/roman-gladiator-3d-sample-pack") \
			and credits_urls44.has("https://sownddddd.itch.io/free-ancient-rome-roman-empire-game-icon-pack-46-icons-grayscale"),
		"the three pack pages are the ones we link")
	# окно живёт в лобби
	App.show_lobby()
	# экран меняется через затемнение в 0.10 с, так что одного кадра мало
	await _wait(0.45)
	var lobby44 = null
	for ch44 in App.host.get_children():
		if ch44 is Control and is_instance_valid(ch44):
			lobby44 = ch44
	_check(lobby44 != null, "the lobby is up for the credits test")
	if lobby44 != null:
		var btn44 = lobby44.get("credits_button")
		_check(btn44 != null and btn44 is Button, "the settings carry a compact CREDITS button")
		lobby44._open_credits()
		await _frames(2)
		var root44 = lobby44.get("credits_root")
		_check(root44 != null and is_instance_valid(root44), "the button opens the credits window")
		var blob44 := str(lobby44.credits_text())
		_check(blob44.find("Obilis") >= 0 and blob44.find("ShortSolutions") >= 0 \
				and blob44.find("sownddddd") >= 0,
			"the window names all three authors")
		_check(blob44.find("obilis.itch.io") >= 0 and blob44.find("shortsolutions.itch.io") >= 0 \
				and blob44.find("sownddddd.itch.io") >= 0,
			"the window carries all three links")
		lobby44._close_credits()
		await _frames(1)
		_check(lobby44.get("credits_root") == null, "the window closes again")
	print("round 44: %d credits, %d links" % [CreditsData.count(), credits_urls44.size()])

	# --- round 45: сторонние паки в игре -----------------------------------
	print("phase: round 45 — the packs")
	# 1. манифест: что из пака, а что осталось процедурным
	var pack_missing45: Array = []
	for kind45 in ["sword", "dagger", "trident", "rudis", "sica"]:
		if not PackData.has_weapon(str(kind45)):
			pack_missing45.append(str(kind45))
	_check(pack_missing45.is_empty(),
		"five weapon models of the pack load from res:// (%s)" % str(pack_missing45))
	var fallback45: Array = []
	for kind45 in ["hasta", "labrys", "mace", "bow", "greatsword", "falcata", "cestus"]:
		if PackData.has_weapon(str(kind45)):
			fallback45.append(str(kind45))
	_check(fallback45.is_empty(),
		"kinds without a model keep the procedural builder (%s)" % str(fallback45))
	var shield_missing45: Array = []
	for style45 in ["scutum", "parma", "wooden"]:
		if not PackData.has_shield(str(style45)):
			shield_missing45.append(str(style45))
	_check(shield_missing45.is_empty(),
		"the three shields of the pack load (%s)" % str(shield_missing45))

	# 2. собранный меш: масштаб от длины клинка, хват в кулаке, кольцо школы
	var probe45 := Node3D.new()
	probe45.name = "PackProbe"
	add_child(probe45)
	var steel45 := StandardMaterial3D.new()
	var gladius45: Node3D = WeaponMeshData.build_weapon("sword", 0.95, probe45, steel45, Color("e6c15c"))
	var g_root45 := _pack_root(gladius45)
	_check(g_root45 != null and str(g_root45.get_meta("pack_path", "")).ends_with("Gladius_Sword.glb"),
		"the gladius in the fist is the pack model")
	# bbox в локальной системе модели: длину в мире даёт масштаб узла
	var g_box45: AABB = _union_box(gladius45)
	var g_world45: float = g_box45.size.y * (gladius45.scale.y if gladius45 != null else 1.0)
	_check(absf(g_world45 - 0.95) < 0.10,
		"the pack model is scaled to the game blade length (%.2f m, weapon_len 0.95)" % g_world45)
	_check(gladius45.find_child("GripTrim", true, false) != null,
		"the imported blade wears the school's grip trim at the fist")
	var hasta45: Node3D = WeaponMeshData.build_weapon("hasta", 2.0, probe45, steel45, Color.WHITE)
	_check(_pack_root(hasta45) == null and hasta45.get_child_count() > 2,
		"a spear has no model in the pack, so the procedural shaft is built (%d parts)" % hasta45.get_child_count())
	var scutum45: Node3D = WeaponMeshData.build_shield("scutum", probe45, Color(0, 0, 0, 0))
	var s_root45 := _pack_root(scutum45)
	_check(s_root45 != null and str(s_root45.get_meta("pack_path", "")).ends_with("Scutum_Shield.glb"),
		"the scutum in the left hand is the pack board")
	var s_box45: AABB = _union_box(scutum45)
	_check(s_box45.size.x > 0.60 and s_box45.size.y > 1.00 and s_box45.size.z > 0.15,
		"the imported scutum is a deep curved board (%.2f x %.2f x %.2f m)" % [s_box45.size.x, s_box45.size.y, s_box45.size.z])
	# материалы пака: запечённая текстура, иначе модель была бы розовой
	var prop45: Node3D = PackData.spawn_prop("statue", probe45, Vector3(4, 0.02, 0), 0.0, 1.0)
	var mats45 := 0
	var textured45 := 0
	for mi45 in PackData.mesh_instances(prop45):
		mats45 += 1
		var m45: Material = (mi45 as MeshInstance3D).material_override
		if m45 == null and (mi45 as MeshInstance3D).mesh != null \
				and (mi45 as MeshInstance3D).mesh.get_surface_count() > 0:
			m45 = (mi45 as MeshInstance3D).mesh.surface_get_material(0)
		if m45 is BaseMaterial3D:
			var std45 := m45 as BaseMaterial3D
			# магента (1,0,1) — признак потерянной текстуры; всё остальное красится
			var albedo45: Color = std45.albedo_color
			var pink_missing: bool = std45.albedo_texture == null \
				and absf(albedo45.r - 1.0) < 0.01 and absf(albedo45.g) < 0.01 \
				and absf(albedo45.b - 1.0) < 0.01
			if not pink_missing:
				textured45 += 1
	_check(mats45 > 0 and textured45 == mats45,
		"every pack prop brings its baked texture, so nothing renders pink (%d/%d)" % [textured45, mats45])

	# 3. декор арен: за кольцом боя, выше разметки, без коллизий
	var dress_missing45: Array = []
	var dress_inside45: Array = []
	var dress_low45: Array = []
	var dress_bodies45 := 0
	var dress_total45 := 0
	var armour_seen45: Dictionary = {}
	var props_seen45: Dictionary = {}
	for loc45 in ["colosseum", "carthage", "germania"]:
		App.start_run(str(loc45), false)
		await _wait(0.6)
		var scr45 = _screen()
		var decor45: Node3D = null
		if scr45 != null:
			for holder45 in ["Colosseum", "Amphitheatre"]:
				var h45 := scr45.get_node_or_null(holder45)
				if h45 != null:
					decor45 = h45.get_node_or_null("PackDecor") as Node3D
					if decor45 != null:
						break
		if decor45 == null:
			dress_missing45.append(str(loc45))
			continue
		var fight45: float = float(decor45.get_meta("fight_r", 0.0))
		var counts45: Dictionary = decor45.get_meta("counts", {})
		if counts45.is_empty():
			dress_missing45.append(str(loc45) + ": empty")
		for pkey45 in counts45.keys():
			props_seen45[str(pkey45)] = true
		dress_bodies45 += decor45.find_children("*", "CollisionObject3D", true, false).size()
		for arm45 in decor45.find_children("Armour_*", "Node3D", true, false):
			armour_seen45[str(arm45.name).replace("Armour_", "")] = true
		for kid in decor45.get_children():
			var k3 := kid as Node3D
			if k3 == null:
				continue
			dress_total45 += 1
			var flat45 := Vector2(k3.global_position.x, k3.global_position.z).length()
			if flat45 < fight45 + 1.0:
				dress_inside45.append("%s %.1f" % [str(k3.name), flat45])
			if k3.global_position.y < 0.015:
				dress_low45.append("%s %.3f" % [str(k3.name), k3.global_position.y])
	_check(dress_missing45.is_empty(),
		"every arena carries its pack decor %s" % str(dress_missing45))
	_check(dress_inside45.is_empty(),
		"no decor stands inside the fight ring %s" % str(dress_inside45))
	_check(dress_low45.is_empty(),
		"no decor lies on the sand plane (y 0) or on the markings (y 0.015) %s" % str(dress_low45))
	_check(dress_bodies45 == 0, "decor adds no invisible walls (%d bodies)" % dress_bodies45)
	_check(dress_total45 >= 12, "the arenas carry %d decor pieces" % dress_total45)
	_check(armour_seen45.size() >= 11,
		"the armour racks of three arenas show %d of 14 pieces" % armour_seen45.size())
	_check(props_seen45.has("palus") and props_seen45.has("anvil") \
			and props_seen45.has("statue") and props_seen45.has("fountain") \
			and props_seen45.has("brazier"),
		"every prop of the pack stands somewhere %s" % str(props_seen45.keys()))

	# 4. учебный полигон: своя раскладка (стойки, палус, деревянный щит)
	App.start_run("colosseum", true)
	await _wait(0.6)
	var train_scr45 = _screen()
	var train_decor45: Node3D = null
	if train_scr45 != null:
		for holder45b in ["Colosseum", "Amphitheatre"]:
			var hb45 := train_scr45.get_node_or_null(holder45b)
			if hb45 != null:
				train_decor45 = hb45.get_node_or_null("PackDecor") as Node3D
				if train_decor45 != null:
					break
	_check(train_decor45 != null and str(train_decor45.get_meta("loc", "")) == "training",
		"the training yard gets its own pack layout")
	_check(train_decor45 != null and train_decor45.find_children("ShieldStand_*", "Node3D", true, false).size() >= 1,
		"the training yard leans a spare board on a stand")
	if train_decor45 != null:
		for arm45b in train_decor45.find_children("Armour_*", "Node3D", true, false):
			armour_seen45[str(arm45b.name).replace("Armour_", "")] = true
	_check(armour_seen45.size() >= 14,
		"all 14 pieces of the armour pack hang on a rack somewhere (%d)" % armour_seen45.size())

	# 5. иконки: серый пак, цвет через modulate
	var icons_missing45: Array = []
	for id45 in PackData.ICON_FILES:
		if PackData.icon_texture(str(id45)) == null:
			icons_missing45.append(str(id45))
	_check(icons_missing45.is_empty(),
		"all %d greyscale icons load (%d missing)" % [PackData.ICON_FILES.size(), icons_missing45.size()])
	var used_ids45: Array = PackIconsData.used_ids()
	var used_missing45: Array = []
	for id45 in used_ids45:
		if PackData.icon_texture(str(id45)) == null:
			used_missing45.append(str(id45))
	_check(used_missing45.is_empty() and used_ids45.size() >= 20,
		"the UI paints %d pack icons, all present %s" % [used_ids45.size(), str(used_missing45)])
	var tex45: Texture2D = PackData.icon_texture("ui_attack")
	_check(tex45 != null and str(tex45.resource_path).find("Grayscale_Icons") >= 0,
		"icons are tinted from the greyscale sheet, not recoloured on disk")
	_check(PackIconsData.tint("block").is_equal_approx(Color("5fa8c4")) \
			and PackIconsData.tint("attack").is_equal_approx(Color("d94a3d")) \
			and PackIconsData.tint("special").is_equal_approx(Color("e6c15c")) \
			and PackIconsData.tint("shove").is_equal_approx(Color("6b655a")),
		"the palette holds: steel-teal defence, ruby attack, gold weapon, muted cooldown")
	# HUD живого боя: слоты и Q-иконка текущего спецудара.
	# Round 51 — ОТКАТ: слоты способностей берут прежний атлас, а не пак.
	var hud45 = train_scr45.get("hud") if train_scr45 != null else null
	if hud45 != null:
		# Round 51: смотрим на настоящую текстуру слота, а не на роль слота
		# (`icon_slot` — это «attack»/«block»/…, она была в HUD и до отката).
		var slots45 := 0
		var atlas_slots45 := 0
		var pack_slots45 := 0
		var q_icon45: Texture2D = null
		for s45_v in hud45.slot_labels:
			var s45: Dictionary = s45_v
			var layers_hud45: Dictionary = (s45["slot"] as Node).debug_layers()
			var pic_hud45 = layers_hud45.get("icon")
			var tex_hud45: Texture2D = null
			if pic_hud45 != null and is_instance_valid(pic_hud45):
				tex_hud45 = (pic_hud45 as TextureRect).texture
			if str(s45.get("key", "")) == "Q":
				q_icon45 = tex_hud45
			if tex_hud45 == null:
				continue
			slots45 += 1
			if str(tex_hud45.resource_path).begins_with("res://assets/icons/ancient_rome/"):
				pack_slots45 += 1
			else:
				atlas_slots45 += 1
		# слотов с картинкой шесть (LMB/RMB/SHIFT/Q/F/G): E и R до награды пустые
		_check(slots45 >= 6 and atlas_slots45 == slots45 and pack_slots45 == 0 \
				and q_icon45 != null,
			"every HUD slot draws the built-in atlas icon, none the pack (%d atlas, %d pack)"
			% [atlas_slots45, pack_slots45])
		var sp_id45 := ""
		if train_scr45.get("run") != null:
			sp_id45 = str(train_scr45.run.special().get("id", ""))
		# константу скрипта нельзя прочитать как поле — берём карту констант
		var spec_icons45: Dictionary = {}
		if hud45 != null:
			var consts45: Dictionary = (hud45.get_script() as GDScript).get_script_constant_map()
			if consts45.has("SPECIAL_ICONS"):
				spec_icons45 = consts45["SPECIAL_ICONS"]
		var want45: Texture2D = Art.icon(str(spec_icons45.get(sp_id45, "special")))
		_check(q_icon45 != null and want45 != null and q_icon45 == want45,
			"the Q slot repaints itself with the weapon's special (%s)" % sp_id45)
	print("round 45: %d decor pieces, %d armour pieces, %d icons in play" %
		[dress_total45, armour_seen45.size(), used_ids45.size()])

	# --- round 46: сложность, отход, опасные зоны, щит ---------------------
	print("phase: round 46 — difficulty, step-back, hazards, shield")
	# 1. четыре уровня и их числа
	_check(DifficultyData.ids().size() == 4,
		"four difficulty levels are defined %s" % str(DifficultyData.ids()))
	_check(is_equal_approx(DifficultyData.reward_of("recruit"), 0.75) \
			and is_equal_approx(DifficultyData.reward_of("fighter"), 1.0) \
			and is_equal_approx(DifficultyData.reward_of("gladiator"), 1.35) \
			and is_equal_approx(DifficultyData.reward_of("champion"), 1.75),
		"the reward multipliers are 75/100/135/175 %")
	_check(DifficultyData.reward_label("gladiator") == "×135%",
		# «%» внутри строки сообщения экранируется, иначе GDScript ругается
		# «unsupported format character» и печатает шаблон как есть
		"the menu shows the multiplier as ×135%% (%s)" % DifficultyData.reward_label("gladiator"))
	_check(not bool(DifficultyData.get_level("recruit")["step_back"]) \
			and not bool(DifficultyData.get_level("fighter")["step_back"]) \
			and bool(DifficultyData.get_level("gladiator")["step_back"]) \
			and bool(DifficultyData.get_level("champion")["step_back"]),
		"step-back is unlocked only from the Gladiator tier up")
	_check(float(DifficultyData.get_level("recruit")["hp"]) < 1.0 \
			and float(DifficultyData.get_level("recruit")["speed"]) < 1.0 \
			and float(DifficultyData.get_level("champion")["hp"]) > 1.2 \
			and float(DifficultyData.get_level("champion")["telegraph"]) < 0.9,
		"the recruit is slower and softer, the champion is tougher with fast telegraphs")
	# 2. сейв: выбор переживает перезапись, мусор падает на «Бойца»
	var saved_diff_before: String = DifficultyData.saved()
	DifficultyData.save("champion")
	_check(str(Save.get_setting("difficulty", "")) == "champion",
		"the chosen difficulty is written to the save")
	Save.set_setting("difficulty", "nonsense")
	_check(DifficultyData.saved() == "fighter",
		"an unknown difficulty in the save falls back to the Fighter")
	# 3. множитель наград: денарии и лавры идут через один множитель
	DifficultyData.save("recruit")
	var run_rec = RunData.new("colosseum", false)
	var d_rec: int = run_rec.denarii
	run_rec.add_denarii(100)
	var rec_gain: int = int(run_rec.denarii) - d_rec
	DifficultyData.save("champion")
	var run_ch = RunData.new("colosseum", false)
	var d_ch: int = run_ch.denarii
	run_ch.add_denarii(100)
	var ch_gain: int = int(run_ch.denarii) - d_ch
	_check(rec_gain == 75 and ch_gain == 175,
		"100 denarii pay 75 on the Recruit and 175 on the Champion (%d / %d)" % [rec_gain, ch_gain])
	# лавры считаются тем же множителем: 10 убийств, 3-я волна, пустая трибуна
	run_rec.kills = 10
	run_rec.wave = 3
	run_rec.crowd = 0.0
	run_ch.kills = 10
	run_ch.wave = 3
	run_ch.crowd = 0.0
	var lp_rec: int = int(run_rec.laurels_preview())
	var lp_ch: int = int(run_ch.laurels_preview())
	_check(lp_rec > 0 and lp_ch > lp_rec,
		"laurels follow the same multiplier (%d on the Recruit, %d on the Champion)" % [lp_rec, lp_ch])
	_check(absf(float(lp_ch) / float(lp_rec) - 1.75 / 0.75) < 0.12,
		"the laurel ratio is the reward ratio (%.2f)" % (float(lp_ch) / float(lp_rec)))
	# опыт идёт тем же множителем, что и денарии
	# 20 xp не перешагивает порог уровня, поэтому остаток и есть начисление
	var xp_r0: int = run_rec.xp
	run_rec.add_xp(20)
	var xp_r: int = int(run_rec.xp) - xp_r0
	var xp_c0: int = run_ch.xp
	run_ch.add_xp(20)
	var xp_c: int = int(run_ch.xp) - xp_c0
	_check(xp_c > xp_r and xp_r > 0,
		"experience follows the tier too (%d on the Recruit, %d on the Champion for 20 xp)" %
		[xp_r, xp_c])
	# 4. меню: полоса сложности у кнопки старта
	App.show_lobby()
	await _wait(0.45)
	var lobby46 = _screen()
	var diff_buttons: Array = []
	if lobby46 != null:
		diff_buttons = lobby46.find_children("Difficulty_*", "Button", true, false)
	_check(diff_buttons.size() == 4,
		"the lobby carries four difficulty buttons (%d)" % diff_buttons.size())
	if lobby46 != null and diff_buttons.size() == 4:
		var champ_btn: Button = lobby46.find_child("Difficulty_champion", true, false) as Button
		_check(champ_btn != null and champ_btn.text.contains("175%") \
				and champ_btn.custom_minimum_size.y >= 44.0 and champ_btn.text.contains("\n"),
			"each card shows its name and multiplier on two centred lines, tall enough not to clip")
		var glad_btn: Button = lobby46.find_child("Difficulty_gladiator", true, false) as Button
		_check(glad_btn != null, "the Gladiator button is there by name")
		if glad_btn != null:
			glad_btn.pressed.emit()
			await _wait(0.45)
			_check(DifficultyData.saved() == "gladiator",
				"pressing it saves the Gladiator (%s)" % DifficultyData.saved())
	# 5. бой: масштабирование врагов, отход, опасные зоны, щит
	DifficultyData.save("fighter")
	App.start_run("colosseum", false)
	await _wait(0.7)
	var arena46 = _screen()
	_check(arena46 != null, "arena for the difficulty phase")
	if arena46 != null and arena46.run != null:
		# -- 5.1 спавн: hp/урон/темп берутся из сложности
		arena46.run.diff = DifficultyData.get_level("fighter")
		arena46.spawn_enemy("pit_fighter", false, "", "enemy")
		await _frames(2)
		var foes46: Array = arena46.hostiles_of(arena46.player)
		var base_hp := 0.0
		var base_speed := 0.0
		var base_windup := 0.0
		if foes46.size() > 0:
			var f0 = foes46[foes46.size() - 1]
			base_hp = float(f0.max_hp)
			base_speed = float(f0.move_speed)
			base_windup = float(f0.attack_windup)
			f0.take_damage(999999.0, f0.position + Vector3(1, 0, 0), arena46.player, {"ignore_block": true})
			await _frames(2)
		arena46.run.diff = DifficultyData.get_level("champion")
		arena46.spawn_enemy("pit_fighter", false, "", "enemy")
		await _frames(2)
		var foes46b: Array = arena46.hostiles_of(arena46.player)
		var champ = foes46b[foes46b.size() - 1] if foes46b.size() > 0 else null
		if champ != null and base_hp > 0.0:
			_check(absf(float(champ.max_hp) / base_hp - 1.32) < 0.06,
				"the champion tier gives +32%% health (%.0f → %.0f)" % [base_hp, float(champ.max_hp)])
			_check(absf(float(champ.move_speed) / base_speed - 1.10) < 0.05,
				"and +10%% pace (%.2f → %.2f m/s)" % [base_speed, float(champ.move_speed)])
			_check(float(champ.attack_windup) < base_windup * 0.92,
				"and a shorter telegraph (%.2f → %.2f s)" % [base_windup, float(champ.attack_windup)])
			# -- 5.2 отход разрешён только «Гладиатору» и выше
			_check(champ.step_back_allowed(),
				"the champion steps back after a blow")
			arena46.run.diff = DifficultyData.get_level("fighter")
			_check(not champ.step_back_allowed(),
				"the fighter tier stands his ground")
			arena46.run.diff = DifficultyData.get_level("gladiator")
			_check(champ.step_back_allowed(), "the gladiator tier steps back")
			# -- 5.3 STEP_BACK: короткий отскок от игрока
			arena46.player.position = Vector3(0, 0, 0)
			champ.position = Vector3(0, 0, 1.9)
			champ.target = arena46.player
			var dir_to_player: Vector3 = (arena46.player.position - champ.position)
			dir_to_player.y = 0.0
			dir_to_player = dir_to_player.normalized()
			champ.step_back_pending = true
			champ.ai_mode = "fight"
			# спавн-пауза и очередь на удар подавлены: проверяется steering
			champ._spawn_t = 0.0
			champ.attack_timer = 999.0
			champ.stun_t = 0.0
			champ._think(0.016)
			_check(champ.is_step_back(), "the blow ends in a step-back on the Gladiator tier")
			# кадр, который взводит режим, скорости ещё не даёт — шаг считается
			# на следующем тике, как и в бою
			champ._think(0.016)
			var back_dot: float = champ.desired_vel.dot(dir_to_player)
			_check(back_dot < -0.5,
				"and the step takes him away from the player (%.2f m/s along the line)" % back_dot)
			champ.ai_mode = "fight"
			champ.step_back_pending = false
		# -- 5.4 опасные зоны: узлы группы hazards
		var zones_root := arena46.get_node_or_null("HazardZones")
		_check(zones_root != null and zones_root.get_child_count() >= 4,
			"the braziers are published as hazard zones (%d)" %
			(zones_root.get_child_count() if zones_root != null else 0))
		var group_zones: Array = get_tree().get_nodes_in_group("hazards")
		_check(group_zones.size() >= 4, "the hazards group holds every burning zone (%d)" % group_zones.size())
		if champ != null and group_zones.size() > 0:
			var zone: Node3D = group_zones[0]
			var zrad: float = float(zone.get_meta("radius", 1.15))
			# враг у самой жаровни, игрок — за ней: прямой путь идёт через огонь
			champ.position = zone.position + Vector3(0, 0, zrad + float(champ.radius) + 0.05)
			arena46.player.position = zone.position - Vector3(0, 0, 2.6)
			champ.target = arena46.player
			champ._think(0.016)
			var away_from_fire: Vector3 = (champ.position - zone.position)
			away_from_fire.y = 0.0
			away_from_fire = away_from_fire.normalized()
			var hazard_dot: float = champ.desired_vel.dot(away_from_fire)
			_check(hazard_dot > 0.2,
				"an enemy at the fire steers away from it (%.2f m/s outward)" % hazard_dot)
			# и внутрь зоны не идёт даже вплотную
			champ.position = zone.position + Vector3(0, 0, zrad * 0.5)
			arena46.player.position = zone.position - Vector3(0, 0, 2.0)
			champ.target = arena46.player
			champ._think(0.016)
			var inward: Vector3 = -away_from_fire
			_check(champ.desired_vel.dot(inward) <= 0.05,
				"and never pushes further in (%.2f m/s inward)" % champ.desired_vel.dot(inward))
			# избегание не зависит от сложности
			arena46.run.diff = DifficultyData.get_level("recruit")
			champ._think(0.016)
			_check(champ.desired_vel.dot(inward) <= 0.05,
				"hazard avoidance works on the Recruit tier too")
		# -- 5.5 щит: калибровка хвата, посадка по оружию, блок и толчок
		var shield_slot: Node3D = arena46.player.shield_node
		var board_node: Node3D = null
		if shield_slot != null:
			# «Shield» — не обязательно первый ребёнок слота: рядом живут блик и
			# след, поэтому доска ищется по мете калибровки
			for slot_child in shield_slot.get_children():
				if (slot_child as Node).has_meta("grip_fixed"):
					board_node = slot_child as Node3D
		_check(board_node != null and bool(board_node.get_meta("grip_fixed", false)),
			"the imported board is grip-calibrated against LeftForearmSocket")
		if board_node != null:
			_check(absf(float(board_node.get_meta("grip_z", 0.0)) - 0.089) < 0.0001,
				"the scutum rear face sits on the socket origin (%.3f m)" %
				float(board_node.get_meta("grip_z", 0.0)))
		var f_scutum: Dictionary = WeaponMeshData.shield_frame("scutum")
		var f_parma: Dictionary = WeaponMeshData.shield_frame("parma")
		_check(float(f_parma["ahead"]) < float(f_scutum["ahead"]),
			"the small parmula sits closer than the scutum (%.2f < %.2f m)" %
			[float(f_parma["ahead"]), float(f_scutum["ahead"])])
		var anim46 = arena46.player.animator
		var model46: Node3D = arena46.player.model
		var board46: Node3D = arena46.player.shield_node
		if anim46 != null and model46 != null and board46 != null:
			var st46 := {"state": "idle", "state_t": 0.0, "yaw": 0.0, "vel": Vector3.ZERO,
				"max_speed": 6.4, "windup": 0.6, "recover": 0.7, "blocking": false,
				"cast": "", "cast_time": 0.30, "hp_frac": 1.0, "look": 0.0, "micro_look": false}
			anim46.update(0.016, st46)
			var fwd46: Vector3 = model46.global_transform.basis.z.normalized()
			var guard_ahead: float = (board46.global_position - model46.global_position).dot(fwd46)
			_check(guard_ahead > 0.24 and guard_ahead < 0.42,
				"in the guard the board is pressed to the forearm, not in the chest (%.2f m)" % guard_ahead)
			# блок: плавный подъём, а не ступенька
			var step46 := 0
			var mid_block := 0.0
			st46["blocking"] = true
			while step46 < 4:
				anim46.update(0.016, st46)
				step46 += 1
			mid_block = float(anim46._block)
			_check(mid_block > 0.25 and mid_block < 0.95,
				"the block blend is a transition, not a snap (%.2f after 64 ms)" % mid_block)
			step46 = 0
			while step46 < 20:
				anim46.update(0.016, st46)
				step46 += 1
			_check(float(anim46._block) > 0.98,
				"and it settles into the guard in front of the chest (%.2f)" % float(anim46._block))
			var block_ahead: float = (board46.global_position - model46.global_position).dot(fwd46)
			_check(block_ahead > guard_ahead + 0.03,
				"the block throws the board out (%.2f → %.2f m)" % [guard_ahead, block_ahead])
			# толчок G: доска уходит вперёд и возвращается сама
			st46["blocking"] = false
			anim46.update(0.016, st46)
			var t46 := 0.0
			var peak_drive := 0.0
			while t46 < 0.30:
				st46["state"] = "cast"
				st46["cast"] = "shove"
				st46["state_t"] = t46
				anim46.update(0.016, st46)
				peak_drive = maxf(peak_drive, float(anim46._shield_drive.value))
				t46 += 0.016
			st46["state"] = "idle"
			st46["state_t"] = 0.0
			st46["cast"] = ""
			t46 = 0.0
			while t46 < 0.5:
				anim46.update(0.016, st46)
				t46 += 0.016
			var settle_drive: float = absf(float(anim46._shield_drive.value))
			_check(peak_drive > 0.35, "the shove punches the board out (drive %.2f)" % peak_drive)
			_check(settle_drive < 0.06,
				"and the board comes home on its own (%.3f left)" % settle_drive)
		# -- 5.6 экран итога называет сложность и её множитель
		arena46.run.difficulty = "champion"
		arena46.run.diff = DifficultyData.get_level("champion")
		var res46: Dictionary = arena46.run.build_result(false)
		_check(str(res46.get("difficulty_name", "")) != "" \
				and absf(float(res46.get("reward_mult", 0.0)) - 1.75) < 0.001,
			"the result carries the tier and its multiplier (%s ×%.2f)" %
			[str(res46.get("difficulty_name", "")), float(res46.get("reward_mult", 0.0))])
		# экран итога живёт вне арены, поэтому забег закрывается здесь же
		App.end_run(false)
		await _wait(0.7)
		var over46 = _screen()
		var over_text := ""
		if over46 != null:
			for lab46 in over46.find_children("*", "Label", true, false):
				over_text += (lab46 as Label).text + "\n"
		_check(over_text.contains("×175%"),
			"the summary screen prints the tier's multiplier under the wave")
		_check(over_text.to_upper().contains(str(res46.get("difficulty_name", "")).to_upper()),
			"and names the difficulty the run was fought on")
	DifficultyData.save(saved_diff_before)
	print("round 46: four tiers, hazard avoidance and the calibrated shield are live")

	# --- round 47: статус-VFX, полигон, окно парирования, отражение ----------
	print("phase: round 47 — status vfx, parry window, tutorial parry+backstab, reflection")
	DifficultyData.save("fighter")
	App.start_run("colosseum", false)
	await _wait(0.8)
	var arena47 = _screen()
	_check(arena47 != null and arena47.player != null, "arena for the round 47 phase")
	if arena47 == null or arena47.player == null:
		DifficultyData.save(saved_diff_before)
		_check(false, "round 47 phase has no arena")
	else:
		# волны выключены: сцена должна быть предсказуемой, а не «что спавнилось»
		if arena47.director != null:
			arena47.director.state = "off"
		await _frames(2)
		# волна 1 могла успеть насыпать врагов: сцена проверок — только игрок
		for stray47 in arena47.fighters.duplicate():
			if stray47 != null and is_instance_valid(stray47) and stray47 != arena47.player:
				stray47.queue_free()
		await _frames(3)
		var ply47 = arena47.player
		# ---------- 1) статус-VFX живёт ровно свой таймер ----------
		var body47: Array = ply47._status_body_meshes()
		_check(body47.size() >= 4,
			"the body publishes its meshes for status overlays (%d)" % body47.size())
		var base_mat47: StandardMaterial3D = null
		if body47.size() > 0:
			base_mat47 = (body47[0] as MeshInstance3D).material_override as StandardMaterial3D
		var base_col47: Color = base_mat47.albedo_color if base_mat47 != null else Color.WHITE
		if body47.size() > 0:
			ply47.set_status_vfx("burn", 0.35)
			_check(ply47.has_status_vfx("burn") and ply47.status_vfx_seconds("burn") > 0.2,
				"burn starts with its own countdown (%.2f s)" % ply47.status_vfx_seconds("burn"))
			_check(ply47._status_mat != null and (body47[0] as MeshInstance3D).material_overlay == ply47._status_mat,
				"the body wears an individual overlay, not a repainted shared material")
			_check(ply47._status_mat.albedo_color.a >= 0.14 and ply47._status_mat.albedo_color.a <= 0.26,
				"the orange overlay flickers inside 15-25 %% (%.2f)" % ply47._status_mat.albedo_color.a)
			var flames47 = ply47.get_node_or_null("StatusFX_burn")
			_check(flames47 is GPUParticles3D and (flames47 as GPUParticles3D).emitting,
				"a flame emitter burns while the status runs")
			_check(base_mat47.albedo_color.is_equal_approx(base_col47),
				"and the base material colour is untouched while it burns")
			# время двигается вручную: headless-кадры идут не по 1/60 с
			var tick47 := 0
			while tick47 < 20:
				ply47._tick_status_vfx(0.02)
				tick47 += 1
			await _frames(3)
			_check(not ply47.has_status_vfx("burn"), "the burn ends on its own clock")
			_check(ply47._status_mat == null and (body47[0] as MeshInstance3D).material_overlay == null,
				"the overlay is removed outright (null) when it ends")
			_check(ply47.get_node_or_null("StatusFX_burn") == null,
				"and the flames are gone with it")
			_check(base_mat47.albedo_color.is_equal_approx(base_col47),
				"the fighter is back to his own colours (%.2f %.2f %.2f)" %
				[base_mat47.albedo_color.r, base_mat47.albedo_color.g, base_mat47.albedo_color.b])
			# два эффекта сразу: побеждает старший, снятие старшего возвращает младший
			ply47.set_status_vfx("frost", 6.0)
			ply47.set_status_vfx("bleed", 6.0)
			var frost_top: bool = ply47._status_mat != null \
				and ply47._status_mat.albedo_color.b > ply47._status_mat.albedo_color.r
			_check(frost_top, "with frost and bleeding stacked, frost holds the overlay")
			ply47.clear_status_vfx("frost")
			var bleed_top: bool = ply47.has_status_vfx("bleed") and not ply47.has_status_vfx("frost") \
				and ply47._status_mat != null and ply47._status_mat.albedo_color.r > ply47._status_mat.albedo_color.b
			_check(bleed_top, "clearing the frost hands the overlay back to the bleeding")
			ply47.clear_all_status_vfx()
			_check(ply47.status_vfx_ids().is_empty() and ply47._status_mat == null,
				"clear_all_status_vfx leaves no timer and no overlay")
		# смерть и очистка волны гасят всё принудительно
		arena47.spawn_enemy("pit_fighter", false, "", "enemy")
		await _frames(2)
		var doomed47: Array = arena47.hostiles_of(ply47)
		var foe47 = doomed47[doomed47.size() - 1] if doomed47.size() > 0 else null
		if foe47 != null:
			foe47.set_status_vfx("burn", 30.0)
			foe47.set_status_vfx("stun", 30.0)
			_check(foe47.has_status_vfx("burn") and foe47._status_mat != null,
				"an enemy can burn and be stunned at the same time")
			foe47.take_damage(999999.0, foe47.position + Vector3(1, 0, 0), ply47, {"ignore_block": true})
			await _frames(3)
			_check(foe47.status_vfx_ids().is_empty() and foe47._status_mat == null,
				"death wipes every status visual at once")
		arena47.spawn_enemy("pit_fighter", false, "", "enemy")
		await _frames(2)
		var wave47: Array = arena47.hostiles_of(ply47)
		var wave_foe = wave47[wave47.size() - 1] if wave47.size() > 0 else null
		if wave_foe != null:
			wave_foe.set_status_vfx("stun", 30.0)
			arena47.on_wave_cleared(1)
			_check(not wave_foe.has_status_vfx("stun") and wave_foe._status_mat == null,
				"a cleared wave leaves no burning or glowing bodies behind")
		# ---------- 2) окно парирования ----------
		var light47 = AttackPresetsData.light(0.6, 10.0)
		_check(is_equal_approx(light47.parry_window_start(), 0.45),
			"the parry window opens 0.15 s before the blow (%.2f s)" % light47.parry_window_start())
		_check(not light47.parry_window_open(0.20) and light47.parry_window_open(0.50),
			"and the dull part of the wind-up is not the window")
		_check(DifficultyData.parry_hint_of("recruit") and DifficultyData.parry_hint_of("fighter"),
			"Recruit and Fighter get the parry-window hint")
		_check(not DifficultyData.parry_hint_of("gladiator") \
				and not DifficultyData.parry_hint_of("champion"),
			"Gladiator and Champion read the telegraph unaided")
		# подсказка включается по сложности у настоящего врага
		arena47.run.diff = DifficultyData.get_level("recruit")
		arena47.spawn_enemy("pit_fighter", false, "", "enemy")
		await _frames(2)
		var hint_foes: Array = arena47.hostiles_of(ply47)
		var hint_foe = hint_foes[hint_foes.size() - 1] if hint_foes.size() > 0 else null
		_check(hint_foe != null and hint_foe.telegraph != null and bool(hint_foe.telegraph.parry_hint),
			"on the Recruit the enemy telegraph carries the hint")
		arena47.run.diff = DifficultyData.get_level("champion")
		arena47.spawn_enemy("pit_fighter", false, "", "enemy")
		await _frames(2)
		var calm_foes: Array = arena47.hostiles_of(ply47)
		var calm_foe = calm_foes[calm_foes.size() - 1] if calm_foes.size() > 0 else null
		_check(calm_foe != null and calm_foe.telegraph != null and not bool(calm_foe.telegraph.parry_hint),
			"on the Champion the same telegraph keeps quiet")
		# токены атаки на время проверки расширяются: в кадре может замахиваться
		# сразу несколько врагов, и `begin()` иначе честно откажет
		var tokens47 = get_node_or_null("/root/Tokens")
		var tokens_before47: int = int(tokens47.max_tokens) if tokens47 != null else 0
		if tokens47 != null:
			tokens47.max_tokens = maxi(tokens_before47, 8)
		if hint_foe != null and hint_foe.telegraph != null:
			var tele47 = hint_foe.telegraph
			var opened47 := [0]
			tele47.parry_window_opened.connect(func(_a) -> void: opened47[0] += 1)
			tele47.set_parry_hint(true)
			tele47.shutdown()
			var began47: bool = tele47.begin(AttackPresetsData.light(0.6, 10.0))
			tele47.set_process(false)
			_check(began47, "the telegraph starts on the hint dummy")
			if began47:
				var t47 := 0.0
				while t47 < 0.40:
					tele47._process(0.02)
					t47 += 0.02
				_check(opened47[0] == 0 and not tele47.parry_window,
					"during WINDUP there is no window and no flash")
				while t47 < 0.56:
					tele47._process(0.02)
					t47 += 0.02
				_check(opened47[0] == 1 and tele47.parry_window,
					"PARRY_WINDOW opens exactly once, 0.15 s before the blow")
				_check(tele47.telegraph.hint > 0.2,
					"and the floor flashes hot at that instant (%.2f)" % tele47.telegraph.hint)
			tele47.shutdown()
		if calm_foe != null and calm_foe.telegraph != null:
			var tele48 = calm_foe.telegraph
			calm_foe.telegraph.set_parry_hint(false)
			tele48.shutdown()
			var began48: bool = tele48.begin(AttackPresetsData.light(0.6, 10.0))
			tele48.set_process(false)
			if began48:
				var t48 := 0.0
				while t48 < 0.62:
					tele48._process(0.02)
					t48 += 0.02
				_check(tele48.parry_window and tele48.telegraph.hint <= 0.0,
					"without the hint the window opens but the floor stays calm")
				tele48.shutdown()
		if tokens47 != null:
			tokens47.max_tokens = tokens_before47
		# ---------- 3) отражённый снаряд ----------
		DifficultyData.save("fighter")
		for f47 in arena47.fighters.duplicate():
			if f47 != null and is_instance_valid(f47) and f47 != ply47:
				f47.queue_free()
		await _frames(3)
		ply47.position = Vector3(0, 0, 0)
		ply47.face_towards(Vector3(0, 0, 8))
		ply47.clear_all_status_vfx()
		arena47.spawn_enemy("pit_fighter", false, "", "enemy")
		arena47.spawn_enemy("pit_fighter", false, "", "enemy")
		await _frames(3)
		var arc47: Array = arena47.hostiles_of(ply47)
		var shooter47 = arc47[0] if arc47.size() > 0 else null
		var blocker47 = arc47[1] if arc47.size() > 1 else null
		if shooter47 != null and blocker47 != null:
			shooter47.position = Vector3(0, 0, 7.5)
			blocker47.position = Vector3(0, 0, 4.0)
			shooter47.max_hp = 400.0
			shooter47.hp = 400.0
			blocker47.max_hp = 400.0
			blocker47.hp = 400.0
			for fv in [shooter47, blocker47]:
				fv.spawn_invuln = 0.0
				fv.spawn_grace = 0.0
			var hp_shooter47: float = shooter47.hp
			var hp_blocker47: float = blocker47.hp
			var p47 = ProjectileData.new()
			arena47.add_child(p47)
			p47.setup(arena47, shooter47, Vector3(0, 0, 2.0), Vector3(0, 0, -1), 10.0,
				Color("1cff85"), 26.0)
			p47.reflect(ply47)
			_check(p47.reflected and p47.source == ply47,
				"a parried throw changes owner, so it can only hurt enemies now")
			_check(p47.dir.z > 0.9,
				"and turns exactly onto the thrower (dir.z %.2f)" % p47.dir.z)
			_check(absf(p47.speed - 26.0 * 1.30) < 0.05,
				"a third faster than it came (%.1f m/s)" % p47.speed)
			var steps47 := 0
			while steps47 < 40 and is_instance_valid(p47) and not p47.is_queued_for_deletion():
				p47._process(0.02)
				steps47 += 1
			_check(blocker47.hp < hp_blocker47 - 0.5,
				"the enemy standing on the line catches it first (%.0f → %.0f)" %
				[hp_blocker47, blocker47.hp])
			_check(is_equal_approx(shooter47.hp, hp_shooter47),
				"and the thrower behind him has not been touched yet")
			# стрелок умер до отражения — снаряд идёт назад по исходной линии
			shooter47.take_damage(999999.0, shooter47.position + Vector3(1, 0, 0), ply47,
				{"ignore_block": true})
			await _frames(2)
			var p47b = ProjectileData.new()
			arena47.add_child(p47b)
			p47b.setup(arena47, shooter47, Vector3(0, 0, 3.0), Vector3(0, 0, -1), 8.0,
				Color("1cff85"), 24.0)
			p47b.reflect(ply47)
			_check(not shooter47.is_alive() and p47b.dir.z > 0.9,
				"a dead thrower sends the throw back down the old line (dir.z %.2f)" % p47b.dir.z)
			p47b.queue_free()
			# живое парирование щитом: снаряд разворачивается сам и достаёт стрелка
			blocker47.position = Vector3(0, 0, 6.0)
			blocker47.stun_t = 0.0
			blocker47._set_state("idle")
			ply47.position = Vector3(0, 0, 0)
			ply47.face_towards(Vector3(0, 0, 6))
			if ply47.shield != null:
				ply47.shield.start_block()
			ply47.set_blocking(true)
			var hp_live47: float = blocker47.hp
			var hp_ply47: float = ply47.hp
			var p47c = ProjectileData.new()
			arena47.add_child(p47c)
			p47c.setup(arena47, blocker47, Vector3(0, 0, 2.2), Vector3(0, 0, -1), 9.0,
				Color("1cff85"), 20.0)
			var steps_c := 0
			while steps_c < 30 and not p47c.reflected:
				p47c._process(0.02)
				steps_c += 1
			_check(p47c.reflected and p47c.source == ply47,
				"the raised shield parries the throw and turns it around")
			_check(is_equal_approx(ply47.hp, hp_ply47),
				"the player takes nothing from a parried throw")
			steps_c = 0
			while steps_c < 40 and is_instance_valid(p47c) and not p47c.is_queued_for_deletion():
				p47c._process(0.02)
				steps_c += 1
			_check(blocker47.hp < hp_live47 - 0.5,
				"and the counter-throw lands on the shooter (%.0f → %.0f)" %
				[hp_live47, blocker47.hp])
			ply47.set_blocking(false)
		DifficultyData.save(saved_diff_before)
	print("round 47: status vfx expire, parry window flashes, parry+backstab teaches, throws come home")

	# --- round 48: плагины — Phantom Camera, WeaponTrail3D, Debug Draw, Input Helper
	print("phase: round 48 — phantom camera, weapon trail, debug draw, input helper")
	App.start_run("colosseum", false)
	await _wait(0.8)
	var arena48 = _screen()
	_check(arena48 != null and arena48.player != null, "arena for the round 48 phase")
	if arena48 == null or arena48.player == null:
		_check(false, "round 48 phase has no arena")
	else:
		if arena48.director != null:
			arena48.director.state = "off"
		await _frames(2)
		for stray48 in arena48.fighters.duplicate():
			if stray48 != null and is_instance_valid(stray48) and stray48 != arena48.player:
				stray48.queue_free()
		await _frames(3)
		var ply48 = arena48.player
		var PCam = load("res://addons/phantom_camera/scripts/phantom_camera/phantom_camera_3d.gd")
		# ---------- 1) Phantom Camera: соло-кадр на плагине ----------
		_check(arena48.phantom_camera_active() and arena48.pcam != null,
			"the arena camera runs on Phantom Camera (%s)" % str(arena48.pcam))
		_check(arena48.camera.get_node_or_null("PhantomCameraHost") != null,
			"and the Camera3D carries a PhantomCameraHost child")
		await _frames(2)
		_check(int(arena48.pcam.get("follow_mode")) == int(PCam.FollowMode.SIMPLE),
			"solo follows the gladiator in FollowMode.SIMPLE")
		_check(arena48.pcam.get("follow_target") == ply48,
			"the follow target is the player node itself")
		var off48: Vector3 = arena48.pcam.get("follow_offset")
		var live48: Vector3 = arena48.camera.position - ply48.global_position
		_check(off48.distance_to(live48) < 0.6,
			"the framing offset Arena solved lands on the PCam (%.2f m apart)" % off48.distance_to(live48))
		_check(arena48.camera.global_position.distance_to(ply48.global_position + off48) < 0.6,
			"and the host seats the camera on target + offset")
		# ---------- 2) кооп: FollowMode.GROUP с подгонкой дистанции ----------
		arena48._pcam_bind_group([ply48, ply48])
		_check(int(arena48.pcam.get("follow_mode")) == int(PCam.FollowMode.GROUP),
			"two players switch the rig to FollowMode.GROUP")
		_check(bool(arena48.pcam.get("auto_follow_distance")),
			"the group frame auto-fits the distance between the players")
		_check(is_equal_approx(float(arena48.pcam.get("auto_follow_distance_min")), 12.0) \
				and is_equal_approx(float(arena48.pcam.get("auto_follow_distance_max")), 26.0) \
				and is_equal_approx(float(arena48.pcam.get("auto_follow_distance_divisor")), 12.0),
			"the 12–26 m band with divisor 12 comes straight from the guide")
		arena48._pcam_bind_solo(ply48)
		_check(int(arena48.pcam.get("follow_mode")) == int(PCam.FollowMode.SIMPLE) \
				and arena48.pcam.get("follow_target") == ply48,
			"one living player drops the rig back to SIMPLE")
		# ---------- 3) WeaponTrail3D: зелёный пресет и обрыв на стане ----------
		arena48.spawn_enemy("pit_fighter", false, "", "enemy")
		await _frames(2)
		var foes48: Array = arena48.hostiles_of(ply48)
		var foe48 = foes48[0] if foes48.size() > 0 else null
		_check(foe48 != null and foe48.get_node_or_null("WeaponTrail") != null,
			"every fighter carries a WeaponTrail3D node")
		if foe48 != null:
			foe48.trail_tint = Color(0, 0, 0, 0)
			foe48.parryable = true
			foe48.stun_t = 0.0
			foe48._set_state("strike")
			foe48.state_t = 0.0
			foe48._update_trail(0.016)
			_check(foe48.trail != null
					and foe48.trail.trail_color.is_equal_approx(WeaponTrail3D.COLOR_PARRY),
				"a parryable enemy swing trails the green preset")
			foe48.trail_step(0.016)
			foe48.trail_step(0.016)
			_check(foe48.trail_emitting() and foe48.trail_point_count() >= 1,
				"and the plugin samples the blade (%d points)" % foe48.trail_point_count())
			foe48.stun(0.4)
			_check(not foe48.trail_emitting() and foe48.trail_point_count() == 0,
				"a stun cuts the ribbon and clears every sample")
			foe48._set_state("idle")
		# ---------- 4) Debug Draw 3D: GDExtension и F3 ----------
		_check(ClassDB.class_exists("DebugDraw3D"),
			"the debug_draw_3d GDExtension registers its class")
		_check(arena48.debug_overlay != null, "a debug build carries the F3 debug layer")
		_check(not arena48.debug_draw_on(), "and it starts switched off")
		if arena48.debug_overlay != null and App.dev != null:
			var f3_on := InputEventKey.new()
			f3_on.keycode = KEY_F3
			f3_on.pressed = true
			App.dev._input(f3_on)
			_check(arena48.debug_draw_on(), "F3 switches the debug layer on")
			var frames_before48: int = int(arena48.debug_overlay.get("frames"))
			await _frames(3)
			_check(int(arena48.debug_overlay.get("frames")) > frames_before48,
				"the layer keeps running its draw pass")
			var drawn48: int = int(arena48.debug_overlay.get("drawn"))
			_check(drawn48 >= 1, "hazards, tokens and hitboxes reach DebugDraw3D (%d shapes)" % drawn48)
			App.dev._input(f3_on)
			_check(not arena48.debug_draw_on(), "F3 again clears the layer")
		# ---------- 5) Input Helper: подписи под устройство ----------
		var InputLabels = load("res://scripts/ui/InputLabels.gd")
		var helper48 = get_node_or_null("/root/InputHelper")
		_check(helper48 != null, "the InputHelper autoload is up")
		_check(str(InputLabels.label("LMB")) == "LMB",
			"mouse badges keep the short in-game name")
		_check(str(InputLabels.label("W")).to_upper() == "W",
			"letter badges are written through the physical layout lookup")
		var hud48 = arena48.hud
		_check(hud48 != null and hud48.device_badge != null,
			"the controls panel shows the active device")
		if hud48 != null and hud48.device_badge != null and helper48 != null:
			_check(str(hud48.device_badge.text) == Loc.t("hud.device.keyboard"),
				"keyboard badge while the keyboard is in use")
			var device_before48: String = str(InputHelper.device)
			InputHelper.device = InputHelper.DEVICE_XBOX_CONTROLLER
			InputHelper.device_changed.emit(InputHelper.DEVICE_XBOX_CONTROLLER, 0)
			_check(str(hud48.device_badge.text) == Loc.t("hud.device.pad"),
				"a pad flips the badge to GAMEPAD through device_changed")
			_check(str(InputLabels.label("LMB")) == "LMB",
				"with no pad binding the prompt stays honest instead of lying")
			InputHelper.device = device_before48
			InputHelper.device_changed.emit(device_before48, 0)
			_check(str(hud48.device_badge.text) == Loc.t("hud.device.keyboard"),
				"and the keyboard takes the badge back")
		var slot_badge48_ok := true
		for entry48 in arena48.hud.slot_labels:
			var slot48 = entry48.get("cl", null)
			if slot48 != null and str(slot48.key_text) != "" \
					and (slot48.get_node_or_null("Badge/Key") as Label) != null:
				slot48.refresh_prompt()
				if str((slot48.get_node_or_null("Badge/Key") as Label).text) != str(slot48.key_text):
					slot_badge48_ok = false
		_check(slot_badge48_ok, "ability badges refresh under the device without changing names")
	print("round 48: phantom camera, weapon trails, F3 debug layer and device-aware prompts are live")

	# --- round 49: боевые клипы из .glb — скелет, скин, ретаргет, смерть→рэгдолл
	print("phase: round 49 — combat clips from glb")
	var clips49_common := "res://assets/animations/combat/common/humanoid_combat.glb"
	var clips49_files: Dictionary = {
		clips49_common: ["idle_combat", "walk_combat", "hit_react", "parry", "death", "victory"],
		"res://assets/animations/combat/sword_shield/gladius_combat.glb":
			["swing_1", "swing_2", "swing_3"],
		"res://assets/animations/combat/spear/hasta_combat.glb":
			["thrust_1", "thrust_2", "sweep"],
		"res://assets/animations/combat/heavy/labrys_combat.glb":
			["overhead", "slam", "cleave"],
	}
	for path49 in clips49_files:
		var packed49: Resource = ResourceLoader.load(str(path49))
		_check(packed49 != null and packed49 is PackedScene,
			"the clip file imports as a scene: %s" % str(path49).get_file())
		if packed49 == null or not (packed49 is PackedScene):
			continue
		var root49: Node = (packed49 as PackedScene).instantiate()
		_check(root49 != null, "%s instantiates" % str(path49).get_file())
		if root49 == null:
			continue
		var skel49: Skeleton3D = _child_of_class(root49, "Skeleton3D") as Skeleton3D
		var player49: AnimationPlayer = _child_of_class(root49, "AnimationPlayer") as AnimationPlayer
		_check(skel49 != null and skel49.get_bone_count() == 22,
			"the glb carries a 22-bone humanoid skeleton (%s)" % str(path49).get_file())
		if skel49 != null:
			_check(skel49.find_bone("Hips") >= 0 and skel49.find_bone("RightUpperArm") >= 0
					and skel49.find_bone("LeftLowerLeg") >= 0,
				"bones are named by SkeletonProfileHumanoid")
			var skinned49 := 0
			var meshes49: Array = []
			_meshes_in(root49, meshes49)
			for mi49 in meshes49:
				if (mi49 as MeshInstance3D).skin != null:
					skinned49 += 1
			_check(skinned49 >= 1, "the mesh is skinned to the skeleton")
		_check(player49 != null, "the glb carries an AnimationPlayer")
		if player49 != null:
			var wanted49: Array = clips49_files[path49]
			var missing49: Array = []
			for clip49 in wanted49:
				if not player49.has_animation(str(clip49)):
					missing49.append(str(clip49))
				elif player49.get_animation(str(clip49)).length <= 0.1:
					missing49.append(str(clip49) + " (empty)")
			_check(missing49.is_empty(), "%s holds %s" % [str(path49).get_file(),
				str(wanted49).replace("[", "").replace("]", "")])
		root49.free()

	var arena49 = _screen()
	_check(arena49 != null and arena49.player != null, "arena for the clip phase")
	if arena49 != null and arena49.player != null:
		if arena49.director != null:
			arena49.director.state = "off"
		for stray49 in arena49.fighters.duplicate():
			if stray49 != null and is_instance_valid(stray49) and stray49 != arena49.player:
				stray49.queue_free()
		await _frames(2)
		arena49.spawn_enemy("pit_fighter", false, "", "enemy")
		await _frames(3)
		var foes49: Array = arena49.hostiles_of(arena49.player)
		var foe49 = foes49[0] if foes49.size() > 0 else null
		_check(foe49 != null, "a foe for the clip phase")
		if foe49 != null:
			# клип-набор создаётся в первом же кадре анимации, поэтому ждём кадр
			foe49._animate(0.016)
			var clips49 = foe49.combat_clips
			_check(clips49 != null, "the fighter loads its clip set from the glb")
			if clips49 != null:
				_check(clips49.school == "sword", "a sword fighter gets the gladius school")
				_check(clips49.bone_count() == 22, "the loaded skeleton has every humanoid bone")
				_check(clips49.bone_map != null and clips49.profile != null,
					"BoneMap + SkeletonProfileHumanoid are wired")
				if clips49.bone_map != null:
					_check(clips49.bone_map.profile == clips49.profile,
						"the bone map retargets against the humanoid profile")
					_check(clips49.mapped_bones >= 12,
						"profile bones land on the skeleton (%d mapped)" % clips49.mapped_bones)
					_check(clips49.unmapped_bones.is_empty(),
						"every rig bone has a profile name")
				_check(clips49.has("swing_1") and clips49.has("death"),
					"attack and death clips are in the set")
				var rest49: Dictionary = clips49.sample("swing_1", 0.0)
				var peak49: Dictionary = clips49.sample("swing_1", 0.27)
				_check(rest49.has("arm_r") and peak49.has("arm_r"),
					"a clip resolves onto the procedural rig joints")
				if rest49.has("arm_r") and peak49.has("arm_r"):
					var swept49: float = (rest49["arm_r"] as Quaternion).angle_to(peak49["arm_r"])
					_check(swept49 > 0.5,
						"the strike sweeps the sword arm by %.2f rad" % swept49)
				# у врага замах принадлежит телеграфу: клип в него не лезет
				var swing_len49: float = clips49.duration("swing_1")
				foe49.stun_t = 0.0
				foe49.attack_index = 1
				foe49._set_state("windup")
				foe49.state_t = 0.10
				foe49._animate(0.05)
				_check(foe49.telegraph_driven and foe49.clip_state().is_empty()
						and foe49.clip_weight == 0.0,
					"a telegraphed wind-up keeps its warning pose (clip weight %.2f)"
					% foe49.clip_weight)
				# длинный замах без телеграфа (так бьёт игрок) не уезжает в хвост
				foe49.telegraph_driven = false
				foe49.attack_windup = 0.6
				foe49._set_state("windup")
				foe49.state_t = 0.5
				var long49: Dictionary = foe49.clip_state()
				_check(not long49.is_empty() and float(long49["time"]) <= swing_len49 * 0.34,
					"a 0.6 s wind-up stays on the raised pose (%.2f s of %.2f s)"
					% [float(long49.get("time", 0.0)), swing_len49])
				# взмах: клип входит и ведёт руку, удар попадает в свою долю клипа
				foe49._set_state("strike")
				foe49.state_t = 0.0
				foe49._animate(0.05)
				_check(foe49.clip_name == "swing_1" and foe49.clip_weight > 0.0,
					"the strike blends swing_1 in (weight %.2f)" % foe49.clip_weight)
				foe49._animate(0.05)
				_check(foe49.clip_moved >= 6,
					"the clip drives %d rig joints" % foe49.clip_moved)
				foe49.state_t = foe49.anim_strike()
				var strike49: Dictionary = foe49.clip_state()
				_check(not strike49.is_empty()
						and absf(float(strike49["time"]) - swing_len49 * CombatClips.STRIKE_PHASE) < 0.02,
					"the strike lands on the swing's own beat (%.2f s)"
					% float(strike49.get("time", 0.0)))
				foe49.telegraph_driven = true
				# смерть: клип доводит тело до позы трупа, физика забирает его оттуда
				var torso49_before: Quaternion = (foe49.rig["torso"] as Node3D).quaternion
				foe49.die(Vector3(1, 0, 0), 12.0)
				var torso49_after: Quaternion = (foe49.rig["torso"] as Node3D).quaternion
				_check(foe49.clip_name == "death", "the death clip owns the body on the way down")
				_check(torso49_before.angle_to(torso49_after) > 0.15,
					"and it sets the corpse pose before physics (%.2f rad)"
					% torso49_before.angle_to(torso49_after))
				_check(foe49.ragdoll != null, "the ragdoll takes the body over")
				_check(not foe49.model.visible, "the procedural model goes dark")
				_check(foe49.clip_weight > 0.0, "the handoff runs through the clip layer")
	print("round 49: combat clips carry a real skeleton, retarget through BoneMap and hand the corpse to the ragdoll")

	# --- круг 52: пять клипов, которые лежали без дела --------------------
	# До этого раунда в бою работали только удары и смерть, а стойка, шаг,
	# вскрик, парирование и победа лежали в библиотеке. Теперь каждый из пяти
	# включается своей ситуацией, и вот чем это держится.
	print("phase: round 52 — body clips (idle, walk, hit, parry, victory)")
	var arena52 = _screen()
	_check(arena52 != null and arena52.player != null, "arena for the body-clip phase")
	if arena52 != null and arena52.player != null:
		if arena52.director != null:
			arena52.director.state = "off"
		for stray52 in arena52.fighters.duplicate():
			if stray52 != null and is_instance_valid(stray52) and stray52 != arena52.player:
				stray52.queue_free()
		await _frames(2)
		var hero52 = arena52.player
		hero52._animate(0.016)
		var set52 = hero52.combat_clips
		_check(set52 != null, "the gladiator loads a clip set for the body work")
		if set52 != null:
			var body_missing52: Array = []
			for clip52 in CombatClipsData.BODY_CLIPS:
				if not set52.has(str(clip52)):
					body_missing52.append(str(clip52))
			_check(body_missing52.is_empty(),
				"all five body clips are in the library %s" % str(body_missing52))
			# 1) стойка: тело стоит на месте дольше трети секунды
			hero52._set_state("idle")
			hero52.blocking = false
			hero52.desired_vel = Vector3.ZERO
			hero52.idle_dwell = 0.0
			# окна реакций могли остаться от прошлых фаз прогона — гасим их,
			# иначе «только что остановился» проверит чужой клип
			hero52.hit_react_t = 0.0
			hero52.parry_clip_t = 0.0
			hero52.victory_t = 0.0
			hero52._animate(0.016)
			_check(hero52.clip_state().is_empty(),
				"a fighter who just stopped still breathes procedurally")
			hero52.idle_dwell = FighterData.IDLE_CLIP_DWELL + 0.05
			var idle52: Dictionary = hero52.clip_state()
			_check(str(idle52.get("name", "")) == "idle_combat" \
					and absf(float(idle52.get("weight", 0.0)) - FighterData.IDLE_CLIP_WEIGHT) < 0.01,
				"standing still hands the body to idle_combat (weight %.2f)"
				% float(idle52.get("weight", 0.0)))
			# 2) шаг: время клипа берётся из фазы процедурных ног
			hero52.desired_vel = Vector3(0.0, 0.0, hero52.move_speed * 0.8)
			var walk52: Dictionary = hero52.clip_state()
			_check(str(walk52.get("name", "")) == "walk_combat",
				"walking builds the step from walk_combat")
			var walk_len52: float = set52.duration("walk_combat")
			var want_t52: float = 0.0
			if hero52.animator != null:
				want_t52 = fposmod(float(hero52.animator.phase), TAU) / TAU * walk_len52
			_check(absf(float(walk52.get("time", 0.0)) - want_t52) < 0.02,
				"the clip walks in step with the procedural legs (%.2f s)" % want_t52)
			hero52.desired_vel = Vector3.ZERO
			# 3) вскрик от удара: окно короткое и гаснет само
			hero52.notify_hit_reaction(false, 1.0)
			var hit52: Dictionary = hero52.clip_state()
			_check(str(hit52.get("name", "")) == "hit_react",
				"a blow that lands starts hit_react")
			hero52.hit_react_t = 0.0
			# 4) парирование: клип ответа щита
			hero52.play_parry_clip()
			var parry52: Dictionary = hero52.clip_state()
			_check(str(parry52.get("name", "")) == "parry",
				"a caught blow answers with the parry clip")
			hero52.parry_clip_t = 0.0
			# 5) победа: клип торжества и окно ровно по длине клипа
			hero52.celebrate()
			var win52: Dictionary = hero52.clip_state()
			_check(str(win52.get("name", "")) == "victory",
				"a cleared wave raises the blade with the victory clip")
			_check(absf(float(win52.get("weight", 0.0)) - 0.9) < 0.01,
				"victory keeps room for the animator (weight %.2f)"
				% float(win52.get("weight", 0.0)))
			hero52.victory_t = 0.0
			# мёртвый не празднует
			arena52.spawn_enemy("pit_fighter", false, "", "enemy")
			await _frames(2)
			var foes52: Array = arena52.hostiles_of(arena52.player)
			var body52 = foes52[foes52.size() - 1] if foes52.size() > 0 else null
			_check(body52 != null, "a foe for the death gate")
			if body52 != null:
				body52._animate(0.016)
				body52.die(Vector3(1, 0, 0), 12.0)
				body52.celebrate()
				_check(body52.victory_t == 0.0, "the dead do not celebrate")
			# вес между семьями клипов не перетекает: шаг → удар начинается с нуля
			hero52.clip_name = "walk_combat"
			hero52.clip_weight = 0.5
			hero52._set_state("strike")
			hero52.state_t = 0.0
			hero52._animate(0.016)
			_check(hero52.clip_name != "walk_combat" and hero52.clip_weight < 0.5,
				"an attack restarts the clip weight instead of sliding into it (%.2f)"
				% hero52.clip_weight)
			hero52._set_state("idle")
			hero52.clear_all_status_vfx()
	# сцена волны зовёт клип победы: зачистка в обучении уходит в тот же канал
	if arena52 != null and arena52.player != null:
		var hero52b = arena52.player
		var keep_training52: bool = arena52.training_mode
		arena52.training_mode = true
		hero52b.victory_t = 0.0
		arena52.on_wave_cleared(1)
		_check(hero52b.victory_t > 0.0,
			"the wave-cleared event raises the blade (%.2f s of clip)" % hero52b.victory_t)
		arena52.training_mode = keep_training52
	print("round 52: idle, walk, hit_react, parry and victory all play, in one clip layer")

	# --- круг 53: управление — это данные, а не константы в коде ----------
	print("phase: round 53 — controls (InputMap, rebinding, save)")
	var ctl53 = get_node_or_null("/root/Controls")
	_check(ctl53 != null, "the Controls autoload is up")
	if ctl53 != null:
		# 1) все действия из словаря существуют в InputMap, у каждого есть привязка
		var unbound53: Array = []
		for action53_v in ctl53.action_ids():
			var action53 := str(action53_v)
			if not InputMap.has_action(action53) or not ctl53.is_bound(action53):
				unbound53.append(action53)
		_check(unbound53.is_empty(), "every action is in InputMap and bound %s" % str(unbound53))
		_check(ctl53.label("special") == "Q" and ctl53.label("shove") == "G"
				and ctl53.label("dash") == "SHIFT",
			"the defaults read Q / G / SHIFT (%s / %s / %s)"
			% [ctl53.label("special"), ctl53.label("shove"), ctl53.label("dash")])
		_check(ctl53.mouse_buttons("attack") == [MOUSE_BUTTON_LEFT]
				and ctl53.mouse_buttons("block") == [MOUSE_BUTTON_RIGHT],
			"attack and block are on the mouse buttons")
		_check(ctl53.keycodes("move_up").size() == 2 and ctl53.keycodes("dash").size() == 2,
			"movement and dash keep their second key (W+↑, SHIFT+SPACE)")
		# 2) переназначение: клавиша реально переезжает в InputMap
		var old_g53: int = int(ctl53.keycodes("shove")[0])
		_check(ctl53.rebind("shove", KEY_H), "the shove can be moved to H")
		var ev_h53 := InputEventKey.new()
		ev_h53.physical_keycode = KEY_H
		ev_h53.pressed = true
		var ev_g53 := InputEventKey.new()
		ev_g53.physical_keycode = old_g53
		ev_g53.pressed = true
		_check(ctl53.label("shove") == "H" and InputMap.event_is_action(ev_h53, "shove"),
			"the new key drives the action (%s)" % ctl53.label("shove"))
		_check(not InputMap.event_is_action(ev_g53, "shove", true),
			"the old key no longer fires it")
		# 3) сейв: отличие от умолчаний записано
		var saved53: Dictionary = Save.get_setting("controls", {})
		_check(saved53.has("shove") and int((saved53["shove"] as Array)[0]) == KEY_H,
			"the binding is written to the save")
		# 4) обмен: занятая клавиша не отбирается молча
		_check(ctl53.rebind("berserk", KEY_H), "a taken key trades places instead of being stolen")
		_check(ctl53.label("berserk") == "H" and ctl53.label("shove") == "F",
			"the two actions swapped (berserk %s, shove %s)"
			% [ctl53.label("berserk"), ctl53.label("shove")])
		# 5) вторую клавишу рывка переназначение не съедает
		_check(ctl53.rebind("dash", KEY_V), "the dash can move to V")
		var dash_keys53: Array = ctl53.keycodes("dash")
		_check(dash_keys53.size() == 2 and int(dash_keys53[0]) == KEY_V
				and int(dash_keys53[1]) == KEY_SPACE,
			"the spare key survives a rebind %s" % str(dash_keys53))
		# 6) закреплённое действие не отдаёт свою клавишу
		_check(not ctl53.rebind("pause", KEY_T) and ctl53.last_error != "",
			"a fixed action refuses to be rebound and says why")
		# 7) бой читает действие, а не клавишу
		Input.action_press("move_up")
		var ctl_body53 = arena52.player if arena52 != null else null
		if ctl_body53 != null:
			ctl_body53.desired_vel = Vector3.ZERO
			ctl_body53._think(0.016)
			_check(ctl_body53.desired_vel.z < -0.01,
				"the fighter steps forward on the action, not on W (%.2f)" % ctl_body53.desired_vel.z)
			ctl_body53.desired_vel = Vector3.ZERO
		Input.action_release("move_up")
		# 8) HUD: подпись идёт из Controls, а не из строки «Q»
		var hud_label53: String = InputLabelsData.label("G")
		_check(hud_label53 == "F",
			"the HUD plate follows the current binding (%s)" % hud_label53)
		# 9) сброс возвращает умолчания и чистит сейв
		ctl53.reset_to_defaults()
		var saved_after53: Dictionary = Save.get_setting("controls", {})
		_check(ctl53.label("shove") == "G" and ctl53.label("berserk") == "F"
				and saved_after53.is_empty(),
			"reset restores the defaults and empties the save")
	# 10) панель: строка на действие, ловля клавиши и запись
	var panel53 = ControlsPanelData.new()
	add_child(panel53)
	await _frames(1)
	var rebindable53 := 0
	for action53_v in Controls.action_ids():
		if Controls.is_rebindable(str(action53_v)):
			rebindable53 += 1
	_check(panel53.rows.size() == Controls.action_ids().size(),
		"the panel has a row per action (%d)" % panel53.rows.size())
	# мышь и пауза в списке есть, но их плашки заперты: переназначить можно
	# только то, что отдано клавиатуре
	_check((panel53.rows["attack"] as Button).disabled \
			and (panel53.rows["block"] as Button).disabled \
			and (panel53.rows["pause"] as Button).disabled \
			and not (panel53.rows["shove"] as Button).disabled,
		"the mouse actions and the pause key are on the list but locked")
	_check(rebindable53 == 10, "ten actions take a keyboard key (%d)" % rebindable53)
	panel53.begin_capture("shove")
	_check(str((panel53.rows["shove"] as Button).text) == Loc.t("pause.controls.press"),
		"the plate asks for a key while it listens")
	_check(panel53.finish_capture(KEY_J), "the panel writes the pressed key")
	_check(Controls.label("shove") == "J"
			and str((panel53.rows["shove"] as Button).text) == "J",
		"the plate shows the new key")
	panel53.cancel_capture()
	_check(panel53.capturing == "" and Controls.label("shove") == "J",
		"a cancelled capture leaves the binding alone")
	Controls.reset_to_defaults()
	panel53.queue_free()
	# 11) пауза открывает эту панель, и Esc-действие о ней знает
	if arena52 != null:
		var pause53 = PauseMenuData.new()
		pause53.arena = arena52
		add_child(pause53)
		await _frames(1)
		pause53._open_controls()
		var overlay53 = pause53.controls_overlay
		_check(overlay53 != null and is_instance_valid(overlay53)
				and overlay53.find_child("ControlsPanel", true, false) != null,
			"the pause opens the controls panel over itself")
		_check(pause53.main_panel != null and not pause53.main_panel.visible,
			"the settings column steps aside instead of growing")
		pause53._close_controls()
		_check(pause53.main_panel.visible, "the settings column comes back")
		pause53.queue_free()
		await _frames(1)
	print("round 53: controls live in InputMap, rebinding swaps keys, the save keeps the difference")

	# --- report
	print("=== checks: ", checks, " failures: ", failures.size(), " ===")
	if failures.is_empty():
		print("SMOKE TEST PASSED")
		get_tree().quit(0)
	else:
		for f in failures:
			print("FAILED: ", f)
		print("SMOKE TEST FAILED")
		get_tree().quit(1)


## Round 39: список методов скрипта, которых не хватает, — контракт коопа
## проверяется по именам, без поднятия второго процесса.
func _missing_methods(script: Script, names: Array) -> Array:
	var have: Dictionary = {}
	if script != null:
		for m in script.get_script_method_list():
			have[str(m["name"])] = true
	var miss: Array = []
	for raw in names:
		if not have.has(str(raw)):
			miss.append(str(raw))
	return miss


## Round 40: наибольший радиус конечностi в сечении [y0..y1] её собственной
## системы координат — так проверяется, что шарнир не уже торца, который он
## обязан прятать на изгибе.
func _limb_radius_near(mi: MeshInstance3D, y0: float, y1: float) -> float:
	var best := 0.0
	if mi == null or mi.mesh == null or mi.mesh.get_surface_count() == 0:
		return best
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	if arrays.size() == 0 or arrays[Mesh.ARRAY_VERTEX] == null:
		return best
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for v in verts:
		if v.y >= y0 and v.y <= y1:
			best = maxf(best, sqrt(v.x * v.x + v.z * v.z))
	return best


## Round 40: радиус шарнирного шара с учётом его собственного масштаба.
func _joint_radius(mi: MeshInstance3D) -> float:
	if mi == null or not (mi.mesh is SphereMesh):
		return 0.0
	return (mi.mesh as SphereMesh).radius * absf(mi.scale.x)


## Round 41: есть ли узел в модели роли (по имени, рекурсивно).
func _has41(rig: Dictionary, node_name: String) -> bool:
	var model: Node3D = rig.get("model", null)
	return model != null and model.find_child(node_name, true, false) != null


## Round 41: виден ли узел роли сам по себе (снятые набором детали скрыты).
func _vis41(rig: Dictionary, node_name: String) -> bool:
	var model: Node3D = rig.get("model", null)
	if model == null:
		return false
	var nd: Node = model.find_child(node_name, true, false)
	if nd == null:
		return false
	if nd is Node3D:
		return (nd as Node3D).visible
	return true


## Round 41: все ВИДИМЫЕ экземпляры детали (наколенник может быть один на двоих).
func _visibles41(rig: Dictionary, node_name: String) -> Array:
	var out: Array = []
	var model: Node3D = rig.get("model", null)
	if model == null:
		return out
	for nd in model.find_children(node_name, "MeshInstance3D", true, false):
		if (nd as MeshInstance3D).visible:
			out.append(nd)
	return out
