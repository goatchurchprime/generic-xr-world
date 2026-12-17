@tool
extends Node3D

## A literal XRBodyTracker diagnostic: markers require valid positions and a
## stick is visible only when both explicitly connected endpoints are valid.
## Ordinary chain sticks are children of their source markers, so they inherit
## the XRBody joint basis without correction. Explicit branch sticks instead
## connect their two endpoint positions. The scene owns the named topology,
## T-pose, and mesh dimensions.
##
## Marker faces expose the xr-system XRBody basis contract without conversion:
## +Y orange points to the canonical child, +Z blue faces anatomically forward,
## +X red is anatomical left/port, and -X green is anatomical right/starboard.

var _body: XRBodyTracker
var _markers: Array[MeshInstance3D] = []
var _sticks: Array[MeshInstance3D] = []


func _ready() -> void:
	_markers.clear()
	_markers.resize(XRBodyTracker.JOINT_MAX)
	_sticks.clear()
	for child in $Markers.get_children():
		var marker := child as MeshInstance3D
		var joint := int(marker.get_meta(&"joint", -1))
		if joint >= 0 and joint < XRBodyTracker.JOINT_MAX:
			_markers[joint] = marker
		for marker_child in marker.get_children():
			var stick := marker_child as MeshInstance3D
			if stick != null and stick.has_meta(&"from_joint") \
					and stick.has_meta(&"to_joint"):
				_sticks.append(stick)
	for child in $Sticks.get_children():
		var stick := child as MeshInstance3D
		if stick.has_meta(&"from_joint") and stick.has_meta(&"to_joint"):
			_sticks.append(stick)
	for joint in range(XRBodyTracker.JOINT_MAX):
		if _markers[joint] == null:
			push_error("XRBodyStickView is missing marker for joint %d" % joint)


func set_body_tracker(body: XRBodyTracker) -> void:
	_body = body
	if is_node_ready():
		_update_visuals()


func _process(_delta: float) -> void:
	_update_visuals()


func _update_visuals() -> void:
	if _body == null:
		return
	var valid := PackedByteArray()
	valid.resize(XRBodyTracker.JOINT_MAX)
	for joint in range(XRBodyTracker.JOINT_MAX):
		var flags := int(_body.get_joint_flags(joint))
		var position_valid := flags >= 0 and flags <= 0x0f \
			and bool(flags & XRBodyTracker.JOINT_FLAG_POSITION_VALID)
		valid[joint] = 1 if position_valid else 0
		var marker := _markers[joint]
		marker.visible = position_valid
		if position_valid:
			marker.transform = _body.get_joint_transform(joint)
	for stick in _sticks:
		var from_joint := int(stick.get_meta(&"from_joint"))
		var to_joint := int(stick.get_meta(&"to_joint"))
		stick.visible = bool(valid[from_joint] and valid[to_joint])
		if stick.visible:
			_place_stick(
				stick,
				_body.get_joint_transform(from_joint),
				_body.get_joint_transform(to_joint),
				bool(stick.get_meta(&"use_from_joint_basis", true))
			)


func _place_stick(stick: MeshInstance3D, from: Transform3D, to: Transform3D,
		use_from_joint_basis: bool) -> void:
	var delta := to.origin - from.origin
	var length := delta.length()
	if length <= 0.00001:
		stick.visible = false
		return
	var cuboid := stick.mesh as BoxMesh
	var cuboid_size := cuboid.size
	cuboid_size.y = length
	cuboid.size = cuboid_size
	if use_from_joint_basis:
		# The stick is a child of the from-joint marker. Its inherited basis is
		# therefore the body data; only its local midpoint needs updating.
		stick.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, length * 0.5, 0.0))
	else:
		stick.transform = Transform3D(
			Basis(Quaternion(Vector3.UP, delta / length)),
			(from.origin + to.origin) * 0.5
		)
