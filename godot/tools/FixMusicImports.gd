extends SceneTree
## Rewrites the import settings of every track in res://assets/audio/music so
## the loops are seamless: background beds get `loop=true`, the victory/defeat
## jingles keep `loop=false`.
##
## Run it after dropping new .ogg files in and importing them once:
##
##   godot --headless --path godot --script tools/FixMusicImports.gd
##
## (MusicManager also forces the flag at runtime, so this is only needed if you
## want the .import files themselves to be correct for the editor and for the
## export pipeline.)

const Music = preload("res://scripts/core/MusicManager.gd")
const MUSIC_DIR := "res://assets/audio/music"


func _initialize() -> void:
	var fixed := 0
	var kept := 0
	var missing := 0
	if not DirAccess.dir_exists_absolute(MUSIC_DIR):
		print("MUSIC DIR MISSING: ", MUSIC_DIR)
		quit(0)
		return
	for raw in DirAccess.get_files_at(MUSIC_DIR):
		var f := str(raw)
		if not f.to_lower().ends_with(".ogg"):
			continue
		var state: String = Music.classify(f)
		var want_loop: bool = not Music.JINGLES.has(state)
		var import_path := MUSIC_DIR + "/" + f + ".import"
		if not FileAccess.file_exists(import_path):
			print("  no .import yet (open the project once): ", f)
			missing += 1
			continue
		var text := FileAccess.get_file_as_string(import_path)
		var out := ""
		var changed := false
		for line in text.split("\n"):
			if line.begins_with("loop="):
				var current := line.ends_with("true")
				if current != want_loop:
					out += "loop=" + ("true" if want_loop else "false") + "\n"
					changed = true
					continue
			out += line + "\n"
		if changed:
			out = out.replace("valid=true", "valid=false")
			var fh := FileAccess.open(import_path, FileAccess.WRITE)
			if fh != null:
				fh.store_string(out)
			fixed += 1
			print("  ", f, " -> loop=", want_loop, " (", state, ")")
		else:
			kept += 1
	print("music imports: fixed=", fixed, " already_ok=", kept, " missing=", missing)
	quit(0)
