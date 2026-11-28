extends SceneTree
## Headless rules test. Run from the godot/ folder:
##   godot --headless --script res://tests/test_rules.gd
## Exits 1 on any failure.

var failures := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		push_error("FAIL: " + msg)


func _init() -> void:
	_test_critical_mass()
	_test_corner_explosion()
	_test_capture()
	_test_play_move_matches_sim()
	_test_session_undo()
	_test_wave_cap()
	_test_wave_speedup()
	_test_first_player()
	_test_save_roundtrip()
	_test_save_format()
	_test_game_code()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var wins := [0, 0]
	for g in 120:
		wins[_play(9, 6, [false, false], rng)] += 1
	print("random vs random 6x9: ", wins)
	wins = [0, 0]
	var t0 := Time.get_ticks_msec()
	for g in 12:
		wins[_play(9, 6, [false, true], rng)] += 1
	print("random vs AI 6x9: ", wins, "  (", Time.get_ticks_msec() - t0, " ms total)")
	check(wins[1] >= 10, "AI should beat random play almost always")
	_time_ai(12, 8, rng)
	_time_ai(9, 6, rng)
	var L := GameTypes.Level
	var ladder := [[L.EASY, -1, 30], [L.MEDIUM, L.EASY, 30], [L.HARD, L.MEDIUM, 20]]
	for m in ladder:
		var w := 0
		for g in m[2]:
			if _duel(m[0], m[1], g % 2, rng) == 0:
				w += 1
		var na: String = GameTypes.LEVEL_KEYS[m[0]]
		var nb: String = GameTypes.LEVEL_KEYS[m[1]] if m[1] >= 0 else "random"
		print("%s vs %s: %d/%d" % [na, nb, w, m[2]])
		check(w > m[2] * 0.6, "%s should beat %s" % [na, nb])
	_test_practice(rng)
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)


func _test_critical_mass() -> void:
	var g := GameRules.new(9, 6)
	check(g.crit[0] == 2 and g.crit[5] == 2 and g.crit[48] == 2 and g.crit[53] == 2, "corners = 2")
	check(g.crit[1] == 3 and g.crit[6] == 3 and g.crit[11] == 3, "edges = 3")
	check(g.crit[7] == 4, "inner = 4")


func _test_corner_explosion() -> void:
	var g := GameRules.new(9, 6)
	var st := g.new_state()
	g.sim_move(st, 0, 0, 1)
	g.sim_move(st, 0, 0, 3)
	check(st.count[0] == 0 and st.owner[0] == -1, "corner empties after exploding")
	check(st.count[1] == 1 and st.count[6] == 1 and st.owner[1] == 0, "corner splits into both neighbours")


func _test_capture() -> void:
	var g := GameRules.new(9, 6)
	var st := g.new_state()
	g.sim_move(st, 0, 0, 1)  # red corner, 1
	g.sim_move(st, 1, 1, 2)  # blue edge next to it, 1
	g.sim_move(st, 7, 1, 4)  # keep blue alive elsewhere
	var r := g.sim_move(st, 0, 0, 5)  # red corner explodes into blue cell 1
	check(st.owner[1] == 0 and st.count[1] == 2, "captured cell converts and gains one")
	check(not r["win"], "blue still has cell 7")


## play_move (recorded, used by the game) must give exactly the same result as sim_move (AI fast path).
func _test_play_move_matches_sim() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var checked := 0
	for g in 30:
		var rules := GameRules.new(9, 6)
		var a := rules.new_state()
		var p := 0
		var moves := 0
		while moves < 3000:
			var legal: Array[int] = []
			for k in rules.n:
				if rules.is_legal(a, p, k):
					legal.append(k)
			var i: int = legal[rng.randi_range(0, legal.size() - 1)]
			moves += 1
			var b := a.copy()
			var r := rules.sim_move(b, i, p, moves)
			var res := rules.play_move(a, i, p, moves, true)
			checked += 1
			check(a.owner == b.owner and a.count == b.count, "play_move and sim_move boards differ")
			check(res.won == r["win"] and res.waves.size() == r["waves"], "play_move and sim_move results differ")
			if not res.waves.is_empty():
				var last: GameRules.Wave = res.waves[-1]
				check(last.post.owner == a.owner and last.post.count == a.count, "last wave must equal the final board")
			if res.won:
				break
			p = 1 - p
	print("play_move == sim_move on %d moves" % checked)


