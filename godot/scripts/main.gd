extends Control
## Game flow (turns, wave-by-wave chain resolution, AI, undo), the first-run tutorial,
## HUD, overlays and language. Rules live in GameRules, drawing in Board, sound in Sfx.
## Mirrors the UI <script> block of web_demo/game.html. Strings live in i18n/strings.csv.

const WAVE_S := 0.2
const AI_DELAY := 0.4
const SETTINGS_PATH := "user://settings.cfg"
const SIZES := {"5x8": Vector2i(5, 8), "6x9": Vector2i(6, 9), "8x12": Vector2i(8, 12)}
const LEVEL_KEYS := {"easy": "EASY", "medium": "MEDIUM", "hard": "HARD"}
## First-run tutorial, played on the real board shrunk to 3x3 (4 corners, 4 edges, 1 middle).
## Cells: 0 1 2 / 3 4 5 / 6 7 8. seed = [cell, player, count]. Text keys: TUT_<id>_TITLE/_PRE/_POST.
const TUT := [
	{"id": "CAP"},
	{"id": "CORNER", "seed": [[0, 0, 1]], "target": 0},
	{"id": "EDGE", "seed": [[1, 0, 2]], "target": 1},
	{"id": "CENTER", "seed": [[4, 0, 3]], "target": 4},
	{"id": "CAPTURE", "seed": [[3, 0, 2], [4, 1, 2], [0, 1, 1], [8, 1, 1]], "target": 3},
	{"id": "DONE"},
	{"id": "PRACTICE"},  # a real game vs the "tutor" AI, with hints
]

var rules: GameRules
var st: GameRules.State
var rows := 9
var cols := 6
var mode := "ai"
var level := "medium"
var lang_pref := "auto"  # auto | zh | en
var lang := "zh"
var cur := 0
var moves := 0
var phase := "idle"  # idle | chain | think
var over := false
var winner := -1
var history: Array[Dictionary] = []
var max_chain := 0
var gen := 0
var muted := false
var tut_done := false
## Dev/demo: `godot -- --autoplay` lets the AI play both sides.
var autoplay := "--autoplay" in OS.get_cmdline_user_args()

# tutorial state
var tut_on := false
var tut_step := 0
var tut_tapped := false
var tut_practice := false
var tut_prev := Vector2i(6, 9)
var _hint_key := ""

var _rng := RandomNumberGenerator.new()
var _think_t := 0.0
var _pending := {}
var _toast_tween: Tween
var _i18n: Array = []  # [control, key] pairs re-translated on language change

var font_zh: FontVariation
var font_en: FontVariation
var font_num: FontVariation
var sfx: Sfx
var board: Board
var margin: MarginContainer
var brand_lbl: Label
var tag_panel: PanelContainer
var red_n: Label
var blue_n: Label
var red_lbl: Label
var blue_lbl: Label
var bar: Widgets.ScoreBar
var turn_sb: StyleBoxFlat
var turn_icon: Widgets.OctoIcon
var turn_lbl: Label
var undo_btn: Button
var restart_btn: Button
var mute_glyph: Widgets.IconGlyph
var mode_btns := {}
var size_btns := {}
var mode2_btns := {}
var level_btns := {}
var lang_btns := {}
var coach: PanelContainer
var coach_title: Label
var coach_chips: HBoxContainer
var coach_body: RichTextLabel
var coach_dots: Widgets.StepDots
var skip_btn: Button
var next_btn: Button
var win_layer: Control
var win_icon: Widgets.OctoIcon
var win_title: Label
var win_stats: Label
var again_btn: Button
var view_btn: Button
var set_layer: Control
var set_scroll: ScrollContainer
var set_inner: VBoxContainer
var rules_rt: RichTextLabel
var toast_panel: PanelContainer
var toast_lbl: Label


func _ready() -> void:
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # all text goes through tr() explicitly
	_rng.randomize()
	_load_settings()
	theme = _build_theme()
	_apply_locale()
	sfx = Sfx.new()
	add_child(sfx)
	sfx.muted = muted
	_build_ui()
	_retranslate()
	get_viewport().size_changed.connect(_apply_safe_area)
	_apply_safe_area()
	var dims: Vector2i = SIZES.get(_pending.get("size", "6x9"), Vector2i(6, 9))
	new_game(dims.y, dims.x)
	_bake_textures()
	if autoplay:
		_maybe_ai()
	elif not tut_done:
		start_tutorial()


func _process(delta: float) -> void:
	if phase == "think":
		_think_t += delta
		turn_lbl.text = tr("THINKING") + ".".repeat(1 + int(_think_t * 3.0) % 3)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if set_layer and set_layer.visible:
			set_layer.hide()
		elif win_layer and win_layer.visible:
			win_layer.hide()
		elif tut_on:
			_finish_tutorial()
		else:
			get_tree().quit()


func pname(p: int) -> String:
	return tr("NAME_%d" % p)


