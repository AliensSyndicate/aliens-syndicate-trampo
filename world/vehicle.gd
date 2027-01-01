extends Resource
# One of the vehicles that a player can work with. The four of them are files in
# vehicles/, to be edited in the inspector. All of them take the same commands and go
# through the same rules, in car.gd: only these numbers tell them apart.
const NAMES := ["hatch","sedan","perua","van"]
const Preferences = preload("../services/preferences.gd")
@export var id := "hatch"
@export var model_id := ""
@export_group("Work")
# People besides the driver, and boxes: two separate limits.
@export var seats := 3
@export var room := 2
@export_group("Driving")
# In kg. It decides how hard it hits and how much a blow slows it down.
@export var mass := 1000.0
# Metres per second, without nitro.
@export var top_speed := 23.04
# Metres per second gained and lost in each second, half way to the top speed.
@export var acceleration := 8.0
@export var braking := 20.4
# Radians per second that it turns when slow and at its top speed.
@export var turn_slow := 3.0
@export var turn_fast := 1.85
# How many times in a second the wheels could go from straight to full lock.
@export var reply := 22.0
# How fast its movement follows its nose while it drifts. Less slides more.
@export var slip := 3.8
@export_group("Shape")
@export var size := Vector3(1.85,1.55,4.1)
# From its middle to each axle.
@export var axle := 1.32
@export var wheel := 0.36
@export var paint := Color("ffb600")
# Where the cabin begins and ends, from the nose to the tail.
@export var cabin := Vector2(-0.98,1.48)
# The windows end here, and what is behind is closed. At the end of the cabin: none.
@export var closed := 1.48
@export var rack := false
static var current := ""

static func open(name: String) -> Resource:
	return load("res://world/vehicles/%s.tres" % (name if name in NAMES else NAMES[0]))

# What the player chose. Without a screen there is no player: always the first one.
static func chosen() -> Resource:
	if current.is_empty():
		current = NAMES[0] if DisplayServer.get_name()=="headless" else str(Preferences.read("vehicle",NAMES[0]))
	return open(current)

static func choose(name: String) -> void:
	current = name if name in NAMES else NAMES[0]
	Preferences.write("vehicle",current)
