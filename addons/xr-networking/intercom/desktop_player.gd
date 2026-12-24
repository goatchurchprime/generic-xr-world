extends Node3D

var _flying := false
var _last_name := ""

func PF_initlocalplayer() -> void:
	$HeadCam.hide()
	$HeadCam/NameplateLabel3D.text = "Desktop"

func playername() -> String:
	return $HeadCam/NameplateLabel3D.text

func PF_getavatarconfiguration(only_if_updated: bool) -> Variant:
	var current := playername()
	if only_if_updated:
		if current == _last_name:
			return null
		_last_name = current
	return {"playername": current}

func PF_applyavatarconfiguration(configuration: Dictionary) -> void:
	$HeadCam/NameplateLabel3D.text = configuration.playername

func PF_spawninfo_fornewplayer() -> Dictionary:
	return {"spawnpointtransform": Transform3D.IDENTITY}

func PF_spawninfo_receivedfromserver(_spawn, connection) -> void:
	if connection:
		connection.spawninfoforclientprocessed()

func PF_processlocalavatarposition(_delta: float) -> void:
	# The desktop camera drives this node directly.
	pass

func PF_capturepose() -> Dictionary:
	return {"transform": transform, "flying": _flying}

func PF_interpolatepose(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	if a.flying != b.flying:
		return a if t < 1.0 else b
	return {"transform": a.transform.interpolate_with(b.transform, t), "flying": a.flying}

func PF_applypose(pose: Dictionary) -> void:
	# PlayerFrameRemote hides a new peer until its first decoded pose.
	visible = true
	transform = pose.transform
	_flying = pose.flying
	$HeadCam.visible = _flying
	$HeadCam/Lens.visible = _flying

func PF_doppelgangerpose(pose: Dictionary, _initial_pose: Dictionary) -> Dictionary:
	return pose
