extends SceneTree
## AI strength and speed (slow: plays a few hundred games). Run from the godot/ folder:
##   godot --headless --script res://tests/test_ai.gd
## Exits 1 on any failure. Run it when scripts/core/game_rules.gd (the AI) changes.

var failures := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		push_error("FAIL: " + msg)


func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var L := GameTypes.Level
	var t0 := Time.get_ticks_msec()
	var w := 0
	for g in 12:
		if _duel(L.HARD, -1, 1, rng) == 0:  # random moves first, as a player would
			w += 1
	print("AI (hard) vs random 6x9: %d/12  (%d ms total)" % [w, Time.get_ticks_msec() - t0])
	check(w >= 10, "AI should beat random play almost always")
	_time_ai(12, 8, rng)
	_time_ai(9, 6, rng)
	var ladder := [[L.EASY, -1, 30], [L.MEDIUM, L.EASY, 30], [L.HARD, L.MEDIUM, 20]]
	for m in ladder:
		w = 0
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
			check(g.is_legal(st, p, i), "AI move must be legal")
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
