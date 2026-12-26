extends Node

@onready var _gateway := $"../XRMultiplayerSystem/Viewport/NetworkGateway"
@onready var _pc: Node = _gateway.PlayerConnections
var _sequence := 0
var _last_pose := Transform3D.IDENTITY
var _last_sent := -1000
var _feeds := {}

func _remove_feed(id: int) -> void:
	if _feeds.erase(id):
		_rebuild_picker()

func _rebuild_picker() -> void:
	pass

func _accept_camera(player: Node3D) -> bool:
	return player in _pc.RemotePlayers

@rpc("any_peer", "call_remote", "unreliable")
func rpc_camera(sequence: int, local_pose: Transform3D) -> void:
	if sequence <= 0 or not local_pose.is_finite() or local_pose.origin.length() > 100.0 \
			or not is_equal_approx(local_pose.basis.determinant(), 1.0) \
			or not local_pose.basis.orthonormalized().is_equal_approx(local_pose.basis):
		return
	var id := multiplayer.get_remote_sender_id()
	var player: Node3D = _pc.PlayersNode.get_node_or_null(_pc.playernamefromnetworkid(id))
	if not player or not _accept_camera(player):
		return
	var fresh := not _feeds.has(id)
	if not fresh and sequence <= _feeds[id].sequence:
		return
	_feeds[id] = {"player": player, "sequence": sequence, "pose": local_pose, "received": Time.get_ticks_msec()}
	if fresh:
		_rebuild_picker()

func _broadcast_camera(pose: Transform3D) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_sent < (500 if pose.is_equal_approx(_last_pose) else 34):
		return
	_sequence += 1
	_last_sent = now
	_last_pose = pose
	rpc_camera.rpc(_sequence, pose)
