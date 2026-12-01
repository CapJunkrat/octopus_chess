@tool
class_name StepDots
extends Control
## Step progress: one segment per step across the full width. Done steps are dark, the current
## one is tinted and fills up (`fill` 0..1) while the next step is on its way.
## Puzzles: `solved` segments are green, and segments up to `pick_upto` can be tapped (picked).

signal picked(index: int)

@export var count := 6:
	set(v):
		count = v
		queue_redraw()
@export var current := 0:
	set(v):
		current = v
		queue_redraw()
@export_range(0.0, 1.0) var fill := 0.0:
	set(v):
		fill = v
		queue_redraw()

const H := 14.0
const GAP := 10.0

## Steps shown as solved (green), by index.
var solved: Array[int] = []:
	set(v):
		solved = v
		queue_redraw()
## Segments 0..pick_upto can be tapped; -1 = none.
var pick_upto := -1:
	set(v):
		pick_upto = v
		mouse_filter = MOUSE_FILTER_STOP if v >= 0 else MOUSE_FILTER_IGNORE

var _on := StyleBoxFlat.new()
var _ok := StyleBoxFlat.new()
var _cur := StyleBoxFlat.new()
var _off := StyleBoxFlat.new()


func _init() -> void:
	custom_minimum_size = Vector2(150, H + 6.0)
	mouse_filter = MOUSE_FILTER_IGNORE
	size_flags_vertical = SIZE_SHRINK_CENTER
	_on.bg_color = OctoArt.FRAME_D
	_cur.bg_color = Color(OctoArt.FRAME_D, 0.32)
	_cur.border_color = OctoArt.PAPER
	_cur.set_border_width_all(2)
	_cur.set_expand_margin_all(2)
	_off.bg_color = Color(OctoArt.FRAME_D, 0.16)
	_ok.bg_color = TutPictogram.OK
	for sb in [_on, _cur, _off, _ok]:
		sb.set_corner_radius_all(int(H * 0.5))


func _draw() -> void:
	if count <= 0:
		return
	var w := (size.x - GAP * (count - 1)) / count
	var y := (size.y - H) * 0.5
	for k in count:
		var r := Rect2(k * (w + GAP), y, w, H)
		if k == current:
			draw_style_box(_cur, r)
			if k in solved:
				draw_style_box(_ok, r.grow(-3.0))
			elif fill > 0.0:
				draw_style_box(_on, Rect2(r.position, Vector2(maxf(H, w * fill), H)))
		elif k in solved:
			draw_style_box(_ok, r)
		elif k < current:
			draw_style_box(_on, r)
		else:
			draw_style_box(_off, r)


func _gui_input(event: InputEvent) -> void:
	if pick_upto < 0 or not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var k := int(event.position.x / (size.x + GAP) * count)
	if k >= 0 and k <= pick_upto and k < count:
		picked.emit(k)
		accept_event()
