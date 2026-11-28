class_name GameTypes
extends RefCounted
## Enums shared across the game, plus their string forms for the settings file and scene
## metadata. Code passes the enums; strings only exist at those two boundaries.

enum Mode { VS_AI, TWO_PLAYER }
## TUTOR is the tutorial's practice partner (built to lose); it is never a player choice.
enum Level { EASY, MEDIUM, HARD, TUTOR }

const MODE_KEYS := {Mode.VS_AI: "ai", Mode.TWO_PLAYER: "pvp"}
const LEVEL_KEYS := {Level.EASY: "easy", Level.MEDIUM: "medium", Level.HARD: "hard", Level.TUTOR: "tutor"}
## Translation keys for the level names shown to the player.
const LEVEL_NAMES := {Level.EASY: "EASY", Level.MEDIUM: "MEDIUM", Level.HARD: "HARD", Level.TUTOR: "TUTOR"}
## Levels the player can pick in settings.
const PLAYER_LEVELS := [Level.EASY, Level.MEDIUM, Level.HARD]


static func mode_key(m: Mode) -> String:
	return MODE_KEYS[m]


static func mode_from_key(key: String, fallback := Mode.VS_AI) -> Mode:
	for m in MODE_KEYS:
		if MODE_KEYS[m] == key:
			return m
	return fallback


static func level_key(l: Level) -> String:
	return LEVEL_KEYS[l]


static func level_from_key(key: String, fallback := Level.MEDIUM) -> Level:
	for l in LEVEL_KEYS:
		if LEVEL_KEYS[l] == key:
			return l
	return fallback
