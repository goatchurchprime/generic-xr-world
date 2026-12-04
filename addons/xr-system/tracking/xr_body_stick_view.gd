extends Node3D

## A literal XRBodyTracker diagnostic: markers require valid positions and a
## stick is visible only when both explicitly connected endpoints are valid.

const JOINT_SIZE := 0.006
const STICK_WIDTH := 0.002
const LINKS := [
	[XRBodyTracker.JOINT_ROOT, XRBodyTracker.JOINT_HIPS],
	[XRBodyTracker.JOINT_HIPS, XRBodyTracker.JOINT_SPINE],
	[XRBodyTracker.JOINT_SPINE, XRBodyTracker.JOINT_CHEST],
	[XRBodyTracker.JOINT_CHEST, XRBodyTracker.JOINT_UPPER_CHEST],
	[XRBodyTracker.JOINT_UPPER_CHEST, XRBodyTracker.JOINT_NECK],
	[XRBodyTracker.JOINT_NECK, XRBodyTracker.JOINT_HEAD],
	[XRBodyTracker.JOINT_HEAD, XRBodyTracker.JOINT_HEAD_TIP],
	[XRBodyTracker.JOINT_UPPER_CHEST, XRBodyTracker.JOINT_LEFT_SHOULDER],
	[XRBodyTracker.JOINT_LEFT_SHOULDER, XRBodyTracker.JOINT_LEFT_UPPER_ARM],
	[XRBodyTracker.JOINT_LEFT_UPPER_ARM, XRBodyTracker.JOINT_LEFT_LOWER_ARM],
	[XRBodyTracker.JOINT_LEFT_LOWER_ARM, XRBodyTracker.JOINT_LEFT_HAND],
	[XRBodyTracker.JOINT_UPPER_CHEST, XRBodyTracker.JOINT_RIGHT_SHOULDER],
	[XRBodyTracker.JOINT_RIGHT_SHOULDER, XRBodyTracker.JOINT_RIGHT_UPPER_ARM],
	[XRBodyTracker.JOINT_RIGHT_UPPER_ARM, XRBodyTracker.JOINT_RIGHT_LOWER_ARM],
	[XRBodyTracker.JOINT_RIGHT_LOWER_ARM, XRBodyTracker.JOINT_RIGHT_HAND],
	[XRBodyTracker.JOINT_HIPS, XRBodyTracker.JOINT_LEFT_UPPER_LEG],
	[XRBodyTracker.JOINT_LEFT_UPPER_LEG, XRBodyTracker.JOINT_LEFT_LOWER_LEG],
	[XRBodyTracker.JOINT_LEFT_LOWER_LEG, XRBodyTracker.JOINT_LEFT_FOOT],
	[XRBodyTracker.JOINT_LEFT_FOOT, XRBodyTracker.JOINT_LEFT_TOES],
	[XRBodyTracker.JOINT_HIPS, XRBodyTracker.JOINT_RIGHT_UPPER_LEG],
	[XRBodyTracker.JOINT_RIGHT_UPPER_LEG, XRBodyTracker.JOINT_RIGHT_LOWER_LEG],
	[XRBodyTracker.JOINT_RIGHT_LOWER_LEG, XRBodyTracker.JOINT_RIGHT_FOOT],
	[XRBodyTracker.JOINT_RIGHT_FOOT, XRBodyTracker.JOINT_RIGHT_TOES],
]

var _body: XRBodyTracker
var _markers: Array[MeshInstance3D] = []
var _sticks: Array[MeshInstance3D] = []
var _tracked_material := StandardMaterial3D.new()
var _inferred_material := StandardMaterial3D.new()
var _stick_material := StandardMaterial3D.new()


