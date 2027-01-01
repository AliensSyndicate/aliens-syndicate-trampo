extends RefCounted
# The jobs of a match: what is offered, who may see it and who gets it. There is one
# for everybody: in the server of a match on the network, or in the phone when the
# player drives alone. It knows no people, no screens and no messages.
# A match has a list of TOTAL jobs, made before it begins: they are offered in that
# order, and when the last one ends so does the match. Without the list, as in the
# tests of the driving, offers are made up near whoever is free, without end.
# Every offer is for all the drivers who are free and have room for it, and the first
# one who asks for it gets it.
const Job = preload("job.gd")
const Stop = Job.Stop
const State = Job.State
const Routes = preload("routes.gd")
const Streets = preload("../world/streets.gd")
const Walks = preload("../world/crowd/walks.gd")
const Plan = preload("../world/city_plan.gd")
# What a driver is told: a new offer, that somebody else took it or that its time is
# over, that the job is theirs, how it goes, that it is paid, that it was called off, or
# that it took too long.
enum What { OFFER, TAKEN, LAPSED, GIVEN, STATE, PAID, DROPPED, FAILED }
signal told(seat: int,what: What,job: Job)
# How close to people the car has to stop, and how slow counts as stopped.
const REACH := 10.0
const STOPPED := 0.6
# A road above or below the place is another place.
const LEVEL := 3.0
# What the server lets pass of each of them, for it knows the car a moment late.
const SLACK := Vector3(3.0,1.5,1.0)
# Farthest from the middle of the lane that anybody waits.
const LANE := 6.5
# Seconds an offer lasts, until the first of the match, and between two of them when
# there is a single free driver. With more of them it goes faster.
const PATIENCE := 12.0
const FIRST := 4.0
const REST := 3.0
const QUICKEST := 0.6
# Seconds more for whoever is already there when the time is over, to finish.
const GRACE := 10.0
# Offers at the same time that a driver may get at most.
const MOST := 3
# Meals are small. Only what is sold comes in as many boxes as the vehicle takes.
const MEALS := 4
# Stretches that the map only knows by their kind.
# Jobs of a match. Bots compete evenly on open offers (0 s forced head start);
# their own randomized reaction delay (1.5-4.0 s) in pilot.gd keeps timing human-like.
const TOTAL := 100
const HEAD_START := 0.0
# The map is cut into this many squares a side, and the jobs of the list go round all of
# them, both to start and to end.
const SQUARES := 4
# The passenger may be at the other end of the map: the time to get there counts on
# this part of the easy pace, so that the slow vehicles make it too.
const FAR_PACE := 0.6
const NAMELESS := ["trunk_link","primary_link","secondary_link","tertiary_link","trunk","primary","secondary","tertiary","residential","unclassified",""]

class Worker:
	var seat := 0
	var seats := 3
	var room := 2
	# Anything with position, basis and velocity.
	var car: Node3D
	var job: Job
	# A made-up player, and the job of the list that it is doing: see claim().
	var bot := false
	var holding: Job
	var earned := 0
	var done := 0
	# When the last money came, in steps of the market.
	var since := 0
	# On the network the connection may be lost for a while.
	var here := true
	# Seconds that this stop has gone on after the time was over.
	var grace := 0.0
	# Seconds without a job, all together.
	var idle := 0.0

	func at() -> Vector2:
		return Vector2(car.position.x,car.position.z)

	func available() -> bool:
		return here and job==null

# Metres in a straight line to where somebody waits, at least and at most, and from
# there to any other car. Then the metres of the trips themselves.
var near := 120.0
var away := 380.0
var aside := 60.0
var shortest := 350.0
var longest := 1150.0
# Offers that each free driver should have to choose from. One is enough for whoever
# drives alone and competes with nobody.
var choice := 2
var workers: Dictionary[int,Worker] = {}
var open: Array[Job] = []
var rest := FIRST
# The jobs of the list not yet offered, in order, and the length of the list.
var queue: Array[Job] = []
var total := 0
var random := RandomNumberGenerator.new()
var streets: Streets
var routes: Routes
var walks: Walks
var world: World3D
var sight := PhysicsRayQueryParameters3D.new()
var candidates: Array = []
# Where the next offer will start, while its destination is being looked for.
var origin: Stop
var deck: Array = []
var served := 0
var tick := 0

