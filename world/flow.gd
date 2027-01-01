extends RefCounted
# How vehicles drive: along the lanes of streets.gd, behind whoever is ahead,
# stopping at the lights and going through each junction only when nobody is in
# the way. Nobody here is a physics body: a crash takes a vehicle off its lane.
const Body = preload("traffic_body.gd")
const Signals = preload("signals.gd")
const Streets = preload("streets.gd")
const Soil = preload("soil.gd")
const Tiers = preload("tiers.gd")
const GAP := 3.0
# Every street has its own pace, see atlas.gd, and every driver goes a bit faster or
# slower than the others: from here, for the slowest, up to this much more.
const TOP := 10.0
const EASY := 0.86
const HURRY := 0.24
const FASTEST := 12.5
# Nothing this far above or below the lane is in the way: it is on another road.
const STOREY := 3.8
# Decisions run once every THINK physics ticks per vehicle; movement runs on all.
const THINK := 6
const SIGHT := 45.0
# Free metres a way around must offer, and how close an obstacle has to be for
# one to be looked for. The same number, or a way that does not clear it passes.
const ROOM := 31.0
# Seconds at the line before a driver stops giving way.
const PATIENCE := 10.0
var streets: Streets
# Everybody that is on a lane now.
var cars: Array[Body] = []
# Those that moved in this step.
var due: Array[Body] = []
var changes := 0
var detours := 0
var tick := 0
var lights: Signals
var random := RandomNumberGenerator.new()
# Where the players are: drivers far away prefer the streets that lead to the nearest.
var focus := Vector2.INF

# Something outside the lanes that drivers must see: the player, a wreck, or a
# person when there is no body.
class Hazard:
	var frame: Transform3D
	var size: Vector3
	var velocity: Vector3
	var body: Node
	func _init(at: Transform3D,extent: Vector3,speed: Vector3,owner: Node) -> void:
		frame = at
		size = extent
		velocity = speed
		body = owner

# --- where a vehicle is -----------------------------------------------------

# Answer of trace(): place and direction of the middle of the lane, and its height in a
# tunnel or on a viaduct. On the ground, NAN.
var spot: Vector2
var course: Vector2
var rise := NAN

# The lane some metres ahead of a vehicle or behind it, junctions included.
func trace(npc: Body,ahead: float) -> void:
	var d := npc.distance+ahead
	var way: Streets.Way = npc.way
	var lane := npc.lane
	var turn: Streets.Turn = npc.turn
	if turn:
		if d<0:
			way = turn.from
			lane = turn.lane
			d += way.length
			turn = null
	elif d>way.length and npc.plan:
		d -= way.length
		turn = npc.plan
	elif d<0 and npc.pass_through:
		turn = npc.pass_through
		d += turn.length
	if turn:
		if d<=turn.length:
			spot = turn.at(d)
			course = turn.heading(d)
			rise = NAN if turn.deck.is_empty() else turn.rise(d)
			return
		d -= turn.length
		way = turn.to
		lane = turn.into
	# Way.heading() and Way.at() at once: this runs for every vehicle in every step.
	var points := way.points
	var last := points.size()-1
	var k := clampf(d/way.step,0,last-0.001)
	var i := int(k)
	k -= i
	var a := points[i]
	var b := points[i+1]
	course = (b-points[maxi(i-1,0)]).normalized().lerp((points[mini(i+2,last)]-a).normalized(),k).normalized()
	spot = a.lerp(b,k)+Vector2(-course.y,course.x)*way.lanes[lane]
	rise = NAN if way.deck.is_empty() else lerpf(way.deck[i],way.deck[i+1],k)
	if not way.bank.is_empty():
		rise += lerpf(way.bank[i],way.bank[i+1],k)*(way.lanes[lane]-(way.lanes[0]+way.lanes[-1])/2)
	if d>way.length:
		spot += course*(d-way.length)
	elif d<0:
		spot += course*d