func _vs_ai() -> bool:
	return tut_practice if tut_on else mode == "ai"


# ================================================================ game flow

func new_game(p_rows := rows, p_cols := cols) -> void:
	if tut_on:
		_leave_tutorial()
	gen += 1
	rows = p_rows
	cols = p_cols
	rules = GameRules.new(rows, cols)
	st = rules.new_state()
	cur = 0
	moves = 0
	phase = "idle"
	over = false
	winner = -1
	history.clear()
	max_chain = 0
	win_layer.hide()
	board.setup(rules, st)
	_update_hud()
	_save_settings()


func _on_cell_tapped(i: int) -> void:
	if tut_on and not tut_practice:
		_tut_tap(i)
		return
	if over or phase != "idle":
		return
	if _vs_ai() and cur == 1:
		return
	if not rules.is_legal(st, cur, i):
		board.bump(i, Board.Anim.DENY)
		sfx.deny()
		toast(tr("DENY"))
		return
	_do_move(i)


func _place(i: int, p: int) -> void:
	st.owner[i] = p
	st.count[i] += 1
	sfx.plop()
	board.bump(i, Board.Anim.POP)
	_update_hud()


## Resolves the chain started at cell i, wave by wave (WAVE_S apart).
## Returns {} if the game was reset meanwhile, else {"won": bool, "waves": int}.
func _resolve_chain(i: int, p: int, g: int, check_win: bool) -> Dictionary:
	var frontier := PackedInt32Array([i])
	var wave := 0
	var won := false
	while wave < GameRules.MAX_WAVE:
		var step := rules.wave_step(st, frontier)
		if step.is_empty():
			break
		wave += 1
		var boom: PackedInt32Array = step["boom"]
		var hits: PackedInt32Array = step["hits"]
		for b in boom:
			board.splash(b, p)
			for j in rules.nb[b]:
				board.flyer(b, j, p)
		sfx.boop(wave)
		if wave >= 2:
			board.show_combo(wave)
		board.shake(wave)
		_update_hud()
		await get_tree().create_timer(WAVE_S).timeout
		if g != gen:
			return {}
		var flipped := rules.apply_hits(st, p, hits)
		var seen := {}
		for j in hits:
			if not seen.has(j):
				seen[j] = true
				board.bump(j, Board.Anim.FLIP if flipped.has(j) else Board.Anim.POP)
		if not flipped.is_empty():
			sfx.flip()
		max_chain = maxi(max_chain, wave)
		_update_hud()
		# win check right after each wave settles; the rest of the chain is dropped
		if check_win and moves >= 2 and not rules.has_any(st, 1 - p):
			won = true
			break
		frontier = boom + hits
	return {"won": won, "waves": wave}


func _do_move(i: int) -> void:
	var g := gen
	var p := cur
	history.append({"st": st.copy(), "cur": cur, "moves": moves, "max_chain": max_chain})
	phase = "chain"
	moves += 1
	_place(i, p)
	var res: Dictionary = await _resolve_chain(i, p, g, true)
	if res.is_empty():
		return
	phase = "idle"
	if res["won"]:
		over = true
		winner = p
		_update_hud()
		await get_tree().create_timer(0.35).timeout
		if g == gen:
			_show_win()
		return
	cur = 1 - p
	_update_hud()
	_maybe_ai()


func _maybe_ai() -> void:
	if over or not (autoplay or (_vs_ai() and cur == 1)):
		return
	phase = "think"
	_think_t = 0.0
	_update_hud()
	var g := gen
	var r := rules  # keep this board's rules alive while the worker runs
	var lv := "tutor" if tut_on else level
	var thread := Thread.new()
	thread.start(r.ai_choose.bind(st.copy(), cur, moves, _rng, lv))
	await get_tree().create_timer(AI_DELAY).timeout
	while thread.is_alive():
		await get_tree().process_frame
	var i: int = thread.wait_to_finish()
	if g != gen or i < 0:
		return
	phase = "idle"
	_do_move(i)


func _undo() -> void:
	if phase == "chain" or history.is_empty() or tut_on:
		return
	var s: Dictionary = history.pop_back()
	if mode == "ai" and int(s["cur"]) == 1 and not history.is_empty():
		s = history.pop_back()  # roll back the AI move and the human move before it
	gen += 1
	st = s["st"]
	cur = s["cur"]
	moves = s["moves"]
	max_chain = s["max_chain"]
	over = false
	winner = -1
	phase = "idle"
	win_layer.hide()
	board.set_state(st)
	_update_hud()
	_maybe_ai()


