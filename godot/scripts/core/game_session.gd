class_name GameSession
extends RefCounted
## One game: the board, whose turn it is, the undo history and the result.
## No nodes and no animation: play() commits the whole move at once and returns the recorded
## MoveResult, which MatchController replays on the Board.
##
## A game is fully described by its starting position plus the list of cells played
## (start_* and played). That is what saves and game codes store; loading replays the moves,
## which rebuilds the board, the undo history and the result exactly.

const SAVE_VERSION := 2

var rules: GameRules
var st: GameRules.State
var cur := 0
## Side that moved first (red is 0). Vs the AI the player is always red, so AI-first starts at 1.
var first := 0
var moves := 0
var over := false
var winner := -1
var max_chain := 0
## Lessons in the tutorial turn this off so a capture never ends the game.
var check_win := true
## In-memory undo snapshots (one per move, rebuilt by replay when a game is loaded).
var history: Array[Dictionary] = []

## Starting position, captured right before the first move (so seeded or edited boards work).
var start_st: GameRules.State
var start_cur := 0
var start_moves := 0
## Cells played since the start, in order.
var played := PackedInt32Array()


func _init(rows: int, cols: int, p_check_win := true, p_first := 0) -> void:
	rules = GameRules.new(rows, cols)
	st = rules.new_state()
	check_win = p_check_win
	first = p_first
	cur = p_first


## Places preset octopi (tutorial lessons). seed = [[cell, player, count], ...]
func load_seed(seed: Array) -> void:
	for sd in seed:
		st.owner[sd[0]] = sd[1]
		st.count[sd[0]] = sd[2]


func is_legal(i: int) -> bool:
	return not over and rules.is_legal(st, cur, i)


func total(p: int) -> int:
	return rules.total(st, p)


## Plays cell i for the side to move and commits the whole chain reaction.
func play(i: int) -> GameRules.MoveResult:
	if played.is_empty():
		_capture_start()
	history.append({"st": st.copy(), "cur": cur, "moves": moves, "max_chain": max_chain})
	played.append(i)
	moves += 1
	var res := rules.play_move(st, i, cur, moves, check_win)
	max_chain = maxi(max_chain, res.waves.size())
	if res.won:
		over = true
		winner = cur
	else:
		cur = 1 - cur
	return res


## Whether undo has anything to take back. With `side` >= 0 it needs a move made by that side
## (vs the AI: the player must have moved; an AI opening move alone is not undoable).
func can_undo(side := -1) -> bool:
	if side < 0:
		return not history.is_empty()
	for h in history:
		if int(h["cur"]) == side:
			return true
	return false


## Undoes the last move. With `side` >= 0 it keeps undoing until that side's last move is
## taken back (vs AI: the AI's reply and the player's move before it). False if nothing to undo.
func undo(side := -1) -> bool:
	if not can_undo(side):
		return false
	var s: Dictionary = history.pop_back()
	while side >= 0 and int(s["cur"]) != side:
		s = history.pop_back()
	st = s["st"]
	cur = s["cur"]
	moves = s["moves"]
	max_chain = s["max_chain"]
	played.resize(history.size())
	over = false
	winner = -1
	return true


func _capture_start() -> void:
	start_st = st.copy()
	start_cur = cur
	start_moves = moves


# ---------------------------------------------------------------- save / resume

## Starting position + moves. Small (one int per move) and replays exactly.
func to_dict() -> Dictionary:
	if played.is_empty():
		_capture_start()
	return {
		"version": SAVE_VERSION, "rows": rules.rows, "cols": rules.cols, "check_win": check_win,
		"first": first, "start_cur": start_cur, "start_moves": start_moves,
		"start_owner": Array(start_st.owner), "start_count": Array(start_st.count),
		"played": Array(played),
	}


## Rebuilds a session from to_dict() output by replaying its moves. Returns null if the data
## is missing, inconsistent or contains an illegal move. Version 1 saves (full board per
## move) load without their undo history.
static func from_dict(d: Dictionary) -> GameSession:
	var version := int(d.get("version", 0))
	if version != SAVE_VERSION and version != 1:
		return null
	var rows := int(d.get("rows", 0))
	var cols := int(d.get("cols", 0))
	if rows < 3 or cols < 3 or rows > 20 or cols > 20:
		return null
	var s := GameSession.new(rows, cols, bool(d.get("check_win", true)), int(d.get("first", 0)))
	if version == 1:
		var board := _state_from(s.rules, d.get("owner", []), d.get("count", []))
		if board == null:
			return null
		s.st = board
		s.cur = clampi(int(d.get("cur", 0)), 0, 1)
		s.moves = maxi(0, int(d.get("moves", 0)))
		s.max_chain = int(d.get("max_chain", 0))
		return s
	var start := _state_from(s.rules, d.get("start_owner", []), d.get("start_count", []))
	if start == null:
		return null
	s.st = start
	s.cur = clampi(int(d.get("start_cur", 0)), 0, 1)
	s.moves = maxi(0, int(d.get("start_moves", 0)))
	return s if s.replay(d.get("played", [])) else null


## Plays `cells` in order from the current position. False if one is illegal or the game ended early.
func replay(cells: Array) -> bool:
	for c in cells:
		var i := int(c)
		if over or i < 0 or i >= rules.n or not is_legal(i):
			return false
		play(i)
	return true


static func _state_from(rules: GameRules, owner: Array, count: Array) -> GameRules.State:
	if owner.size() != rules.n or count.size() != rules.n:
		return null
	var s := rules.new_state()
	for i in rules.n:
		s.owner[i] = clampi(int(owner[i]), -1, 1)
		s.count[i] = maxi(0, int(count[i]))
	return s
