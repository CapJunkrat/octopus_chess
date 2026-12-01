extends "res://tests/flow_harness.gd"
## Long chains on the real main scene: a long chain plays out and wins, and a board that can
## never settle stops at 200 waves, speeds up on the way and says so. Slow (replays ~200 waves),
## so it is not in the quick set. Run headless; exits 1 on failure:
##   godot --headless res://tests/test_chains.tscn


func _ready() -> void:
	await _setup("test_chains", true)
	print("long chains")
	await _long_chains()
	_finish()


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
