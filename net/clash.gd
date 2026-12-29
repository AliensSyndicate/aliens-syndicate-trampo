extends RefCounted
# Two players run into each other. It is the blow that a vehicle of the traffic takes, by
# the figures of world/impacts/: whoever is run into is thrown as far as a vehicle of that
# weight, and whoever runs into it hardly slows down. Each of them is one thing and the
# other in the measure of the speed that it brought, so the rule is the same for both.
# How the car answers is up to its own physics: see reel() in world/car.gd.
const Body = preload("../world/traffic_body.gd")
# Metres per second above which it counts as a blow.
const TOUCH := 1.0
# Seconds before the same two may throw each other again.
const APART := 0.5
# How long the server allows for the speed that a blow gave to a car, in milliseconds.
const SPENT := 2500

# How much of the speed with which they meet was brought by the first one.
static func brought(way: Vector3,mine: Vector3,other: Vector3) -> float:
	var a := maxf(0,mine.dot(way))
	var b := maxf(0,-other.dot(way))
	return a/(a+b) if a+b>0.01 else 0.5

# Share of the speed of the blow that a car of that mass takes when it is run into, and
# that it gives up when it is the one that runs into the other.
static func thrown(mass: float,by: float) -> float:
	return minf(1,0.9*pow(1100/mass,0.75)*Body.might(by))

static func spent(mass: float,on: float) -> float:
	return minf(0.5,0.11*on/1100/Body.might(mass))

# How much the speed of a car changes, in metres per second.
static func change(closing: float,mass: float,other: float,share: float) -> float:
	return closing*lerpf(thrown(mass,other),spent(mass,other),share)
