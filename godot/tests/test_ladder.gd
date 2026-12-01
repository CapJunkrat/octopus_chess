extends "res://tests/flow_harness.gd"
## The difficulty ladder, settings that apply to the game on screen, and the tutorial's practice hints: the pure rules (Unlocks, TutorHints),
## old settings files, which wins are recorded, and when picking a board size or AI level in
## settings asks first. The prompts' first appearance (decline / go ahead) is in test_flow.gd.
## Run headless; exits 1 on failure:  godot --headless res://tests/test_ladder.tscn


func _ready() -> void:
	await _setup("test_ladder", true)
	_test_unlocks()
	_test_tutor_hints()
	print("difficulty ladder in play")
	await _ladder()
	print("settings apply to the game on screen")
	await _apply_now()
	print("settings show only the options for the screen they open on")
	await _options_per_screen()
	_finish()


func _test_unlocks() -> void:
	check(Unlocks.size_key(5, 5) == "5x5" and Unlocks.size_key(9, 6) == "6x9" and Unlocks.size_key(12, 8) == "8x12",
		"size keys are cols x rows")
	check(Unlocks.size_key(8, 5) == "", "a size off the ladder has no key")
	check(Unlocks.missing_size("5x5", "") == "", "the smallest board is always open")
	check(Unlocks.missing_size("6x9", "") == "5x5" and Unlocks.missing_size("8x12", "5x5") == "6x9",
		"a bigger board asks for a win on the size below")
	check(Unlocks.missing_size("6x9", "5x5") == "" and Unlocks.missing_size("6x9", "8x12") == "",
		"a win on that size or bigger opens it")
	check(Unlocks.bigger_size("5x5", "6x9") == "6x9" and Unlocks.bigger_size("8x12", "") == "8x12", "bigger size")
	check(Unlocks.missing_level(GameTypes.Level.EASY, -1) == -1 and Unlocks.missing_level(GameTypes.Level.MEDIUM, -1) == -1, "Easy and Medium are always open")
	check(Unlocks.missing_level(GameTypes.Level.HARD, -1) == GameTypes.Level.MEDIUM and Unlocks.missing_level(GameTypes.Level.HARD, GameTypes.Level.EASY) == GameTypes.Level.MEDIUM,
		"Hard asks for a win against Medium")
	check(Unlocks.missing_level(GameTypes.Level.HARD, GameTypes.Level.MEDIUM) == -1 and Unlocks.missing_level(GameTypes.Level.HARD, GameTypes.Level.HARD) == -1,
		"a win against Medium or Hard opens Hard")
	check(Unlocks.size_label("8x12") == "8×12", "size label")


## The practice hint always names a legal red cell, and a winning one when there is one.
func _test_tutor_hints() -> void:
	var rules := GameRules.new(3, 3)
	var st := rules.new_state()
	var i := TutorHints.best(rules, st, 0)
	check(i >= 0 and rules.crit[i] == 2, "first hint on an empty board is a corner")
	st.owner[0] = 0
	st.count[0] = 1
	st.owner[1] = 1
	st.count[1] = 1
	check(TutorHints.best(rules, st, 2) == 0, "the hint takes a winning burst")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var ok := true
	for g in 40:
		var s := rules.new_state()
		var moves := 0
		var p := 0
		for t in 40:
			var c := TutorHints.best(rules, s, moves) if p == 0 else rules.ai_choose(s, 1, moves, rng, GameTypes.Level.TUTOR)
			if p == 0:
				ok = ok and c >= 0 and rules.is_legal(s, 0, c)
			moves += 1
			if rules.sim_move(s, c, p, moves)["win"]:
				break
			p = 1 - p
	check(ok, "every practice hint is a legal move")


