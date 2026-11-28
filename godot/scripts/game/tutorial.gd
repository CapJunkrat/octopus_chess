class_name Tutorial
extends Node
## First-run tutorial: lessons on a 3x3 board (4 corners, 4 edges, 1 middle: every critical mass
## at once), then a practice game against the "tutor" AI with move hints.
## Drives MatchController with its own GameSessions, the Board marks and the CoachCard.
## Text keys: TUT_<id>_TITLE / _PRE / _POST in i18n/strings.csv.

## Left the tutorial. completed = won the practice game; go_on = false when the caller
## (e.g. starting another game) already decided what happens next.
signal finished(completed: bool, go_on: bool)

## Cells: 0 1 2 / 3 4 5 / 6 7 8. seed = [[cell, player, count], ...]
const STEPS := [
	{"id": "CAP"},
	{"id": "CORNER", "seed": [[0, 0, 1]], "target": 0},
	{"id": "EDGE", "seed": [[1, 0, 2]], "target": 1},
	{"id": "CENTER", "seed": [[4, 0, 3]], "target": 4},
	{"id": "CAPTURE", "seed": [[3, 0, 2], [4, 1, 2], [0, 1, 1], [8, 1, 1]], "target": 3},
	{"id": "DONE"},
	{"id": "PRACTICE"},  # a real game vs the "tutor" AI, with hints
]

@export var match_ctl: MatchController
@export var board: Board
@export var coach: CoachCard

var active := false
var step := 0
var practice := false
var _tapped := false
var _hint_key := ""


func _ready() -> void:
	coach.next_pressed.connect(func() -> void: show_step(step + 1))
	coach.skip_pressed.connect(func() -> void: stop())


func start() -> void:
	if not active:
		active = true
		board.show_cap = true
		coach.show()
		match_ctl.changed.connect(_on_changed)
		match_ctl.move_finished.connect(_render)
	show_step(0)


func stop(completed := false, go_on := true) -> void:
	if not active:
		return
	active = false
	practice = false
	match_ctl.changed.disconnect(_on_changed)
	match_ctl.move_finished.disconnect(_render)
	board.clear_marks()
	board.show_cap = false
	coach.hide()
	Settings.set_value("tut_done", true)
	finished.emit(completed, go_on)


func show_step(k: int) -> void:
	step = k
	_tapped = false
	_hint_key = ""
	var s: Dictionary = STEPS[k]
	practice = s["id"] == "PRACTICE"
	var session := GameSession.new(3, 3, practice)  # lessons never end the game on a capture
	session.load_seed(s.get("seed", []))
	match_ctl.ai_side = 1 if practice else -1
	match_ctl.ai_level = GameTypes.Level.TUTOR
	board.clear_marks()
	match_ctl.start(session)
	if s.has("target"):
		_mark(s["target"], tr("TAP_HERE"), true)
	_render()


## Board taps while the tutorial runs. Lessons accept only the highlighted cell, once.
func on_tap(i: int) -> void:
	if practice:
		match_ctl.try_play(i)
		return
	var s: Dictionary = STEPS[step]
	if not s.has("target") or _tapped or match_ctl.phase != MatchController.Phase.IDLE:
		return
	if i != int(s["target"]):
		board.bump(i, Board.Anim.DENY)
		match_ctl.sfx.deny()
		return
	_tapped = true
	board.clear_marks()
	match_ctl.try_play(i)


## Re-applies text after a language change.
func refresh_language() -> void:
	if not active:
		return
	if STEPS[step].has("target") and not _tapped:
		board.target_label = tr("TAP_HERE")
	_hint_key = ""
	_render()


func _render() -> void:
	var s: Dictionary = STEPS[step]
	var id: String = s["id"]
	var has_target := s.has("target")
	var body := ""
	if id != "PRACTICE":
		body = tr("TUT_%s_POST" % id) if has_target and _tapped else tr("TUT_%s_PRE" % id)
	coach.show_step(
		tr("TUT_%s_TITLE" % id), body, id == "CAP" or id == "DONE", step, STEPS.size(),
		tr("PRACTICE_GO") if id == "DONE" else tr("NEXT"),
		not ((has_target and not _tapped) or id == "PRACTICE"))
	if practice:
		_practice_hint()


func _on_changed() -> void:
	if practice:
		_practice_hint()


func _mark(i: int, label: String, with_dests: bool) -> void:
	board.target_cell = i
	board.target_label = label
	board.dest_cells.clear()
	if with_dests:
		for j in match_ctl.session.rules.nb[i]:
			board.dest_cells.append(j)


## Practice game: a hint for the current moment, plus a highlighted cell when there is a good move.
func _practice_hint() -> void:
	var ses := match_ctl.session
	var key := "%d|%d|%d|%s|%s" % [ses.moves, match_ctl.phase, ses.cur, ses.over, Settings.lang]
	if key == _hint_key:
		return
	_hint_key = key
	board.clear_marks()
	var text: String
	if match_ctl.phase == MatchController.Phase.PRESENTING:
		text = tr("HINT_BOOM")
	elif ses.over:
		text = tr("PRACTICE_WIN") if ses.winner == 0 else tr("PRACTICE_LOSE")
	elif ses.cur == 1:
		text = tr("HINT_WAIT")
	else:
		var h := _best_hint(ses)
		text = tr(h[1])
		if int(h[0]) >= 0:
			_mark(h[0], tr("TRY_HERE"), false)
	coach.set_body(text)


## A winning move, else the biggest capture, else an empty safe corner early on, else a general tip.
func _best_hint(ses: GameSession) -> Array:
	var rules := ses.rules
	var st := ses.st
	var enemy := rules.total(st, 1)
	var cap_cell := -1
	var cap_n := 0
	for i in rules.n:
		if not rules.is_legal(st, 0, i):
			continue
		var s1 := st.copy()
		if rules.sim_move(s1, i, 0, ses.moves + 1)["win"]:
			return [i, "HINT_WIN"]
		var c := enemy - rules.total(s1, 1)
		if c > cap_n:
			cap_n = c
			cap_cell = i
	if cap_cell >= 0:
		return [cap_cell, "HINT_CAPTURE"]
	if ses.moves < 2:
		for i in [0, 2, 6, 8]:
			if st.owner[i] != GameRules.EMPTY:
				continue
			var danger := false
			for j in rules.nb[i]:
				if st.owner[j] == 1 and st.count[j] == rules.crit[j] - 1:
					danger = true
			if not danger:
				return [i, "HINT_CORNER"]
	return [-1, "HINT_CHARGE"]
