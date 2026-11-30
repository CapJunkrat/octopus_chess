extends Node
## End-to-end test of the game flow on the real main scene: tutorial and practice game,
## games vs the AI and for 2 players, home screen, save / resume (including an app restart),
## first-move choice, long-chain speed-up and the 200-wave cap, settings (vibration, music,
## language, board size) and the back button. Run headless; exits 1 on failure:
##   godot --headless res://tests/test_flow.tscn
## Uses scratch settings and save files, never the player's.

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
	get_tree().create_timer(240.0, true, false, true).timeout.connect(func() -> void:
		push_error("FAIL: test_flow timed out")
		get_tree().quit(1))
	Engine.time_scale = 4.0
	Settings.path = "user://test_flow_settings.cfg"
	SaveGame.path = "user://test_flow_save.json"
	SaveGame.clear()
	Settings.reset_defaults()
	Settings.lang_pref = "zh"
	Settings.apply_locale()
	_launch()
	await _frame()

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
	print("long chains")
	await _long_chains()
	print("settings, sound, vibration, language")
	await _settings()
	print("game code")
	await _game_code()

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


# ---------------------------------------------------------------- scenarios

func _tutorial_lessons() -> void:
	var board: Board = main.board
	check(tut.active and tut.step == 0 and _in_game(), "first launch starts the tutorial (not the home screen)")
	check(tut.coach.visible and board.show_cap, "coach card and capacity numbers are shown")
	check(m.session.rules.n == 9, "tutorial uses a 3x3 board")
	check(main.hud.get_node("%RestartBtn").disabled and main.hud.get_node("%HomeBtn").disabled, "restart and home are locked during the tutorial")
	await _press(tut.coach, "%NextBtn")

	check(tut.step == 1 and board.target_cell == 0, "corner lesson targets cell 0")
	check(_sorted(board.dest_cells) == [1, 3], "corner lesson marks its 2 neighbours")
	check(not tut.coach.get_node("%NextBtn").visible, "Next is hidden until the target is tapped")
	main.board.cell_tapped.emit(4)
	await _frame()
	check(m.session.moves == 0, "tapping a cell other than the target does nothing")
	await _tap_and_settle(0, 1)
	check(_counts_are({0: 0, 1: 1, 3: 1}), "corner bursts into 2")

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
	check(m.session.max_chain == 2 and not m.session.over, "the captured corner bursts again; lessons never end the game")
	check(not SaveGame.exists(), "the tutorial is never saved")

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
		main.board.cell_tapped.emit(i if i >= 0 else _first_legal())
		await _frame()
	check(result["winner"] == 0, "following the hints wins the practice game")
	await _until(func() -> bool: return main.win_dialog.visible, "practice win dialog")
	check(main.win_dialog.get_node("%PrimaryBtn").text == tr("START_REAL"), "practice win offers a real game")
	await _press(main.win_dialog, "%PrimaryBtn")
	check(not tut.active and Settings.tut_done, "tutorial is finished and remembered")
	check(_in_game() and not tut.coach.visible and not main.board.show_cap, "straight into a real game, tutorial marks gone")
	check(m.session.rules.n == 54 and m.ai_side == 1 and m.ai_level == GameTypes.Level.MEDIUM, "a 6x9 game vs the medium AI")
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
	await _tap_and_settle(53, 2)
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


func _long_chains() -> void:
	# every cell one below critical, rows alternating colours: one tap sets off a long chain
	var big := GameSession.new(9, 6)
	for i in big.rules.n:
		big.st.owner[i] = 0 if (i / 6) % 2 == 0 else 1
		big.st.count[i] = big.rules.crit[i] - 1
	big.moves = 10
	m.ai_side = -1
	m.start(big)
	main.board.cell_tapped.emit(0)
	await _until(func() -> bool: return big.over and _idle(), "long chain", 30.0)
	check(big.max_chain > 10, "a long chain plays out and wins (%d waves)" % big.max_chain)
	await _until(func() -> bool: return main.win_dialog.visible, "win dialog after the chain")
	main.win_dialog.hide()

	# a board that can never settle stops at 200 waves with a message
	var stuck := GameSession.new(9, 6, false)
	for i in stuck.rules.n:
		stuck.st.owner[i] = 0
		stuck.st.count[i] = stuck.rules.crit[i] - 1
	m.start(stuck)
	var capped := {"waves": 0}
	m.capped.connect(func(w: int) -> void: capped["waves"] = w, CONNECT_ONE_SHOT)
	var t0 := Time.get_ticks_msec()
	main.board.cell_tapped.emit(0)
	await _until(func() -> bool: return capped["waves"] > 0, "capped chain", 30.0)
	var game_s := (Time.get_ticks_msec() - t0) / 1000.0 * Engine.time_scale
	var full_pace := 200 * MatchController.WAVE_S
	check(capped["waves"] == 200 and stuck.max_chain == 200, "the chain stops at 200 waves")
	check(game_s < full_pace * 0.4, "long chains speed up: 200 waves in %.1f s instead of %.0f s" % [game_s, full_pace])
	check(main.toast.visible and main.toast.get_node("%Text").text == tr("CHAIN_CAPPED").format([200]), "and says so")


func _settings() -> void:
	var sp: SettingsPanel = main.settings_panel
	main.flow.show_home()
	main._open_settings()
	await _frame()
	check(sp.visible, "settings open over the home screen")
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
	await _press(sp, "%LevelSeg/Hard")
	check(Settings.level == GameTypes.Level.HARD, "AI level")
	await _press(sp, "%SizeSeg/S58")
	await _press(sp, "%LangSeg/En")
	check(Settings.lang == "en" and TranslationServer.get_locale() == "en", "language switches to English")
	check(main.home.get_node("%AiSub").text.contains("Hard") and main.home.get_node("%AiSub").text.contains("5×8"),
		"home summary shows the new level and board size")
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not sp.visible, "back button closes settings")
	await _press(main.home, "%AiBtn")
	check(m.session.rules.cols == 5 and m.session.rules.rows == 8 and m.ai_level == GameTypes.Level.HARD, "next game uses 5x8 and Hard")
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
	check(Settings.lang_pref == "en" and Settings.level == GameTypes.Level.HARD and Settings.board_size == "5x8"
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
