extends Node
## Dev preview: walks through the tutorial, switches to English and opens settings,
## so screens can be captured with:
##   godot --write-movie out/f.png --fixed-fps 30 --quit-after 230 res://tests/ui_preview.tscn

var main: Control


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main._set_lang("zh")
	main.start_tutorial()          # f30: step 1 capacities
	await _wait(1.2)
	main._show_step(1)             # f45: corner target
	await _wait(0.6)
	main._on_cell_tapped(0)
	await _wait(0.9)               # f80: corner burst, post text
	main._show_step(4)
	await _wait(0.4)
	main._on_cell_tapped(3)        # capture + chain
	await _wait(1.0)               # f130
	main._show_step(6)             # f150: practice with hint
	await _wait(0.7)
	main._set_lang("en")           # f170: English practice
	await _wait(0.7)
	main._open_settings()          # f200: settings in English
	await _wait(1.0)
	main.set_layer.hide()
	main._set_lang("auto")
