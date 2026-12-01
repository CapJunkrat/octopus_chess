extends "res://tests/flow_harness.gd"
## Puzzles: every level has exactly one first move that works against blue's best defence
## (PuzzleJudge), and the line the game plays (answer, blue's reply, the hinted move, ...) wins.
## Then the puzzle screen in play: a wrong answer resets, the tip and hand appear, solving moves
## on, Restart on multi-move levels, Master asks first, the back button, progress is saved.
## Run headless; exits 1 on failure:  godot --headless res://tests/test_puzzles.tscn


func _ready() -> void:
	await _setup("test_puzzles", true)
	_test_levels()
	print("puzzles in play")
	await _play()
	_finish()


func _test_levels() -> void:
	var t0 := Time.get_ticks_msec()
	for c in PuzzleData.CHAPTERS.size():
		for lv: Dictionary in PuzzleData.levels(c):
			var rules := GameRules.new(lv["rows"], lv["cols"])
			var st := PuzzleJudge.seeded(rules, lv["seed"])
			var ok: Array[int] = []
			for i in rules.n:
				if PuzzleJudge.first_move_solves(lv, i):
					ok.append(i)
			check(ok == [int(lv["answer"])], "%s: the only first move that works is %d %s" % [lv["id"], lv["answer"], ok])
			check(_line_wins(lv), "%s: the answer, blue's replies and the hinted moves solve it" % lv["id"])
	print("  (judged all levels in %d ms)" % (Time.get_ticks_msec() - t0))


func _line_wins(lv: Dictionary) -> bool:
	if lv["goal"] != "win":
		return true
	var rules := GameRules.new(lv["rows"], lv["cols"])
	var st := PuzzleJudge.seeded(rules, lv["seed"])
	var n := PuzzleData.moves(lv)
	var i := int(lv["answer"])
	for step in n:
		if rules.sim_move(st, i, 0, PuzzleJudge.LATE)["win"]:
			return true
		if step + 1 >= n:
			return false
		var j := PuzzleJudge.blue_reply(rules, st, n - step - 1)
		if j >= 0 and rules.sim_move(st, j, 1, PuzzleJudge.LATE)["win"]:
			return false
		var k := PuzzleJudge.keeps(rules, st, n - step - 1)
		if k.is_empty():
			return false
		i = k[0]
	return false


func _phase(p: int) -> Callable:
	return func() -> bool: return main.puzzles.phase == p


