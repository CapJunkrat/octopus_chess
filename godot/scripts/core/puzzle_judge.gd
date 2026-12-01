class_name PuzzleJudge
extends RefCounted
## Rules for the puzzles (pure, no nodes): blue's best defence, which red moves still win, and
## whether a level's goal is met. Red is side 0, blue side 1. Puzzle positions count as late game,
## so wiping out a side always wins (moves_after = LATE).

const LATE := 99

## What follows a move in a puzzle: solved, failed, blue answers, or red moves again.
enum Next { SOLVED, FAILED, BLUE, RED }


## After red's move (step = red moves already completed before it). `over` = blue was wiped
## out; blue0 = blue's octopi at the start of the level.
static func after_red(lv: Dictionary, rules: GameRules, st: GameRules.State, step: int, blue0: int, over: bool) -> Next:
	match String(lv["goal"]):
		"win":
			if over:
				return Next.SOLVED
			return Next.FAILED if step + 1 >= PuzzleData.moves(lv) else Next.BLUE
		"capture":
			return Next.SOLVED if blue0 - rules.total(st, 1) >= int(lv["need"]) else Next.FAILED
	return Next.SOLVED if over else Next.BLUE  # safe: blue tries its best attack


## After blue's reply. `over` = red was wiped out; red_before = red's octopi before the reply.
static func after_blue(lv: Dictionary, rules: GameRules, st: GameRules.State, red_before: int, over: bool) -> Next:
	if String(lv["goal"]) == "safe":
		return Next.SOLVED if not over and rules.total(st, 0) >= red_before else Next.FAILED
	return Next.FAILED if over or not rules.has_any(st, 0) else Next.RED


## Red moves blue may still answer after red's move `step` (0 for safe: blue only attacks).
static func moves_left(lv: Dictionary, step: int) -> int:
	return PuzzleData.moves(lv) - step - 1 if String(lv["goal"]) == "win" else 0


## The cell the hint hand points at on red's move `step`: the answer first, then a move that
## still wins in the moves left (-1 if none).
static func hint_cell(lv: Dictionary, rules: GameRules, st: GameRules.State, step: int) -> int:
	if step == 0:
		return int(lv["answer"])
	var k := keeps(rules, st, PuzzleData.moves(lv) - step)
	return k[0] if not k.is_empty() else -1


static func _after(rules: GameRules, st: GameRules.State, i: int, p: int) -> Array:
	var s := st.copy()
	var won: bool = rules.sim_move(s, i, p, LATE)["win"]
	return [s, won]


## Red (to move) wipes out blue within n red moves whatever blue does.
static func forced(rules: GameRules, st: GameRules.State, n: int) -> bool:
	for i in rules.n:
		if rules.is_legal(st, 0, i) and _after(rules, st, i, 0)[1]:
			return true
	if n <= 1:
		return false
	for i in rules.n:
		if rules.is_legal(st, 0, i) and every_reply_loses(rules, _after(rules, st, i, 0)[0], n - 1):
			return true
	return false


## Blue (to move) has no reply that escapes a forced red win within n red moves.
static func every_reply_loses(rules: GameRules, st: GameRules.State, n: int) -> bool:
	for j in rules.n:
		if not rules.is_legal(st, 1, j):
			continue
		var a := _after(rules, st, j, 1)
		if a[1] or not forced(rules, a[0], n):
			return false
	return true


## Red moves that keep a forced win within n red moves (the hand points at the first).
static func keeps(rules: GameRules, st: GameRules.State, n: int) -> Array[int]:
	var out: Array[int] = []
	for i in rules.n:
		if not rules.is_legal(st, 0, i):
			continue
		var a := _after(rules, st, i, 0)
		if a[1] or (n > 1 and every_reply_loses(rules, a[0], n - 1)):
			out.append(i)
	return out


## Blue's reply: a win, else (with n_left red moves still to come) one after which red cannot
## force a win, then the most red octopi captured; the first cell on ties. -1 if blue cannot move.
static func blue_reply(rules: GameRules, st: GameRules.State, n_left: int) -> int:
	var red0 := rules.total(st, 0)
	var best := -1
	var best_sc := -INF
	for j in rules.n:
		if not rules.is_legal(st, 1, j):
			continue
		var a := _after(rules, st, j, 1)
		var sc := 1e9 if a[1] else float(red0 - rules.total(a[0], 0))
		if not a[1] and n_left > 0 and not forced(rules, a[0], n_left):
			sc += 1e6
		if sc > best_sc:
			best_sc = sc
			best = j
	return best


## Whether red's first move i solves level `lv` against blue's best defence (used by the tests;
## the game plays the moves out instead).
static func first_move_solves(lv: Dictionary, i: int) -> bool:
	var rules := GameRules.new(lv["rows"], lv["cols"])
	var st := seeded(rules, lv["seed"])
	if not rules.is_legal(st, 0, i):
		return false
	match String(lv["goal"]):
		"win":
			return i in keeps(rules, st, PuzzleData.moves(lv))
		"capture":
			var b0 := rules.total(st, 1)
			var a := _after(rules, st, i, 0)
			return b0 - rules.total(a[0], 1) >= int(lv["need"])
		_:  # safe
			var s: GameRules.State = _after(rules, st, i, 0)[0]
			var red := rules.total(s, 0)
			var j := blue_reply(rules, s, 0)
			if j >= 0:
				rules.sim_move(s, j, 1, LATE)
			return rules.total(s, 0) >= red and rules.has_any(s, 0)


static func seeded(rules: GameRules, seed: Array) -> GameRules.State:
	var st := rules.new_state()
	for sd in seed:
		st.owner[sd[0]] = sd[1]
		st.count[sd[0]] = sd[2]
	return st
