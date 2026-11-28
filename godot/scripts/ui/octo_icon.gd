@tool
class_name OctoIcon
extends Control
## A single octopus icon (vector), optionally bobbing.

@export_range(0, 1) var player := 0:
	set(v):
		player = v
		queue_redraw()
@export var nervous := false:
	set(v):
		nervous = v
		queue_redraw()
@export var bob := false
## Painted pose to show (idle, charged, fly, win, sad); `nervous` overrides it with charged.
@export_enum("idle", "charged", "fly", "win", "sad") var pose := "idle":
	set(v):
		pose = v
		queue_redraw()

var _t := 0.0


## px > 0 sets the size when created from code. Scenes set custom_minimum_size themselves;
## it is applied before the script is attached, so _init must not overwrite it.
func _init(p := 0, px := 0.0) -> void:
	player = p
	if px > 0.0:
		custom_minimum_size = Vector2(px, px)
	mouse_filter = MOUSE_FILTER_IGNORE
	size_flags_vertical = SIZE_SHRINK_CENTER


func _ready() -> void:
	add_to_group("octo_icons")  # redrawn once the baked textures exist


func _process(delta: float) -> void:
	if bob:
		_t += delta
		queue_redraw()


func _draw() -> void:
	var s := minf(size.x, size.y) / 100.0
	var off := Vector2.ZERO
	if bob:
		off.y = -sin(_t * TAU / 1.6) * s * 4.0
	var origin := (size - Vector2(100, 100) * s) * 0.5 + off
	var tex := Art.octo(player, "charged" if nervous else pose)
	if tex:
		draw_texture_rect(tex, Rect2(origin, Vector2(100, 100) * s), false)
	else:
		draw_set_transform(origin, 0.0, Vector2(s, s))
		OctoArt.draw_octopus(self, OctoArt.BODY[player], OctoArt.DARK[player], nervous)
