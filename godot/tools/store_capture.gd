extends Node
## Store materials for TapTap, rendered from the game itself (needs a window, not --headless):
##   godot res://tools/store_capture.tscn -- art     icon 512, banner 1920x1080, cover 1800x1800,
##                                                   and the Android launcher icons
##   godot res://tools/store_capture.tscn -- promo   only the banner and the cover
##   godot res://tools/store_capture.tscn -- shots   5 screenshots, 1080x1920
##   godot --write-movie <scratch>/m.png --fixed-fps 30 res://tools/store_capture.tscn -- video 30
##                                                   720x1280 frames into build/taptap/frames/ (the
##                                                   movie writer only supplies the audio, m.wav)
## Then tools/encode_video.swift turns the frames + audio into an mp4.
## The real main scene runs inside an offscreen SubViewport, so sizes do not depend on the monitor.

const OUT := "res://../build/taptap/"
const BASE := Vector2i(720, 1280)  ## the game's design size

var _vp: SubViewport
var main: Control


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "shots"
	DirAccess.make_dir_recursive_absolute(_abs(OUT))
	Settings.path = "user://store_capture_settings.cfg"
	SaveGame.path = "user://store_capture_save.json"
	Settings.reset_defaults()
	Settings.tut_done = true
	Settings.lang_pref = "zh"
	Settings.apply_locale()
	Settings.mode = GameTypes.Mode.VS_AI
	match mode:
		"art":
			await _art()
			await _promo()
		"promo":
			await _promo()
		"video":
			await _video(float(args[1]) if args.size() > 1 else 30.0)
		_:
			await _shots()
	SaveGame.clear()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	get_tree().quit()


func _abs(res_path: String) -> String:
	return ProjectSettings.globalize_path(res_path).simplify_path()


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _frame() -> void:
	await RenderingServer.frame_post_draw


## The game, rendered at `pixels` with the 720x1280 layout scaled to fit.
func _start_game(pixels: Vector2i) -> void:
	_vp = SubViewport.new()
	_vp.size = pixels
	_vp.size_2d_override = BASE
	_vp.size_2d_override_stretch = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.msaa_2d = Viewport.MSAA_4X
	add_child(_vp)
	main = load("res://scenes/main.tscn").instantiate()
	_vp.add_child(main)
	await _wait(1.2)


func _grab(name: String) -> void:
	await _frame()
	var img := _vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png(_abs(OUT + "4_screenshots/" + name + ".png"))
	print("screenshot ", name, " ", img.get_size())


## A mid-game position: `moves` easy-AI moves from an empty board (deterministic).
func _midgame(rows: int, cols: int, moves: int, seed: int) -> GameSession:
	var ses := GameSession.new(rows, cols)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	while ses.moves < moves and not ses.over:
		ses.play(ses.rules.ai_choose(ses.st, ses.cur, ses.moves, rng, GameTypes.Level.EASY))
	return ses


## The legal move for the side to move that sets off the longest chain without ending the game.
func _best_chain_move(ses: GameSession) -> int:
	var best := -1
	var best_w := -1
	for i in ses.rules.n:
		if not ses.is_legal(i):
			continue
		var s := ses.st.copy()
		var r := ses.rules.sim_move(s, i, ses.cur, ses.moves + 1)
		if not r["win"] and int(r["waves"]) > best_w:
			best_w = r["waves"]
			best = i
	return best


# ---------------------------------------------------------------- screenshots

func _shots() -> void:
	DirAccess.make_dir_recursive_absolute(_abs(OUT + "4_screenshots"))
	SaveGame.write(_midgame(9, 6, 24, 7), GameTypes.Mode.VS_AI, 1, GameTypes.Level.MEDIUM)  # "Continue" on home
	await _start_game(Vector2i(1080, 1920))
	await _grab("1_home")

	main.flow.start_tutorial()
	main.tutorial.show_step(0)  # corner lesson
	await _wait(0.9)
	await _grab("2_tutorial")

	# a mid-game position where red's best move sets off a long chain; grab mid-chain
	var ses: GameSession = null
	var cell := -1
	var best_w := -1
	for seed in range(1, 200):
		for moves in [44, 50, 56]:  # even: red (the player) to move
			var cand := _midgame(9, 6, moves, seed)
			if cand.over or cand.cur != 0:
				continue
			var c := _best_chain_move(cand)
			var probe := cand.st.copy()
			var w := int(cand.rules.sim_move(probe, c, 0, cand.moves + 1)["waves"]) if c >= 0 else -1
			if w > best_w:
				best_w = w
				ses = cand
				cell = c
		if best_w >= 7:
			break
	print("chain shot: %d waves" % best_w)
	main.match_ctl.ai_side = 1
	main.match_ctl.ai_level = GameTypes.Level.MEDIUM
	main.flow._start_match(ses, GameTypes.Mode.VS_AI, 1, GameTypes.Level.MEDIUM)
	await _wait(0.5)
	main.board.cell_tapped.emit(cell)
	await _wait(0.75)
	await _grab("3_chain")
	await _wait(3.0)

	# the win screen: one burst from wiping out blue
	var win := GameSession.new(9, 6)
	win.load_seed([[0, 0, 1], [1, 1, 1], [7, 0, 2], [13, 0, 1], [20, 0, 1]])
	win.moves = 6
	main.flow._start_match(win, GameTypes.Mode.VS_AI, 1, GameTypes.Level.MEDIUM)
	await _wait(0.4)
	main.board.cell_tapped.emit(0)
	await _wait(1.6)
	await _grab("4_win")

	main.flow._start_match(_midgame(12, 8, 70, 3), GameTypes.Mode.VS_AI, 1, GameTypes.Level.HARD)
	await _wait(0.8)
	await _grab("5_big_board")


