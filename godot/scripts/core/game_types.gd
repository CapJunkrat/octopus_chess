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

## What is on screen (settings show only the options that apply to it).
enum Screen { HOME, GAME_VS_AI, GAME_TWO_PLAYER, TUTORIAL, PUZZLES }

## Who moves first in a game vs the AI. ALTERNATE switches every new game.
enum TurnOrder { PLAYER_FIRST, AI_FIRST, ALTERNATE }
const TURN_ORDER_KEYS := {TurnOrder.PLAYER_FIRST: "player", TurnOrder.AI_FIRST: "ai", TurnOrder.ALTERNATE: "alternate"}
## Translation keys for the turn-order choices.
const TURN_ORDER_NAMES := {TurnOrder.PLAYER_FIRST: "ORDER_PLAYER", TurnOrder.AI_FIRST: "ORDER_AI", TurnOrder.ALTERNATE: "ORDER_ALT"}


static func mode_key(m: Mode) -> String:
	return MODE_KEYS[m]


static func mode_from_key(key: String, fallback := Mode.VS_AI) -> Mode:
	for m in MODE_KEYS:
		if MODE_KEYS[m] == key:
			return m
	return fallback


static func turn_order_key(o: TurnOrder) -> String:
	return TURN_ORDER_KEYS[o]


static func turn_order_from_key(key: String, fallback := TurnOrder.PLAYER_FIRST) -> TurnOrder:
	for o in TURN_ORDER_KEYS:
		if TURN_ORDER_KEYS[o] == key:
			return o
	return fallback


static func level_key(l: Level) -> String:
	return LEVEL_KEYS[l]


static func level_from_key(key: String, fallback := Level.MEDIUM) -> Level:
	for l in LEVEL_KEYS:
		if LEVEL_KEYS[l] == key:
			return l
	return fallback
