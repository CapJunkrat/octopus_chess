extends Control
## Composition root: connects views (HUD, home screen, dialogs, settings) to the controllers.
## Keep it thin: behaviour lives in the node that owns it.
##   game/app_flow.gd          screens, new game / continue / tutorial, saving, game codes
##   game/match_controller.gd  moves, wave replay, AI
##   game/tutorial.gd          tutorial lessons and practice game
##   game/puzzle_mode.gd       puzzles (Advanced / Master chapters)
##   game/unlock_gate.gd       board-size / AI-level ladder: records wins, warns before skipping a step
##   game/store_gate.gd        TapTap build only: privacy consent, login, 实名认证/防沉迷
##   audio/audio_mixer.gd      sound and vibration settings
##   platform/frame_pacer.gd   frame-rate pacing; platform/safe_area.gd; board/octo_baker.gd

const FONT_ZH := preload("res://ui/fonts/font_zh.tres")
const FONT_EN := preload("res://ui/fonts/font_en.tres")
const FONT_NUM := preload("res://ui/fonts/font_num.tres")

@onready var flow: AppFlow = %Flow
@onready var match_ctl: MatchController = %Match
@onready var tutorial: Tutorial = %Tutorial
@onready var puzzles: PuzzleMode = %Puzzles
@onready var board: Board = %Board
@onready var sfx: Sfx = %Sfx
@onready var music: Music = %Music
@onready var haptics: Haptics = %Haptics
@onready var hud: Hud = %Hud
@onready var home: HomeScreen = %HomeScreen
@onready var win_dialog: WinDialog = %WinDialog
@onready var settings_panel: SettingsPanel = %SettingsPanel
@onready var unlocks: UnlockGate = %Unlocks
@onready var confirm_dialog: ConfirmDialog = %ConfirmDialog
@onready var toast: Toast = %Toast
@onready var gate: StoreGate = %Gate
@onready var gate_screen: GateScreen = %GateScreen
@onready var margin: MarginContainer = %Margin
@onready var background: SeaBackground = $Background


func _ready() -> void:
	# dev only: `godot -- --autoplay` lets the AI play both sides
	match_ctl.autoplay = OS.is_debug_build() and "--autoplay" in OS.get_cmdline_user_args()
	board.wave_time = MatchController.WAVE_S
	board.num_font = FONT_NUM

	board.cell_tapped.connect(func(i: int) -> void:
		if tutorial.active:
			tutorial.on_tap(i)
		elif puzzles.active:
			puzzles.on_tap(i)
		else:
			match_ctl.try_play(i))
	match_ctl.changed.connect(_refresh_hud)
	flow.message.connect(_toast)
	puzzles.message.connect(_toast)
	hud.home_pressed.connect(flow.show_home)
	hud.mute_pressed.connect(func() -> void: Settings.set_value("muted", not Settings.muted))
	hud.settings_pressed.connect(_open_settings)
	hud.undo_pressed.connect(func() -> void:
		if match_ctl.undo():
			win_dialog.hide())
	hud.restart_pressed.connect(func() -> void:
		flow.new_game(Settings.mode)
		_toast(tr("NEW_ROUND")))
	home.settings_pressed.connect(_open_settings)
	settings_panel.replay_tutorial.connect(func() -> void:
		settings_panel.hide()
		flow.start_tutorial())
	settings_panel.level_picked.connect(unlocks.request_level)
	settings_panel.size_picked.connect(func(k: String) -> void:
		# the ladder counts wins vs the AI: a 2-player game picks any size
		unlocks.request_size(k, settings_panel.screen != GameTypes.Screen.GAME_TWO_PLAYER))
	settings_panel.copy_code_requested.connect(flow.copy_game_code)
	settings_panel.paste_code_requested.connect(func() -> void:
		settings_panel.hide()
		flow.paste_game_code())
	Settings.changed.connect(func(key: String) -> void:
		if key == "lang_pref":
			_apply_language()
		_refresh_hud())
	for o: CanvasItem in [win_dialog, settings_panel, home, confirm_dialog]:
		o.visibility_changed.connect(_update_covered)
	get_viewport().size_changed.connect(_apply_safe_area)

	_apply_safe_area()
	_apply_language()
	OctoBaker.bake(self)
	_wire_gate()
	gate.begin()  # launches the game once the player may play (at once outside the TapTap build)


