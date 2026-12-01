@tool
class_name TutPictogram
extends Control
## The picture at the top of the tutorial caption, one per lesson (see web_demo/tutorial_v2.html):
##   grid     a mini 3x3 board, the lesson's cell lit with arrows to its neighbours (data.target)
##   capture  a red octopus flies into a blue one, which turns red
##   win      blue octopus ×N -> trophy (data.blue, live during the chain)
##   score    red : blue with a marker under whoever moves (data.red, data.blue, data.cur, data.thinking)
## Puzzle goals (PuzzleCard):
##   win_steps  like win, plus numbered step pills (data.steps, data.step)
##   take       red => blue with "got/need" (data.got, data.need)
##   safe       blue => a red octopus behind a shield
## check() adds a green tick when the lesson is done. A view: it only draws what it is given.

const FONT_NUM := preload("res://ui/fonts/font_num.tres")
const HEIGHT := 124.0
## Drawing size of each kind in its own units (the picture is scaled to HEIGHT).
const UNITS := {"grid": Vector2(70, 70), "capture": Vector2(172, 48), "win": Vector2(148, 48), "score": Vector2(170, 52),
	"win_steps": Vector2(148, 62), "take": Vector2(150, 48), "safe": Vector2(120, 48)}
const FAT_ARROW := [Vector2(0, 7), Vector2(12, 7), Vector2(12, 0), Vector2(26, 14), Vector2(12, 28), Vector2(12, 21), Vector2(0, 21)]
const OK := Color("#2E9E6B")

@export_enum("grid", "capture", "win", "score", "win_steps", "take", "safe") var kind := "grid":
	set(v):
		kind = v
		_resize()
var data := {}

var _time := 0.0
var _check_t0 := -1.0
var _frame := StyleBoxFlat.new()
var _tile := StyleBoxFlat.new()


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size_flags_horizontal = SIZE_SHRINK_CENTER
	_frame.bg_color = OctoArt.FRAME
	_frame.set_corner_radius_all(12)
	_tile.set_corner_radius_all(5)
	_resize()


func show_kind(p_kind: String, p_data: Dictionary) -> void:
	data = p_data
	_check_t0 = -1.0
	kind = p_kind
	queue_redraw()


func set_data(p_data: Dictionary) -> void:
	data = p_data
	queue_redraw()


func check() -> void:
	_check_t0 = _time


func _process(delta: float) -> void:
	_time += delta
	if is_visible_in_tree():
		queue_redraw()


func _resize() -> void:
	var u: Vector2 = UNITS[kind]
	custom_minimum_size = Vector2(u.x * HEIGHT / u.y, HEIGHT)
	update_minimum_size()


func _k() -> float:
	return size.y / UNITS[kind].y


## Unit space -> control pixels (the picture is centred).
func _m() -> Transform2D:
	var k := _k()
	var w: float = UNITS[kind].x * k
	return Transform2D(0.0, Vector2(k, k), 0.0, Vector2((size.x - w) * 0.5, 0.0))


func _draw() -> void:
	var m := _m()
	draw_set_transform_matrix(m)
	match kind:
		"grid":
			_grid(m, int(data.get("target", 0)))
		"capture":
			_capture(m)
		"win":
			_win(m, int(data.get("blue", 0)))
		"score":
			_score(m)
		"win_steps":
			_win(m, int(data.get("blue", 0)))
			_steps(m, int(data.get("steps", 2)), int(data.get("step", 0)))
		"take":
			_take(m, int(data.get("got", 0)), int(data.get("need", 1)))
		"safe":
			_safe(m)
	if _check_t0 >= 0.0:
		_tick(m)
	draw_set_transform_matrix(Transform2D())


func _octo(m: Transform2D, p: int, pos: Vector2, s: float) -> void:
	OctoArt.draw_pose(self, m, Rect2(pos, Vector2(s, s)), p, "idle")
	draw_set_transform_matrix(m)


