class_name SettingsPanel
extends Control
## Settings sheet. AI level and language apply at once; board size and mode are collected
## and sent with apply_requested when the player starts a new game. Each segmented button
## carries its value in metadata "key" (strings, converted to GameTypes enums here).

signal level_picked(level: GameTypes.Level)
signal lang_picked(lang_pref: String)
signal apply_requested(board_size: String, mode: GameTypes.Mode)
signal replay_tutorial

var _size := "6x9"
var _mode := GameTypes.Mode.VS_AI

@onready var _scroll: ScrollContainer = %Scroll
@onready var _content: VBoxContainer = %Content
@onready var _rules: RichTextLabel = %RulesText


func _ready() -> void:
	for b: Button in %LevelSeg.get_children():
		b.pressed.connect(func() -> void: level_picked.emit(GameTypes.level_from_key(b.get_meta("key"))))
	for b: Button in %LangSeg.get_children():
		b.pressed.connect(func() -> void: lang_picked.emit(b.get_meta("key")))
	for b: Button in %SizeSeg.get_children():
		b.pressed.connect(func() -> void:
			_size = b.get_meta("key")
			_sync(%SizeSeg, _size))
	for b: Button in %ModeSeg.get_children():
		b.pressed.connect(func() -> void:
			_mode = GameTypes.mode_from_key(b.get_meta("key"))
			_sync(%ModeSeg, GameTypes.mode_key(_mode)))
	%ApplyBtn.pressed.connect(func() -> void: apply_requested.emit(_size, _mode))
	%ReplayBtn.pressed.connect(replay_tutorial.emit)
	%CloseBtn.pressed.connect(hide)
	_rules.text = tr("RULES")


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_rules.text = tr("RULES")


## Opens the sheet; `avail_h` is the height it may use before it scrolls.
func open(board_size: String, mode: GameTypes.Mode, level: GameTypes.Level, lang_pref: String, avail_h: float) -> void:
	_size = board_size
	_mode = mode
	_sync(%SizeSeg, _size)
	_sync(%ModeSeg, GameTypes.mode_key(_mode))
	sync_instant(level, lang_pref)
	_scroll.scroll_vertical = 0
	_scroll.custom_minimum_size.y = avail_h
	show()
	await get_tree().process_frame
	_scroll.custom_minimum_size.y = minf(_content.get_combined_minimum_size().y, avail_h)


func sync_instant(level: GameTypes.Level, lang_pref: String) -> void:
	_sync(%LevelSeg, GameTypes.level_key(level))
	_sync(%LangSeg, lang_pref)


func _sync(seg: Node, key: String) -> void:
	for b: Button in seg.get_children():
		b.set_pressed_no_signal(b.get_meta("key") == key)
