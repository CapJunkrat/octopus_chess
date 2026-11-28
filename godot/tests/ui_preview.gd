extends Node
## Dev preview: walks through the tutorial, switches to English and opens settings, so screens
## can be captured with:
##   godot --write-movie out/f.png --fixed-fps 30 --quit-after 235 res://tests/ui_preview.tscn

var main: Control


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	Settings.path = "user://preview_settings.cfg"  # never touch the player's settings
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	Settings.set_value("lang_pref", "zh")
	main.tutorial.start()            # f30: capacities
	await _wait(1.2)
	main.tutorial.show_step(1)       # f45: corner target
	await _wait(0.6)
	main.tutorial.on_tap(0)
	await _wait(0.9)                 # f80: corner burst, post text
	main.tutorial.show_step(4)
	await _wait(0.4)
	main.tutorial.on_tap(3)          # capture + chain
	await _wait(1.0)                 # f130
	main.tutorial.show_step(6)       # f150: practice with hint
	await _wait(0.7)
	Settings.set_value("lang_pref", "en")  # f170: English practice
	await _wait(0.7)
	main._open_settings()            # f200: settings in English
	await _wait(1.0)
	main.settings_panel.hide()
	Settings.set_value("lang_pref", "auto")
