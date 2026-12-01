class_name CoachCard
extends PanelContainer
## Tutorial caption above the board: step progress and Skip, a picture of the lesson's idea
## (TutPictogram) and a few words. No Next button: the tutorial moves on by itself.

signal skip_pressed

@onready var _pic: TutPictogram = %Pic
@onready var _caption: RichTextLabel = %Caption
@onready var _dots: StepDots = %Dots


func _ready() -> void:
	%SkipBtn.pressed.connect(skip_pressed.emit)


## `pic` is a TutPictogram kind, `data` its numbers; `caption` may use [color] tags.
func show_step(pic: String, data: Dictionary, caption: String, current: int, count: int) -> void:
	_pic.show_kind(pic, data)
	set_caption(caption)
	_dots.count = count
	_dots.current = current
	_dots.fill = 0.0


func set_caption(caption: String) -> void:
	_caption.text = "[center]%s[/center]" % caption


func set_data(data: Dictionary) -> void:
	_pic.set_data(data)


## The lesson is done: a tick on the picture.
func check() -> void:
	_pic.check()


## How far the current step's progress segment is filled (0..1) while the next step is coming.
func set_fill(u: float) -> void:
	_dots.fill = u
