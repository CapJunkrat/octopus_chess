class_name OctoPainter
extends Node2D
## Draws one octopus into a SubViewport so it can be baked into a texture (see Main._bake_textures).

var player := 0
var nervous := false
var px := 256.0


func _init(p := 0, nerv := false, p_px := 256.0) -> void:
	player = p
	nervous = nerv
	px = p_px


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(px, px) / 100.0)
	OctoArt.draw_octopus(self, OctoArt.BODY[player], OctoArt.DARK[player], nervous)
