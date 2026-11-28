@tool
class_name MiniGrid
extends Control
## Tiny 3x3 diagram with one highlighted cell (corner / edge / middle) for the tutorial chips.

@export_range(0, 8) var lit := 0:
	set(v):
		lit = v
		queue_redraw()

var _on := StyleBoxFlat.new()
var _off := StyleBoxFlat.new()


func _init(p_lit := 0) -> void:
	lit = p_lit
	custom_minimum_size = Vector2(40, 40)
	mouse_filter = MOUSE_FILTER_IGNORE
	size_flags_horizontal = SIZE_SHRINK_CENTER
	_on.bg_color = OctoArt.RED
	_off.bg_color = Color(OctoArt.FRAME_D, 0.16)
	_on.set_corner_radius_all(3)
	_off.set_corner_radius_all(3)


func _draw() -> void:
	var s := 12.0
	var g := 2.0
	var o := (size - Vector2(3, 3) * s - Vector2(2, 2) * g) * 0.5
	for k in 9:
		draw_style_box(_on if k == lit else _off, Rect2(o + Vector2(k % 3, k / 3) * (s + g), Vector2(s, s)))