func _init() -> void:
	random.randomize()
	sight.collision_mask = 1

func settle_in(map: Streets,place: World3D,sidewalks: Walks) -> void:
	world = place
	walks = sidewalks
	if streets!=map:
		streets = map
		routes = Routes.new(map)

func hire(seat: int,car: Node3D,seats: int,room: int) -> Worker:
	var w := Worker.new()
	w.seat = seat
	w.car = car
	w.seats = seats
	w.room = room
	workers[seat] = w
	return w

# Another match.
func reset() -> void:
	close()
	workers.clear()
	rest = FIRST
	deck.clear()
	queue.clear()
	total = 0

# Nothing more is offered, and what was going on is over.
func close() -> void:
	for job: Job in open.duplicate():
		withdraw(job,What.LAPSED)
	for w: Worker in workers.values():
		call_off(w)
	for w: Worker in workers.values():
		w.holding = null
	queue.clear()
	candidates.clear()
	origin = null
	rest = INF

func dismiss(seat: int) -> void:
	if workers.has(seat):
		call_off(workers[seat])
		workers.erase(seat)

func call_off(w: Worker,why := What.DROPPED) -> void:
	if w.job:
		var job := w.job
		job.state = State.LAPSED
		w.job = null
		told.emit(w.seat,why,job)

func purse(seat: int) -> int:
	return workers[seat].earned if workers.has(seat) else 0

func deeds(seat: int) -> int:
	return workers[seat].done if workers.has(seat) else 0

# The seats, best first: more money, then more jobs, then who had that money first.
func standings() -> Array:
	var all := workers.values()
	all.sort_custom(func(a,b):
		if a.earned!=b.earned:
			return a.earned>b.earned
		if a.done!=b.done:
			return a.done>b.done
		return a.since<b.since if a.since!=b.since else a.seat<b.seat)
	return all.map(func(w): return w.seat)

# The time is over, but the car stands where it had to get.
func finishing(w: Worker,dt: float) -> bool:
	w.grace += dt
	return w.grace<GRACE and is_at(w,w.job.target())

func idle() -> Array:
	return workers.values().filter(func(w): return w.available() and not w.bot)

func offers_for(w: Worker) -> Array:
	return open.filter(func(job): return job.fits(w.seats,w.room))

func step(dt: float) -> void:
	tick += 1
	if tick%30==0:
		streets.stops.clear()
		for job: Job in open+workers.values().map(func(w): return w.job).filter(func(j): return j!=null):
			streets.stops.append_array([job.from.road,job.to.road])
	for job: Job in open.duplicate():
		job.patience -= dt
		# What is on the list waits until somebody takes it.
		if job.patience<=0 and not total:
			withdraw(job,What.LAPSED)
	for w: Worker in workers.values():
		if w.holding and w.holding.active():
			w.holding.left -= dt
			if w.holding.over() and not (w.grace<GRACE and is_at(w,w.holding.target())):
				fail_holding(w.seat)
			elif w.holding.over():
				w.grace += dt
		if not w.job:
			w.idle += dt
			continue
		w.job.left -= dt
		if w.job.over() and not finishing(w,dt):
			call_off(w,What.FAILED)
			greet(w)
	rest -= dt
	if rest<=0:
		var free := idle()
		if total:
			release(free)
			return
		var w := neediest(free)
		if w:
			look(w,free)

# The free driver with the least to choose from, if that is too little. Any of them when
# there are several, so that every kind of vehicle gets loads of its own size.
func neediest(free: Array) -> Worker:
	var best: Array[Worker] = []
	var least := choice-1
	for w: Worker in free:
		var count := offers_for(w).size()
		if count<least:
			best.clear()
		if count<=least:
			least = count
			best.append(w)
	return null if best.is_empty() else best[random.randi()%best.size()]

# --- the list ---------------------------------------------------------------

