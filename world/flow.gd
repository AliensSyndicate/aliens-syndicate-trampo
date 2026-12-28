extends RefCounted
# How vehicles drive: along the lanes of streets.gd, behind whoever is ahead,
# stopping at the lights and going through each junction only when nobody is in
# the way. Nobody here is a physics body: a crash takes a vehicle off its lane.
const Body = preload("traffic_body.gd")
const Signals = preload("signals.gd")
const Streets = preload("streets.gd")
const Soil = preload("soil.gd")
const GAP := 3.0
const TOP := 10.0
# On streets with a single lane per direction.
const CALM := 8.5
# Decisions run once every THINK physics ticks per vehicle; movement runs on all.
const THINK := 6
const SIGHT := 45.0
# Free metres a way around must offer, and how close an obstacle has to be for
# one to be looked for. The same number, or a way that does not clear it passes.
const ROOM := 31.0
# Up to here from the player every vehicle moves in every step.
const DETAIL := 70.0
# Seconds at the line before a driver stops giving way.
const PATIENCE := 10.0
var streets: Streets
# Everybody that is on a lane now.
var cars: Array[Body] = []
var changes := 0
var detours := 0
var tick := 0
var lights: Signals
var random := RandomNumberGenerator.new()
# Where the player is: drivers far away prefer the streets that lead there.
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

# Answer of trace(): place and direction of the middle of the lane.
var spot: Vector2
var course: Vector2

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
			return
		d -= turn.length
		way = turn.to
		lane = turn.into
	course = way.heading(d)
	spot = way.at(d)+Vector2(-course.y,course.x)*way.lanes[lane]
	if d>way.length:
		spot += course*(d-way.length)
	elif d<0:
		spot += course*d

# Both axles follow the lane, so long vehicles cut the corner like real ones.
func slot(npc: Body) -> Transform3D:
	if npc.lane<0:
		return npc.original
	trace(npc,npc.size.z*0.32)
	var front := spot+Vector2(-course.y,course.x)*npc.offset
	trace(npc,-npc.size.z*0.32)
	var rear := spot+Vector2(-course.y,course.x)*npc.offset
	var p := (front+rear)/2
	var u := (front-rear).normalized().rotated(npc.yaw)
	var ground := Soil.plane(p.x,p.y)
	# The ground is made of flat pieces: ride smoothly from one to the next.
	npc.tilt = Vector2(ground.y,ground.z) if npc.tilt==Vector2.INF else npc.tilt.lerp(Vector2(ground.y,ground.z),0.12)
	var x := Vector3(-u.y,npc.tilt.dot(Vector2(-u.y,u.x)),u.x).normalized()
	var z := -Vector3(u.x,npc.tilt.dot(u),u.y).normalized()
	return Transform3D(Basis(x,z.cross(x).normalized(),z),Vector3(p.x,ground.x+npc.size.y/2+0.025,p.y))

func reset() -> void:
	changes = 0
	detours = 0
	tick = 0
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
	npc.room = INF
	npc.cruise = TOP*0.7
	npc.target_speed = TOP
	npc.tilt = Vector2.INF
	npc.turn = null
	npc.plan = null
	npc.pass_through = null
	npc.committed = false
	way.cars.append(npc)
	cars.append(npc)
	npc.next_slot = slot(npc)

# Takes it out of its lane and of any junction it was going through.
func leave(npc: Body) -> void:
	if not npc.way:
		return
	cars.erase(npc)
	npc.way.cars.erase(npc)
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
	if absf(relative.x)>sight or absf(relative.z)>sight or absf(relative.y)>5:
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
	for t: Streets.Turn in options:
		var weight := t.to.half*(2.4 if absf(t.angle)<0.6 else 1.0)
		if focus!=Vector2.INF:
			var there := focus-t.to.points[0]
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
	for i in cars.size():
		var npc := cars[i]
		if (tick+i)%rhythm(npc)==0 or npc.room==INF:
			think(npc,hazards)
	for npc in cars:
		move(npc,dt)

# Steps between decisions: whoever is far from the player takes half as many.
func rhythm(npc: Body) -> int:
	return THINK if near(npc,DETAIL) else THINK*2

func near(npc: Body,reach: float) -> bool:
	return focus==Vector2.INF or absf(npc.position.x-focus.x)<reach and absf(npc.position.z-focus.y)<reach

func gap_to_stop(npc: Body) -> float:
	return INF if npc.turn else npc.way.length-npc.distance-npc.size.z/2

