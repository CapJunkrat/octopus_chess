class_name BoardFx
extends RefCounted
## Effects layered over the board: flying octopi, ink splashes, bubble pops on placement,
## capture sparkles, the "Chain ×N" banner, the screen shake, the tutorial's win trophy and the
## puzzles' "wrong answer" cross. Board owns one, feeds it events
## and calls draw() from its _draw(). Uses the painted art when present (Art), shapes otherwise.

var time := 0.0
var _busy_until := 0.0
var _fx: Array[Dictionary] = []
var _combo_t0 := -10.0
var _combo_wave := 0
var _shake_t0 := -10.0
var _shake_mag := 0.0
var _trophy_t0 := -1.0  ## < 0: no trophy
var _cross_t0 := -1.0   ## < 0: no cross

enum Kind { FLYER, INK, DROP, BUBBLES, SPARKLE }


func clear() -> void:
	_fx.clear()
	_combo_t0 = -10.0
	_trophy_t0 = -1.0
	_cross_t0 = -1.0


## A big cross pops up over the board centre (a wrong puzzle answer) and stays until clear().
func cross() -> void:
	_cross_t0 = time
	_busy_until = maxf(_busy_until, time + 0.3)


## A trophy pops up over the board centre and stays until clear().
func trophy() -> void:
	_trophy_t0 = time
	_busy_until = maxf(_busy_until, time + 0.6)


func update(delta: float) -> void:
	time += delta
	var alive: Array[Dictionary] = []
	for f in _fx:
		if time - float(f["t0"]) < float(f["dur"]):
			alive.append(f)
	_fx = alive


func is_animating() -> bool:
	return time < _busy_until


func _add(kind: Kind, dur: float, a: Vector2, p := 0, b := Vector2.ZERO) -> void:
	_fx.append({"k": kind, "t0": time, "dur": dur, "a": a, "b": b, "p": p})
	_busy_until = maxf(_busy_until, time + dur)


## An octopus flying from a to b in `dur` seconds (one wave; long chains speed up).
func flyer(a: Vector2, b: Vector2, p: int, dur: float) -> void:
	_add(Kind.FLYER, dur, a, p, b)


## A cell bursting at a: painted ink splash, or a soft blob with droplets.
func splash(a: Vector2, p: int, cell_px: float) -> void:
	_add(Kind.INK, 0.42, a, p)
	if not Art.frames("fx_ink_red").is_empty():
		return  # the painted splash has its own droplets
	for k in 6:
		var ang := TAU * k / 6.0 + randf() * 0.6
		var dist := cell_px * (0.45 + randf() * 0.3)
		_add(Kind.DROP, 0.36, a, p, a + Vector2(cos(ang), sin(ang)) * dist)


## Bubbles popping where an octopus was placed (painted art only).
func bubbles(a: Vector2) -> void:
	if not Art.frames("fx_bubbles").is_empty():
		_add(Kind.BUBBLES, 0.5, a)


## Sparkle on a captured cell (painted art only).
func sparkle(a: Vector2) -> void:
	if Art.tex("fx_convert_star"):
		_add(Kind.SPARKLE, 0.45, a)


func combo(wave: int) -> void:
	_combo_t0 = time
	_combo_wave = wave
	_busy_until = maxf(_busy_until, time + 0.7)


func shake(wave: int) -> void:
	if wave < 3:
		return
	_shake_t0 = time
	_shake_mag = minf(1.0 + wave * 0.4, 5.0) * 2.0
	_busy_until = maxf(_busy_until, time + 0.14)


func shake_offset() -> Vector2:
	var u := (time - _shake_t0) / 0.14
	if u < 0.0 or u >= 1.0:
		return Vector2.ZERO
	return Vector2(sin(u * PI * 3.0), cos(u * PI * 3.0) * 0.5) * _shake_mag * (1.0 - u)


## Draws all effects. `banner_at` is where the chain banner is centred.
func draw(ci: CanvasItem, base: Vector2, cell_px: float, font: Font, banner_at: Vector2) -> void:
	ci.draw_set_transform(base)
	for f in _fx:  # ink and droplets under the flying octopi
		var kind: int = f["k"]
		if kind == Kind.INK or kind == Kind.DROP:
			_draw_one(ci, f, base, cell_px)
	for f in _fx:
		var kind: int = f["k"]
		if kind != Kind.INK and kind != Kind.DROP:
			_draw_one(ci, f, base, cell_px)
	_draw_banner(ci, base, cell_px, font, banner_at)
	_draw_trophy(ci, base, cell_px, banner_at)
	_draw_cross(ci, base, cell_px, banner_at)
	ci.draw_set_transform(Vector2.ZERO)


func _draw_cross(ci: CanvasItem, base: Vector2, cell_px: float, at: Vector2) -> void:
	if _cross_t0 < 0.0:
		return
	var u := clampf((time - _cross_t0) / 0.3, 0.0, 1.0)
	var s := lerpf(0.3, 1.1, u / 0.6) if u < 0.6 else lerpf(1.1, 1.0, (u - 0.6) / 0.4)
	var r := cell_px * 0.7 * s
	ci.draw_set_transform(base + at)
	for pass_i in 2:
		var col := OctoArt.PAPER if pass_i == 0 else OctoArt.RED_D
		var w := cell_px * (0.3 if pass_i == 0 else 0.2)
		ci.draw_line(Vector2(-r, -r), Vector2(r, r), Color(col, u), w, true)
		ci.draw_line(Vector2(r, -r), Vector2(-r, r), Color(col, u), w, true)


