class_name Board
extends Control
## Draws the board, the octopi and the explosion effects, and turns taps into cell indices.
## Holds no rules: it reads `st` (owner/count) every frame and Main drives the animations.

signal cell_tapped(index: int)

enum Anim { NONE, POP, FLIP, DENY }

const GAP := 6.0
const PAD := 14.0
const BORDER := 5.0
const LIP := 12.0
const MAX_CELL := 150.0
## Octopus placement inside a cell, in 0..100 units: [x, y, size]. 1 centred, 2 side by side, 3 in a triangle.
const LAYOUT := {
	1: [[14.0, 12.0, 72.0]],
	2: [[1.0, 26.0, 58.0], [41.0, 20.0, 58.0]],
	3: [[25.0, 1.0, 50.0], [2.0, 45.0, 50.0], [48.0, 45.0, 50.0]],
}
const ANIM_DUR := [0.0, 0.26, 0.32, 0.3]

var rules: GameRules
var st: GameRules.State
## textures[player][0 idle, 1 nervous]. Null until baked; octopi are drawn as vectors until then.
var textures := [[null, null], [null, null]]
var wave_time := 0.2
var turn_target := OctoArt.RED
var glow_target := OctoArt.GLOW[0]
var font: Font
var num_font: Font
## Tutorial marks: capacity numbers on every cell, one pulsing target cell with a chip label,
## and dashed "+1" outlines on the cells that will receive octopi.
var show_cap := false
## While a dialog covers the board, effects keep their timing but nothing is redrawn.
var frozen := false
var target_cell := -1
var target_label := ""
var dest_cells: Array[int] = []

var cell_px := 60.0
var _turn := OctoArt.RED
var _glow := OctoArt.GLOW[0]
var _origin := Vector2.ZERO
var _anim_kind := PackedInt32Array()
var _anim_t0 := PackedFloat32Array()
var _time := 0.0
var _busy_until := 0.0  ## effects (bursts, flyers, pops, banner, shake) run until this time
var _fx: Array[Dictionary] = []
var _combo_t0 := -10.0
var _combo_wave := 0
var _shake_t0 := -10.0
var _shake_mag := 0.0
var _sb_tile: Array[StyleBoxFlat] = []
var _sb_marker: StyleBoxFlat
var _sb_charge: Array[StyleBoxFlat] = []
var _sb_frame: StyleBoxFlat
var _sb_glow: StyleBoxFlat
var _sb_lip: StyleBoxFlat
var _sb_ring := StyleBoxFlat.new()
var _sb_ring_paper := StyleBoxFlat.new()
var _sb_chip: StyleBoxFlat


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	resized.connect(_layout)


func setup(p_rules: GameRules, p_st: GameRules.State) -> void:
	rules = p_rules
	st = p_st
	_anim_kind.resize(rules.n)
	_anim_kind.fill(Anim.NONE)
	_anim_t0.resize(rules.n)
	_anim_t0.fill(-10.0)
	_fx.clear()
	_combo_t0 = -10.0
	_layout()


func set_state(p_st: GameRules.State) -> void:
	st = p_st
	_fx.clear()
	_anim_kind.fill(Anim.NONE)


## Swaps the displayed board without touching running effects (used while replaying waves).
func show_state(p_st: GameRules.State) -> void:
	st = p_st


func clear_marks() -> void:
	target_cell = -1
	target_label = ""
	dest_cells.clear()


# ---------------------------------------------------------------- geometry

func grid_size() -> Vector2:
	return Vector2(rules.cols, rules.rows) * cell_px + Vector2(rules.cols - 1, rules.rows - 1) * GAP


func cell_rect(i: int) -> Rect2:
	var r := i / rules.cols
	var c := i % rules.cols
	return Rect2(_origin + Vector2(c, r) * (cell_px + GAP), Vector2(cell_px, cell_px))


func cell_center(i: int) -> Vector2:
	return cell_rect(i).get_center()


func index_at(pos: Vector2) -> int:
	if rules == null:
		return -1
	var local := pos - _origin + Vector2(GAP, GAP) * 0.5
	var step := cell_px + GAP
	var c := int(floor(local.x / step))
	var r := int(floor(local.y / step))
	if c < 0 or r < 0 or c >= rules.cols or r >= rules.rows:
		return -1
	return r * rules.cols + c


