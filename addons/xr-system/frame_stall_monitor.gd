extends RefCounted

# Main-thread wall time between process_frame signals, including waits. Godot
# can clamp delta and average FPS, so neither measures the duration of a stall.
const _GAP_US := 50_000
const _FREEZE_US := 250_000
const _PHASES := ["startup", "process", "draw", "after_draw", "physics"]
enum Phase { STARTUP, PROCESS, DRAW, AFTER_DRAW, PHYSICS }

# The watchdog reads only this group, under one lock. No scene objects, log
# calls or rendering queries are involved while the lock is held.
var _mutex := Mutex.new()
var _thread := Thread.new()
var _stopping := false
var _frame := 0
var _start_us := 0
var _phase := Phase.STARTUP
var _phase_start_us := 0
var _labels: Array[StringName] = []
var _starts: Array[int] = []

# Only the main thread aggregates completed work.
var _phase_us := PackedInt64Array([0, 0, 0, 0, 0])
var _recent_ms: Array[float] = []
var _sections := {}


func _start(tree: SceneTree) -> void:
	_start_us = Time.get_ticks_usec()
	_phase_start_us = _start_us
	tree.process_frame.connect(_next_frame)
	tree.physics_frame.connect(_mark.bind(Phase.PHYSICS))
	RenderingServer.frame_pre_draw.connect(_mark.bind(Phase.DRAW))
	RenderingServer.frame_post_draw.connect(_mark.bind(Phase.AFTER_DRAW))
	if _thread.start(_watch, Thread.PRIORITY_LOW) != OK:
		push_warning("XR watchdog unavailable. Completed frame gaps will still be logged.")


func _stop(tree: SceneTree) -> void:
	tree.process_frame.disconnect(_next_frame)
	tree.physics_frame.disconnect(_mark.bind(Phase.PHYSICS))
	RenderingServer.frame_pre_draw.disconnect(_mark.bind(Phase.DRAW))
	RenderingServer.frame_post_draw.disconnect(_mark.bind(Phase.AFTER_DRAW))
	_mutex.lock()
	_stopping = true
	_mutex.unlock()
	if _thread.is_started():
		_thread.wait_to_finish()


func _watch() -> void:
	var reported := -1
	while true:
		OS.delay_msec(20)
		_mutex.lock()
		if _stopping:
			_mutex.unlock()
			return
		var now := Time.get_ticks_usec()
		var gap := now - _start_us
		if gap < _FREEZE_US or _frame == reported:
			_mutex.unlock()
			continue
		reported = _frame
		var phase := _phase
		var phase_age := now - _phase_start_us
		var labels := _labels.duplicate()
		var starts := _starts.duplicate()
		_mutex.unlock()

		var active := PackedStringArray()
		for i in labels.size():
			active.append("%s=%.1fms" % [labels[i], (now - starts[i]) / 1000.0])
		print("XR_STALL live unix_ms=%d frame=%d elapsed_ms=%.1f phase=%s phase_ms=%.1f active=[%s]" % [
			int(Time.get_unix_time_from_system() * 1000), reported, gap / 1000.0,
			_PHASES[phase], phase_age / 1000.0, " > ".join(active)])


func _mark(phase: Phase) -> void:
	_mutex.lock()
	var now := Time.get_ticks_usec()
	_phase_us[_phase] += now - _phase_start_us
	_phase_start_us = now
	_phase = phase
	_mutex.unlock()


func _begin(label: StringName) -> void:
	_mutex.lock()
	_labels.append(label)
	_starts.append(Time.get_ticks_usec())
	_mutex.unlock()


func _end() -> void:
	if _labels.is_empty():
		push_warning("XR stall section ended without a matching begin")
		return
	_mutex.lock()
	var elapsed: int = Time.get_ticks_usec() - _starts.pop_back()
	var label: StringName = _labels.pop_back()
	_mutex.unlock()
	# Bound the log even if a caller mistakenly uses unique labels per item.
	if _sections.size() >= 12 and not _sections.has(label):
		label = &"other"
	var stats: Vector3i = _sections.get(label, Vector3i.ZERO)
	_sections[label] = Vector3i(stats.x + elapsed, maxi(stats.y, elapsed), stats.z + 1)


func _next_frame() -> void:
	_mutex.lock()
	var now := Time.get_ticks_usec()
	var gap := now - _start_us
	_phase_us[_phase] += now - _phase_start_us
	var unfinished := not _labels.is_empty()
	_labels.clear()
	_starts.clear()
	_frame += 1
	_start_us = now
	_phase_start_us = now
	_phase = Phase.PROCESS
	_mutex.unlock()

	if unfinished:
		push_warning("XR stall section crossed a frame boundary. End it before awaiting.")
	if gap >= _GAP_US:
		var phases := PackedStringArray()
		for i in _phase_us.size():
			if _phase_us[i]:
				phases.append("%s=%.1f" % [_PHASES[i], _phase_us[i] / 1000.0])
		var work := PackedStringArray()
		for label in _sections:
			var stats: Vector3i = _sections[label]
			work.append("%s=%.1fms/%dx/max%.1fms" % [label, stats.x / 1000.0, stats.z, stats.y / 1000.0])
		print("XR_STALL complete unix_ms=%d frame=%d gap_ms=%.1f phases_ms=[%s] sections=[%s] recent_ms=%s" % [
			int(Time.get_unix_time_from_system() * 1000), _frame - 1, gap / 1000.0,
			", ".join(phases), ", ".join(work), _recent_ms])
	_phase_us.fill(0)
	_sections.clear()
	if _recent_ms.size() == 8:
		_recent_ms.pop_front()
	_recent_ms.append(snappedf(gap / 1000.0, 0.1))