func _ladder() -> void:
	# a settings file from before 0.6, with the 5x8 board that no longer exists
	var cf := ConfigFile.new()
	cf.set_value("game", "size", "5x8")
	cf.set_value("game", "tut_done", true)
	cf.save(Settings.path)
	Settings.load_file()
	check(Settings.board_size == "5x5" and Settings.level == GameTypes.Level.EASY and Settings.beaten_size == ""
		and Settings.beaten_level == -1, "an old 5x8 setting becomes 5x5; no wins on record")

	await _prompts()

	# a 2-player win is not a win against the AI
	main.flow.new_game(GameTypes.Mode.TWO_PLAYER)
	var ses := GameSession.new(5, 5)
	ses.load_seed([[0, 0, 1], [1, 1, 1]])
	ses.moves = 4
	m.start(ses)
	main.board.cell_tapped.emit(0)
	await _until(func() -> bool: return main.win_dialog.visible, "2-player win")
	check(Settings.beaten_size == "", "a 2-player win is not recorded")
	main.win_dialog.hide()

	main.flow.new_game(GameTypes.Mode.VS_AI)
	ses = GameSession.new(5, 5)
	ses.load_seed([[0, 0, 1], [1, 1, 1]])
	ses.moves = 4
	m.start(ses)
	main.board.cell_tapped.emit(0)
	await _until(func() -> bool: return main.win_dialog.visible, "win vs the AI")
	check(Settings.beaten_size == "5x5" and Settings.beaten_level == GameTypes.Level.EASY, "a win vs the easy AI on 5x5 is recorded")
	main.win_dialog.hide()

	main.flow.show_home()
	main._open_settings()
	await _frame()
	var sp: SettingsPanel = main.settings_panel
	var dlg: ConfirmDialog = main.confirm_dialog
	await _press(sp, "%SizeSeg/S69")
	check(not dlg.visible and Settings.board_size == "6x9", "after a 5x5 win, 6x9 opens without asking")
	await _press(sp, "%SizeSeg/S812")
	check(dlg.visible and dlg.get_node("%CancelBtn").text.contains("6×9"), "8x12 still asks for a 6x9 win first")
	await _press(dlg, "%CancelBtn")
	await _press(sp, "%LevelSeg/Hard")
	check(dlg.visible, "Hard still asks after beating only Easy")
	await _press(dlg, "%CancelBtn")
	sp.hide()
	Settings.reset_defaults()
	Settings.load_file()
	check(Settings.beaten_size == "5x5" and Settings.beaten_level == GameTypes.Level.EASY, "the ladder records are saved")


## Picking a step too early asks first: back / the warm-up answer decline, "Pro. Got it?" goes ahead.
func _prompts() -> void:
	main._open_settings()
	await _frame()
	var sp: SettingsPanel = main.settings_panel
	var dlg: ConfirmDialog = main.confirm_dialog
	await _press(sp, "%LevelSeg/Hard")
	check(dlg.visible and Settings.level == GameTypes.Level.EASY and not sp.get_node("%LevelSeg/Hard").button_pressed,
		"Hard before beating Medium asks first and is not picked yet")
	check(dlg.get_node("%ConfirmBtn").text == "高手，懂？", "the go-ahead answer")
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frame()
	check(not dlg.visible and sp.visible and Settings.level == GameTypes.Level.EASY, "back button declines; settings stay open")
	await _press(sp, "%LevelSeg/Hard")
	await _press(dlg, "%ConfirmBtn")
	check(Settings.level == GameTypes.Level.HARD and sp.get_node("%LevelSeg/Hard").button_pressed, "going ahead picks Hard")
	await _press(sp, "%SizeSeg/S69")
	check(dlg.visible and Settings.board_size == "5x5", "6x9 before a win on 5x5 asks first")
	await _press(dlg, "%CancelBtn")
	check(Settings.board_size == "5x5" and sp.get_node("%SizeSeg/S55").button_pressed, "declining keeps 5x5")
	await _press(sp, "%SizeSeg/S69")
	await _press(dlg, "%ConfirmBtn")
	check(Settings.board_size == "6x9", "going ahead picks 6x9")
	Settings.set_value("level", GameTypes.Level.EASY)
	Settings.set_value("board_size", "5x5")
	sp.hide()


