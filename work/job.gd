extends RefCounted
# One piece of work, from the offer to the pay.
const Agent = preload("../world/crowd/agent.gd")
const Streets = preload("../world/streets.gd")
enum State { OFFERED, COLLECT, LOADING, DELIVER, UNLOADING, DONE, LAPSED }
# The three companies. "69" carries people, the others carry boxes. The order is also
# the number that each of them has on the network.
const APPS := ["69","ifome","mercado"]
# What it is worth: only the length of the trip counts, never the way that was driven.
const PER_KM := 100.0
# Seconds to get to whoever waits, and then to the end: some to start and stop, and the
# metres at an easy pace. tests/work.gd measures what the vehicles really take.
const FETCH := 60.0
const START := 10.0
const PACE := 12.0
# Whoever needs no more than this part of the time gets a tip.
const EARLY := 0.5
const TIP := 0.1
# Every hundredth of the time that it is late takes a hundredth of the pay, down to a
# half. Later than that nobody waits any more, and nothing is paid.
const LATE := 0.5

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
# Its place in the list of the match and how long that list is; 0 without a list.
var number := 0
var total := 0
# Seconds given to get to whoever waits.
var fetch := FETCH
var app := "69"
var state := State.OFFERED
var people := 0
var boxes := 0
var from: Stop
var to: Stop
# Metres from the first stop to the last.
var length := 0.0
var pay := 0
# The tip, or what being late has cost, below zero.
var bonus := 0
# Seconds for the trip, and what is left of them, below zero when it is late. Until
# the people or boxes are in the car, what is left to get there.
var limit := 0.0
var left := 0.0
# Seconds left to take the offer.
var patience := 0.0
# Who took it, or -1.
var owner := -1
# Who waits at the first stop and, for boxes, who waits at the last one. Only for show.
var party: Array[Agent] = []
var guest: Agent

func target() -> Stop:
	return from if state<=State.LOADING else to

func active() -> bool:
	return state>=State.COLLECT and state<=State.UNLOADING

# People or boxes are in the car.
func aboard() -> bool:
	return state==State.DELIVER or state==State.UNLOADING

func price() -> void:
	pay = maxi(1,roundi(length*PER_KM/1000))
	limit = START+length/PACE
	left = fetch

# What would come on top of the pay now, or go away from it.
func extra() -> int:
	var used := 1-left/limit
	if used<=EARLY:
		return roundi(pay*TIP)
	return -roundi(pay*clampf(used-1,0,LATE))

# Nobody waits any longer.
func over() -> bool:
	return left<=(-limit*LATE if aboard() else 0.0)

func rides() -> bool:
	return app=="69"

# May a vehicle with these seats and this room do it?
func fits(seats: int,room: int) -> bool:
	return people<=seats and boxes<=room
