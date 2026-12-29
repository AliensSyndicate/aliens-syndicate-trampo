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
const DROP_MS := 24.0    # Sustained frame time above this drops one tier
const RECOVER_MS := 14.5 # Sustained frame time below this recovers one tier
const DROP_STREAK := 2
const RECOVER_STREAK := 5

const LOD_FACTORS := [1.0, 0.85, 0.70, 0.55]
const DETAIL_FACTORS := [1.0, 0.65, 0.30, 0.0]
const DENSITY_FACTORS := [1.0, 1.0, 0.85, 0.65]

var tier := 0
var _accum := 0.0
var _frames := 0
var _slow_streak := 0
var _fast_streak := 0

func reset() -> void:
	tier = 0
	_accum = 0.0
	_frames = 0
	_slow_streak = 0
	_fast_streak = 0

## Samples one frame time in seconds. Returns true if the tier changed.
func sample(dt: float) -> bool:
	if dt <= 0.0 or dt > 0.5:
		return false
	_accum += dt
	_frames += 1
	if _accum < WINDOW:
		return false
	var avg_ms := (_accum / maxf(1.0, float(_frames))) * 1000.0
	_accum = 0.0
	_frames = 0
	if avg_ms > DROP_MS:
		_slow_streak += 1
		_fast_streak = 0
		if _slow_streak >= DROP_STREAK and tier < 3:
			tier += 1
			_slow_streak = 0
			return true
	elif avg_ms < RECOVER_MS:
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