# Both axles follow the lane, so long vehicles cut the corner like real ones.
func slot(npc: Body) -> Transform3D:
	if npc.lane<0:
		return npc.original
	var axle := npc.size.z*0.32
	var offset := npc.offset
	if npc.tier==Tiers.SLOW and npc.size.z<Streets.LONG:
		return far_slot(npc,offset)
	trace(npc,axle)
	var front := spot+Vector2(-course.y,course.x)*offset
	var high := rise
	trace(npc,-axle)
	var rear := spot+Vector2(-course.y,course.x)*offset
	var p := (front+rear)/2
	var u := (front-rear).normalized()
	var ground: Vector3
	if is_nan(high) and is_nan(rise):
		ground = Soil.plane(p.x,p.y)
		npc.aloft = false
	else:
		ground = ramp(npc,p,Soil.height(front) if is_nan(high) else high,Soil.height(rear) if is_nan(rise) else rise,u,front.distance_to(rear))
	u = u.rotated(npc.yaw)
	# The ground is made of flat pieces: ride smoothly from one to the next.
	var slopes := Vector2(ground.y,ground.z)
	var tilt := npc.tilt
	tilt = slopes if tilt==Vector2.INF else tilt.lerp(slopes,0.12)
	npc.tilt = tilt
	npc.lies = tilt.distance_squared_to(slopes)<1e-9
	npc.seat = npc.distance
	npc.berth = offset
	var x := Vector3(-u.y,tilt.dot(Vector2(-u.y,u.x)),u.x).normalized()
	var z := -Vector3(u.x,tilt.dot(u),u.y).normalized()
	return Transform3D(Basis(x,z.cross(x).normalized(),z),Vector3(p.x,ground.x+npc.size.y/2+0.025,p.y))

# Height and slopes under a vehicle on a ramp, between its two axles.
func ramp(npc: Body,p: Vector2,front: float,rear: float,u: Vector2,span: float) -> Vector3:
	var middle := (front+rear)/2
	npc.aloft = absf(middle-Soil.height(p))>STOREY*0.6
	return Vector3(middle,u.x*(front-rear)/span,u.y*(front-rear)/span)

# The same from more than a hundred metres away: one point of the lane instead of an
# axle at each end, and it lies at once as the ground does.
func far_slot(npc: Body,offset: float) -> Transform3D:
	trace(npc,0)
	var x := spot.x-course.y*offset
	var y := spot.y+course.x*offset
	var u := course
	var ground: Vector3
	if is_nan(rise):
		ground = Soil.plane(x,y)
		npc.aloft = false
	else:
		var here := rise
		trace(npc,-2)
		ground = ramp(npc,Vector2(x,y),here,here if is_nan(rise) else rise,u,2)
		ground.x = here
	npc.tilt = Vector2(ground.y,ground.z)
	npc.lies = true
	npc.seat = npc.distance
	npc.berth = offset
	var across := Vector3(-u.y,ground.z*u.x-ground.y*u.y,u.x).normalized()
	var back := -Vector3(u.x,ground.y*u.x+ground.z*u.y,u.y).normalized()
	return Transform3D(Basis(across,back.cross(across).normalized(),back),Vector3(x,ground.x+npc.size.y/2+0.025,y))

func reset() -> void:
	changes = 0
	detours = 0
	tick = 0
	due.clear()
	random.seed = 1975
	for npc in cars.duplicate():
		leave(npc)

# Puts a vehicle on a lane.
func enter(npc: Body,way: Streets.Way,lane: int,distance: float) -> void:
	npc.way = way
	npc.lane = lane
	npc.distance = distance
	npc.offset = 0
	npc.target_offset = 0
	npc.yaw = 0
	npc.detour = 0
	npc.waited = 0
	npc.still = 0
	npc.stuck = 0
	npc.room = INF
	npc.cruise = minf(TOP,way.pace)*0.7
	npc.target_speed = minf(TOP,way.pace)
	npc.tilt = Vector2.INF
	npc.turn = null
	npc.plan = null
	npc.pass_through = null
	npc.committed = false
	npc.tier = 0
	npc.done = tick
	npc.parked = false
	# The same one always drives alike, on every phone.
	npc.temper = EASY+HURRY*fposmod(npc.id*0.618,1)+(0.1 if npc.kind==Body.Kind.BIKE else (-0.06 if npc.size.z>7 else 0.0))
	way.cars.append(npc)
	cars.append(npc)
	npc.next_slot = slot(npc)

