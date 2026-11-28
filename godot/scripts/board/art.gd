@tool
class_name Art
extends RefCounted
## The painted art in assets/art (made from art_source/ by tools/process_art.gd).
## Everything that draws art asks here: a missing file returns null and the caller keeps its
## vector look, so art can be added or replaced one file at a time.

const DIR := "res://assets/art/"
const COLORS := ["red", "blue"]
const POSES := ["idle", "charged", "fly", "win", "sad"]

## Board frame 9-slice: margins (texture px) covering the rounded corners; RIM is the rim width
## and LIP the extra depth of the bottom edge, both as drawn on screen.
const FRAME_MARGIN := 40
const FRAME_MARGIN_BOTTOM := 46
const FRAME_RIM := 24.0
const FRAME_LIP := 6.0

static var _cache := {}


## Texture `name` (file name without .png), or null if the file does not exist.
static func tex(name: String) -> Texture2D:
	if _cache.has(name):
		return _cache[name]
	var path := DIR + name + ".png"
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_cache[name] = t
	return t


## Frames of a sprite strip made of equal square cells (frame size = strip height).
static func frames(name: String) -> Array[Texture2D]:
	var key := name + "#frames"
	if _cache.has(key):
		return _cache[key]
	var out: Array[Texture2D] = []
	var t := tex(name)
	if t:
		var s := t.get_height()
		for k in t.get_width() / s:
			var a := AtlasTexture.new()
			a.atlas = t
			a.region = Rect2(k * s, 0, s, s)
			out.append(a)
	_cache[key] = out
	return out


## Octopus of player p (0 red, 1 blue) in `pose`: the painted one, else the vector octopus
## baked at startup (idle / charged), else null so the caller draws vectors.
static func octo(p: int, pose: String) -> Texture2D:
	var t := tex("octo_%s_%s" % [COLORS[p], pose])
	if t or Engine.is_editor_hint():
		return t
	return OctoArt.baked[p][1 if pose == "charged" else 0]


## Every painted octopus needed on the board exists (then the vector bake can be skipped).
static func has_board_octopi() -> bool:
	for c in COLORS:
		for pose in ["idle", "charged"]:
			if tex("octo_%s_%s" % [c, pose]) == null:
				return false
	return true
