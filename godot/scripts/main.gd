extends Control
## Composition root: wires the home screen, HUD, Board, MatchController, Tutorial and dialogs,
## starts and resumes games, saves after every move, and handles platform bits
## (safe area, back button, texture baking, music, vibration, frame pacing).
## Game rules: core/. Turn flow + animation replay: game/match_controller.gd. Layout: scenes/.

const FONT_ZH := preload("res://ui/fonts/font_zh.tres")
const FONT_EN := preload("res://ui/fonts/font_en.tres")
const FONT_NUM := preload("res://ui/fonts/font_num.tres")
## Frame-rate pacing (battery): only the idle bobbing moves -> IDLE_FPS; moves, AI, effects -> ACTIVE_FPS.
const IDLE_FPS := 30
const ACTIVE_FPS := 60

@onready var match_ctl: MatchController = %Match
@onready var tutorial: Tutorial = %Tutorial
@onready var board: Board = %Board
@onready var sfx: Sfx = %Sfx
@onready var music: Music = %Music
@onready var haptics: Haptics = %Haptics
@onready var hud: Hud = %Hud
@onready var home: HomeScreen = %HomeScreen
@onready var win_dialog: WinDialog = %WinDialog
@onready var settings_panel: SettingsPanel = %SettingsPanel
@onready var toast: Toast = %Toast
@onready var margin: MarginContainer = %Margin
@onready var background: SeaBackground = $Background


func _ready() -> void:
	# dev only: `godot -- --autoplay` lets the AI play both sides
	match_ctl.autoplay = OS.is_debug_build() and "--autoplay" in OS.get_cmdline_user_args()
	board.wave_time = MatchController.WAVE_S
	board.num_font = FONT_NUM

	board.cell_tapped.connect(_on_cell_tapped)
	match_ctl.changed.connect(_refresh_hud)
	match_ctl.committed.connect(_save)
	match_ctl.denied.connect(func(_i: int) -> void: _toast(tr("DENY")))
	match_ctl.capped.connect(func(w: int) -> void: _toast(tr("CHAIN_CAPPED").format([w])))
	match_ctl.game_over.connect(_on_game_over)
	tutorial.finished.connect(_on_tutorial_finished)
	hud.home_pressed.connect(show_home)
	hud.mute_pressed.connect(func() -> void: Settings.set_value("muted", not Settings.muted))
	hud.settings_pressed.connect(_open_settings)
	hud.undo_pressed.connect(func() -> void:
		if match_ctl.undo():
			win_dialog.hide())
	hud.restart_pressed.connect(func() -> void:
		new_game(Settings.mode)
		_toast(tr("NEW_ROUND")))
	home.continue_pressed.connect(resume_game)
	home.ai_pressed.connect(func() -> void: new_game(GameTypes.Mode.VS_AI))
	home.pvp_pressed.connect(func() -> void: new_game(GameTypes.Mode.TWO_PLAYER))
	home.tutorial_pressed.connect(start_tutorial)
	home.settings_pressed.connect(_open_settings)
	win_dialog.primary_pressed.connect(_on_win_primary)
	win_dialog.secondary_pressed.connect(_on_win_secondary)
	settings_panel.replay_tutorial.connect(func() -> void:
		settings_panel.hide()
		start_tutorial())
	Settings.changed.connect(_on_setting_changed)
	for o: CanvasItem in [win_dialog, settings_panel, home]:
		o.visibility_changed.connect(_update_covered)

	get_viewport().size_changed.connect(_apply_safe_area)
	_apply_safe_area()
	_apply_language()
	_apply_audio()
	haptics.enabled = Settings.vibration
	_bake_textures()
	if match_ctl.autoplay:
		new_game(GameTypes.Mode.VS_AI)
	elif not Settings.tut_done:
		start_tutorial()
	else:
		show_home()


func _process(_delta: float) -> void:
	var active := match_ctl.phase != MatchController.Phase.IDLE or board.is_animating()
	Engine.max_fps = ACTIVE_FPS if active else IDLE_FPS


func _notification(what: int) -> void:
	if not is_node_ready():
		return
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			_save()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if settings_panel.visible:
				settings_panel.hide()
			elif win_dialog.visible:
				win_dialog.hide()
			elif tutorial.active:
				tutorial.stop()
			elif home.visible:
				get_tree().quit()
			else:
				show_home()


func pname(p: int) -> String:
	return tr("NAME_%d" % p)


# ================================================================ starting games