# Leaves a vehicle by the kerb. It is in nobody's lane, so the traffic goes by.
func park(npc: Body,way: Streets.Way,distance: float) -> void:
	enter(npc,way,way.lanes.size()-1,distance)
	cars.erase(npc)
	way.cars.erase(npc)
	way.parked.append(npc)
	npc.parked = true
	npc.cruise = 0
	npc.target_speed = 0
	# Wider than a car, it keeps as far from the kerb as a car would.
	npc.offset = way.bay-way.lanes[-1]-maxf(0,npc.size.x-1.8)
	npc.target_offset = npc.offset
	npc.next_slot = slot(npc)

# Takes it out of its lane and of any junction it was going through.
func leave(npc: Body) -> void:
	if not npc.way:
		return
	cars.erase(npc)
	npc.way.cars.erase(npc)
	npc.way.parked.erase(npc)
	npc.parked = false
	if npc.turn:
		npc.turn.cars.erase(npc)
	for t: Streets.Turn in [npc.plan,npc.pass_through]:
		if t:
			streets.knots[t.from.end].inside.erase(npc)
	npc.way = null
	npc.turn = null
	npc.plan = null
	npc.pass_through = null
	npc.committed = false

# --- what is ahead ----------------------------------------------------------

static func reach(basis: Basis,size: Vector3,axis: Vector3) -> float:
	return (absf(axis.dot(basis.x))*size.x+absf(axis.dot(basis.z))*size.z)/2

# Free road between the vehicle's front and a body ahead, for a given distance
# from the middle of the lane. INF when the body is behind, too far or aside.
func clearance(npc: Body,at: Transform3D,size: Vector3,offset: float,sight := SIGHT) -> float:
	var relative := at.origin-npc.next_slot.origin
	if absf(relative.x)>sight or absf(relative.z)>sight or absf(relative.y)>9:
		return INF
	var forward := -relative.dot(npc.next_slot.basis.z)
	if forward<-1 or forward>sight:
		return INF
	var target := Vector2(at.origin.x,at.origin.z)
	for turn in 3:
		trace(npc,maxf(0,forward))
		var error := (target-spot).dot(course)
		if absf(error)<0.5:
			break
		forward += error
	if forward<0 or forward>sight:
		return INF
	var ahead := Vector3(course.x,0,course.y)
	var side := Vector3(-course.y,0,course.x)
	if absf((target-spot).dot(Vector2(side.x,side.z))-offset)>reach(at.basis,size,side)+npc.size.x/2+0.3:
		return INF
	if absf(at.origin.y-(Soil.height(spot) if is_nan(rise) else rise))>STOREY:
		return INF
	return maxf(0,forward-reach(at.basis,size,ahead)-npc.size.z/2)

static func aside(npc: Body) -> float:
	return npc.way.lanes[npc.lane]+npc.offset

# Two vehicles of the same street that cannot be side by side.
static func same_lane(a: Body,b: Body) -> bool:
	# Halfway through a change of lane they stand askew.
	var askew := (absf(a.yaw)*a.size.z+absf(b.yaw)*b.size.z)/2
	return a.lane==b.lane or absf(aside(a)-aside(b))<(a.size.x+b.size.x)/2+0.35+askew

# Free metres to whoever drives ahead, and who that is.
var leader: Body
func lead(npc: Body) -> float:
	leader = null
	var best := INF
	var rest := 0.0
	var turn: Streets.Turn = npc.turn
	if not turn:
		for o: Body in npc.way.cars:
			if o==npc or o.turn or o.distance<npc.distance or o.distance==npc.distance and o.get_index()<npc.get_index():
				continue
			var gap := o.distance-npc.distance-(npc.size.z+o.size.z)/2
			if gap<best and same_lane(npc,o):
				best = gap
				leader = o
		if leader:
			return best
		rest = npc.way.length-npc.distance
		if rest>SIGHT or not npc.plan:
			return INF
		turn = npc.plan
	var mine := -rest if not npc.turn else npc.distance
	for t: Streets.Turn in streets.ways_out(turn.from,turn.lane):
		for o: Body in t.cars:
			if o==npc or o.distance<=mine or t!=turn and o.distance-longer(o)>streets.clash(t,turn):
				continue
			var gap := o.distance-mine-(npc.size.z+o.size.z)/2
			if gap<best:
				best = gap
				leader = o
	rest = turn.length-mine
	if leader or rest>SIGHT:
		return best
	for o: Body in turn.to.cars:
		if o==npc or o.turn:
			continue
		var gap := rest+o.distance-(npc.size.z+o.size.z)/2
		if gap<best and (o.lane==turn.into or absf(aside(o)-turn.to.lanes[turn.into])<(npc.size.x+o.size.x)/2+0.35):
			best = gap
			leader = o
	return best

