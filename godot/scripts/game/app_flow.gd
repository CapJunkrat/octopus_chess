class_name AppFlow
extends Node
## Which screen is showing and what happens between games: first launch, home screen,
## new game / continue / tutorial / puzzles, the end-of-game dialog, saving after every move and
## game codes. Main only wires views to these entry points.

signal message(text: String)  ## a short notice for the toast

@export var match_ctl: MatchController
@export var tutorial: Tutorial
@export var puzzles: PuzzleMode
@export var home: HomeScreen
@export var win_dialog: WinDialog
@export var confirm: ConfirmDialog
@export var game_view: Control  ## HUD + board column, hidden behind the home screen
@export var sfx: Sfx
@export var haptics: Haptics


func _ready() -> void:
	match_ctl.committed.connect(save)
	match_ctl.game_over.connect(_on_game_over)
	match_ctl.denied.connect(func(_i: int) -> void: message.emit(tr("DENY")))
	match_ctl.capped.connect(func(w: int) -> void: message.emit(tr("CHAIN_CAPPED").format([w])))
	tutorial.finished.connect(_on_tutorial_finished)
	home.continue_pressed.connect(resume_game)
	home.ai_pressed.connect(func() -> void: new_game(GameTypes.Mode.VS_AI))
	home.pvp_pressed.connect(func() -> void: new_game(GameTypes.Mode.TWO_PLAYER))
	home.tutorial_pressed.connect(start_tutorial)
	home.puzzles_pressed.connect(start_puzzles)
	puzzles.finished.connect(show_home)
	win_dialog.primary_pressed.connect(_on_win_primary)
	win_dialog.secondary_pressed.connect(_on_win_secondary)
	Settings.changed.connect(_on_setting_changed)


## First screen after launch: a game code from the command line, the tutorial on first run,
## otherwise the home screen.
func launch() -> void:
	var code := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--game-code="):
			code = arg.trim_prefix("--game-code=")
	if match_ctl.autoplay:
		new_game(GameTypes.Mode.VS_AI)
	elif code != "" and load_game_code(code):
		pass
	elif not Settings.tut_done:
		start_tutorial()
	else:
		show_home()


# ---------------------------------------------------------------- starting games

## A new game in `mode` with the board size, AI level and first move from Settings.
func new_game(mode: GameTypes.Mode) -> void:
	var d := Settings.dims()
	var vs_ai := mode == GameTypes.Mode.VS_AI
	var ai_first := vs_ai and Settings.take_ai_first()
	_start_match(GameSession.new(d.y, d.x, true, 1 if ai_first else 0), mode, 1 if vs_ai else -1, Settings.level)
	if ai_first:
		message.emit(tr("TOAST_AI_FIRST"))


## Home screen "Continue".
func resume_game() -> void:
	var data := SaveGame.read()
	if data.is_empty():
		show_home()
		return
	_start_match(data["session"], data["mode"], data["ai_side"], data["ai_level"])


func start_tutorial() -> void:
	puzzles.stop()
	win_dialog.hide()
	_hide_home()
	tutorial.start()


func start_puzzles() -> void:
	if tutorial.active:
		tutorial.stop(false, false)
	win_dialog.hide()
	_hide_home()
	puzzles.start()


func show_home() -> void:
	if tutorial.active:
		tutorial.stop(false, false)
	puzzles.stop()
	match_ctl.halt()
	win_dialog.hide()
	refresh_home()
	home.show()
	game_view.hide()


## Back button (after dialogs are handled). Returns false when the app should quit.
func back() -> bool:
	if tutorial.active:
		tutorial.stop()
	elif puzzles.active:
		show_home()
	elif home.visible:
		return false
	else:
		show_home()
	return true


## Every way into a game (new, continue, game code) ends a running tutorial here.
func _start_match(session: GameSession, mode: GameTypes.Mode, ai_side: int, level: GameTypes.Level) -> void:
	if tutorial.active:
		tutorial.stop(false, false)
	puzzles.stop()
	_hide_home()
	win_dialog.hide()
	Settings.set_value("mode", mode)
	match_ctl.ai_side = ai_side
	match_ctl.ai_level = level
	match_ctl.start(session)
	save()


## What is on screen right now.
func screen() -> GameTypes.Screen:
	if tutorial.active:
		return GameTypes.Screen.TUTORIAL
	if puzzles.active:
		return GameTypes.Screen.PUZZLES
	if home.visible or match_ctl.session == null:
		return GameTypes.Screen.HOME
	return GameTypes.Screen.GAME_VS_AI if match_ctl.ai_side >= 0 else GameTypes.Screen.GAME_TWO_PLAYER


func _hide_home() -> void:
	home.hide()
	game_view.show()


func refresh_home() -> void:
	var cont := ""
	var data := SaveGame.read()
	if not data.is_empty():
		var ses: GameSession = data["session"]
		var what: String = tr("HOME_PVP")
		if data["mode"] == GameTypes.Mode.VS_AI:
			what = "%s · %s" % [tr("HOME_AI"), tr(GameTypes.LEVEL_NAMES[data["ai_level"]])]
		cont = tr("HOME_CONTINUE_SUB").format([what, ses.moves])
	var d := Settings.dims()
	var board_size := "%d×%d" % [d.x, d.y]
	home.set_summaries(cont,
		tr("HOME_AI_SUB").format([Settings.level_name(), board_size, tr(GameTypes.TURN_ORDER_NAMES[Settings.turn_order])]),
		tr("HOME_PVP_SUB").format([board_size]))


