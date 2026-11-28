class_name SafeArea
extends RefCounted
## Screen margins that keep content clear of notches and system bars (phones only).


## Applies the margins to every MarginContainer in `margins` (in canvas units). `sides` is the
## left / right margin (0 for screens whose art runs to the screen edges).
static func apply(viewport: Viewport, margins: Array, sides := 28) -> void:
	var top := 20.0
	var bottom := 24.0
	if OS.has_feature("mobile"):
		var win := DisplayServer.window_get_size()
		var safe := DisplayServer.get_display_safe_area()
		if win.x > 0:
			var k := viewport.get_visible_rect().size.x / float(win.x)
			top += maxf(0.0, safe.position.y) * k
			bottom += maxf(0.0, win.y - safe.end.y) * k
	for m: MarginContainer in margins:
		m.add_theme_constant_override("margin_top", int(top))
		m.add_theme_constant_override("margin_bottom", int(bottom))
		m.add_theme_constant_override("margin_left", sides)
		m.add_theme_constant_override("margin_right", sides)
