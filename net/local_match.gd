extends Node
# A match as it will be on the network, played on this phone alone: nine made-up players
# drive around, earn their money and may be run into. What the screens ask of
# net/client.gd they ask of this too.
signal lost(why: String)
const Match = preload("match.gd")
const Client = preload("client.gd")
const Clash = preload("clash.gd")
const Grid = preload("grid.gd")
const Names = preload("names.gd")
const Car = preload("../world/car.gd")
const Body = preload("../world/traffic_body.gd")
const Router = preload("../services/scene_router.gd")
const Vehicle = preload("../world/vehicle.gd")
const Pilot = preload("pilot.gd")
const Market = preload("../work/market.gd")
const Phase = Match.Phase
const SEATS := Match.SEATS
const VACANT := 255
# Seconds of the waiting room, at most, and how far from a car the others are dressed.
const GATHER := 4.0
const FINE := 70.0

class Table:
	var order: Array = []
	var purses := PackedInt32Array()
	var done := PackedInt32Array()

class Bot extends Pilot.Driver:
	var seat: int
	var car: Car
	var rest := 0.0

var tour: Node3D
var desk := Table.new()
var roster: Array = []
var names: Array = []
var bots: Array[Bot] = []
# The same ones by seat, as the map looks for them.
var rivals: Dictionary[int,Bot] = {}
var random := RandomNumberGenerator.new()
var seat := 0
var needed := SEATS
var phase := Phase.WAITING
var length := 600.0
# Milliseconds since the match was made, when the phase began and when it ends.
var now := 0.0
var began := 0.0
var until := 0.0
var bumps := 0
var tick := 0

func _ready() -> void:
	random.randomize()

func online() -> bool:
	return true

func left() -> float:
	return maxf(0,(until-now)/1000)

func stopped() -> bool:
	return phase!=Phase.RUNNING

func place() -> Transform3D:
	return Grid.place(places[seat])

func who(k: int) -> String:
	return names[k] if k<names.size() else ""

var places := PackedInt32Array(range(SEATS))

# Another room: other people, other places.
func deal() -> void:
	if not is_inside_tree() or not is_instance_valid(tour) or not tour.is_inside_tree():
		return
	for b in bots:
		b.car.queue_free()
	bots.clear()
	rivals.clear()
	# Who came in on the screen before the street is already here: no second wait.
	var ready := not Router.room.is_empty()
	names = [""]+(Router.room if ready else Names.draw(SEATS-1,random))
	Router.room = []
	places = Grid.deal(random)
	desk.order = [seat]
	desk.purses = PackedInt32Array()
	desk.purses.resize(SEATS)
	desk.done = desk.purses.duplicate()
	roster = []
	for i in SEATS:
		roster.append([VACANT,0])
	roster[seat] = [Vehicle.NAMES.find(Vehicle.chosen().id),3]
	enter(Phase.WAITING,0.0 if ready else GATHER)
	tour.restart()
	if ready:
		# The city can be on screen before its first physics tick.
		# Build the entire grid now, and query the ground for jobs on that tick.
		while bots.size()<SEATS-1:
			arrive()
		enter(Phase.GRID,Match.COUNT)

func enter(next: int,seconds: float) -> void:
	phase = next
	began = now
	until = now+seconds*1000

# The next player arrives and takes a place.
func arrive() -> void:
	var b := Bot.new()
	b.seat = bots.size()+1
	var kind := random.randi_range(0,Vehicle.NAMES.size()-1)
	roster[b.seat] = [kind,3]
	b.car = Car.new()
	b.car.collision_layer = 0
	b.car.collision_mask = 0
	tour.add_child(b.car)
	b.car.take(Vehicle.open(Vehicle.NAMES[kind]))
	b.car.transform = Grid.place(places[b.seat])
	b.car.reset_physics_interpolation()
	Pilot.start(b,b.car,tour.streets,random)
	Pilot.launch(b,b.car,Grid.launch_length(b.car.position))
	bots.append(b)
	rivals[b.seat] = b
	desk.order.append(b.seat)

