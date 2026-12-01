class_name TutorHints
extends RefCounted
## The move the tutorial's practice game points at for the player (red, side 0). Pure rules,
## no nodes. Always returns a legal cell while red has one, so the hand always has a target:
## a winning move, else the biggest capture, else an empty safe corner early on, else a safe
## cell to charge, else any legal cell. -1 only when red cannot move.

const P := 0
const Q := 1


static func best(rules: GameRules, st: GameRules.State, moves: int) -> int:
	var enemy := rules.total(st, Q)
	var cap_cell := -1
	var cap_n := 0
	var first := -1
	for i in rules.n:
		if not rules.is_legal(st, P, i):
			continue
		if first < 0:
			first = i
		var s1 := st.copy()
		if rules.sim_move(s1, i, P, moves + 1)["win"]:
			return i
		var c := enemy - rules.total(s1, Q)
		if c > cap_n:
			cap_n = c
			cap_cell = i
	if cap_cell >= 0:
		return cap_cell
	if moves < 2:
		for i in rules.n:
			if rules.crit[i] == 2 and st.owner[i] == GameRules.EMPTY and not _danger(rules, st, i):
				return i
	for i in rules.n:
		if st.owner[i] == P and st.count[i] < rules.crit[i] - 1 and not _danger(rules, st, i):
			return i
	for i in rules.n:
		if st.owner[i] == GameRules.EMPTY and not _danger(rules, st, i):
			return i
	return first


## Cell i sits next to a blue cell that bursts with one more octopus.
static func _danger(rules: GameRules, st: GameRules.State, i: int) -> bool:
	for j in rules.nb[i]:
		if st.owner[j] == Q and st.count[j] == rules.crit[j] - 1:
			return true
	return false
