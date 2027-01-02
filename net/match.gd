extends RefCounted
# The course of a match, without network or city: who is in it and what comes next.
# Only the server has one; the phones are told.
signal began(phase: int)
signal roster_changed
# Fired when the waiting room expires with only 1 real human so the server can hand
# the player off to local simulation on their own phone without spending server capacity.
signal solo_handoff(peer: int, bot_names: Array)
const Grid = preload("grid.gd")
const Names = preload("names.gd")
const Vehicle = preload("../world/vehicle.gd")
const SEATS := Grid.PLACES
const WAIT := 90.0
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
# Seconds before `fill` during which bots trickle into empty seats so arrivals look natural.
const TRICKLE_WINDOW := 12.0
# A seat is kept for whoever lost the connection, until the end of the match.

class Player:
	var seat: int
	# 0 while there is no connection.
	var peer := 0
	# Known only to that phone and the server: it gives the seat back.
	var token: String
	var vehicle: String
	var ready := false
	var in_city := false
	# A made-up player who takes a seat that nobody took, and the name: see names.gd.
	var bot := false
	var name := 255
	# Seconds a bot takes to finish loading the city so it looks like a real phone.
	var load_wait := 0.0

var needed := SEATS
# Seconds that a room waits before bots finish filling empty seats (1m30s).
var fill := WAIT
# When true (dedicated server), a lone human at fill timeout is handed off to local play.
var handoff_solo := false
var waited := 0.0
var next_trickle := 0.0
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

func humans() -> Array:
	return players.filter(func(p): return p!=null and not p.bot)

func of_peer(peer: int) -> Player:
	for p in players:
		if p and p.peer==peer:
			return p
	return null

# The seat of somebody who arrives or comes back, or null: see refusal().
# Real players always displace waiting bots if the room is still in WAITING.
func join(peer: int,token: String,vehicle: String) -> Player:
	for p in players:
		if p and not p.bot and p.token==token:
			p.peer = peer
			p.ready = false
			return p
	if phase!=Phase.WAITING:
		return null
	var slot := -1
	for i in SEATS:
		if not players[i]:
			slot = i
			break
	if slot<0 or present().size()>=needed:
		slot = -1
		# Displace a waiting bot so a real human is never locked out.
		for i in range(SEATS-1,-1,-1):
			if players[i] and players[i].bot:
				slot = i
				break
	if slot<0:
		return null
	var p := Player.new()
	p.seat = slot
	p.peer = peer
	p.token = token
	p.vehicle = vehicle
	p.name = _pick_free_name()
	players[slot] = p
	return p

# Picks a unique official-format username not currently used by any seated player
# so real players and bots share the exact same naming pool and cannot be told apart.
func _pick_free_name() -> int:
	var used := {}
	for p in players:
		if p and p.name<Names.ALL.size():
			used[p.name] = true
	var free: Array[int] = []
	for idx in Names.ALL.size():
		if not used.has(idx):
			free.append(idx)
	if free.is_empty():
		return random.randi()%Names.ALL.size()
	return free[random.randi()%free.size()]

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

func _trickle_start() -> float:
	return maxf(0.0,fill-minf(TRICKLE_WINDOW,fill*0.5))

func _add_one_bot() -> Player:
	if present().size()>=needed:
		return null
	for i in SEATS:
		if not players[i]:
			var p := Player.new()
			p.seat = i
			p.bot = true
			p.name = _pick_free_name()
			p.ready = false
			p.load_wait = random.randf_range(1.2,5.5)
			p.vehicle = Vehicle.NAMES[random.randi()%Vehicle.NAMES.size()]
			players[i] = p
			return p
	return null

func _clear_waiting_bots() -> void:
	for i in SEATS:
		if players[i] and players[i].bot:
			players[i] = null
	next_trickle = 0.0

func step(dt: float) -> void:
	clock += dt
	if phase!=Phase.WAITING and connected().is_empty():
		# Nobody is left to play it.
		enter(Phase.WAITING)
		return
	match phase:
		Phase.WAITING:
			var real := connected()
			if real.is_empty():
				waited = 0.0
				_clear_waiting_bots()
				return
			waited += dt
			# If room already filled with real humans, start immediately.
			if humans().size()>=needed:
				enter(Phase.LOADING)
				return
			# Trickle bots naturally during the final window before `fill`.
			if is_finite(fill):
				var window_start := _trickle_start()
				if waited>=window_start and waited<fill and present().size()<needed:
					if waited>=next_trickle:
						var remaining_bots := needed-present().size()
						var time_left := maxf(0.5,fill-waited)
						var added := _add_one_bot()
						if added:
							roster_changed.emit()
						var base_step := time_left/float(maxi(1,remaining_bots))
						next_trickle = waited+random.randf_range(base_step*0.55,base_step*1.15)
				if waited+0.000001>=fill:
					complete()
					if handoff_solo and real.size()==1 and needed==SEATS and not real[0].in_city:
						var lone: Player = real[0]
						var bot_names: Array = []
						for p: Player in present():
							if p.bot and p.name<Names.ALL.size():
								bot_names.append(Names.ALL[p.name])
						# Free the dedicated room immediately; the phone runs locally with 9 bots.
						var lone_peer: int = lone.peer
						players[lone.seat] = null
						_clear_waiting_bots()
						waited = 0.0
						solo_handoff.emit(lone_peer,bot_names)
						return
					if present().size()>=needed:
						enter(Phase.LOADING)
		Phase.LOADING:
			var newly_ready := false
			for p: Player in present():
				if p.bot and not p.ready:
					p.load_wait -= dt
					if p.load_wait<=0:
						p.ready = true
						newly_ready = true
			if newly_ready:
				roster_changed.emit()
			var all_ready := present().all(func(p): return p.ready)
			if clock>=LOAD or all_ready:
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

# The seats that are left go to made-up players (1 to 9 depending on how many humans joined).
func complete() -> void:
	var missing := needed-present().size()
	for i in missing:
		if not _add_one_bot():
			break

func enter(next: Phase) -> void:
	phase = next
	clock = 0
	if phase==Phase.WAITING:
		waited = 0
		next_trickle = 0.0
		for p: Player in present():
			if p.peer==0:
				players[p.seat] = null
	elif phase==Phase.LOADING:
		# Every device loads the actual grid, even if others are still preparing.
		places = Grid.deal(random)
		for p: Player in present():
			p.ready = false
			if p.bot:
				p.load_wait = random.randf_range(1.2,5.5)
	elif phase==Phase.GRID:
		round_of += 1
	began.emit(phase)