# Makes all the jobs of the match, after everybody was hired. Each one fits the vehicle
# of one of them, so that none is left that nobody can do.
func prepare(count := TOTAL) -> void:
	queue.clear()
	var drivers := workers.values()
	if drivers.is_empty():
		return
	var turns: Array = []
	# The streets of each square where somebody may wait.
	var ways := {}
	for way: Streets.Way in streets.ways:
		if way.busy and way.length>=26 and not way.title in NAMELESS and way.deck.is_empty():
			ways.get_or_add(square(way.at(way.length/2)),[]).append(way)
	# How often each square was used, and the part of the trips still to be given out.
	var starts := {}
	var ends := {}
	for cell in ways:
		starts[cell] = 0.0
		ends[cell] = 0.0
	var sizes: Array = []
	var band := (longest-shortest)/3
	for attempt in count*40:
		if queue.size()==count:
			break
		var first: Vector2i = least(starts)[0]
		var from: Stop
		for i in 12:
			from = place_on(ways[first][random.randi()%ways[first].size()])
			if from:
				break
		if not from:
			# A square where nobody can wait must not be tried for ever.
			starts[first] += 0.05
			continue
		if sizes.is_empty():
			sizes = [0,1,2]
			shuffle(sizes)
		# Short, medium or long.
		var low: float = shortest+band*sizes.back()
		var to: Stop
		var trip: RefCounted
		var tries := 0
		for cell: Vector2i in least(ends):
			to = waiting(ways[cell],from,low*0.6,(low+band)*0.9)
			if not to:
				continue
			trip = routes.find([from.way,from.along],Vector2.ZERO,[to.way,to.along])
			if trip and trip.length>low and trip.length<low+band:
				break
			trip = null
			tries += 1
			if tries==12:
				break
		if not trip:
			starts[first] += 0.05
			continue
		starts[first] += 1.0
		ends[square(to.place)] = ends.get(square(to.place),0.0)+1.0
		sizes.pop_back()
		if turns.is_empty():
			turns = drivers.duplicate()
			shuffle(turns)
		var job := make(from,to,trip.length,turns.pop_back())
		job.number = queue.size()+1
		queue.append(job)
	total = queue.size()
	for job in queue:
		job.total = total

# A place to go to on one of these streets, that far from the start in a straight line.
# Most tries find none: where there are few of them, it takes many.
func waiting(ways: Array,from: Stop,low: float,high: float) -> Stop:
	for i in 24:
		var way: Streets.Way = ways[random.randi()%ways.size()]
		var far := way.at(way.length/2).distance_to(from.place)
		if far>low and far<high:
			var stop := place_on(way)
			if stop and stop.title!=from.title:
				return stop
	return null

# Which square of the map a place is in.
static func square(at: Vector2) -> Vector2i:
	var cell := ((at+Vector2(Plan.HALF,Plan.HALF))/(Plan.HALF*2/SQUARES)).floor()
	return Vector2i(cell).clampi(0,SQUARES-1)

# The squares, the least used first; those used as much in any order.
func least(used: Dictionary) -> Array:
	var cells := used.keys()
	shuffle(cells)
	var order := {}
	for i in cells.size():
		order[cells[i]] = used[cells[i]]+i*0.001
	cells.sort_custom(func(a,b): return order[a]<order[b])
	return cells

func shuffle(list: Array) -> void:
	for i in range(list.size()-1,0,-1):
		var j := random.randi()%(i+1)
		var other: Variant = list[i]
		list[i] = list[j]
		list[j] = other

# The next of the list that a free driver has room for goes on the table, while the
# screens of those drivers have room for it.
func release(free: Array) -> void:
	for job in queue:
		var able := free.filter(func(w): return job.fits(w.seats,w.room))
		if able.is_empty():
			continue
		if able.all(func(w): return offers_for(w).size()<MOST):
			queue.erase(job)
			publish(job,free)
		return

