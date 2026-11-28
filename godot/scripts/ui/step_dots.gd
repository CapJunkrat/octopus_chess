@tool
class_name StepDots
extends Control
## Step progress dots: the current step is a wider pill.

@export var count := 7:
	set(v):
		count = v
		queue_redraw()
@export var current := 0:
	set(v):
		current = v
		queue_redraw()

var _on := StyleBoxFlat.new()
var _off := StyleBoxFlat.new()


func _init() -> void:
	custom_minimum_size = Vector2(150, 20)
	mouse_filter = MOUSE_FILTER_IGNORE
	size_flags_vertical = SIZE_SHRINK_CENTER
	_on.bg_color = OctoArt.FRAME_D
	_off.bg_color = Color(OctoArt.FRAME_D, 0.2)
	_on.set_corner_radius_all(6)
	_off.set_corner_radius_all(6)


func _draw() -> void:
	var x := 0.0
	var y := size.y * 0.5
	for k in count:
		var w := 32.0 if k == current else 12.0
		draw_style_box(_on if k == current else _off, Rect2(x, y - 6.0, w, 12.0))
		x += w + 8.0
