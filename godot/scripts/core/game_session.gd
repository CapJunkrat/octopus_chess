class_name GameSession
extends RefCounted
## One game: the board, whose turn it is, the undo history and the result.
## No nodes and no animation: play() commits the whole move at once and returns the recorded
## MoveResult, which MatchController replays on the Board. to_dict()/from_dict() save and resume it.

const SAVE_VERSION := 1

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
var history: Array[Dictionary] = []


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
	history.append({"st": st.copy(), "cur": cur, "moves": moves, "max_chain": max_chain})
	moves += 1
	var res := rules.play_move(st, i, cur, moves, check_win)
	max_chain = maxi(max_chain, res.waves.size())
	if res.won:
		over = true
		winner = cur
	else:
		cur = 1 - cur
	return res


## Undoes the last move. With `side` >= 0 it keeps undoing until it is that side's turn
## (vs AI: rolls back the AI's reply and the player's move before it). Returns false if nothing to undo.
func undo(side := -1) -> bool:
	if history.is_empty():
		return false
	var s: Dictionary = history.pop_back()
	while side >= 0 and int(s["cur"]) != side and not history.is_empty():
		s = history.pop_back()
	st = s["st"]
	cur = s["cur"]
	moves = s["moves"]
	max_chain = s["max_chain"]
	over = false
	winner = -1
	return true


# ---------------------------------------------------------------- save / resume

func to_dict() -> Dictionary:
	var hist := []
	for h in history:
		var hs: GameRules.State = h["st"]
		hist.append({"owner": Array(hs.owner), "count": Array(hs.count), "cur": h["cur"], "moves": h["moves"], "max_chain": h["max_chain"]})
	return {
		"version": SAVE_VERSION, "rows": rules.rows, "cols": rules.cols, "check_win": check_win,
		"first": first, "cur": cur, "moves": moves, "over": over, "winner": winner, "max_chain": max_chain,
		"owner": Array(st.owner), "count": Array(st.count), "history": hist,
	}


## Rebuilds a session from to_dict() output; returns null if the data is missing or inconsistent.
static func from_dict(d: Dictionary) -> GameSession:
	if int(d.get("version", 0)) != SAVE_VERSION:
		return null
	var rows := int(d.get("rows", 0))
	var cols := int(d.get("cols", 0))
	if rows < 3 or cols < 3 or rows > 20 or cols > 20:
		return null
	var s := GameSession.new(rows, cols, bool(d.get("check_win", true)), int(d.get("first", 0)))
	var board := _state_from(s.rules, d)
	if board == null:
		return null
	s.st = board
	s.cur = int(d.get("cur", 0))
	s.moves = int(d.get("moves", 0))
	s.over = bool(d.get("over", false))
	s.winner = int(d.get("winner", -1))
	s.max_chain = int(d.get("max_chain", 0))
	for h in d.get("history", []):
		var hs := _state_from(s.rules, h)
		if hs == null:
			return null
		s.history.append({"st": hs, "cur": int(h.get("cur", 0)), "moves": int(h.get("moves", 0)), "max_chain": int(h.get("max_chain", 0))})
	return s


static func _state_from(rules: GameRules, d: Dictionary) -> GameRules.State:
	var owner: Array = d.get("owner", [])
	var count: Array = d.get("count", [])
	if owner.size() != rules.n or count.size() != rules.n:
		return null
	var s := rules.new_state()
	for i in rules.n:
		s.owner[i] = clampi(int(owner[i]), -1, 1)
		s.count[i] = maxi(0, int(count[i]))
	return s
