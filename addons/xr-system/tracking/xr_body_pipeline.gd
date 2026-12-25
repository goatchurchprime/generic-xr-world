extends Node

## Sample the view and hands first. XRBodyTracker is a diagnostic output only.
signal body_observation_ready(body: XRBodyTracker, root_transform: Transform3D, auxiliary: Dictionary)
const OpenXRBodyInput = preload("res://addons/xr-system/tracking/openxr_body_input.gd")
@export var observed_view_path: NodePath
var observed_body := XRBodyTracker.new()
var auxiliary_observations: Dictionary = {}
var observation_timestamp_usec := 0

@onready var _origin: XROrigin3D = get_parent().get_node("XROrigin3D")
@onready var _camera: XRCamera3D = _origin.get_node("XRCamera3D")
@onready var _left_controller: XRController3D = _origin.get_node("XRController3D_left")
@onready var _right_controller: XRController3D = _origin.get_node("XRController3D_right")
@onready var _simulator: Node = _origin.get_node("XRSimulator")
@onready var _observed_view: Node = get_node_or_null(observed_view_path)

var _monitor: Node
var _tracking: OpenXRBodyInput
var _last_steam_frame_summary := ""


func _ready() -> void:
	process_priority = -100
	var xr := get_parent()
	if xr.has_method(&"begin_stall_section") and xr.has_method(&"end_stall_section"):
		_monitor = xr
	# Capture the same grip and trigger pose that XR Tools displays this frame.
	for controller in [_left_controller, _right_controller]:
		var tree := controller.find_child("AnimationTree", true, false) as AnimationTree
		if tree:
			tree.process_priority = process_priority - 1
	_tracking = OpenXRBodyInput.new(
		_camera, _left_controller, _right_controller,
		func() -> bool: return bool(_simulator.get("enabled"))
	)
	if _observed_view != null and _observed_view.has_method("set_body_tracker"):
		_observed_view.call("set_body_tracker", observed_body)


func _process(_delta: float) -> void:
	if _monitor:
		_monitor.begin_stall_section(&"xr.tracking")
	observation_timestamp_usec = Time.get_ticks_usec()
	_tracking._sample()
	auxiliary_observations = _tracking._write_diagnostics(observed_body, observation_timestamp_usec)
	_report_steam_frame_observation_changes()
	if _monitor:
		_monitor.end_stall_section()
	body_observation_ready.emit(
		observed_body,
		_body_scene_transform(observed_body),
		auxiliary_observations
	)


func _body_scene_transform(body: XRBodyTracker) -> Transform3D:
	# The complete body's root belongs on the player scene node so attachments
	# and collision geometry travel with the skeleton. Joint transforms remain
	# in tracking space and consumers derive their root-relative bone poses.
	var flags := int(body.get_joint_flags(XRBodyTracker.JOINT_ROOT))
	var required := (
		XRBodyTracker.JOINT_FLAG_POSITION_VALID
		| XRBodyTracker.JOINT_FLAG_ORIENTATION_VALID
	)
	if flags & required != required:
		return _origin.transform
	return _origin.transform * body.get_joint_transform(XRBodyTracker.JOINT_ROOT)


func _report_steam_frame_observation_changes() -> void:
	if not OS.has_feature("steam_frame"):
		return
	var valid_joints := PackedStringArray()
	for joint in range(XRBodyTracker.JOINT_MAX):
		if int(observed_body.get_joint_flags(joint)) & XRBodyTracker.JOINT_FLAG_POSITION_VALID:
			valid_joints.append(str(joint))
	var summary := "left_source=%s right_source=%s valid_joints=[%s]" % [
		auxiliary_observations.get("left_hand_source", XRHandTracker.HAND_TRACKING_SOURCE_NOT_TRACKED),
		auxiliary_observations.get("right_hand_source", XRHandTracker.HAND_TRACKING_SOURCE_NOT_TRACKED),
		", ".join(valid_joints),
	]
	if summary == _last_steam_frame_summary:
		return
	_last_steam_frame_summary = summary
	print("XRBodyTracker observation changed: ", summary)