func _draw_trophy(ci: CanvasItem, base: Vector2, cell_px: float, at: Vector2) -> void:
	if _trophy_t0 < 0.0:
		return
	var u := clampf((time - _trophy_t0) / 0.5, 0.0, 1.0)
	var s := lerpf(0.0, 1.15, u / 0.7) if u < 0.7 else lerpf(1.15, 1.0, (u - 0.7) / 0.3)
	var rot := lerpf(-0.35, 0.1, u / 0.7) if u < 0.7 else lerpf(0.1, 0.0, (u - 0.7) / 0.3)
	ci.draw_set_transform(base)
	TrophyArt.draw_rays(ci, at, cell_px * 1.6, time, u)
	var size := cell_px * 1.5 * s
	var m := Transform2D(0.0, base) * Transform2D(rot, Vector2(size, size) / 100.0, 0.0, at) * Transform2D(0.0, -Vector2(50, 50))
	TrophyArt.draw(ci, m)


func _draw_one(ci: CanvasItem, f: Dictionary, base: Vector2, cell_px: float) -> void:
	var u := clampf((time - float(f["t0"])) / float(f["dur"]), 0.0, 1.0)
	var p: int = f["p"]
	var a: Vector2 = f["a"]
	var b: Vector2 = f["b"]
	ci.draw_set_transform(base)
	match int(f["k"]):
		Kind.FLYER:
			var e := u * u * (3.0 - 2.0 * u)
			var ctrl := (a + b) * 0.5 - Vector2(0, cell_px * 0.64)
			var pos := a.lerp(ctrl, e).lerp(ctrl.lerp(b, e), e)
			var sc := lerpf(0.55, 1.0, e / 0.5) if e < 0.5 else lerpf(1.0, 0.8, (e - 0.5) / 0.5)
			var rot := deg_to_rad(18.0 * signf(b.x - a.x) * sin(PI * e))
			var wp := cell_px * 0.56 * sc
			OctoArt.draw_pose(ci, Transform2D(0.0, base) * Transform2D(rot, pos),
				Rect2(Vector2(-wp, -wp) * 0.5, Vector2(wp, wp)), p, "fly")
		Kind.INK:
			var frames := Art.frames("fx_ink_red" if p == 0 else "fx_ink_blue")
			if not frames.is_empty():
				var s := cell_px * 1.7
				ci.draw_texture_rect(frames[mini(int(u * frames.size()), frames.size() - 1)], Rect2(a - Vector2(s, s) * 0.5, Vector2(s, s)), false)
				return
			var e := 1.0 - (1.0 - u) * (1.0 - u)
			var rad := cell_px * 0.85 * lerpf(0.25, 1.0, e)
			var alpha := 0.75 * (1.0 - u)
			var col: Color = OctoArt.BODY[p]
			ci.draw_circle(a, rad * 0.68, Color(col, alpha * 0.25), true, -1.0, true)
			ci.draw_circle(a, rad * 0.5, Color(col, alpha * 0.45), true, -1.0, true)
			ci.draw_circle(a, rad * 0.3, Color(col, alpha * 0.8), true, -1.0, true)
		Kind.DROP:
			var e := 1.0 - (1.0 - u) * (1.0 - u)
			ci.draw_circle(a.lerp(b, e), cell_px * 0.07 * (1.0 - 0.7 * e), Color(OctoArt.DARK[p], 1.0 - u), true, -1.0, true)
		Kind.BUBBLES:
			var frames := Art.frames("fx_bubbles")
			var s := cell_px * 1.3
			ci.draw_texture_rect(frames[mini(int(u * frames.size()), frames.size() - 1)], Rect2(a - Vector2(s, s) * 0.5, Vector2(s, s)), false)
		Kind.SPARKLE:
			var s := cell_px * lerpf(0.4, 1.25, 1.0 - (1.0 - u) * (1.0 - u))
			ci.draw_set_transform(base + a, u * 0.8, Vector2.ONE)
			ci.draw_texture_rect(Art.tex("fx_convert_star"), Rect2(-Vector2(s, s) * 0.5, Vector2(s, s)), false,
				Color(1, 1, 1, 1.0 - u * u))


func _draw_banner(ci: CanvasItem, base: Vector2, cell_px: float, font: Font, at: Vector2) -> void:
	var cu := (time - _combo_t0) / 0.7
	if cu < 0.0 or cu >= 1.0 or font == null:
		return
	var alpha := 1.0
	var s := 1.0
	var dy := 0.0
	if cu < 0.25:
		alpha = cu / 0.25
		s = lerpf(0.6, 1.1, cu / 0.25)
	elif cu < 0.7:
		s = lerpf(1.1, 1.0, (cu - 0.25) / 0.45)
	else:
		alpha = 1.0 - (cu - 0.7) / 0.3
		dy = -cell_px * 0.4 * (cu - 0.7) / 0.3
	var text := ci.tr("COMBO").format([_combo_wave])  # "Chain ×N" (i18n/strings.csv)
	var fs := int(minf(28.0 + _combo_wave * 3.0, 54.0) * 2.0)
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_set_transform(base + at + Vector2(0, dy), 0.0, Vector2(s, s))
	var pos := Vector2(-tw * 0.5, fs * 0.35)
	var dark := Color(OctoArt.FRAME_D, alpha)
	ci.draw_string_outline(font, pos + Vector2(0, 8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, dark)
	ci.draw_string(font, pos + Vector2(0, 8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, dark)
	ci.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, dark)
	ci.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, alpha))