# --- junctions --------------------------------------------------------------

# How far a vehicle has gone along a turn: negative before it, more than its
# length after it.
static func progress(npc: Body,turn: Streets.Turn) -> float:
	if npc.turn==turn:
		return npc.distance
	if npc.turn or not npc.way:
		return INF
	if npc.way==turn.to and npc.plan!=turn:
		return turn.length+npc.distance
	if npc.way==turn.from:
		return npc.distance-turn.from.length
	return INF

static func longer(npc: Body) -> float:
	return maxf(0,npc.size.z-Streets.BODY)/2

func choose(npc: Body,but: Streets.Turn = null) -> void:
	var options := streets.ways_out(npc.way,npc.lane)
	var total := 0.0
	var weights := []
	var long := npc.size.z
	var goal := nearest(npc)
	for t: Streets.Turn in options:
		# As many go into each street as it is meant to have.
		var weight := t.to.share*t.to.lanes.size()*(2.4 if absf(t.angle)<0.6 else 1.0)
		# Buses keep to the wide streets.
		if npc.kind==Body.Kind.BUS and t.to.half<BROAD:
			weight *= 0.02
		# And nobody long goes where it does not fit.
		if long>=Streets.LONG:
			weight *= (1.0 if streets.wide_enough(t,long) else 0.0001)*(1.0 if streets.leads_on(t.to,t.into,long) else 0.0001)
		if goal!=Vector2.INF:
			var there := goal-t.to.points[0]
			if there.length_squared()>10000 and there.dot(t.to.heading(0))>0:
				weight *= 3
		if t==but or not open_road(npc,t):
			weight *= 0.05
		weights.append(weight)
		total += weight
	var pick := random.randf()*total
	for i in options.size():
		pick -= weights[i]
		if pick<=0 or i==options.size()-1:
			npc.plan = options[i]
			return

# The player that a vehicle is closest to.
func nearest(npc: Body) -> Vector2:
	if focus==Vector2.INF or Tiers.players.size()<2:
		return focus
	var here := Vector2(npc.position.x,npc.position.z)
	var best := focus
	for p in Tiers.players:
		if p.distance_squared_to(here)<best.distance_squared_to(here):
			best = p
	return best

# Half of the narrowest street where a bus goes by choice.
const BROAD := 5.5

# Some place left in the lane a turn leads to.
static func open_road(npc: Body,t: Streets.Turn) -> bool:
	var taken := npc.size.z+GAP
	for o: Body in t.to.cars:
		if o.lane==t.into:
			taken += o.size.z+GAP
	return taken<t.to.length

# Space for the whole vehicle on the other side: nobody stops in a junction.
func room_beyond(npc: Body,turn: Streets.Turn) -> bool:
	var free := turn.to.length
	var alone := true
	for o: Body in turn.to.cars:
		if not o.turn and (o.lane==turn.into or absf(aside(o)-turn.to.lanes[turn.into])<2.2):
			free = minf(free,o.distance-o.size.z/2+(o.cruise-3 if o.cruise>4 else 0.0))
			alone = false
	var inside: Array = streets.knots[turn.from.end].inside
	for o: Body in inside:
		var t: Streets.Turn = o.pass_through if o.pass_through and o.pass_through.from.end==turn.from.end else o.plan
		if o!=npc and t and t.to==turn.to and t.into==turn.into and progress(o,t)<t.length:
			free -= o.size.z+GAP
			alone = false
	return alone or free>=npc.size.z+GAP

static func rank(npc: Body,turn: Streets.Turn) -> float:
	return (0.0 if turn.from.light>=0 else turn.from.half)+(2.0 if absf(turn.angle)<0.6 else (1.0 if turn.angle>0 else 0.0))+npc.waited*0.7

