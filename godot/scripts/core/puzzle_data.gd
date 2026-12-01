class_name PuzzleData
extends RefCounted
## Puzzle levels (prototype and solver checks: web_demo/puzzles.html). Pure data.
## Cells are row-major (index = row * cols + col). seed = [[cell, player, count], ...].
## goal: "win"     wipe out blue within `moves` red moves (default 1); blue answers in between
##                 with its best defence (PuzzleJudge.blue_reply)
##       "capture" capture at least `need` blue octopi with one move
##       "safe"    after your move, blue's best reply captures nothing
## answer: the only first move that works (tests/test_puzzles.gd checks this for every level).
## Text keys: PZ_T_<ID> (title), PZ_TIP_<ID> (tip after a miss) in i18n/strings.csv.

## tip_after / hand_after: misses before the tip and then the hand on the answer show up.
const CHAPTERS := [
	{"id": "adv", "tip_after": 1, "hand_after": 2, "levels": [
		{"id": "spark", "rows": 3, "cols": 3, "goal": "win", "answer": 0,
			"seed": [[0, 0, 1], [8, 0, 1], [1, 1, 2], [2, 1, 1], [4, 1, 1]]},
		{"id": "first", "rows": 3, "cols": 3, "goal": "win", "answer": 1,
			"seed": [[1, 0, 2], [6, 0, 1], [4, 1, 3], [5, 1, 2]]},
		{"id": "safe", "rows": 4, "cols": 4, "goal": "safe", "answer": 5,
			"seed": [[10, 1, 3], [0, 1, 1], [11, 1, 2], [12, 1, 1], [3, 1, 1]]},
		{"id": "corner", "rows": 4, "cols": 4, "goal": "capture", "need": 6, "answer": 0,
			"seed": [[0, 0, 1], [1, 1, 2], [2, 1, 1], [4, 1, 2], [8, 1, 1], [10, 0, 3], [11, 1, 1], [14, 1, 1], [15, 1, 1]]},
		{"id": "relay", "rows": 4, "cols": 4, "goal": "win", "answer": 0,
			"seed": [[0, 0, 1], [1, 1, 2], [2, 1, 2], [3, 1, 1], [7, 1, 2], [11, 1, 1], [12, 0, 1], [9, 0, 3]]},
		{"id": "defuse", "rows": 5, "cols": 5, "goal": "safe", "answer": 8,
			"seed": [[9, 0, 1], [18, 0, 3], [8, 0, 3], [21, 0, 2], [7, 1, 3], [24, 1, 1], [11, 1, 1], [13, 1, 1]]},
		{"id": "patience", "rows": 3, "cols": 3, "goal": "win", "moves": 2, "answer": 5,
			"seed": [[3, 0, 1], [5, 0, 1], [8, 0, 1], [4, 0, 3], [7, 1, 1], [6, 1, 1]]},
		{"id": "finale", "rows": 5, "cols": 5, "goal": "win", "answer": 0,
			"seed": [[0, 0, 1], [1, 1, 2], [2, 1, 2], [3, 1, 2], [4, 1, 1], [9, 1, 2], [14, 1, 2], [19, 1, 2], [24, 1, 1],
				[23, 1, 2], [22, 1, 2], [21, 1, 2], [12, 0, 3], [17, 1, 1], [10, 0, 2]]},
	]},
	# Master: solutions that are hard to see; each checked against perfect defence.
	{"id": "master", "tip_after": 2, "hand_after": 3, "levels": [
		# fill the last hole: blue must stack on itself
		{"id": "squeeze", "rows": 3, "cols": 3, "goal": "win", "moves": 2, "answer": 4,
			"seed": [[0, 0, 1], [2, 0, 1], [5, 0, 2], [1, 0, 2], [8, 0, 1], [6, 1, 1], [3, 1, 1], [7, 1, 1]]},
		# blue eats 5 and is overloaded by it
		{"id": "sacrifice", "rows": 3, "cols": 3, "goal": "win", "moves": 2, "answer": 5,
			"seed": [[8, 0, 1], [1, 0, 2], [4, 0, 2], [3, 0, 2], [2, 1, 1], [7, 1, 1], [6, 1, 1]]},
		# blue eats all but one corner, which wins
		{"id": "lastone", "rows": 3, "cols": 3, "goal": "win", "moves": 2, "answer": 4,
			"seed": [[8, 0, 1], [2, 0, 1], [4, 0, 2], [1, 0, 1], [7, 1, 2], [6, 1, 1], [0, 1, 1]]},
		# two captures look the same; one leaves blue a safe hole
		{"id": "twins", "rows": 4, "cols": 4, "goal": "win", "moves": 2, "answer": 1,
			"seed": [[1, 0, 2], [0, 0, 1], [11, 0, 2], [13, 0, 2], [15, 0, 1], [4, 0, 1], [3, 0, 1], [2, 0, 1], [5, 1, 3], [8, 1, 2], [14, 1, 1]]},
		# the first move feeds a trembling corner
		{"id": "gift", "rows": 3, "cols": 3, "goal": "win", "moves": 3, "answer": 1,
			"seed": [[4, 0, 2], [5, 0, 1], [7, 0, 2], [2, 0, 1], [0, 1, 1], [8, 1, 1], [6, 1, 1]]},
		# give up two octopi, win in three
		{"id": "retreat", "rows": 3, "cols": 3, "goal": "win", "moves": 3, "answer": 4,
			"seed": [[5, 0, 1], [8, 0, 1], [2, 0, 1], [7, 0, 1], [3, 1, 2], [6, 1, 1], [0, 1, 1]]},
	]},
]


static func levels(chapter: int) -> Array:
	return CHAPTERS[chapter]["levels"]


static func level(chapter: int, k: int) -> Dictionary:
	return CHAPTERS[chapter]["levels"][k]


static func moves(lv: Dictionary) -> int:
	return int(lv.get("moves", 1))


## Indices of the levels of `chapter` whose ids are in `solved`.
static func solved_indices(chapter: int, solved: PackedStringArray) -> Array[int]:
	var out: Array[int] = []
	var lvs := levels(chapter)
	for k in lvs.size():
		if String(lvs[k]["id"]) in solved:
			out.append(k)
	return out


## First unsolved level of `chapter` (the last one when all are solved).
static func first_unsolved(chapter: int, solved: PackedStringArray) -> int:
	var lvs := levels(chapter)
	for k in lvs.size():
		if not String(lvs[k]["id"]) in solved:
			return k
	return lvs.size() - 1


## TutPictogram kind for a level's goal.
static func pic_kind(lv: Dictionary) -> String:
	match String(lv["goal"]):
		"capture":
			return "take"
		"safe":
			return "safe"
	return "win_steps" if moves(lv) > 1 else "win"


## Translation key of a level's goal line ({0} = `need` for capture).
static func goal_key(lv: Dictionary) -> String:
	match String(lv["goal"]):
		"capture":
			return "PZ_GOAL_CAPTURE"
		"safe":
			return "PZ_GOAL_DEFUSE" if lv["id"] == "defuse" else "PZ_GOAL_SAFE"
	return "PZ_GOAL_WIN%d" % moves(lv)