func _layout() -> void:
	if rules == null:
		return
	var chrome := 2.0 * (PAD + BORDER) + 24.0
	var w := (size.x - chrome - GAP * (rules.cols - 1)) / rules.cols
	var h := (size.y - chrome - LIP - GAP * (rules.rows - 1)) / rules.rows
	cell_px = maxf(20.0, floorf(minf(minf(w, h), MAX_CELL)))
	_origin = ((size - grid_size()) / 2.0 - Vector2(0, LIP * 0.5)).floor()
	_build_styles()
	queue_redraw()


## Cell styles skip their own edge smoothing (aa = false): the project's 2D MSAA already smooths
## them, and per-shape smoothing roughly doubles the draw calls of a 54-cell board.
func _box(bg: Color, radius: float, border := 0, border_col := Color.TRANSPARENT, aa := true) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(int(radius))
	sb.set_border_width_all(border)
	sb.border_color = border_col
	sb.anti_aliasing = aa
	return sb


func _build_styles() -> void:
	var rad := cell_px * 0.24
	_sb_tile.clear()
	for col in [OctoArt.TILE_HI, OctoArt.RED_T, OctoArt.BLUE_T]:
		var sb := _box(col, rad, 0, Color.TRANSPARENT, false)
		sb.border_width_bottom = maxi(3, int(cell_px * 0.05))
		sb.border_color = col.darkened(0.1)
		_sb_tile.append(sb)
	_sb_marker = _box(Color.TRANSPARENT, rad - 4.0, 2, Color(OctoArt.FRAME_D, 0.14), false)
	_sb_marker.draw_center = false
	_sb_charge.clear()
	for p in 2:
		var sb := _box(Color.TRANSPARENT, rad, maxi(3, int(cell_px * 0.055)), OctoArt.BODY[p])
		sb.draw_center = false
		_sb_charge.append(sb)
	_sb_frame = _box(OctoArt.FRAME, 30.0, int(BORDER), _turn)
	_sb_glow = _box(_glow, 40.0)
	_sb_lip = _box(OctoArt.FRAME_D, 30.0)
	_sb_chip = _box(OctoArt.FRAME_D, 14.0)
	for sb in [_sb_ring, _sb_ring_paper]:
		sb.draw_center = false
		sb.anti_aliasing = true
	_sb_ring_paper.border_color = OctoArt.PAPER


# ---------------------------------------------------------------- effects API

## True while something beyond the idle bobbing is moving; Main raises the frame rate for it.
func is_animating() -> bool:
	return _time < _busy_until


func _hold(seconds: float) -> void:
	_busy_until = maxf(_busy_until, _time + seconds)


func bump(i: int, kind: int) -> void:
	_anim_kind[i] = kind
	_anim_t0[i] = _time
	_hold(ANIM_DUR[kind])


## An octopus flying from cell i to j; `dur` matches the wave it belongs to (long chains speed up).
func flyer(i: int, j: int, p: int, dur := -1.0) -> void:
	var d := (wave_time if dur < 0.0 else dur) - 0.01
	_fx.append({"k": 0, "t0": _time, "dur": d, "a": cell_center(i), "b": cell_center(j), "p": p})
	_hold(d)


func splash(i: int, p: int) -> void:
	var a := cell_center(i)
	_fx.append({"k": 1, "t0": _time, "dur": 0.42, "a": a, "p": p})
	_hold(0.42)
	for k in 6:
		var ang := TAU * k / 6.0 + randf() * 0.6
		var dist := cell_px * (0.45 + randf() * 0.3)
		_fx.append({"k": 2, "t0": _time, "dur": 0.36, "a": a, "b": a + Vector2(cos(ang), sin(ang)) * dist, "p": p})


func show_combo(wave: int) -> void:
	_combo_t0 = _time
	_combo_wave = wave
	_hold(0.7)


func shake(wave: int) -> void:
	if wave < 3:
		return
	_shake_t0 = _time
	_shake_mag = minf(1.0 + wave * 0.4, 5.0) * 2.0
	_hold(0.14)


# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	_time += delta
	var k := minf(1.0, delta * 10.0)
	_turn = _turn.lerp(turn_target, k)
	_glow = _glow.lerp(glow_target, k)
	if _sb_frame:
		_sb_frame.border_color = _turn
		_sb_glow.bg_color = _glow
	var alive: Array[Dictionary] = []
	for f in _fx:
		if _time - float(f["t0"]) < float(f["dur"]):
			alive.append(f)
	_fx = alive
	if not frozen:
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var i := index_at(event.position)
		if i >= 0:
			cell_tapped.emit(i)
			accept_event()


