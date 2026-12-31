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
	take(FULL)

# The menus keep the full rate.
func _exit_tree() -> void:
	if is_processing():
		Engine.max_fps = limit(FULL)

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
		if rested>=wait:
			take(FULL)
		return
	clock += took
	pictures += 1
	late += int(took>LATE/FULL)
	if clock<WINDOW:
		return
	if late>pictures*SHARE:
		bad += 1
		held = 0
	else:
		bad = 0
		held += clock
		if held>=AGAIN:
			next = AGAIN
	clear()
	if bad>=TIMES:
		wait = next
		next = minf(next*2,LONGEST)
		take(STEADY)