func _show_win() -> void:
	sfx.win()
	win_icon.player = winner
	if tut_on:
		win_title.text = tr("PRACTICE_WIN") if winner == 0 else tr("PRACTICE_LOSE")
		again_btn.text = tr("START_REAL")
		view_btn.text = tr("PRACTICE_AGAIN")
	else:
		if mode == "ai":
			win_title.text = tr("WIN_YOU") if winner == 0 else tr("WIN_AI")
		else:
			win_title.text = tr("WIN_P").format([pname(winner)])
		again_btn.text = tr("AGAIN")
		view_btn.text = tr("VIEW")
	win_stats.text = tr("STATS").format([moves, max_chain])
	_tint_primary(again_btn, winner)
	win_layer.show()


func _on_again() -> void:
	if tut_on:
		_finish_tutorial(tr("TUT_DONE_TOAST"))
	else:
		new_game()


func _on_view() -> void:
	if tut_on:
		_show_step(tut_step)  # practice again
	else:
		win_layer.hide()


func _set_mode(m: String) -> void:
	if m == mode:
		return
	mode = m
	new_game()
	toast(tr("TOAST_AI").format([tr(LEVEL_KEYS[level])]) if mode == "ai" else tr("TOAST_PVP"))


# ================================================================ tutorial

func start_tutorial() -> void:
	set_layer.hide()
	win_layer.hide()
	if not tut_on:
		tut_prev = Vector2i(cols, rows)
	tut_on = true
	gen += 1
	rows = 3
	cols = 3
	rules = GameRules.new(3, 3)
	st = rules.new_state()
	board.setup(rules, st)
	board.show_cap = true
	coach.show()
	_show_step(0)


func _show_step(k: int) -> void:
	tut_step = k
	tut_tapped = false
	var s: Dictionary = TUT[k]
	tut_practice = s["id"] == "PRACTICE"
	_hint_key = ""
	gen += 1
	phase = "idle"
	cur = 0
	moves = 0
	over = false
	winner = -1
	history.clear()
	max_chain = 0
	win_layer.hide()
	st = rules.new_state()
	for sd in s.get("seed", []):
		st.owner[sd[0]] = sd[1]
		st.count[sd[0]] = sd[2]
	board.set_state(st)
	board.clear_marks()
	if s.has("target"):
		_mark_target(s["target"], tr("TAP_HERE"), true)
	_render_coach()
	_update_hud()


func _mark_target(i: int, label: String, with_dests: bool) -> void:
	board.target_cell = i
	board.target_label = label
	board.dest_cells.clear()
	if with_dests:
		for j in rules.nb[i]:
			board.dest_cells.append(j)


func _render_coach() -> void:
	var s: Dictionary = TUT[tut_step]
	var id: String = s["id"]
	var has_target := s.has("target")
	coach_title.text = tr("TUT_%s_TITLE" % id)
	if id != "PRACTICE":
		coach_body.text = tr("TUT_%s_POST" % id) if has_target and tut_tapped else tr("TUT_%s_PRE" % id)
	coach_chips.visible = id == "CAP" or id == "DONE"
	coach_dots.count = TUT.size()
	coach_dots.current = tut_step
	next_btn.text = tr("PRACTICE_GO") if id == "DONE" else tr("NEXT")
	next_btn.visible = not ((has_target and not tut_tapped) or id == "PRACTICE")
	if id == "PRACTICE":
		_hint_key = ""
		_practice_hint()


func _tut_tap(i: int) -> void:
	var s: Dictionary = TUT[tut_step]
	if not s.has("target") or tut_tapped or phase != "idle":
		return
	if i != int(s["target"]):
		board.bump(i, Board.Anim.DENY)
		sfx.deny()
		return
	tut_tapped = true
	board.clear_marks()
	var g := gen
	phase = "chain"
	_place(i, 0)
	var res: Dictionary = await _resolve_chain(i, 0, g, false)
	if res.is_empty():
		return
	phase = "idle"
	_update_hud()
	_render_coach()


## Practice game: suggest a winning or capturing move if there is one, otherwise a general tip.
func _best_hint() -> Array:
	var enemy := rules.total(st, 1)
	var cap_cell := -1
	var cap_n := 0
	for i in rules.n:
		if not rules.is_legal(st, 0, i):
			continue
		var s1 := st.copy()
		if rules.sim_move(s1, i, 0, moves + 1)["win"]:
			return [i, "HINT_WIN"]
		var c := enemy - rules.total(s1, 1)
		if c > cap_n:
			cap_n = c
			cap_cell = i
	if cap_cell >= 0:
		return [cap_cell, "HINT_CAPTURE"]
	if moves < 2:
		for i in [0, 2, 6, 8]:
			if st.owner[i] != GameRules.EMPTY:
				continue
			var danger := false
			for j in rules.nb[i]:
				if st.owner[j] == 1 and st.count[j] == rules.crit[j] - 1:
					danger = true
			if not danger:
				return [i, "HINT_CORNER"]
	return [-1, "HINT_CHARGE"]


