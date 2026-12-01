extends "res://tests/flow_harness.gd"
## End-to-end test of the game flow on the real main scene: tutorial and practice game,
## games vs the AI and for 2 players, home screen, save / resume (including an app restart),
## first-move choice, settings (vibration, music, language, board size), game codes and the
## back button. Long chains are in test_chains.gd. Run headless; exits 1 on failure:
##   godot --headless res://tests/test_flow.tscn
## Uses scratch settings and save files, never the player's.

func _ready() -> void:
	await _setup("test_flow")

	print("tutorial lessons")
	await _tutorial_lessons()
	print("practice game")
	await _practice_game()
	print("game vs AI, home screen, save and resume")
	await _game_vs_ai()
	print("app restart resumes the saved game")
	await _restart_app_and_resume()
	print("two players")
	await _two_players()
	print("first move")
	await _first_move()
	print("settings, sound, vibration, language")
	await _settings()
	print("game code")
	await _game_code()
	_finish()


# ---------------------------------------------------------------- scenarios

func _tutorial_lessons() -> void:
	var board: Board = main.board
	check(tut.active and tut.step == 0 and _in_game(), "first launch starts the tutorial (not the home screen)")
	check(tut.coach.visible and board.show_cap, "caption and capacity slots are shown")
	check(tut.coach.get_node_or_null("%NextBtn") == null, "no Next button: the board is the only input")
	check(m.session.rules.n == 9, "tutorial uses a 3x3 board")
	check(main.hud.get_node("%RestartBtn").disabled and main.hud.get_node("%HomeBtn").disabled, "restart and home are locked during the tutorial")

	check(board.target_cell == 0 and board.target_arrows, "corner lesson points at cell 0, with arrows to its neighbours")
	main.board.cell_tapped.emit(4)
	await _frame()
	check(m.session.moves == 0, "tapping a cell other than the target does nothing")
	await _tap_and_settle(0, 1)
	check(_counts_are({0: 0, 1: 1, 3: 1}), "corner bursts into 2")
	await _until(func() -> bool: return tut.step == 1, "the edge lesson starts by itself", 3.0)

	check(board.target_cell == 1, "edge lesson points at cell 1")
	await _tap_and_settle(1, 1)
	check(_counts_are({1: 0, 0: 1, 2: 1, 4: 1}), "edge bursts into 3")
	await _until(func() -> bool: return tut.done, "edge lesson done")
	check(tut.step == 1, "a short pause after the chain")
	main.board.cell_tapped.emit(8)
	check(tut.step == 2, "a tap on the board during the pause moves on at once")

	await _tap_and_settle(4, 1)
	check(_counts_are({4: 0, 1: 1, 3: 1, 5: 1, 7: 1}), "middle bursts into 4")
	await _until(func() -> bool: return tut.step == 3, "capture lesson", 3.0)

	await _tap_and_settle(3, 1)
	var v := m.view
	check(v.owner[4] == 0 and v.count[4] == 3, "capture turns the blue middle cell red")
	check(m.session.max_chain == 2 and not m.session.over, "the captured corner bursts again; lessons never end the game")
	check(not SaveGame.exists(), "the tutorial is never saved")
	await _until(func() -> bool: return tut.step == 4, "win lesson", 3.0)

	main.board.cell_tapped.emit(0)
	await _until(func() -> bool: return tut.done, "win lesson done")
	check(m.session.over and m.session.winner == 0 and not main.win_dialog.visible,
		"wiping out blue wins the lesson, with the trophy and no game-over dialog")
	await _until(func() -> bool: return tut.step == 5, "practice game", 3.0)