## AI level and board size changed during a game take effect in that game.
func _apply_now() -> void:
	Settings.record_win(12, 8, GameTypes.Level.HARD)  # every step open: no ladder prompts here
	Settings.set_value("board_size", "6x9")
	Settings.set_value("level", GameTypes.Level.EASY)
	main.flow.new_game(GameTypes.Mode.VS_AI)
	main.board.cell_tapped.emit(_quiet_cell())
	await _until(func() -> bool: return m.session.moves == 2 and m.is_human_turn(), "AI reply")
	main._open_settings()
	await _frame()
	var sp: SettingsPanel = main.settings_panel
	var dlg: ConfirmDialog = main.confirm_dialog
	await _press(sp, "%LevelSeg/Medium")
	check(m.ai_level == GameTypes.Level.MEDIUM and SaveGame.read()["ai_level"] == GameTypes.Level.MEDIUM
		and m.session.moves == 2, "a new AI level applies to the game on screen (and its save)")

	await _press(sp, "%SizeSeg/S55")
	check(dlg.visible and m.session.rules.n == 54 and Settings.board_size == "5x5", "a new board size mid-game asks first")
	await _press(dlg, "%CancelBtn")
	check(m.session.moves == 2 and m.session.rules.n == 54, "finish this game first: the game goes on")
	await _press(sp, "%SizeSeg/S69")
	check(not dlg.visible and m.session.moves == 2, "back to this game's size: nothing to switch")
	await _press(sp, "%SizeSeg/S55")
	await _press(dlg, "%ConfirmBtn")
	check(m.session.rules.n == 25 and m.session.moves == 0 and m.ai_level == GameTypes.Level.MEDIUM and main.toast.visible,
		"new game now: a 5x5 game with the new AI level")
	await _press(sp, "%SizeSeg/S69")
	check(not dlg.visible and m.session.rules.n == 54 and m.session.moves == 0, "with no moves yet the board switches at once")
	sp.hide()


func _options_per_screen() -> void:
	var sp: SettingsPanel = main.settings_panel
	var dlg: ConfirmDialog = main.confirm_dialog
	var shows := func(names: Array) -> Array:
		return names.map(func(n: String) -> bool: return sp.get_node("%" + n).visible)
	var game_rows := ["DifficultyField", "TurnOrderField", "BoardSizeField", "CodeButtons", "ReplayBtn", "MusicSeg", "LangSeg"]
	Settings.beaten_size = ""
	Settings.beaten_level = -1
	Settings.set_value("board_size", "5x5")

	main.flow.new_game(GameTypes.Mode.TWO_PLAYER)
	main._open_settings()
	await _frame()
	check(shows.call(game_rows) == [false, false, true, true, true, true, true], "2 players: no AI level or first move")
	await _press(sp, "%SizeSeg/S812")
	check(not dlg.visible and Settings.board_size == "8x12" and m.session.rules.n == 96,
		"2 players: any board size without the ladder warning (no moves yet: switches at once)")
	await _tap_and_settle(0, 1)
	await _press(sp, "%SizeSeg/S55")
	check(dlg.visible and dlg.get_node("%ConfirmBtn").text == tr("SIZE_RESTART_GO"), "2 players mid-game: only the new-game question")
	await _press(dlg, "%ConfirmBtn")
	check(m.session.rules.n == 25 and m.ai_side == -1, "a new 2-player game on 5x5")
	sp.hide()

	main.flow.new_game(GameTypes.Mode.VS_AI)
	main._open_settings()
	await _frame()
	check(shows.call(game_rows) == [true, true, true, true, true, true, true], "game vs AI: every option")
	sp.hide()

	main.flow.start_tutorial()
	main._open_settings()
	await _frame()
	check(shows.call(game_rows) == [false, false, false, false, false, true, true] and not sp.get_node("%GroupGame").visible,
		"tutorial: no game options, game code or replay; sound and language stay")
	sp.hide()
	main.flow.show_home()

	main.flow.start_puzzles()
	main._open_settings()
	await _frame()
	check(shows.call(game_rows) == [false, false, false, false, true, true, true], "puzzles: no game options or game code; replay tutorial")
	sp.hide()
	main.flow.show_home()

	main._open_settings()
	await _frame()
	check(shows.call(game_rows) == [true, true, true, false, false, true, true], "home: game options for the next game; no code or replay")
	sp.hide()