func _draw() -> void:
	if rules == null or st == null:
		return
	var base := _shake_offset()
	draw_set_transform(base)
	var frame_r := Rect2(_origin, grid_size()).grow(PAD + BORDER)
	draw_style_box(_sb_lip, Rect2(frame_r.position + Vector2(0, LIP), frame_r.size))
	draw_style_box(_sb_glow, frame_r.grow(10))
	draw_style_box(_sb_frame, frame_r)

	var pulse := 0.35 + 0.65 * (0.5 + 0.5 * sin(_time * TAU / 1.2))
	for p in 2:
		var c: Color = OctoArt.BODY[p]
		c.a = pulse
		_sb_charge[p].border_color = c
	for i in rules.n:
		_draw_cell(i, base)
	_draw_fx(base)
	if target_cell >= 0 and target_cell < rules.n and target_label != "":
		_draw_chip(base)


func _draw_cell(i: int, base: Vector2) -> void:
	var r := cell_rect(i)
	var o := st.owner[i]
	var cnt := st.count[i]
	var k := rules.crit[i]
	var kind := _anim_kind[i]
	var u := 1.0
	if kind != Anim.NONE:
		u = (_time - _anim_t0[i]) / ANIM_DUR[kind]
		if u >= 1.0:
			kind = Anim.NONE
	var off := Vector2.ZERO
	if kind == Anim.DENY:
		off.x = sin(u * PI * 5.0) * 6.0 * (1.0 - u)
	draw_set_transform(base + off)
	draw_style_box(_sb_tile[o + 1], r)
	if k < 4:
		draw_style_box(_sb_marker, r.grow(-5.0))
	var charged := cnt > 0 and cnt == k - 1
	if charged:
		draw_style_box(_sb_charge[o], r)
	if i == target_cell:
		_draw_target_ring(r)
	if i in dest_cells:
		_draw_dest(r)
	if show_cap and cnt == 0 and font:
		_draw_centered(str(k), r.get_center(), int(cell_px * 0.44), Color(OctoArt.FRAME_D, 0.24), num_font)
	# capacity pips (top-right): one dot per octopus the cell can hold
	var pr := maxf(3.0, cell_px * 0.045)
	for x in k - 1:
		var pos := Vector2(r.end.x - 8.0 - pr - (k - 2 - x) * (pr * 2.0 + 3.0), r.position.y + 8.0 + pr)
		var pc := Color(OctoArt.FRAME_D, 0.18)
		if o >= 0 and x < cnt:
			pc = OctoArt.DARK[o]
		draw_circle(pos, pr, pc)
	if cnt <= 0:
		return

	# pop / flip scale around the cell centre
	var cs := Vector2.ONE
	if kind == Anim.POP:
		var s := lerpf(0.6, 1.15, u / 0.6) if u < 0.6 else lerpf(1.15, 1.0, (u - 0.6) / 0.4)
		cs = Vector2(s, s)
	elif kind == Anim.FLIP:
		var sx := lerpf(-0.2, 1.1, u / 0.6) if u < 0.6 else lerpf(1.1, 1.0, (u - 0.6) / 0.4)
		var sc := lerpf(0.8, 1.12, u / 0.6) if u < 0.6 else lerpf(1.12, 1.0, (u - 0.6) / 0.4)
		cs = Vector2(sx * sc, sc)
	var cc := r.get_center()
	var m_cell := Transform2D(0.0, base + off) * Transform2D(0.0, cs, 0.0, cc) * Transform2D(0.0, -cc)

	var layout: Array = LAYOUT[mini(cnt, 3)]
	for idx in layout.size():
		var e: Array = layout[idx]
		var x: float = e[0]
		var y: float = e[1]
		var w: float = e[2]
		var wp := w / 100.0 * cell_px
		var pivot := r.position + Vector2(x + w * 0.5, y + w * 0.7) / 100.0 * cell_px
		var ph := idx * 0.9 + i * 0.37
		var rot := 0.0
		var sc := 1.0
		var jo := Vector2.ZERO
		if charged:
			# nervous trembling + swelling: this cell explodes with one more octopus
			var t := _time * 20.0 + ph * 3.0
			jo = Vector2(sin(t * 1.3), cos(t * 1.7)) * cell_px * 0.02
			rot = deg_to_rad(5.0) * sin(t)
			sc = 1.07 + 0.03 * sin(t * 0.7)
		else:
			jo.y = -cell_px * 0.025 * (0.5 + 0.5 * sin(_time * TAU / 2.6 + ph))
		var m := m_cell * Transform2D(rot, Vector2(sc, sc), 0.0, pivot + jo)
		_draw_octo(m, Rect2(Vector2(-wp * 0.5, -wp * 0.7), Vector2(wp, wp)), o, charged)

	if show_cap:
		draw_set_transform(base + off)
		var fs_cap := int(cell_px * 0.2)
		_draw_centered(str(k), r.position + Vector2(cell_px * 0.13, cell_px * 0.85), fs_cap, OctoArt.DARK[o], num_font)

	if cnt > 3:
		draw_set_transform_matrix(m_cell)
		var bc := r.position + Vector2(0.84, 0.16) * cell_px
		draw_circle(bc, cell_px * 0.15, OctoArt.DARK[o], true, -1.0, true)
		var fs := int(cell_px * 0.2)
		var f := num_font if num_font else font
		draw_string(f, bc + Vector2(-cell_px * 0.15, fs * 0.36), str(cnt), HORIZONTAL_ALIGNMENT_CENTER, cell_px * 0.3, fs, Color.WHITE)


