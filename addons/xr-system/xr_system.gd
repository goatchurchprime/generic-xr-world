extends Node3D

@onready var origin : XROrigin3D = $XROrigin3D
@onready var camera : XRCamera3D = $XROrigin3D/XRCamera3D
@onready var left_controller : XRController3D = $XROrigin3D/XRController3D_left
@onready var right_controller : XRController3D = $XROrigin3D/XRController3D_right

@onready var movement_flight: XRToolsMovementFlight = origin.get_node("MovementFlight") as XRToolsMovementFlight
@onready var movement_fly: XRToolsMovementProvider = origin.get_node("MovementFly") as XRToolsMovementProvider
@onready var movement_direct: XRToolsMovementDirect = left_controller.get_node("MovementDirect") as XRToolsMovementDirect
@onready var movement_jump: XRToolsMovementJump = right_controller.get_node("MovementJump") as XRToolsMovementJump
@onready var player_body: XRToolsPlayerBody = origin.get_node("PlayerBody") as XRToolsPlayerBody
@onready var locomotion_option: OptionButton = $BaseXRPanel/Background/Margin/Rows/LocomotionOption
@onready var cruise_flight_speed: float = movement_fly.get("speed_scale")
@onready var walk_speed: float = movement_direct.max_speed

var locomotion_boost_active := false


const _StallMonitor = preload("res://addons/xr-system/frame_stall_monitor.gd")
var _stalls: _StallMonitor


func _enter_tree() -> void:
	_stalls = _StallMonitor.new()
	_stalls._start(get_tree())


func _exit_tree() -> void:
	_stalls._stop(get_tree())
	_stalls = null


## Start a named, synchronous main-thread section. End it before any await.
func begin_stall_section(label: StringName) -> void:
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		push_error("XR stall sections are main-thread only")
		return
	if _stalls:
		_stalls._begin(label)


## Close the innermost section. Nested times are inclusive.
func end_stall_section() -> void:
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		push_error("XR stall sections are main-thread only")
		return
	if _stalls:
		_stalls._end()


func _ready() -> void:
	var visuals := $BaseXRPanel/Background/Margin/Rows/Visuals
	var hands := visuals.get_node("Hands") as CheckButton
	var skeleton := visuals.get_node("Skeleton") as CheckButton
	hands.set_pressed_no_signal(right_controller.get_node("RightHand").visible)
	hands.toggled.connect(left_controller.get_node("LeftHand").set_visible)
	hands.toggled.connect(right_controller.get_node("RightHand").set_visible)
	skeleton.set_pressed_no_signal($XROrigin3D/BodyDebugViews.visible)
	skeleton.toggled.connect($XROrigin3D/BodyDebugViews.set_visible)

	# Apply the authored UI selection before the first physics frame. The panel's
	# deferred pass remains responsible for subsequent UI changes.
	_set_fly_mode(locomotion_option.selected == 1)

# this gets called before ready
func _on_start_xr_xr_failed_to_initialize():
	$XROrigin3D/XRSimulator.enabled = true
	#Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _set_fly_mode(flying: bool) -> void:
	movement_flight.set_flying(false)
	movement_flight.enabled = false
	movement_direct.enabled = not flying
	movement_jump.enabled = not flying
	movement_fly.enabled = flying
	movement_fly.is_active = flying
	if player_body != null:
		player_body.velocity = Vector3.ZERO
	print("XR locomotion mode: ", "Fly" if flying else "Walking")

var fadetween = null
func Dset_fade(p_value : float):
	XRToolsFade.set_fade("spawnpoint", Color(0.3, 0, 0, p_value))

func _process(_delta):
	var left_stick := XRToolsUserSettings.get_adjusted_vector2(left_controller, &"primary")
	var right_stick := XRToolsUserSettings.get_adjusted_vector2(right_controller, &"primary")
	var boosting := left_stick.y > 0.5 and right_stick.y > 0.5
	if boosting != locomotion_boost_active:
		locomotion_boost_active = boosting
		var speed_multiplier := 5.0 if boosting else 1.0
		movement_fly.set("speed_scale", cruise_flight_speed * speed_multiplier)
		movement_direct.max_speed = walk_speed * speed_multiplier

	if not movement_fly.is_active:
		if origin.position.y < -50 and not fadetween:
			fadetween = get_tree().create_tween()
			fadetween.tween_method(Dset_fade, 0.0, 1.0, 0.34)
			await fadetween.finished
			origin.position = Vector3(0,1,0)
			origin.get_node("PlayerBody").velocity = Vector3(0,0,0)
			fadetween = get_tree().create_tween()
			fadetween.tween_method(Dset_fade, 1.0, 0.0, 0.34)
			await fadetween.finished
			fadetween = null
