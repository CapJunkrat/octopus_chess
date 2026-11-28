class_name Toast
extends PanelContainer
## Short message near the bottom of the screen that fades out.

@onready var _text: Label = %Text

var _tween: Tween


func show_message(msg: String, bottom_margin: float) -> void:
	_text.text = msg
	reset_size()
	var parent_size := get_parent_area_size()
	position = Vector2((parent_size.x - size.x) * 0.5, parent_size.y - size.y - bottom_margin - 40.0)
	if _tween:
		_tween.kill()
	modulate.a = 1.0
	show()
	_tween = create_tween()
	_tween.tween_interval(1.6)
	_tween.tween_property(self, "modulate:a", 0.0, 0.25)
	_tween.tween_callback(hide)
