extends SceneTree
## Translation table checks. Run: godot --headless --script res://tests/test_i18n.gd
## - every key in i18n/strings.csv has English and Chinese text with the same {n} placeholders
## - every key the game uses exists: tr("KEY") in scripts, translation keys used as text in
##   scenes, level keys passed around as strings, and keys built at runtime (TUT_<step>, NAME_<p>, PZ_T_/PZ_TIP_<level>, PZ_GOAL_WIN<n>).
## Exits 1 on failure; unused keys are only listed.

const KEY := "[A-Z][A-Z0-9_]*"

var failures := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		push_error("FAIL: " + msg)


func _init() -> void:
	var table := _load_csv("res://i18n/strings.csv")
	print("%d keys in strings.csv" % table.size())
	var ph := RegEx.create_from_string("\\{\\d\\}")
	for k in table:
		var en: String = table[k][0]
		var zh: String = table[k][1]
		check(en.strip_edges() != "" and zh.strip_edges() != "", "%s needs English and Chinese text" % k)
		var a := ph.search_all(en).map(func(r: RegExMatch) -> String: return r.get_string())
		var b := ph.search_all(zh).map(func(r: RegExMatch) -> String: return r.get_string())
		a.sort()
		b.sort()
		check(a == b, "%s placeholders differ: en %s / zh %s" % [k, a, b])

	var used := {}  # key -> where it is used
	var tr_call := RegEx.create_from_string("tr\\(\"(%s)\"\\)" % KEY)
	for f in _files("res://scripts", ".gd"):
		var text := FileAccess.get_file_as_string(f)
		for r in tr_call.search_all(text):
			used[r.get_string(1)] = f
	var level_names := RegEx.create_from_string("Level\\.[A-Z]+: \"([A-Z]+)\"")
	for r in level_names.search_all(FileAccess.get_file_as_string("res://scripts/core/game_types.gd")):
		used[r.get_string(1)] = "GameTypes.LEVEL_NAMES"
	var scene_text := RegEx.create_from_string("(?m)^text = \"(%s)\"$" % KEY)
	for f in _files("res://scenes", ".tscn"):
		for r in scene_text.search_all(FileAccess.get_file_as_string(f)):
			used[r.get_string(1)] = f

	# keys built at runtime
	var step := RegEx.create_from_string("\\{\"id\": \"([A-Z]+)\"")
	for r in step.search_all(FileAccess.get_file_as_string("res://scripts/game/tutorial.gd")):
		used["TUT_%s" % r.get_string(1)] = "tutorial step " + r.get_string(1)
	for p in 2:
		used["NAME_%d" % p] = "pname()"
	var level_id := RegEx.create_from_string("\\{\"id\": \"([a-z]+)\", \"rows\"")
	for r in level_id.search_all(FileAccess.get_file_as_string("res://scripts/core/puzzle_data.gd")):
		var id := r.get_string(1).to_upper()
		used["PZ_T_" + id] = "puzzle " + id
		used["PZ_TIP_" + id] = "puzzle " + id
	for n in [1, 2, 3]:
		used["PZ_GOAL_WIN%d" % n] = "puzzle goal"
	# keys kept as plain strings and translated by the node that shows them
	var plain_key := RegEx.create_from_string("\"((?:PZ_GOAL|NOTE)_[A-Z0-9_]+)\"")
	for f in _files("res://scripts", ".gd"):
		for r in plain_key.search_all(FileAccess.get_file_as_string(f)):
			used[r.get_string(1)] = f

	for k in used:
		check(table.has(k), "%s is used in %s but missing from strings.csv" % [k, used[k]])
	var unused: Array = table.keys().filter(func(k: String) -> bool: return not used.has(k))
	print("%d keys used; unused: %s" % [used.size(), unused])
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)


func _load_csv(path: String) -> Dictionary:
	var out := {}
	var f := FileAccess.open(path, FileAccess.READ)
	var header := f.get_csv_line()
	var en := header.find("en")
	var zh := header.find("zh")
	check(en > 0 and zh > 0, "strings.csv needs en and zh columns")
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() <= maxi(en, zh) or row[0] == "":
			continue
		check(not out.has(row[0]), "duplicate key " + row[0])
		out[row[0]] = [row[en], row[zh]]
	return out


func _files(dir: String, ext: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(ext):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_files(dir.path_join(d), ext))
	return out