func _practice_hint() -> void:
	var key := "%d|%s|%d|%s|%s" % [moves, phase, cur, over, lang]
	if key == _hint_key:
		return
	_hint_key = key
	board.clear_marks()
	var text: String
	if over:
		text = tr("PRACTICE_WIN") if winner == 0 else tr("PRACTICE_LOSE")
	elif phase == "chain":
		text = tr("HINT_BOOM")
	elif cur == 1:
		text = tr("HINT_WAIT")
	else:
		var h := _best_hint()
		text = tr(h[1])
		if int(h[0]) >= 0:
			_mark_target(h[0], tr("TRY_HERE"), false)
	coach_body.text = text


func _leave_tutorial() -> void:
	tut_on = false
	tut_practice = false
	tut_done = true
	board.clear_marks()
	board.show_cap = false
	coach.hide()
	_save_settings()


func _finish_tutorial(msg := "") -> void:
	var prev := tut_prev
	_leave_tutorial()
	new_game(prev.y, prev.x)
	if msg != "":
		toast(msg)


# ================================================================ HUD

func _update_hud() -> void:
	var red := rules.total(st, 0)
	var blue := rules.total(st, 1)
	red_n.text = str(red)
	blue_n.text = str(blue)
	bar.ratio = 0.5 if red + blue == 0 else float(red) / float(red + blue)
	var vs_ai := _vs_ai()
	red_lbl.text = tr("YOU_SIDE") if vs_ai else pname(0)
	blue_lbl.text = tr("AI_SIDE").format([tr("TUTOR") if tut_on else tr(LEVEL_KEYS[level])]) if vs_ai else pname(1)

	var who := winner if over else cur
	board.turn_target = OctoArt.BODY[who]
	board.glow_target = OctoArt.GLOW[who]
	turn_sb.border_color = OctoArt.BODY[who]
	turn_sb.shadow_color = OctoArt.GLOW[who]
	turn_icon.player = who
	turn_icon.nervous = phase == "chain"
	if tut_on and not tut_practice:
		turn_lbl.text = tr("TUT_TURN")
	elif over:
		turn_lbl.text = tr("WINS").format([pname(winner)])
	elif phase == "think":
		turn_lbl.text = tr("THINKING") + "."
	elif phase == "chain":
		turn_lbl.text = tr("CHAINING").format([pname(cur)])
	elif vs_ai:
		turn_lbl.text = tr("TURN_YOU") if cur == 0 else tr("TURN_AI")
	else:
		turn_lbl.text = tr("TURN_P").format([pname(cur)])

	undo_btn.disabled = history.is_empty() or phase == "chain" or tut_on
	restart_btn.disabled = tut_on
	for k in mode_btns:
		mode_btns[k].set_pressed_no_signal(k == mode)
		mode_btns[k].disabled = tut_on
	mute_glyph.kind = "muted" if muted else "sound"
	if tut_on and tut_practice:
		_practice_hint()


func toast(msg: String) -> void:
	toast_lbl.text = msg
	toast_panel.reset_size()
	var bottom := float(margin.get_theme_constant("margin_bottom"))
	toast_panel.position = Vector2((size.x - toast_panel.size.x) * 0.5, size.y - toast_panel.size.y - bottom - 40.0)
	if _toast_tween:
		_toast_tween.kill()
	toast_panel.modulate.a = 1.0
	toast_panel.show()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.6)
	_toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 0.25)
	_toast_tween.tween_callback(toast_panel.hide)


# ================================================================ language

func _apply_locale() -> void:
	if lang_pref == "auto":
		lang = "zh" if OS.get_locale_language() == "zh" else "en"
	else:
		lang = lang_pref
	TranslationServer.set_locale(lang)
	theme.default_font = font_zh if lang == "zh" else font_en


func _set_lang(pref: String) -> void:
	lang_pref = pref
	_apply_locale()
	_retranslate()
	_save_settings()


func _retranslate() -> void:
	for pair in _i18n:
		pair[0].text = tr(pair[1])
	rules_rt.text = "[b]%s[/b]\n%s" % [tr("RULES_TITLE"), tr("RULES")]
	tag_panel.visible = lang == "zh"
	brand_lbl.add_theme_font_size_override("font_size", 54 if lang == "zh" else 48)
	board.font = theme.default_font
	if tut_on:
		if TUT[tut_step].has("target") and not tut_tapped:
			board.target_label = tr("TAP_HERE")
		_render_coach()
	if rules:
		_update_hud()
	_sync_settings()


# ================================================================ textures