## Starts a new game in `mode` with the board size, AI level and first move from Settings.
func new_game(mode: GameTypes.Mode) -> void:
	if tutorial.active:
		tutorial.stop(false, false)
	var d := Settings.dims()
	var vs_ai := mode == GameTypes.Mode.VS_AI
	var ai_first := vs_ai and Settings.take_ai_first()
	_start_match(GameSession.new(d.y, d.x, true, 1 if ai_first else 0), mode, 1 if vs_ai else -1, Settings.level)
	if ai_first:
		_toast(tr("TOAST_AI_FIRST"))


## Continues the saved game (home screen "Continue").
func resume_game() -> void:
	var data := SaveGame.read()
	if data.is_empty():
		show_home()
		return
	_start_match(data["session"], data["mode"], data["ai_side"], data["ai_level"])


func _start_match(session: GameSession, mode: GameTypes.Mode, ai_side: int, level: GameTypes.Level) -> void:
	_hide_home()
	win_dialog.hide()
	Settings.set_value("mode", mode)
	match_ctl.ai_side = ai_side
	match_ctl.ai_level = level
	match_ctl.start(session)
	_save()


func start_tutorial() -> void:
	win_dialog.hide()
	_hide_home()
	tutorial.start()


func show_home() -> void:
	if tutorial.active:
		tutorial.stop(false, false)
	match_ctl.halt()
	win_dialog.hide()
	_refresh_home()
	home.show()
	margin.hide()


func _hide_home() -> void:
	home.hide()
	margin.show()


func _refresh_home() -> void:
	var cont := ""
	var data := SaveGame.read()
	if not data.is_empty():
		var ses: GameSession = data["session"]
		var what: String
		if data["mode"] == GameTypes.Mode.VS_AI:
			what = "%s · %s" % [tr("HOME_AI"), tr(GameTypes.LEVEL_NAMES[data["ai_level"]])]
		else:
			what = tr("HOME_PVP")
		cont = tr("HOME_CONTINUE_SUB").format([what, ses.moves])
	var d := Settings.dims()
	var board_size := "%d×%d" % [d.x, d.y]
	home.set_summaries(cont,
		tr("HOME_AI_SUB").format([Settings.level_name(), board_size, tr(GameTypes.TURN_ORDER_NAMES[Settings.turn_order])]),
		tr("HOME_PVP_SUB").format([board_size]))


## Saves the game in progress (never the tutorial); a finished game leaves no save behind.
func _save() -> void:
	var ses := match_ctl.session
	if ses == null or tutorial.active or match_ctl.autoplay:
		return
	if ses.over:
		SaveGame.clear()
	else:
		SaveGame.write(ses, Settings.mode, match_ctl.ai_side, match_ctl.ai_level)


# ================================================================ events

func _on_cell_tapped(i: int) -> void:
	if tutorial.active:
		tutorial.on_tap(i)
	else:
		match_ctl.try_play(i)


func _on_game_over(winner: int) -> void:
	sfx.win()
	haptics.win()
	var ses := match_ctl.session
	var stats := tr("STATS").format([ses.moves, ses.max_chain])
	if tutorial.active:
		win_dialog.open(winner, tr("PRACTICE_WIN") if winner == 0 else tr("PRACTICE_LOSE"), stats,
			tr("START_REAL"), tr("PRACTICE_AGAIN"))
	else:
		SaveGame.clear()
		var title: String
		if match_ctl.ai_side >= 0:
			title = tr("WIN_YOU") if winner != match_ctl.ai_side else tr("WIN_AI")
		else:
			title = tr("WIN_P").format([pname(winner)])
		win_dialog.open(winner, title, stats, tr("AGAIN"), tr("VIEW"))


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
		_toast(tr("TUT_DONE_TOAST"))
	else:
		show_home()


func _on_setting_changed(key: String) -> void:
	match key:
		"muted", "music_on", "music_volume":
			_apply_audio()
			if key == "muted" and not Settings.muted:
				sfx.plop()
		"vibration":
			haptics.enabled = Settings.vibration
		"level":
			if not tutorial.active and match_ctl.ai_side >= 0:
				match_ctl.ai_level = Settings.level
				_save()
			_toast(tr("LEVEL_TOAST").format([Settings.level_name()]))
		"lang_pref":
			_apply_language()
	if home.visible:
		_refresh_home()
	_refresh_hud()


