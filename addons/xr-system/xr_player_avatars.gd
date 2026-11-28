extends Node3D

## Owns the player representations independently of optional adapters.
##
## The assembly drives its first (local) player directly from XRSystem. An
## optional recorder may also request an immediate refresh before sampling; the
## refresh is idempotent and deliberately remains part of the player contract.

@onready var local_player: Node = get_child(0) if get_child_count() > 0 else null


func _ready() -> void:
	if local_player and local_player.has_method("PF_initlocalplayer"):
		local_player.PF_initlocalplayer()


func _process(delta: float) -> void:
	if not local_player:
		return
	if local_player.has_method("PF_processlocalavatarposition"):
		local_player.PF_processlocalavatarposition(delta)