func _practice_game() -> void:
	check(tut.practice and m.ai_side == 1 and m.ai_level == GameTypes.Level.TUTOR, "practice game is vs the tutor AI")
	var result := {"winner": -1}
	m.game_over.connect(func(w: int) -> void: result["winner"] = w, CONNECT_ONE_SHOT)
	for turn in 30:
		await _until(func() -> bool: return result["winner"] >= 0 or m.is_human_turn(), "player's turn in practice")
		if result["winner"] >= 0:
			break
		var i: int = main.board.target_cell  # follow the hand
		check(i >= 0, "the hand points at a move on every turn of the practice game")
		main.board.cell_tapped.emit(i if i >= 0 else _first_legal())
		await _frame()
	check(result["winner"] == 0, "following the hints wins the practice game")
	await _until(func() -> bool: return main.win_dialog.visible, "practice win dialog")
	check(main.win_dialog.get_node("%PrimaryBtn").text == tr("START_REAL"), "practice win offers a real game")
	await _press(main.win_dialog, "%PrimaryBtn")
	check(not tut.active and Settings.tut_done, "tutorial is finished and remembered")
	check(_in_game() and not tut.coach.visible and not main.board.show_cap, "straight into a real game, tutorial marks gone")
	check(m.session.rules.n == 25 and m.ai_side == 1 and m.ai_level == GameTypes.Level.EASY, "new players get a 5x5 game vs the easy AI")
	check(SaveGame.exists(), "the new game is saved right away")


func _game_vs_ai() -> void:
	var hud: Hud = main.hud
	check(hud.get_node("%UndoBtn").disabled, "undo is disabled before any move")
	main.board.cell_tapped.emit(0)
	await _until(func() -> bool: return m.session.moves == 2 and m.is_human_turn(), "AI reply")
	var ai_cell := -1
	for k in m.session.rules.n:
		if m.session.st.owner[k] == 1:
			ai_cell = k
	main.board.cell_tapped.emit(ai_cell)
	await _frame()
	check(m.session.moves == 2 and main.toast.visible, "tapping the AI's cell is rejected with a message")
	await _press(hud, "%UndoBtn")
	check(m.session.moves == 0 and m.session.cur == 0, "undo rolls back the AI reply and the player's move")
	main.board.cell_tapped.emit(10)
	await _until(func() -> bool: return m.session.moves == 2 and m.is_human_turn(), "AI reply after undo")
	main.board.cell_tapped.emit(_quiet_cell())
	await _until(func() -> bool: return m.session.moves == 4 and m.is_human_turn(), "second AI reply")
	var board_then := m.session.st.copy()

	await _press(hud, "%HomeBtn")
	check(main.home.visible and not main.margin.visible, "home button shows the home screen")
	check(main.home.get_node("%ContinueEntry").visible, "home offers Continue")
	check(main.home.get_node("%ContinueSub").text.contains("4"), "Continue shows the move number")
	await _press(main.home, "%ContinueBtn")
	check(_in_game() and m.session.moves == 4 and m.session.st.count == board_then.count, "Continue restores the game")
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frame()
	check(main.home.visible, "back button in a game goes to the home screen")


func _restart_app_and_resume() -> void:
	var saved := SaveGame.read()
	check(not saved.is_empty() and saved["session"].moves == 4, "the save holds the 4-move game")
	_launch()
	await _frame()
	check(main.home.visible and main.home.get_node("%ContinueEntry").visible, "after a restart the home screen offers Continue")
	await _press(main.home, "%ContinueBtn")
	check(_in_game() and m.session.moves == 4 and m.ai_side == 1, "the game continues after an app restart")
	check(m.session.st.count == saved["session"].st.count, "with the same board")


func _two_players() -> void:
	main.flow.show_home()
	await _press(main.home, "%PvpBtn")
	check(Settings.mode == GameTypes.Mode.TWO_PLAYER and m.ai_side == -1 and m.session.moves == 0, "2 players from the home screen")
	await _tap_and_settle(0, 1)
	await _tap_and_settle(24, 2)
	check(m.session.cur == 0 and m.session.moves == 2, "no AI moves in 2-player mode")
	await _press(main.hud, "%UndoBtn")
	check(m.session.moves == 1 and m.session.cur == 1, "2-player undo rolls back one move")

	# a position one burst from winning
	var ses := GameSession.new(9, 6)
	ses.load_seed([[0, 0, 1], [1, 1, 1]])
	ses.moves = 4
	m.start(ses)
	main.board.cell_tapped.emit(0)
	await _until(func() -> bool: return main.win_dialog.visible, "win dialog")
	check(ses.over and ses.winner == 0, "wiping out blue wins")
	check(main.win_dialog.get_node("%Icon").size.x >= 220, "the win screen octopus keeps its scene size")
	check(main.win_dialog.get_node("%Icon").pose == "win" and main.win_dialog.get_node("%Icon").player == 0, "the winner is shown celebrating")
	check(main.home.get_node("%Banner").texture != null, "the home screen shows the painted title banner")
	check(not SaveGame.exists(), "a finished game leaves no save")
	await _press(main.win_dialog, "%SecondaryBtn")
	main.board.cell_tapped.emit(20)
	await _frame()
	check(ses.moves == 5, "a finished game ignores taps")
	main.flow.show_home()
	await _frame()
	check(not main.home.get_node("%ContinueEntry").visible, "no Continue after a finished game")