func _test_session_undo() -> void:
	var ses := GameSession.new(9, 6)
	ses.play(0)  # red
	var after_red := ses.st.copy()
	ses.play(53)  # blue
	ses.play(0)  # red corner bursts
	check(ses.moves == 3 and ses.cur == 1, "session counts moves and turns")
	check(ses.undo(0) and ses.cur == 0 and ses.moves == 2, "undo to red's turn rolls back one red move")
	check(ses.undo(0) and ses.moves == 0 and ses.st.count[0] == 0, "undo to red's turn skips blue's move")
	check(not ses.undo(), "nothing left to undo")
	ses.play(0)
	check(ses.st.owner == after_red.owner and ses.st.count == after_red.count, "replaying after undo gives the same board")
	var lesson := GameSession.new(3, 3, false)
	lesson.load_seed([[3, 0, 2], [4, 1, 2], [0, 1, 1]])
	lesson.moves = 5
	var res := lesson.play(3)
	check(not res.won and not lesson.over, "lessons never end on a capture")


## A board holding more octopi than it can keep can never settle: the chain must stop at MAX_WAVE.
func _test_wave_cap() -> void:
	var ses := GameSession.new(9, 6, false)
	for i in ses.rules.n:
		ses.st.owner[i] = 0
		ses.st.count[i] = ses.rules.crit[i] - 1
	var res := ses.play(0)
	check(res.waves.size() == GameRules.MAX_WAVE and GameRules.MAX_WAVE == 200, "chain stops at 200 waves")
	check(res.capped and not res.won, "a stopped chain is reported as capped")
	var r2 := ses.rules.sim_move(ses.rules.new_state(), 0, 0, 1)
	check(not r2["win"], "sim_move on an empty board is a plain placement")
	var normal := GameSession.new(9, 6)
	check(not normal.play(0).capped, "an ordinary move is not capped")


func _test_wave_speedup() -> void:
	var total := 0.0
	var prev := 1.0
	var monotonic := true
	for k in range(1, 69):
		var d := MatchController.wave_interval(k)
		monotonic = monotonic and d <= prev and d >= MatchController.MIN_WAVE_S
		prev = d
		total += d
	check(MatchController.wave_interval(1) == MatchController.WAVE_S and MatchController.wave_interval(4) == MatchController.WAVE_S,
		"short chains keep the normal pace")
	check(monotonic, "waves only get faster, never below the minimum")
	check(total < 4.5, "a 68-wave chain plays in under 4.5 s (was 13.6 s): %.1f s" % total)


func _test_first_player() -> void:
	var ses := GameSession.new(9, 6, true, 1)
	check(ses.cur == 1 and ses.first == 1, "AI-first sessions start with blue")
	ses.play(0)
	check(ses.cur == 0 and ses.moves == 1, "then it is red's turn")
	check(ses.undo() and ses.cur == 1 and ses.moves == 0, "undo back to the start restores blue to move")


func _test_save_roundtrip() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var ses := GameSession.new(8, 5, true, 1)
	for k in 25:
		ses.play(ses.rules.ai_choose(ses.st, ses.cur, ses.moves, rng, GameTypes.Level.EASY))
		if ses.over:
			break
	var back := GameSession.from_dict(JSON.parse_string(JSON.stringify(ses.to_dict())))
	check(back != null, "a saved game loads")
	check(back.st.owner == ses.st.owner and back.st.count == ses.st.count, "loaded board matches")
	check(back.cur == ses.cur and back.moves == ses.moves and back.first == 1 and back.history.size() == ses.history.size(),
		"loaded turn, move count, first player and undo history match")
	if not ses.over:
		var i := -1
		for c in ses.rules.n:
			if ses.is_legal(c):
				i = c
				break
		ses.play(i)
		back.play(i)
		check(back.st.owner == ses.st.owner and back.st.count == ses.st.count, "a loaded game plays on identically")
	check(back.undo(0) and ses.undo(0) and back.st.count == ses.st.count, "undo works after loading")
	var bad := ses.to_dict()
	bad["start_owner"] = [0, 1]
	check(GameSession.from_dict(bad) == null, "a corrupt save is rejected")
	var illegal := ses.to_dict()
	illegal["played"] = [999]
	check(GameSession.from_dict(illegal) == null, "a save with an illegal move is rejected")
	check(GameSession.from_dict({"version": 99}) == null, "an unknown save version is rejected")


