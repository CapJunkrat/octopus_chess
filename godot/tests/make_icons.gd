extends SceneTree
## Rasterises the SVG icons into the PNG sizes the Android export wants.
## godot --headless --script res://tests/make_icons.gd

func _init() -> void:
	_png("res://icon.svg", 192, "res://assets/icons/icon_192.png")
	_png("res://assets/icons/icon_fg.svg", 432, "res://assets/icons/icon_fg_432.png")
	_png("res://assets/icons/icon_bg.svg", 432, "res://assets/icons/icon_bg_432.png")
	quit()

func _png(src: String, px: int, dst: String) -> void:
	var text := FileAccess.get_file_as_string(src)
	var img := Image.new()
	var native := 512.0 if src == "res://icon.svg" else 432.0
	var err := img.load_svg_from_string(text, px / native)
	print(dst, " ", err, " ", img.get_size())
	img.save_png(ProjectSettings.globalize_path(dst))
