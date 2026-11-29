@tool
extends XRToolsMovementProvider

## XR-system flight mapping: the left stick follows the complete head-camera
## basis, including pitch, while right-stick forward/back adds world-up motion.

var order := 30
var speed_scale := 20.0
var speed_traction := 33.0
var drag := 0.5

@onready var camera: XRCamera3D = XRHelpers.get_xr_camera(self)
@onready var left_controller: XRController3D = XRHelpers.get_left_controller(self)
@onready var right_controller: XRController3D = XRHelpers.get_right_controller(self)


func physics_movement(delta: float, player_body: XRToolsPlayerBody, disabled: bool) -> bool:
	if disabled or not enabled or not is_active:
		return false
	if left_controller == null or right_controller == null or camera == null:
		return true
	if not left_controller.get_is_active() or not right_controller.get_is_active():
		player_body.velocity = player_body.move_player(Vector3.ZERO)
		return true

	var left_stick := XRToolsUserSettings.get_adjusted_vector2(left_controller, &"primary")
	var right_stick := XRToolsUserSettings.get_adjusted_vector2(right_controller, &"primary")
	var up := player_body.up_player.normalized()
	var head_forward := -camera.global_basis.z.normalized()
	var head_right := camera.global_basis.x.normalized()
	var boosting := left_stick.y > 0.5 and right_stick.y > 0.5
	var vertical_input := right_stick.y
	if absf(vertical_input) < 0.35:
		vertical_input = 0.0
	else:
		vertical_input = signf(vertical_input) * inverse_lerp(0.35, 1.0, absf(vertical_input))
	if boosting:
		vertical_input = 0.0
	var direction := head_forward * left_stick.y + head_right * left_stick.x + up * vertical_input
	if direction.length_squared() > 1.0:
		direction = direction.normalized()

	var flight_velocity := player_body.velocity * maxf(0.0, 1.0 - drag * delta)
	flight_velocity = flight_velocity.lerp(
		direction * speed_scale,
		clampf(speed_traction * delta, 0.0, 1.0),
	)
	player_body.velocity = player_body.move_player(flight_velocity)
	return true
