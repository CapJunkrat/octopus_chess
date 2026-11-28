extends Node
## End-to-end test of the game flow on the real main scene: tutorial lessons, practice game,
## a game vs the AI (undo, rejected taps, restart), 2-player game with a win, settings,
## language and the back button. Run headless; exits 1 on failure:
##   godot --headless res://tests/test_flow.tscn
## Uses a scratch settings file, never the player's.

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


func _ready() -> void:
	# safety net: never hang CI (real seconds, ignores time_scale)
	get_tree().create_timer(180.0, true, false, true).timeout.connect(func() -> void:
		push_error("FAIL: test_flow timed out")
		get_tree().quit(1))
	Engine.time_scale = 4.0
	Settings.path = "user://test_flow_settings.cfg"
	Settings.reset_defaults()
	Settings.lang_pref = "zh"
	Settings.apply_locale()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	m = main.match_ctl
	tut = main.tutorial
	await get_tree().process_frame

	print("tutorial lessons")
	await _tutorial_lessons()
	print("practice game")
	await _practice_game()
	print("game vs AI")
	await _game_vs_ai()
	print("two players")
	await _two_players()
	print("settings and language")
	await _settings_and_language()

	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	print("FAILURES: ", failures)
	get_tree().quit(1 if failures > 0 else 0)


# ---------------------------------------------------------------- helpers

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
	main._on_cell_tapped(i)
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


# ---------------------------------------------------------------- scenarios

func _tutorial_lessons() -> void:
	var board: Board = main.board
	check(tut.active and tut.step == 0, "first launch starts the tutorial")
	check(tut.coach.visible and board.show_cap, "coach card and capacity numbers are shown")
	check(m.session.rules.n == 9, "tutorial uses a 3x3 board")
	check(main.hud.get_node("%RestartBtn").disabled, "restart is locked during the tutorial")
	await _press(tut.coach, "%NextBtn")

	# corner: 2 neighbours
	check(tut.step == 1 and board.target_cell == 0, "corner lesson targets cell 0")
	check(_sorted(board.dest_cells) == [1, 3], "corner lesson marks its 2 neighbours")
	check(not tut.coach.get_node("%NextBtn").visible, "Next is hidden until the target is tapped")
	main._on_cell_tapped(4)
	await _frame()
	check(m.session.moves == 0, "tapping a cell other than the target does nothing")
	await _tap_and_settle(0, 1)
	check(_counts_are({0: 0, 1: 1, 3: 1}), "corner bursts into 2")
	check(tut.coach.get_node("%NextBtn").visible, "Next appears after the burst")

	await _press(tut.coach, "%NextBtn")
	await _tap_and_settle(1, 1)
	check(_counts_are({1: 0, 0: 1, 2: 1, 4: 1}), "edge bursts into 3")

	await _press(tut.coach, "%NextBtn")
	await _tap_and_settle(4, 1)
	check(_counts_are({4: 0, 1: 1, 3: 1, 5: 1, 7: 1}), "middle bursts into 4")

	await _press(tut.coach, "%NextBtn")
	await _tap_and_settle(3, 1)
	var v := m.view
	check(v.owner[4] == 0 and v.count[4] == 3, "capture turns the blue middle cell red")
	check(m.session.max_chain == 2 and v.owner[0] == -1, "the captured corner bursts again (2-wave chain)")
	check(not m.session.over and v.owner[8] == 1, "lessons never end the game")

	await _press(tut.coach, "%NextBtn")
	check(tut.step == 5 and tut.coach.get_node("%Chips").visible, "summary step shows the 2/3/4 chips")
	await _press(tut.coach, "%NextBtn")


func _practice_game() -> void:
	check(tut.practice and m.ai_side == 1 and m.ai_level == GameTypes.Level.TUTOR, "practice game is vs the tutor AI")
	var result := {"winner": -1}
	m.game_over.connect(func(w: int) -> void: result["winner"] = w, CONNECT_ONE_SHOT)
	for turn in 30:
		await _until(func() -> bool: return result["winner"] >= 0 or m.is_human_turn(), "player's turn in practice")
		if result["winner"] >= 0:
			break
		var i: int = main.board.target_cell  # follow the hint when there is one
		if i < 0:
			for k in m.session.rules.n:
				if m.session.is_legal(k):
					i = k
					break
		main._on_cell_tapped(i)
		await _frame()
	check(result["winner"] == 0, "following the hints wins the practice game")
	await _until(func() -> bool: return main.win_dialog.visible, "practice win dialog")
	check(main.win_dialog.get_node("%PrimaryBtn").text == tr("START_REAL"), "practice win offers a real game")
	await _press(main.win_dialog, "%PrimaryBtn")
	check(not tut.active and Settings.tut_done, "tutorial is finished and remembered")
	check(not tut.coach.visible and not main.board.show_cap, "tutorial marks are gone")
	check(m.session.rules.n == 54 and m.ai_side == 1 and m.ai_level == GameTypes.Level.MEDIUM, "a 6x9 game vs the medium AI starts")