func _open_settings() -> void:
	var avail := size.y - float(margin.get_theme_constant("margin_top") + margin.get_theme_constant("margin_bottom")) - 160.0
	settings_panel.open(avail)


func _toast(msg: String) -> void:
	toast.show_message(msg, float(margin.get_theme_constant("margin_bottom")))


# ================================================================ HUD

func _refresh_hud() -> void:
	var ses := match_ctl.session
	if ses == null:
		return
	var v := match_ctl.view
	var vs_ai := match_ctl.ai_side >= 0
	var ai_name := tr("TUTOR") if tutorial.active else tr(GameTypes.LEVEL_NAMES[match_ctl.ai_level])
	hud.set_scores(ses.rules.total(v, 0), ses.rules.total(v, 1),
		tr("YOU_SIDE") if vs_ai else pname(0),
		tr("AI_SIDE").format([ai_name]) if vs_ai else pname(1))

	var phase := match_ctl.phase
	var who := ses.cur
	var text: String
	if tutorial.active and not tutorial.practice:
		who = 0
		text = tr("TUT_TURN")
	elif phase == MatchController.Phase.PRESENTING:
		who = match_ctl.mover
		text = tr("CHAINING").format([pname(who)])
	elif ses.over:
		who = ses.winner
		text = tr("WINS").format([pname(who)])
	elif phase == MatchController.Phase.THINKING:
		text = tr("THINKING")
	elif vs_ai:
		text = tr("TURN_YOU") if ses.cur != match_ctl.ai_side else tr("TURN_AI")
	else:
		text = tr("TURN_P").format([pname(ses.cur)])
	hud.set_turn(who, text, phase == MatchController.Phase.PRESENTING, phase == MatchController.Phase.THINKING)
	board.turn_target = OctoArt.BODY[who]
	board.glow_target = OctoArt.GLOW[who]
	hud.set_controls(match_ctl.can_undo() and not tutorial.active, tutorial.active)
	hud.set_muted(Settings.muted)


# ================================================================ platform

func _apply_language() -> void:
	theme.default_font = FONT_ZH if Settings.lang == "zh" else FONT_EN
	board.font = theme.default_font
	hud.set_lang(Settings.lang)
	home.set_lang(Settings.lang)
	tutorial.refresh_language()
	if home.visible:
		_refresh_home()
	_refresh_hud()


## The speaker button mutes everything (master bus); music has its own switch and volume.
func _apply_audio() -> void:
	AudioServer.set_bus_mute(0, Settings.muted)
	sfx.muted = Settings.muted
	music.apply(Settings.music_on and not Settings.muted, Settings.music_volume)


## Board and background stop redrawing while a dialog or the home screen covers them.
func _update_covered() -> void:
	board.frozen = win_dialog.visible or settings_panel.visible or home.visible
	background.frozen = win_dialog.visible or settings_panel.visible


func _apply_safe_area() -> void:
	var top := 20.0
	var bottom := 24.0
	if OS.has_feature("mobile"):
		var win := DisplayServer.window_get_size()
		var safe := DisplayServer.get_display_safe_area()
		if win.x > 0:
			var k := get_viewport_rect().size.x / float(win.x)
			top += maxf(0.0, safe.position.y) * k
			bottom += maxf(0.0, win.y - safe.end.y) * k
	for m: MarginContainer in [margin, home.get_node("%Margin")]:
		m.add_theme_constant_override("margin_top", int(top))
		m.add_theme_constant_override("margin_bottom", int(bottom))
		m.add_theme_constant_override("margin_left", 28)
		m.add_theme_constant_override("margin_right", 28)


## Bakes the vector octopus into textures once (idle + nervous for each side).
## To use painted art later, assign Texture2Ds to board.textures here instead.
func _bake_textures() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var vps: Array[SubViewport] = []
	for p in 2:
		for nerv in 2:
			var vp := SubViewport.new()
			vp.size = Vector2i(256, 256)
			vp.transparent_bg = true
			vp.msaa_2d = Viewport.MSAA_4X
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			vp.add_child(OctoPainter.new(p, nerv == 1, 256.0))
			add_child(vp)
			vps.append(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for k in vps.size():
		var img := vps[k].get_texture().get_image()
		if img and not img.is_empty():
			img.generate_mipmaps()
			var tex := ImageTexture.create_from_image(img)
			OctoArt.baked[k / 2][k % 2] = tex
			board.textures[k / 2][k % 2] = tex
		vps[k].queue_free()
	get_tree().call_group("octo_icons", "queue_redraw")