# A made-up player takes the first of the list that fits its vehicle: from the table if
# it has been there long enough, otherwise from those not yet offered.
func claim(seat: int) -> Job:
	var w: Worker = workers.get(seat)
	if not w or w.holding:
		return null
	var fit := func(job: Job) -> bool: return job.fits(w.seats,w.room)
	var ripe := open.filter(func(job): return fit.call(job) and PATIENCE-job.patience>=HEAD_START)
	if not ripe.is_empty():
		w.holding = ripe[0]
		withdraw(w.holding,What.TAKEN,seat)
	else:
		for job in queue:
			if fit.call(job):
				w.holding = job
				queue.erase(job)
				break
	if w.holding:
		w.holding.owner = seat
		w.holding.state = State.COLLECT
		w.holding.fetch = maxf(Job.FETCH,Job.START+w.at().distance_to(w.holding.from.place)*1.35/(Job.PACE*FAR_PACE)) if total else Job.FETCH
		w.holding.left = w.holding.fetch
		w.grace = 0.0
	return w.holding

# Compare nearby work with the open offers. The fastest pickup can be
# quite far by road, especially on the other side of a divided avenue.
func claim_best(seat: int) -> Job:
	var w: Worker = workers.get(seat)
	if not w or w.holding or not w.bot:
		return null
	var here := w.at()
	var nose := Vector2(-w.car.basis.z.x,-w.car.basis.z.z)
	var start := routes.locate(here,nose,w.car.position.y)
	var choices := []
	for job: Job in open+queue:
		if job.fits(w.seats,w.room) and (job not in open or PATIENCE-job.patience>=HEAD_START):
			var delta := job.from.road-here
			choices.append([delta.length()+0.42*job.length,job])
	choices.sort_custom(func(a,b): return a[0]<b[0])
	var least := INF
	for candidate: Array in choices.slice(0,5):
		var job: Job = candidate[1]
		if candidate[0]>=least:
			break
		var route := routes.find(start,nose,[job.from.way,job.from.along],true)
		if not route or route.length>=least:
			continue
		var delivery := routes.find([job.from.way,job.from.along],Vector2.ZERO,[job.to.way,job.to.along],true)
		if not delivery:
			continue
		# Some routes need a long detour to reach the correct side of the road.
		var cost := route.length+0.55*delivery.length
		if cost<least:
			w.holding = job
			least = cost
	if w.holding:
		if w.holding in open:
			withdraw(w.holding,What.TAKEN,seat)
		else:
			queue.erase(w.holding)
		w.holding.owner = seat
		w.holding.state = State.COLLECT
		w.holding.fetch = maxf(Job.FETCH,Job.START+here.distance_to(w.holding.from.place)*1.35/(Job.PACE*FAR_PACE)) if total else Job.FETCH
		w.holding.left = w.holding.fetch
		w.grace = 0.0
	return w.holding

# A bot stopped physically at the pickup kerb validates and loads its job.
func collect_holding(seat: int) -> bool:
	var w: Worker = workers.get(seat)
	if not w or not w.holding or w.holding.state!=State.COLLECT:
		return false
	if not is_at(w,w.holding.from):
		return false
	w.holding.state = State.DELIVER
	w.holding.left = w.holding.limit
	w.grace = 0.0
	return true

# A bot stopped physically at the dropoff kerb completes and gets paid (with real tip/late bonus).
func deliver_holding(seat: int) -> bool:
	var w: Worker = workers.get(seat)
	if not w or not w.holding or w.holding.state!=State.DELIVER:
		return false
	if not is_at(w,w.holding.to):
		return false
	var job := w.holding
	job.state = State.DONE
	job.bonus = job.extra()
	w.earned += maxi(1,job.pay+job.bonus)
	w.done += 1
	w.since = tick
	w.holding = null
	return true

# A bot ran out of time before picking up or delivering: no pay.
func fail_holding(seat: int) -> void:
	var w: Worker = workers.get(seat)
	if not w or not w.holding:
		return
	w.holding.state = State.LAPSED
	w.holding = null
	w.grace = 0.0

# Its job is done and paid.
func settle(seat: int) -> bool:
	var w: Worker = workers.get(seat)
	if not w or not w.holding:
		return false
	w.earned += w.holding.pay
	w.done += 1
	w.since = tick
	w.holding = null
	return true

# Every job of the list was done or lost.
func finished() -> bool:
	return total>0 and queue.is_empty() and open.is_empty() \
		and workers.values().all(func(w): return w.job==null and w.holding==null)

# --- offers -----------------------------------------------------------------

