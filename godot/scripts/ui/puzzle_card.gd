class_name PuzzleCard
extends PanelContainer
## Puzzle caption above the board: chapter tabs (Advanced / Master), Restart (only on levels with
## more than one move), level number and progress (tap a reached level to play it), the goal
## picture, the level title, its goal and a tip after a miss. A view: PuzzleMode fills it in.

signal chapter_pressed(chapter: int)
signal level_pressed(index: int)
signal restart_pressed

const GOLD := Color("#E09A12")

@onready var _tabs: Array[Button] = [%AdvTab, %MasterTab]
@onready var _restart: Button = %RestartBtn
@onready var _chip: PanelContainer = %LvlChip
@onready var _lvl: Label = %Lvl
@onready var _dots: StepDots = %Dots
@onready var _pic: TutPictogram = %Pic
@onready var _title: Label = %Title
@onready var _goal: RichTextLabel = %Goal
@onready var _tip: Label = %Tip
@onready var _content: Control = %Content

var _chip_sb := StyleBoxFlat.new()


func _ready() -> void:
	for c in _tabs.size():
		_tabs[c].pressed.connect(func() -> void: chapter_pressed.emit(c))
	_dots.picked.connect(level_pressed.emit)
	_restart.pressed.connect(restart_pressed.emit)
	_restart.icon = Art.tex("icon_restart")
	_chip_sb.set_corner_radius_all(10)
	_chip_sb.set_content_margin_all(8)
	_chip_sb.content_margin_left = 14
	_chip_sb.content_margin_right = 14
	_chip.add_theme_stylebox_override("panel", _chip_sb)


## Level `index` of `count` in `chapter`; `pick_upto` = last level that may be tapped.
func show_level(chapter: int, index: int, count: int, solved: Array[int], pick_upto: int,
		pic: String, data: Dictionary, title: String, goal: String, multi_move: bool) -> void:
	set_chapter(chapter)
	_chip_sb.bg_color = GOLD if chapter == 1 else OctoArt.FRAME
	_lvl.text = "%d/%d" % [index + 1, count]
	_dots.count = count
	_dots.current = index
	_dots.fill = 0.0
	set_solved(solved, pick_upto)
	_pic.show_kind(pic, data)
	set_texts(title, goal)
	_tip.hide()
	_restart.visible = multi_move
	_restart.disabled = true


func set_chapter(chapter: int) -> void:
	for c in _tabs.size():
		_tabs[c].set_pressed_no_signal(c == chapter)


func set_solved(solved: Array[int], pick_upto: int) -> void:
	_dots.solved = solved
	_dots.pick_upto = pick_upto


func set_texts(title: String, goal: String) -> void:
	_title.text = title
	_goal.text = "[center]%s[/center]" % goal


func set_data(data: Dictionary) -> void:
	_pic.set_data(data)


func set_restart_enabled(on: bool) -> void:
	_restart.disabled = not on


func set_fill(u: float) -> void:
	_dots.fill = u


## The level is solved: a tick on the picture.
func check() -> void:
	_pic.check()


func show_tip(text: String) -> void:
	_tip.text = text
	_tip.show()


func tip_visible() -> bool:
	return _tip.visible


## A wrong answer: the caption shakes.
func shake() -> void:
	var x0 := _content.position.x
	var tw := create_tween()
	for dx in [-12.0, 12.0, -8.0, 6.0, 0.0]:
		tw.tween_property(_content, "position:x", x0 + dx, 0.06)
