extends RefCounted
# One piece of work, from the offer to the pay.
const Agent = preload("../world/crowd/agent.gd")
const Streets = preload("../world/streets.gd")
enum State { OFFERED, COLLECT, LOADING, DELIVER, UNLOADING, DONE, LAPSED }

# A place by the kerb where the car stops for somebody.
class Stop:
	var way: Streets.Way
	var along: float
	# Where people stand, the height of the ground there and the lane beside it.
	var place: Vector2
	var high: float
	var road: Vector2
	var loop: int
	var index: int
	var title: String

var id := 0
# "meia" carries people, "ifome" carries food.
var app := "meia"
var state := State.OFFERED
var people := 0
var boxes := 0
var from: Stop
var to: Stop
# Metres from the first stop to the last.
var length := 0.0
var pay := 0
var bonus := 0
# Seconds in which being quick is still worth something, and what is left.
var limit := 0.0
var left := 0.0
# Who waits at the first stop and, for food, who waits at the last one.
var party: Array[Agent] = []
var guest: Agent

func target() -> Stop:
	return from if state<=State.LOADING else to

func active() -> bool:
	return state>=State.COLLECT and state<=State.UNLOADING