# Looks for a place to start and then for one to go to, one try at each step. It is near
# a driver who has little to choose from, but the offer is for everybody.
func look(w: Worker,free: Array) -> void:
	var here := w.at()
	if tick%90==0 or origin and crowded(origin.place):
		origin = null
		candidates.clear()
	if not origin:
		if candidates.is_empty():
			candidates = streets.ways_near(here,away).filter(func(way):
				var far: float = way.at(way.length/2).distance_to(here)
				return way.length>=26 and far>near and far<away)
		if not candidates.is_empty():
			origin = begin_at(candidates[random.randi()%candidates.size()],w)
		return
	# Far enough and not too far, before looking any closer.
	var way: Streets.Way
	for i in 12:
		way = streets.ways[random.randi()%streets.ways.size()]
		var far := way.at(way.length/2).distance_to(origin.place)
		if far>shortest*0.6 and far<longest*0.75:
			break
	var to := place_on(way)
	if not to or to.place.distance_to(origin.place)<shortest*0.45 or to.title==origin.title:
		return
	var trip := routes.find([origin.way,origin.along],Vector2.ZERO,[to.way,to.along])
	if trip and trip.length>shortest and trip.length<longest:
		var job := make(origin,to,trip.length,w)
		# Nobody gets more offers than the screen can show.
		if free.all(func(o): return not job.fits(o.seats,o.room) or offers_for(o).size()<MOST):
			publish(job,free)
		origin = null

func crowded(place: Vector2) -> bool:
	return workers.values().any(func(w): return w.at().distance_to(place)<aside)

func begin_at(way: Streets.Way,w: Worker) -> Stop:
	var here := w.at()
	var stop := place_on(way)
	if not stop or stop.place.distance_to(here)<near or crowded(stop.place):
		return null
	var nose := Vector2(-w.car.basis.z.x,-w.car.basis.z.z)
	var trip := routes.find(routes.locate(here,nose,w.car.position.y),nose,[stop.way,stop.along])
	return stop if trip and trip.length<away*2.2 else null

# A place where people can wait on the right-hand side of a street, or null.
func place_on(way: Streets.Way) -> Stop:
	if not way.busy or way.length<26 or way.title in NAMELESS or not way.deck.is_empty():
		return null
	var stop := Stop.new()
	stop.way = way
	stop.along = random.randf_range(11,way.length-11)
	if way.parked.any(func(npc): return absf(npc.distance-stop.along)<9):
		return null
	var middle := way.at(stop.along)
	var u := way.heading(stop.along)
	var right := Vector2(-u.y,u.x)
	var out := maxf(0,way.right-1)
	while streets.kerb(middle+right*out)<0 and out<way.right+5:
		out += 0.25
	stop.road = middle+right*maxf(0,out-1.7)
	var found := streets.walk_near(middle+right*(out+1),7)
	if found.x<0:
		return null
	for k in range(-3,4):
		if walks.shut(found.x,found.y+k):
			return null
	stop.loop = found.x
	stop.index = found.y
	stop.place = walks.spot(found.x,found.y,0.0)
	var kerb := streets.kerb(stop.place)
	if kerb<0.2 or kerb>3 or stop.place.distance_to(stop.road)>5 or (stop.place-middle).dot(right)<=0:
		return null
	# Close enough to the lane for some fifteen metres of it to be good to stop at.
	if (stop.place-middle).dot(right)-way.lanes[-1]>LANE:
		return null
	# Neither inside a tree nor in somebody else's conversation.
	if not streets.spots_near(stop.place,2.4).is_empty():
		return null
	stop.high = Walks.height(stop.place)
	if absf(stop.high-Walks.height(stop.road))>0.8:
		return null
	if not clear(Walks.ground(stop.road)+Vector3.UP,Walks.ground(stop.place)+Vector3.UP):
		return null
	stop.title = name_of(stop.place,way.title)
	return stop

func clear(from: Vector3,to: Vector3) -> bool:
	sight.from = from
	sight.to = to
	return world.direct_space_state.intersect_ray(sight).is_empty()

# A landmark when there is one right there, otherwise the street.
static func name_of(at: Vector2,street: String) -> String:
	var best := 50.0
	var title := Plan.said(street)
	for p: Array in Plan.PLACES:
		if p[1]=="axis":
			continue
		var far := at.distance_to(Vector2(p[2],p[3]))
		if far<best:
			best = far
			title = p[0]
	return title

