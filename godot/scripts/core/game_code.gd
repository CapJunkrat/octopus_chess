class_name GameCode
extends RefCounted
## A game as one line of text, for bug reports: app version, setup, starting position and every
## move, with a checksum. Copy it in Settings; paste it back (Settings, or `-- --game-code=...`
## on the command line) to replay the game exactly.
##
## Format: OCTO1:<app version>:<base64url payload>
## Payload bytes: rows, cols, flags, ai level, start_cur, start_moves (u16),
##   [start position: one byte per cell, owner+1 in bits 0-1, count in bits 2-7, if flag set],
##   move count (u16), one byte per move (cell index), Fletcher-16 checksum (u16).
## flags: bit0 two players, bits1-2 ai_side+1, bit3 check_win, bit4 has start position, bit5 first.

const PREFIX := "OCTO1"


static func encode(session: GameSession, mode: GameTypes.Mode, ai_side: int, ai_level: GameTypes.Level,
		app_version: String) -> String:
	var d := session.to_dict()
	var owner: Array = d["start_owner"]
	var count: Array = d["start_count"]
	var has_start := owner.any(func(o: int) -> bool: return o != -1)
	var b := PackedByteArray()
	b.append(session.rules.rows)
	b.append(session.rules.cols)
	var flags := (1 if mode == GameTypes.Mode.TWO_PLAYER else 0) | ((ai_side + 1) << 1) \
		| ((1 if session.check_win else 0) << 3) | ((1 if has_start else 0) << 4) | (session.first << 5)
	b.append(flags)
	b.append(ai_level)
	b.append(int(d["start_cur"]))
	_u16(b, int(d["start_moves"]))
	if has_start:
		for i in owner.size():
			b.append((int(owner[i]) + 1) | (mini(int(count[i]), 63) << 2))
	var played: Array = d["played"]
	_u16(b, played.size())
	for c in played:
		b.append(int(c))
	_u16(b, _checksum(b))
	var text := Marshalls.raw_to_base64(b).replace("+", "-").replace("/", "_").replace("=", "")
	return "%s:%s:%s" % [PREFIX, app_version, text]


## Returns {"session", "mode", "ai_side", "ai_level", "version"}, or {"error": reason}.
static func decode(code: String) -> Dictionary:
	var parts := code.strip_edges().split(":")
	if parts.size() != 3 or parts[0] != PREFIX:
		return {"error": "not a game code"}
	var text := parts[2].replace("-", "+").replace("_", "/")
	while text.length() % 4 != 0:
		text += "="
	var b := Marshalls.base64_to_raw(text)
	if b.size() < 11:
		return {"error": "too short"}
	var body := b.slice(0, b.size() - 2)
	if _checksum(body) != _be16(b, b.size() - 2):
		return {"error": "checksum mismatch (code damaged or incomplete)"}
	var rows := b[0]
	var cols := b[1]
	if rows < 3 or cols < 3 or rows > 15 or cols > 15:
		return {"error": "bad board size"}
	var flags := b[2]
	var level := b[3]
	var start_cur := b[4]
	var start_moves := _be16(b, 5)
	var at := 7
	var session := GameSession.new(rows, cols, (flags >> 3) & 1 == 1, (flags >> 5) & 1)
	if (flags >> 4) & 1 == 1:
		if at + session.rules.n > body.size():
			return {"error": "truncated start position"}
		for i in session.rules.n:
			var v := b[at + i]
			session.st.owner[i] = clampi((v & 3) - 1, -1, 1)
			session.st.count[i] = v >> 2
		at += session.rules.n
	session.cur = clampi(start_cur, 0, 1)
	session.moves = start_moves
	if at + 2 > body.size():
		return {"error": "truncated"}
	var n_moves := _be16(b, at)
	at += 2
	if at + n_moves != body.size():
		return {"error": "move list length mismatch"}
	var cells := []
	for k in n_moves:
		cells.append(b[at + k])
	if not session.replay(cells):
		return {"error": "contains an illegal move"}
	return {
		"session": session,
		"mode": GameTypes.Mode.TWO_PLAYER if flags & 1 else GameTypes.Mode.VS_AI,
		"ai_side": ((flags >> 1) & 3) - 1,
		"ai_level": clampi(level, 0, GameTypes.Level.size() - 1),
		"version": parts[1],
	}


static func _u16(b: PackedByteArray, v: int) -> void:
	b.append((v >> 8) & 0xFF)
	b.append(v & 0xFF)


static func _be16(b: PackedByteArray, at: int) -> int:
	return (b[at] << 8) | b[at + 1]


static func _checksum(b: PackedByteArray) -> int:
	var s1 := 0
	var s2 := 0
	for v in b:
		s1 = (s1 + v) % 255
		s2 = (s2 + s1) % 255
	return (s2 << 8) | s1