## Draws text centred on `c` (vertically by cap height).
func _draw_centered(text: String, c: Vector2, fs: int, col: Color, f: Font = null) -> void:
	var use := f if f else font
	if use == null:
		return
	var w := use.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(use, c + Vector2(-w * 0.5, fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _draw_target_ring(r: Rect2) -> void:
	var u := 0.5 + 0.5 * sin(_time * TAU)
	var paper_w := maxf(3.0, cell_px * 0.035)
	var spread := paper_w + lerpf(cell_px * 0.035, cell_px * 0.075, u)
	_sb_ring.set_corner_radius_all(int(cell_px * 0.24 + spread))
	_sb_ring.set_border_width_all(int(spread - paper_w))
	_sb_ring.border_color = Color(OctoArt.RED, lerpf(1.0, 0.4, u))
	draw_style_box(_sb_ring, r.grow(spread))
	_sb_ring_paper.set_corner_radius_all(int(cell_px * 0.24 + paper_w))
	_sb_ring_paper.set_border_width_all(int(paper_w))
	draw_style_box(_sb_ring_paper, r.grow(paper_w))


func _draw_dest(r: Rect2) -> void:
	var q := r.grow(-cell_px * 0.07)
	var col := Color(OctoArt.RED_D, 0.75)
	var w := maxf(3.0, cell_px * 0.03)
	var dash := cell_px * 0.08
	draw_dashed_line(q.position, Vector2(q.end.x, q.position.y), col, w, dash)
	draw_dashed_line(Vector2(q.end.x, q.position.y), q.end, col, w, dash)
	draw_dashed_line(q.end, Vector2(q.position.x, q.end.y), col, w, dash)
	draw_dashed_line(Vector2(q.position.x, q.end.y), q.position, col, w, dash)
	_draw_centered("+1", r.position + Vector2(cell_px * 0.8, cell_px * 0.84), int(cell_px * 0.22), OctoArt.RED_D, num_font)


## "Tap here" chip bobbing above the target cell.
func _draw_chip(base: Vector2) -> void:
	draw_set_transform(base)
	var r := cell_rect(target_cell)
	var fs := 26
	var tw := font.get_string_size(target_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var size_c := Vector2(tw + 28.0, fs + 18.0)
	var bob := -absf(sin(_time * PI / 0.8)) * 8.0
	var pos := Vector2(r.get_center().x - size_c.x * 0.5, r.position.y - cell_px * 0.1 - 14.0 - size_c.y + bob)
	draw_style_box(_sb_chip, Rect2(pos, size_c))
	var tip := Vector2(r.get_center().x, pos.y + size_c.y + 12.0)
	draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-12, -13), tip + Vector2(12, -13)]), OctoArt.FRAME_D)
	draw_string(font, pos + Vector2(14.0, size_c.y * 0.5 + fs * 0.36), target_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, OctoArt.PAPER)


