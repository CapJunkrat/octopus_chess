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
var _busy_until := 0.0  ## cell pop / flip / deny animations run until this time
var fx := BoardFx.new()
var _sb_tile: Array[StyleBoxFlat] = []
var _sb_marker: StyleBoxFlat
var _sb_charge: Array[StyleBoxFlat] = []
var _sb_frame: StyleBoxFlat
var _sb_glow: StyleBoxFlat
var _sb_lip: StyleBoxFlat
var _marks := BoardMarks.new()
var _sb_fill: StyleBoxFlat
var _sb_frame_art: StyleBoxTexture
const TILE_ART := ["tile_empty", "tile_red", "tile_blue"]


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
	fx.clear()
	_layout()


func set_state(p_st: GameRules.State) -> void:
	st = p_st
	fx.clear()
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


## Space taken around the cells by the frame (painted frame: its rim; otherwise the drawn border).
func _frame_width() -> float:
	return PAD + (Art.FRAME_RIM if Art.tex("board_frame") else BORDER)


func _layout() -> void:
	if rules == null:
		return
	var chrome := 2.0 * _frame_width() + 24.0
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
	_sb_fill = _box(OctoArt.FRAME, 26.0)
	var frame_tex := Art.tex("board_frame")
	if frame_tex and _sb_frame_art == null:
		_sb_frame_art = StyleBoxTexture.new()
		_sb_frame_art.texture = frame_tex
		_sb_frame_art.draw_center = false
		_sb_frame_art.texture_margin_left = Art.FRAME_MARGIN
		_sb_frame_art.texture_margin_right = Art.FRAME_MARGIN
		_sb_frame_art.texture_margin_top = Art.FRAME_MARGIN
		_sb_frame_art.texture_margin_bottom = Art.FRAME_MARGIN_BOTTOM


# ---------------------------------------------------------------- effects API

## True while something beyond the idle bobbing is moving; the frame pacer raises the frame rate.
func is_animating() -> bool:
	return _time < _busy_until or fx.is_animating()


func _hold(seconds: float) -> void:
	_busy_until = maxf(_busy_until, _time + seconds)


## Cell animation; a capture (FLIP) also sparkles.
func bump(i: int, kind: int) -> void:
	_anim_kind[i] = kind
	_anim_t0[i] = _time
	_hold(ANIM_DUR[kind])
	if kind == Anim.FLIP:
		fx.sparkle(cell_center(i))


## An octopus was placed on cell i.
func placed(i: int) -> void:
	bump(i, Anim.POP)
	fx.bubbles(cell_center(i))


## An octopus flying from cell i to j; `dur` matches the wave it belongs to (long chains speed up).
func flyer(i: int, j: int, p: int, dur := -1.0) -> void:
	fx.flyer(cell_center(i), cell_center(j), p, (wave_time if dur < 0.0 else dur) - 0.01)


func splash(i: int, p: int) -> void:
	fx.splash(cell_center(i), p, cell_px)


func show_combo(wave: int) -> void:
	fx.combo(wave)


func shake(wave: int) -> void:
	fx.shake(wave)


# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	_time += delta
	fx.update(delta)
	var k := minf(1.0, delta * 10.0)
	_turn = _turn.lerp(turn_target, k)
	_glow = _glow.lerp(glow_target, k)
	if _sb_frame:
		_sb_frame.border_color = _turn
		_sb_glow.bg_color = _glow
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
	var base := fx.shake_offset()
	draw_set_transform(base)
	var frame_r := Rect2(_origin, grid_size()).grow(_frame_width())
	if _sb_frame_art:
		# painted frame; the glow behind it keeps showing whose turn it is
		var with_lip := Rect2(frame_r.position, frame_r.size + Vector2(0, Art.FRAME_LIP))
		draw_style_box(_sb_glow, with_lip.grow(10))
		draw_style_box(_sb_fill, frame_r.grow(-Art.FRAME_RIM * 0.5))
		draw_style_box(_sb_frame_art, with_lip)
	else:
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
	fx.draw(self, base, cell_px, font, _origin + grid_size() * 0.5)
	if target_cell >= 0 and target_cell < rules.n and target_label != "":
		draw_set_transform(base)
		_marks.chip(self, cell_rect(target_cell), cell_px, _time, font, target_label)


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
	var tile := Art.tex(TILE_ART[o + 1])
	if tile:
		draw_texture_rect(tile, r, false)
	else:
		draw_style_box(_sb_tile[o + 1], r)
	if k < 4:
		draw_style_box(_sb_marker, r.grow(-5.0))
	var charged := cnt > 0 and cnt == k - 1
	if charged:
		draw_style_box(_sb_charge[o], r)
	if i == target_cell:
		_marks.ring(self, r, cell_px, _time)
	if i in dest_cells:
		_marks.dest(self, r, cell_px, num_font)
	if show_cap and cnt == 0 and font:
		BoardMarks.centered_text(self, num_font, str(k), r.get_center(), int(cell_px * 0.44), Color(OctoArt.FRAME_D, 0.24))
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
		OctoArt.draw_pose(self, m, Rect2(Vector2(-wp * 0.5, -wp * 0.7), Vector2(wp, wp)), o, "charged" if charged else "idle")

	if show_cap:
		draw_set_transform(base + off)
		var fs_cap := int(cell_px * 0.2)
		BoardMarks.centered_text(self, num_font, str(k), r.position + Vector2(cell_px * 0.13, cell_px * 0.85), fs_cap, OctoArt.DARK[o])

	if cnt > 3:
		draw_set_transform_matrix(m_cell)
		var bc := r.position + Vector2(0.84, 0.16) * cell_px
		draw_circle(bc, cell_px * 0.15, OctoArt.DARK[o], true, -1.0, true)
		var fs := int(cell_px * 0.2)
		var f := num_font if num_font else font
		draw_string(f, bc + Vector2(-cell_px * 0.15, fs * 0.36), str(cnt), HORIZONTAL_ALIGNMENT_CENTER, cell_px * 0.3, fs, Color.WHITE)
