class_name SettingsPanel
extends Control
## Settings sheet. Edits Settings directly (Main reacts to Settings.changed); every choice
## applies at once, board size and first move from the next game. Each segmented button
## carries its value in metadata "key".

signal replay_tutorial
signal copy_code_requested
signal paste_code_requested

@onready var _scroll: ScrollContainer = %Scroll
@onready var _content: VBoxContainer = %Content
@onready var _rules: RichTextLabel = %RulesText
@onready var _volume: HSlider = %VolumeSlider
@onready var _sfx_volume: HSlider = %SfxSlider
@onready var _code: Label = %CodePreview


func _ready() -> void:
	_bind(%LevelSeg, func(k: String) -> void: Settings.set_value("level", GameTypes.level_from_key(k)))
	_bind(%OrderSeg, func(k: String) -> void: Settings.set_value("turn_order", GameTypes.turn_order_from_key(k)))
	_bind(%SizeSeg, func(k: String) -> void: Settings.set_value("board_size", k))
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
	_rules.text = tr("RULES")
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_rules.text = tr("RULES")
		%VersionLabel.text = tr("VERSION_LABEL").format([AppFlow.app_version()])


## Opens the sheet; `avail_h` is the height it may use before it scrolls.
func open(avail_h: float) -> void:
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


func _bind(seg: Node, pick: Callable) -> void:
	for b: Button in seg.get_children():
		b.pressed.connect(func() -> void: pick.call(b.get_meta("key")))


func _sync(seg: Node, key: String) -> void:
	for b: Button in seg.get_children():
		b.set_pressed_no_signal(b.get_meta("key") == key)
