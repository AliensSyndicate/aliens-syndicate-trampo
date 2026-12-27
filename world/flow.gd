extends RefCounted
const Body = preload("traffic_body.gd")
const Signals = preload("signals.gd")
const STOP := 13.0
const GAP := 3.0
const STEPS := [1,-1,1,-1]
const INNER := 2.0
const OUTER := 5.7
const TOP := 10.0
# Decisions run once every THINK physics ticks per vehicle; movement runs on all.
const THINK := 6
const SIGHT := 45.0
var routes: Array[Curve3D] = []
var lengths: Array[float] = []
var groups: Array = [[],[],[],[]]
var centers: Array[float] = []
var changes := 0
var detours := 0
var tick := 0

# Something outside the lane order that drivers must see: the player or a wreck.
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

func _init() -> void:
	for i in 4:
		var path := preload("circuit.gd").route(i)
		routes.append(path)
		lengths.append(path.get_baked_length())
		centers.append(path.get_closest_offset(Vector3.ZERO))

# Centre line position and heading at a distance along a route.
func lane_frame(lane: int,distance: float) -> Transform3D:
	var p := routes[lane].sample_baked(fposmod(distance,lengths[lane]))
	var q := routes[lane].sample_baked(fposmod(distance+STEPS[lane]*0.5,lengths[lane]))
	return Transform3D(Basis.looking_at(q-p),p)

func slot(npc: Body) -> Transform3D:
	if npc.lane<0:
		return npc.original
	var at := lane_frame(npc.lane,npc.distance)
	at.origin += at.basis.x*npc.offset+Vector3.UP*(npc.size.y/2+0.025)
	if npc.yaw!=0:
		at.basis = at.basis.rotated(Vector3.UP,-npc.yaw)
	return at

func gap_to_stop(npc: Body) -> float:
	var lane := npc.lane
	return fposmod((centers[lane]-npc.distance)*STEPS[lane],lengths[lane])-STOP-npc.size.z/2

func reset() -> void:
	changes = 0
	detours = 0
	tick = 0
	for group in groups:
		for npc: Body in group:
			npc.distance = npc.baseline
			npc.cruise = TOP
			npc.committed = false
			npc.yaw = 0
			npc.detour = 0
			npc.room = INF
			npc.target_speed = TOP
			npc.next_slot = slot(npc)
			npc.offset = preferred(npc)
			npc.target_offset = npc.offset
			npc.next_slot = slot(npc)

func on_avenue(npc: Body) -> bool:
	var p := npc.next_slot.origin
	return npc.lane<2 and absf(p.x)<9 and absf(p.z)<80

func preferred(npc: Body) -> float:
	# Separate turning traffic at the two side streets and the outer bends.
	var p := routes[npc.lane].sample_baked(npc.distance)
	if npc.lane>=2:
		return OUTER if absf(p.z)<55 else INNER
	if absf(p.x)>65:
		return INNER if absf(p.z)<55 else OUTER
	if absf(p.x)<1 and absf(p.z)<80:
		return npc.preferred_lane
	return OUTER

static func reach(basis: Basis,size: Vector3,axis: Vector3) -> float:
	return (absf(axis.dot(basis.x))*size.x+absf(axis.dot(basis.z))*size.z)/2

# Free road between the vehicle's front and a body ahead, for a given lane
# offset. INF when the body is behind, too far or outside that strip.
func clearance(npc: Body,at: Transform3D,size: Vector3,offset: float,sight := SIGHT) -> float:
	var relative := at.origin-npc.next_slot.origin
	if absf(relative.x)>sight or absf(relative.z)>sight:
		return INF
	var forward := -relative.dot(npc.next_slot.basis.z)
	if forward<0 or forward>sight:
		return INF
	var line := lane_frame(npc.lane,npc.distance+STEPS[npc.lane]*forward)
	var error := -(at.origin-line.origin).dot(line.basis.z)
	if absf(error)>0.5:
		forward += error
		line = lane_frame(npc.lane,npc.distance+STEPS[npc.lane]*forward)
	var side := (at.origin-line.origin).dot(line.basis.x)
	if absf(side-offset)>reach(at.basis,size,line.basis.x)+npc.size.x/2+0.3:
		return INF
	return maxf(0,forward-reach(at.basis,size,line.basis.z)-npc.size.z/2)

func clear_to_change(npc: Body,offset: float,hazards: Array) -> bool:
	var length := lengths[npc.lane]
	for other: Body in groups[npc.lane]:
		if other==npc:
			continue
		var separation := absf(wrapf(other.distance-npc.distance,-length/2,length/2))
		if separation<10+(npc.size.z+other.size.z)/2 and (absf(other.offset-offset)<3 or absf(other.target_offset-offset)<3):
			return false
	for hazard: Hazard in hazards:
		if hazard.body==npc:
			continue
		var local := npc.next_slot.affine_inverse()*hazard.frame.origin
		var span := (npc.size.z+hazard.size.z)/2
		if absf(local.z)<span+5 and absf(local.x+npc.offset-offset)<(npc.size.x+hazard.size.x)/2+0.6:
			return false
		if hazard.velocity.length_squared()<9 and clearance(npc,hazard.frame,hazard.size,offset)<SIGHT:
			return false
	return true

