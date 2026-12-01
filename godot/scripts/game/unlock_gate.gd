class_name UnlockGate
extends Node
## The difficulty ladder in play (rules in core/unlocks.gd): records wins vs the AI, and when the
## player picks a board size or AI level before beating the step below it, or opens the Master
## puzzles before solving Advanced, asks first with a playful warning. The player may always go
## ahead ("Pro. Got it?").

@export var match_ctl: MatchController
@export var tutorial: Tutorial
@export var dialog: ConfirmDialog

func _ready() -> void:
	match_ctl.game_over.connect(_on_game_over)


## The player picked an AI level in settings.
func request_level(level: int) -> void:
	var apply := func() -> void: Settings.set_value("level", level)
	if Unlocks.missing_level(level, Settings.beaten_level) < 0:
		apply.call()
		return
	dialog.open(tr("LADDER_HARD_TITLE"), tr("LADDER_HARD_BODY"), tr("LADDER_GO"), tr("LADDER_WARMUP_LEVEL"), apply)


## The player picked a board size in settings; `ladder` = false skips the warning (picked
## during a 2-player game).
func request_size(key: String, ladder := true) -> void:
	var apply := func() -> void: Settings.set_value("board_size", key)
	var need := Unlocks.missing_size(key, Settings.beaten_size) if ladder else ""
	if need == "":
		apply.call()
		return
	var label := Unlocks.size_label(key)
	var need_label := Unlocks.size_label(need)
	dialog.open(tr("LADDER_SIZE_TITLE").format([label]), tr("LADDER_SIZE_BODY").format([label, need_label]),
		tr("LADDER_GO"), tr("LADDER_WARMUP_SIZE").format([need_label]), apply)


## The player opened the Master puzzles; `go` opens them.
func request_master(advanced_solved: bool, go: Callable) -> void:
	if advanced_solved:
		go.call()
		return
	dialog.open(tr("LADDER_MASTER_TITLE"), tr("LADDER_MASTER_BODY"), tr("LADDER_GO"), tr("LADDER_WARMUP_MASTER"), go)


## A win vs the AI (not the tutorial, not the dev autoplay) raises the ladder records.
func _on_game_over(winner: int) -> void:
	if tutorial.active or match_ctl.autoplay or match_ctl.ai_side < 0 or winner == match_ctl.ai_side:
		return
	var rules := match_ctl.session.rules
	Settings.record_win(rules.rows, rules.cols, match_ctl.ai_level)
