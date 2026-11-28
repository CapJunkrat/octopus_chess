class_name BoardMarks
extends RefCounted
## Tutorial overlay drawn on the board: the pulsing ring around the cell to tap, the dashed "+1"
## outlines on the cells that will receive octopi, and the "tap here" chip. Board decides where
## (target_cell / dest_cells) and calls these from its _draw().

var _ring := StyleBoxFlat.new()
var _ring_paper := StyleBoxFlat.new()
var _chip := StyleBoxFlat.new()


func _init() -> void:
	for sb in [_ring, _ring_paper]:
		sb.draw_center = false
		sb.anti_aliasing = true
	_ring_paper.border_color = OctoArt.PAPER
	_chip.bg_color = OctoArt.FRAME_D
	_chip.set_corner_radius_all(14)
	_chip.anti_aliasing = true


func ring(ci: CanvasItem, r: Rect2, cell_px: float, time: float) -> void:
	var u := 0.5 + 0.5 * sin(time * TAU)
	var paper_w := maxf(3.0, cell_px * 0.035)
	var spread := paper_w + lerpf(cell_px * 0.035, cell_px * 0.075, u)
	_ring.set_corner_radius_all(int(cell_px * 0.24 + spread))
	_ring.set_border_width_all(int(spread - paper_w))
	_ring.border_color = Color(OctoArt.RED, lerpf(1.0, 0.4, u))
	ci.draw_style_box(_ring, r.grow(spread))
	_ring_paper.set_corner_radius_all(int(cell_px * 0.24 + paper_w))
	_ring_paper.set_border_width_all(int(paper_w))
	ci.draw_style_box(_ring_paper, r.grow(paper_w))


func dest(ci: CanvasItem, r: Rect2, cell_px: float, num_font: Font) -> void:
	var q := r.grow(-cell_px * 0.07)
	var col := Color(OctoArt.RED_D, 0.75)
	var w := maxf(3.0, cell_px * 0.03)
	var dash := cell_px * 0.08
	ci.draw_dashed_line(q.position, Vector2(q.end.x, q.position.y), col, w, dash)
	ci.draw_dashed_line(Vector2(q.end.x, q.position.y), q.end, col, w, dash)
	ci.draw_dashed_line(q.end, Vector2(q.position.x, q.end.y), col, w, dash)
	ci.draw_dashed_line(Vector2(q.position.x, q.end.y), q.position, col, w, dash)
	centered_text(ci, num_font, "+1", r.position + Vector2(cell_px * 0.8, cell_px * 0.84), int(cell_px * 0.22), OctoArt.RED_D)


## "Tap here" chip bobbing above cell rect r.
func chip(ci: CanvasItem, r: Rect2, cell_px: float, time: float, font: Font, label: String) -> void:
	var fs := 26
	var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var size_c := Vector2(tw + 28.0, fs + 18.0)
	var bob := -absf(sin(time * PI / 0.8)) * 8.0
	var pos := Vector2(r.get_center().x - size_c.x * 0.5, r.position.y - cell_px * 0.1 - 14.0 - size_c.y + bob)
	ci.draw_style_box(_chip, Rect2(pos, size_c))
	var tip := Vector2(r.get_center().x, pos.y + size_c.y + 12.0)
	ci.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-12, -13), tip + Vector2(12, -13)]), OctoArt.FRAME_D)
	ci.draw_string(font, pos + Vector2(14.0, size_c.y * 0.5 + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, OctoArt.PAPER)


## Text centred on c (vertically by cap height).
static func centered_text(ci: CanvasItem, font: Font, text: String, c: Vector2, fs: int, col: Color) -> void:
	if font == null:
		return
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(font, c + Vector2(-w * 0.5, fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