func _play() -> void:
	var pz: PuzzleMode = main.puzzles
	var card: PuzzleCard = main.get_node("%PuzzleCard")
	var restart: Button = card.get_node("%RestartBtn")
	await _press(main.home, "%PuzzlesBtn")
	check(pz.active and pz.chapter == 0 and pz.index == 0 and _in_game() and card.visible, "home opens the puzzles at Advanced 1")
	check(m.session.rules.n == 9 and m.ai_side == -1 and main.board.show_cap, "a 3x3 board, no AI, capacity slots")
	check(not restart.visible, "no Restart on a one-move level")
	check(not main.hud.get_node("%HomeBtn").disabled and main.hud.get_node("%RestartBtn").disabled
		and main.hud.get_node("%UndoBtn").disabled, "home works; new game and undo are off")

	main.board.cell_tapped.emit(1)
	await _frame()
	check(m.session.moves == PuzzleJudge.LATE and pz.phase == PuzzleMode.Phase.WAIT, "a tap on a blue cell is refused")
	main.board.cell_tapped.emit(8)  # the other red corner: no win
	await _until(_phase(PuzzleMode.Phase.FAILED), "a wrong answer fails")
	check(card.tip_visible() and pz.misses == 1, "a tip after the first miss")
	await _until(_phase(PuzzleMode.Phase.WAIT), "the level resets by itself", 5.0)
	check(m.session.st.count[8] == 1 and m.session.st.owner[8] == 0 and card.tip_visible(), "back to the start; the tip stays")
	check(main.board.target_cell < 0, "no hand yet")
	main.board.cell_tapped.emit(8)
	await _until(_phase(PuzzleMode.Phase.FAILED), "second miss")
	main.board.cell_tapped.emit(4)
	check(pz.phase == PuzzleMode.Phase.WAIT and main.board.target_cell == 0, "a tap resets at once; after two misses the hand shows the answer")
	main.board.cell_tapped.emit(0)
	await _until(_phase(PuzzleMode.Phase.DONE), "solved")
	check("spark" in Settings.puzzles_solved, "solved levels are remembered")
	await _until(func() -> bool: return pz.index == 1, "the next level starts by itself", 4.0)
	check(not SaveGame.exists(), "puzzles are never saved as a game")

	# safe: blue attacks and gets nothing
	pz.load_level(0, 2)
	main.board.cell_tapped.emit(1)
	await _until(_phase(PuzzleMode.Phase.FAILED), "a placement blue can reach fails")
	pz.retry()
	main.board.cell_tapped.emit(5)
	await _until(_phase(PuzzleMode.Phase.DONE), "the safe placement solves it")
	# capture
	pz.load_level(0, 3)
	main.board.cell_tapped.emit(0)
	await _until(_phase(PuzzleMode.Phase.DONE), "the corner captures 6")

	# two moves: Restart
	pz.load_level(0, 6)
	check(restart.visible and restart.disabled, "Restart on a two-move level, off until the first move")
	main.board.cell_tapped.emit(5)
	await _until(func() -> bool: return pz.step == 1 and pz.phase == PuzzleMode.Phase.WAIT, "blue replies, then the second move")
	check(not restart.disabled and m.session.cur == 0, "Restart is on after the first move")
	await _press(card, "%RestartBtn")
	check(pz.step == 0 and pz.phase == PuzzleMode.Phase.WAIT and m.session.st.count[5] == 1 and m.session.st.owner[5] == 0
		and restart.disabled, "Restart puts the level back to its first move")
	main.board.cell_tapped.emit(5)
	await _until(func() -> bool: return pz.step == 1 and pz.phase == PuzzleMode.Phase.WAIT, "second move again")
	main.board.cell_tapped.emit(PuzzleJudge.keeps(m.session.rules, m.session.st, 1)[0])
	await _until(_phase(PuzzleMode.Phase.DONE), "two-move level solved")

	# Master before Advanced is done asks first
	var dlg: ConfirmDialog = main.confirm_dialog
	await _press(card, "%MasterTab")
	check(dlg.visible and pz.chapter == 0 and card.get_node("%AdvTab").button_pressed, "Master before Advanced is done asks first")
	await _press(dlg, "%CancelBtn")
	check(pz.chapter == 0 and card.get_node("%AdvTab").button_pressed, "declining stays in Advanced")
	await _press(card, "%MasterTab")
	await _press(dlg, "%ConfirmBtn")
	check(pz.chapter == 1 and pz.index == 0 and m.session.rules.n == 9 and restart.visible, "going ahead opens Master 1 (two moves)")
	main.board.cell_tapped.emit(4)
	await _until(func() -> bool: return pz.step == 1 and pz.phase == PuzzleMode.Phase.WAIT, "Master 1: blue replies")
	main.board.cell_tapped.emit(PuzzleJudge.keeps(m.session.rules, m.session.st, 1)[0])
	await _until(_phase(PuzzleMode.Phase.DONE), "Master 1 solved")

	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frame()
	check(not pz.active and main.home.visible and not card.visible and not main.board.show_cap, "back button leaves the puzzles")
	await _press(main.home, "%PuzzlesBtn")
	check(pz.active and pz.chapter == 0 and pz.index == 1, "reopening starts at the first unsolved level")
	main.flow.show_home()
	Settings.reset_defaults()
	Settings.load_file()
	check("squeeze" in Settings.puzzles_solved and "spark" in Settings.puzzles_solved, "puzzle progress is saved")
