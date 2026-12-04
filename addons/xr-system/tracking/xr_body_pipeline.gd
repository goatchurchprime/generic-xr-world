extends Node

## Owns the manually clocked conversion from runtime observations to an
## incomplete human body. XR-human completion will be inserted after this
## observed-body stage without changing its consumers.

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

var _input: RefCounted
var _last_steam_frame_summary := ""


func _ready() -> void:
	process_priority = -100
	_input = OpenXRBodyInput.new(
		_camera, _left_controller, _right_controller,
		func() -> bool: return bool(_simulator.get("enabled"))
	)
	if _observed_view != null and _observed_view.has_method("set_body_tracker"):
		_observed_view.call("set_body_tracker", observed_body)


func _process(_delta: float) -> void:
	observation_timestamp_usec = Time.get_ticks_usec()
	auxiliary_observations = _input.capture_into(observed_body, observation_timestamp_usec)
	_report_steam_frame_observation_changes()
	body_observation_ready.emit(observed_body, _origin.transform, auxiliary_observations)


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
