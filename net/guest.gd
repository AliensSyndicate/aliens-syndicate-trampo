extends "../world/traffic.gd"
# The traffic of a phone in a match on the network. The server decides; here each
# vehicle goes on along its lane by itself between two news, so that it is always where
# it is now and not where it was. What the player hits flies at once, and then follows
# what the server says of it.
const Wire = preload("wire.gd")
# Milliseconds without news after which a vehicle is gone, and during which a blow of
# this player stands though the server has not said anything of it yet.
const SILENCE := 1400
const CLAIM := 800
# And during which something that only this phone saw break stays broken.
const DOUBT := 2000.0
# Farther than this from where it should be, it is put there at once.
const LEAP := 9.0
# Metres from the car within which vehicles move at each step, since they may be hit. The
# others move once for each picture, which on a slow phone takes several steps.
const NEAR := 30.0
var net: Node
# Number that the server gives it -> its body here.
var known: Dictionary[int,Body] = {}
# What this player has broken and the server has not confirmed yet -> since when.
var guesses: Dictionary[int,float] = {}

class Echo:
	var id: int
	var heard := 0.0
	var claimed := -100000.0
	# Seconds that it has not moved yet.
	var owed := 0.0
	# From where it should be to where it is seen: it closes little by little.
	var slip := Vector3.ZERO
	# Of a wreck: where it is now for the server, and how it moves.
	var goal := Vector3.ZERO
	var turn := Quaternion.IDENTITY
	var speed := Vector3.ZERO
	var spin := Vector3.ZERO
	var rest := false

func _ready() -> void:
	extra = 30
	dealt.connect(claim)
	super()

func reset() -> void:
	super()
	known.clear()
	guesses.clear()

# The server sends them.
func populate() -> void:
	pass

func mend() -> void:
	pass

func put_away(npc: Body) -> void:
	if npc.echo:
		known.erase(npc.echo.id)
		npc.echo = null
	super(npc)

# --- what this player does --------------------------------------------------

func claim(npc: Body,incoming: Vector3,_origin: Vector3,blow: RefCounted) -> void:
	if npc.echo and blow:
		npc.echo.claimed = net.now
		net.claim_hit(npc.echo.id,incoming,blow.way,blow.at-npc.position,blow.share)

func fallen(prop: Body,relative: Vector3) -> void:
	if ruins.standing(prop.spot.id):
		ruins.guess(prop.spot.id,prop.spot.at)
		guesses[prop.spot.id] = net.now
		net.claim_break(prop.spot.id,relative)

# --- what the server says ---------------------------------------------------

func learn(id: int,revision: int,down: bool,push: Vector3) -> void:
	if id>=streets.spots.size():
		return
	var s := streets.spots[id]
	if not ruins.merge(id,s.at,down,revision):
		return
	guesses.erase(id)
	if down and s.owner:
		if not s.owner.loose:
			push = push if push.length()>3 else Vector3(3,0,0)
			s.owner.strike(push,s.owner.position-push.normalized())
	elif s.owner:
		if s.owner.loose:
			restore(s.owner)
	else:
		scatter.mask(s,down)

func hear(b: StreamPeerBuffer,time: int) -> void:
	var ahead := clampf((net.now-time)/1000.0,0,0.5)
	while Wire.left(b)>=Wire.LANE:
		var head := b.get_u16()
		var npc := body_of(head&1023)
		if head&Wire.LOOSE:
			if Wire.left(b)<Wire.WRECK-2:
				return
			var at := Vector3(b.get_16(),b.get_16(),b.get_16())/32
			var q := Quaternion(b.get_8()/127.0,b.get_8()/127.0,b.get_8()/127.0,b.get_8()/127.0).normalized()
			var speed := Wire.take_small(b,3)
			var spin := Wire.take_small(b,10)
			if npc:
				npc.echo.heard = net.now
				wreck(npc,at,q,speed,spin,bool(head&Wire.TURNING),ahead)
			continue
		var way := b.get_u16()
		var bits := b.get_u8()
		var distance := b.get_u16()/100.0
		var offset := b.get_8()/25.0
		var cruise := b.get_u8()/20.0
		var yaw := b.get_8()/100.0
		if npc and way<streets.ways.size() and bits&15<streets.ways[way].lanes.size():
			npc.echo.heard = net.now
			on_lane(npc,streets.ways[way],bits&15,(bits>>4)-1,head,distance,offset,cruise,yaw,ahead)

