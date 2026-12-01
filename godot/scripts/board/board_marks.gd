class_name BoardMarks
extends RefCounted
## Tutorial overlay drawn on the board, all pictures and no words: the pulsing ring around the
## cell to tap, a tapping hand on it, arrows to the cells its octopi will fly to (each with a
## ghost octopus), and capacity slots at the bottom of every cell (one dot per octopus it holds,
## the last slot a burst star). Board decides where and calls these from its _draw().

## The hand presses down once per HAND_PERIOD seconds.
const HAND_PERIOD := 1.3
const NUDGE_S := 0.45
## Hand drawing in its own units (fingertip at TIP); see web_demo/tutorial_v2.html.
const HAND_W := 66.0
const TIP := Vector2(18, 2)
## [x, y, w, h] rounded bars: index finger, three curled fingers, palm.
const HAND_BARS := [[11, 2, 14, 38], [23, 22, 12, 22], [33, 25, 11, 20], [42, 29, 10, 17], [11, 32, 41, 30]]
const HAND_OUTLINE := 3.5

var _ring := StyleBoxFlat.new()
var _ring_paper := StyleBoxFlat.new()
var _bars_fill: Array[StyleBoxFlat] = []
var _bars_line: Array[StyleBoxFlat] = []
var _thumb := OctoArt.ellipse(Vector2(10, 44), 7.0, 12.0, deg_to_rad(-28.0))
var _thumb_line := OctoArt.ellipse(Vector2(10, 44), 7.0 + HAND_OUTLINE, 12.0 + HAND_OUTLINE, deg_to_rad(-28.0))
var _star := star(Vector2.ZERO, 1.0, 0.48, 8)
var _nudge_t0 := -10.0


func _init() -> void:
	for sb in [_ring, _ring_paper]:
		sb.draw_center = false
		sb.anti_aliasing = true
	_ring_paper.border_color = OctoArt.PAPER
	for b in HAND_BARS:
		var r := minf(b[2], b[3]) * 0.5
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color.WHITE
		fill.set_corner_radius_all(int(r))
		var line := StyleBoxFlat.new()
		line.bg_color = OctoArt.FRAME_D
		line.set_corner_radius_all(int(r + HAND_OUTLINE))
		_bars_fill.append(fill)
		_bars_line.append(line)


## Pulsing ring around the cell to tap.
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


## Capacity slots along the bottom of a cell: k-1 dots, then the burst star. Dots fill with the
## owner's colour; the star throbs when one more octopus bursts the cell.
func slots(ci: CanvasItem, r: Rect2, cell_px: float, o: int, cnt: int, k: int, time: float) -> void:
	var dot := cell_px * 0.048
	var star_r := cell_px * 0.085
	var gap := cell_px * 0.035
	var w := (k - 1) * (dot * 2.0 + gap) + star_r * 2.0
	var y := r.end.y - cell_px * 0.14
	var x := r.get_center().x - w * 0.5
	var empty := Color(OctoArt.FRAME_D, 0.12)
	var rim := Color(OctoArt.FRAME_D, 0.28)
	for n in k - 1:
		var c := Vector2(x + dot, y)
		if o >= 0 and n < cnt:
			ci.draw_circle(c, dot, OctoArt.BODY[o], true, -1.0, true)
			ci.draw_circle(c, dot, OctoArt.DARK[o], false, 1.5, true)
		else:
			ci.draw_circle(c, dot, empty, true, -1.0, true)
			ci.draw_circle(c, dot, rim, false, 1.5, true)
		x += dot * 2.0 + gap
	var hot := o >= 0 and cnt == k - 1
	var sc := star_r
	var rot := 0.0
	if hot:
		var u := 0.5 + 0.5 * sin(time * TAU / 1.0)
		sc *= lerpf(0.9, 1.2, u)
		rot = lerpf(0.0, 0.2, u)
	var pts := PackedVector2Array()
	var c := Vector2(x + star_r, y)
	for p in _star:
		pts.append(c + p.rotated(rot) * sc)
	ci.draw_colored_polygon(pts, Color(OctoArt.BODY[o], 0.45) if hot else Color(OctoArt.FRAME_D, 0.06))
	pts.append(pts[0])
	ci.draw_polyline(pts, OctoArt.DARK[o] if hot else rim, maxf(1.5, cell_px * 0.016), true)


## Flowing dashed arrows from cell centre `from` to each centre in `to`, with a ghost octopus
## near each end: where the octopi of this burst will land. m = the board's current transform.
func arrows(ci: CanvasItem, m: Transform2D, from: Vector2, to: Array[Vector2], cell_px: float, time: float) -> void:
	ci.draw_set_transform_matrix(m)
	var w := maxf(3.0, cell_px * 0.045)
	for b in to:
		var d := (b - from).normalized()
		var a := from + d * cell_px * 0.36
		var e := b - d * cell_px * 0.14
		dashed_arrow(ci, a, e, w, cell_px * 0.13, OctoArt.RED_D, time)
		# ghost octopus beside the arrow head
		var side := Vector2(d.y, -d.x).abs() * Vector2(1, -1) * cell_px * 0.22
		var gs := cell_px * 0.34
		var gc := b + d * cell_px * 0.06 + side + Vector2(0, -gs * 0.06 * sin(time * TAU / HAND_PERIOD))
		ghost(ci, m, Rect2(gc - Vector2(gs, gs) * 0.5, Vector2(gs, gs)), 0, 0.6)