## Saves store start + moves: small, and old (v1) saves still load.
func _test_save_format() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var ses := GameSession.new(12, 8)
	var biggest := 0
	while not ses.over and ses.moves < 400:
		ses.play(ses.rules.ai_choose(ses.st, ses.cur, ses.moves, rng, GameTypes.Level.MEDIUM))
		if not ses.over:
			biggest = maxi(biggest, JSON.stringify(ses.to_dict()).length())
	check(biggest < 2500, "an 8x12 save stays small all game (largest %d bytes, was ~85 KB)" % biggest)
	var ai_first := GameSession.new(9, 6, true, 1)
	ai_first.play(53)
	check(not ai_first.can_undo(0), "an AI opening move alone cannot be undone by the player")
	ai_first.play(0)
	check(ai_first.can_undo(0) and ai_first.undo(0) and ai_first.moves == 1 and ai_first.cur == 0,
		"after the player moves, undo takes back only the player's move")
	var v1 := {"version": 1, "rows": 9, "cols": 6, "first": 0, "cur": 1, "moves": 3, "max_chain": 0,
		"owner": [], "count": []}
	var st := GameRules.new(9, 6).new_state()
	st.owner[0] = 0
	st.count[0] = 1
	st.owner[53] = 1
	st.count[53] = 1
	st.owner[10] = 0
	st.count[10] = 1
	v1["owner"] = Array(st.owner)
	v1["count"] = Array(st.count)
	var old := GameSession.from_dict(v1)
	check(old != null and old.moves == 3 and old.cur == 1 and old.st.count == st.count, "a version 1 save still loads")
	old.play(52)
	var again := GameSession.from_dict(JSON.parse_string(JSON.stringify(old.to_dict())))
	check(again != null and again.st.count == old.st.count and again.moves == 4, "and re-saves in the new format")


func _test_game_code() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for dims in [Vector2i(5, 8), Vector2i(8, 12)]:
		var ses := GameSession.new(dims.y, dims.x, true, 1)
		for k in 40:
			if ses.over:
				break
			ses.play(ses.rules.ai_choose(ses.st, ses.cur, ses.moves, rng, GameTypes.Level.EASY))
		var code := GameCode.encode(ses, GameTypes.Mode.VS_AI, 1, GameTypes.Level.HARD, "9.9.9")
		var d := GameCode.decode(code)
		check(not d.has("error"), "game code decodes (%s)" % d.get("error", "ok"))
		if d.has("error"):
			continue
		var back: GameSession = d["session"]
		check(back.st.owner == ses.st.owner and back.st.count == ses.st.count and back.moves == ses.moves
			and back.cur == ses.cur and back.first == 1, "%dx%d game code replays the exact position" % [dims.x, dims.y])
		check(d["mode"] == GameTypes.Mode.VS_AI and d["ai_side"] == 1 and d["ai_level"] == GameTypes.Level.HARD
			and d["version"] == "9.9.9", "game code keeps mode, AI side, level and app version")
		check(code.length() < 200, "game code is short (%d chars for %d moves)" % [code.length(), ses.moves])
		var broken := code.substr(0, code.length() - 3) + ("A" if code[-3] != "A" else "B") + code.substr(code.length() - 2)
		check(GameCode.decode(broken).has("error"), "a damaged game code is rejected")
	# a seeded position (tutorial-style) survives too
	var lesson := GameSession.new(3, 3, false)
	lesson.load_seed([[3, 0, 2], [4, 1, 2], [0, 1, 1]])
	lesson.play(3)
	var d2 := GameCode.decode(GameCode.encode(lesson, GameTypes.Mode.TWO_PLAYER, -1, GameTypes.Level.MEDIUM, "x"))
	check(not d2.has("error") and d2["session"].st.count == lesson.st.count and d2["ai_side"] == -1,
		"a game code keeps a custom starting position")
	check(GameCode.decode("hello").has("error") and GameCode.decode("OCTO1:x:!!!").has("error"), "garbage is rejected")