## Number / text in unit coordinates, drawn unscaled so it stays sharp.
func _text(m: Transform2D, pos: Vector2, fs: float, text: String, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_set_transform_matrix(Transform2D())
	var k := _k()
	var px := m * pos
	var f := int(fs * k)
	var w := FONT_NUM.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		px.x -= w * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		px.x -= w
	draw_string(FONT_NUM, px, text, HORIZONTAL_ALIGNMENT_LEFT, -1, f, col)
	draw_set_transform_matrix(m)


func _fat_arrow(at: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for p in FAT_ARROW:
		pts.append(at + p)
	draw_colored_polygon(pts, col)


func _grid(m: Transform2D, target: int) -> void:
	var s := 18.0
	var g := 3.0
	var cc := func(i: int) -> Vector2: return Vector2((i % 3) * (s + g) + s * 0.5, (i / 3) * (s + g) + s * 0.5) + Vector2(5, 5)
	draw_style_box(_frame, Rect2(0, 0, 70, 70))
	var nbs := _neighbours(target)
	for i in 9:
		var r := Rect2(cc.call(i) - Vector2(s, s) * 0.5, Vector2(s, s))
		_tile.bg_color = OctoArt.RED_T if i == target else OctoArt.TILE_HI
		draw_style_box(_tile, r)
		if i in nbs:
			_dashed_rect(r.grow(-1.0), OctoArt.RED_D)
	var c: Vector2 = cc.call(target)
	_octo(m, 0, c - Vector2(8, 8.5), 16.0)
	for j in nbs:
		var d: Vector2 = cc.call(j)
		var dir := (d - c).normalized()
		BoardMarks.solid_arrow(self, c + dir * 9.0, d - dir, 2.6, 5.0, OctoArt.RED_D)


func _capture(m: Transform2D) -> void:
	_octo(m, 0, Vector2(0, 4), 40.0)
	BoardMarks.dashed_arrow(self, Vector2(42, 24), Vector2(58, 24), 3.0, 6.0, OctoArt.INK_SOFT, _time)
	_octo(m, 1, Vector2(60, 4), 40.0)
	_fat_arrow(Vector2(104, 10), OctoArt.RED)
	_octo(m, 0, Vector2(132, 4), 40.0)


func _win(m: Transform2D, blue: int) -> void:
	_octo(m, 1, Vector2(0, 4), 40.0)
	_text(m, Vector2(42, 34), 24.0, "×%d" % blue, OK if blue == 0 else OctoArt.FRAME_D)
	_fat_arrow(Vector2(84, 10), OctoArt.RED)
	TrophyArt.draw(self, m * Transform2D(0.0, Vector2(0.44, 0.44), 0.0, Vector2(108, 2)), 1.0 if blue == 0 else 0.45)
	draw_set_transform_matrix(m)


func _score(m: Transform2D) -> void:
	_octo(m, 0, Vector2(0, 2), 40.0)
	_text(m, Vector2(44, 32), 24.0, str(data.get("red", 0)), OctoArt.FRAME_D)
	_text(m, Vector2(85, 31), 24.0, ":", OctoArt.FRAME_D, HORIZONTAL_ALIGNMENT_CENTER)
	_text(m, Vector2(126, 32), 24.0, str(data.get("blue", 0)), OctoArt.FRAME_D, HORIZONTAL_ALIGNMENT_RIGHT)
	_octo(m, 1, Vector2(130, 2), 40.0)
	if int(data.get("cur", 0)) == 0 and not data.get("thinking", false):
		draw_rect(Rect2(8, 46, 24, 5), OctoArt.FRAME_D)
	else:
		for k in 3:
			var a := 0.2 + 0.8 * (0.5 + 0.5 * sin(_time * TAU - k * 0.9))
			draw_circle(Vector2(142 + k * 8, 48), 2.6, Color(OctoArt.BLUE_D, a), true, -1.0, true)


func _steps(m: Transform2D, steps: int, step: int) -> void:
	var pill := StyleBoxFlat.new()
	pill.set_corner_radius_all(6)
	for k in steps:
		pill.bg_color = OctoArt.FRAME_D if k <= step else Color(OctoArt.FRAME_D, 0.18)
		var r := Rect2(74.0 - steps * 10.0 + k * 20.0, 50, 16, 12)
		draw_style_box(pill, r)
		_text(m, r.get_center() + Vector2(0, 3.5), 9.0, str(k + 1), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)


func _take(m: Transform2D, got: int, need: int) -> void:
	_octo(m, 0, Vector2(0, 4), 40.0)
	_fat_arrow(Vector2(44, 10), OctoArt.RED)
	_octo(m, 1, Vector2(74, 4), 40.0)
	_text(m, Vector2(116, 34), 22.0, "%d/%d" % [got, need], OK if got >= need else OctoArt.FRAME_D)


func _safe(m: Transform2D) -> void:
	_octo(m, 1, Vector2(0, 8), 34.0)
	_fat_arrow(Vector2(38, 10), OctoArt.RED)
	var pts := PackedVector2Array([Vector2(90, 2), Vector2(114, 10)])
	pts.append_array(OctoArt.bezier([Vector2(114, 24), Vector2(114, 36), Vector2(104, 44), Vector2(90, 47)]))
	pts.append_array(OctoArt.bezier([Vector2(90, 47), Vector2(76, 44), Vector2(66, 36), Vector2(66, 24)]))
	pts.append(Vector2(66, 10))
	draw_colored_polygon(pts, Color(OK, 0.16))
	pts.append(pts[0])
	draw_polyline(pts, OK, 2.5, true)
	_octo(m, 0, Vector2(72, 8), 36.0)


## Green tick at the top-right of the picture, popping in.
func _tick(m: Transform2D) -> void:
	var u := clampf((_time - _check_t0) / 0.35, 0.0, 1.0)
	var sc := lerpf(0.0, 1.2, u / 0.7) if u < 0.7 else lerpf(1.2, 1.0, (u - 0.7) / 0.3)
	var unit: Vector2 = UNITS[kind]
	var c := Vector2(unit.x + 4.0, 2.0)
	var r := 11.0 * sc
	draw_circle(c, r + 2.0, OctoArt.PAPER, true, -1.0, true)
	draw_circle(c, r, OK, true, -1.0, true)
	draw_polyline(PackedVector2Array([c + Vector2(-5, 0.5) * sc, c + Vector2(-1.5, 4) * sc, c + Vector2(5, -3.5) * sc]),
		Color.WHITE, 2.6 * sc, true)


func _dashed_rect(r: Rect2, col: Color) -> void:
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for k in 4:
		draw_dashed_line(corners[k], corners[(k + 1) % 4], col, 1.6, 3.0)


static func _neighbours(i: int) -> Array[int]:
	var out: Array[int] = []
	var r := i / 3
	var c := i % 3
	if r > 0:
		out.append(i - 3)
	if r < 2:
		out.append(i + 3)
	if c > 0:
		out.append(i - 1)
	if c < 2:
		out.append(i + 1)
	return out
