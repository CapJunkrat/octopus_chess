extends Node
## Player preferences, saved to user://settings.cfg. Registered as the `Settings` autoload.
## Change values with set_value() so they are saved and `changed` fires.

signal changed(key: String)

const PATH := "user://settings.cfg"
const SIZES := {"5x5": Vector2i(5, 5), "6x9": Vector2i(6, 9), "8x12": Vector2i(8, 12)}
## New players start small and easy.
const DEFAULT_SIZE := "5x5"
const DEFAULT_LEVEL := GameTypes.Level.EASY
const LANGS := ["auto", "zh", "en"]

var muted := false       ## all sound (music and effects); the speaker button in the HUD
var music_on := true
var music_volume := 0.6  ## 0..1
var sfx_volume := 0.8    ## 0..1, sound effects
var vibration := true
var turn_order := GameTypes.TurnOrder.PLAYER_FIRST
## With ALTERNATE: whether the next game vs the AI starts with the AI.
var next_ai_first := false
var mode := GameTypes.Mode.VS_AI
var board_size := DEFAULT_SIZE  ## key of SIZES
var level := DEFAULT_LEVEL  ## one of GameTypes.PLAYER_LEVELS
var lang_pref := "auto"  ## auto | zh | en
var tut_done := false
## Ladder records (see Unlocks): biggest board size and hardest level won against the AI.
var beaten_size := ""
var beaten_level := -1
## Ids of the puzzles solved (PuzzleData).
var puzzles_solved := PackedStringArray()
## TapTap build only: the player agreed to the privacy policy (TapSDK starts after this).
var privacy_ok := false

## Resolved UI language ("zh" or "en").
var lang := "zh"
## Tests point this at a scratch file so they never touch the player's settings.
var path := PATH


func _ready() -> void:
	load_file()
	apply_locale()


func set_value(key: String, value: Variant) -> void:
	if get(key) == value:
		return
	set(key, value)
	if key == "lang_pref":
		apply_locale()
	save_file()
	changed.emit(key)


func dims() -> Vector2i:
	return SIZES.get(board_size, SIZES[DEFAULT_SIZE])


## Who starts the next game vs the AI (advances the alternation when it is used).
func take_ai_first() -> bool:
	match turn_order:
		GameTypes.TurnOrder.AI_FIRST:
			return true
		GameTypes.TurnOrder.ALTERNATE:
			var ai_first := next_ai_first
			set_value("next_ai_first", not next_ai_first)
			return ai_first
	return false


## A win vs the AI on a `rows` x `cols` board at `lvl`: raises the ladder records.
func record_win(rows: int, cols: int, lvl: int) -> void:
	var key := Unlocks.size_key(rows, cols)
	if key != "":
		set_value("beaten_size", Unlocks.bigger_size(key, beaten_size))
	if lvl in GameTypes.PLAYER_LEVELS:
		set_value("beaten_level", maxi(lvl, beaten_level))


func mark_puzzle_solved(id: String) -> void:
	if id in puzzles_solved:
		return
	var s := puzzles_solved.duplicate()
	s.append(id)
	set_value("puzzles_solved", s)


func level_name() -> String:
	return tr(GameTypes.LEVEL_NAMES[level])


func apply_locale() -> void:
	if lang_pref == "auto":
		lang = "zh" if OS.get_locale_language() == "zh" else "en"
	else:
		lang = lang_pref
	TranslationServer.set_locale(lang)


## Back to first-run defaults (used by tests).
func reset_defaults() -> void:
	muted = false
	music_on = true
	music_volume = 0.6
	sfx_volume = 0.8
	vibration = true
	turn_order = GameTypes.TurnOrder.PLAYER_FIRST
	next_ai_first = false
	mode = GameTypes.Mode.VS_AI
	board_size = DEFAULT_SIZE
	level = DEFAULT_LEVEL
	lang_pref = "auto"
	tut_done = false
	beaten_size = ""
	beaten_level = -1
	puzzles_solved = PackedStringArray()
	privacy_ok = false
	apply_locale()


func load_file() -> void:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return
	muted = cf.get_value("game", "muted", false)
	mode = GameTypes.mode_from_key(cf.get_value("game", "mode", "ai"))
	var sz: String = cf.get_value("game", "size", DEFAULT_SIZE)
	if sz == "5x8":
		sz = "5x5"  # 5x8 was the smallest size before 0.6
	board_size = sz if SIZES.has(sz) else DEFAULT_SIZE
	level = GameTypes.level_from_key(cf.get_value("game", "level", GameTypes.level_key(DEFAULT_LEVEL)), DEFAULT_LEVEL)
	if level not in GameTypes.PLAYER_LEVELS:
		level = DEFAULT_LEVEL
	var lp: String = cf.get_value("game", "lang", "auto")
	lang_pref = lp if lp in LANGS else "auto"
	tut_done = cf.get_value("game", "tut_done", false)
	privacy_ok = cf.get_value("game", "privacy_ok", false)
	music_on = cf.get_value("audio", "music_on", true)
	music_volume = clampf(float(cf.get_value("audio", "music_volume", 0.6)), 0.0, 1.0)
	sfx_volume = clampf(float(cf.get_value("audio", "sfx_volume", 0.8)), 0.0, 1.0)
	vibration = cf.get_value("game", "vibration", true)
	turn_order = GameTypes.turn_order_from_key(cf.get_value("game", "turn_order", "player"))
	next_ai_first = cf.get_value("game", "next_ai_first", false)
	var bs: String = cf.get_value("progress", "beaten_size", "")
	beaten_size = bs if bs in Unlocks.SIZE_ORDER else ""
	var bl: String = cf.get_value("progress", "beaten_level", "")
	beaten_level = GameTypes.level_from_key(bl) if bl != "" else -1
	if beaten_level not in GameTypes.PLAYER_LEVELS:
		beaten_level = -1
	puzzles_solved = PackedStringArray(cf.get_value("progress", "puzzles_solved", PackedStringArray()))


func save_file() -> void:
	var cf := ConfigFile.new()
	cf.set_value("game", "muted", muted)
	cf.set_value("game", "mode", GameTypes.mode_key(mode))
	cf.set_value("game", "size", board_size)
	cf.set_value("game", "level", GameTypes.level_key(level))
	cf.set_value("game", "lang", lang_pref)
	cf.set_value("game", "tut_done", tut_done)
	cf.set_value("game", "privacy_ok", privacy_ok)
	cf.set_value("game", "vibration", vibration)
	cf.set_value("game", "turn_order", GameTypes.turn_order_key(turn_order))
	cf.set_value("game", "next_ai_first", next_ai_first)
	cf.set_value("progress", "beaten_size", beaten_size)
	cf.set_value("progress", "beaten_level", GameTypes.level_key(beaten_level) if beaten_level >= 0 else "")
	cf.set_value("progress", "puzzles_solved", puzzles_solved)
	cf.set_value("audio", "music_on", music_on)
	cf.set_value("audio", "music_volume", music_volume)
	cf.set_value("audio", "sfx_volume", sfx_volume)
	cf.save(path)
