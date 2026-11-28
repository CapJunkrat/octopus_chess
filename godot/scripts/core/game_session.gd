class_name GameSession
extends RefCounted
## One game: the board, whose turn it is, the undo history and the result.
## No nodes and no animation: play() commits the whole move at once and returns the recorded
## MoveResult, which MatchController replays on the Board.

var rules: GameRules
var st: GameRules.State
var cur := 0
var moves := 0
var over := false
var winner := -1
var max_chain := 0
## Lessons in the tutorial turn this off so a capture never ends the game.
var check_win := true
var history: Array[Dictionary] = []


func _init(rows: int, cols: int, p_check_win := true) -> void:
	rules = GameRules.new(rows, cols)
	st = rules.new_state()
	check_win = p_check_win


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
