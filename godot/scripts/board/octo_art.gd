class_name OctoArt
extends RefCounted
## Palette and the vector chibi octopus (same shapes as the web demo's SVG <symbol id="octo">).
## Everything is drawn in a 0..100 box; callers set the transform first.
## When real art arrives (see ART_PROMPTS.md), replace the baked textures in Main._bake_textures().

const RED := Color("#FF6B5E")
const RED_D := Color("#C63F37")
const RED_T := Color("#FFE1DB")
const BLUE := Color("#3E7BEA")
const BLUE_D := Color("#2147A6")
const BLUE_T := Color("#DAE6FF")
const INK := Color("#123A40")
const INK_SOFT := Color("#4E7479")
const PAPER := Color("#F6FCFB")
const TILE := Color("#E2F3F1")
const TILE_HI := Color("#F4FBFA")
const FRAME := Color("#1E5A63")
const FRAME_D := Color("#143F46")
const SEA_HI := Color("#C9EEEA")
const SEA_LO := Color("#86CBD2")
const PUPIL := Color("#1B2140")
const CHEEK := Color("#FF9DB4")

## Baked octopus textures [player][0 idle / 1 nervous], filled by Main._bake_textures().
## Icons and the board draw these (1 draw call) instead of the vector shapes (dozens).
static var baked := [[null, null], [null, null]]

const BODY := [RED, BLUE]
const DARK := [RED_D, BLUE_D]
const TINT := [RED_T, BLUE_T]
const GLOW := [Color(1.0, 0.42, 0.37, 0.45), Color(0.24, 0.48, 0.92, 0.45)]

const TENTACLES := [
	[Vector2(30, 60), Vector2(22, 72), Vector2(14, 70), Vector2(9, 80)],
	[Vector2(41, 66), Vector2(39, 80), Vector2(31, 82), Vector2(28, 92)],
	[Vector2(59, 66), Vector2(61, 80), Vector2(69, 82), Vector2(72, 92)],
	[Vector2(70, 60), Vector2(78, 72), Vector2(86, 70), Vector2(91, 80)],
]
const HEAD := [
	[Vector2(50, 12), Vector2(75, 12), Vector2(84, 31), Vector2(84, 47)],
	[Vector2(84, 47), Vector2(84, 64), Vector2(71, 71), Vector2(50, 71)],
	[Vector2(50, 71), Vector2(29, 71), Vector2(16, 64), Vector2(16, 47)],
	[Vector2(16, 47), Vector2(16, 31), Vector2(25, 12), Vector2(50, 12)],
]


## Draws player p's octopus in `pose` into `rect` under transform m: the painted art when
## present (Art.octo), otherwise the vector octopus (charged pose = nervous face).
static func draw_pose(ci: CanvasItem, m: Transform2D, rect: Rect2, p: int, pose: String) -> void:
	var tex := Art.octo(p, pose)
	if tex:
		ci.draw_set_transform_matrix(m)
		ci.draw_texture_rect(tex, rect, false)
	else:
		var s := rect.size.x / 100.0
		ci.draw_set_transform_matrix(m * Transform2D(0.0, Vector2(s, s), 0.0, rect.position))
		draw_octopus(ci, BODY[p], DARK[p], pose == "charged")


static func bezier(p: Array, seg := 14) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in seg + 1:
		var t := float(k) / seg
		var u := 1.0 - t
		out.append(p[0] * u * u * u + p[1] * 3.0 * u * u * t + p[2] * 3.0 * u * t * t + p[3] * t * t * t)
	return out


static func ellipse(c: Vector2, rx: float, ry: float, rot := 0.0, seg := 28) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in seg:
		var a := TAU * k / seg
		out.append(c + Vector2(cos(a) * rx, sin(a) * ry).rotated(rot))
	return out


static func fill_ellipse(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color, rot := 0.0) -> void:
	var pts := ellipse(c, rx, ry, rot)
	ci.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	ci.draw_polyline(pts, col, 1.0, true)


## Draws one octopus inside a 0..100 box. nervous = the "one away from exploding" face.
static func draw_octopus(ci: CanvasItem, body: Color, dark: Color, nervous := false) -> void:
	# tentacles: dark outline stroke, then body stroke on top
	for pass_i in 2:
		var col := dark if pass_i == 0 else body
		var w := 12.0 if pass_i == 0 else 7.5
		for t in TENTACLES:
			var pts := bezier(t)
			ci.draw_polyline(pts, col, w, true)
			ci.draw_circle(pts[0], w * 0.5, col, true, -1.0, true)
			ci.draw_circle(pts[pts.size() - 1], w * 0.5, col, true, -1.0, true)
	# head
	var head := PackedVector2Array()
	for seg in HEAD:
		var pts := bezier(seg, 12)
		pts.remove_at(pts.size() - 1)
		head.append_array(pts)
	ci.draw_colored_polygon(head, body)
	head.append(head[0])
	ci.draw_polyline(head, dark, 3.5, true)
	fill_ellipse(ci, Vector2(36, 26), 9, 5, Color(1, 1, 1, 0.4), deg_to_rad(-24))
	# eyes
	fill_ellipse(ci, Vector2(39, 45), 8.5, 10, Color.WHITE)
	fill_ellipse(ci, Vector2(61, 45), 8.5, 10, Color.WHITE)
	if nervous:
		ci.draw_circle(Vector2(39.5, 45), 3.6, PUPIL, true, -1.0, true)
		ci.draw_circle(Vector2(61.5, 45), 3.6, PUPIL, true, -1.0, true)
		ci.draw_circle(Vector2(41, 43.5), 1.3, Color.WHITE, true, -1.0, true)
		ci.draw_circle(Vector2(63, 43.5), 1.3, Color.WHITE, true, -1.0, true)
	else:
		ci.draw_circle(Vector2(40.5, 47.5), 5.2, PUPIL, true, -1.0, true)
		ci.draw_circle(Vector2(62.5, 47.5), 5.2, PUPIL, true, -1.0, true)
		ci.draw_circle(Vector2(42.6, 44.8), 1.9, Color.WHITE, true, -1.0, true)
		ci.draw_circle(Vector2(64.6, 44.8), 1.9, Color.WHITE, true, -1.0, true)
	# cheeks
	var cheek := CHEEK
	cheek.a = 0.95 if nervous else 0.75
	fill_ellipse(ci, Vector2(27, 57), 5.5, 3.2, cheek)
	fill_ellipse(ci, Vector2(73, 57), 5.5, 3.2, cheek)
	# mouth
	if nervous:
		var wavy := PackedVector2Array()
		for k in 9:
			var x := 44.0 + k * 1.5
			wavy.append(Vector2(x, 61.0 + sin(k * PI / 2.0) * 1.4))
		ci.draw_polyline(wavy, PUPIL, 2.4, true)
		# sweat drop
		var drop := PackedVector2Array([Vector2(80, 15)])
		for k in 13:
			var a := deg_to_rad(-15.0 + 210.0 * k / 12.0)
			drop.append(Vector2(80, 25) + Vector2(cos(a), sin(a)) * 4.5)
		ci.draw_colored_polygon(drop, Color("#9FE3F5"))
		drop.append(drop[0])
		ci.draw_polyline(drop, Color("#4BA9C9"), 1.4, true)
	else:
		var smile := PackedVector2Array()
		for k in 9:
			var t := k / 8.0
			smile.append(Vector2(46, 59).lerp(Vector2(50, 63.5), t).lerp(Vector2(50, 63.5).lerp(Vector2(54, 59), t), t))
		ci.draw_polyline(smile, PUPIL, 2.6, true)
