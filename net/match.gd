extends RefCounted
# The course of a match, without network or city: who is in it and what comes next.
# Only the server has one; the phones are told.
signal began(phase: int)
const Grid = preload("grid.gd")
const Names = preload("names.gd")
const Vehicle = preload("../world/vehicle.gd")
const SEATS := 10
# WAITING for players, LOADING the city in every phone, on the GRID with the countdown,
# RUNNING against the clock, and OVER, with everybody stopped, until the next one.
enum Phase { WAITING, LOADING, GRID, RUNNING, OVER }
# Seconds. Whoever takes longer than LOAD joins with the match running.
const LOAD := 40.0
# Intro do grid: 3,0 s de drone pela frente + 1,2 s de transição suave até o carro + 3,0 s de contagem (3, 2, 1).
const INTRO_SWEEP := 3.0
const INTRO_SPIN := 1.2
const COUNTDOWN := 3.0
const COUNT := INTRO_SWEEP + INTRO_SPIN + COUNTDOWN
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
	# A made-up player who takes a seat that nobody took, and the name: see names.gd.
	var bot := false
	var name := 255

var needed := SEATS
# Seconds that a room waits before made-up players take the seats that are left.
var fill := 30.0
var waited := 0.0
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
			waited = waited+dt if not connected().is_empty() else 0.0
			if waited>=fill:
				complete()
			if present().size()>=needed:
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

# There is nothing left to do before the time is over.
func finish() -> void:
	if phase==Phase.RUNNING:
		enter(Phase.OVER)

# The seats that are left go to made-up players.
func complete() -> void:
	var names := Names.draw(SEATS,random)
	var missing := needed-present().size()
	for i in SEATS:
		if missing<=0:
			return
		if not players[i]:
			var p := Player.new()
			p.seat = i
			p.bot = true
			p.name = Names.ALL.find(names[i])
			p.ready = true
			p.vehicle = Vehicle.NAMES[random.randi()%Vehicle.NAMES.size()]
			players[i] = p
			missing -= 1

func enter(next: Phase) -> void:
	phase = next
	clock = 0
	if phase==Phase.WAITING:
		waited = 0
		for p: Player in present():
			if p.peer==0:
				players[p.seat] = null
	elif phase==Phase.LOADING:
		for p: Player in present():
			p.ready = p.bot
	elif phase==Phase.GRID:
		round_of += 1
		places = Grid.deal(random)
	began.emit(phase)