## Bakes the vector octopus into textures once (idle + nervous for each side).
## To use painted art later, assign Texture2Ds to board.textures here instead.
func _bake_textures() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var vps: Array[SubViewport] = []
	for p in 2:
		for nerv in 2:
			var vp := SubViewport.new()
			vp.size = Vector2i(256, 256)
			vp.transparent_bg = true
			vp.msaa_2d = Viewport.MSAA_4X
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			vp.add_child(Widgets.OctoPainter.new(p, nerv == 1, 256.0))
			add_child(vp)
			vps.append(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for k in vps.size():
		var img := vps[k].get_texture().get_image()
		if img and not img.is_empty():
			img.generate_mipmaps()
			board.textures[k / 2][k % 2] = ImageTexture.create_from_image(img)
		vps[k].queue_free()


# ================================================================ settings

func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		muted = cf.get_value("game", "muted", false)
		mode = "pvp" if cf.get_value("game", "mode", "ai") == "pvp" else "ai"
		_pending["size"] = cf.get_value("game", "size", "6x9")
		var lv: String = cf.get_value("game", "level", "medium")
		level = lv if LEVEL_KEYS.has(lv) else "medium"
		var lp: String = cf.get_value("game", "lang", "auto")
		lang_pref = lp if lp in ["auto", "zh", "en"] else "auto"
		tut_done = cf.get_value("game", "tut_done", false)


func _save_settings() -> void:
	var cf := ConfigFile.new()
	var dims := tut_prev if tut_on else Vector2i(cols, rows)
	cf.set_value("game", "muted", muted)
	cf.set_value("game", "mode", mode)
	cf.set_value("game", "size", "%dx%d" % [dims.x, dims.y])
	cf.set_value("game", "level", level)
	cf.set_value("game", "lang", lang_pref)
	cf.set_value("game", "tut_done", tut_done)
	cf.save(SETTINGS_PATH)


func _open_settings() -> void:
	var dims := tut_prev if tut_on else Vector2i(cols, rows)
	_pending = {"size": "%dx%d" % [dims.x, dims.y], "mode": mode}
	_sync_settings()
	set_scroll.scroll_vertical = 0
	var avail := size.y - float(margin.get_theme_constant("margin_top") + margin.get_theme_constant("margin_bottom")) - 160.0
	set_scroll.custom_minimum_size.y = avail
	set_layer.show()
	await get_tree().process_frame
	set_scroll.custom_minimum_size.y = minf(set_inner.get_combined_minimum_size().y, avail)


func _sync_settings() -> void:
	for k in size_btns:
		size_btns[k].set_pressed_no_signal(k == _pending.get("size", ""))
	for k in mode2_btns:
		mode2_btns[k].set_pressed_no_signal(k == _pending.get("mode", ""))
	for k in level_btns:
		level_btns[k].set_pressed_no_signal(k == level)
	for k in lang_btns:
		lang_btns[k].set_pressed_no_signal(k == lang_pref)


func _pick_size(k: String) -> void:
	_pending["size"] = k
	_sync_settings()


func _pick_mode(k: String) -> void:
	_pending["mode"] = k
	_sync_settings()


func _pick_level(k: String) -> void:
	if k != level:
		level = k
		_save_settings()
		_update_hud()
		toast(tr("LEVEL_TOAST").format([tr(LEVEL_KEYS[level])]))
	_sync_settings()


func _pick_lang(k: String) -> void:
	_set_lang(k)


func _apply_settings() -> void:
	var dims: Vector2i = SIZES[_pending["size"]]
	mode = _pending["mode"]
	set_layer.hide()
	new_game(dims.y, dims.x)
	var what := "%s · %s" % [tr("AI_LONG"), tr(LEVEL_KEYS[level])] if mode == "ai" else tr("PVP_LONG")
	toast(tr("SIZE_TOAST").format([dims.x, dims.y, what]))


func _apply_safe_area() -> void:
	var top := 20.0
	var bottom := 24.0
	if OS.has_feature("mobile"):
		var win := DisplayServer.window_get_size()
		var safe := DisplayServer.get_display_safe_area()
		if win.x > 0:
			var k := get_viewport_rect().size.x / float(win.x)
			top += maxf(0.0, safe.position.y) * k
			bottom += maxf(0.0, win.y - safe.end.y) * k
	margin.add_theme_constant_override("margin_top", int(top))
	margin.add_theme_constant_override("margin_bottom", int(bottom))
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)


# ================================================================ theme + layout