func may_enter(npc: Body,turn: Streets.Turn) -> bool:
	if turn.from.light>=0 and lights and lights.look(turn.from.light)!=Signals.Light.GREEN:
		return false
	if not room_beyond(npc,turn):
		return false
	var knot := streets.knots[turn.from.end]
	for o: Body in knot.inside:
		if o==npc:
			continue
		var t: Streets.Turn = o.pass_through if o.pass_through and o.pass_through.from.end==knot.id else o.plan
		if not t or t.from==turn.from and t.lane==turn.lane:
			continue
		var last := streets.clash(t,turn)
		if t.from==turn.from and maxf(npc.size.z,o.size.z)>=Streets.LONG and maxf(absf(t.angle),absf(turn.angle))>0.4:
			# Nobody turns a corner side by side with a truck.
			last = t.length
		if last>0 and progress(o,t)-longer(o)<last:
			return false
	# Whoever comes from a wider street goes first, until somebody runs out of
	# patience: from then on it is whoever has been waiting longest.
	for w in knot.ways:
		if w==turn.from or w.light>=0 and lights and lights.look(w.light)!=Signals.Light.GREEN:
			continue
		for o: Body in w.cars:
			if o.turn or o.committed or not o.plan:
				continue
			if w.length-o.distance-o.size.z/2>o.cruise*2.2+3 or streets.clash(o.plan,turn)==0:
				continue
			if maxf(o.waited,npc.waited)>PATIENCE:
				if o.waited>npc.waited and room_beyond(o,o.plan):
					return false
				continue
			if o.cruise<0.5 and o.waited>3 and npc.waited>1:
				continue
			var a := rank(o,o.plan)
			var b := rank(npc,turn)
			if a>b or a==b and o.get_index()<npc.get_index():
				return false
	return true

# --- decisions --------------------------------------------------------------

func advance(dt: float,signals: Signals,hazards: Array = []) -> void:
	tick += 1
	lights = signals
	due.clear()
	for npc in cars:
		# In the distance they take turns, and then go as far as everybody else.
		if (tick+npc.id)%Tiers.MOVES[npc.tier]>0:
			continue
		due.append(npc)
		if (tick+npc.id)%(THINK*Tiers.THINKS[npc.tier])==0 or npc.room==INF:
			npc.tier = level(npc)
			think(npc,hazards)
	for npc in due:
		var steps := tick-npc.done
		npc.done = tick
		npc.lapse = dt*steps
		if npc.roll(npc.lapse):
			cross(npc)

# Steps between decisions: whoever is far from the player takes fewer.
func rhythm(npc: Body) -> int:
	return THINK*Tiers.THINKS[npc.tier]

func level(npc: Body) -> int:
	return Tiers.FULL if focus==Vector2.INF else Tiers.level(Vector2(npc.position.x,npc.position.z))

func gap_to_stop(npc: Body) -> float:
	return INF if npc.turn else npc.way.length-npc.distance-npc.size.z/2

# Metres left before a driver must start merging back, with time to straighten
# the vehicle before the front reaches the junction.
func merge_room(npc: Body,offset: float) -> float:
	return gap_to_stop(npc)-absf(offset)/Body.SHIFT-3.0