func _first_move() -> void:
	main._open_settings()
	await _frame()
	var sp: SettingsPanel = main.settings_panel
	await _press(sp, "%OrderSeg/Ai")
	check(Settings.turn_order == GameTypes.TurnOrder.AI_FIRST, "first move: AI")
	sp.hide()
	await _press(main.home, "%AiBtn")
	check(m.session.first == 1, "the AI starts")
	await _until(func() -> bool: return m.session.moves == 1 and m.is_human_turn(), "AI's opening move")
	check(m.session.total(1) == 1 and m.session.total(0) == 0, "the AI placed the first octopus")
	check(main.hud.get_node("%UndoBtn").disabled, "undo stays off until the player has moved")
	main.board.cell_tapped.emit(_quiet_cell())
	await _until(func() -> bool: return m.session.moves == 3 and m.is_human_turn(), "AI reply")
	await _press(main.hud, "%UndoBtn")
	check(m.session.moves == 1 and m.session.cur == 0, "undo takes back the player's move and the AI reply, not the opening")

	Settings.set_value("turn_order", GameTypes.TurnOrder.ALTERNATE)
	var firsts := []
	for g in 3:
		main.flow.show_home()
		await _press(main.home, "%AiBtn")
		firsts.append(m.session.first)
	check(firsts == [0, 1, 0], "alternate switches every game: %s" % [firsts])
	Settings.set_value("turn_order", GameTypes.TurnOrder.PLAYER_FIRST)


