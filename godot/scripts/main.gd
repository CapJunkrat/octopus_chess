extends Control
## Composition root: wires the HUD, Board, MatchController, Tutorial and dialogs together,
## starts games from Settings, and handles platform bits (safe area, back button, textures).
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
@onready var hud: Hud = %Hud
@onready var win_dialog: WinDialog = %WinDialog
@onready var settings_panel: SettingsPanel = %SettingsPanel
@onready var toast: Toast = %Toast
@onready var margin: MarginContainer = %Margin
@onready var background: SeaBackground = $Background


func _ready() -> void:
	# dev only: `godot -- --autoplay` lets the AI play both sides
	match_ctl.autoplay = OS.is_debug_build() and "--autoplay" in OS.get_cmdline_user_args()
	sfx.muted = Settings.muted
	board.wave_time = MatchController.WAVE_S
	board.num_font = FONT_NUM

	board.cell_tapped.connect(_on_cell_tapped)
	match_ctl.changed.connect(_refresh_hud)
	match_ctl.denied.connect(func(_i: int) -> void: _toast(tr("DENY")))
	match_ctl.game_over.connect(_on_game_over)
	tutorial.finished.connect(_on_tutorial_finished)
	hud.mode_picked.connect(_on_mode_picked)
	hud.mute_pressed.connect(func() -> void: Settings.set_value("muted", not Settings.muted))
	hud.settings_pressed.connect(_open_settings)
	hud.undo_pressed.connect(func() -> void:
		if match_ctl.undo():
			win_dialog.hide())
	hud.restart_pressed.connect(func() -> void:
		new_game()
		_toast(tr("NEW_ROUND")))
	win_dialog.primary_pressed.connect(_on_win_primary)
	win_dialog.secondary_pressed.connect(_on_win_secondary)
	settings_panel.level_picked.connect(func(l: GameTypes.Level) -> void: Settings.set_value("level", l))
	settings_panel.lang_picked.connect(func(l: String) -> void: Settings.set_value("lang_pref", l))
	settings_panel.apply_requested.connect(_on_apply_settings)
	settings_panel.replay_tutorial.connect(func() -> void:
		settings_panel.hide()
		win_dialog.hide()
		tutorial.start())
	Settings.changed.connect(_on_setting_changed)
	win_dialog.visibility_changed.connect(_update_covered)
	settings_panel.visibility_changed.connect(_update_covered)

	get_viewport().size_changed.connect(_apply_safe_area)
	_apply_safe_area()
	_apply_language()
	new_game()
	_bake_textures()
	if not Settings.tut_done and not match_ctl.autoplay:
		tutorial.start()


func _process(_delta: float) -> void:
	var active := match_ctl.phase != MatchController.Phase.IDLE or board.is_animating()
	Engine.max_fps = ACTIVE_FPS if active else IDLE_FPS


## Board and background stop redrawing while a dialog covers them.
func _update_covered() -> void:
	var covered := win_dialog.visible or settings_panel.visible
	board.frozen = covered
	background.frozen = covered


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST or not is_node_ready():
		return
	if settings_panel.visible:
		settings_panel.hide()
	elif win_dialog.visible:
		win_dialog.hide()
	elif tutorial.active:
		tutorial.stop()
	else:
		get_tree().quit()


func pname(p: int) -> String:
	return tr("NAME_%d" % p)


## Starts a real game from Settings (leaving the tutorial first if it is running).
func new_game() -> void:
	if tutorial.active:
		tutorial.stop()  # emits finished -> _on_tutorial_finished -> new_game()
		return
	var d := Settings.dims()
	match_ctl.ai_side = 1 if Settings.mode == GameTypes.Mode.VS_AI else -1
	match_ctl.ai_level = Settings.level
	win_dialog.hide()
	match_ctl.start(GameSession.new(d.y, d.x))


func _on_cell_tapped(i: int) -> void:
	if tutorial.active:
		tutorial.on_tap(i)
	else:
		match_ctl.try_play(i)


func _on_game_over(winner: int) -> void:
	sfx.win()
	var ses := match_ctl.session
	var stats := tr("STATS").format([ses.moves, ses.max_chain])
	if tutorial.active:
		win_dialog.open(winner, tr("PRACTICE_WIN") if winner == 0 else tr("PRACTICE_LOSE"), stats,
			tr("START_REAL"), tr("PRACTICE_AGAIN"))
	else:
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
		new_game()


func _on_win_secondary() -> void:
	win_dialog.hide()
	if tutorial.active:
		tutorial.show_step(tutorial.step)  # practice again


func _on_tutorial_finished(completed: bool) -> void:
	new_game()
	if completed:
		_toast(tr("TUT_DONE_TOAST"))


func _on_mode_picked(m: GameTypes.Mode) -> void:
	if m == Settings.mode:
		return
	Settings.set_value("mode", m)
	new_game()
	_toast(tr("TOAST_AI").format([Settings.level_name()]) if m == GameTypes.Mode.VS_AI else tr("TOAST_PVP"))


func _on_apply_settings(board_size: String, mode: GameTypes.Mode) -> void:
	Settings.set_value("board_size", board_size)
	Settings.set_value("mode", mode)
	settings_panel.hide()
	new_game()
	var d := Settings.dims()
	var what := "%s · %s" % [tr("AI_LONG"), Settings.level_name()] if mode == GameTypes.Mode.VS_AI else tr("PVP_LONG")
	_toast(tr("SIZE_TOAST").format([d.x, d.y, what]))


func _on_setting_changed(key: String) -> void:
	match key:
		"muted":
			sfx.muted = Settings.muted
			if not Settings.muted:
				sfx.plop()
		"level":
			if not tutorial.active:
				match_ctl.ai_level = Settings.level
			_toast(tr("LEVEL_TOAST").format([Settings.level_name()]))
		"lang_pref":
			_apply_language()
	settings_panel.sync_instant(Settings.level, Settings.lang_pref)
	_refresh_hud()


func _open_settings() -> void:
	var avail := size.y - float(margin.get_theme_constant("margin_top") + margin.get_theme_constant("margin_bottom")) - 160.0
	settings_panel.open(Settings.board_size, Settings.mode, Settings.level, Settings.lang_pref, avail)


func _toast(msg: String) -> void:
	toast.show_message(msg, float(margin.get_theme_constant("margin_bottom")))


# ================================================================ HUD

func _refresh_hud() -> void:
	var ses := match_ctl.session
	if ses == null:
		return
	var v := match_ctl.view
	var vs_ai := match_ctl.ai_side >= 0
	var ai_name := tr("TUTOR") if tutorial.active else Settings.level_name()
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
	hud.set_mode(Settings.mode)
	hud.set_muted(Settings.muted)


func _apply_language() -> void:
	theme.default_font = FONT_ZH if Settings.lang == "zh" else FONT_EN
	board.font = theme.default_font
	hud.set_lang(Settings.lang)
	tutorial.refresh_language()
	_refresh_hud()


# ================================================================ platform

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
	margin.add_theme_constant_override("margin_top", int(top))
	margin.add_theme_constant_override("margin_bottom", int(bottom))
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)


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
