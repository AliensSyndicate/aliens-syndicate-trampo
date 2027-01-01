extends Node
# A match on the network as this phone sees it. It lives beside the scenes, from the
# waiting room to the end, and brings the connection back when it is lost.
# The player drives here without waiting for anybody. The server hears of it 20 times a
# second and, when it does not believe something, says where the car is: see put_back().
signal news
# The match is over for this phone: why, as a key of the texts.
signal lost(why: String)
# Fired when the server waited 90 s with only this player connected; the phone runs locally.
signal solo(bot_names: Array)
const Wire = preload("wire.gd")
const Link = preload("link.gd")
const Match = preload("match.gd")
const Clash = preload("clash.gd")
const Grid = preload("grid.gd")
const Names = preload("names.gd")
const Desk = preload("desk.gd")
const Vehicle = preload("../world/vehicle.gd")
const Car = preload("../world/car.gd")
const Body = preload("../world/traffic_body.gd")
const Ask = Wire.Ask
const Tell = Wire.Tell
const Is = Wire.Is
const Phase = Match.Phase
enum State { JOINING, IN, BACK, OUT }
# Seconds to find the server, between two attempts to come back, and to give up.
const PATIENCE := 8.0
const AGAIN := 2.0
const GIVE_UP := 45.0
# The others are seen as they were this many milliseconds ago, between two pictures
# that have already arrived, and go straight on when the next one is late.
const BEHIND := 110.0
const BLIND := 250.0
# Farther than this nobody sees the suspension of the others work.
const FINE := 70.0

class Rival:
	var seat: int
	var car: Car
	var samples: Array[Wire.Pose] = []
	var away := false
	# When the two may push each other again.
	var rest := 0.0
	# What a blow does to it is known here a moment before the news of it arrive. Until
	# then it goes on by itself: how fast, for how many seconds, where to and how far.
	var kick := Vector3.ZERO
	var waits := 0.0
	var ahead := Vector3.ZERO
	var room := 0.0

	func fling(change: Vector3,time: float,free: float) -> void:
		kick = change
		waits = time
		room = free

	func hear(p: Wire.Pose) -> void:
		if not samples.is_empty() and p.time<=samples.back().time:
			return
		away = bool(p.flags&Is.AWAY)
		samples.append(p)
		while samples.size()>12:
			samples.pop_front()

	func show(time: float,dt: float) -> void:
		if samples.is_empty():
			car.visible = not away and car.visible
			return
		car.visible = not away
		while samples.size()>2 and samples[1].time<=time:
			samples.pop_front()
		var a := samples[0]
		var b: Wire.Pose = samples[1] if samples.size()>1 else a
		if time>=b.time:
			var late := clampf(time-b.time,0,BLIND)/1000
			car.position = b.at+b.speed*late*(1-late)
			car.rotation = Vector3(0,b.yaw,0)
			car.velocity = b.speed
			a = b
		else:
			var u := clampf((time-a.time)/maxf(1,b.time-a.time),0,1)
			car.position = a.at.lerp(b.at,u)
			car.rotation = Vector3(0,lerp_angle(a.yaw,b.yaw,u),0)
			car.velocity = a.speed.lerp(b.speed,u)
		if waits>0:
			waits -= dt
			ahead = (ahead+kick*dt).limit_length(room)
			car.velocity += kick
		elif ahead!=Vector3.ZERO:
			ahead = ahead*exp(-4*dt) if ahead.length()>0.02 else Vector3.ZERO
		car.position += ahead
		car.speed = Vector2(car.velocity.x,car.velocity.z).length()
		car.lock = b.lock
		car.pedal = bool(b.flags&Is.PEDAL)
		car.reversing = bool(b.flags&Is.REVERSING)
		car.flying = bool(b.flags&Is.FLYING)
		car.slide = 1.0 if b.flags&Is.SLIDING else 0.0
		car.boost = 1.0 if b.flags&Is.BOOST else 0.0

	# Its suspension, its wheels and its lights, once for each picture.
	func dress(dt: float) -> void:
		if car.visible:
			car.feel()
			car.settle(dt,car.lock)
			car.effects(car.pedal)

