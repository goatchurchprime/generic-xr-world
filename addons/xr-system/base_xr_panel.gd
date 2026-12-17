extends SubViewport

const STATS_UPDATE_SECONDS := 0.25

@onready var fps_value: Label = %FPSValue
@onready var frame_time_value: Label = %FrameTimeValue
@onready var cpu_value: Label = %CPUValue
@onready var render_state_value: Label = %RenderStateValue
@onready var quality_option: OptionButton = %QualityOption
@onready var foveation_option: OptionButton = %FoveationOption
@onready var foveation_state_value: Label = %FoveationStateValue
@onready var locomotion_option: OptionButton = %LocomotionOption
@onready var locomotion_hint: Label = %LocomotionHint
@onready var export_xrbody_button: Button = %ExportXRBodyButton
@onready var export_xrbody_status: Label = %ExportXRBodyStatus

const XR_BODY_CAPTURE_DIRECTORY := "user://xrbody_frames"

var _stats_elapsed := 0.0
var _default_render_scale := 1.0
var _default_msaa := Viewport.MSAA_DISABLED
var _applied_quality_index := -1
var _applied_foveation_index := -1
var _applied_locomotion_index := -1


func _ready() -> void:
	var world_viewport := get_tree().root
	_default_render_scale = world_viewport.scaling_3d_scale
	_default_msaa = world_viewport.msaa_3d

	quality_option.item_selected.connect(_on_quality_selected)
	foveation_option.item_selected.connect(_on_foveation_selected)
	locomotion_option.item_selected.connect(_on_locomotion_selected)
	export_xrbody_button.pressed.connect(_on_export_xrbody_pressed)
	%ResetRenIK.pressed.connect(_on_reset_renik)
	_apply_control_state.call_deferred()
	_update_stats()


func _process(delta: float) -> void:
	_apply_control_state()
	_stats_elapsed += delta
	if _stats_elapsed >= STATS_UPDATE_SECONDS:
		_stats_elapsed = 0.0
		_update_stats()


func _on_quality_selected(index: int) -> void:
	_applied_quality_index = index
	var world_viewport := get_tree().root
	match index:
		1:
			world_viewport.scaling_3d_scale = 0.70
			world_viewport.msaa_3d = Viewport.MSAA_DISABLED
		2:
			world_viewport.scaling_3d_scale = 0.85
			world_viewport.msaa_3d = Viewport.MSAA_2X
		3:
			world_viewport.scaling_3d_scale = 1.0
			world_viewport.msaa_3d = Viewport.MSAA_4X
		_:
			world_viewport.scaling_3d_scale = _default_render_scale
			world_viewport.msaa_3d = _default_msaa
	_update_stats()


func _on_locomotion_selected(index: int) -> void:
	_applied_locomotion_index = index
	var xr_system := get_parent()
	if xr_system != null and xr_system.has_method("_set_fly_mode"):
		xr_system.call("_set_fly_mode", index == 1)
	_update_locomotion_hint(index == 1)


func _on_foveation_selected(index: int) -> void:
	_applied_foveation_index = index
	var world_viewport := get_tree().root
	var openxr := XRServer.find_interface(&"OpenXR") as OpenXRInterface
	var level := clampi(index, 0, 3)

	# The XR Tools startup scene enables VRS_XR for Vulkan unconditionally.
	# Turning the level off must therefore disable the viewport VRS map as well
	# as the OpenXR runtime's foveation extension.
	world_viewport.vrs_mode = Viewport.VRS_DISABLED if level == 0 else Viewport.VRS_XR
	if openxr != null:
		# Subsampled Vulkan images can visibly warp on current standalone XR
		# runtimes when their density map and viewport VRS state disagree.
		# Keep them disabled for every user-selectable fixed level.
		openxr.foveation_with_subsampled_images = false
		openxr.foveation_dynamic = false
		openxr.foveation_level = level
		match level:
			1:
				openxr.vrs_strength = 0.35
			2:
				openxr.vrs_strength = 0.65
			3:
				openxr.vrs_strength = 1.0

	foveation_state_value.text = (
		"Off: full-rate shading in both eyes."
		if level == 0
		else "Fixed level %d; no eye tracking or dynamic adjustment." % level
	)


func _on_export_xrbody_pressed() -> void:
	var body_pipeline := get_parent().get_node_or_null("BodyPipeline")
	if body_pipeline == null:
		_set_export_status("Export failed: BodyPipeline not found", true)
		return
	var body := body_pipeline.get("observed_body") as XRBodyTracker
	if body == null or not body.get_has_tracking_data():
		_set_export_status("Export failed: no observed XRBody frame", true)
		return
	var absolute_directory := ProjectSettings.globalize_path(
		XR_BODY_CAPTURE_DIRECTORY
	)
	var directory_error := DirAccess.make_dir_recursive_absolute(
		absolute_directory
	)
	if directory_error != OK:
		_set_export_status("Export failed: cannot create capture directory", true)
		return
	var timestamp := Time.get_datetime_string_from_system().replace(":", "-")
	var source_name := "openxr_observed"
	var path := _unused_xrbody_capture_path(source_name, timestamp)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_set_export_status("Export failed: cannot write JSON", true)
		return
	file.store_string(JSON.stringify(
		_xrbody_fixture(body, source_name, timestamp), "  "
	) + "\n")
	file.close()
	_set_export_status("Saved %s" % path.get_file(), false)
	print("XRBODY_COMPLETED_FRAME_WRITTEN %s" % path)


