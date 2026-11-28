class_name SaveGame
extends RefCounted
## The game in progress, saved to user:// after every move so it survives the app being closed.
## Holds the GameSession plus how the match was set up (mode, AI side and level).

const PATH := "user://savegame.json"

## Tests redirect this so they never touch the player's save.
static var path := PATH


static func exists() -> bool:
	return FileAccess.file_exists(path)


static func write(session: GameSession, mode: GameTypes.Mode, ai_side: int, ai_level: GameTypes.Level) -> void:
	var data := {
		"mode": GameTypes.mode_key(mode), "ai_side": ai_side, "ai_level": GameTypes.level_key(ai_level),
		"session": session.to_dict(), "saved_at": Time.get_unix_time_from_system(),
	}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


## Returns {"session", "mode", "ai_side", "ai_level"} or {} if there is no usable save.
static func read() -> Dictionary:
	if not exists():
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return {}
	var session := GameSession.from_dict(parsed.get("session", {}))
	if session == null or session.over:
		return {}
	return {
		"session": session,
		"mode": GameTypes.mode_from_key(str(parsed.get("mode", "ai"))),
		"ai_side": clampi(int(parsed.get("ai_side", 1)), -1, 1),
		"ai_level": GameTypes.level_from_key(str(parsed.get("ai_level", "medium"))),
	}


static func clear() -> void:
	if exists():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