func body_of(id: int) -> Body:
	if known.has(id):
		return known[id]
	if waiting.is_empty():
		return null
	var look := looks(id)
	var npc: Body = waiting.back()
	for other in waiting:
		if other.key[0]==look[0] and other.key[1]==look[1]:
			npc = other
			break
	if npc.key[0]!=look[0] or npc.key[1]!=look[1]:
		npc.become(look[0],look[1],id)
	elif npc.fleet_entry.get("seed_id",-1)!=id:
		npc.assign_fleet(id)
	waiting.erase(npc)
	npc.echo = Echo.new()
	npc.echo.id = id
	known[id] = npc
	npc.show()
	return npc

func on_lane(npc: Body,way: Streets.Way,lane: int,choice: int,head: int,distance: float,offset: float,cruise: float,yaw: float,ahead: float) -> void:
	var e: Echo = npc.echo
	if npc.loose and net.now-e.claimed<CLAIM:
		return
	var fresh := npc.way==null
	if fresh:
		npc.repair()
		flow.enter(npc,way,lane,distance)
	elif npc.way!=way:
		npc.way.cars.erase(npc)
		npc.way = way
		way.cars.append(npc)
	var ways := streets.ways_out(way,lane)
	var turn: Streets.Turn = ways[choice] if choice>=0 and choice<ways.size() else null
	npc.lane = lane
	npc.turn = turn if head&Wire.TURNING else null
	npc.plan = null if npc.turn else turn
	if npc.turn:
		npc.pass_through = npc.turn
	elif distance>npc.size.z/2+0.5:
		npc.pass_through = null
	npc.committed = bool(head&Wire.COMMITTED)
	npc.distance = distance
	npc.offset = offset
	npc.target_offset = offset
	npc.yaw = yaw
	npc.cruise = cruise
	npc.parked = cruise==0 and way.bay>0 and absf(way.lanes[lane]+offset-way.bay)<0.1
	npc.tier = flow.level(npc)
	e.owed = 0
	advance(npc,ahead)
	npc.next_slot = flow.slot(npc)
	e.slip = npc.position-npc.next_slot.origin
	if fresh or e.slip.length()>LEAP:
		e.slip = Vector3.ZERO
		npc.transform = npc.next_slot
		npc.motion = Vector3.ZERO

func advance(npc: Body,dt: float) -> void:
	npc.stride = npc.cruise*dt
	npc.distance += npc.stride
	if npc.turn:
		if npc.distance>=npc.turn.length:
			npc.distance -= npc.turn.length
			npc.way.cars.erase(npc)
			npc.way = npc.turn.to
			npc.lane = npc.turn.into
			npc.way.cars.append(npc)
			npc.turn = null
	elif npc.distance>=npc.way.length:
		if npc.plan:
			npc.distance -= npc.way.length
			npc.turn = npc.plan
			npc.pass_through = npc.plan
			npc.plan = null
		else:
			npc.distance = npc.way.length

func wreck(npc: Body,at: Vector3,q: Quaternion,speed: Vector3,spin: Vector3,rest: bool,ahead: float) -> void:
	var e: Echo = npc.echo
	e.rest = rest
	e.turn = q
	e.speed = speed
	e.spin = spin
	e.goal = at if rest else at+speed*minf(ahead,0.2)
	if npc.loose:
		return
	# Somebody else hit it.
	if npc.way==null:
		npc.repair()
		npc.transform = Transform3D(Basis(q),at)
	npc.loose = true
	broken.append(npc)
	npc.sane = npc.transform
	npc.collision_layer = 16
	npc.watch(true)
	npc.freeze = false
	npc.sleeping = false
	npc.linear_velocity = speed
	npc.angular_velocity = spin
	if speed.length()>2:
		struck.emit(npc,speed,npc.position-speed.normalized()*2)

