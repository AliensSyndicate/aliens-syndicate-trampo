extends RefCounted
# The course of a match, without network or city: who is in it and what comes next.
# Only the server has one; the phones are told.
signal began(phase: int)
const Grid = preload("grid.gd")
const SEATS := 10
# WAITING for players, LOADING the city in every phone, on the GRID with the countdown,
# RUNNING against the clock, and OVER, with everybody stopped, until the next one.
enum Phase { WAITING, LOADING, GRID, RUNNING, OVER }
# Seconds. Whoever takes longer than LOAD joins with the match running.
const LOAD := 40.0
const COUNT := 5.0
const REST := 12.0
# A seat is kept for whoever lost the connection, until the end of the match.

class Player:
	var seat: int
	# 0 while there is no connection.
	var peer := 0
	# Known only to that phone and the server: it gives the seat back.
	var token: String
	var vehicle: String
	var ready := false

var needed := SEATS
var length := 600.0
var players: Array[Player] = []
var phase := Phase.WAITING
# Seconds since the phase began, by the clock of the server.
var clock := 0.0
var places := PackedInt32Array(range(SEATS))
var random := RandomNumberGenerator.new()
# How many matches there have been.
var round_of := 0

func _init() -> void:
	players.resize(SEATS)
	random.randomize()

func present() -> Array:
	return players.filter(func(p): return p!=null)

func connected() -> Array:
	return players.filter(func(p): return p!=null and p.peer!=0)

func of_peer(peer: int) -> Player:
	for p in players:
		if p and p.peer==peer:
			return p
	return null

# The seat of somebody who arrives or comes back, or null: see refusal().
func join(peer: int,token: String,vehicle: String) -> Player:
	for p in players:
		if p and p.token==token:
			p.peer = peer
			p.ready = false
			return p
	if phase!=Phase.WAITING:
		return null
	for i in SEATS:
		if not players[i]:
			var p := Player.new()
			p.seat = i
			p.peer = peer
			p.token = token
			p.vehicle = vehicle
			players[i] = p
			return p
	return null

func refusal() -> String:
	return "net_full" if phase==Phase.WAITING else "net_running"

# `forever`: the player chose to go. Otherwise the connection was lost.
func leave(peer: int,forever: bool) -> Player:
	var p := of_peer(peer)
	if p:
		p.peer = 0
		p.ready = false
		if forever or phase==Phase.WAITING:
			players[p.seat] = null
	return p

func left() -> float:
	match phase:
		Phase.LOADING: return maxf(0,LOAD-clock)
		Phase.GRID: return maxf(0,COUNT-clock)
		Phase.RUNNING: return maxf(0,length-clock)
		Phase.OVER: return maxf(0,REST-clock)
	return 0.0

func step(dt: float) -> void:
	clock += dt
	if phase!=Phase.WAITING and connected().is_empty():
		# Nobody is left to play it.
		enter(Phase.WAITING)
		return
	match phase:
		Phase.WAITING:
			if connected().size()>=needed:
				enter(Phase.LOADING)
		Phase.LOADING:
			if clock>=LOAD or connected().all(func(p): return p.ready):
				enter(Phase.GRID)
		Phase.GRID:
			if clock>=COUNT:
				enter(Phase.RUNNING)
		Phase.RUNNING:
			if clock>=length:
				enter(Phase.OVER)
		Phase.OVER:
			if clock>=REST:
				enter(Phase.WAITING)

func enter(next: Phase) -> void:
	phase = next
	clock = 0
	if phase==Phase.WAITING:
		for p: Player in present():
			if p.peer==0:
				players[p.seat] = null
	elif phase==Phase.LOADING:
		for p: Player in present():
			p.ready = false
	elif phase==Phase.GRID:
		round_of += 1
		places = Grid.deal(random)
	began.emit(phase)