# The three companies take turns, in an order that nobody can guess. What there is to
# carry suits the vehicle that is short of offers, and with it whoever has more room.
func make(from: Stop,to: Stop,length: float,w: Worker) -> Job:
	if deck.is_empty():
		deck = Job.APPS+Job.APPS
		for i in range(deck.size()-1,0,-1):
			var j := random.randi()%(i+1)
			var other: String = deck[i]
			deck[i] = deck[j]
			deck[j] = other
	var job := Job.new()
	# It travels in sixteen bits.
	served = served%60000+1
	job.id = served
	job.app = deck.pop_back()
	job.from = from
	job.to = to
	job.length = length
	if job.rides():
		job.people = random.randi_range(1,w.seats)
	else:
		job.boxes = random.randi_range(1,mini(w.room,MEALS) if job.app=="ifome" else w.room)
	job.price()
	return job

func publish(job: Job,free: Array) -> void:
	job.patience = PATIENCE
	open.append(job)
	rest = maxf(QUICKEST,REST/free.size())
	candidates.clear()
	for w: Worker in free:
		if job.fits(w.seats,w.room):
			told.emit(w.seat,What.OFFER,job)

func withdraw(job: Job,why: What,but := -1) -> void:
	open.erase(job)
	if why==What.LAPSED:
		job.state = State.LAPSED
	for w: Worker in idle():
		if w.seat!=but and job.fits(w.seats,w.room):
			told.emit(w.seat,why,job)

# --- what a driver asks for -------------------------------------------------

# One request after the other, in the order in which they got here: nobody else can
# come in between, so a job never has two owners.
func accept(seat: int,id: int) -> bool:
	var w: Worker = workers.get(seat)
	if not w or not w.available():
		return false
	for job in open:
		if job.id==id and job.fits(w.seats,w.room):
			withdraw(job,What.TAKEN,seat)
			job.owner = seat
			job.state = State.COLLECT
			# The list was made for nobody in particular: whoever is far gets more time.
			job.fetch = maxf(Job.FETCH,Job.START+w.at().distance_to(job.from.place)*1.35/(Job.PACE*FAR_PACE)) if total else Job.FETCH
			job.left = job.fetch
			w.job = job
			w.grace = 0
			told.emit(seat,What.GIVEN,job)
			return true
	return false

# Whoever waited is in the car.
func collect(seat: int,id: int) -> bool:
	var job := job_of(seat,id)
	if not job:
		return false
	var ok := job.state in [State.COLLECT,State.LOADING] and is_at(workers[seat],job.from)
	if ok:
		job.state = State.DELIVER
		job.left = job.limit
		workers[seat].grace = 0
	told.emit(seat,What.STATE,job)
	return ok

func deliver(seat: int,id: int) -> bool:
	var job := job_of(seat,id)
	if not job:
		return false
	var w := workers[seat]
	if not job.state in [State.DELIVER,State.UNLOADING] or not is_at(w,job.to):
		told.emit(seat,What.STATE,job)
		return false
	job.state = State.DONE
	job.bonus = job.extra()
	w.earned += job.pay+job.bonus
	w.done += 1
	w.since = tick
	w.job = null
	told.emit(seat,What.PAID,job)
	greet(w)
	return true

func job_of(seat: int,id: int) -> Job:
	var w: Worker = workers.get(seat)
	return w.job if w and w.job and w.job.id==id else null

func is_at(w: Worker,stop: Stop) -> bool:
	return w.at().distance_to(stop.place)<REACH+SLACK.x and absf(w.car.position.y-stop.high)<LEVEL+SLACK.y \
		and w.car.velocity.length()<STOPPED+SLACK.z \
		and clear(w.car.position+Vector3.UP,Vector3(stop.place.x,stop.high+1,stop.place.y))

# Free again, or back on the network: here is what there is to do.
func greet(w: Worker) -> void:
	if w.job:
		told.emit(w.seat,What.GIVEN,w.job)
		return
	for job: Job in offers_for(w):
		told.emit(w.seat,What.OFFER,job)
