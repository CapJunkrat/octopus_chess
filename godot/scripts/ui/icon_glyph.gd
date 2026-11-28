@tool
class_name IconGlyph
extends Control
## Line icon drawn on top of an icon button.

@export_enum("sound", "muted", "settings", "home") var kind := "sound":
	set(v):
		kind = v
		queue_redraw()


func _init(k := "sound") -> void:
	kind = k
	mouse_filter = MOUSE_FILTER_IGNORE


## Painted icon for each kind (assets/art); the line drawing below is the fallback.
const ART := {"sound": "icon_sound_on", "muted": "icon_sound_off", "settings": "icon_settings", "home": "icon_home"}


func _draw() -> void:
	var art := Art.tex(ART.get(kind, ""))
	if art:
		var side := minf(size.x, size.y) * 0.52
		draw_texture_rect(art, Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side)), false)
		return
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
		"home":
			draw_polyline(PackedVector2Array([Vector2(3.5, 11.5), Vector2(12, 4), Vector2(20.5, 11.5)]), c, w, true)
			draw_polyline(PackedVector2Array([Vector2(6, 10), Vector2(6, 20), Vector2(18, 20), Vector2(18, 10)]), c, w, true)
			draw_polyline(PackedVector2Array([Vector2(10, 20), Vector2(10, 14.5), Vector2(14, 14.5), Vector2(14, 20)]), c, w, true)
		"settings":
			draw_line(Vector2(4, 7), Vector2(13.5, 7), c, w, true)
			draw_line(Vector2(18.5, 7), Vector2(20, 7), c, w, true)
			draw_line(Vector2(4, 17), Vector2(7.5, 17), c, w, true)
			draw_line(Vector2(12.5, 17), Vector2(20, 17), c, w, true)
			draw_arc(Vector2(16, 7), 2.4, 0, TAU, 16, c, w, true)
			draw_arc(Vector2(10, 17), 2.4, 0, TAU, 16, c, w, true)
