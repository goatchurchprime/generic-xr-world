extends MeshInstance3D

@onready var _hand: XRController3D = $"../XRController3D_right"
@onready var _laser := _hand.get_node("FunctionPointer") as XRToolsFunctionPointer
@onready var _pickup := _hand.get_node("FunctionPickup") as XRToolsFunctionPickup
@onready var _start := transform
var _pressed := false
var _held := false
var _hit := Vector3.ZERO
var _relative := Transform3D.IDENTITY

func _ready() -> void:
	(material_override as StandardMaterial3D).albedo_texture = $Preview.get_texture()
	process_priority = 50

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_home"):
		transform = _start
		_held = false

func _process(delta: float) -> void:
	var down := _hand.get_is_active() and _pickup.grip_pressed
	var aim := _laser.global_transform.orthonormalized()
	if down and not _pressed and _laser.enabled and _laser.last_target == $PointerSurface \
			and _laser.target == null and _pickup.picked_up_object == null:
		_hit = aim.affine_inverse() * _laser.last_collided_at
		_relative = Transform3D(aim.basis, aim * _hit).affine_inverse() * global_transform
		_held = true
	_pressed = down
	if not down:
		_held = false
	if _held:
		var depth := XRToolsUserSettings.get_adjusted_vector2(_hand, &"primary").y
		_hit.z = clampf(_hit.z - depth * delta, -4.0, -0.3)
		global_transform = Transform3D(aim.basis, aim * _hit) * _relative
	# The panel's +Z faces the viewer. The camera looks down its own -Z.
	$Preview/Camera.global_transform = global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
