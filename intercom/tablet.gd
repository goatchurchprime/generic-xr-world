extends Node3D

# Keep the panel fixed in playspace between grabs. The front camera looks
# out towards the owner, in the opposite direction to the panel's -Z.
@onready var _rig := $"../XRSystem"
@onready var _hand: XRController3D = _rig.right_controller
@onready var _laser: XRToolsFunctionPointer = _hand.get_node("FunctionPointer")
@onready var _pickup: XRToolsFunctionPickup = _hand.get_node("FunctionPickup")
@onready var _wrist := $"../Wrist"
var _pose := Transform3D.IDENTITY
var _held := false
var _pressed := false
var _hit: Vector3
var _relative: Transform3D

func _ready() -> void:
	process_priority = 50
	for device in [self, _wrist]:
		var material: StandardMaterial3D = device.get_node("Display").material_override
		material.albedo_texture = device.get_node("Viewport").get_texture()
	%ToggleTablet.pressed.connect(_toggle_tablet)
	_rig.left_controller.button_pressed.connect(_on_button)
	_recall()

func _on_button(button: StringName) -> void:
	if button == &"menu_button" or button == &"by_button":
		if _wrist.visible:
			_toggle_tablet()

func _toggle_tablet() -> void:
	if visible:
		_set_visible_on_wrist(false)
	else:
		_recall()

func _set_visible_on_wrist(shown: bool) -> void:
	visible = shown
	$Pointer/CollisionShape3D.set_deferred("disabled", not shown)
	%ToggleTablet.text = "Hide tablet" if shown else "Show tablet"

func _recall() -> void:
	if _wrist.visible:
		_set_visible_on_wrist(true)
	_held = false
	var head: Transform3D = _rig.camera.transform
	_pose = head.translated_local(Vector3(0, -0.115, -0.76)).rotated_local(Vector3.RIGHT, -0.18)
	global_transform = _rig.origin.global_transform * _pose

func _process(delta: float) -> void:
	var origin: Transform3D = _rig.origin.global_transform
	var down := _hand.get_is_active() and _pickup.grip_pressed
	var aim := _laser.global_transform.orthonormalized()
	if not down or not visible:
		_held = false
	elif not _pressed and _laser.enabled and _laser.last_target == $Pointer and _pickup.picked_up_object == null:
		_hit = aim.affine_inverse() * _laser.last_collided_at
		_relative = Transform3D(aim.basis, aim * _hit).affine_inverse() * global_transform
		_held = true
	_pressed = down
	if _held:
		var depth := XRToolsUserSettings.get_adjusted_vector2(_hand, &"primary").y
		_hit.z = clampf(_hit.z - depth * delta, -4.0, -0.3)
		_pose = origin.affine_inverse() * Transform3D(aim.basis, aim * _hit) * _relative
	global_transform = origin * _pose
	if _wrist.visible:
		var point: Vector3 = _rig.left_controller.global_transform * Vector3(0, 0.085, 0.055)
		_wrist.global_transform = Transform3D(_rig.camera.global_basis, point)