func _draw_octo(m: Transform2D, rect: Rect2, p: int, nervous: bool) -> void:
	var tex: Texture2D = textures[p][1 if nervous else 0]
	if tex:
		draw_set_transform_matrix(m)
		draw_texture_rect(tex, rect, false)
	else:
		var s := rect.size.x / 100.0
		draw_set_transform_matrix(m * Transform2D(0.0, Vector2(s, s), 0.0, rect.position))
		OctoArt.draw_octopus(self, OctoArt.BODY[p], OctoArt.DARK[p], nervous)


func _draw_fx(base: Vector2) -> void:
	draw_set_transform(base)
	# ink + droplets under the flying octopi
	for f in _fx:
		var kind: int = f["k"]
		if kind == 0:
			continue
		var u := clampf((_time - float(f["t0"])) / float(f["dur"]), 0.0, 1.0)
		var e := 1.0 - (1.0 - u) * (1.0 - u)
		var p: int = f["p"]
		var a: Vector2 = f["a"]
		if kind == 1:
			var rad := cell_px * 0.85 * lerpf(0.25, 1.0, e)
			var alpha := 0.75 * (1.0 - u)
			var col: Color = OctoArt.BODY[p]
			draw_circle(a, rad * 0.68, Color(col, alpha * 0.25), true, -1.0, true)
			draw_circle(a, rad * 0.5, Color(col, alpha * 0.45), true, -1.0, true)
			draw_circle(a, rad * 0.3, Color(col, alpha * 0.8), true, -1.0, true)
		else:
			var b: Vector2 = f["b"]
			draw_circle(a.lerp(b, e), cell_px * 0.07 * (1.0 - 0.7 * e), Color(OctoArt.DARK[p], 1.0 - u), true, -1.0, true)
	for f in _fx:
		if int(f["k"]) != 0:
			continue
		var u := clampf((_time - float(f["t0"])) / float(f["dur"]), 0.0, 1.0)
		var e := u * u * (3.0 - 2.0 * u)
		var a: Vector2 = f["a"]
		var b: Vector2 = f["b"]
		var ctrl := (a + b) * 0.5 - Vector2(0, cell_px * 0.64)
		var pos := a.lerp(ctrl, e).lerp(ctrl.lerp(b, e), e)
		var sc := lerpf(0.55, 1.0, e / 0.5) if e < 0.5 else lerpf(1.0, 0.8, (e - 0.5) / 0.5)
		var rot := deg_to_rad(18.0 * signf(b.x - a.x) * sin(PI * e))
		var wp := cell_px * 0.5 * sc
		_draw_octo(Transform2D(0.0, base) * Transform2D(rot, pos), Rect2(Vector2(-wp, -wp) * 0.5, Vector2(wp, wp)), f["p"], false)

	# "Chain ×N" banner (COMBO in i18n/strings.csv)
	var cu := (_time - _combo_t0) / 0.7
	if cu >= 0.0 and cu < 1.0 and font:
		var alpha := 1.0
		var s := 1.0
		var dy := 0.0
		if cu < 0.25:
			alpha = cu / 0.25
			s = lerpf(0.6, 1.1, cu / 0.25)
		elif cu < 0.7:
			s = lerpf(1.1, 1.0, (cu - 0.25) / 0.45)
		else:
			alpha = 1.0 - (cu - 0.7) / 0.3
			dy = -cell_px * 0.4 * (cu - 0.7) / 0.3
		var text := tr("COMBO").format([_combo_wave])
		var fs := int(minf(28.0 + _combo_wave * 3.0, 54.0) * 2.0)
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var center := _origin + grid_size() * 0.5 + Vector2(0, dy)
		draw_set_transform(base + center, 0.0, Vector2(s, s))
		var at := Vector2(-tw * 0.5, fs * 0.35)
		var dark := Color(OctoArt.FRAME_D, alpha)
		draw_string_outline(font, at + Vector2(0, 8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, dark)
		draw_string(font, at + Vector2(0, 8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, dark)
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, dark)
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, alpha))
	draw_set_transform(Vector2.ZERO)


func _shake_offset() -> Vector2:
	var u := (_time - _shake_t0) / 0.14
	if u < 0.0 or u >= 1.0:
		return Vector2.ZERO
	return Vector2(sin(u * PI * 3.0), cos(u * PI * 3.0) * 0.5) * _shake_mag * (1.0 - u)
