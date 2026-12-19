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


# All offsets are in bytes. Keep the original float32 transforms, including
# the scale and axes of the imported hands, without Variant tags or keys.
const _VECTOR_BYTES := 12
const _TRANSFORM_BYTES := 4 * _VECTOR_BYTES
const _ROTATION_BYTES := 6


static func _write_vector(bytes: PackedByteArray, offset: int, v: Vector3) -> void:
	bytes.encode_float(offset, v.x)
	bytes.encode_float(offset + 4, v.y)
	bytes.encode_float(offset + 8, v.z)


static func _read_vector(bytes: PackedByteArray, offset: int) -> Vector3:
	return Vector3(bytes.decode_float(offset), bytes.decode_float(offset + 4), bytes.decode_float(offset + 8))


static func _write_transform(bytes: PackedByteArray, offset: int, value: Transform3D) -> void:
	for axis in 3:
		_write_vector(bytes, offset + axis * _VECTOR_BYTES, value.basis[axis])
	_write_vector(bytes, offset + 3 * _VECTOR_BYTES, value.origin)


static func _read_transform(bytes: PackedByteArray, offset: int) -> Transform3D:
	var value := Transform3D.IDENTITY
	for axis in 3:
		value.basis[axis] = _read_vector(bytes, offset + axis * _VECTOR_BYTES)
	value.origin = _read_vector(bytes, offset + 3 * _VECTOR_BYTES)
	return value


func _byte_count() -> int:
	return _bones.size() * _ROTATION_BYTES


# Smallest three. Bits 0..1 select the omitted component, then three
# 15-bit values in XYZW order. Symmetric quantization preserves zero exactly.
const _SCALE := 16383.0 * sqrt(2.0)


static func _pack(bytes: PackedByteArray, offset: int, rotations: Array) -> void:
	for i in rotations.size():
		var rotation: Quaternion = rotations[i]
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
		bytes.encode_u32(offset + i * _ROTATION_BYTES, bits & 0xffffffff)
		bytes.encode_u16(offset + i * _ROTATION_BYTES + 4, bits >> 32)


func _unpack(bytes: PackedByteArray, offset: int) -> Variant:
	var rotations: Array[Quaternion] = []
	for i in _bones.size():
		var start := offset + i * _ROTATION_BYTES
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
		rotations.append(Quaternion(q.x, q.y, q.z, q.w))
	return rotations