# Decide how far and how fast the vehicle may go until the next decision.
func think(npc: Body,hazards: Array) -> void:
	if not npc.turn and not npc.plan:
		choose(npc)
	var gap := lead(npc)
	var limit := maxf(0,gap-GAP)
	var speed := minf(FASTEST,npc.way.pace*npc.temper)
	var stop := gap_to_stop(npc)
	if npc.plan and not npc.turn and npc.plan.to.pace<speed and stop<30:
		# Where people walk among the cars nobody arrives in a hurry.
		speed = minf(speed,sqrt(pow(npc.plan.to.pace*npc.temper,2)+5*maxf(0,stop)))
	if npc.turn:
		speed = minf(speed,npc.turn.cap(npc.distance+npc.cruise*0.2))
	elif npc.plan:
		speed = minf(speed,sqrt(pow(npc.plan.cap(0),2)+5*maxf(0,stop)))
	var blocked := INF
	var pass_end := 0.0
	for hazard: Hazard in hazards:
		if hazard.body==npc:
			continue
		var free := clearance(npc,hazard.frame,hazard.size,npc.offset)
		if npc.target_offset!=npc.offset:
			free = minf(free,clearance(npc,hazard.frame,hazard.size,npc.target_offset))
		if free==INF:
			continue
		if not hazard.body:
			limit = minf(limit,maxf(0,free-1.0))
			speed = minf(speed,sqrt(9*maxf(0,free-2.5)))
			continue
		var pace := maxf(0,-hazard.velocity.dot(npc.next_slot.basis.z))
		if pace<2:
			blocked = minf(blocked,free)
			if free<ROOM:
				pass_end = maxf(pass_end,free+npc.size.z+2*reach(hazard.frame.basis,hazard.size,npc.next_slot.basis.z)+1)
		var margin := 0.8 if npc.detour>0 else (GAP if pace>=2 else 6.0)
		speed = minf(speed,pace+sqrt(8*maxf(0,free-margin)))
	# Somebody from the other direction is using this side to pass an obstacle.
	if npc.way.twin and not npc.turn:
		for o: Body in npc.way.twin.cars:
			if o.offset<-0.6 and not o.turn:
				var free := clearance(npc,o.next_slot,o.size,npc.offset,30)
				if free<INF:
					speed = minf(speed,sqrt(8*maxf(0,free-7)))
	if npc.target_offset!=0:
		# Never carry an offset into a corner or onto a narrower street. If the
		# lane is still occupied, brake while there is room left to rejoin it.
		var spare := merge_room(npc,npc.target_offset)
		if (npc.detour<=0 or spare<ROOM) and fits(npc,0,hazards):
			npc.target_offset = 0
		else:
			limit = minf(limit,maxf(0,spare))
	if not npc.turn and npc.target_offset==0:
		limit = minf(limit,at_the_line(npc,maxf(0,stop),blocked))
	npc.room = limit
	npc.target_speed = speed
	if npc.detour<=0 and blocked<ROOM and tick>=npc.stuck:
		if dodge(npc,hazards,pass_end):
			detours += 1
			return
		# No way around it for now: another look in a while.
		npc.stuck = tick+THINK*4
	if npc.turn or npc.committed or npc.detour>0 or npc.offset!=0 or npc.way.lanes.size()<2 or npc.cruise<5:
		return
	# Now and then, or behind somebody slow, another lane.
	var slow := leader and gap<14 and leader.cruise<npc.cruise-1
	var long := npc.size.z
	if random.randf()<(0.2 if slow or not streets.leads_on(npc.way,npc.lane,long) else 0.012):
		var other := npc.lane+(1 if random.randf()<0.5 else -1)
		if other>=0 and other<npc.way.lanes.size() and npc.distance>12 and stop>28 and streets.leads_on(npc.way,other,long) and fits(npc,npc.way.lanes[other]-npc.way.lanes[npc.lane],hazards):
			change(npc,other)
			changes += 1

# Metres that may be driven before the line of the next junction, or INF with
# leave to go through it.
func at_the_line(npc: Body,stop: float,blocked: float) -> float:
	var braking := npc.cruise*npc.cruise/8+npc.cruise*0.15+1
	var knot := streets.knots[npc.way.end]
	if npc.committed:
		# Leave is taken back while there is still time to stop.
		if stop<braking or room_beyond(npc,npc.plan) and (npc.way.light<0 or not lights or lights.look(npc.way.light)==Signals.Light.GREEN):
			return INF
		npc.committed = false
		knot.inside.erase(npc)
		return stop
	if stop>braking+3:
		return stop
	# A wreck or a stopped player can block the exit just like a queue. Wait on
	# this side where another turn is still an option.
	var obstructed: bool = blocked>=stop and blocked<stop+npc.plan.length+npc.size.z+GAP
	if not obstructed and may_enter(npc,npc.plan):
		npc.committed = true
		npc.waited = 0
		knot.inside.append(npc)
		return INF
	if npc.cruise<0.5:
		npc.waited += rhythm(npc)/60.0
		# Whoever cannot go anywhere tries another way out.
		if random.randf()<0.1 and (npc.waited>14 or npc.waited>3 and (obstructed or not room_beyond(npc,npc.plan))):
			choose(npc,npc.plan)
	return stop