# The server never heard of some blows, because the connection was lost: what they broke
# stands for everybody else, and so it does here.
func doubt() -> void:
	for id: int in guesses.keys():
		if net.now-guesses[id]>DOUBT:
			learn(id,ruins.entries[id].revision+1,false,Vector3.ZERO)
			guesses.erase(id)

# --- each step --------------------------------------------------------------

func live(dt: float) -> void:
	clock += dt
	breaks = 0
	moved = true
	list_wrecks()
	for npc in broken:
		if npc.lane>=0:
			flow.leave(npc)
	lights.elapsed = fposmod(net.played(),lights.PERIOD)
	lights.step(0)
	flow.tick += 1
	flow.focus = focus
	flow.due.clear()
	var online: bool = net.online()
	var here: Vector3 = driver.position
	for npc in flow.cars:
		npc.done = flow.tick
		if not online:
			npc.cruise = 0
		if npc.position.distance_squared_to(here)<NEAR*NEAR:
			go(npc,npc.echo.owed+dt)
		else:
			npc.echo.owed += dt
	look_after(dt)
	if online and turn%4==0:
		for npc: Body in known.values():
			if net.now-npc.echo.heard>SILENCE:
				put_away(npc)
	turn = (turn+1)%16
	if turn==4:
		arrange()
		if online:
			doubt()
	if listed!=Body.turnover:
		broken = broken.filter(func(npc): return npc.loose)

func go(npc: Body,dt: float) -> void:
	var e: Echo = npc.echo
	e.owed = 0
	if npc.cruise<=0 and npc.lies and npc.distance==npc.seat and npc.offset==npc.berth and e.slip.length_squared()<0.0001:
		npc.motion = Vector3.ZERO
		npc.stride = 0
		return
	advance(npc,dt)
	e.slip = e.slip.move_toward(Vector3.ZERO,maxf(e.slip.length()*4,0.5)*dt)
	var slot := flow.slot(npc)
	slot.origin += e.slip
	# Only what it really drives: being put right is no speed to hit anybody with.
	npc.motion = -slot.basis.z*npc.cruise
	npc.lapse = dt
	npc.next_slot = slot
	npc.transform = slot
	flow.due.append(npc)

# Those far away, right before the picture. Returns the ones that moved.
func catch_up() -> Array:
	var before := Time.get_ticks_usec()
	var from := flow.due.size()
	for npc in flow.cars:
		if npc.echo.owed>0:
			go(npc,npc.echo.owed)
	cost += Time.get_ticks_usec()-before
	return flow.due.slice(from)

# Not while the server still moves it.
func asleep(npc: Body) -> bool:
	return (not npc.echo or npc.echo.rest) and super(npc)

func recover(npc: Body,dt: float) -> void:
	steady(npc,dt)
	var e: Echo = npc.echo
	if npc.lane<0 or not e or net.now-e.claimed<CLAIM/2.0:
		return
	if e.rest:
		if npc.sleeping:
			return
		npc.linear_velocity = Vector3.ZERO
		npc.angular_velocity = Vector3.ZERO
		npc.transform = npc.transform.interpolate_with(Transform3D(Basis(e.turn),e.goal),1-exp(-8*dt))
		if npc.position.distance_squared_to(e.goal)<0.0004:
			npc.transform = Transform3D(Basis(e.turn),e.goal)
			npc.sleeping = true
		return
	npc.sleeping = false
	var error := e.goal-npc.position
	if error.length()>LEAP/2:
		npc.transform = Transform3D(Basis(e.turn),e.goal)
		npc.linear_velocity = e.speed
		npc.angular_velocity = e.spin
	else:
		npc.linear_velocity = npc.linear_velocity.lerp(e.speed+error*5,1-exp(-10*dt))
		npc.angular_velocity = npc.angular_velocity.lerp(e.spin,1-exp(-10*dt))
		npc.quaternion = npc.quaternion.slerp(e.turn,1-exp(-6*dt))
	e.goal += e.speed*dt