var link := Link.new()
var address := ""
var port := Wire.PORT
var state := State.JOINING
var token := ""
var seat := -1
var phase := Phase.WAITING
# Milliseconds of the server when the phase began and when it ends.
var began := 0
var until := 0
var needed := Wire.SEATS
var places := PackedInt32Array()
# For each seat [vehicle or 255, 1 when connected | 2 when ready].
var roster: Array = []
# The clock of the server, here.
var now := 0.0
var offset := 0.0
var latency := 0.0
var samples: Array = []
var next_ping := 0
var pings := 0
var waited := 0.0
var retry := 0.0
var beat := 0
var fix := 0
# What the server did not believe, for whoever counts.
var fixes := 0
# Blows with other players.
var bumps := 0
var tour: Node3D
# The jobs: see work/shift.gd.
var desk := Desk.new(self)
var rivals: Dictionary[int,Rival] = {}

func _init() -> void:
	name = "Match"
	process_mode = PROCESS_MODE_ALWAYS
	# Before anybody moves in this step.
	process_physics_priority = -10
	token = Crypto.new().generate_random_bytes(16).hex_encode()

func join(where: String) -> void:
	var parts := where.strip_edges().split(":")
	address = parts[0]
	port = int(parts[1]) if parts.size()>1 and int(parts[1])>0 else Wire.PORT
	dial()

func dial() -> void:
	var old := link
	link = Link.new()
	link.delay = old.delay
	link.shake = old.shake
	link.loss = old.loss
	link.sent = old.sent
	link.received = old.received
	old.close()
	link.came.connect(func(_id): hello())
	link.gone.connect(func(_id): hang_up())
	link.got.connect(func(_id,bytes): got(bytes))
	samples.clear()
	pings = 0
	next_ping = 0
	if link.join(address,port)!=OK:
		finish.call_deferred("net_unreachable")

func hello() -> void:
	var b := Wire.start(Ask.HELLO)
	b.put_u16(Wire.VERSION)
	b.put_utf8_string(token)
	b.put_utf8_string(Vehicle.chosen().id)
	link.send(Link.SERVER,b,true)

func hang_up() -> void:
	if state==State.IN and phase!=Phase.WAITING:
		state = State.BACK
		waited = 0
		retry = 0
		news.emit()
	elif state!=State.BACK and state!=State.OUT:
		finish("net_lost" if state==State.IN else "net_unreachable")

func finish(why: String) -> void:
	if state==State.OUT:
		return
	state = State.OUT
	link.close()
	lost.emit(why)

# The player goes away.
func quit() -> void:
	if state==State.IN:
		link.delay = 0
		link.send(Link.SERVER,Wire.start(Ask.LEAVE),true)
		link.poll()
	state = State.OUT
	link.close()
	# The city still asks things until it is gone.
	if is_instance_valid(tour) and tour.is_inside_tree():
		tour.tree_exited.connect(queue_free)
	else:
		queue_free()

# The name of whoever has one of the made-up names, or nothing.
func who(k: int) -> String:
	var name: int = roster[k][2] if k<roster.size() else 255
	return Names.ALL[name] if name<Names.ALL.size() else ""

func online() -> bool:
	return state==State.IN

func left() -> float:
	return maxf(0,(until-now)/1000)

# Seconds since the cars were put in their places. The lights follow it.
var lined_up := 0
func played() -> float:
	return maxf(0,(now-lined_up)/1000)

# Nobody drives before the start and after the end.
func stopped() -> bool:
	return phase!=Phase.RUNNING

func place() -> Transform3D:
	return Grid.place(places[seat] if seat>=0 and seat<places.size() else 0)

func _physics_process(dt: float) -> void:
	if state==State.OUT:
		return
	now += dt*1000
	var real := Time.get_ticks_msec()+offset
	now = real if absf(real-now)>250 else lerpf(now,real,0.05)
	link.poll()
	if state==State.JOINING:
		waited += dt
		if waited>PATIENCE:
			finish("net_unreachable")
		return
	if state==State.BACK:
		waited += dt
		retry += dt
		if waited>GIVE_UP:
			finish("net_lost")
		elif retry>AGAIN:
			retry = 0
			dial()
		return
	ping()

func ping() -> void:
	if Time.get_ticks_msec()<next_ping:
		return
	pings += 1
	next_ping = Time.get_ticks_msec()+(100 if pings<8 else 700)
	var b := Wire.start(Ask.PING)
	b.put_u32(Time.get_ticks_msec())
	link.send(Link.SERVER,b,false)

# The quickest of the last answers is the one that says best what time it is there.
func pong(b: StreamPeerBuffer) -> void:
	var local := Time.get_ticks_msec()
	var trip := local-b.get_u32()
	samples.append([trip,b.get_u32()+trip/2.0-local])
	if samples.size()>12:
		samples.pop_front()
	var best: Array = samples[0]
	for s: Array in samples:
		if s[0]<best[0]:
			best = s
	offset = best[1]
	latency = best[0]/2.0

