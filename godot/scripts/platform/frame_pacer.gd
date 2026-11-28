class_name FramePacer
extends Node
## Battery: 30 fps while only the idle bobbing moves, 60 during moves, AI thinking and effects.

const IDLE_FPS := 30
const ACTIVE_FPS := 60

@export var match_ctl: MatchController
@export var board: Board


func _process(_delta: float) -> void:
	var active := match_ctl.phase != MatchController.Phase.IDLE or board.is_animating()
	Engine.max_fps = ACTIVE_FPS if active else IDLE_FPS
