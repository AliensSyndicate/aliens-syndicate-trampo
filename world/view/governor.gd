class_name PerformanceGovernor
extends RefCounted
## Unified thermal & frame-budget controller with hysteresis.
##
## Always protects the highest smooth sustainable FPS by shedding visual cost
## BEFORE dropping frame rate (30 FPS is the hard floor, never a fixed lock):
##   Level 0: Full profile settings (base DRS, FXAA/glow/shadows as configured)
##   Level 1: DRS -0.05
##   Level 2: DRS -0.10, FXAA off
##   Level 3: DRS -0.15, glow off, hard shadows, 75% shadow distance
##   Level 4: DRS -0.20, 55% shadow distance, 70% particles, 75% clutter
##   Level 5: DRS -0.25 (floor 0.50), blob shadows only, 50% particles, 60% clutter
##
## Ready for Phase 3 native thermal telemetry via set_thermal_level(0..3),
## matching iOS ProcessInfo.thermalState and mapped Android ADPF headroom.

const MAX_LEVEL := 5
const MIN_RESOLUTION := 0.50
const DRS_STEP := 0.05
const DRS_COOLDOWN := 3.0

const WINDOW := 2.5
const DROP_RATIO := 0.85    # >85% of frame budget eats thermal headroom
const RECOVER_RATIO := 0.55 # <55% of frame budget gives sustained headroom
const DROP_STREAK := 2
const RECOVER_STREAK := 4

var base_resolution := 0.70
var base_fxaa := false
var base_glow := false
var base_shadow_dist := 50.0
var base_shadow_soft := 0
var base_particles := 0.70
var base_clutter := 0.80

var level := 0
# 0 = nominal, 1 = fair, 2 = serious, 3 = critical (from OS thermal API when wired)
var thermal_level := 0

var _accum := 0.0
var _frames := 0
var _work_accum := 0.0
var _work_frames := 0
var _slow_streak := 0
var _fast_streak := 0
var _cooldown := 0.0
var _last_resolution := 0.70

func configure(profile: Resource) -> void:
	base_resolution = clampf(float(profile.resolution), MIN_RESOLUTION, 1.0)
	base_fxaa = int(profile.reflections) > 0
	base_glow = int(profile.haze) > 0
	base_shadow_dist = maxf(0.0, float(profile.shadows))
	base_shadow_soft = int(profile.shadow_soft)
	base_particles = clampf(float(profile.particles), 0.1, 1.0)
	base_clutter = clampf(float(profile.clutter), 0.1, 1.0)
	reset()

func reset() -> void:
	level = 0
	_accum = 0.0
	_frames = 0
	_work_accum = 0.0
	_work_frames = 0
	_slow_streak = 0
	_fast_streak = 0
	_cooldown = 0.0
	_last_resolution = _snap_res(base_resolution)

## Updates the OS thermal state (0 nominal, 1 fair, 2 serious, 3 critical).
## Returns true if thermal pressure immediately forces a visual step-down.
func set_thermal_level(next_thermal: int) -> bool:
	var clamped := clampi(next_thermal, 0, 3)
	thermal_level = clamped
	var min_level := 0
	if clamped == 2:
		min_level = 3
	elif clamped >= 3:
		min_level = MAX_LEVEL
	if level < min_level:
		level = min_level
		_slow_streak = 0
		_fast_streak = 0
		_cooldown = DRS_COOLDOWN
		return true
	return false

## Returns true when the visual pressure level changed and callers should re-apply state().
func sample(dt: float, work_ms: float, target_fps: int) -> bool:
	if dt <= 0.0 or dt > 0.5:
		return false
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - dt)
	_accum += dt
	_frames += 1
	if work_ms >= 0.0 and work_ms < 500.0:
		_work_accum += work_ms
		_work_frames += 1
	if _accum < WINDOW:
		return false
	var has_work := _work_frames > 0
	var avg_work := (_work_accum / maxf(1.0, float(_work_frames))) if has_work else -1.0
	_accum = 0.0
	_frames = 0
	_work_accum = 0.0
	_work_frames = 0
	if not has_work or _cooldown > 0.0:
		return false
	var budget_ms := 1000.0 / float(maxi(1, target_fps))
	var ratio := avg_work / budget_ms
	if ratio > DROP_RATIO:
		_slow_streak += 1
		_fast_streak = 0
		if _slow_streak >= DROP_STREAK and level < MAX_LEVEL:
			level += 1
			_slow_streak = 0
			_cooldown = DRS_COOLDOWN
			return true
	elif ratio < RECOVER_RATIO and thermal_level <= 1:
		var min_level := 0
		_fast_streak += 1
		_slow_streak = 0
		if _fast_streak >= RECOVER_STREAK and level > min_level:
			level -= 1
			_fast_streak = 0
			_cooldown = DRS_COOLDOWN
			return true
	else:
		_slow_streak = 0
		_fast_streak = 0
	return false

## Current effective visual parameters. Only changes resolution in discrete 0.05 steps.
func state() -> Dictionary:
	var target_res := _snap_res(maxf(MIN_RESOLUTION, base_resolution - float(level) * DRS_STEP))
	_last_resolution = target_res
	var shadow_scale := 1.0
	if level == 3:
		shadow_scale = 0.75
	elif level == 4:
		shadow_scale = 0.55
	elif level >= 5:
		shadow_scale = 0.0
	var particles_scale := 1.0
	if level == 4:
		particles_scale = 0.70
	elif level >= 5:
		particles_scale = 0.50
	var clutter_scale := 1.0
	if level == 4:
		clutter_scale = 0.75
	elif level >= 5:
		clutter_scale = 0.60
	return {
		"level": level,
		"thermal_level": thermal_level,
		"resolution": target_res,
		"fxaa": base_fxaa and level < 2,
		"glow": base_glow and level < 3,
		"shadow_soft": base_shadow_soft if level < 3 else 0,
		"shadow_dist": base_shadow_dist * shadow_scale,
		"particles": base_particles * particles_scale,
		"clutter": base_clutter * clutter_scale,
	}

func _snap_res(value: float) -> float:
	return clampf(snappedf(value, DRS_STEP), MIN_RESOLUTION, base_resolution)