func _game_vs_ai() -> void:
	var hud: Hud = main.hud
	check(hud.get_node("%UndoBtn").disabled, "undo is disabled before any move")
	main._on_cell_tapped(0)
	await _until(func() -> bool: return m.session.moves == 2 and m.is_human_turn(), "AI reply")
	check(m.session.total(0) + m.session.total(1) == 2, "one octopus each")
	var ai_cell := -1
	for k in m.session.rules.n:
		if m.session.st.owner[k] == 1:
			ai_cell = k
	main._on_cell_tapped(ai_cell)
	await _frame()
	check(m.session.moves == 2 and main.toast.visible, "tapping the AI's cell is rejected with a message")
	await _press(hud, "%UndoBtn")
	check(m.session.moves == 0 and m.session.cur == 0, "undo rolls back the AI reply and the player's move")
	check(hud.get_node("%UndoBtn").disabled, "nothing left to undo")
	main._on_cell_tapped(10)
	await _until(func() -> bool: return m.session.moves == 2 and m.is_human_turn(), "AI reply after undo")
	await _press(hud, "%RestartBtn")
	check(m.session.moves == 0 and m.view.owner.count(-1) == 54, "restart clears the board")


func _two_players() -> void:
	var hud: Hud = main.hud
	await _press(hud, "%PvpBtn")
	check(Settings.mode == GameTypes.Mode.TWO_PLAYER and m.ai_side == -1 and m.session.moves == 0, "switching to 2 players starts a new game")
	await _tap_and_settle(0, 1)
	check(m.session.cur == 1, "blue's turn")
	await _tap_and_settle(53, 2)
	check(m.session.cur == 0 and m.session.moves == 2, "no AI moves in 2-player mode")
	await _press(hud, "%UndoBtn")
	check(m.session.moves == 1 and m.session.cur == 1, "2-player undo rolls back one move")

	# a position one burst from winning
	var ses := GameSession.new(9, 6)
	ses.load_seed([[0, 0, 1], [1, 1, 1]])
	ses.moves = 4
	m.start(ses)
	main._on_cell_tapped(0)
	await _until(func() -> bool: return main.win_dialog.visible, "win dialog")
	check(ses.over and ses.winner == 0, "wiping out blue wins")
	check(main.win_dialog.get_node("%Title").text == tr("WIN_P").format([tr("NAME_0")]), "win title names the winner")
	await _press(main.win_dialog, "%SecondaryBtn")
	check(not main.win_dialog.visible, "See board closes the dialog")
	main._on_cell_tapped(20)
	await _frame()
	check(ses.moves == 5, "a finished game ignores taps")
	await _press(hud, "%RestartBtn")
	check(m.session.moves == 0 and not m.session.over, "restart after a win")


func _settings_and_language() -> void:
	var sp: SettingsPanel = main.settings_panel
	main._open_settings()
	await _frame()
	check(sp.visible, "settings open")
	await _press(sp, "%LevelSeg/Hard")
	check(Settings.level == GameTypes.Level.HARD and m.ai_level == GameTypes.Level.HARD, "AI level applies at once")
	await _press(sp, "%LangSeg/En")
	check(Settings.lang == "en" and TranslationServer.get_locale() == "en", "language switches to English")
	check(main.theme.default_font == main.FONT_EN and not main.hud.get_node("%Tag").visible, "English font, tag hidden")
	check(main.hud.get_node("%TurnLbl").text == "Coral to move", "HUD text is English")
	await _press(sp, "%SizeSeg/S58")
	await _press(sp, "%ModeSeg/Ai")
	check(m.session.rules.n == 54, "size and mode wait for New game")
	await _press(sp, "%ApplyBtn")
	check(not sp.visible and m.session.rules.cols == 5 and m.session.rules.rows == 8 and m.ai_side == 1, "New game applies 5x8 vs AI")

	main._open_settings()
	await _frame()
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not sp.visible, "back button closes settings")

	main._open_settings()
	await _frame()
	await _press(sp, "%ReplayBtn")
	check(tut.active and tut.step == 0 and m.session.rules.n == 9, "settings can replay the tutorial")
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not tut.active and m.session.rules.n == 40, "back button leaves the tutorial and restores 5x8")

	Settings.reset_defaults()
	Settings.load_file()
	check(Settings.lang_pref == "en" and Settings.level == GameTypes.Level.HARD and Settings.board_size == "5x8"
		and Settings.mode == GameTypes.Mode.VS_AI and Settings.tut_done, "settings were saved")
