class_name SettingsPanel
extends Control
## Settings sheet. Edits Settings directly (Main reacts to Settings.changed); every choice
## applies at once, board size and first move from the next game. Each segmented button
## carries its value in metadata "key". AI level and board size are only requested
## (level_picked / size_picked): UnlockGate may ask the player first.
## It shows only the options that apply to the screen it is opened from (open()):
##   home          game options (they apply to the next game); no game code / replay tutorial
##   game vs AI    everything
##   2 players     no AI level / first move (there is no AI)
##   tutorial      no game options, game code or replay (they don't apply to the lessons)
##   puzzles       no game options or game code; replay tutorial
## Sound, language, close and version are always there.

signal replay_tutorial
signal level_picked(level: int)
signal size_picked(key: String)
signal copy_code_requested
signal paste_code_requested

@onready var _scroll: ScrollContainer = %Scroll
@onready var _content: VBoxContainer = %Content
@onready var _volume: HSlider = %VolumeSlider
@onready var _sfx_volume: HSlider = %SfxSlider
@onready var _code: Label = %CodePreview
## Rows that need an AI, game options, and the game code section.
@onready var _ai_rows: Array[Control] = [%DifficultyField, %TurnOrderField]
@onready var _game_rows: Array[Control] = [%GroupGame, %BoardSizeField, %Note, %GameDivider]
@onready var _code_rows: Array[Control] = [%GameCode, %CodePreview, %CodeNote, %CodeButtons, %CodeDivider]

## The screen the sheet was last opened from.
var screen := GameTypes.Screen.HOME


func _ready() -> void:
	_bind(%LevelSeg, func(k: String) -> void: level_picked.emit(GameTypes.level_from_key(k)))
	_bind(%OrderSeg, func(k: String) -> void: Settings.set_value("turn_order", GameTypes.turn_order_from_key(k)))
	_bind(%SizeSeg, func(k: String) -> void: size_picked.emit(k))
	_bind(%MusicSeg, func(k: String) -> void: Settings.set_value("music_on", k == "on"))
	_bind(%VibrationSeg, func(k: String) -> void: Settings.set_value("vibration", k == "on"))
	_bind(%LangSeg, func(k: String) -> void: Settings.set_value("lang_pref", k))
	# live while dragging, saved once when the drag ends
	_volume.value_changed.connect(func(v: float) -> void:
		Settings.music_volume = v
		Settings.changed.emit("music_volume"))
	_volume.drag_ended.connect(func(_changed: bool) -> void: Settings.save_file())
	_sfx_volume.value_changed.connect(func(v: float) -> void:
		Settings.sfx_volume = v
		Settings.changed.emit("sfx_volume"))
	_sfx_volume.drag_ended.connect(func(_changed: bool) -> void: Settings.save_file())
	%CopyCodeBtn.pressed.connect(copy_code_requested.emit)
	%PasteCodeBtn.pressed.connect(paste_code_requested.emit)
	%VersionLabel.text = tr("VERSION_LABEL").format([AppFlow.app_version()])
	%ReplayBtn.pressed.connect(replay_tutorial.emit)
	%CloseBtn.pressed.connect(hide)
	Settings.changed.connect(func(_k: String) -> void: refresh())
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		%VersionLabel.text = tr("VERSION_LABEL").format([AppFlow.app_version()])


## Opens the sheet over `p_screen`; `avail_h` is the height it may use before it scrolls.
func open(avail_h: float, p_screen := GameTypes.Screen.HOME) -> void:
	screen = p_screen
	var in_game := screen in [GameTypes.Screen.GAME_VS_AI, GameTypes.Screen.GAME_TWO_PLAYER]
	for c in _ai_rows:
		c.visible = screen in [GameTypes.Screen.HOME, GameTypes.Screen.GAME_VS_AI]
	for c in _game_rows:
		c.visible = screen in [GameTypes.Screen.HOME, GameTypes.Screen.GAME_VS_AI, GameTypes.Screen.GAME_TWO_PLAYER]
	for c in _code_rows:
		c.visible = in_game
	%ReplayBtn.visible = in_game or screen == GameTypes.Screen.PUZZLES
	%Note.text = {GameTypes.Screen.HOME: "NOTE_HOME", GameTypes.Screen.GAME_VS_AI: "NEXT_GAME_NOTE"}.get(screen, "NOTE_TWO_PLAYER")
	refresh()
	_scroll.scroll_vertical = 0
	_scroll.custom_minimum_size.y = avail_h
	show()
	await get_tree().process_frame
	_scroll.custom_minimum_size.y = minf(_content.get_combined_minimum_size().y, avail_h)


## Shows the current Settings values.
func refresh() -> void:
	_sync(%LevelSeg, GameTypes.level_key(Settings.level))
	_sync(%OrderSeg, GameTypes.turn_order_key(Settings.turn_order))
	_sync(%SizeSeg, Settings.board_size)
	_sync(%MusicSeg, "on" if Settings.music_on else "off")
	_sync(%VibrationSeg, "on" if Settings.vibration else "off")
	_sync(%LangSeg, Settings.lang_pref)
	_volume.set_value_no_signal(Settings.music_volume)
	_volume.editable = Settings.music_on
	_sfx_volume.set_value_no_signal(Settings.sfx_volume)


## Shows the current game code (shortened); empty disables Copy.
func set_game_code(code: String) -> void:
	_code.text = code if code != "" else tr("NO_GAME_CODE")
	%CopyCodeBtn.disabled = code == ""


## The segments show the stored value again after every pick: a pick that is still being
## asked about (or was declined) must not look chosen.
func _bind(seg: Node, pick: Callable) -> void:
	for b: Button in seg.get_children():
		b.pressed.connect(func() -> void:
			pick.call(b.get_meta("key"))
			refresh())


func _sync(seg: Node, key: String) -> void:
	for b: Button in seg.get_children():
		b.set_pressed_no_signal(b.get_meta("key") == key)