# ---------------------------------------------------------------- saving and game codes

## Saves the game in progress (never the tutorial or a puzzle); a finished game leaves no save behind.
func save() -> void:
	var ses := match_ctl.session
	if ses == null or tutorial.active or puzzles.active or match_ctl.autoplay:
		return
	if ses.over:
		SaveGame.clear()
	else:
		SaveGame.write(ses, Settings.mode, match_ctl.ai_side, match_ctl.ai_level)


static func app_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "?"))


## Code for the game on screen, or the saved game when on the home screen; "" if there is none.
func current_game_code() -> String:
	if match_ctl.session and not tutorial.active and not puzzles.active and not home.visible:
		return GameCode.encode(match_ctl.session, Settings.mode, match_ctl.ai_side, match_ctl.ai_level, app_version())
	var data := SaveGame.read()
	if data.is_empty():
		return ""
	return GameCode.encode(data["session"], data["mode"], data["ai_side"], data["ai_level"], app_version())


func copy_game_code() -> void:
	var code := current_game_code()
	if code == "":
		return
	DisplayServer.clipboard_set(code)
	message.emit(tr("CODE_COPIED"))


func paste_game_code() -> void:
	if not load_game_code(DisplayServer.clipboard_get()):
		message.emit(tr("CODE_INVALID"))


## Replays a game code and continues from there. False if the code is not valid.
func load_game_code(code: String) -> bool:
	var data := GameCode.decode(code)
	if data.has("error"):
		push_warning("game code rejected: %s" % data["error"])
		return false
	_start_match(data["session"], data["mode"], data["ai_side"], data["ai_level"])
	var ses: GameSession = data["session"]
	if data["version"] != app_version():
		message.emit(tr("CODE_LOADED_OTHER").format([ses.moves, data["version"]]))
	else:
		message.emit(tr("CODE_LOADED").format([ses.moves]))
	if ses.over:
		_on_game_over(ses.winner)
	return true


# ---------------------------------------------------------------- events

func _on_game_over(winner: int) -> void:
	if (tutorial.active and not tutorial.practice) or puzzles.active:
		return  # a lesson's or a puzzle's result is shown by the tutorial / the puzzles
	sfx.win()
	haptics.win()
	var ses := match_ctl.session
	var stats := tr("STATS").format([ses.moves, ses.max_chain])
	if tutorial.active:
		win_dialog.open(0, tr("PRACTICE_WIN") if winner == 0 else tr("PRACTICE_LOSE"), stats,
			tr("START_REAL"), tr("PRACTICE_AGAIN"), "win" if winner == 0 else "sad")
		return
	SaveGame.clear()
	if match_ctl.ai_side >= 0 and winner == match_ctl.ai_side:
		# lost to the AI: the player's own octopus, looking sad
		win_dialog.open(1 - winner, tr("WIN_AI"), stats, tr("AGAIN"), tr("VIEW"), "sad")
	elif match_ctl.ai_side >= 0:
		win_dialog.open(winner, tr("WIN_YOU"), stats, tr("AGAIN"), tr("VIEW"))
	else:
		win_dialog.open(winner, tr("WIN_P").format([tr("NAME_%d" % winner)]), stats, tr("AGAIN"), tr("VIEW"))


func _on_win_primary() -> void:
	if tutorial.active:
		tutorial.stop(true)
	else:
		new_game(Settings.mode)


func _on_win_secondary() -> void:
	win_dialog.hide()
	if tutorial.active:
		tutorial.show_step(tutorial.step)  # practice again


## Won the practice game -> straight into a game vs the AI; skipped -> home screen.
## go_on is false when the caller already decided what comes next.
func _on_tutorial_finished(completed: bool, go_on: bool) -> void:
	if not go_on:
		return
	if completed:
		new_game(GameTypes.Mode.VS_AI)
		message.emit(tr("TUT_DONE_TOAST"))
	else:
		show_home()


func _on_setting_changed(key: String) -> void:
	if key == "board_size":
		_apply_board_size()
	if key == "level":
		if not tutorial.active and match_ctl.ai_side >= 0:
			match_ctl.ai_level = Settings.level
			save()
		message.emit(tr("LEVEL_TOAST").format([Settings.level_name()]))
	if home.visible:
		refresh_home()


## A new board size takes effect at once in the game on screen: a game with no moves yet (or
## already over) restarts on the new board; otherwise the player chooses between a new game now
## and finishing this one first (the size then applies from the next game).
func _apply_board_size() -> void:
	var ses := match_ctl.session
	if ses == null or home.visible or tutorial.active or puzzles.active or match_ctl.autoplay:
		return
	var d := Settings.dims()
	if ses.rules.rows == d.y and ses.rules.cols == d.x:
		return
	var label := "%d×%d" % [d.x, d.y]
	var restart := func() -> void:
		new_game(Settings.mode)
		message.emit(tr("SIZE_APPLIED").format([label]))
	var player := -1 if match_ctl.ai_side < 0 else 1 - match_ctl.ai_side
	if ses.over or not ses.can_undo(player):  # the player has not moved yet
		restart.call()
	else:
		confirm.open(tr("SIZE_RESTART_TITLE").format([label]), tr("SIZE_RESTART_BODY"),
			tr("SIZE_RESTART_GO"), tr("SIZE_RESTART_KEEP"), restart)
