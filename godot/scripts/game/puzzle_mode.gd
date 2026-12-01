class_name PuzzleMode
extends Node
## Puzzles (home screen "解谜挑战"; prototype: web_demo/puzzles.html). Two chapters of levels
## (PuzzleData): Advanced, then Master. Only the board is tapped: a wrong answer plays out, shows
## ✕ and resets by itself (or on a tap); after a few misses a tip and then the hand on the answer
## appear. Levels with more than one move have a Restart button. Blue answers with
## PuzzleJudge.blue_reply. Opening Master before Advanced is done asks first (UnlockGate).
## Drives MatchController with its own GameSessions (no AI: this node plays blue's replies),
## the Board marks and the PuzzleCard.

signal message(text: String)  ## a short notice for the toast
signal finished               ## the last level of the last chapter is solved: back to the home screen

enum Phase { WAIT, BUSY, DONE, FAILED }

const NEXT_S := 0.8   ## pause after a solved level
const RESET_S := 1.2  ## pause after a wrong answer before the level resets
const BLUE_S := 0.45  ## blue "thinks" this long before replying

@export var match_ctl: MatchController
@export var board: Board
@export var card: PuzzleCard
@export var unlocks: UnlockGate

var active := false
var chapter := 0
var index := 0
var step := 0  ## red moves completed in this attempt (multi-move levels)
var misses := 0
var phase := Phase.WAIT
var _token := 0  ## bumped on every (re)load: timers of an old attempt do nothing
var _blue0 := 0
var _red_before := 0
var _wait := 0.0


func _ready() -> void:
	set_process(false)
	card.chapter_pressed.connect(_on_chapter_pressed)
	card.level_pressed.connect(func(k: int) -> void: load_level(chapter, k))
	card.restart_pressed.connect(retry)


func start() -> void:
	if not active:
		active = true
		board.show_cap = true
		card.show()
		match_ctl.changed.connect(_on_changed)
		match_ctl.move_finished.connect(_on_move_finished)
		match_ctl.game_over.connect(_on_game_over)
	open_chapter(1 if _all_solved(0) and not _all_solved(1) else 0)


func stop() -> void:
	if not active:
		return
	active = false
	_token += 1
	set_process(false)
	match_ctl.changed.disconnect(_on_changed)
	match_ctl.move_finished.disconnect(_on_move_finished)
	match_ctl.game_over.disconnect(_on_game_over)
	board.clear_marks()
	board.show_cap = false
	card.hide()


func open_chapter(c: int) -> void:
	load_level(c, _first_unsolved(c))


func load_level(c: int, k: int) -> void:
	chapter = c
	index = k
	step = 0
	misses = 0
	phase = Phase.WAIT
	_token += 1
	set_process(false)
	var lv := _lv()
	var ses := GameSession.new(lv["rows"], lv["cols"])
	ses.load_seed(lv["seed"])
	ses.moves = PuzzleJudge.LATE  # late game: wiping out a side wins at once
	match_ctl.ai_side = -1
	board.clear_marks()
	match_ctl.start(ses)
	_blue0 = ses.total(1)
	card.show_level(c, k, PuzzleData.levels(c).size(), _solved_indices(c), _first_unsolved(c),
		PuzzleData.pic_kind(lv), _pic_data(), tr("PZ_T_" + String(lv["id"]).to_upper()), _goal_text(lv), PuzzleData.moves(lv) > 1)


## The same level from its first move; the miss count, tip and hand carry over.
func retry() -> void:
	var m := misses
	load_level(chapter, index)
	misses = m
	_show_help()


## Board taps while the puzzles run.
func on_tap(i: int) -> void:
	match phase:
		Phase.DONE:
			_next()
			return
		Phase.FAILED:
			retry()
			return
		Phase.BUSY:
			return
	var ses := match_ctl.session
	if match_ctl.phase != MatchController.Phase.IDLE or ses.cur != 0:
		return
	if not ses.is_legal(i):
		board.bump(i, Board.Anim.DENY)
		board.nudge_hand()
		match_ctl.sfx.deny()
		return
	phase = Phase.BUSY
	board.clear_marks()
	card.set_restart_enabled(true)
	match_ctl.try_play(i)


## Re-applies text after a language change.
func refresh_language() -> void:
	if not active:
		return
	var lv := _lv()
	card.set_texts(tr("PZ_T_" + String(lv["id"]).to_upper()), _goal_text(lv))
	if card.tip_visible():
		card.show_tip(_tip_text())


func _process(delta: float) -> void:
	_wait -= delta
	card.set_fill(clampf(1.0 - _wait / NEXT_S, 0.0, 1.0))
	if _wait <= 0.0:
		_next()


# ---------------------------------------------------------------- moves

func _on_move_finished() -> void:
	_on_move_done(false)


func _on_game_over(_winner: int) -> void:
	_on_move_done(true)


