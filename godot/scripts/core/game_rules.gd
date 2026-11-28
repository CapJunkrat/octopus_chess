class_name GameRules
extends RefCounted
## Pure Chain Reaction rules (critical-mass version) plus the heuristic AI.
## No nodes and no rendering, so it can be tested headless and run on a worker thread.
## Port of the `<script id="engine">` block in web_demo/game.html; keep the two in sync.

## A chain stops after this many waves no matter what is left: a board that cannot settle
## (more octopi than it can hold) would otherwise burst forever. Leftover full cells burst the
## next time a move reaches them.
const MAX_WAVE := 200
const EMPTY := -1
## How many of the best first-ply candidates get the opponent look-ahead.
const LOOKAHEAD_K := 24


class State:
	## owner[i]: -1 empty, 0 red, 1 blue. count[i]: octopi in the cell.
	var owner := PackedInt32Array()
	var count := PackedInt32Array()

	func copy() -> State:
		var s := State.new()
		s.owner = owner.duplicate()
		s.count = count.duplicate()
		return s


var rows: int
var cols: int
var n: int
## Critical mass of each cell = number of orthogonal neighbours (corner 2, edge 3, inner 4).
var crit := PackedInt32Array()
var nb: Array[PackedInt32Array] = []


func _init(p_rows: int, p_cols: int) -> void:
	rows = p_rows
	cols = p_cols
	n = rows * cols
	crit.resize(n)
	for r in rows:
		for c in cols:
			var list := PackedInt32Array()
			if r > 0:
				list.append((r - 1) * cols + c)
			if r < rows - 1:
				list.append((r + 1) * cols + c)
			if c > 0:
				list.append(r * cols + c - 1)
			if c < cols - 1:
				list.append(r * cols + c + 1)
			nb.append(list)
			crit[r * cols + c] = list.size()


func new_state() -> State:
	var s := State.new()
	s.owner.resize(n)
	s.owner.fill(EMPTY)
	s.count.resize(n)
	s.count.fill(0)
	return s


func is_legal(st: State, p: int, i: int) -> bool:
	return st.owner[i] == EMPTY or st.owner[i] == p


func total(st: State, p: int) -> int:
	var s := 0
	for i in n:
		if st.owner[i] == p:
			s += st.count[i]
	return s


func has_any(st: State, p: int) -> bool:
	for i in n:
		if st.owner[i] == p:
			return true
	return false


## One wave: every cell in `frontier` at or above critical mass explodes at the same time.
## count -= crit (not reset to 0); the owner is cleared only when the count reaches 0.
## Returns {} when nothing explodes, else {"boom": cells that exploded, "hits": one entry per octopus sent}.
func wave_step(st: State, frontier: PackedInt32Array) -> Dictionary:
	var seen := PackedByteArray()
	seen.resize(n)
	seen.fill(0)
	var boom := PackedInt32Array()
	for i in frontier:
		if seen[i] == 0:
			seen[i] = 1
			if st.count[i] >= crit[i]:
				boom.append(i)
	if boom.is_empty():
		return {}
	var hits := PackedInt32Array()
	for i in boom:
		st.count[i] -= crit[i]
		if st.count[i] == 0:
			st.owner[i] = EMPTY
		hits.append_array(nb[i])
	return {"boom": boom, "hits": hits}


## Each hit adds one octopus and converts the whole cell to player p.
## Returns the captured (previously enemy) cells as dictionary keys.
func apply_hits(st: State, p: int, hits: PackedInt32Array) -> Dictionary:
	var flipped := {}
	for j in hits:
		if st.owner[j] != EMPTY and st.owner[j] != p:
			flipped[j] = true
		st.owner[j] = p
		st.count[j] += 1
	return flipped


## One recorded wave of a chain reaction, for replaying as animation.
class Wave:
	var boom: PackedInt32Array  ## cells that burst this wave
	var hits: PackedInt32Array  ## one entry per octopus sent (cells may repeat)
	var flipped: Dictionary     ## cells captured from the opponent (keys)
	var mid: State              ## board after the bursting cells lost their octopi
	var post: State             ## board after the octopi landed


## A whole move, computed at once: the presenter only replays it.
class MoveResult:
	var cell: int
	var player: int
	var placed: State           ## board right after the octopus was added
	var waves: Array[Wave] = []
	var won := false            ## the chain was cut short because the opponent was wiped out
	var capped := false         ## the chain hit MAX_WAVE and was stopped with cells still full


## Plays cell i for player p on `st` (mutated to the final board) and records every wave.
## Same rules as sim_move; with check_win the chain stops at the wave that wipes out the opponent.
func play_move(st: State, i: int, p: int, moves_after: int, check_win := true) -> MoveResult:
	var res := MoveResult.new()
	res.cell = i
	res.player = p
	st.owner[i] = p
	st.count[i] += 1
	res.placed = st.copy()
	var frontier := PackedInt32Array([i])
	while res.waves.size() < MAX_WAVE:
		var s := wave_step(st, frontier)
		if s.is_empty():
			break
		var w := Wave.new()
		w.boom = s["boom"]
		w.hits = s["hits"]
		w.mid = st.copy()
		w.flipped = apply_hits(st, p, w.hits)
		w.post = st.copy()
		res.waves.append(w)
		if check_win and moves_after >= 2 and not has_any(st, 1 - p):
			res.won = true
			break
		frontier = w.boom + w.hits
	if res.waves.size() == MAX_WAVE and not res.won:
		res.capped = not wave_step(st.copy(), frontier).is_empty()
	return res