# --- what the server says ---------------------------------------------------

func got(bytes: PackedByteArray) -> void:
	var b := Wire.open(bytes)
	match b.get_u8():
		Tell.WELCOME:
			seat = b.get_u8()
			now = b.get_u32()
			offset = now-Time.get_ticks_msec()
			var back := state==State.BACK
			state = State.IN
			fix = 0 if not back else fix
			if back and is_instance_valid(tour):
				link.send(Link.SERVER,Wire.start(Ask.READY),true)
			news.emit()
		Tell.REFUSE:
			finish(b.get_utf8_string())
		Tell.ROSTER:
			roster.clear()
			for i in Wire.SEATS:
				roster.append([b.get_u8(),b.get_u8(),b.get_u8()])
			cast()
			news.emit()
		Tell.PHASE:
			var next := b.get_u8()
			began = b.get_u32()
			until = b.get_u32()
			needed = b.get_u8()
			places.clear()
			for i in Wire.SEATS:
				places.append(b.get_u8())
			turn_to(next)
		Tell.SNAP:
			var time := b.get_u32()
			for i in b.get_u8():
				var who := b.get_u8()
				var pose := Wire.Pose.read(b)
				if rivals.has(who) and pose.time>=lined_up and pose.sound():
					rivals[who].hear(pose)
			if is_instance_valid(tour) and Wire.left(b)>0:
				tour.traffic.hear(b,time)
		Tell.FIX:
			fix = b.get_u8()
			fixes += 1
			if is_instance_valid(tour):
				tour.put_back(Wire.Pose.read(b))
		Tell.RUIN:
			if not is_instance_valid(tour):
				return
			var list := []
			for i in b.get_u16():
				list.append([b.get_u16(),b.get_16(),b.get_u8()==1])
			var push := Wire.take_small(b,3)
			for e: Array in list:
				tour.traffic.learn(e[0],e[1],e[2],push)
		Tell.BUMPED:
			var from := b.get_u8()
			var change := Wire.take(b)
			var arm := Wire.take(b)
			var closing := b.get_float()
			if rivals.has(from) and now>rivals[from].rest and is_instance_valid(tour):
				rivals[from].rest = now+Clash.APART*1000
				rivals[from].car.jolt(-change)
				tour.clash(change,tour.car.position+arm,closing,rivals[from].car)
				bumps += 1
		Tell.PONG:
			pong(b)
		Tell.JOB:
			if is_instance_valid(tour):
				desk.hear(b,tour.streets)
		Tell.MONEY:
			desk.hear_money(b)
		Tell.SOLO:
			var count := b.get_u8()
			var bot_names: Array = []
			for i in count:
				bot_names.append(b.get_utf8_string())
			state = State.OUT
			link.close()
			solo.emit(bot_names)

func turn_to(next: int) -> void:
	var fresh := next!=phase
	phase = next as Phase
	if phase==Phase.GRID and (fresh or lined_up!=began):
		lined_up = began
		fix = 0
		for r: Rival in rivals.values():
			r.samples.clear()
			r.away = false
			r.ahead = Vector3.ZERO
			r.waits = 0.0
			if r.seat<places.size():
				r.car.transform = Grid.place(places[r.seat])
				r.car.velocity = Vector3.ZERO
				r.car.reset_physics_interpolation()
				r.car.show()
		if is_instance_valid(tour):
			tour.restart()
	elif phase==Phase.LOADING and is_instance_valid(tour):
		# Another match, and the city is already here.
		landed()
	news.emit()

# --- in the city ------------------------------------------------------------

# The city of this phone is there and its car stands on the ground.
func landed() -> void:
	cast()
	link.send(Link.SERVER,Wire.start(Ask.READY),true)

# A car for each of the others.
func cast() -> void:
	if not is_instance_valid(tour):
		return
	for i in roster.size():
		var kind: int = roster[i][0]
		if i==seat or kind==255:
			if rivals.has(i):
				rivals[i].car.queue_free()
				rivals.erase(i)
			continue
		if rivals.has(i) and rivals[i].car.data.id==Vehicle.NAMES[kind]:
			continue
		if not rivals.has(i):
			rivals[i] = Rival.new()
			rivals[i].seat = i
			rivals[i].car = Car.new()
			rivals[i].car.collision_layer = 0
			rivals[i].car.collision_mask = 0
			rivals[i].car.hide()
			tour.add_child(rivals[i].car)
		rivals[i].car.take(Vehicle.open(Vehicle.NAMES[kind]))

