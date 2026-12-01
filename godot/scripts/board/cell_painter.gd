class_name CellPainter
extends RefCounted
## Draws one board cell: the tile, its capacity marks, the "charged" ring and the octopi with
## their pop / flip / tremble animation. Board owns one, rebuilds its styles when the cell size
## changes and calls draw_cell() for every cell from its _draw(). Holds no rules.

## Octopus placement inside a cell, in 0..100 units: [x, y, size]. 1 centred, 2 side by side, 3 in a triangle.
const LAYOUT := {
	1: [[14.0, 12.0, 72.0]],
	2: [[1.0, 26.0, 58.0], [41.0, 20.0, 58.0]],
	3: [[25.0, 1.0, 50.0], [2.0, 45.0, 50.0], [48.0, 45.0, 50.0]],
}
## Octopi sit a little higher when the capacity slots take the bottom of the cell (tutorial).
const SLOTS_LIFT := 0.08
const TILE_ART := ["tile_empty", "tile_red", "tile_blue"]

## Font for the count badge on cells with more than 3 octopi.
var badge_font: Font
var _sb_tile: Array[StyleBoxFlat] = []
var _sb_marker: StyleBoxFlat
var _sb_charge: Array[StyleBoxFlat] = []


## Cell styles skip their own edge smoothing (aa = false): the project's 2D MSAA already smooths
## them, and per-shape smoothing roughly doubles the draw calls of a 54-cell board.
static func box(bg: Color, radius: float, border := 0, border_col := Color.TRANSPARENT, aa := true) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(int(radius))
	sb.set_border_width_all(border)
	sb.border_color = border_col
	sb.anti_aliasing = aa
	return sb


func build(cell_px: float) -> void:
	var rad := cell_px * 0.24
	_sb_tile.clear()
	for col in [OctoArt.TILE_HI, OctoArt.RED_T, OctoArt.BLUE_T]:
		var sb := box(col, rad, 0, Color.TRANSPARENT, false)
		sb.border_width_bottom = maxi(3, int(cell_px * 0.05))
		sb.border_color = col.darkened(0.1)
		_sb_tile.append(sb)
	_sb_marker = box(Color.TRANSPARENT, rad - 4.0, 2, Color(OctoArt.FRAME_D, 0.14), false)
	_sb_marker.draw_center = false
	_sb_charge.clear()
	for p in 2:
		var sb := box(Color.TRANSPARENT, rad, maxi(3, int(cell_px * 0.055)), OctoArt.BODY[p])
		sb.draw_center = false
		_sb_charge.append(sb)


## Brightness of the "charged" ring this frame (it pulses).
func set_pulse(pulse: float) -> void:
	for p in 2:
		var c: Color = OctoArt.BODY[p]
		c.a = pulse
		_sb_charge[p].border_color = c