func change(npc: Body,lane: int) -> void:
	npc.offset += npc.way.lanes[npc.lane]-npc.way.lanes[lane]
	npc.lane = lane
	npc.target_offset = 0
	npc.plan = null
	choose(npc)

# Is there space beside, ahead and behind to drive that far from the lane?
func fits(npc: Body,offset: float,hazards: Array) -> bool:
	var way: Streets.Way = npc.way
	if npc.turn:
		return false
	var y := way.lanes[npc.lane]+offset
	var half := npc.size.x/2+Body.KERB
	if y-half<way.left or y+half>way.right:
		return false
	for o: Body in way.cars:
		if o==npc or o.turn:
			continue
		if absf(o.distance-npc.distance)<8+(npc.size.z+o.size.z)/2 and absf(aside(o)-y)<(npc.size.x+o.size.x)/2+0.4:
			return false
		if o.lane!=npc.lane and absf(o.distance-npc.distance)<8+(npc.size.z+o.size.z)/2 and absf(way.lanes[o.lane]-y)<(npc.size.x+o.size.x)/2+0.4:
			return false
	for o: Body in way.parked:
		if absf(o.distance-npc.distance-6)<14+(npc.size.z+o.size.z)/2 and absf(way.bay-y)<(npc.size.x+o.size.x)/2+0.3:
			return false
	if way.twin and y-npc.size.x/2<0.1:
		for o: Body in way.twin.cars:
			var ahead := way.length-o.distance-npc.distance
			if ahead>-8 and ahead<42 and not o.turn:
				return false
		if way.length-npc.distance<16:
			return false
	for hazard: Hazard in hazards:
		if hazard.body==npc:
			continue
		var local := npc.next_slot.affine_inverse()*hazard.frame.origin
		if absf(local.y)>STOREY:
			continue
		var span := (npc.size.z+hazard.size.z)/2
		if absf(local.z)<span+(5.0 if offset==0 else 0.5) and absf(local.x+npc.offset-offset)<(npc.size.x+hazard.size.x)/2+(0.6 if offset==0 else 0.3) and local.z<span:
			return false
		if hazard.velocity.length_squared()<9 and clearance(npc,hazard.frame,hazard.size,offset)<ROOM+1:
			return false
	return true

# Around something that stands in the lane: by another lane when there is one,
# otherwise as close to it as the asphalt allows.
func dodge(npc: Body,hazards: Array,pass_end: float) -> bool:
	# At a junction follow the reserved turn and wait behind an obstruction.
	if npc.turn or npc.committed or npc.pass_through or npc.offset!=0 or npc.target_offset!=0:
		return false
	var way: Streets.Way = npc.way
	for other: int in [npc.lane-1,npc.lane+1]:
		if other<0 or other>=way.lanes.size() or not streets.leads_on(way,other,npc.size.z):
			continue
		var shift := way.lanes[other]-way.lanes[npc.lane]
		if merge_room(npc,shift)>=0 and fits(npc,shift,hazards):
			change(npc,other)
			npc.detour = 4
			return true
	for offset: float in [0.8,-0.8,1.5,-1.5,2.2,-2.2,3.0,-3.0,3.8,-3.8,4.6,-4.6]:
		if merge_room(npc,offset)>=pass_end and fits(npc,offset,hazards):
			npc.target_offset = offset
			npc.detour = 4
			return true
	return false

# The end of a stretch: a junction begins, its last metres are left behind, or the
# next street begins.
func cross(npc: Body) -> void:
	if not npc.turn:
		if npc.pass_through and npc.distance-npc.size.z/2>0.5:
			streets.knots[npc.pass_through.from.end].inside.erase(npc)
			npc.pass_through = null
		if npc.distance>=npc.way.length and npc.committed:
			npc.distance -= npc.way.length
			npc.way.cars.erase(npc)
			npc.turn = npc.plan
			npc.pass_through = npc.plan
			npc.plan = null
			npc.committed = false
			npc.turn.cars.append(npc)
	elif npc.distance>=npc.turn.length:
		npc.distance -= npc.turn.length
		npc.turn.cars.erase(npc)
		npc.way = npc.turn.to
		npc.lane = npc.turn.into
		npc.turn = null
		npc.way.cars.append(npc)
		npc.room = minf(npc.room,npc.way.length)
