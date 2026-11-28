class_name MatchController
extends Node
## Runs a GameSession on the Board: takes moves, replays each MoveResult wave by wave, runs the AI.
## The session is always up to date; `view` is what the board shows and lags behind it while a
## move is being replayed. Cancelling (new game, undo) only stops the replay, never the rules.

signal changed                  ## board, turn or phase changed: refresh the HUD
signal committed                ## the session changed (move played, undo): save it
signal capped(waves: int)       ## a chain hit GameRules.MAX_WAVE and was stopped
signal denied(cell: int)        ## a tap on an opponent cell
signal move_finished            ## a move and its animation completed (game not over)
signal game_over(winner: int)

enum Phase { IDLE, PRESENTING, THINKING }

const WAVE_S := 0.2
const AI_DELAY := 0.4
## Long chains speed up on their own: the first WAVES_AT_FULL_PACE waves take WAVE_S each,
## then every wave is SPEEDUP times shorter than the last, down to MIN_WAVE_S.
const WAVES_AT_FULL_PACE := 4
const SPEEDUP := 0.86
const MIN_WAVE_S := 0.04

@export var board: Board
@export var sfx: Sfx
@export var haptics: Haptics

var session: GameSession
var view: GameRules.State
var phase := Phase.IDLE
var mover := 0                  ## whose move is being replayed
var ai_side := -1               ## -1 = no AI
var ai_level := GameTypes.Level.MEDIUM
var autoplay := false           ## dev: the AI plays both sides

var _token := 0                 ## bumped to cancel a replay or a pending AI move
var _rng := RandomNumberGenerator.new()
## AI worker threads still running; waited for on exit so none is destroyed mid-search.
var _threads: Array[Thread] = []


func _ready() -> void:
	_rng.randomize()


## Quitting (or freeing the scene) while the AI thinks: finish the search before the thread goes away.
func _exit_tree() -> void:
	_token += 1
	for t in _threads:
		if t.is_started():
			t.wait_to_finish()
	_threads.clear()


func start(p_session: GameSession) -> void:
	_token += 1
	session = p_session
	phase = Phase.IDLE
	view = session.st.copy()
	board.setup(session.rules, view)
	changed.emit()
	_maybe_ai()


## Seconds the k-th wave (1-based) of a chain is shown for.
static func wave_interval(k: int) -> float:
	if k <= WAVES_AT_FULL_PACE:
		return WAVE_S
	return maxf(MIN_WAVE_S, WAVE_S * pow(SPEEDUP, k - WAVES_AT_FULL_PACE))


## Stops the replay and any pending AI move (leaving for the home screen). The session is
## already complete, so start() with it again later continues exactly where it was.
func halt() -> void:
	_token += 1
	phase = Phase.IDLE
	if session:
		_show(session.st)


func is_human_turn() -> bool:
	return phase == Phase.IDLE and not session.over and session.cur != ai_side and not autoplay


## Vs the AI the player must have a move of their own to take back.
func can_undo() -> bool:
	return phase != Phase.PRESENTING and session.can_undo(_human_side())


func _human_side() -> int:
	return -1 if ai_side < 0 else 1 - ai_side


## A tap from the player. Ignored when it's not their turn; an opponent cell shakes.
func try_play(i: int) -> void:
	if not is_human_turn():
		return
	if not session.is_legal(i):
		board.bump(i, Board.Anim.DENY)
		sfx.deny()
		if haptics:
			haptics.deny()
		denied.emit(i)
		return
	_play(i)


func undo() -> bool:
	if not can_undo():
		return false
	if not session.undo(_human_side()):
		return false
	committed.emit()
	_token += 1
	phase = Phase.IDLE
	view = session.st.copy()
	board.set_state(view)
	changed.emit()
	_maybe_ai()
	return true


func _play(i: int) -> void:
	var t := _token
	mover = session.cur
	var res := session.play(i)
	committed.emit()
	phase = Phase.PRESENTING
	await _present(res, t)
	if t != _token:
		return
	phase = Phase.IDLE
	changed.emit()
	if res.capped:
		capped.emit(res.waves.size())
	if session.over:
		await get_tree().create_timer(0.35).timeout
		if t == _token:
			game_over.emit(session.winner)
		return
	move_finished.emit()
	_maybe_ai()


## Replays a recorded move: the placement, then each wave (burst, WAVE_S pause, landing).
func _present(res: GameRules.MoveResult, t: int) -> void:
	var p := res.player
	_show(res.placed)
	sfx.plop()
	board.bump(res.cell, Board.Anim.POP)
	changed.emit()
	var k := 0
	for w in res.waves:
		k += 1
		var dt := wave_interval(k)
		_show(w.mid)
		for b in w.boom:
			board.splash(b, p)
			for j in session.rules.nb[b]:
				board.flyer(b, j, p, dt)
		sfx.boop(k)
		if haptics:
			haptics.burst(k)
		if k >= 2:
			board.show_combo(k)
		board.shake(k)
		changed.emit()
		await get_tree().create_timer(dt).timeout
		if t != _token:
			return
		_show(w.post)
		var seen := {}
		for j in w.hits:
			if not seen.has(j):
				seen[j] = true
				board.bump(j, Board.Anim.FLIP if w.flipped.has(j) else Board.Anim.POP)
		if not w.flipped.is_empty():
			sfx.flip()
			if haptics:
				haptics.capture()
		changed.emit()


func _show(s: GameRules.State) -> void:
	view = s
	board.show_state(s)


func _maybe_ai() -> void:
	if session.over or not (autoplay or session.cur == ai_side):
		return
	phase = Phase.THINKING
	changed.emit()
	var t := _token
	var s := session  # keep this session alive while the worker runs
	var thread := Thread.new()
	_threads.append(thread)
	thread.start(s.rules.ai_choose.bind(s.st.copy(), s.cur, s.moves, _rng, ai_level))
	await get_tree().create_timer(AI_DELAY).timeout
	while thread.is_alive():
		await get_tree().process_frame
	if not thread in _threads:
		return  # already joined by _exit_tree
	_threads.erase(thread)
	var i: int = thread.wait_to_finish()
	if t != _token or i < 0:
		return
	_play(i)