## Cell i in rect r. `kind` / `u` are its running animation (Board.Anim) and progress 0..1;
## `marks` draws the tutorial ring and capacity slots when `target` / `slots` ask for them.
func draw_cell(ci: CanvasItem, i: int, r: Rect2, o: int, cnt: int, k: int, kind: int, u: float,
		base: Vector2, time: float, cell_px: float, marks: BoardMarks, target: bool, slots: bool) -> void:
	var off := Vector2.ZERO
	if kind == Board.Anim.DENY:
		off.x = sin(u * PI * 5.0) * 6.0 * (1.0 - u)
	ci.draw_set_transform(base + off)
	var tile := Art.tex(TILE_ART[o + 1])
	if tile:
		ci.draw_texture_rect(tile, r, false)
	else:
		ci.draw_style_box(_sb_tile[o + 1], r)
	if k < 4:
		ci.draw_style_box(_sb_marker, r.grow(-5.0))
	var charged := cnt > 0 and cnt == k - 1
	if charged:
		ci.draw_style_box(_sb_charge[o], r)
	if target:
		marks.ring(ci, r, cell_px, time)
	if slots:
		marks.slots(ci, r, cell_px, o, cnt, k, time)
	else:
		_pips(ci, r, cell_px, o, cnt, k)
	if cnt <= 0:
		return

	# pop / flip scale around the cell centre
	var cs := Vector2.ONE
	if kind == Board.Anim.POP:
		var s := lerpf(0.6, 1.15, u / 0.6) if u < 0.6 else lerpf(1.15, 1.0, (u - 0.6) / 0.4)
		cs = Vector2(s, s)
	elif kind == Board.Anim.FLIP:
		var sx := lerpf(-0.2, 1.1, u / 0.6) if u < 0.6 else lerpf(1.1, 1.0, (u - 0.6) / 0.4)
		var sc := lerpf(0.8, 1.12, u / 0.6) if u < 0.6 else lerpf(1.12, 1.0, (u - 0.6) / 0.4)
		cs = Vector2(sx * sc, sc)
	var cc := r.get_center()
	var lift := Vector2(0, -cell_px * SLOTS_LIFT) if slots else Vector2.ZERO
	var m_cell := Transform2D(0.0, base + off + lift) * Transform2D(0.0, cs, 0.0, cc) * Transform2D(0.0, -cc)
	var layout: Array = LAYOUT[mini(cnt, 3)]
	var octo_px := cell_px * (0.86 if slots else 1.0)  # leave the bottom row to the slots
	var origin := r.position + Vector2(cell_px - octo_px, 0) * 0.5
	for idx in layout.size():
		var e: Array = layout[idx]
		var x: float = e[0]
		var y: float = e[1]
		var w: float = e[2]
		var wp := w / 100.0 * octo_px
		var pivot := origin + Vector2(x + w * 0.5, y + w * 0.7) / 100.0 * octo_px
		var ph := idx * 0.9 + i * 0.37
		var rot := 0.0
		var sc := 1.0
		var jo := Vector2.ZERO
		if charged:
			# nervous trembling + swelling: this cell explodes with one more octopus
			var t := time * 20.0 + ph * 3.0
			jo = Vector2(sin(t * 1.3), cos(t * 1.7)) * cell_px * 0.02
			rot = deg_to_rad(5.0) * sin(t)
			sc = 1.07 + 0.03 * sin(t * 0.7)
		else:
			jo.y = -cell_px * 0.025 * (0.5 + 0.5 * sin(time * TAU / 2.6 + ph))
		var m := m_cell * Transform2D(rot, Vector2(sc, sc), 0.0, pivot + jo)
		OctoArt.draw_pose(ci, m, Rect2(Vector2(-wp * 0.5, -wp * 0.7), Vector2(wp, wp)), o, "charged" if charged else "idle")

	if cnt > 3:
		ci.draw_set_transform_matrix(m_cell)
		var bc := r.position + Vector2(0.84, 0.16) * cell_px
		ci.draw_circle(bc, cell_px * 0.15, OctoArt.DARK[o], true, -1.0, true)
		var fs := int(cell_px * 0.2)
		if badge_font:
			ci.draw_string(badge_font, bc + Vector2(-cell_px * 0.15, fs * 0.36), str(cnt), HORIZONTAL_ALIGNMENT_CENTER, cell_px * 0.3, fs, Color.WHITE)


## Capacity pips (top-right) in a real game: one dot per octopus the cell can hold before it bursts.
func _pips(ci: CanvasItem, r: Rect2, cell_px: float, o: int, cnt: int, k: int) -> void:
	var pr := maxf(3.0, cell_px * 0.045)
	for x in k - 1:
		var pos := Vector2(r.end.x - 8.0 - pr - (k - 2 - x) * (pr * 2.0 + 3.0), r.position.y + 8.0 + pr)
		var pc := Color(OctoArt.FRAME_D, 0.18)
		if o >= 0 and x < cnt:
			pc = OctoArt.DARK[o]
		ci.draw_circle(pos, pr, pc)
