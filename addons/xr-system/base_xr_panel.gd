extends SubViewport

const STATS_UPDATE_SECONDS := 0.25

@onready var fps_value: Label = %FPSValue
@onready var frame_time_value: Label = %FrameTimeValue
@onready var render_state_value: Label = %RenderStateValue
@onready var quality_option: OptionButton = %QualityOption
@onready var locomotion_option: OptionButton = %LocomotionOption
@onready var locomotion_hint: Label = %LocomotionHint

var _stats_elapsed := 0.0
var _default_render_scale := 1.0
var _default_msaa := Viewport.MSAA_DISABLED


func _ready() -> void:
	var world_viewport := get_tree().root
	_default_render_scale = world_viewport.scaling_3d_scale
	_default_msaa = world_viewport.msaa_3d

	quality_option.add_item("Project default")
	quality_option.add_item("Performance (70%, no MSAA)")
	quality_option.add_item("Balanced (85%, 2x MSAA)")
	quality_option.add_item("Quality (100%, 4x MSAA)")
	quality_option.item_selected.connect(_on_quality_selected)
	locomotion_option.add_item("Walking")
	locomotion_option.add_item("Fly")
	locomotion_option.item_selected.connect(_on_locomotion_selected)
	_sync_locomotion.call_deferred()
	_update_stats()


func _process(delta: float) -> void:
	_stats_elapsed += delta
	if _stats_elapsed >= STATS_UPDATE_SECONDS:
		_stats_elapsed = 0.0
		_update_stats()


func _on_quality_selected(index: int) -> void:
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
	var xr_system := get_parent()
	if xr_system != null and xr_system.has_method("_set_fly_mode"):
		xr_system.call("_set_fly_mode", index == 1)
	_update_locomotion_hint(index == 1)


func _sync_locomotion() -> void:
	var movement_fly: Node = get_parent().get_node_or_null("XROrigin3D/MovementFly")
	var flying: bool = movement_fly != null and movement_fly.get("is_active") == true
	locomotion_option.select(1 if flying else 0)
	_update_locomotion_hint(flying)


func _update_locomotion_hint(flying: bool) -> void:
	locomotion_hint.text = (
		"Left stick moves; right stick forward/back moves up/down."
		if flying
		else "Ground movement and gravity are active."
	)


func _update_stats() -> void:
	var fps := Engine.get_frames_per_second()
	var frame_time_ms := 1000.0 / maxf(float(fps), 1.0)
	var world_viewport := get_tree().root
	fps_value.text = "%d" % fps
	frame_time_value.text = "%.1f ms" % frame_time_ms
	render_state_value.text = "%d%% render scale, %s" % [
		roundi(world_viewport.scaling_3d_scale * 100.0),
		_msaa_name(world_viewport.msaa_3d),
	]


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