func _box(bg: Color, border: Color, bw: int, radius: int, bottom := -1, mx := 22, my := 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	if bottom >= 0:
		sb.border_width_bottom = bottom
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = mx
	sb.content_margin_right = mx
	sb.content_margin_top = my
	sb.content_margin_bottom = my
	sb.anti_aliasing = true
	return sb


func _build_theme() -> Theme:
	var zcool: FontFile = load("res://assets/fonts/ZCOOLKuaiLe-Regular.ttf")
	var baloo: FontFile = load("res://assets/fonts/Baloo2.ttf")
	font_num = FontVariation.new()
	font_num.base_font = baloo
	font_num.variation_opentype = {"wght": 800}
	font_zh = FontVariation.new()
	font_zh.base_font = zcool
	font_zh.fallbacks = [font_num]
	font_en = FontVariation.new()
	font_en.base_font = baloo
	font_en.variation_opentype = {"wght": 650}
	font_en.fallbacks = [zcool]

	var th := Theme.new()
	th.default_font = font_zh
	th.default_font_size = 28
	th.set_color("font_color", "Label", OctoArt.INK)

	# chunky toy buttons with a bottom lip that "presses in"
	var normal := _box(OctoArt.PAPER, OctoArt.FRAME_D, 4, 22, 10)
	var pressed := _box(OctoArt.PAPER.darkened(0.05), OctoArt.FRAME_D, 4, 22, 4)
	pressed.expand_margin_top = -6
	pressed.content_margin_top = 18
	var disabled := _box(Color(OctoArt.PAPER, 0.5), Color(OctoArt.FRAME_D, 0.4), 4, 22, 10)
	th.set_stylebox("normal", "Button", normal)
	th.set_stylebox("hover", "Button", normal)
	th.set_stylebox("pressed", "Button", pressed)
	th.set_stylebox("hover_pressed", "Button", pressed)
	th.set_stylebox("disabled", "Button", disabled)
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		th.set_color(c, "Button", OctoArt.FRAME_D)
	th.set_color("font_disabled_color", "Button", Color(OctoArt.FRAME_D, 0.4))

	# segmented toggle buttons
	th.set_type_variation("Seg", "Button")
	var seg_off := _box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 18, -1, 18, 10)
	var seg_on := _box(OctoArt.FRAME, Color.TRANSPARENT, 0, 18, -1, 18, 10)
	th.set_stylebox("normal", "Seg", seg_off)
	th.set_stylebox("hover", "Seg", seg_off)
	th.set_stylebox("pressed", "Seg", seg_on)
	th.set_stylebox("hover_pressed", "Seg", seg_on)
	th.set_stylebox("disabled", "Seg", seg_off)
	th.set_stylebox("focus", "Seg", StyleBoxEmpty.new())
	th.set_font_size("font_size", "Seg", 26)
	for c in ["font_color", "font_hover_color", "font_focus_color"]:
		th.set_color(c, "Seg", OctoArt.FRAME_D)
	for c in ["font_pressed_color", "font_hover_pressed_color"]:
		th.set_color(c, "Seg", OctoArt.PAPER)
	th.set_color("font_disabled_color", "Seg", Color(OctoArt.FRAME_D, 0.35))

	# plain text button (tutorial "Skip")
	th.set_type_variation("Link", "Button")
	for s in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		th.set_stylebox(s, "Link", _box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 0, -1, 10, 8))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		th.set_color(c, "Link", OctoArt.INK_SOFT)
	th.set_font_size("font_size", "Link", 25)
	return th


func _tint_primary(b: Button, p: int) -> void:
	var n := _box(OctoArt.BODY[p], OctoArt.FRAME_D, 4, 22, 10, 30)
	var pr := _box(OctoArt.BODY[p].darkened(0.08), OctoArt.FRAME_D, 4, 22, 4, 30)
	pr.expand_margin_top = -6
	pr.content_margin_top = 18
	for s in ["normal", "hover"]:
		b.add_theme_stylebox_override(s, n)
	for s in ["pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(s, pr)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color.WHITE)


## Registers a control whose text is the translation of `key` (re-applied on language change).
func _tx(c: Control, key: String) -> Control:
	c.set("text", tr(key))
	_i18n.append([c, key])
	return c


func _label(key: String, fs: int, col := OctoArt.INK, f: Font = null) -> Label:
	var l := Label.new()
	if key != "":
		_tx(l, key)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	if f:
		l.add_theme_font_override("font", f)
	return l


func _button(key: String, cb: Callable) -> Button:
	var b := Button.new()
	if key != "":
		_tx(b, key)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


func _icon_button(kind: String, cb: Callable) -> Array:
	var b := _button("", cb)
	b.custom_minimum_size = Vector2(76, 72)
	var g := Widgets.IconGlyph.new(kind)
	b.add_child(g)
	g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	g.offset_bottom = -4
	return [b, g]


## Segmented toggle. `labels` are translation keys (literal text passes through tr() unchanged).
func _seg(labels: Array, keys: Array, on_pick: Callable, out: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color(OctoArt.FRAME_D, 0.12), Color.TRANSPARENT, 0, 22, -1, 5, 5))
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	panel.add_child(h)
	var group := ButtonGroup.new()
	for k in labels.size():
		var b := Button.new()
		_tx(b, labels[k])
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = "Seg"
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(on_pick.bind(keys[k]))
		h.add_child(b)
		out[keys[k]] = b
	return panel


func _field(key: String, control: Control) -> HBoxContainer:
	var f := HBoxContainer.new()
	f.add_theme_constant_override("separation", 12)
	var l := _label(key, 28)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f.add_child(l)
	f.add_child(control)
	return f


func _divider() -> ColorRect:
	var d := ColorRect.new()
	d.color = Color(OctoArt.FRAME_D, 0.14)
	d.custom_minimum_size = Vector2(0, 3)
	return d


