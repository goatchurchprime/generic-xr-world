extends Node3D

@onready var origin : XROrigin3D = $XROrigin3D
@onready var camera : XRCamera3D = $XROrigin3D/XRCamera3D
@onready var left_controller : XRController3D = $XROrigin3D/XRController3D_left
@onready var right_controller : XRController3D = $XROrigin3D/XRController3D_right

@onready var movement_flight: XRToolsMovementFlight = origin.get_node("MovementFlight") as XRToolsMovementFlight
@onready var movement_fly: XRToolsMovementProvider = origin.get_node("MovementFly") as XRToolsMovementProvider
@onready var player_body: XRToolsPlayerBody = origin.get_node("PlayerBody") as XRToolsPlayerBody

# this gets called before ready
func _on_start_xr_xr_failed_to_initialize():
	$XROrigin3D/XRSimulator.enabled = true
	#Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

@onready var cruise_flight_speed: float = movement_fly.get("speed_scale")
var flight_boost_active := false
func force_flying(p_speed_scale: float) -> void:
	cruise_flight_speed = p_speed_scale
	movement_fly.set("speed_scale", p_speed_scale)
	_set_fly_mode(true)

func _set_fly_mode(flying: bool) -> void:
	movement_flight.set_flying(false)
	movement_flight.enabled = false
	movement_fly.is_active = flying
	if not flying and player_body != null:
		player_body.velocity = Vector3.ZERO

var fadetween = null
func Dset_fade(p_value : float):
	XRToolsFade.set_fade("spawnpoint", Color(0.3, 0, 0, p_value))

func _process(delta):
	if movement_fly.is_active:
		var boosting := Input.is_key_pressed(KEY_SHIFT) or right_controller.is_button_pressed(&"by_button")
		if boosting != flight_boost_active:
			flight_boost_active = boosting
			movement_fly.set("speed_scale", cruise_flight_speed * (5.0 if boosting else 1.0))
	else:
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
