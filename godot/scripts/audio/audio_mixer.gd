class_name AudioMixer
extends Node
## Applies the sound and vibration settings: master mute (the HUD speaker button), music on/off
## and volume (Music bus), sound-effect volume (SFX bus) and vibration. Reacts to Settings.changed.

const KEYS := ["muted", "music_on", "music_volume", "sfx_volume", "vibration"]

@export var music: Music
@export var sfx: Sfx
@export var haptics: Haptics


func _ready() -> void:
	apply()
	Settings.changed.connect(func(key: String) -> void:
		if key in KEYS:
			apply()
			if key == "muted" and not Settings.muted:
				sfx.plop())


func apply() -> void:
	AudioServer.set_bus_mute(0, Settings.muted)
	sfx.muted = Settings.muted
	_set_bus(&"SFX", Settings.sfx_volume)
	music.apply(Settings.music_on and not Settings.muted, Settings.music_volume)
	haptics.enabled = Settings.vibration


static func _set_bus(bus: StringName, volume: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(idx, volume <= 0.001)
