class_name Haptics
extends Node
## Short phone vibrations for bursts, captures, rejected taps and wins (Android needs the
## VIBRATE permission, set in export_presets.cfg). Off when Settings.vibration is false.
## Throttled so a fast chain reaction does not turn into one continuous buzz.

const MIN_GAP_MS := 90

var enabled := true
var _last_ms := -100000


func burst(wave: int) -> void:
	_buzz(16 + mini(wave, 6) * 4, clampf(0.3 + wave * 0.05, 0.3, 0.7))


func capture() -> void:
	_buzz(28, 0.6)


func deny() -> void:
	_buzz(35, 0.35)


func win() -> void:
	_buzz(60, 0.8, true)
	await get_tree().create_timer(0.16, true, false, true).timeout
	_buzz(110, 1.0, true)


func _buzz(ms: int, amplitude: float, force := false) -> void:
	if not enabled:
		return
	var now := Time.get_ticks_msec()
	if not force and now - _last_ms < MIN_GAP_MS:
		return
	_last_ms = now
	Input.vibrate_handheld(ms, amplitude)
