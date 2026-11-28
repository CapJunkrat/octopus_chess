class_name Widgets
extends RefCounted
## Small custom-drawn controls used by the HUD.


## A single octopus icon (vector), optionally bobbing.
class OctoIcon extends Control:
	var player := 0:
		set(v):
			player = v
			queue_redraw()
	var nervous := false:
		set(v):
			nervous = v
			queue_redraw()
	var bob := false
	var _t := 0.0

	func _init(p := 0, px := 52.0) -> void:
		player = p
		custom_minimum_size = Vector2(px, px)
		mouse_filter = MOUSE_FILTER_IGNORE
		size_flags_vertical = SIZE_SHRINK_CENTER

	func _process(delta: float) -> void:
		if bob:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var s := minf(size.x, size.y) / 100.0
		var off := Vector2.ZERO
		if bob:
			off.y = -sin(_t * TAU / 1.6) * s * 4.0
		draw_set_transform((size - Vector2(100, 100) * s) * 0.5 + off, 0.0, Vector2(s, s))
		OctoArt.draw_octopus(self, OctoArt.BODY[player], OctoArt.DARK[player], nervous)


## Draws one octopus into a SubViewport so it can be baked to a texture.
class OctoPainter extends Node2D:
	var player := 0
	var nervous := false
	var px := 256.0

	func _init(p := 0, nerv := false, p_px := 256.0) -> void:
		player = p
		nervous = nerv
		px = p_px

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(px, px) / 100.0)
		OctoArt.draw_octopus(self, OctoArt.BODY[player], OctoArt.DARK[player], nervous)


## Red vs blue octopus-count bar.
class ScoreBar extends Control:
	var ratio := 0.5
	var _shown := 0.5

	func _init() -> void:
		custom_minimum_size = Vector2(0, 32)
		size_flags_horizontal = SIZE_EXPAND_FILL
		size_flags_vertical = SIZE_SHRINK_CENTER
		mouse_filter = MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if absf(_shown - ratio) > 0.001:
			_shown = lerpf(_shown, ratio, minf(1.0, delta * 12.0))
			queue_redraw()

	func _draw() -> void:
		var rad := int(size.y * 0.5)
		var blue := StyleBoxFlat.new()
		blue.bg_color = OctoArt.BLUE
		blue.set_corner_radius_all(rad)
		draw_style_box(blue, Rect2(Vector2.ZERO, size))
		var w := size.x * _shown
		if w > 1.0:
			var red := StyleBoxFlat.new()
			red.bg_color = OctoArt.RED
			red.corner_radius_top_left = rad
			red.corner_radius_bottom_left = rad
			draw_style_box(red, Rect2(0, 0, w, size.y))
			if w < size.x - 1.0:
				draw_line(Vector2(w, 3), Vector2(w, size.y - 3), OctoArt.PAPER, 4.0)
		var outline := StyleBoxFlat.new()
		outline.draw_center = false
		outline.set_border_width_all(4)
		outline.border_color = OctoArt.FRAME_D
		outline.set_corner_radius_all(rad)
		outline.anti_aliasing = true
		draw_style_box(outline, Rect2(Vector2.ZERO, size))


## Line icon drawn on top of an icon button.
class IconGlyph extends Control:
	var kind := "sound":
		set(v):
			kind = v
			queue_redraw()

	func _init(k := "sound") -> void:
		kind = k
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s := minf(size.x, size.y) * 0.5 / 24.0
		draw_set_transform((size - Vector2(24, 24) * s) * 0.5, 0.0, Vector2(s, s))
		var c := OctoArt.FRAME_D
		var w := 2.6
		match kind:
			"sound", "muted":
				draw_polyline(PackedVector2Array([Vector2(4, 9), Vector2(8, 9), Vector2(13, 5), Vector2(13, 19), Vector2(8, 15), Vector2(4, 15), Vector2(4, 9)]), c, w, true)
				if kind == "sound":
					draw_arc(Vector2(13, 12), 4.5, -PI / 3.0, PI / 3.0, 12, c, w, true)
					draw_arc(Vector2(13, 12), 8.5, -PI / 3.0, PI / 3.0, 16, c, w, true)
				else:
					draw_line(Vector2(17, 9), Vector2(22, 15), c, w, true)
					draw_line(Vector2(22, 9), Vector2(17, 15), c, w, true)
			"settings":
				draw_line(Vector2(4, 7), Vector2(13.5, 7), c, w, true)
				draw_line(Vector2(18.5, 7), Vector2(20, 7), c, w, true)
				draw_line(Vector2(4, 17), Vector2(7.5, 17), c, w, true)
				draw_line(Vector2(12.5, 17), Vector2(20, 17), c, w, true)
				draw_arc(Vector2(16, 7), 2.4, 0, TAU, 16, c, w, true)
				draw_arc(Vector2(10, 17), 2.4, 0, TAU, 16, c, w, true)


## Shallow-water gradient with slowly rising bubbles.
class SeaBackground extends Control:
	var _t := 0.0
	var _bubbles: Array[Vector4] = []  # x fraction, speed, radius, phase

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for k in 14:
			_bubbles.append(Vector4(rng.randf(), rng.randf_range(18, 45), rng.randf_range(4, 13), rng.randf() * 2000.0))

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
			PackedColorArray([OctoArt.SEA_HI, OctoArt.SEA_HI, OctoArt.SEA_LO, OctoArt.SEA_LO]))
		for b in _bubbles:
			var y := h + 30.0 - fposmod(_t * b.y + b.w, h + 60.0)
			var x := b.x * w + sin(_t * 0.8 + b.w) * 8.0
			draw_circle(Vector2(x, y), b.z, Color(1, 1, 1, 0.22), true, -1.0, true)
			draw_circle(Vector2(x - b.z * 0.3, y - b.z * 0.3), b.z * 0.28, Color(1, 1, 1, 0.45), true, -1.0, true)


## Tiny 3x3 diagram with one highlighted cell (corner / edge / middle) for the tutorial chips.
class MiniGrid extends Control:
	var lit := 0

	func _init(p_lit := 0) -> void:
		lit = p_lit
		custom_minimum_size = Vector2(40, 40)
		mouse_filter = MOUSE_FILTER_IGNORE
		size_flags_horizontal = SIZE_SHRINK_CENTER

	func _draw() -> void:
		var s := 12.0
		var g := 2.0
		var o := (size - Vector2(3, 3) * s - Vector2(2, 2) * g) * 0.5
		for k in 9:
			var col := OctoArt.RED if k == lit else Color(OctoArt.FRAME_D, 0.16)
			var sb := StyleBoxFlat.new()
			sb.bg_color = col
			sb.set_corner_radius_all(3)
			draw_style_box(sb, Rect2(o + Vector2(k % 3, k / 3) * (s + g), Vector2(s, s)))


## Step progress dots: the current step is a wider pill.
class StepDots extends Control:
	var count := 7:
		set(v):
			count = v
			queue_redraw()
	var current := 0:
		set(v):
			current = v
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(150, 20)
		mouse_filter = MOUSE_FILTER_IGNORE
		size_flags_vertical = SIZE_SHRINK_CENTER

	func _draw() -> void:
		var x := 0.0
		var y := size.y * 0.5
		for k in count:
			var w := 32.0 if k == current else 12.0
			var sb := StyleBoxFlat.new()
			sb.bg_color = OctoArt.FRAME_D if k == current else Color(OctoArt.FRAME_D, 0.2)
			sb.set_corner_radius_all(6)
			draw_style_box(sb, Rect2(x, y - 6.0, w, 12.0))
			x += w + 8.0
