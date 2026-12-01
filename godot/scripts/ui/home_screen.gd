class_name HomeScreen
extends Control
## Start screen: continue the saved game, start a game vs the AI or for 2 players,
## the tutorial, the puzzles and settings. Main fills in the summaries and listens to the signals.

signal continue_pressed
signal ai_pressed
signal pvp_pressed
signal tutorial_pressed
signal puzzles_pressed
signal settings_pressed

@onready var _continue: Control = %ContinueEntry
@onready var _continue_sub: Label = %ContinueSub
@onready var _ai_sub: Label = %AiSub
@onready var _pvp_sub: Label = %PvpSub


func _ready() -> void:
	%ContinueBtn.pressed.connect(continue_pressed.emit)
	%AiBtn.pressed.connect(ai_pressed.emit)
	%PvpBtn.pressed.connect(pvp_pressed.emit)
	%TutorialBtn.pressed.connect(tutorial_pressed.emit)
	%PuzzlesBtn.pressed.connect(puzzles_pressed.emit)
	%SettingsBtn.pressed.connect(settings_pressed.emit)


## The English title is longer, so it is set a little smaller.
func set_lang(lang: String) -> void:
	%Title.add_theme_font_size_override("font_size", 112 if lang == "zh" else 92)


## continue_text = "" hides Continue (no saved game).
func set_summaries(continue_text: String, ai_text: String, pvp_text: String) -> void:
	_continue.visible = continue_text != ""
	_continue_sub.text = continue_text
	_ai_sub.text = ai_text
	_pvp_sub.text = pvp_text