# ---------------------------------------------------------------- video

func _video(seconds: float) -> void:
	var dir := OUT + "frames/"
	DirAccess.make_dir_recursive_absolute(_abs(dir))
	for f in DirAccess.get_files_at(_abs(dir)):
		DirAccess.remove_absolute(_abs(dir) + "/" + f)
	await _start_game(BASE)
	var frames := int(seconds * 30.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var tap_at := -1
	var k := 0
	# 2.5 s on the home screen, then a mid-game vs the AI. The player's (red) moves are picked by
	# the hard AI but tapped through the board like a person, after a short "thinking" pause, so
	# the HUD shows what a player sees ("your move"); blue is the real AI opponent.
	while k < frames:
		if k == 75:
			main.flow._start_match(_midgame(9, 6, 36, 11), GameTypes.Mode.VS_AI, 1, GameTypes.Level.MEDIUM)
		var m: MatchController = main.match_ctl
		if k > 75 and m.is_human_turn():
			if tap_at < 0:
				tap_at = k + 20 + rng.randi_range(0, 12)
			elif k >= tap_at:
				var ses := m.session
				main.board.cell_tapped.emit(ses.rules.ai_choose(ses.st, 0, ses.moves, rng, GameTypes.Level.HARD))
				tap_at = -1
		await _frame()
		var img := _vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.save_png(_abs(dir) + "/f%05d.png" % k)
		k += 1
	print("video frames: ", frames)


# ---------------------------------------------------------------- icon, banner, cover

func _canvas(size: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.msaa_2d = Viewport.MSAA_4X
	add_child(vp)
	return vp


func _tex(vp: Node, tex: Texture2D, rect: Rect2, mode := TextureRect.STRETCH_KEEP_ASPECT_COVERED) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = mode
	t.position = rect.position
	t.size = rect.size
	vp.add_child(t)
	return t


func _text(vp: Node, text: String, font: Font, size: int, rect: Rect2, outline := 0) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", OctoArt.FRAME_D)
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", Color.WHITE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = rect.position
	l.size = rect.size
	vp.add_child(l)


func _save_canvas(vp: SubViewport, path: String, jpg := false) -> void:
	await _frame()
	await _frame()
	var img := vp.get_texture().get_image()
	if jpg:
		img.convert(Image.FORMAT_RGB8)
		img.save_jpg(_abs(path), 0.92)
	else:
		img.save_png(_abs(path))
	print("wrote ", path.get_file(), " ", img.get_size())
	vp.queue_free()


func _art() -> void:
	for d in ["2_icon", "3_banner"]:
		DirAccess.make_dir_recursive_absolute(_abs(OUT + d))
	var bg := Art.tex("background")
	var red := Art.octo(0, "idle")

	# icon: the red octopus on the lagoon (store icon and Android launcher icons)
	var icon := _canvas(Vector2i(512, 512))
	icon.transparent_bg = false
	_tex(icon, bg, Rect2(0, 0, 512, 512))
	_tex(icon, red, Rect2(56, 62, 400, 400), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	await _save_canvas(icon, OUT + "2_icon/icon-512.png")
	var store_icon := Image.load_from_file(_abs(OUT + "2_icon/icon-512.png"))
	var i192 := store_icon.duplicate()
	i192.resize(192, 192, Image.INTERPOLATE_LANCZOS)
	i192.save_png(_abs("res://assets/icons/icon_192.png"))
	var fg := _canvas(Vector2i(432, 432))  # adaptive icon: keep the octopus inside the safe zone
	_tex(fg, red, Rect2(96, 100, 240, 240), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	await _save_canvas(fg, "res://assets/icons/icon_fg_432.png")
	var bgc := _canvas(Vector2i(432, 432))
	bgc.transparent_bg = false
	_tex(bgc, bg, Rect2(0, 0, 432, 432))
	await _save_canvas(bgc, "res://assets/icons/icon_bg_432.png")


## Banner and cover. TapTap review: promo images show only the full title "章鱼棋", no subtitle
## or slogan.
func _promo() -> void:
	DirAccess.make_dir_recursive_absolute(_abs(OUT + "3_banner"))
	var bg := Art.tex("background")
	var zh: Font = load("res://ui/fonts/font_zh.tres")
	# banner 1920x1080: lagoon, title in the middle, an octopus on each side
	var banner := _canvas(Vector2i(1920, 1080))
	banner.transparent_bg = false
	_tex(banner, bg, Rect2(0, 0, 1920, 1080))
	_tex(banner, Art.octo(0, "win"), Rect2(70, 330, 520, 520), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	_tex(banner, Art.octo(1, "win"), Rect2(1330, 330, 520, 520), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	_text(banner, "章鱼棋", zh, 220, Rect2(600, 290, 720, 500), 24)
	await _save_canvas(banner, OUT + "3_banner/banner-1920x1080.jpg", true)

	# cover 1800x1800: title on top, the two octopi facing off
	var cover := _canvas(Vector2i(1800, 1800))
	cover.transparent_bg = false
	_tex(cover, bg, Rect2(0, 0, 1800, 1800))
	_text(cover, "章鱼棋", zh, 340, Rect2(150, 200, 1500, 460), 32)
	_tex(cover, Art.octo(0, "idle"), Rect2(150, 760, 740, 740), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	_tex(cover, Art.octo(1, "idle"), Rect2(910, 760, 740, 740), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	await _save_canvas(cover, OUT + "3_banner/cover-1800x1800.jpg", true)
