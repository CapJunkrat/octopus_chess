extends SceneTree
## Checks the processed art in assets/art (made by tools/process_art.gd): every file the game
## uses exists, has real transparency where it should, and strips have the expected frames.
## Run: godot --headless --script res://tests/test_art.gd ; exits 1 on failure.

const DIR := "res://assets/art/"
## name -> [width, height] (0 = any), transparent corners expected
const EXPECT := {
	"octo_red_idle": [384, 384, true], "octo_red_charged": [384, 384, true], "octo_red_fly": [384, 384, true],
	"octo_red_win": [384, 384, true], "octo_red_sad": [384, 384, true],
	"octo_blue_idle": [384, 384, true], "octo_blue_charged": [384, 384, true], "octo_blue_fly": [384, 384, true],
	"octo_blue_win": [384, 384, true], "octo_blue_sad": [384, 384, true],
	"tile_empty": [256, 256, true], "tile_red": [256, 256, true], "tile_blue": [256, 256, true],
	"icon_home": [0, 0, true], "icon_restart": [128, 128, true], "icon_settings": [128, 128, true],
	"icon_sound_on": [128, 128, true], "icon_sound_off": [128, 128, true], "icon_undo": [128, 128, true],
	"board_frame": [440, 0, true], "logo_octopi": [1024, 0, true], "fx_convert_star": [256, 256, true],
	"fx_ink_red": [2048, 256, true], "fx_ink_blue": [2048, 256, true], "fx_bubbles": [1536, 256, true],
	"background": [0, 0, false],
}

var failures := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		push_error("FAIL: " + msg)


func _init() -> void:
	for name in EXPECT:
		var path := ProjectSettings.globalize_path(DIR + name + ".png")
		if not FileAccess.file_exists(path):
			check(false, "%s.png is missing (run tools/process_art.gd)" % name)
			continue
		var img := Image.load_from_file(path)
		var e: Array = EXPECT[name]
		check((e[0] == 0 or img.get_width() == e[0]) and (e[1] == 0 or img.get_height() == e[1]),
			"%s is %dx%d, expected %sx%s" % [name, img.get_width(), img.get_height(), e[0], e[1]])
		if e[2]:
			var w := img.get_width() - 1
			var h := img.get_height() - 1
			var corners := [img.get_pixel(0, 0), img.get_pixel(w, 0), img.get_pixel(0, h), img.get_pixel(w, h)]
			check(img.detect_alpha() != Image.ALPHA_NONE and corners.all(func(c: Color) -> bool: return c.a < 0.05),
				"%s must have a transparent background" % name)
	for strip in [["fx_ink_red", 8], ["fx_ink_blue", 8], ["fx_bubbles", 6]]:
		var img := Image.load_from_file(ProjectSettings.globalize_path(DIR + strip[0] + ".png"))
		check(img.get_width() / img.get_height() == strip[1], "%s should have %d frames" % strip)
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
