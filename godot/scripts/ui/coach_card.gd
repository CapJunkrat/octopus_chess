class_name CoachCard
extends PanelContainer
## Tutorial card under the board: title, optional 2/3/4 chips, body text, step dots, Skip / Next.

signal next_pressed
signal skip_pressed

@onready var _title: Label = %Title
@onready var _chips: Control = %Chips
@onready var _body: RichTextLabel = %Body
@onready var _dots: StepDots = %Dots
@onready var _next: Button = %NextBtn


func _ready() -> void:
	_next.pressed.connect(next_pressed.emit)
	%SkipBtn.pressed.connect(skip_pressed.emit)


func show_step(title: String, body: String, show_chips: bool, current: int, count: int, next_text: String, next_visible: bool) -> void:
	_title.text = title
	_body.text = body
	_chips.visible = show_chips
	_dots.count = count
	_dots.current = current
	_next.text = next_text
	_next.visible = next_visible


func set_body(text: String) -> void:
	_body.text = text