func _notification(what: int) -> void:
	if not is_node_ready():
		return
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			flow.save()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if gate_screen.visible:
				if not gate_screen.close_debug():
					get_tree().quit()
			elif confirm_dialog.visible:
				confirm_dialog.cancel()
			elif settings_panel.visible:
				settings_panel.hide()
			elif win_dialog.visible:
				win_dialog.hide()
			elif not flow.back():
				get_tree().quit()


func _wire_gate() -> void:
	var consent := NativeConsentDialog.new()  # TapTap build: consent as a native Android dialog
	add_child(consent)
	gate_screen.set_native_consent(consent.available())
	consent.unavailable.connect(gate_screen.set_native_consent.bind(false))
	consent.agree_pressed.connect(gate.agree)
	consent.decline_pressed.connect(gate.decline)
	gate.state_changed.connect(gate_screen.show_state)
	gate.state_changed.connect(consent.show_state)
	gate.passed.connect(flow.launch, CONNECT_ONE_SHOT)  # later passes only lift a 防沉迷 block
	gate.quit_requested.connect(get_tree().quit)
	gate_screen.agree_pressed.connect(gate.agree)
	gate_screen.decline_pressed.connect(gate.decline)
	gate_screen.login_pressed.connect(gate.login)
	gate_screen.retry_pressed.connect(gate.retry)
	gate_screen.privacy_pressed.connect(func() -> void: OS.shell_open(StoreGate.PRIVACY_URL))
	gate_screen.debug_requested.connect(func() -> void: gate_screen.show_debug(gate.debug_report()))
	gate_screen.debug_copy_pressed.connect(DisplayServer.clipboard_set)


func _refresh_hud() -> void:
	if match_ctl.session == null:
		return
	var ai_name := tr("TUTOR") if tutorial.active else tr(GameTypes.LEVEL_NAMES[match_ctl.ai_level])
	var lesson := ""
	if tutorial.active and not tutorial.practice:
		lesson = tr("TUT_TURN")
	elif puzzles.active:
		lesson = tr("PZ_TURN")
	var who := hud.show_match(match_ctl, lesson, tutorial.active or puzzles.active, ai_name, puzzles.active)
	board.turn_target = OctoArt.BODY[who]
	board.glow_target = OctoArt.GLOW[who]


func _open_settings() -> void:
	settings_panel.set_game_code(flow.current_game_code())
	var avail := size.y - float(margin.get_theme_constant("margin_top") + margin.get_theme_constant("margin_bottom")) - 160.0
	settings_panel.open(avail, flow.screen())


func _toast(msg: String) -> void:
	toast.show_message(msg, float(margin.get_theme_constant("margin_bottom")))


func _apply_language() -> void:
	theme.default_font = FONT_ZH if Settings.lang == "zh" else FONT_EN
	board.font = theme.default_font
	hud.set_lang(Settings.lang)
	home.set_lang(Settings.lang)
	tutorial.refresh_language()
	puzzles.refresh_language()
	if home.visible:
		flow.refresh_home()


## Board and background stop redrawing while a dialog or the home screen covers them.
func _update_covered() -> void:
	board.frozen = win_dialog.visible or settings_panel.visible or home.visible
	background.frozen = win_dialog.visible or settings_panel.visible


func _apply_safe_area() -> void:
	SafeArea.apply(get_viewport(), [margin])
	SafeArea.apply(get_viewport(), [home.get_node("%Margin")], 0)  # the title banner runs edge to edge
