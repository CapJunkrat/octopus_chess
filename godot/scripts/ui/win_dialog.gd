class_name WinDialog
extends Control
## End-of-game card. The buttons' meaning depends on context (real game vs tutorial practice),
## so Main passes their text in and listens to primary_pressed / secondary_pressed.

signal primary_pressed
signal secondary_pressed

@onready var _icon: OctoIcon = %Icon
@onready var _title: Label = %Title
@onready var _stats: Label = %Stats
@onready var _primary: Button = %PrimaryBtn
@onready var _secondary: Button = %SecondaryBtn


func _ready() -> void:
	_primary.pressed.connect(primary_pressed.emit)
	_secondary.pressed.connect(secondary_pressed.emit)


## `pose` is the octopus shown: "win" for the winner, "sad" when the player lost to the AI.
func open(player: int, title: String, stats: String, primary_text: String, secondary_text: String, pose := "win") -> void:
	_icon.player = player
	_icon.pose = pose
	_title.text = title
	_stats.text = stats
	_primary.text = primary_text
	_primary.theme_type_variation = "Primary" if player == 0 else "PrimaryBlue"
	_secondary.text = secondary_text
	show()
