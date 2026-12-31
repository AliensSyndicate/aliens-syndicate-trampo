class_name ThermalBridge
extends RefCounted
## Platform-agnostic thermal telemetry & ADPF Performance Hint bridge.
##
## Looks for the optional native singleton "TrampoThermal":
##   - Android: PowerManager.getThermalHeadroom() / getCurrentThermalStatus()
##              + PerformanceHintManager.Session (ADPF)
##   - iOS:     NSProcessInfo.thermalState
##
## Falls back cleanly to level 0 (nominal) on desktop, headless, or builds without
## the native plugin compiled yet, so gameplay and tests never fail.

const SINGLETON := "TrampoThermal"
const POLL_INTERVAL := 2.5
const FORECAST_SECONDS := 10

# ADPF headroom thresholds (0.0 cool .. 1.0 severe throttling imminent).
const HEADROOM_FAIR := 0.70
const HEADROOM_SERIOUS := 0.85
const HEADROOM_CRITICAL := 0.95

var level := 0
var headroom := -1.0
var _singleton: Object = null
var _has_headroom := false
var _has_level := false
var _has_hint := false
var _poll_accum := 0.0
var _override := -1
var _last_target_ns := 0

func _init(mock_singleton: Object = null) -> void:
	if mock_singleton != null:
		_bind(mock_singleton)
	elif Engine.has_singleton(SINGLETON):
		_bind(Engine.get_singleton(SINGLETON))

func _probe(obj: Object, method_name: String) -> bool:
	if obj.has_method("has_java_method"):
		return bool(obj.call("has_java_method", method_name))
	return obj.has_method(method_name)

func _bind(obj: Object) -> void:
	_singleton = obj
	_has_headroom = _probe(obj, "getThermalHeadroom")
	_has_level = _probe(obj, "getThermalLevel")
	_has_hint = _probe(obj, "reportWorkDuration")
	if OS.is_debug_build():
		print("[thermal] bound %s headroom=%s level=%s hint=%s" % [SINGLETON, _has_headroom, _has_level, _has_hint])

func is_available() -> bool:
	return _singleton != null and (_has_headroom or _has_level)

func set_override(next_level: int) -> void:
	_override = clampi(next_level, 0, 3)
	level = _override

func clear_override() -> void:
	_override = -1

## Maps Android ADPF thermal headroom (0..1+) to discrete level (0..3).
static func level_from_headroom(value: float) -> int:
	if value < 0.0 or is_nan(value):
		return 0
	if value >= HEADROOM_CRITICAL:
		return 3
	if value >= HEADROOM_SERIOUS:
		return 2
	if value >= HEADROOM_FAIR:
		return 1
	return 0

## Polls the OS thermal state every POLL_INTERVAL seconds.
## Returns true when the discrete thermal level changed.
func tick(dt: float) -> bool:
	if dt <= 0.0 or dt > 1.0:
		return false
	if _override >= 0:
		var prev := level
		level = _override
		return level != prev
	if not is_available():
		return false
	_poll_accum += dt
	if _poll_accum < POLL_INTERVAL:
		return false
	_poll_accum = 0.0
	var next_level := 0
	if _has_headroom:
		var hr := float(_singleton.call("getThermalHeadroom", FORECAST_SECONDS))
		if hr >= 0.0 and not is_nan(hr):
			headroom = hr
			next_level = level_from_headroom(hr)
		elif _has_level:
			next_level = clampi(int(_singleton.call("getThermalLevel")), 0, 3)
	elif _has_level:
		next_level = clampi(int(_singleton.call("getThermalLevel")), 0, 3)
	if next_level != level:
		level = next_level
		if OS.is_debug_build():
			print("[thermal] hr=%.3f level=%d" % [headroom, level])
		return true
	return false

## Reports actual frame work duration to Android ADPF PerformanceHintManager (no-op elsewhere).
func report_frame_work(work_ms: float, target_fps: int) -> void:
	if not _has_hint or _singleton == null or work_ms <= 0.0 or target_fps <= 0:
		return
	var actual_ns := int(work_ms * 1000000.0)
	var target_ns := int(1000000000.0 / float(target_fps))
	_singleton.call("reportWorkDuration", actual_ns, target_ns)
	_last_target_ns = target_ns

func close() -> void:
	if _singleton != null and _probe(_singleton, "closeSession"):
		_singleton.call("closeSession")
	_singleton = null
	_has_headroom = false
	_has_level = false
	_has_hint = false