func advance(dt: float,lights: Signals,hazards: Array = []) -> void:
	tick += 1
	for lane in 4:
		var group: Array = groups[lane]
		for i in group.size():
			var npc: Body = group[i]
			if (tick+i)%THINK==0 or npc.room==INF:
				think(npc,group[posmod(i+STEPS[lane],group.size())],lights.states[0 if lane<2 else 1],hazards)
			move(npc,dt)

# Decide how far and how fast the vehicle may go until the next decision.
func think(npc: Body,ahead: Body,light: int,hazards: Array) -> void:
	var direction: int = STEPS[npc.lane]
	var gap := fposmod((ahead.distance-npc.distance)*direction,lengths[npc.lane])-(npc.size.z+ahead.size.z)/2
	var limit := maxf(0,gap-GAP)
	var stop := gap_to_stop(npc)
	var braking := npc.cruise*npc.cruise/10
	var blocked := INF
	var speed := TOP
	if not npc.loose:
		for hazard: Hazard in hazards:
			if hazard.body==npc:
				continue
			var free := clearance(npc,hazard.frame,hazard.size,npc.offset)
			if npc.target_offset!=npc.offset:
				free = minf(free,clearance(npc,hazard.frame,hazard.size,npc.target_offset))
			if free==INF:
				continue
			var pace := maxf(0,-hazard.velocity.dot(npc.next_slot.basis.z))
			if pace<2:
				blocked = minf(blocked,free)
			var margin := 0.8 if npc.detour>0 else (GAP if pace>=2 else 6.0)
			speed = minf(speed,pace+sqrt(8*maxf(0,free-margin)))
		speed = minf(speed,crossing_speed(npc))
	# Rounding can leave a waiting car a hair past the line: it is still waiting.
	if stop>-0.5 and npc.cruise<0.5:
		stop = maxf(0,stop)
	if stop<0 or light==Signals.Light.GREEN:
		npc.committed = false
	elif light==Signals.Light.AMBER and npc.cruise>8 and stop<braking:
		npc.committed = true
	if stop>=0 and not npc.committed:
		# Never enter the junction without space to leave it.
		var exit := stop+2*STOP+npc.size.z
		var full := stop>=braking and ((ahead.cruise<2 and gap-GAP<exit) or blocked-6<exit)
		if light!=Signals.Light.GREEN or full:
			limit = minf(limit,stop)
	if npc.lane<2:
		limit = minf(limit,merge_distance(npc))
	npc.room = limit
	npc.target_speed = speed
	if npc.detour<=0 and blocked<40 and on_avenue(npc):
		var other := OUTER if npc.target_offset<4 else INNER
		if clear_to_change(npc,other,hazards):
			npc.target_offset = other
			npc.detour = 4
			detours += 1
			return
	var target := preferred(npc)
	if npc.detour<=0 and target!=npc.target_offset and npc.cruise>6 and clear_to_change(npc,target,hazards):
		npc.target_offset = target
		changes += 1

func move(npc: Body,dt: float) -> void:
	npc.detour = maxf(0,npc.detour-dt) if npc.cruise>2 else npc.detour
	var desired := minf(npc.target_speed,sqrt(8.0*npc.room))
	npc.cruise = move_toward(npc.cruise,desired,dt*(3.0 if desired>npc.cruise else (5.0 if desired>npc.cruise-2 else 9.0)))
	var travel := minf(npc.room,npc.cruise*dt)
	npc.room -= travel
	npc.distance = fposmod(npc.distance+STEPS[npc.lane]*travel,lengths[npc.lane])
	# Sharper steering is allowed only when squeezing past an obstacle slowly.
	var slope := lerpf(0.6,0.16,clampf((npc.cruise-3)/5,0,1)) if npc.detour>0 else 0.16
	var before := npc.offset
	npc.offset = move_toward(before,npc.target_offset,travel*slope)
	if travel>0.001:
		npc.yaw = move_toward(npc.yaw,atan2(npc.offset-before,travel),dt*1.2)

# Emergency reaction to vehicles of other routes that are already in the way.
# Routes 0/1 only ever meet routes 2/3: at the junction and on the outer streets.
func crossing_speed(npc: Body) -> float:
	var here := npc.next_slot.origin
	if npc.lane<2 and absf(here.x)<9 and absf(here.z)>32 and absf(here.z)<96:
		return TOP
	var speed := TOP
	for lane in ([2,3] if npc.lane<2 else [0,1]):
		for other: Body in groups[lane]:
			var there := other.next_slot.origin
			if absf(there.x-here.x)>18 or absf(there.z-here.z)>18 or other.loose:
				continue
			var free := clearance(npc,other.next_slot,other.size,npc.offset,18.0)
			if free<12:
				var pace := maxf(0,-other.motion.dot(npc.next_slot.basis.z))
				speed = minf(speed,pace+sqrt(8*maxf(0,free-1.5)))
	return speed

# Reserve the weaving zone for through traffic before changing sides.
func merge_distance(npc: Body) -> float:
	var p := npc.next_slot.origin
	if absf(p.x)<70:
		return INF
	var travel := 1 if npc.lane==0 else -1
	var z := p.z*travel
	var distance := minf(-63-z if z< -63 else INF,46-z if z<46 and z>10 else INF)
	if distance>24:
		return INF
	var crossing := 3 if p.z<0 else 2
	for other: Body in groups[crossing]:
		var q := other.next_slot.origin
		if p.x*q.x<=0 or absf(q.x)<68:
			continue
		var lead := (q.z-p.z)*travel
		if lead> -26 and lead<14:
			return maxf(0,distance-1)
	return INF
