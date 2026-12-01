class_name Tutorial
extends Node
## First-run tutorial, played only by tapping the board (prototype: web_demo/tutorial_v2.html).
## Lessons on a 3x3 board (4 corners, 4 edges, 1 middle: every burst size at once), each one tap
## on the marked cell; after the chain plays the tutorial moves on by itself after NEXT_S
## (a tap on the board moves on at once). Then a practice game against the "tutor" AI, with the
## hand always pointing at a good move.
## Drives MatchController with its own GameSessions, the Board marks and the CoachCard caption.
## Caption text: TUT_<id> in i18n/strings.csv.

## Left the tutorial. completed = won the practice game; go_on = false when the caller
## (e.g. starting another game) already decided what happens next.
signal finished(completed: bool, go_on: bool)

## Cells: 0 1 2 / 3 4 5 / 6 7 8. seed = [[cell, player, count], ...]; pic = TutPictogram kind.
## "win": the lesson's tap counts as the second move, so wiping out blue wins it.
const STEPS := [
	{"id": "CORNER", "pic": "grid", "seed": [[0, 0, 1]], "target": 0},
	{"id": "EDGE", "pic": "grid", "seed": [[1, 0, 2]], "target": 1},
	{"id": "CENTER", "pic": "grid", "seed": [[4, 0, 3]], "target": 4},
	{"id": "CAPTURE", "pic": "capture", "seed": [[3, 0, 2], [4, 1, 2], [0, 1, 1], [8, 1, 1]], "target": 3},
	{"id": "WIN", "pic": "win", "seed": [[0, 0, 1], [1, 1, 1], [3, 1, 1], [8, 0, 1]], "target": 0, "win": true},
	{"id": "PRACTICE", "pic": "score"},  # a real game vs the "tutor" AI
]
## Pause after a lesson's chain before the next lesson starts.
const NEXT_S := 0.8

@export var match_ctl: MatchController
@export var board: Board
@export var coach: CoachCard

var active := false
var step := 0
var practice := false
## The lesson's move has played; waiting NEXT_S (or a tap) to move on.
var done := false
var _tapped := false
var _wait := 0.0


func _ready() -> void:
	coach.skip_pressed.connect(func() -> void: stop())
	set_process(false)


func start() -> void:
	if not active:
		active = true
		board.show_cap = true
		coach.show()
		match_ctl.changed.connect(_on_changed)
		match_ctl.move_finished.connect(_on_move_finished)
		match_ctl.game_over.connect(_on_game_over)
	show_step(0)


func stop(completed := false, go_on := true) -> void:
	if not active:
		return
	active = false
	practice = false
	set_process(false)
	match_ctl.changed.disconnect(_on_changed)
	match_ctl.move_finished.disconnect(_on_move_finished)
	match_ctl.game_over.disconnect(_on_game_over)
	board.clear_marks()
	board.show_cap = false
	coach.hide()
	Settings.set_value("tut_done", true)
	finished.emit(completed, go_on)


func show_step(k: int) -> void:
	step = k
	_tapped = false
	done = false
	set_process(false)
	var s: Dictionary = STEPS[k]
	practice = s["id"] == "PRACTICE"
	var lesson_win: bool = s.get("win", false)
	var session := GameSession.new(3, 3, practice or lesson_win)  # other lessons never end the game
	session.load_seed(s.get("seed", []))
	if lesson_win:
		session.moves = 1
	match_ctl.ai_side = 1 if practice else -1
	match_ctl.ai_level = GameTypes.Level.TUTOR
	board.clear_marks()
	match_ctl.start(session)
	if s.has("target"):
		board.mark_target(s["target"], true)
	coach.show_step(s["pic"], _pic_data(), tr("TUT_%s" % s["id"]), k, STEPS.size())
	if practice:
		_practice_hint()


## Board taps while the tutorial runs. Lessons accept only the marked cell, once.
func on_tap(i: int) -> void:
	if practice:
		match_ctl.try_play(i)
		return
	if done:
		_next()
		return
	var s: Dictionary = STEPS[step]
	if not s.has("target") or _tapped or match_ctl.phase != MatchController.Phase.IDLE:
		return
	if i != int(s["target"]):
		board.bump(i, Board.Anim.DENY)
		board.nudge_hand()
		match_ctl.sfx.deny()
		return
	_tapped = true
	board.clear_marks()
	match_ctl.try_play(i)


## Re-applies text after a language change.
func refresh_language() -> void:
	if active:
		coach.set_caption(tr("TUT_%s" % STEPS[step]["id"]))


func _process(delta: float) -> void:
	_wait -= delta
	coach.set_fill(clampf(1.0 - _wait / NEXT_S, 0.0, 1.0))
	if _wait <= 0.0:
		_next()


func _next() -> void:
	set_process(false)
	if step + 1 < STEPS.size():
		show_step(step + 1)


## The lesson's move has played: a tick, then on to the next lesson.
func _lesson_done() -> void:
	done = true
	coach.check()
	_wait = NEXT_S
	set_process(true)


func _on_move_finished() -> void:
	if not practice and _tapped and not done:
		_lesson_done()


func _on_game_over(_winner: int) -> void:
	if practice or not _tapped or done:
		return  # the practice game ends in AppFlow's dialog
	board.trophy()
	match_ctl.sfx.win()
	_lesson_done()


func _on_changed() -> void:
	coach.set_data(_pic_data())
	if practice:
		_practice_hint()


## Numbers for the caption picture, from what the board shows right now.
func _pic_data() -> Dictionary:
	var s: Dictionary = STEPS[step]
	var ses := match_ctl.session
	var v := match_ctl.view
	return {
		"target": s.get("target", 0),
		"red": ses.rules.total(v, 0),
		"blue": ses.rules.total(v, 1),
		"cur": ses.cur,
		"thinking": match_ctl.phase == MatchController.Phase.THINKING,
	}


## Practice: the hand points at a good move whenever it is the player's turn; arrows when it bursts.
func _practice_hint() -> void:
	if not match_ctl.is_human_turn():
		board.clear_marks()
		return
	var ses := match_ctl.session
	var i := TutorHints.best(ses.rules, ses.st, ses.moves)
	if i < 0:
		board.clear_marks()
		return
	board.mark_target(i, ses.st.count[i] + 1 >= ses.rules.crit[i])
