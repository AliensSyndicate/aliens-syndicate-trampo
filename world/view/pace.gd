extends Node
# An even number of pictures per second. A match has 60 steps in each second: with 60
# pictures every one of them shows one step more, with 30 every one shows two. In between
# some show more than others, and that is seen as a tremble although the average is higher.
# So a phone that cannot hold 60 gets a steady 30 and stays cooler, and a screen of 90 or
# 120 Hz gets no more than 60, as there would be nothing new to show. The match itself
# never changes. A child of the tour.
const FULL := 60
const STEADY := 30
# Seconds that are looked at together, the share of late pictures that is too much, and
# how often in a row that has to happen before anything changes.
const WINDOW := 2.0
const SHARE := 0.2
const TIMES := 3
# A picture is late when it took this many times what it should.
const LATE := 1.25
# Seconds until 60 are tried again: the phone may have cooled down, or the place may be
# an easier one. After each failure it waits twice as long.
const AGAIN := 60.0
const LONGEST := 480.0
# Longer than this is no slow picture: the game was away or a match was being opened.
const GONE := 0.5
# Ignore initial shader warmup and sector arrival right after opening a match.
const WARMUP := 4.0
var rate := FULL
var warmup := WARMUP
# 0 = nominal, 1 = fair, 2 = serious, 3 = critical (set by OS thermal bridge in Phase 3)
var thermal_level := 0
# Display-divisible FPS tiers up to 60 (floor 30). E.g. 90 Hz -> [60, 45, 30], 120 Hz -> [60, 40, 30].
var tiers: Array[int] = [FULL, STEADY]
# Seconds at 30: how many it will be this time, the next time, and so far.
var wait := AGAIN
var next := AGAIN
var rested := 0.0
# Seconds in a row that 60 have held.
var held := 0.0
var clock := 0.0
var pictures := 0
var late := 0
var bad := 0
var last := 0

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	# Without a screen, or with the clock of the tests, there is no pace to keep.
	if DisplayServer.get_name()=="headless" or Engine.time_scale!=1:
		set_process(false)
		return
	tiers = display_tiers(DisplayServer.screen_get_refresh_rate())
	take(FULL)

## Returns smooth integer-divisor FPS steps up to 60 with 30 as the hard floor.
static func display_tiers(refresh_hz: float) -> Array[int]:
	if refresh_hz >= 85.0 and refresh_hz < 105.0:
		return [FULL, 45, STEADY]
	if refresh_hz >= 115.0 and refresh_hz < 130.0:
		return [FULL, 40, STEADY]
	return [FULL, STEADY]

# Keep the highest sustainable rate the device held (60 when healthy, 30 while cooling down).
func _exit_tree() -> void:
	if is_processing():
		Engine.max_fps = limit(rate)

# A screen of 60 Hz sets the pace by itself. Counting to 60 as well would slowly drift
# away from it, and now and then a picture would be shown twice.
static func limit(value: int) -> int:
	var screen := DisplayServer.screen_get_refresh_rate()
	return 0 if value==FULL and screen>0 and screen<FULL+1.5 else value

func take(value: int) -> void:
	rate = value
	rested = 0
	held = 0
	bad = 0
	clear()
	if is_processing():
		Engine.max_fps = limit(rate)

func clear() -> void:
	clock = 0
	pictures = 0
	late = 0

func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	var took := (now-last)/1000000.0
	last = now
	if get_tree().paused:
		clear()
		return
	note(took)

# One picture that took so many seconds.
func note(took: float) -> void:
	if took>GONE:
		clear()
		return
	if warmup>0.0:
		warmup -= took
		return
	if rate==STEADY:
		rested += took
		if rested>=wait and thermal_level<=1:
			var up_idx := maxi(0, tiers.find(rate)-1)
			take(tiers[up_idx])
		return
	clock += took
	pictures += 1
	late += int(took>LATE/float(rate))
	if clock<WINDOW:
		return
	if late>pictures*SHARE:
		bad += 1
		held = 0
		rested = 0
	else:
		bad = 0
		held += clock
		if rate<FULL:
			rested += clock
			if rested>=wait and thermal_level<=1:
				var up_idx := maxi(0, tiers.find(rate)-1)
				clear()
				take(tiers[up_idx])
				return
		elif held>=AGAIN:
			next = AGAIN
	clear()
	if bad>=TIMES:
		wait = next
		next = minf(next*2,LONGEST)
		var idx := tiers.find(rate)
		var lower := tiers[idx+1] if idx>=0 and idx+1<tiers.size() else STEADY
		take(lower)