func _settings() -> void:
	var sp: SettingsPanel = main.settings_panel
	main.flow.show_home()
	main._open_settings()
	await _frame()
	check(sp.visible, "settings open over the home screen")
	check(not sp.get_node("%CodeButtons").visible and not sp.get_node("%CodePreview").visible
		and not sp.get_node("%ReplayBtn").visible, "from home: no game code, no replay tutorial")
	# a drag that starts anywhere on the sheet must reach the scroll container: only buttons and
	# sliders may capture touches inside it (a text block used to swallow them)
	var blockers := []
	var stack: Array[Node] = [sp.get_node("%Content")]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is Control and n.mouse_filter == Control.MOUSE_FILTER_STOP and not (n is BaseButton or n is Slider):
			blockers.append(n.name)
	check(blockers.is_empty(), "nothing but buttons and sliders blocks scrolling in settings %s" % [blockers])
	await _press(sp, "%VibrationSeg/Off")
	check(not Settings.vibration and not main.haptics.enabled, "vibration off")
	await _press(sp, "%VibrationSeg/On")
	check(main.haptics.enabled, "vibration on")
	var music_bus := AudioServer.get_bus_index(&"Music")
	await _press(sp, "%MusicSeg/Off")
	check(not Settings.music_on and AudioServer.is_bus_mute(music_bus) and not main.music.playing, "music off stops the music")
	check(not sp.get_node("%VolumeSlider").editable, "volume is greyed out while music is off")
	await _press(sp, "%MusicSeg/On")
	check(Settings.music_on and not AudioServer.is_bus_mute(music_bus), "music on")
	sp.get_node("%VolumeSlider").value = 0.3
	await _frame()
	check(is_equal_approx(Settings.music_volume, 0.3)
		and absf(AudioServer.get_bus_volume_db(music_bus) - linear_to_db(0.3)) < 0.01, "volume slider sets the music bus")
	sp.get_node("%SfxSlider").value = 0.5
	await _frame()
	var sfx_bus := AudioServer.get_bus_index(&"SFX")
	check(is_equal_approx(Settings.sfx_volume, 0.5)
		and absf(AudioServer.get_bus_volume_db(sfx_bus) - linear_to_db(0.5)) < 0.01, "sound-effects slider sets the SFX bus")
	main.hud.mute_pressed.emit()
	await _frame()
	check(Settings.muted and AudioServer.is_bus_mute(0), "the speaker button mutes everything")
	main.hud.mute_pressed.emit()
	await _frame()
	Settings.record_win(5, 5, GameTypes.Level.MEDIUM)  # the ladder prompts are in test_ladder.gd
	await _press(sp, "%LevelSeg/Hard")
	await _press(sp, "%SizeSeg/S69")
	check(Settings.level == GameTypes.Level.HARD and Settings.board_size == "6x9" and not main.confirm_dialog.visible,
		"AI level and board size")
	await _press(sp, "%LangSeg/En")
	check(Settings.lang == "en" and TranslationServer.get_locale() == "en", "language switches to English")
	check(main.home.get_node("%AiSub").text.contains("Hard") and main.home.get_node("%AiSub").text.contains("6×9"),
		"home summary shows the new level and board size")
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not sp.visible, "back button closes settings")
	await _press(main.home, "%AiBtn")
	check(m.session.rules.cols == 6 and m.session.rules.rows == 9 and m.ai_level == GameTypes.Level.HARD, "next game uses 6x9 and Hard")
	check(main.hud.get_node("%TurnLbl").text == "Your move", "HUD text is English")

	main._open_settings()
	await _frame()
	await _press(sp, "%ReplayBtn")
	check(tut.active and tut.step == 0 and m.session.rules.n == 9, "settings can replay the tutorial")
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frame()
	check(not tut.active and main.home.visible, "back button leaves the tutorial for the home screen")

	Settings.reset_defaults()
	Settings.load_file()
	check(Settings.lang_pref == "en" and Settings.level == GameTypes.Level.HARD and Settings.board_size == "6x9"
		and Settings.vibration and Settings.music_on and is_equal_approx(Settings.music_volume, 0.3)
		and is_equal_approx(Settings.sfx_volume, 0.5) and Settings.tut_done, "settings were saved")


func _game_code() -> void:
	main.flow.new_game(GameTypes.Mode.VS_AI)
	main.board.cell_tapped.emit(0)
	await _until(func() -> bool: return m.session.moves == 2 and m.is_human_turn(), "AI reply")
	main.board.cell_tapped.emit(_quiet_cell())
	await _until(func() -> bool: return m.session.moves == 4 and m.is_human_turn(), "AI reply")
	var board_then := m.session.st.copy()
	main._open_settings()
	await _frame()
	var sp: SettingsPanel = main.settings_panel
	var code: String = main.flow.current_game_code()
	check(code.begins_with("OCTO1:%s:" % AppFlow.app_version()), "settings show a game code with the app version")
	check(sp.get_node("%CodePreview").text == code and not sp.get_node("%CopyCodeBtn").disabled, "code preview and Copy button")
	check(sp.get_node("%CodeButtons").visible and sp.get_node("%ReplayBtn").visible, "in a game: game code and replay tutorial")
	check(sp.get_node("%VersionLabel").text.contains(AppFlow.app_version()), "settings show the version")
	await _press(sp, "%CopyCodeBtn")
	check(main.toast.visible, "copying confirms with a message")
	sp.hide()
	main.flow.new_game(GameTypes.Mode.TWO_PLAYER)
	check(m.session.moves == 0, "a different game is on screen")
	check(main.flow.load_game_code(code), "the copied code loads")
	check(m.session.moves == 4 and m.session.st.count == board_then.count and m.ai_side == 1, "and reproduces the exact game")
	check(not main.flow.load_game_code("OCTO1:0:broken"), "a bad code is refused")
	if DisplayServer.get_name() != "headless":
		check(DisplayServer.clipboard_get() == code, "Copy put the code on the clipboard")