## Tapping hand with its fingertip on `tip`, plus a ripple each time it presses.
func hand(ci: CanvasItem, tip: Vector2, cell_px: float, time: float) -> void:
	tip += Vector2(cell_px * 0.12, cell_px * 0.02)  # just off centre, so the octopus stays visible
	var u := fmod(time, HAND_PERIOD) / HAND_PERIOD
	# ripple when the finger lands
	if u > 0.46:
		var ru := (u - 0.46) / 0.54
		var rr := cell_px * 0.25 * lerpf(0.3, 1.5, ru)
		ci.draw_arc(tip, rr, 0.0, TAU, 40, Color(OctoArt.PAPER, 0.95 * (1.0 - ru)), maxf(3.0, cell_px * 0.03), true)
	var s := cell_px * 0.62 / HAND_W
	var size := Vector2(HAND_W, 72.0) * s
	var off := Vector2.ZERO
	var rot := 0.0
	var sc := 1.0
	if u < 0.42:  # moving in
		var e := smoothstep(0.0, 1.0, u / 0.42)
		off = Vector2(0.14, 0.12).lerp(Vector2.ZERO, e) * size
		rot = lerpf(-6.0, 0.0, e)
	elif u < 0.52:  # press
		var e := (u - 0.42) / 0.1
		sc = lerpf(1.0, 0.9, e)
		off.y = 0.02 * size.y * e
	elif u < 0.64:  # release
		var e := (u - 0.52) / 0.12
		sc = lerpf(0.9, 1.0, e)
		off.y = 0.02 * size.y * (1.0 - e)
	else:  # moving out
		var e := smoothstep(0.0, 1.0, (u - 0.64) / 0.36)
		off = Vector2.ZERO.lerp(Vector2(0.14, 0.12), e) * size
		rot = lerpf(0.0, -6.0, e)
	var nu := (time - _nudge_t0) / NUDGE_S
	if nu >= 0.0 and nu < 1.0:
		var wob := sin(nu * PI * 3.0) * (1.0 - nu)
		off += Vector2(-0.1, -0.06) * size * wob
		rot += -10.0 * wob
	var m := Transform2D(deg_to_rad(rot), Vector2(sc * s, sc * s), 0.0, tip + off) * Transform2D(0.0, -TIP)
	# soft shadow, outline, then the white glove
	ci.draw_set_transform_matrix(Transform2D(0.0, Vector2(0, 3)) * m)
	_draw_hand_shape(ci, true, Color(OctoArt.FRAME_D, 0.35))
	ci.draw_set_transform_matrix(m)
	_draw_hand_shape(ci, true, OctoArt.FRAME_D)
	_draw_hand_shape(ci, false, Color.WHITE)
	var crease := Color(OctoArt.FRAME_D, 0.35)
	for x in [[29.0, 40.0], [38.5, 42.0], [47.0, 44.0]]:
		ci.draw_line(Vector2(x[0], x[1]), Vector2(x[0], x[1] + 5.0), crease, 2.0, true)


func nudge(time: float) -> void:
	_nudge_t0 = time


func _draw_hand_shape(ci: CanvasItem, outline: bool, col: Color) -> void:
	for idx in HAND_BARS.size():
		var b: Array = HAND_BARS[idx]
		var r := Rect2(b[0], b[1], b[2], b[3])
		var sb: StyleBoxFlat = _bars_line[idx] if outline else _bars_fill[idx]
		sb.bg_color = col
		ci.draw_style_box(sb, r.grow(HAND_OUTLINE) if outline else r)
	ci.draw_colored_polygon(_thumb_line if outline else _thumb, col)


## Octopus of player p in `rect` under transform m, see-through (the vector fallback, used
## only in the editor, cannot fade). Leaves m as the current transform.
static func ghost(ci: CanvasItem, m: Transform2D, rect: Rect2, p: int, alpha: float) -> void:
	var tex := Art.octo(p, "idle")
	if tex:
		ci.draw_set_transform_matrix(m)
		ci.draw_texture_rect(tex, rect, false, Color(1, 1, 1, alpha))
	else:
		OctoArt.draw_pose(ci, m, rect, p, "idle")
	ci.draw_set_transform_matrix(m)


## Dashed arrow a -> b whose dashes flow towards b; head length `head`.
static func dashed_arrow(ci: CanvasItem, a: Vector2, b: Vector2, w: float, head: float, col: Color, time := 0.0) -> void:
	var d := (b - a).normalized()
	var base := b - d * head
	var dash := w * 1.6
	var gap := w * 2.4
	var length := a.distance_to(base)
	var t := -fmod(time * (dash + gap) / 0.7, dash + gap)
	while t < length:
		var s0 := maxf(t, 0.0)
		var s1 := minf(t + dash, length)
		if s1 > s0:
			ci.draw_line(a + d * s0, a + d * s1, col, w, true)
		t += dash + gap
	arrow_head(ci, b, d, head, col)


## Solid arrow a -> b.
static func solid_arrow(ci: CanvasItem, a: Vector2, b: Vector2, w: float, head: float, col: Color) -> void:
	var d := (b - a).normalized()
	ci.draw_line(a, b - d * head * 0.9, col, w, true)
	arrow_head(ci, b, d, head, col)


static func arrow_head(ci: CanvasItem, tip: Vector2, d: Vector2, head: float, col: Color) -> void:
	var n := Vector2(-d.y, d.x) * head * 0.75
	var base := tip - d * head
	ci.draw_colored_polygon(PackedVector2Array([tip, base + n, base - n]), col)


## Star outline points around c: n points, outer radius r, inner radius r * inner.
static func star(c: Vector2, r: float, inner: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in n * 2:
		var rr := r if k % 2 == 0 else r * inner
		var ang := -PI * 0.5 + k * PI / n
		pts.append(c + Vector2(cos(ang), sin(ang)) * rr)
	return pts


## Text centred on c (vertically by cap height).
static func centered_text(ci: CanvasItem, font: Font, text: String, c: Vector2, fs: int, col: Color) -> void:
	if font == null:
		return
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(font, c + Vector2(-w * 0.5, fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
