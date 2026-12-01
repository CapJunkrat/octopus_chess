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
const ANIM_DUR := [0.0, 0.26, 0.32, 0.3]

var rules: GameRules
var st: GameRules.State
var wave_time := 0.2
var turn_target := OctoArt.RED
var glow_target := OctoArt.GLOW[0]
var font: Font
var num_font: Font
## Tutorial marks: capacity slots (dots + burst star) at the bottom of every cell, and one
## target cell with a pulsing ring and a tapping hand. target_arrows adds arrows to its
## neighbours, each with a ghost octopus: "one lands here".
var show_cap := false
## While a dialog covers the board, effects keep their timing but nothing is redrawn.
var frozen := false
var target_cell := -1
var target_arrows := false

var cell_px := 60.0
var _turn := OctoArt.RED
var _glow := OctoArt.GLOW[0]
var _origin := Vector2.ZERO
var _anim_kind := PackedInt32Array()
var _anim_t0 := PackedFloat32Array()
var _time := 0.0
var _busy_until := 0.0  ## cell pop / flip / deny animations run until this time
var fx := BoardFx.new()
var _cells := CellPainter.new()
var _sb_frame: StyleBoxFlat
var _sb_glow: StyleBoxFlat
var _sb_lip: StyleBoxFlat
var _marks := BoardMarks.new()
var _sb_fill: StyleBoxFlat
var _sb_frame_art: StyleBoxTexture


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
	target_arrows = false


## Marks cell i as the one to tap; with_arrows also shows where its octopi will fly.
func mark_target(i: int, with_arrows: bool) -> void:
	target_cell = i
	target_arrows = with_arrows


## The hand wiggles towards the target (after a tap on the wrong cell).
func nudge_hand() -> void:
	_marks.nudge(_time)


## The trophy that pops up when a lesson wipes out blue.
func trophy() -> void:
	fx.trophy()


## The cross over the board after a wrong puzzle answer.
func cross() -> void:
	fx.cross()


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


func _build_styles() -> void:
	_cells.build(cell_px)
	_sb_frame = CellPainter.box(OctoArt.FRAME, 30.0, int(BORDER), _turn)
	_sb_glow = CellPainter.box(_glow, 40.0)
	_sb_lip = CellPainter.box(OctoArt.FRAME_D, 30.0)
	_sb_fill = CellPainter.box(OctoArt.FRAME, 26.0)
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

	_cells.set_pulse(0.35 + 0.65 * (0.5 + 0.5 * sin(_time * TAU / 1.2)))
	_cells.badge_font = num_font if num_font else font
	for i in rules.n:
		_draw_cell(i, base)
	var has_target := target_cell >= 0 and target_cell < rules.n
	if has_target and target_arrows:
		draw_set_transform(base)
		var to: Array[Vector2] = []
		for j in rules.nb[target_cell]:
			to.append(cell_center(j))
		_marks.arrows(self, Transform2D(0.0, base), cell_center(target_cell), to, cell_px, _time)
	fx.draw(self, base, cell_px, font, _origin + grid_size() * 0.5)
	if has_target:
		draw_set_transform(base)
		_marks.hand(self, cell_center(target_cell), cell_px, _time)
	draw_set_transform(Vector2.ZERO)


func _draw_cell(i: int, base: Vector2) -> void:
	var kind := _anim_kind[i]
	var u := 1.0
	if kind != Anim.NONE:
		u = (_time - _anim_t0[i]) / ANIM_DUR[kind]
		if u >= 1.0:
			kind = Anim.NONE
	_cells.draw_cell(self, i, cell_rect(i), st.owner[i], st.count[i], rules.crit[i], kind, u,
		base, _time, cell_px, _marks, i == target_cell, show_cap)
