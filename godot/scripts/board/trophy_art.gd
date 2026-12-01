class_name TrophyArt
extends RefCounted
## Vector trophy (the "you win" picture in the tutorial), drawn in a 0..100 box like
## OctoArt.draw_octopus. Used by the board's win effect and the tutorial pictogram.

const GOLD := Color("#FFC845")
const GOLD_D := Color("#E09A12")
const RAYS := Color(1.0, 0.78, 0.27, 0.5)

static var _cup := _make_cup()
static var _handle_l := OctoArt.bezier([Vector2(28, 24), Vector2(14, 24), Vector2(14, 44), Vector2(34, 52)])
static var _handle_r := OctoArt.bezier([Vector2(72, 24), Vector2(86, 24), Vector2(86, 44), Vector2(66, 52)])
static var _shine := OctoArt.ellipse(Vector2(38, 30), 4.0, 10.0)
static var _star := BoardMarks.star(Vector2(50, 34), 11.0, 0.45, 5)


static func _make_cup() -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(26, 12), Vector2(74, 12)])
	pts.append_array(OctoArt.bezier([Vector2(74, 34), Vector2(74, 54), Vector2(63, 66), Vector2(50, 66)]))
	pts.append_array(OctoArt.bezier([Vector2(50, 66), Vector2(37, 66), Vector2(26, 54), Vector2(26, 34)]))
	return pts


## Trophy under transform m (0..100 box), faded by alpha.
static func draw(ci: CanvasItem, m: Transform2D, alpha := 1.0) -> void:
	ci.draw_set_transform_matrix(m)
	var ink := Color(OctoArt.FRAME_D, alpha)
	ci.draw_polyline(_handle_l, ink, 6.0, true)
	ci.draw_polyline(_handle_r, ink, 6.0, true)
	ci.draw_rect(Rect2(43, 64, 14, 13), Color(GOLD_D, alpha))
	ci.draw_rect(Rect2(43, 64, 14, 13), ink, false, 4.0)
	var base := Rect2(29, 76, 42, 13)
	ci.draw_rect(base, Color(GOLD, alpha))
	ci.draw_rect(base, ink, false, 4.0)
	ci.draw_colored_polygon(_cup, Color(GOLD, alpha))
	var outline := _cup.duplicate()
	outline.append(outline[0])
	ci.draw_polyline(outline, ink, 4.0, true)
	ci.draw_colored_polygon(_shine, Color(1, 1, 1, 0.55 * alpha))
	ci.draw_colored_polygon(_star, Color(1, 1, 1, 0.8 * alpha))


## Slowly turning rays behind the trophy, radius r around c.
static func draw_rays(ci: CanvasItem, c: Vector2, r: float, time: float, alpha := 1.0) -> void:
	var col := Color(RAYS, RAYS.a * alpha)
	for k in 12:
		var a0 := time * 0.6 + k * TAU / 12.0
		var a1 := a0 + TAU / 30.0
		ci.draw_colored_polygon(PackedVector2Array([c, c + Vector2(cos(a0), sin(a0)) * r, c + Vector2(cos(a1), sin(a1)) * r]),
			col)
