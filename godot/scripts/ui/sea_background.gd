class_name SeaBackground
extends Control
## The painted lagoon (or a gradient when the art is missing) with slowly rising bubbles.

## While a dialog covers the screen nothing is redrawn.
var frozen := false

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
	if not frozen:
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var art := Art.tex("background")
	if art:
		# cover the whole screen, keeping the picture's proportions
		var k := maxf(w / art.get_width(), h / art.get_height())
		var sz := art.get_size() * k
		draw_texture_rect(art, Rect2((size - sz) * 0.5, sz), false)
	else:
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
			PackedColorArray([OctoArt.SEA_HI, OctoArt.SEA_HI, OctoArt.SEA_LO, OctoArt.SEA_LO]))
	for b in _bubbles:
		var y := h + 30.0 - fposmod(_t * b.y + b.w, h + 60.0)
		var x := b.x * w + sin(_t * 0.8 + b.w) * 8.0
		draw_circle(Vector2(x, y), b.z, Color(1, 1, 1, 0.22), true, -1.0, true)
		draw_circle(Vector2(x - b.z * 0.3, y - b.z * 0.3), b.z * 0.28, Color(1, 1, 1, 0.45), true, -1.0, true)