func _set_export_status(message: String, failed: bool) -> void:
	export_xrbody_status.text = message
	export_xrbody_status.modulate = (
		Color(1.0, 0.45, 0.4) if failed else Color(0.45, 1.0, 0.75)
	)


func _unused_xrbody_capture_path(source_name: String, timestamp: String) -> String:
	var basename := "%s_%s" % [source_name, timestamp]
	var path := XR_BODY_CAPTURE_DIRECTORY.path_join(basename + ".json")
	var suffix := 2
	while FileAccess.file_exists(path):
		path = XR_BODY_CAPTURE_DIRECTORY.path_join(
			"%s_%d.json" % [basename, suffix]
		)
		suffix += 1
	return path


func _xrbody_fixture(body: XRBodyTracker, source_name: String,
		timestamp: String) -> Dictionary:
	var names := _joint_names_by_value()
	var joints: Array = []
	for joint in range(XRBodyTracker.JOINT_MAX):
		var flags := int(body.get_joint_flags(joint))
		if flags <= 0 or flags > 0x0f:
			continue
		var joint_transform := body.get_joint_transform(joint)
		var rotation := (
			joint_transform.basis.orthonormalized().get_rotation_quaternion()
		)
		joints.append({
			"joint": joint,
			"name": names.get(joint, "UNKNOWN"),
			"flags": flags,
			"origin": [
				joint_transform.origin.x,
				joint_transform.origin.y,
				joint_transform.origin.z,
			],
			"rotation": [rotation.x, rotation.y, rotation.z, rotation.w],
		})
	return {
		"schema": "genericxr.xrbody_frame",
		"schema_version": 1,
		"frame_name": "%s %s" % [source_name, timestamp],
		"description": (
			"Observed tracking inputs captured before the local avatar solve"
		),
		"completion_required": true,
		"source_path": "XRSystem/BodyPipeline.observed_body",
		"coordinate_space": (
			"XROrigin3D tracking space; absolute joint transforms"
		),
		"body_flags": int(body.get_body_flags()),
		"has_tracking_data": body.get_has_tracking_data(),
		"joints": joints,
	}


func _joint_names_by_value() -> Dictionary:
	var result := {}
	for constant_name: StringName in ClassDB.class_get_integer_constant_list(
		"XRBodyTracker"
	):
		var text := String(constant_name)
		if not text.begins_with("JOINT_") \
				or text.begins_with("JOINT_FLAG_") \
				or constant_name == &"JOINT_MAX":
			continue
		result[ClassDB.class_get_integer_constant(
			"XRBodyTracker", constant_name
		)] = text.trim_prefix("JOINT_")
	return result


func _apply_control_state() -> void:
	if quality_option.selected != _applied_quality_index:
		_on_quality_selected(quality_option.selected)
	if foveation_option.selected != _applied_foveation_index:
		_on_foveation_selected(foveation_option.selected)
	if locomotion_option.selected != _applied_locomotion_index:
		_on_locomotion_selected(locomotion_option.selected)


func _update_locomotion_hint(flying: bool) -> void:
	locomotion_hint.text = (
		"Left follows head; right moves up/down; both forward boost."
		if flying
		else "Ground movement; push both sticks forward to run."
	)


func _update_stats() -> void:
	var fps := Engine.get_frames_per_second()
	var frame_time_ms := 1000.0 / maxf(float(fps), 1.0)
	var cpu_frame_ms := 1000.0 * (
		Performance.get_monitor(Performance.TIME_PROCESS)
		+ Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	)
	var refresh_rate := float(fps)
	var openxr := XRServer.find_interface(&"OpenXR") as OpenXRInterface
	if openxr != null and openxr.is_initialized() and openxr.display_refresh_rate > 0.0:
		refresh_rate = openxr.display_refresh_rate
	var frame_budget_ms := 1000.0 / maxf(refresh_rate, 1.0)
	var cpu_budget_percent := 100.0 * cpu_frame_ms / frame_budget_ms
	var world_viewport := get_tree().root
	fps_value.text = "%d" % fps
	frame_time_value.text = "%.1f ms" % frame_time_ms
	cpu_value.text = "%.1f ms / %.1f ms (%.0f%%)" % [
		cpu_frame_ms,
		frame_budget_ms,
		cpu_budget_percent,
	]
	render_state_value.text = "%d%% render scale, %s" % [
		roundi(world_viewport.scaling_3d_scale * 100.0),
		_msaa_name(world_viewport.msaa_3d),
	]
	var avatar := _local_avatar()
	%ResetRenIK.disabled = avatar == null or not avatar.has_method("_reset_renik")


func _local_avatar() -> Node:
	var players := get_node_or_null("../../PlayerAvatars")
	return players.get("local_player") if players else null


func _on_reset_renik() -> void:
	var avatar := _local_avatar()
	if avatar and avatar.has_method("_reset_renik"):
		avatar._reset_renik()


func _msaa_name(msaa: Viewport.MSAA) -> String:
	match msaa:
		Viewport.MSAA_2X:
			return "2x MSAA"
		Viewport.MSAA_4X:
			return "4x MSAA"
		Viewport.MSAA_8X:
			return "8x MSAA"
		_:
			return "MSAA off"