## A move and its chain have played. `over` = a side was wiped out.
func _on_move_done(over: bool) -> void:
	if not active or phase != Phase.BUSY:
		return
	card.set_data(_pic_data())
	if match_ctl.mover == 0:
		_after_red(over)
	else:
		_after_blue(over)


func _after_red(over: bool) -> void:
	var lv := _lv()
	var ses := match_ctl.session
	match PuzzleJudge.after_red(lv, ses.rules, ses.st, step, _blue0, over):
		PuzzleJudge.Next.SOLVED:
			_solved(String(lv["goal"]) == "win")
		PuzzleJudge.Next.FAILED:
			_failed()
		_:
			_red_before = ses.total(0)
			_blue_turn(PuzzleJudge.moves_left(lv, step))


## Blue replies after a short pause, with the move PuzzleJudge picks.
func _blue_turn(n_left: int) -> void:
	var t := _token
	await get_tree().create_timer(BLUE_S).timeout
	if t != _token or not active:
		return
	var ses := match_ctl.session
	var j := PuzzleJudge.blue_reply(ses.rules, ses.st, n_left)
	if j < 0:  # blue has no move: red goes on
		ses.cur = 0
		_after_blue(false)
		return
	match_ctl.try_play(j)


func _after_blue(over: bool) -> void:
	var ses := match_ctl.session
	match PuzzleJudge.after_blue(_lv(), ses.rules, ses.st, _red_before, over):
		PuzzleJudge.Next.SOLVED:
			_solved(false)
		PuzzleJudge.Next.FAILED:
			_failed()
		_:
			step += 1
			phase = Phase.WAIT
			card.set_data(_pic_data())
			_show_help()


func _solved(trophy: bool) -> void:
	phase = Phase.DONE
	card.check()
	if trophy:
		board.trophy()
	match_ctl.sfx.win()
	Settings.mark_puzzle_solved(String(_lv()["id"]))
	card.set_solved(_solved_indices(chapter), _first_unsolved(chapter))
	_wait = NEXT_S
	set_process(true)


func _failed() -> void:
	phase = Phase.FAILED
	misses += 1
	board.cross()
	match_ctl.sfx.deny()
	card.shake()
	if misses >= int(PuzzleData.CHAPTERS[chapter]["tip_after"]):
		card.show_tip(_tip_text())
	var t := _token
	await get_tree().create_timer(RESET_S).timeout
	if t == _token and active and phase == Phase.FAILED:
		retry()


func _next() -> void:
	set_process(false)
	if index + 1 < PuzzleData.levels(chapter).size():
		load_level(chapter, index + 1)
	elif chapter == 0:
		message.emit(tr("PZ_ADV_DONE"))
		open_chapter(1)
	else:
		message.emit(tr("PZ_MASTER_DONE"))
		finished.emit()


# ---------------------------------------------------------------- help

func _show_help() -> void:
	var ch: Dictionary = PuzzleData.CHAPTERS[chapter]
	if misses >= int(ch["tip_after"]):
		card.show_tip(_tip_text())
	if misses >= int(ch["hand_after"]):
		_hint()


## The hand on the answer (or, on a later move, on a move that still wins).
func _hint() -> void:
	var ses := match_ctl.session
	var cell := PuzzleJudge.hint_cell(_lv(), ses.rules, ses.st, step)
	if cell >= 0:
		board.mark_target(cell, ses.st.count[cell] + 1 >= ses.rules.crit[cell])


func _tip_text() -> String:
	return tr("PZ_TIP_" + String(_lv()["id"]).to_upper())


# ---------------------------------------------------------------- chapters and caption

func _on_chapter_pressed(c: int) -> void:
	card.set_chapter(chapter)  # the tab follows once the chapter opens
	if c == chapter:
		return
	if c == 1:
		unlocks.request_master(_all_solved(0), open_chapter.bind(1))
	else:
		open_chapter(c)


func _on_changed() -> void:
	if active:
		card.set_data(_pic_data())


func _lv() -> Dictionary:
	return PuzzleData.level(chapter, index)


func _solved_indices(c: int) -> Array[int]:
	return PuzzleData.solved_indices(c, Settings.puzzles_solved)


func _first_unsolved(c: int) -> int:
	return PuzzleData.first_unsolved(c, Settings.puzzles_solved)


func _all_solved(c: int) -> bool:
	return _solved_indices(c).size() == PuzzleData.levels(c).size()


func _pic_data() -> Dictionary:
	var lv := _lv()
	var ses := match_ctl.session
	var blue := ses.rules.total(match_ctl.view, 1)
	return {"blue": blue, "got": maxi(0, _blue0 - blue), "need": int(lv.get("need", 0)),
		"steps": PuzzleData.moves(lv), "step": step}


func _goal_text(lv: Dictionary) -> String:
	return tr(PuzzleData.goal_key(lv)).format([lv.get("need", 0)])
