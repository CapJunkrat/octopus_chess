extends Node
## Player preferences, saved to user://settings.cfg. Registered as the `Settings` autoload.
## Change values with set_value() so they are saved and `changed` fires.

signal changed(key: String)

const PATH := "user://settings.cfg"
const SIZES := {"5x8": Vector2i(5, 8), "6x9": Vector2i(6, 9), "8x12": Vector2i(8, 12)}
const LEVELS := ["easy", "medium", "hard"]
const LEVEL_KEYS := {"easy": "EASY", "medium": "MEDIUM", "hard": "HARD"}
const LANGS := ["auto", "zh", "en"]

var muted := false
var mode := "ai"         ## ai | pvp
var board_size := "6x9"  ## key of SIZES
var level := "medium"    ## one of LEVELS
var lang_pref := "auto"  ## auto | zh | en
var tut_done := false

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
	return SIZES.get(board_size, Vector2i(6, 9))


func level_name() -> String:
	return tr(LEVEL_KEYS[level])


func apply_locale() -> void:
	if lang_pref == "auto":
		lang = "zh" if OS.get_locale_language() == "zh" else "en"
	else:
		lang = lang_pref
	TranslationServer.set_locale(lang)


## Back to first-run defaults (used by tests).
func reset_defaults() -> void:
	muted = false
	mode = "ai"
	board_size = "6x9"
	level = "medium"
	lang_pref = "auto"
	tut_done = false
	apply_locale()


func load_file() -> void:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return
	muted = cf.get_value("game", "muted", false)
	mode = "pvp" if cf.get_value("game", "mode", "ai") == "pvp" else "ai"
	var sz: String = cf.get_value("game", "size", "6x9")
	board_size = sz if SIZES.has(sz) else "6x9"
	var lv: String = cf.get_value("game", "level", "medium")
	level = lv if lv in LEVELS else "medium"
	var lp: String = cf.get_value("game", "lang", "auto")
	lang_pref = lp if lp in LANGS else "auto"
	tut_done = cf.get_value("game", "tut_done", false)


func save_file() -> void:
	var cf := ConfigFile.new()
	cf.set_value("game", "muted", muted)
	cf.set_value("game", "mode", mode)
	cf.set_value("game", "size", board_size)
	cf.set_value("game", "level", level)
	cf.set_value("game", "lang", lang_pref)
	cf.set_value("game", "tut_done", tut_done)
	cf.save(path)
