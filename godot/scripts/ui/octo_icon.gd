@tool
class_name OctoIcon
extends Control
## A single octopus icon (vector), optionally bobbing.

@export_range(0, 1) var player := 0:
	set(v):
		player = v
		queue_redraw()
@export var nervous := false:
	set(v):
		nervous = v
		queue_redraw()
@export var bob := false

var _t := 0.0


func _init(p := 0, px := 52.0) -> void:
	player = p
	custom_minimum_size = Vector2(px, px)
	mouse_filter = MOUSE_FILTER_IGNORE
	size_flags_vertical = SIZE_SHRINK_CENTER


func _process(delta: float) -> void:
	if bob:
		_t += delta
		queue_redraw()


func _draw() -> void:
	var s := minf(size.x, size.y) / 100.0
	var off := Vector2.ZERO
	if bob:
		off.y = -sin(_t * TAU / 1.6) * s * 4.0
	draw_set_transform((size - Vector2(100, 100) * s) * 0.5 + off, 0.0, Vector2(s, s))
	OctoArt.draw_octopus(self, OctoArt.BODY[player], OctoArt.DARK[player], nervous)
