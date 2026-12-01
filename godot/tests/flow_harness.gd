extends Node
## Shared setup and helpers for the end-to-end tests that drive the real main scene
## (test_flow.gd, test_chains.gd). A test extends this file, calls _setup() first and
## _finish() last.

var failures := 0
var main: Control
var m: MatchController
var tut: Tutorial


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		push_error("FAIL: " + msg)


## Scratch settings / save files named after the test, 4x game speed, a hang guard, zh UI,
## then the main scene. skip_tutorial launches as a returning player (home screen, no lessons).
func _setup(test_name: String, skip_tutorial := false, guard_s := 240.0) -> void:
	# safety net: never hang CI (real seconds, ignores time_scale)
	get_tree().create_timer(guard_s, true, false, true).timeout.connect(func() -> void:
		push_error("FAIL: %s timed out" % test_name)
		get_tree().quit(1))
	Engine.time_scale = 4.0
	Settings.path = "user://%s_settings.cfg" % test_name
	SaveGame.path = "user://%s_save.json" % test_name
	SaveGame.clear()
	Settings.reset_defaults()
	Settings.lang_pref = "zh"
	Settings.apply_locale()
	Settings.tut_done = skip_tutorial
	_launch()
	await _frame()


func _finish() -> void:
	SaveGame.clear()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	print("FAILURES: ", failures)
	get_tree().quit(1 if failures > 0 else 0)


# ---------------------------------------------------------------- helpers

## (Re)creates the main scene, like starting the app.
func _launch() -> void:
	if main:
		main.queue_free()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	m = main.match_ctl
	tut = main.tutorial


func _frame() -> void:
	await get_tree().process_frame


func _idle() -> bool:
	return m.phase == MatchController.Phase.IDLE


## Waits (in frames) until cond is true; fails after `timeout` real seconds.
func _until(cond: Callable, what: String, timeout := 20.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t0 > timeout * 1000.0:
			check(false, "timed out waiting for: " + what)
			return false
		await get_tree().process_frame
	return true


## Presses a button the way a player would: it must be visible and enabled.
func _press(root: Node, path: String) -> void:
	var b: Button = root.get_node(path)
	check(b.is_visible_in_tree() and not b.disabled, "%s is pressable" % path)
	b.pressed.emit()
	await _frame()


func _tap_and_settle(i: int, moves_after: int) -> void:
	main.board.cell_tapped.emit(i)
	await _until(func() -> bool: return m.session.moves >= moves_after and _idle(), "move %d to finish" % moves_after)


func _counts_are(expect: Dictionary) -> bool:
	for k in expect:
		if m.view.count[k] != expect[k]:
			return false
	return true


func _sorted(a: Array) -> Array:
	var b := a.duplicate()
	b.sort()
	return b


func _first_legal() -> int:
	for k in m.session.rules.n:
		if m.session.is_legal(k):
			return k
	return -1


## An empty cell with no occupied neighbours, as far as possible from every octopus: a move
## there can't burst and the reply can't capture it, so a vs-AI test never ends early by chance.
func _quiet_cell() -> int:
	var ses := m.session
	var best := -1
	var best_d := -1
	for i in ses.rules.n:
		if not ses.is_legal(i) or ses.st.owner[i] != -1:
			continue
		var calm := true
		for j in ses.rules.nb[i]:
			calm = calm and ses.st.owner[j] == -1
		if not calm:
			continue
		var d := 1000
		for k in ses.rules.n:
			if ses.st.owner[k] != -1:
				d = mini(d, absi(k / ses.rules.cols - i / ses.rules.cols) + absi(k % ses.rules.cols - i % ses.rules.cols))
		if d > best_d:
			best_d = d
			best = i
	return best if best >= 0 else _first_legal()


func _in_game() -> bool:
	return not main.home.visible and main.margin.visible
