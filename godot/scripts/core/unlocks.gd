class_name Unlocks
extends RefCounted
## The difficulty ladder: board sizes go 5x5 -> 6x9 -> 8x12, and the Hard AI comes after Medium.
## Picking a step before beating the one below it asks the player first (UnlockGate). A win on a
## step counts for every step below it. Pure data, no nodes; Settings keeps the records.

## Board sizes from small to big (keys of Settings.SIZES).
const SIZE_ORDER := ["5x5", "6x9", "8x12"]


## Settings key for a board of `rows` x `cols` ("" if it is not one of the sizes).
static func size_key(rows: int, cols: int) -> String:
	var k := "%dx%d" % [cols, rows]
	return k if k in SIZE_ORDER else ""


## "6x9" -> "6×9" for the player.
static func size_label(key: String) -> String:
	return key.replace("x", "×")


## The smaller size the player should beat before `key`, or "" when nothing is missing.
## `beaten` is the biggest size won on ("" = none).
static func missing_size(key: String, beaten: String) -> String:
	var i := SIZE_ORDER.find(key)
	if i <= 0:
		return ""
	return "" if SIZE_ORDER.find(beaten) >= i - 1 else SIZE_ORDER[i - 1]


## The level the player should beat before `level` (only Hard needs Medium), or -1.
## `beaten` is the hardest level won against (-1 = none).
static func missing_level(level: int, beaten: int) -> int:
	if level == GameTypes.Level.HARD and beaten < GameTypes.Level.MEDIUM:
		return GameTypes.Level.MEDIUM
	return -1


## The bigger of two size keys ("" counts as nothing).
static func bigger_size(a: String, b: String) -> String:
	return a if SIZE_ORDER.find(a) >= SIZE_ORDER.find(b) else b