func step(dt: float) -> void:
	now += dt*1000
	tick += 1
	match phase:
		Phase.WAITING:
			while bots.size()<SEATS-1 and now-began>(bots.size()+1)*GATHER*1000/SEATS:
				arrive()
			if now>=until:
				while bots.size()<SEATS-1:
					arrive()
				prepare()
				enter(Phase.GRID,Match.COUNT)
		Phase.GRID:
			if not tour.work.market.total:
				prepare()
			if now>=until:
				enter(Phase.RUNNING,length)
		Phase.RUNNING:
			if not tour.work.market.total:
				prepare()
			for b in bots:
				drive(b,dt)
			# Solid separation & Clash physics between every pair of bots.
			for i in bots.size():
				for j in range(i+1,bots.size()):
					Pilot.resolve_bot_pair(bots[i].car,bots[i],bots[j].car,bots[j],now)
			for b in bots:
				rub(b,dt)
				earn(b,dt)
			desk.purses[seat] = tour.work.earned
			desk.done[seat] = tour.work.market.deeds(seat)
			if tick%30==0:
				rank()
			if now>=until or tour.work.market.finished():
				desk.purses[seat] = tour.work.earned
				rank()
				enter(Phase.OVER,Match.REST)
		Phase.OVER:
			if now>=until:
				deal()

# More money first, then more jobs.
func rank() -> void:
	desk.order.sort_custom(func(a: int,b: int) -> bool:
		if desk.purses[a]!=desk.purses[b]:
			return desk.purses[a]>desk.purses[b]
		return desk.done[a]>desk.done[b] if desk.done[a]!=desk.done[b] else a<b)

# The list of the jobs of this match, before the countdown.
func prepare() -> void:
	var market: Market = tour.work.market
	for b in bots:
		if not market.workers.has(b.seat):
			var w := market.hire(b.seat,b.car,b.car.data.seats,b.car.data.room)
			w.bot = true
	market.prepare()

# A job of theirs ends.
func earn(b: Bot,dt: float) -> void:
	var market: Market = tour.work.market
	if Pilot.work(b,dt,random,market,b.seat,b.car):
		desk.purses[b.seat] = market.purse(b.seat)
		desk.done[b.seat] = market.deeds(b.seat)

func drive(b: Bot,dt: float) -> void:
	var car := b.car
	if (tick+b.seat)%6==0:
		var others: Array = [tour.car]
		for o in bots:
			if o!=b:
				others.append(o.car)
		Pilot.look_ahead(b,car,tour.traffic.vehicles,6*dt,others)
	Pilot.drive(b,car,dt,tour.streets)
	car.speed = absf(b.speed)
	car.pedal = b.braking
	car.lock = b.lock
	car.reversing = b.reverse_time>0.0 or b.speed<-0.2
	# Solid separation & impact physics against active traffic NPCs near the player.
	if car.position.distance_squared_to(tour.car.position)<pow(tour.traffic.GONE+12.0,2):
		Pilot.resolve_traffic(b,car,tour.traffic.vehicles)

# It and the player throw each other by the same rule as two players on the network.
func rub(b: Bot,_dt: float) -> void:
	var mine: Car = tour.car
	var car := b.car
	var gap := car.position-mine.position
	if gap.length_squared()>=64 or absf(gap.y)>=1.6:
		return
	var out := Client.overlap(mine.transform,mine.size,car.transform,car.size)
	if out==Vector3.ZERO:
		return
	var closing_speed := mine.velocity-car.velocity
	var way := out.normalized()
	if now>b.rest:
		var blow := Body.Blow.between(mine.transform,mine.size,car.transform,car.size,closing_speed)
		var closing := closing_speed.dot(blow.way) if blow else 0.0
		if closing>Clash.TOUCH:
			b.rest = now+Clash.APART*1000
			bumps += 1
			var share := Clash.brought(blow.way,mine.velocity,car.velocity)
			var gives := blow.way*Clash.change(closing,car.mass,mine.mass,1-share)
			tour.clash(-blow.way*Clash.change(closing,mine.mass,car.mass,share),blow.at,closing,car)
			car.jolt(gives)
			Pilot.shove(b,gives)
	# If the other driver is trapped against a wall the remaining separation
	# must come from the player, within the free space around its hull.
	var remainder := out+Pilot._safe_push(car,-out)
	if remainder.length_squared()>0.000001:
		mine.move_and_collide(remainder)
	var closing := (mine.velocity-car.velocity).dot(way)
	if closing<0.0:
		tour.push(-way*closing)

func dress(dt: float) -> void:
	for b in bots:
		if b.car.position.distance_to(tour.car.position)<FINE:
			b.car.feel()
			b.car.settle(minf(dt,0.05),b.car.lock)
			b.car.effects(b.car.pedal)

func cars() -> Array:
	return bots.map(func(b): return b.car)
