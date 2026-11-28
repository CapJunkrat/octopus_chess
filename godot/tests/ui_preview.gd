extends Node
## Dev preview for eyeballing screens with --write-movie (not a test):
##   godot --write-movie out/f.png --fixed-fps 30 --quit-after 200 res://tests/ui_preview.tscn
## f30 home (zh, with Continue), f75 settings lower half (zh), f125 game vs AI, f175 home (en).
## Uses scratch settings / save files, never the player's.

var main: Control


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	Settings.path = "user://preview_settings.cfg"
	SaveGame.path = "user://preview_save.json"
	Settings.reset_defaults()
	Settings.tut_done = true
	Settings.lang_pref = "zh"
	Settings.apply_locale()
	var ses := GameSession.new(9, 6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for k in 12:
		ses.play(ses.rules.ai_choose(ses.st, ses.cur, ses.moves, rng, GameTypes.Level.EASY))
	SaveGame.write(ses, GameTypes.Mode.VS_AI, 1, GameTypes.Level.MEDIUM)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _wait(1.3)
	main._open_settings()
	await _wait(0.7)
	main.settings_panel.get_node("%Scroll").scroll_vertical = 560  # f75: lower half (sound, game code)
	await _wait(0.8)
	main.settings_panel.hide()
	main.flow.resume_game()
	await _wait(1.6)
	Settings.set_value("lang_pref", "en")
	main.flow.show_home()
	await _wait(1.5)
	SaveGame.clear()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
