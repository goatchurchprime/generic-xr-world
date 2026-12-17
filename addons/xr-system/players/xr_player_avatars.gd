extends Node3D

## Owns networking player representations independently of XR acquisition.
@export var body_pipeline_path := NodePath("../XRSystem/BodyPipeline")

@onready var local_player: Node = get_child(0) if get_child_count() > 0 else null
@onready var body_pipeline: Node = get_node_or_null(body_pipeline_path)


func _ready() -> void:
	process_priority = -50
	if local_player and local_player.has_method("PF_initlocalplayer"):
		local_player.PF_initlocalplayer()


func _process(delta: float) -> void:
	# PlayerFrameLocal owns the pre-snapshot compatibility call in networking
	# mode. Solo mode calls the same hook once per frame.
	if local_player and not local_player.has_node("PlayerFrame") \
			and local_player.has_method("PF_processlocalavatarposition"):
		local_player.PF_processlocalavatarposition(delta)
