extends SceneTree
## Turns the generated art in art_source/ (repo root) into game-ready PNGs in assets/art/:
## removes the baked-in backgrounds (white, or a fake "transparency" checkerboard), cuts
## sprite strips into frames, crops and resizes. Re-run after replacing any source image:
##   godot --headless --script res://tools/process_art.gd
## Missing source files are skipped.

const SRC := "res://../art_source/"
const OUT := "res://assets/art/"
const ICON_INK := Color("#143F46")


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for color in ["red", "blue"]:
		for pose in ["idle", "charged", "fly", "win", "sad"]:
			_sticker("octo_%s_%s" % [color, pose], 384)
	_sticker("logo_octopi", 1024, false)
	for icon in ["home", "restart", "settings", "sound_off", "sound_on", "undo"]:
		_icon("icon_" + icon)
	for tile in ["tile_empty", "tile_red", "tile_blue"]:
		_tile(tile)
	_frame("board_frame")
	_strip("fx_ink_red", 256)
	_strip("fx_ink_blue", 256)
	_strip("fx_bubbles", 256)
	_star("fx_convert_star")
	_background("background")
	quit()


# ---------------------------------------------------------------- per kind

## Character on white with a white sticker border: remove everything white connected to the edge.
func _sticker(name: String, size: int, square := true) -> void:
	var img := _load(name)
	if img == null:
		return
	img = _fit(img, size * 4 / 3)
	_flood_clear(img, func(c: Color) -> bool: return _lum(c) > 0.86 and _chroma(c) < 0.10)
	_soften_edges(img, Color.WHITE)
	img = _crop(img, 0.03, square)
	_save(_fit(img, size), name)


## Dark line icon on white / checkerboard: alpha from darkness, ink colour from the palette.
func _icon(name: String) -> void:
	var img := _load(name)
	if img == null:
		return
	img = _fit(img, 256)
	for y in img.get_height():
		for x in img.get_width():
			var a := clampf((0.80 - _lum(img.get_pixel(x, y))) / 0.50, 0.0, 1.0)
			img.set_pixel(x, y, Color(ICON_INK, a))
	img = _crop(img, 0.06, true)
	_save(_fit(img, 128), name)


## Pastel tile on a neutral checkerboard: remove the neutral light pixels around it.
func _tile(name: String) -> void:
	var img := _load(name)
	if img == null:
		return
	img = _fit(img, 512)
	_flood_clear(img, func(c: Color) -> bool: return _lum(c) > 0.80 and _chroma(c) < 0.035)
	_soften_edges(img, Color.WHITE)
	img = _crop(img, 0.0, true)
	_save(_fit(img, 256), name)


## Frame drawn over a checkerboard both outside and inside: clear both, keep the rim.
func _frame(name: String) -> void:
	var img := _load(name)
	if img == null:
		return
	img = _fit(img, 600)
	var is_bg := func(c: Color) -> bool: return _lum(c) > 0.80 and _chroma(c) < 0.05
	_flood_clear(img, is_bg)
	_flood_clear(img, is_bg, Vector2i(img.get_width() / 2, img.get_height() / 2))
	_soften_edges(img, Color.WHITE)
	img = _crop(img, 0.0, false, 0.5)  # exact: the frame is stretched as a 9-slice
	_save(_fit(img, 440), name)


## Sprite strip with dark divider lines between frames of uneven width: find the dividers,
## key out the checkerboard, and lay the frames out again as equal square cells of `cell` px.
func _strip(name: String, cell: int) -> void:
	var img := _load(name)
	if img == null:
		return
	var w := img.get_width()
	var h := img.get_height()
	var dividers: Array[int] = []
	for x in w:
		var dark := 0
		for y in range(0, h, 4):
			var c := img.get_pixel(x, y)
			if _lum(c) < 0.55 and _chroma(c) < 0.14:
				dark += 1
		if dark > (h / 4) * 0.8:
			dividers.append(x)
	var cuts: Array[int] = [0]
	for x in dividers:
		if x - cuts[-1] > 20:
			cuts.append(x)
		else:
			cuts[-1] = x  # extend a divider several pixels wide
	if w - cuts[-1] > 20:
		cuts.append(w)
	var frames := []
	for k in cuts.size() - 1:
		var x0 := cuts[k] + 4
		var x1 := cuts[k + 1] - 4
		if x1 - x0 < 20:
			continue
		var f := img.get_region(Rect2i(x0, 4, x1 - x0, h - 8))
		f.convert(Image.FORMAT_RGBA8)
		for y in f.get_height():
			for x in f.get_width():
				var c := f.get_pixel(x, y)
				var ch := _chroma(c)
				if _lum(c) > 0.70 and ch < 0.10:
					c.a = clampf((ch - 0.05) / 0.05, 0.0, 1.0)
					f.set_pixel(x, y, c)
		frames.append(f)
	var size := 0
	for f: Image in frames:
		size = maxi(size, maxi(f.get_width(), f.get_height()))
	var out := Image.create(cell * frames.size(), cell, false, Image.FORMAT_RGBA8)
	for k in frames.size():
		var f: Image = frames[k]
		var sq := Image.create(size, size, false, Image.FORMAT_RGBA8)
		sq.blit_rect(f, Rect2i(Vector2i.ZERO, f.get_size()), Vector2i((size - f.get_width()) / 2, (size - f.get_height()) / 2))
		sq.resize(cell, cell, Image.INTERPOLATE_LANCZOS)
		out.blit_rect(sq, Rect2i(0, 0, cell, cell), Vector2i(k * cell, 0))
	print("%s: %d frames" % [name, frames.size()])
	_save(out, name)


