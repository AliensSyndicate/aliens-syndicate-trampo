extends RefCounted
# How closely each part of the match is worked out, by its distance to the nearest
# player. It never asks what is on the screen: a vehicle behind a building goes on
# driving, and every phone and the server come to the same answer.
#   FULL    every step, and decisions at the usual pace
#   SIMPLE  every second step, a third of the decisions
#   SLOW    every sixth step, a sixth of the decisions
# People have their own version of it, by danger instead of distance: see Crowd.rouse().
enum {FULL,SIMPLE,SLOW}
static var near := 40.0
static var middle := 110.0
# Steps between moves and times fewer decisions, by level.
const MOVES := [1,2,6]
const THINKS := [1,3,6]
# Beyond this from everybody, what is broken stops moving.
const DEBRIS := 120.0
# Seconds that a piece may keep moving before it is told to rest.
const TIRED := 10.0
# Seconds that passed-by characters, animals, vehicles and broken debris are remembered
# so going back the same way finds the street as it was left.
const MEMORY := 45.0
# On the plan. The player of this phone, or on a server everybody.
static var players := PackedVector2Array()

static func away(at: Vector2) -> float:
	var least := INF
	for p in players:
		least = minf(least,p.distance_squared_to(at))
	return sqrt(least)

static func level(at: Vector2) -> int:
	if players.is_empty():
		return FULL
	var least := INF
	for p in players:
		least = minf(least,p.distance_squared_to(at))
	return FULL if least<near*near else (SIMPLE if least<middle*middle else SLOW)