func _ready() -> void:
	_tracked_material.albedo_color = Color(0.1, 0.95, 0.25)
	_inferred_material.albedo_color = Color(1.0, 0.65, 0.08)
	_stick_material.albedo_color = Color(0.2, 0.75, 1.0)
	for joint in range(XRBodyTracker.JOINT_MAX):
		var marker := MeshInstance3D.new()
		var cube := BoxMesh.new()
		cube.size = Vector3.ONE * JOINT_SIZE
		marker.mesh = cube
		marker.visible = false
		add_child(marker)
		_markers.append(marker)
	for link in _all_links():
		var stick := MeshInstance3D.new()
		var cuboid := BoxMesh.new()
		cuboid.size = Vector3.ONE
		cuboid.material = _stick_material
		stick.mesh = cuboid
		stick.visible = false
		add_child(stick)
		_sticks.append(stick)


func set_body_tracker(body: XRBodyTracker) -> void:
	_body = body


func _process(_delta: float) -> void:
	if _body == null:
		return
	var valid := PackedByteArray()
	valid.resize(XRBodyTracker.JOINT_MAX)
	for joint in range(XRBodyTracker.JOINT_MAX):
		var flags := int(_body.get_joint_flags(joint))
		var position_valid := bool(flags & XRBodyTracker.JOINT_FLAG_POSITION_VALID)
		valid[joint] = 1 if position_valid else 0
		var marker := _markers[joint]
		marker.visible = position_valid
		if position_valid:
			marker.transform = _body.get_joint_transform(joint)
			marker.material_override = (
				_tracked_material if flags & XRBodyTracker.JOINT_FLAG_POSITION_TRACKED
				else _inferred_material
			)
	var links := _all_links()
	for index in range(links.size()):
		var endpoints: Array = links[index]
		var stick := _sticks[index]
		stick.visible = bool(valid[endpoints[0]] and valid[endpoints[1]])
		if stick.visible:
			_place_stick(
				stick,
				_body.get_joint_transform(endpoints[0]),
				_body.get_joint_transform(endpoints[1])
			)


func _all_links() -> Array:
	var result := LINKS.duplicate(true)
	_append_hand_links(result, true)
	_append_hand_links(result, false)
	return result


func _append_hand_links(result: Array, left: bool) -> void:
	var wrist := XRBodyTracker.JOINT_LEFT_WRIST if left else XRBodyTracker.JOINT_RIGHT_WRIST
	var starts := [
		XRBodyTracker.JOINT_LEFT_THUMB_METACARPAL if left else XRBodyTracker.JOINT_RIGHT_THUMB_METACARPAL,
		XRBodyTracker.JOINT_LEFT_INDEX_FINGER_METACARPAL if left else XRBodyTracker.JOINT_RIGHT_INDEX_FINGER_METACARPAL,
		XRBodyTracker.JOINT_LEFT_MIDDLE_FINGER_METACARPAL if left else XRBodyTracker.JOINT_RIGHT_MIDDLE_FINGER_METACARPAL,
		XRBodyTracker.JOINT_LEFT_RING_FINGER_METACARPAL if left else XRBodyTracker.JOINT_RIGHT_RING_FINGER_METACARPAL,
		XRBodyTracker.JOINT_LEFT_PINKY_FINGER_METACARPAL if left else XRBodyTracker.JOINT_RIGHT_PINKY_FINGER_METACARPAL,
	]
	var lengths := [4, 5, 5, 5, 5]
	for finger in range(starts.size()):
		#result.append([wrist, starts[finger]])  # this would otherwise be 5 parallel branches
		for offset in range(lengths[finger] - 1):
			result.append([starts[finger] + offset, starts[finger] + offset + 1])


func _place_stick(stick: Node3D, from: Transform3D, to: Transform3D) -> void:
	var delta := to.origin - from.origin
	var length := delta.length()
	if length <= 0.00001:
		stick.visible = false
		return
	stick.transform = Transform3D(
		from.basis.scaled_local(Vector3(STICK_WIDTH, length, STICK_WIDTH)), # Basis(right, up, forward).scaled_local(Vector3(STICK_WIDTH, length, STICK_WIDTH)),
		(from.origin + to.origin) * 0.5
	)