func _play(rows: int, cols: int, ai: Array, rng: RandomNumberGenerator) -> int:
	var g := GameRules.new(rows, cols)
	var st := g.new_state()
	var p := 0
	var moves := 0
	while moves < 3000:
		var i: int
		if ai[p]:
			i = g.ai_choose(st, p, moves, rng, GameTypes.Level.HARD)
		else:
			var legal: Array[int] = []
			for k in g.n:
				if g.is_legal(st, p, k):
					legal.append(k)
			i = legal[rng.randi_range(0, legal.size() - 1)]
		check(g.is_legal(st, p, i), "move must be legal")
		moves += 1
		var r := g.sim_move(st, i, p, moves)
		if r["win"]:
			check(not g.has_any(st, 1 - p), "winner check")
			return p
		check(g.total(st, 0) + g.total(st, 1) == moves, "octopi conserved")
		for k in g.n:
			if st.count[k] >= g.crit[k] or (st.count[k] == 0) != (st.owner[k] == -1):
				check(false, "unstable or inconsistent cell %d" % k)
				return p
		p = 1 - p
	check(false, "game did not finish")
	return 0


## Returns the winning side; side 0 plays level a, side 1 plays level b (-1 = random), `first` moves first.
func _duel(a: int, b: int, first: int, rng: RandomNumberGenerator) -> int:
	var g := GameRules.new(9, 6)
	var st := g.new_state()
	var lv := [a, b]
	var p := first
	var moves := 0
	while moves < 3000:
		var i: int
		if lv[p] < 0:
			var legal: Array[int] = []
			for k in g.n:
				if g.is_legal(st, p, k):
					legal.append(k)
			i = legal[rng.randi_range(0, legal.size() - 1)]
		else:
			i = g.ai_choose(st, p, moves, rng, lv[p])
		moves += 1
		if g.sim_move(st, i, p, moves)["win"]:
			return p
		p = 1 - p
	return -1


## Practice game on 3x3: a random-tapping player should still usually beat the tutor.
func _test_practice(rng: RandomNumberGenerator) -> void:
	var wins := 0
	var games := 200
	for gi in games:
		var g := GameRules.new(3, 3)
		var st := g.new_state()
		var p := 0
		var moves := 0
		while moves < 400:
			var i: int
			if p == 0:
				var legal: Array[int] = []
				for k in g.n:
					if g.is_legal(st, 0, k):
						legal.append(k)
				i = legal[rng.randi_range(0, legal.size() - 1)]
			else:
				i = g.ai_choose(st, 1, moves, rng, GameTypes.Level.TUTOR)
			moves += 1
			if g.sim_move(st, i, p, moves)["win"]:
				if p == 0:
					wins += 1
				break
			p = 1 - p
	print("random player vs tutor 3x3: %d/%d" % [wins, games])
	check(wins > games * 0.8, "tutor should usually lose")


func _time_ai(rows: int, cols: int, rng: RandomNumberGenerator) -> void:
	# Fill a board halfway with random play, then time AI moves.
	var g := GameRules.new(rows, cols)
	var st := g.new_state()
	var p := 0
	var moves := 0
	var worst := 0
	for step in g.n * 2:
		var t := Time.get_ticks_usec()
		var i := g.ai_choose(st, p, moves, rng, GameTypes.Level.HARD)
		worst = maxi(worst, Time.get_ticks_usec() - t)
		moves += 1
		if g.sim_move(st, i, p, moves)["win"]:
			break
		p = 1 - p
	print("AI worst move time %dx%d: %.1f ms" % [cols, rows, worst / 1000.0])
