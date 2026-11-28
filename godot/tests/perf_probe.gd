extends Node
## Rendering cost probe (needs a window, not --headless):
##   godot res://tests/perf_probe.tscn
## Prints frames per second and draw calls per frame while idle, with settings open,
## during a long chain reaction, plus how long an idle tap takes to start animating.

var main: Control


func _ready() -> void:
	Settings.path = "user://perf_settings.cfg"
	Settings.reset_defaults()
	Settings.tut_done = true
	Settings.mode = GameTypes.Mode.TWO_PLAYER
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _wait(1.5)  # textures baked, layout settled
	var m: MatchController = main.match_ctl
	# a mid-game position so the board has octopi on it
	var ses := GameSession.new(9, 6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 30:
		var i := ses.rules.ai_choose(ses.st, ses.cur, ses.moves, rng, GameTypes.Level.EASY)
		ses.play(i)
	m.start(ses)
	await _wait(1.0)
	await _measure("idle game", 3.0)
	main._open_settings()
	await _wait(0.5)
	await _measure("settings open", 2.0)
	main.settings_panel.hide()
	await _wait(1.0)
	# tap latency while idle: frames until the first redraw after the tap
	var f0 := Engine.get_frames_drawn()
	var t0 := Time.get_ticks_usec()
	var cell := -1
	for k in ses.rules.n:
		if ses.is_legal(k):
			cell = k
			break
	main._on_cell_tapped(cell)
	while Engine.get_frames_drawn() == f0:
		await get_tree().process_frame
	print("idle tap -> next frame: %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	# long chain: fill a 6x9 board one below critical everywhere, alternating colours, then trigger
	var big := GameSession.new(9, 6)
	for i in big.rules.n:
		big.st.owner[i] = 0 if (i / 6) % 2 == 0 else 1
		big.st.count[i] = big.rules.crit[i] - 1
	big.moves = 10
	m.start(big)
	await _wait(0.3)
	main._on_cell_tapped(0)
	await _measure("chain reaction", 2.0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	get_tree().quit()


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _measure(label: String, seconds: float) -> void:
	var f0 := Engine.get_frames_drawn()
	var t0 := Time.get_ticks_msec()
	var calls := 0.0
	var samples := 0
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		await get_tree().process_frame
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		samples += 1
	var fps := (Engine.get_frames_drawn() - f0) / ((Time.get_ticks_msec() - t0) / 1000.0)
	print("%-16s %5.1f frames/s   %5.0f draw calls/frame" % [label, fps, calls / maxi(samples, 1)])
