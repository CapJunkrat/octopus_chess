@tool
class_name ScoreBar
extends Control
## Red vs blue octopus-count bar. Set `ratio` (red share, 0..1); it eases towards it.

@export_range(0.0, 1.0) var ratio := 0.5

var _shown := 0.5
var _blue := StyleBoxFlat.new()
var _red := StyleBoxFlat.new()
var _outline := StyleBoxFlat.new()


func _init() -> void:
	custom_minimum_size = Vector2(0, 32)
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_SHRINK_CENTER
	mouse_filter = MOUSE_FILTER_IGNORE
	_blue.bg_color = OctoArt.BLUE
	_red.bg_color = OctoArt.RED
	_outline.draw_center = false
	_outline.set_border_width_all(4)
	_outline.border_color = OctoArt.FRAME_D
	_outline.anti_aliasing = true


func _process(delta: float) -> void:
	if absf(_shown - ratio) > 0.001:
		_shown = lerpf(_shown, ratio, minf(1.0, delta * 12.0))
		queue_redraw()


func _draw() -> void:
	var rad := int(size.y * 0.5)
	_blue.set_corner_radius_all(rad)
	_red.corner_radius_top_left = rad
	_red.corner_radius_bottom_left = rad
	_outline.set_corner_radius_all(rad)
	draw_style_box(_blue, Rect2(Vector2.ZERO, size))
	var w := size.x * _shown
	if w > 1.0:
		draw_style_box(_red, Rect2(0, 0, w, size.y))
		if w < size.x - 1.0:
			draw_line(Vector2(w, 3), Vector2(w, size.y - 3), OctoArt.PAPER, 4.0)
	draw_style_box(_outline, Rect2(Vector2.ZERO, size))
