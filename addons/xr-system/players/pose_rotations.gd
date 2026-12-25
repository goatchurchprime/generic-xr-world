extends RefCounted

# Resolve names once per rig. Only the rotations travel with each pose.
var _rig: Skeleton3D
var _bones := PackedInt32Array()


func _init(rig: Skeleton3D, names: Array) -> void:
	_rig = rig
	for bone_name in names:
		var bone := rig.find_bone(bone_name)
		if bone >= 0:
			_bones.append(bone)


func _capture() -> Array[Quaternion]:
	var result: Array[Quaternion] = []
	for bone in _bones:
		result.append(_rig.get_bone_pose_rotation(bone))
	return result


static func _interpolate(a: Array, b: Array, t: float) -> Array[Quaternion]:
	var result: Array[Quaternion] = []
	if a.size() == b.size():
		for i in a.size():
			result.append(a[i].slerp(b[i], t))
	return result


func _apply(rotations: Array) -> void:
	if rotations.size() != _bones.size():
		return
	for i in _bones.size():
		_rig.set_bone_pose_rotation(_bones[i], rotations[i])


const _VECTOR_BYTES := 12
const _ROTATION_BYTES := 6
const _TRANSFORM_BYTES := _VECTOR_BYTES + _ROTATION_BYTES
const _KEYS := ["playspace", "head", "left", "right"]
const _FLAGS := 4 * _TRANSFORM_BYTES
const _CORE_BYTES := _FLAGS + 2
const _FORMAT := 0xa0
const _VISIBLE := 1
const _BODY := 2
const _FACE := 4


static func _sample_core(inputs, space: Transform3D, visible: bool, mouth: float) -> Dictionary:
	return {
		"playspace": space, "visible": visible, "mouth": mouth,
		"head": inputs._view if inputs._view != null else inputs._camera.transform,
		"left": inputs._left_controller.transform,
		"right": inputs._right_controller.transform,
	}


static func _interpolate_core(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var result := {"visible": a.visible if t < 1.0 else b.visible, "mouth": lerpf(a.mouth, b.mouth, t)}
	for key in _KEYS:
		result[key] = a[key].interpolate_with(b[key], t)
	return result


# The first 74 bytes stand alone. Camera and controller poses are in playspace,
# independent of model offsets, skin scale and whether the IK solve succeeded.
static func _encode_core(pose: Dictionary, extra_bytes := 0) -> PackedByteArray:
	var packet := PackedByteArray()
	packet.resize(_CORE_BYTES + extra_bytes)
	for i in _KEYS.size():
		var value: Transform3D = pose[_KEYS[i]]
		var offset := i * _TRANSFORM_BYTES
		_write_vector(packet, offset, value.origin)
		_write_rotation(packet, offset + _VECTOR_BYTES, value.basis.orthonormalized().get_rotation_quaternion())
	packet[_FLAGS] = _FORMAT | int(pose.visible) | (_BODY if extra_bytes else 0) | (_FACE if pose.has("aa") else 0)
	packet[_FLAGS + 1] = roundi(clampf(pose.mouth, 0.0, 1.0) * 255.0)
	return packet


static func _decode_core(packet: Variant) -> Variant:
	if not packet is PackedByteArray or packet.size() < _CORE_BYTES:
		return null
	var flags: int = packet[_FLAGS]
	if (flags & 0xf8) != _FORMAT:
		return null
	var extra: int = packet.size() - _CORE_BYTES
	if flags & _BODY:
		var joints := extra - _VECTOR_BYTES - int(bool(flags & _FACE))
		if joints <= 0 or joints % _ROTATION_BYTES != 0:
			return null
	elif extra != 0 or flags & _FACE:
		return null
	var pose := {"visible": bool(flags & _VISIBLE), "mouth": packet[_FLAGS + 1] / 255.0}
	for i in _KEYS.size():
		var offset := i * _TRANSFORM_BYTES
		var position := _read_vector(packet, offset)
		var rotation: Variant = _read_rotation(packet, offset + _VECTOR_BYTES)
		if rotation == null or not position.is_finite():
			return null
		pose[_KEYS[i]] = Transform3D(Basis(rotation), position)
	return pose


static func _write_vector(bytes: PackedByteArray, offset: int, v: Vector3) -> void:
	bytes.encode_float(offset, v.x)
	bytes.encode_float(offset + 4, v.y)
	bytes.encode_float(offset + 8, v.z)


static func _read_vector(bytes: PackedByteArray, offset: int) -> Vector3:
	return Vector3(bytes.decode_float(offset), bytes.decode_float(offset + 4), bytes.decode_float(offset + 8))


func _byte_count() -> int:
	return _bones.size() * _ROTATION_BYTES


# Smallest three. Bits 0..1 select the omitted component, then three
# 15-bit values in XYZW order. Symmetric quantization preserves zero exactly.
const _SCALE := 16383.0 * sqrt(2.0)


static func _pack(bytes: PackedByteArray, offset: int, rotations: Array) -> void:
	for i in rotations.size():
		_write_rotation(bytes, offset + i * _ROTATION_BYTES, rotations[i])


static func _write_rotation(bytes: PackedByteArray, offset: int, rotation: Quaternion) -> void:
	var q := Vector4(rotation.x, rotation.y, rotation.z, rotation.w).normalized()
	var largest := 0
	for axis in range(1, 4):
		if absf(q[axis]) > absf(q[largest]):
			largest = axis
	# q and -q describe the same orientation. Reconstruct a positive root.
	if q[largest] < 0.0:
		q = -q
	var bits := largest
	var shift := 2
	for axis in 4:
		if axis != largest:
			bits |= (16383 + roundi(q[axis] * _SCALE)) << shift
			shift += 15
	bytes.encode_u32(offset, bits & 0xffffffff)
	bytes.encode_u16(offset + 4, bits >> 32)


func _unpack(bytes: PackedByteArray, offset: int) -> Variant:
	var rotations: Array[Quaternion] = []
	for i in _bones.size():
		var rotation: Variant = _read_rotation(bytes, offset + i * _ROTATION_BYTES)
		if rotation == null:
			return null
		rotations.append(rotation)
	return rotations


static func _read_rotation(bytes: PackedByteArray, start: int) -> Variant:
	var bits := bytes.decode_u32(start) | (bytes.decode_u16(start + 4) << 32)
	var largest := bits & 3
	bits >>= 2
	var q := Vector4.ZERO
	for axis in 4:
		if axis != largest:
			q[axis] = ((bits & 0x7fff) - 16383) / _SCALE
			bits >>= 15
	var remaining := 1.0 - q.length_squared()
	# A largest component has squared magnitude >= 1/4 before rounding.
	if bits != 0 or remaining < 0.2499:
		return null
	q[largest] = sqrt(remaining)
	return Quaternion(q.x, q.y, q.z, q.w)