## Plays a whole move without animation or recording (fast path for the AI).
## moves_after = total placements including this one.
func sim_move(st: State, i: int, p: int, moves_after: int) -> Dictionary:
	st.owner[i] = p
	st.count[i] += 1
	var frontier := PackedInt32Array([i])
	var w := 0
	while w < MAX_WAVE:
		var s := wave_step(st, frontier)
		if s.is_empty():
			break
		w += 1
		var boom: PackedInt32Array = s["boom"]
		var hits: PackedInt32Array = s["hits"]
		apply_hits(st, p, hits)
		if moves_after >= 2 and not has_any(st, 1 - p):
			return {"win": true, "waves": w}
		frontier = boom + hits
	return {"win": false, "waves": w}


## Heuristic AI. level:
##   EASY   - 40% of moves are random; otherwise greedy on captures with lots of noise, ignores danger.
##   MEDIUM - full one-move heuristic (captures, corners/edges, danger, charging), no look-ahead.
##   HARD   - MEDIUM + checks the opponent's best reply for the top candidates.
##   TUTOR  - tutorial practice partner that is built to lose (see _tutor_choose).
func ai_choose(st: State, p: int, moves_so_far: int, rng: RandomNumberGenerator,
		level := GameTypes.Level.HARD) -> int:
	var cells := PackedInt32Array()
	for i in n:
		if is_legal(st, p, i):
			cells.append(i)
	if cells.is_empty():
		return -1
	if level == GameTypes.Level.TUTOR:
		return _tutor_choose(st, p, moves_so_far, cells, rng)
	if level == GameTypes.Level.EASY and rng.randf() < 0.4:
		return cells[rng.randi_range(0, cells.size() - 1)]

	var q := 1 - p
	var en_before := total(st, q)
	var cands: Array = []
	for i in cells:
		var s1 := st.copy()
		var r := sim_move(s1, i, p, moves_so_far + 1)
		if r["win"]:
			return i
		# 1. captures through chain reactions (eating enemy charged cells)
		var score := (en_before - total(s1, q)) * 12.0 + float(r["waves"]) * 1.5
		if level == GameTypes.Level.EASY:
			score += rng.randf() * 30.0
		else:
			# 2. corners and edges first
			var k := crit[i]
			if st.owner[i] == EMPTY:
				score += 6.0 if k == 2 else (3.0 if k == 3 else 0.0)
			# 3. avoid stacking next to an enemy cell one away from exploding; 4. charge our own cells
			if s1.owner[i] == p:
				var threat := false
				for j in nb[i]:
					if s1.owner[j] == q and s1.count[j] == crit[j] - 1:
						threat = true
						break
				if threat:
					score -= 8.0 + s1.count[i] * 4.0
				elif s1.count[i] == k - 1:
					score += 4.0
			score += rng.randf() * (2.0 if level == GameTypes.Level.HARD else 5.0)
		cands.append([score, i, s1])
	cands.sort_custom(func(a, b): return a[0] > b[0])
	if level != GameTypes.Level.HARD:
		return cands[0][1]

	# hard: look at the opponent's best punish for the strongest candidates
	var best := -INF
	var best_i: int = cands[0][1]
	for idx in mini(cands.size(), LOOKAHEAD_K):
		var c: Array = cands[idx]
		var s1: State = c[2]
		var my_now := total(s1, p)
		var worst := 0
		var opp_win := false
		for j in n:
			if not is_legal(s1, q, j):
				continue
			var s2 := s1.copy()
			if sim_move(s2, j, q, moves_so_far + 2)["win"]:
				opp_win = true
				break
			worst = maxi(worst, my_now - total(s2, p))
		var score: float = c[0] - (5e5 if opp_win else worst * 9.0)
		if score > best:
			best = score
			best_i = c[1]
	return best_i


## Tutorial practice partner, built to lose: avoids winning and capturing whenever it can.
## For its first few moves it spreads out and stays out of reach so the game lasts a few turns;
## after that it sits next to the player's charged cells so the player gets captures.
func _tutor_choose(st: State, p: int, moves_so_far: int, cells: PackedInt32Array, rng: RandomNumberGenerator) -> int:
	var q := 1 - p
	var en_before := total(st, q)
	var early := moves_so_far < 6
	var best := -INF
	var best_i := cells[0]
	for i in cells:
		var s1 := st.copy()
		var r := sim_move(s1, i, p, moves_so_far + 1)
		var score := -1e6 if r["win"] else -(en_before - total(s1, q)) * 10.0
		var near_charged := false
		var near_player := false
		for j in nb[i]:
			if s1.owner[j] == q:
				near_player = true
				if s1.count[j] == crit[j] - 1:
					near_charged = true
		if early:
			if near_charged:
				score -= 6.0
			if not near_player:
				score += 2.0
			if st.owner[i] == EMPTY:
				score += 2.0  # spread out: more cells for the player to conquer
		elif near_charged:
			score += 4.0
		if s1.owner[i] == p and s1.count[i] == crit[i] - 1:
			score -= 2.0  # don't build its own threats
		score += rng.randf() * 3.0
		if score > best:
			best = score
			best_i = i
	return best_i
