class_name OctoBaker
extends RefCounted
## Bakes the vector octopus into textures once (idle + nervous for each side) and stores them in
## OctoArt.baked, which the board and the icons draw (1 draw call instead of dozens).
## Only needed while painted octopi (assets/art/octo_*_idle / _charged) are missing; see Art.octo().


static func bake(host: Node) -> void:
	if DisplayServer.get_name() == "headless" or Art.has_board_octopi():
		return  # nothing to draw on, or the painted octopi are used instead
	var vps: Array[SubViewport] = []
	for p in 2:
		for nerv in 2:
			var vp := SubViewport.new()
			vp.size = Vector2i(256, 256)
			vp.transparent_bg = true
			vp.msaa_2d = Viewport.MSAA_4X
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			vp.add_child(OctoPainter.new(p, nerv == 1, 256.0))
			host.add_child(vp)
			vps.append(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for k in vps.size():
		var img := vps[k].get_texture().get_image()
		if img and not img.is_empty():
			img.generate_mipmaps()
			OctoArt.baked[k / 2][k % 2] = ImageTexture.create_from_image(img)
		vps[k].queue_free()
	host.get_tree().call_group("octo_icons", "queue_redraw")