# Called by the city, after its own car has moved: that is where it is now.
func step(dt: float) -> void:
	beat += 1
	if beat%3==0 and phase==Phase.RUNNING and online():
		var b := Wire.start(Ask.STATE)
		b.put_u8(fix%256)
		Wire.Pose.of(tour.car,int(now)).write(b)
		link.send(Link.SERVER,b,false)
	for r: Rival in rivals.values():
		r.show(now-BEHIND,dt)
		if r.car.visible and phase==Phase.RUNNING:
			rub(r,dt)

# Right before a picture: seconds since the last one.
func dress(dt: float) -> void:
	for r: Rival in rivals.values():
		if r.car.position.distance_to(tour.car.position)<FINE:
			r.dress(minf(dt,0.05))

func cars() -> Array:
	return rivals.values().filter(func(r): return r.car.visible).map(func(r): return r.car)

# Two players: they throw each other by the same rule, and never act as a wall.
func rub(r: Rival,_dt: float) -> void:
	var car: Car = tour.car
	var gap := r.car.position-car.position
	var out := Vector3.ZERO
	if gap.length_squared()<64 and absf(gap.y)<1.6:
		out = overlap(car.transform,car.size,r.car.transform,r.car.size)
	if out==Vector3.ZERO:
		return
	var closing_speed := car.velocity-r.car.velocity
	if now>r.rest:
		var blow := Body.Blow.between(car.transform,car.size,r.car.transform,r.car.size,closing_speed)
		var closing := closing_speed.dot(blow.way) if blow else 0.0
		if closing>Clash.TOUCH:
			r.rest = now+Clash.APART*1000
			bumps += 1
			var b := Wire.start(Ask.BUMP)
			b.put_u8(r.seat)
			Wire.put(b,blow.way*closing)
			Wire.put(b,blow.at-r.car.position)
			link.send(Link.SERVER,b,true)
			var share := Clash.brought(blow.way,car.velocity,r.car.velocity)
			var gives := blow.way*Clash.change(closing,r.car.mass,car.mass,1-share)
			tour.clash(-blow.way*Clash.change(closing,car.mass,r.car.mass,share),blow.at,closing,r.car)
			r.car.jolt(gives)
			r.fling(gives,(BEHIND+2*latency)/1000+0.05,clear(r.car,gives))
	# Resolve contact even when both drivers keep accelerating. Slide only as
	# far as the local hull can actually go and leave the server pose intact.
	var way := out.normalized()
	var apart := (car.velocity-r.car.velocity).dot(way)
	if apart<0.0:
		tour.push(-way*apart)
	car.move_and_collide(out)

# How far a car may slide that way before it meets a wall, up to 5 m.
func clear(car: Car,way: Vector3) -> float:
	if way.length()<0.5:
		return 0
	var from := car.position+Vector3.UP*0.8
	var to := way.normalized()*(5+car.size.z/2)
	var wall := car.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,from+to,1))
	return maxf(0,from.distance_to(wall.position)-car.size.z/2) if wall else 5.0

# The shortest way for the first box out of the second, seen from above, or zero.
static func overlap(a: Transform3D,box_a: Vector3,b: Transform3D,box_b: Vector3) -> Vector3:
	var gap := a.origin-b.origin
	var best := Vector3.ZERO
	var least := INF
	for frame: Basis in [a.basis,b.basis]:
		for i: int in [0,2]:
			var to := Vector3(frame[i].x,0,frame[i].z).normalized()
			if gap.dot(to)<0:
				to = -to
			var common := Body.Blow.half(a.basis,box_a,to)+Body.Blow.half(b.basis,box_b,to)-gap.dot(to)
			if common<=0:
				return Vector3.ZERO
			if common<least:
				least = common
				best = to*common
	return best

# --- what this phone claims -------------------------------------------------

func claim_hit(id: int,incoming: Vector3,way: Vector3,arm: Vector3,share: float) -> void:
	var b := Wire.start(Ask.HIT)
	b.put_u16(id)
	Wire.put(b,incoming)
	Wire.put(b,way)
	Wire.put(b,arm)
	b.put_float(share)
	link.send(Link.SERVER,b,true)

func claim_break(id: int,incoming: Vector3) -> void:
	var b := Wire.start(Ask.BREAK)
	b.put_u16(id)
	Wire.put(b,incoming)
	link.send(Link.SERVER,b,true)
