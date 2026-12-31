class_name FleetScaler
extends RefCounted
## Adaptive visual quality & solo NPC density controller with hysteresis.
##
## Order of adaptation before reducing NPC count:
##   Tier 0 (Full):    100% LOD, full reflections/detail, 100% solo density
##   Tier 1 (Balanced): 85% LOD, reduced micro-grain/wet sheen, 100% solo density
##   Tier 2 (Light):    70% LOD, minimal secondary sheen, 85% solo density
##   Tier 3 (Saver):    55% LOD, lowest sheen, 65% solo density
##
## In MULTIPLAYER (allow_density_change == false), density stays locked at 1.0
## so every player always shares the exact same gameplay vehicles and collisions.

const WINDOW := 2.0
const DROP_MS := 24.0    # Legacy wall-clock threshold at 60 FPS
const RECOVER_MS := 14.5 # Legacy wall-clock threshold at 60 FPS
const CAP30_DROP_MS := 38.0 # Wall-clock threshold when capped at 30 FPS (no work_ms)
const WORK_DROP_RATIO := 0.85    # >85% of frame budget leaves too little thermal headroom
const WORK_RECOVER_RATIO := 0.58 # <58% of frame budget gives sustained headroom to recover
const DROP_STREAK := 2
const RECOVER_STREAK := 5

const LOD_FACTORS := [1.0, 0.85, 0.70, 0.55]
const DETAIL_FACTORS := [1.0, 0.65, 0.30, 0.0]
const DENSITY_FACTORS := [1.0, 1.0, 0.85, 0.65]

var tier := 0
var _accum := 0.0
var _frames := 0
var _work_accum := 0.0
var _work_frames := 0
var _slow_streak := 0
var _fast_streak := 0

func reset() -> void:
	tier = 0
	_accum = 0.0
	_frames = 0
	_work_accum = 0.0
	_work_frames = 0
	_slow_streak = 0
	_fast_streak = 0

## Samples one frame.
## - work_ms: measured CPU/GPU work time for this frame in ms (pass < 0 when unavailable).
## - target_fps: current active frame-rate cap (e.g. 60 or 30) so a healthy 30 FPS cap is
##   never misclassified as slow.
## Returns true if the tier changed.
func sample(dt: float, work_ms: float = -1.0, target_fps: int = 60) -> bool:
	if dt <= 0.0 or dt > 0.5:
		return false
	_accum += dt
	_frames += 1
	if work_ms >= 0.0 and work_ms < 500.0:
		_work_accum += work_ms
		_work_frames += 1
	if _accum < WINDOW:
		return false
	var avg_ms := (_accum / maxf(1.0, float(_frames))) * 1000.0
	var has_work := _work_frames > 0
	var avg_work := (_work_accum / maxf(1.0, float(_work_frames))) if has_work else -1.0
	_accum = 0.0
	_frames = 0
	_work_accum = 0.0
	_work_frames = 0
	var fps := maxi(1, target_fps)
	var is_slow := false
	var is_fast := false
	if has_work:
		var budget_ms := 1000.0 / float(fps)
		is_slow = avg_work > budget_ms * WORK_DROP_RATIO
		is_fast = avg_work < budget_ms * WORK_RECOVER_RATIO
	elif fps <= 30:
		# Without real work timing, a locked 30 FPS frame sleeps up to 33.3 ms:
		# only treat frames genuinely missing 30 FPS as slow.
		is_slow = avg_ms > CAP30_DROP_MS
	else:
		is_slow = avg_ms > DROP_MS
		is_fast = avg_ms < RECOVER_MS
	if is_slow:
		_slow_streak += 1
		_fast_streak = 0
		if _slow_streak >= DROP_STREAK and tier < 3:
			tier += 1
			_slow_streak = 0
			return true
	elif is_fast:
		_fast_streak += 1
		_slow_streak = 0
		if _fast_streak >= RECOVER_STREAK and tier > 0:
			tier -= 1
			_fast_streak = 0
			return true
	else:
		_slow_streak = 0
		_fast_streak = 0
	return false

func lod_factor() -> float:
	return LOD_FACTORS[tier]

func detail_factor() -> float:
	return DETAIL_FACTORS[tier]

func density_factor(multiplayer: bool) -> float:
	return 1.0 if multiplayer else DENSITY_FACTORS[tier]