## Modal card over a dimmed veil. Returns [root, content VBox, ScrollContainer or null].
func _overlay(scroll := false) -> Array:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var veil := ColorRect.new()
	veil.color = Color(0.055, 0.19, 0.21, 0.55)
	root.add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(620, 0)
	card.add_theme_stylebox_override("panel", _box(OctoArt.PAPER, OctoArt.FRAME_D, 6, 44, 16, 40, 36))
	center.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 26)
	var sc: ScrollContainer = null
	if scroll:
		sc = ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		card.add_child(sc)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(v)
	else:
		card.add_child(v)
	root.hide()
	return [root, v, sc]


func _build_ui() -> void:
	var bg := Widgets.SeaBackground.new()
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	margin = MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 20)
	margin.add_child(col)

	# header: title, mode switch, mute, settings
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	col.add_child(head)
	brand_lbl = _label("BRAND", 54, OctoArt.FRAME_D)
	head.add_child(brand_lbl)
	tag_panel = PanelContainer.new()
	tag_panel.add_theme_stylebox_override("panel", _box(OctoArt.FRAME, Color.TRANSPARENT, 0, 10, -1, 10, 4))
	tag_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tag_panel.add_child(_label("TAG", 20, OctoArt.PAPER))
	head.add_child(tag_panel)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	head.add_child(_seg(["PVP", "AI"], ["pvp", "ai"], _set_mode, mode_btns))
	var mute: Array = _icon_button("sound", func() -> void:
		muted = not muted
		sfx.muted = muted
		if not muted:
			sfx.plop()
		_save_settings()
		_update_hud())
	mute_glyph = mute[1]
	head.add_child(mute[0])
	head.add_child(_icon_button("settings", _open_settings)[0])

	# score bar
	var score := HBoxContainer.new()
	score.add_theme_constant_override("separation", 10)
	col.add_child(score)
	score.add_child(Widgets.OctoIcon.new(0, 60))
	var rc := VBoxContainer.new()
	rc.add_theme_constant_override("separation", -6)
	rc.custom_minimum_size.x = 150
	red_n = _label("", 40, OctoArt.INK, font_num)
	red_lbl = _label("", 20, OctoArt.INK_SOFT)
	rc.add_child(red_n)
	rc.add_child(red_lbl)
	score.add_child(rc)
	bar = Widgets.ScoreBar.new()
	score.add_child(bar)
	var bc := VBoxContainer.new()
	bc.add_theme_constant_override("separation", -6)
	bc.custom_minimum_size.x = 150
	blue_n = _label("", 40, OctoArt.INK, font_num)
	blue_lbl = _label("", 20, OctoArt.INK_SOFT)
	blue_n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	blue_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bc.add_child(blue_n)
	bc.add_child(blue_lbl)
	score.add_child(bc)
	score.add_child(Widgets.OctoIcon.new(1, 60))

	# turn pill + undo + restart
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 12)
	col.add_child(trow)
	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	turn_sb = _box(OctoArt.PAPER, OctoArt.RED, 4, 40, -1, 12, 6)
	turn_sb.shadow_size = 8
	turn_sb.shadow_color = OctoArt.GLOW[0]
	pill.add_theme_stylebox_override("panel", turn_sb)
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 10)
	pill.add_child(ph)
	turn_icon = Widgets.OctoIcon.new(0, 56)
	ph.add_child(turn_icon)
	turn_lbl = _label("", 30)
	turn_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	turn_lbl.clip_text = true
	turn_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	turn_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ph.add_child(turn_lbl)
	trow.add_child(pill)
	undo_btn = _button("UNDO", _undo)
	trow.add_child(undo_btn)
	restart_btn = _button("RESTART", func() -> void:
		new_game()
		toast(tr("NEW_ROUND")))
	trow.add_child(restart_btn)

	# board
	board = Board.new()
	board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board.wave_time = WAVE_S
	board.font = theme.default_font
	board.num_font = font_num
	board.cell_tapped.connect(_on_cell_tapped)
	col.add_child(board)

	# tutorial coach card (below the board)
	coach = PanelContainer.new()
	coach.add_theme_stylebox_override("panel", _box(OctoArt.PAPER, OctoArt.FRAME_D, 6, 40, 12, 32, 24))
	col.add_child(coach)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 14)
	coach.add_child(cv)
	coach_title = _label("", 40, OctoArt.FRAME_D)
	coach_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(coach_title)
	coach_chips = HBoxContainer.new()
	coach_chips.add_theme_constant_override("separation", 14)
	for c in [[0, 2], [1, 3], [4, 4]]:
		var chip := PanelContainer.new()
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.add_theme_stylebox_override("panel", _box(OctoArt.TILE, Color.TRANSPARENT, 0, 24, -1, 10, 12))
		var chv := VBoxContainer.new()
		chv.add_theme_constant_override("separation", 2)
		chip.add_child(chv)
		chv.add_child(Widgets.MiniGrid.new(c[0]))
		var num := _label("", 48, OctoArt.RED_D, font_num)
		num.text = str(c[1])
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chv.add_child(num)
		var nm := _label("CAP_%d" % c[1], 22, OctoArt.INK_SOFT)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chv.add_child(nm)
		coach_chips.add_child(chip)
	cv.add_child(coach_chips)
	coach_body = RichTextLabel.new()
	coach_body.bbcode_enabled = true
	coach_body.fit_content = true
	coach_body.scroll_active = false
	coach_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	coach_body.add_theme_font_size_override("normal_font_size", 27)
	coach_body.add_theme_color_override("default_color", OctoArt.INK)
	coach_body.add_theme_constant_override("line_separation", 6)
	cv.add_child(coach_body)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	coach_dots = Widgets.StepDots.new()
	foot.add_child(coach_dots)
	var fsp := Control.new()
	fsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(fsp)
	skip_btn = _button("SKIP", func() -> void: _finish_tutorial())
	skip_btn.theme_type_variation = "Link"
	foot.add_child(skip_btn)
	next_btn = _button("", func() -> void: _show_step(tut_step + 1))
	_tint_primary(next_btn, 0)
	foot.add_child(next_btn)
	cv.add_child(foot)
	coach.hide()

	# win overlay
	var w: Array = _overlay()
	win_layer = w[0]
	var wv: VBoxContainer = w[1]
	win_icon = Widgets.OctoIcon.new(0, 220)
	win_icon.bob = true
	win_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	wv.add_child(win_icon)
	win_title = _label("", 52)
	win_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wv.add_child(win_title)
	win_stats = _label("", 26, OctoArt.INK_SOFT)
	win_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wv.add_child(win_stats)
	var wb := HBoxContainer.new()
	wb.alignment = BoxContainer.ALIGNMENT_CENTER
	wb.add_theme_constant_override("separation", 20)
	again_btn = _button("", _on_again)  # text set in _show_win (differs in the tutorial)
	wb.add_child(again_btn)
	view_btn = _button("", _on_view)
	wb.add_child(view_btn)
	wv.add_child(wb)

	# settings overlay (scrolls: taller than a phone screen)
	var s: Array = _overlay(true)
	set_layer = s[0]
	set_inner = s[1]
	set_scroll = s[2]
	var st_title := _label("SETTINGS", 48)
	st_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	set_inner.add_child(st_title)
	set_inner.add_child(_field("DIFFICULTY", _seg(["EASY", "MEDIUM", "HARD"], ["easy", "medium", "hard"], _pick_level, level_btns)))
	set_inner.add_child(_field("LANGUAGE", _seg(["LANG_AUTO", "中文", "English"], ["auto", "zh", "en"], _pick_lang, lang_btns)))
	set_inner.add_child(_divider())
	set_inner.add_child(_field("BOARD_SIZE", _seg(["5×8", "6×9", "8×12"], ["5x8", "6x9", "8x12"], _pick_size, size_btns)))
	set_inner.add_child(_field("MODE", _seg(["PVP_LONG", "AI_LONG"], ["pvp", "ai"], _pick_mode, mode2_btns)))
	var note := _label("APPLY_NOTE", 22, OctoArt.INK_SOFT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	set_inner.add_child(note)
	var apply := _button("APPLY", _apply_settings)
	_tint_primary(apply, 0)
	set_inner.add_child(apply)
	set_inner.add_child(_divider())
	var rules_box := PanelContainer.new()
	rules_box.add_theme_stylebox_override("panel", _box(OctoArt.TILE, Color.TRANSPARENT, 0, 28, -1, 26, 20))
	rules_rt = RichTextLabel.new()
	rules_rt.bbcode_enabled = true
	rules_rt.fit_content = true
	rules_rt.scroll_active = false
	rules_rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rules_rt.add_theme_font_size_override("normal_font_size", 23)
	rules_rt.add_theme_font_size_override("bold_font_size", 27)
	rules_rt.add_theme_color_override("default_color", OctoArt.INK)
	rules_rt.add_theme_constant_override("line_separation", 6)
	rules_box.add_child(rules_rt)
	set_inner.add_child(rules_box)
	set_inner.add_child(_button("REPLAY_TUT", start_tutorial))
	var close := _button("CLOSE", func() -> void: set_layer.hide())
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	set_inner.add_child(close)

	# toast
	toast_panel = PanelContainer.new()
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.add_theme_stylebox_override("panel", _box(OctoArt.FRAME_D, Color.TRANSPARENT, 0, 22, -1, 28, 16))
	toast_lbl = _label("", 26, OctoArt.PAPER)
	toast_panel.add_child(toast_lbl)
	add_child(toast_panel)
	toast_panel.hide()
