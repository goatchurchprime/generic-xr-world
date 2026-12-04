extends Node3D

## Owns networking player representations independently of XR acquisition.
## XRSystem pushes an observation event; this assembly forwards it to the
## current local representation before PlayerFrameLocal snapshots its tracks.

@export var body_pipeline_path := NodePath("../XRSystem/BodyPipeline")

@onready var local_player: Node = get_child(0) if get_child_count() > 0 else null
@onready var body_pipeline: Node = get_node_or_null(body_pipeline_path)


func _ready() -> void:
	process_priority = -50
	if local_player and local_player.has_method("PF_initlocalplayer"):
		local_player.PF_initlocalplayer()
	if body_pipeline != null and body_pipeline.has_signal("body_observation_ready"):
		body_pipeline.body_observation_ready.connect(_on_body_observation_ready)


func _process(delta: float) -> void:
	# PlayerFrameLocal owns the pre-snapshot compatibility call in networking
	# mode. Solo mode retains it for player scenes not yet migrated to push.
	if local_player and not local_player.has_node("PlayerFrame") \
			and local_player.has_method("PF_processlocalavatarposition"):
		local_player.PF_processlocalavatarposition(delta)


func _on_body_observation_ready(body: XRBodyTracker, root_transform: Transform3D, auxiliary: Dictionary) -> void:
	if local_player and local_player.has_method("PF_setlocalbodyobservation"):
		local_player.PF_setlocalbodyobservation(body, root_transform, auxiliary)