## Glowing star on a grey checkerboard: keep what is brighter or warmer than the checkerboard.
func _star(name: String) -> void:
	var img := _load(name)
	if img == null:
		return
	img = _fit(img, 512)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var warm := clampf((c.r - c.b) * 3.0, 0.0, 1.0)
			var bright := clampf((_lum(c) - 0.86) / 0.12, 0.0, 1.0)
			c.a = maxf(warm, bright)
			img.set_pixel(x, y, c)
	img = _crop(img, 0.04, true)
	_save(_fit(img, 256), name)


func _background(name: String) -> void:
	var img := _load(name)
	if img != null:
		_save(img, name)


# ---------------------------------------------------------------- helpers

func _load(name: String) -> Image:
	var path := ProjectSettings.globalize_path(SRC + name + ".png")
	if not FileAccess.file_exists(path):
		print("skip %s (no source)" % name)
		return null
	var img := Image.load_from_file(path)
	img.convert(Image.FORMAT_RGBA8)
	return img


func _save(img: Image, name: String) -> void:
	img.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	print("wrote %s %dx%d" % [name, img.get_width(), img.get_height()])


func _lum(c: Color) -> float:
	return 0.299 * c.r + 0.587 * c.g + 0.114 * c.b


func _chroma(c: Color) -> float:
	return maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))


## Scales so the longer side is `size` (only shrinks).
func _fit(img: Image, size: int) -> Image:
	var s := float(size) / maxi(img.get_width(), img.get_height())
	if s < 1.0:
		img.resize(maxi(1, int(img.get_width() * s)), maxi(1, int(img.get_height() * s)), Image.INTERPOLATE_LANCZOS)
	return img


## Makes transparent every pixel matching is_bg that is connected to the image border
## (or to `seed` when given).
func _flood_clear(img: Image, is_bg: Callable, seed := Vector2i(-1, -1)) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var seen := PackedByteArray()
	seen.resize(w * h)
	var stack: Array[int] = []
	if seed.x >= 0:
		stack.append(seed.y * w + seed.x)
	else:
		for x in w:
			stack.append(x)
			stack.append((h - 1) * w + x)
		for y in h:
			stack.append(y * w)
			stack.append(y * w + w - 1)
	while not stack.is_empty():
		var i: int = stack.pop_back()
		if seen[i]:
			continue
		seen[i] = 1
		var x := i % w
		var y := i / w
		var c := img.get_pixel(x, y)
		if c.a == 0.0 and seed.x < 0:
			pass
		elif not is_bg.call(c):
			continue
		img.set_pixel(x, y, Color(c, 0.0))
		if x > 0: stack.append(i - 1)
		if x < w - 1: stack.append(i + 1)
		if y > 0: stack.append(i - w)
		if y < h - 1: stack.append(i + w)


## Anti-aliased edge: opaque pixels next to a cleared one lose the background colour they were
## blended with ("colour to alpha" against `bg`).
func _soften_edges(img: Image, bg: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var edge: Array[Vector2i] = []
	for y in h:
		for x in w:
			if img.get_pixel(x, y).a == 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var p: Vector2i = Vector2i(x, y) + d
				if p.x >= 0 and p.y >= 0 and p.x < w and p.y < h and img.get_pixelv(p).a == 0.0:
					edge.append(Vector2i(x, y))
					break
	for p in edge:
		var c := img.get_pixelv(p)
		var a := maxf(maxf((bg.r - c.r) / maxf(bg.r, 0.001), (bg.g - c.g) / maxf(bg.g, 0.001)), (bg.b - c.b) / maxf(bg.b, 0.001))
		a = clampf(a * 1.4, 0.0, 1.0)
		if a <= 0.01:
			img.set_pixelv(p, Color(c, 0.0))
			continue
		var r := (c.r - (1.0 - a) * bg.r) / a
		var g := (c.g - (1.0 - a) * bg.g) / a
		var b := (c.b - (1.0 - a) * bg.b) / a
		img.set_pixelv(p, Color(clampf(r, 0, 1), clampf(g, 0, 1), clampf(b, 0, 1), a))


func _solid_rect(img: Image, min_alpha: float) -> Rect2i:
	var x0 := img.get_width()
	var y0 := img.get_height()
	var x1 := -1
	var y1 := -1
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a >= min_alpha:
				x0 = mini(x0, x)
				y0 = mini(y0, y)
				x1 = maxi(x1, x)
				y1 = maxi(y1, y)
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1) if x1 >= 0 else Rect2i()


## Crops to the visible pixels plus `pad` (fraction of the larger side); square centres it.
## min_alpha > 0 ignores fainter pixels when finding the edges.
func _crop(img: Image, pad: float, square: bool, min_alpha := 0.0) -> Image:
	var used := img.get_used_rect() if min_alpha <= 0.0 else _solid_rect(img, min_alpha)
	if used.size == Vector2i.ZERO:
		return img
	var p := int(maxi(used.size.x, used.size.y) * pad)
	var size := used.size + Vector2i(p, p) * 2
	if square:
		var s := maxi(size.x, size.y)
		size = Vector2i(s, s)
	var out := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	out.blit_rect(img, used, (size - used.size) / 2)
	return out
