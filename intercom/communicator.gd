extends "res://addons/xr-networking/communicator/communicator.gd"

# Local experiment policy stays out of the reusable scene.
func _local_link() -> void:
	var status := preload("res://intercom/loopback.gd")._connect_local(self, not desktop_mode, 35493)
	if status:
		%Status.text = status

func _set_seat(seat: int) -> void:
	var player: Node = _pc.LocalPlayer
	if seat == 1:
		player.add_to_group(&"three_spawn_spots")
	preload("res://addons/xr-system/players/xr_player_avatars.gd")._apply_name(player, "P%d · %s" % [seat, player.playername()])
	%ShareCamera.button_pressed = seat in [1, 3]
	_open(&"Call")