# Decide how far and how fast the vehicle may go until the next decision.
func think(npc: Body,hazards: Array) -> void:
	if not npc.turn and not npc.plan:
		choose(npc)
	var gap := lead(npc)
	var limit := maxf(0,gap-GAP)
	var speed := TOP if npc.way.half>5 else CALM
	var stop := gap_to_stop(npc)
	if npc.turn:
		speed = minf(speed,npc.turn.cap(npc.distance+npc.cruise*0.2))
	elif npc.plan:
		speed = minf(speed,sqrt(pow(npc.plan.cap(0),2)+5*maxf(0,stop)))
	var blocked := INF
	for hazard: Hazard in hazards:
		if hazard.body==npc:
			continue
		var free := clearance(npc,hazard.frame,hazard.size,npc.offset)
		if npc.target_offset!=npc.offset:
			free = minf(free,clearance(npc,hazard.frame,hazard.size,npc.target_offset))
		if free==INF:
			continue
		if not hazard.body:
			speed = minf(speed,sqrt(9*maxf(0,free-2.5)))
			continue
		var pace := maxf(0,-hazard.velocity.dot(npc.next_slot.basis.z))
		if pace<2:
			blocked = minf(blocked,free)
		var margin := 0.8 if npc.detour>0 else (GAP if pace>=2 else 6.0)
		speed = minf(speed,pace+sqrt(8*maxf(0,free-margin)))
	# Somebody from the other direction is using this side to pass an obstacle.
	if npc.way.twin and not npc.turn:
		for o: Body in npc.way.twin.cars:
			if o.offset<-0.6 and not o.turn:
				var free := clearance(npc,o.next_slot,o.size,npc.offset,30)
				if free<INF:
					speed = minf(speed,sqrt(8*maxf(0,free-7)))
	if not npc.turn:
		limit = minf(limit,at_the_line(npc,maxf(0,stop)))
	npc.room = limit
	npc.target_speed = speed
	if npc.detour<=0 and blocked<ROOM:
		if dodge(npc,hazards):
			detours += 1
			return
	if npc.detour<=0 and npc.target_offset!=0 and fits(npc,0,hazards):
		npc.target_offset = 0
	if npc.turn or npc.committed or npc.detour>0 or npc.offset!=0 or npc.way.lanes.size()<2 or npc.cruise<5:
		return
	# Now and then, or behind somebody slow, another lane.
	var slow := leader and gap<14 and leader.cruise<npc.cruise-1
	if random.randf()<(0.2 if slow else 0.012):
		var other := npc.lane+(1 if random.randf()<0.5 else -1)
		if other>=0 and other<npc.way.lanes.size() and npc.distance>12 and stop>28 and fits(npc,npc.way.lanes[other]-npc.way.lanes[npc.lane],hazards):
			change(npc,other)
			changes += 1

# Metres that may be driven before the line of the next junction, or INF with
# leave to go through it.
func at_the_line(npc: Body,stop: float) -> float:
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
	if may_enter(npc,npc.plan):
		npc.committed = true
		npc.waited = 0
		knot.inside.append(npc)
		return INF
	if npc.cruise<0.5:
		npc.waited += rhythm(npc)/60.0
		# Whoever cannot go anywhere tries another way out.
		if random.randf()<0.1 and (npc.waited>14 or npc.waited>3 and not room_beyond(npc,npc.plan)):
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
		# Other lanes of a junction are never entered, only the edges of this one.
		for o: Body in streets.knots[npc.turn.from.end].inside:
			if o!=npc and o.position.distance_squared_to(npc.position)<400 and not (o.way==npc.way and o.lane==npc.lane):
				return false
	else:
		var y := way.lanes[npc.lane]+offset
		if y-npc.size.x/2<way.left-0.1 or y+npc.size.x/2>way.right+0.3:
			return false
		for o: Body in way.cars:
			if o==npc or o.turn:
				continue
			if absf(o.distance-npc.distance)<8+(npc.size.z+o.size.z)/2 and absf(aside(o)-y)<(npc.size.x+o.size.x)/2+0.4:
				return false
			if o.lane!=npc.lane and absf(o.distance-npc.distance)<8+(npc.size.z+o.size.z)/2 and absf(way.lanes[o.lane]-y)<(npc.size.x+o.size.x)/2+0.4:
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
		var span := (npc.size.z+hazard.size.z)/2
		if absf(local.z)<span+(5.0 if offset==0 else 0.5) and absf(local.x+npc.offset-offset)<(npc.size.x+hazard.size.x)/2+(0.6 if offset==0 else 0.3) and local.z<span:
			return false
		if hazard.velocity.length_squared()<9 and clearance(npc,hazard.frame,hazard.size,offset)<ROOM+1:
			return false
	return true

# Around something that stands in the lane: by another lane when there is one,
# otherwise as close to it as the asphalt allows.
func dodge(npc: Body,hazards: Array) -> bool:
	if not npc.turn and not npc.committed:
		for other in [npc.lane-1,npc.lane+1]:
			if other>=0 and other<npc.way.lanes.size() and fits(npc,npc.way.lanes[other]-npc.way.lanes[npc.lane],hazards):
				change(npc,other)
				npc.detour = 4
				return true
	for offset: float in [0.8,-0.8,1.5,-1.5,2.2,-2.2,3.0,-3.0,3.8,-3.8,4.6,-4.6]:
		if absf(offset-npc.target_offset)>0.3 and fits(npc,offset,hazards):
			npc.target_offset = offset
			npc.detour = 4
			return true
	return false

func move(npc: Body,dt: float) -> void:
	# While squeezing past the clock waits, unless it got stuck and must try again.
	npc.detour = maxf(0,npc.detour-dt) if npc.cruise>2 or npc.still>1.5 else npc.detour
	npc.still = npc.still+dt if npc.cruise<0.2 else 0.0
	var desired := minf(npc.target_speed,sqrt(8.0*npc.room))
	npc.cruise = move_toward(npc.cruise,desired,dt*(3.0 if desired>npc.cruise else (5.0 if desired>npc.cruise-2 else 9.0)))
	var travel := minf(npc.room,npc.cruise*dt)
	npc.room -= travel
	npc.distance += travel
	# Sharper steering is allowed only when squeezing past an obstacle slowly.
	var slope := lerpf(0.6,0.16,clampf((npc.cruise-3)/5,0,1)) if npc.detour>0 else 0.16
	var before := npc.offset
	npc.offset = move_toward(before,npc.target_offset,travel*slope)
	if travel>0.001:
		npc.yaw = move_toward(npc.yaw,atan2(npc.offset-before,travel),dt*1.2)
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
