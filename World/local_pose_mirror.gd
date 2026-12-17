extends MeshInstance3D

const MIN_GRAB_DISTANCE := 0.35
const MAX_GRAB_DISTANCE := 10.0
const DEPTH_SPEED := 1.5

var _gripped_last_frame := false
var _held := false
var _grab_point := Vector3.ZERO
var _mirror_from_grab := Transform3D.IDENTITY

@onready var _view: SubViewport = $ReflectionView
@onready var _reflected_camera: Camera3D = $ReflectionView/Camera3D
@onready var _surface: StaticBody3D = $PointerSurface
@onready var _right_hand := get_parent().get_node_or_null(
	"XRSystem/XROrigin3D/XRController3D_right"
) as XRController3D
@onready var _laser := (
	_right_hand.get_node("FunctionPointer") as XRToolsFunctionPointer if _right_hand else null
)
@onready var _pickup := (
	_right_hand.get_node("FunctionPickup") as XRToolsFunctionPickup if _right_hand else null
)
@onready var _flight := get_parent().get_node_or_null("XRSystem/XROrigin3D/MovementFly") \
	as XRToolsMovementProvider


func _ready() -> void:
	var material := material_override as ShaderMaterial
	material.set_shader_parameter(&"reflection_view", _view.get_texture())


func _process(delta: float) -> void:
	_update_grab(delta)
	var camera := get_viewport().get_camera_3d()
	if camera == null or not is_visible_in_tree():
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var mirror := global_transform.orthonormalized()
	var local_eye := mirror.affine_inverse() * camera.get_camera_transform().origin
	if local_eye.z <= 0.01:
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	# The reflected camera faces the panel. Its near plane coincides with the
	# glass, and the offset keeps the viewport aligned with the panel corners.
	_reflected_camera.global_transform = mirror * Transform3D(
		Basis(Vector3.UP, PI), Vector3(local_eye.x, local_eye.y, -local_eye.z)
	)
	var panel_height := (mesh as QuadMesh).size.y * global_basis.y.length()
	_reflected_camera.set_frustum(
		panel_height, Vector2(local_eye.x, -local_eye.y), local_eye.z, local_eye.z + 50.0
	)


func _update_grab(delta: float) -> void:
	if _laser == null or _pickup == null or not _right_hand.get_is_active():
		_held = false
		_gripped_last_frame = false
		return
	var gripping := _pickup.grip_pressed
	var just_gripped := gripping and not _gripped_last_frame
	_gripped_last_frame = gripping
	if not gripping or not is_visible_in_tree() or (_flight != null and _flight.is_active):
		_held = false
		return
	var aim := _laser.global_transform.orthonormalized()
	if just_gripped and _laser.enabled and _laser.last_target == _surface \
			and _laser.target == null and _pickup.picked_up_object == null:
		_grab_point = aim.affine_inverse() * _laser.last_collided_at
		var grab_frame := Transform3D(aim.basis, aim * _grab_point)
		_mirror_from_grab = grab_frame.affine_inverse() * global_transform
		_held = true
	if not _held:
		return
	var depth_input := XRToolsUserSettings.get_adjusted_vector2(_right_hand, &"primary").y
	if not is_zero_approx(depth_input):
		_grab_point.z = clampf(
			_grab_point.z - depth_input * DEPTH_SPEED * delta,
			-MAX_GRAB_DISTANCE * XRServer.world_scale, -MIN_GRAB_DISTANCE * XRServer.world_scale
		)
	global_transform = Transform3D(aim.basis, aim * _grab_point) * _mirror_from_grab
