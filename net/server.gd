extends Node3D
# The dedicated server of one match after another. It owns the clock, the places at the
# start, the traffic, the wrecks and what is broken. The phones own only their driving,
# and even that is checked: see judge().
# tools/godot --headless res://net/server.tscn -- port=7777 players=10 minutes=10
const Wire = preload("wire.gd")
const Link = preload("link.gd")
const Match = preload("match.gd")
const Clash = preload("clash.gd")
const Grid = preload("grid.gd")
const Pilot = preload("pilot.gd")
const Host = preload("host.gd")
const Body = preload("../world/traffic_body.gd")
const Plan = preload("../world/city_plan.gd")
const Soil = preload("../world/soil.gd")
const Streets = preload("../world/streets.gd")
const Network = preload("../world/roads/network.gd")
const Vehicle = preload("../world/vehicle.gd")
const Car = preload("../world/car.gd")
const Walks = preload("../world/crowd/walks.gd")
const Market = preload("../work/market.gd")
const Desk = preload("desk.gd")
const Ask = Wire.Ask
const Tell = Wire.Tell
const Is = Wire.Is
const Phase = Match.Phase
# Steps between two pictures of the match: 20 of them each second.
const BEAT := 3
# Vehicles closer than this are told twice as often as they change their mind; the
# others seldom, since their lane says where they are. A wreck that lies still, or whoever
# is parked, has nothing new to say: often enough for a phone not to take it for gone.
const NEAR := 90.0
const LYING := 8
const SEEN := 235.0
const MOST := 90
# A blow is believed when it happened this close to where both are here, in metres.
const DOUBT := 5.0

# The car of a player as the server knows it. The traffic sees it as one more car.
class Seat:
	extends Node3D
	var player: Match.Player
	var data: Vehicle
	var size := Vector3.ONE
	var mass := 1000.0
	var velocity := Vector3.ZERO
	var held := false
	var eye := Camera3D.new()
	# The last one believed, and when it got here.
	var pose := Wire.Pose.new()
	var heard := 0
	# Metres that it may still go: the time that passed, at its top speed.
	var budget := 0.0
	var nitro_until := -100000
	var nitro_from := -100000
	# Corrections sent; what is older than the last of them is not listened to.
	var fix := 0
	var fixes := 0
	var reasons := {}
	# Of the first of them [why, speed, the most that was possible].
	var proof := []
	var rest := {}
	# Metres per second that another player gave it, and until when they may last.
	var flung := 0.0
	var flung_until := 0
	var bumps := 0
	var claims := 0
	# Metres per second that the phone said last.
	var tried := 0.0
	# Set for a made-up player, whom the server drives itself.
	var pilot: Pilot.Driver

	func _init(p: Match.Player) -> void:
		player = p
		data = Vehicle.open(p.vehicle)
		size = data.size
		mass = data.mass
		add_child(eye)
		# As wide as the widest phone.
		eye.fov = 80
		eye.position = Vector3(0,4.7,9)
		eye.look_at_from_position(eye.position,Vector3(0,0,-6))

	func stand(p: Wire.Pose) -> void:
		pose = p
		position = p.at
		rotation.y = p.yaw
		velocity = p.speed
		held = bool(p.flags&Is.HELD)

	func fastest(now: int) -> float:
		return data.top_speed*(Car.NITRO if now<nitro_until+1600 else 1.0)+(flung if now<flung_until else 0.0)

	func fling(speed: float,now: int) -> void:
		bumps += 1
		flung = maxf(speed,flung if now<flung_until else 0.0)
		flung_until = now+Clash.SPENT

var link := Link.new()
var course := Match.new()
var market := Market.new()
var traffic := Host.new()
var town: Node3D
var streets: Streets
var seats: Array[Seat] = []
# Milliseconds of this match server, the same for everybody.
var now := 0.0
var began := 0
var beat := 0
var playing := false
var rays := PhysicsRayQueryParameters3D.new()
var random := RandomNumberGenerator.new()
# What it costs, for whoever measures it: microseconds of all steps, of the worst one,
# and how many.
var cost := 0
var worst := 0
var steps := 0
var quiet := false

func _ready() -> void:
	var port := Wire.PORT
	course.handoff_solo = true
	for word in OS.get_cmdline_user_args():
		var pair := word.split("=")
		if pair.size()<2:
			continue
		match pair[0]:
			"port": port = int(pair[1])
			"players": course.needed = clampi(int(pair[1]),1,Wire.SEATS)
			"minutes": course.length = maxf(0.1,float(pair[1]))*60
			"fill": course.fill = clampf(float(pair[1]),0.0,Match.WAIT)
			"solo": course.handoff_solo = int(pair[1])!=0
	Engine.max_fps = 60
	random.randomize()
	seats.resize(Wire.SEATS)
	rays.collision_mask = 1
	town = preload("../world/blockout.gd").new()
	town.whole = false
	add_child(town)
	traffic.seats = Wire.SEATS
	add_child(traffic)
	Soil.survey(get_world_3d(),func(x: float,z: float) -> float: return Plan.point(x,z).y)
	var network: Network = load(Network.HERE)
	streets = Streets.open(network)
	traffic.settle_in(streets)
	add_child(preload("../world/flora/flora.gd").new(false))
	add_child(preload("../world/scenery.gd").new())
	traffic.ruins.changed.connect(func(e: RefCounted):
		if playing:
			tell_all(ruin([e],traffic.gust),true))
	Walks.streets = streets
	market.settle_in(streets,get_world_3d(),Walks.new())
	market.told.connect(tell_job)
	course.began.connect(enter)
	course.roster_changed.connect(func(): tell_all(roster(),true))
	course.solo_handoff.connect(handoff_solo)
	link.gone.connect(gone)
	link.got.connect(got)
	var error := link.serve(port,Wire.SEATS+6)
	if error:
		printerr("SERVER could not open port ",port,": ",error_string(error))
		get_tree().quit(1)
		return
	print("SERVER ready on port ",port,", ",course.needed," players, ",course.length/60," minutes")

func _exit_tree() -> void:
	link.close()

func _physics_process(dt: float) -> void:
	var from := Time.get_ticks_usec()
	# Steps in the same frame must not have the same time, nor drift from the real one.
	now += dt*1000
	var real := float(Time.get_ticks_msec())
	now = real if absf(real-now)>250 else lerpf(now,real,0.05)
	link.poll()
	course.step(dt)
	if playing:
		play(dt)
	beat += 1
	if beat%BEAT==0:
		picture()
	from = Time.get_ticks_usec()-from
	cost += from
	worst = maxi(worst,from)
	steps += 1

# --- the match --------------------------------------------------------------

func here() -> Array:
	return seats.filter(func(s): return s!=null)

func enter(phase: int) -> void:
	began = int(now)
	if phase==Phase.LOADING:
		for p in course.connected():
			link.timeout(p.peer,Link.SILENCE+int(Match.LOAD*1000))
	elif phase==Phase.GRID:
		line_up()
	elif phase==Phase.OVER:
		market.close()
	elif phase==Phase.WAITING:
		playing = false
		for i in seats.size():
			if seats[i] and not course.players[i]:
				clear(i)
	print("SERVER ",Phase.keys()[phase]," with ",course.connected().size())
	tell_all(phase_news(),true)
	tell_all(roster(),true)

func clear(i: int) -> void:
	market.dismiss(i)
	if seats[i]:
		seats[i].queue_free()
		seats[i] = null

# Everybody to their place, in a city with nothing broken.
func line_up() -> void:
	for p: Match.Player in course.present():
		clear(p.seat)
		var s := Seat.new(p)
		add_child(s)
		seats[p.seat] = s
		var at := Grid.place(course.places[p.seat])
		var pose := Wire.Pose.new()
		pose.time = int(now)
		pose.at = at.origin
		pose.yaw = at.basis.get_euler().y
		pose.flags = Is.HELD
		s.stand(pose)
		s.heard = int(now)
		if p.bot:
			s.pilot = Pilot.Driver.new()
			Pilot.start(s.pilot,s,streets,random)
			Pilot.launch(s.pilot,s,Grid.launch_length(s.position))
	playing = false
	market.reset()
	for s: Seat in here():
		var w := market.hire(s.player.seat,s,s.data.seats,s.data.room)
		w.here = s.player.peer!=0 and s.player.ready
		w.bot = s.pilot!=null
	tell_money()
	market.prepare()
	gather()
	town.stream.arrive(where())
	traffic.gust = Vector3.ZERO
	traffic.grid_hold = true
	traffic.reset()
	playing = true

func where() -> PackedVector3Array:
	return PackedVector3Array(here().map(func(s): return s.position))

func gather() -> void:
	var all := here()
	# As on the phone, only player cameras need ambient traffic. All cars
	# still drive, collide and keep their street sectors loaded via where().
	traffic.cars = all
	var observers := all.filter(func(s): return not s.pilot and s.player.peer!=0)
	if observers.is_empty():
		observers = all.slice(0,1)
	traffic.look_from_all(PackedVector2Array(observers.map(func(s): return Vector2(s.position.x,s.position.z))))
	traffic.eyes.assign(observers.map(func(s): return s.eye))

func play(dt: float) -> void:
	var all := here()
	for s: Seat in all:
		if s.pilot:
			if course.phase==Phase.RUNNING:
				s.held = false
				ride(s,dt,all)
			continue
		# Until the next news it goes on as it was going, for a moment.
		if s.player.peer==0 or now-s.heard>400:
			s.velocity = Vector3.ZERO
		else:
			s.position += s.velocity*dt
	if all.is_empty():
		playing = false
		return
	if course.phase==Phase.RUNNING:
		resolve_car_collisions(all)
	# The traffic keeps off the grid until the cars have left it.
	traffic.grid_hold = course.phase==Phase.GRID or course.phase==Phase.RUNNING and course.clock<Grid.RELEASE
	town.stream.step(where(),PackedVector3Array(all.map(func(s): return s.velocity)))
	gather()
	traffic.live(dt)
	for s: Seat in all:
		if s.pilot and course.phase==Phase.RUNNING:
			Pilot.resolve_traffic(s.pilot,s,traffic.vehicles)
			_sync_pose(s)
			if Pilot.work(s.pilot,dt,random,market,s.player.seat,s):
				tell_money()
		if s.velocity.length_squared()>0.2:
			traffic.lean(s)
	if course.phase==Phase.RUNNING:
		market.step(dt)
		if market.finished():
			course.finish()

# Hard anti-overlap & Clash physics between bots and every other car on the server.
func resolve_car_collisions(all: Array) -> void:
	for i in all.size():
		var a: Seat = all[i]
		for j in range(i+1,all.size()):
			var b: Seat = all[j]
			if not a.pilot and not b.pilot:
				continue
			if a.pilot and b.pilot:
				Pilot.resolve_bot_pair(a,a.pilot,b,b.pilot,now)
				continue
			# One bot, one human: push bot out cleanly and notify human on real contact.
			var bot: Seat = a if a.pilot else b
			var hum: Seat = b if a.pilot else a
			var gap := bot.position-hum.position
			if gap.length_squared()>=64.0 or absf(gap.y)>=1.8:
				continue
			var out := Pilot.overlap(bot.transform,bot.size,hum.transform,hum.size)
			if out==Vector3.ZERO:
				continue
			Pilot._safe_push(bot,out)
			var way := out.normalized()
			if now-bot.rest.get(hum.player.seat,-100000)>=Clash.APART*1000:
				var rel := hum.velocity-bot.velocity
				var closing := maxf(0.0,rel.dot(way))
				if closing>Clash.TOUCH:
					bot.rest[hum.player.seat] = now
					hum.rest[bot.player.seat] = now
					var share := Clash.brought(way,hum.velocity,bot.velocity)
					var given_bot := Clash.change(closing,bot.mass,hum.mass,1-share)
					var given_hum := Clash.change(closing,hum.mass,bot.mass,share)
					Pilot.shove(bot.pilot,way*given_bot)
					hum.fling(given_hum,int(now))
					if hum.player.peer!=0:
						var msg := Wire.start(Tell.BUMPED)
						msg.put_u8(bot.player.seat)
						Wire.put(msg,-way*given_hum)
						Wire.put(msg,Vector3.ZERO)
						msg.put_float(closing)
						link.send(hum.player.peer,msg,true)

func _sync_pose(s: Seat) -> void:
	s.pose.time = int(now)
	s.pose.at = s.position
	s.pose.yaw = s.rotation.y
	s.pose.speed = s.velocity
	if s.pilot:
		s.pose.lock = s.pilot.lock
		s.pose.flags = (Is.PEDAL if s.pilot.braking else 0)|(Is.REVERSING if s.pilot.reverse_time>0.0 or s.pilot.speed<-0.2 else 0)

# A made-up player: where it goes this step, and what it earns.
func ride(s: Seat,dt: float,all: Array = []) -> void:
	var d := s.pilot
	if beat%6==s.player.seat%6:
		var others := all.filter(func(o): return o!=s)
		Pilot.look_ahead(d,s,traffic.vehicles,6*dt,others)
	Pilot.drive(d,s,dt,streets)

# Hands a lone human waiting at timeout off to local phone simulation (saves server cost).
func handoff_solo(peer: int,bot_names: Array) -> void:
	var b := Wire.start(Tell.SOLO)
	b.put_u8(bot_names.size())
	for n: String in bot_names:
		b.put_utf8_string(n)
	link.send(peer,b,true)
	print("SERVER SOLO handoff to peer ",peer," with ",bot_names.size()," local bots")

# --- who comes and goes -----------------------------------------------------

func gone(peer: int) -> void:
	leave(peer,false)

func leave(peer: int,forever: bool) -> void:
	var p := course.leave(peer,forever)
	if p:
		if market.workers.has(p.seat):
			market.workers[p.seat].here = false
		if not course.players[p.seat]:
			clear(p.seat)
		tell_all(roster(),true)

func hello(peer: int,b: StreamPeerBuffer) -> void:
	var version := b.get_u16()
	var token := b.get_utf8_string()
	var vehicle := b.get_utf8_string()
	var refused := ""
	if version!=Wire.VERSION:
		refused = "net_version"
	elif token.length()<8 or token.length()>64 or not vehicle in Vehicle.NAMES:
		refused = "net_refused"
	var p: Match.Player = null
	if refused.is_empty():
		p = course.join(peer,token,vehicle)
		if not p:
			refused = course.refusal()
	if not p:
		var no := Wire.start(Tell.REFUSE)
		no.put_utf8_string(refused)
		link.send(peer,no,true)
		return
	var b2 := Wire.start(Tell.WELCOME)
	b2.put_u8(p.seat)
	b2.put_u32(int(now))
	link.send(peer,b2,true)
	link.send(peer,phase_news(),true)
	tell_all(roster(),true)

# Its city is there. Whoever comes back finds the match as it is now.
func ready(peer: int,p: Match.Player) -> void:
	link.timeout(peer)
	p.ready = true
	p.in_city = true
	var s := seats[p.seat]
	if playing and s:
		link.send(peer,ruin(traffic.ruins.down(),Vector3.ZERO),true)
		correct(s,"back")
		var w: Market.Worker = market.workers[p.seat]
		if not w.here:
			w.here = true
			market.greet(w)
		tell_money()
	tell_all(roster(),true)

# --- what the phones say ----------------------------------------------------

func got(peer: int,bytes: PackedByteArray) -> void:
	var b := Wire.open(bytes)
	var kind := b.get_u8()
	if kind==Ask.HELLO:
		if Wire.left(b)>=10 and not course.of_peer(peer):
			hello(peer,b)
		return
	if kind==Ask.PING and Wire.left(b)>=4:
		var pong := Wire.start(Tell.PONG)
		pong.put_u32(b.get_u32())
		pong.put_u32(int(now))
		link.send(peer,pong,false)
		return
	var p := course.of_peer(peer)
	if not p:
		return
	if kind==Ask.READY:
		ready(peer,p)
		return
	if kind==Ask.LEAVE:
		leave(peer,true)
		link.drop(peer)
		return
	var s := seats[p.seat]
	if not playing or not s or course.phase!=Phase.RUNNING:
		return
	match kind:
		Ask.STATE:
			if Wire.left(b)>=1+25:
				drive(s,b)
		Ask.HIT:
			if Wire.left(b)>=2+12*3+4:
				strike(s,b)
		Ask.BREAK:
			if Wire.left(b)>=2+12:
				knock_down(s,b)
		Ask.BUMP:
			if Wire.left(b)>=1+12*2:
				bump(s,b)
		Ask.ACCEPT:
			if Wire.left(b)>=2:
				market.accept(p.seat,b.get_u16())
		Ask.COLLECT:
			if Wire.left(b)>=2:
				market.collect(p.seat,b.get_u16())
		Ask.DELIVER:
			if Wire.left(b)>=2 and market.deliver(p.seat,b.get_u16()):
				tell_money()

func drive(s: Seat,b: StreamPeerBuffer) -> void:
	var fix := b.get_u8()
	var pose := Wire.Pose.read(b)
	if fix!=s.fix%256 or pose.time<=s.pose.time:
		return
	var wrong := judge(s,pose)
	if wrong.is_empty():
		s.stand(pose)
		s.heard = int(now)
	else:
		correct(s,wrong)

# Could that car have got there since the last time? Empty when it could.
func judge(s: Seat,pose: Wire.Pose) -> String:
	if not pose.sound():
		return "nonsense"
	var before := s.pose
	if pose.flags&Is.BOOST and not before.flags&Is.BOOST and now>s.nitro_until:
		# Half a second of tolerance for what the connection does to the time.
		if now<s.nitro_from-500:
			return "nitro"
		s.nitro_until = int(now)+5000
		s.nitro_from = s.nitro_until+30000
	if pose.flags&Is.BOOST and now>s.nitro_until+1000:
		return "nitro"
	var fastest := s.fastest(int(now))
	var flat := Vector2(pose.speed.x,pose.speed.z).length()
	s.tried = flat
	# A crash may add something to what the engine gives.
	if flat>fastest+Wire.LIMIT:
		return "speed"
	var elapsed := clampf((now-s.heard)/1000.0,0,3)
	s.budget = minf(s.budget+elapsed*(fastest*1.1+1),fastest*1.2+4)
	var way := pose.at-before.at
	var gone_by := Vector2(way.x,way.z).length()
	if gone_by>s.budget:
		return "distance"
	var ground := Soil.height(Vector2(pose.at.x,pose.at.z))
	if (pose.at.y<ground-4 or pose.at.y>ground+9) and not streets.on_ramp(pose.at,4,9):
		return "height"
	if gone_by>0.4:
		rays.from = before.at+Vector3.UP
		rays.to = pose.at+Vector3.UP
		var wall := get_world_3d().direct_space_state.intersect_ray(rays)
		# Slopes and kerbs are no walls.
		if wall and absf(wall.normal.y)<0.4 and wall.position.distance_to(rays.to)>1.2:
			return "wall"
	s.budget -= gone_by
	return ""

# The car goes back to where it was last believed to be.
func correct(s: Seat,why: String) -> void:
	s.fix += 1
	s.fixes += 1
	s.reasons[why] = s.reasons.get(why,0)+1
	if s.proof.size()<8:
		s.proof.append([why,snappedf(s.tried,0.1),snappedf(s.fastest(int(now)),0.1),snappedf(course.clock,0.1)])
	s.pose.speed = Vector3.ZERO
	s.pose.flags &= ~Is.BOOST
	s.pose.time = int(now)
	s.velocity = Vector3.ZERO
	s.position = s.pose.at
	s.heard = int(now)
	s.budget = 4
	var b := Wire.start(Tell.FIX)
	b.put_u8(s.fix%256)
	s.pose.write(b)
	link.send(s.player.peer,b,true)

func strike(s: Seat,b: StreamPeerBuffer) -> void:
	var id := b.get_u16()
	var incoming := Wire.take(b)
	var way := Wire.take(b)
	# From the middle of the vehicle to where it was hit.
	var arm := Wire.take(b)
	var share := b.get_float()
	if id>=traffic.vehicles.size() or not incoming.is_finite() or not way.is_finite() or not arm.is_finite() or not is_finite(share):
		return
	var npc := traffic.vehicles[id]
	if npc.loose or not npc.way or way.length_squared()<0.5:
		return
	s.claims += 1
	if npc.position.distance_to(s.position)>npc.size.z/2+s.size.z/2+DOUBT or arm.length()>npc.size.length():
		return
	var blow := Body.Blow.new()
	blow.way = way.normalized()
	blow.at = npc.position+arm
	blow.share = clampf(share,0,1)
	npc.strike(incoming.limit_length(s.fastest(int(now))+Wire.LIMIT),npc.position-blow.way*3,blow,s.mass)

func knock_down(s: Seat,b: StreamPeerBuffer) -> void:
	var id := b.get_u16()
	var incoming := Wire.take(b)
	if id>=streets.spots.size() or not incoming.is_finite():
		return
	var at := streets.spots[id].at
	if at.distance_to(Vector2(s.position.x,s.position.z))<DOUBT+s.size.z/2+s.velocity.length()*0.25:
		traffic.break_spot(id,incoming.limit_length(40))
	else:
		# It still stands: the phone that thought otherwise is told so.
		link.send(s.player.peer,ruin([entry(id)],Vector3.ZERO),true)

func bump(s: Seat,b: StreamPeerBuffer) -> void:
	var seat := b.get_u8()
	var speed := Wire.take(b)
	# From the middle of the other car to where it was hit.
	var arm := Wire.take(b)
	if seat>=seats.size() or not seats[seat] or seats[seat]==s or not speed.is_finite() or not arm.is_finite():
		return
	var other := seats[seat]
	if other.player.peer==0 and not other.pilot or s.position.distance_to(other.position)>(s.size.z+other.size.z)/2+DOUBT:
		return
	# The other phone may have told the same blow already.
	if now-s.rest.get(seat,-100000)<Clash.APART*1000:
		return
	s.rest[seat] = now
	other.rest[s.player.seat] = now
	var most := (s.velocity-other.velocity).length()+4
	var closing := minf(speed.length(),most)
	if closing<Clash.TOUCH:
		return
	var way := speed.normalized()
	# Who came at whom is what the server saw, not what the phone says.
	var share := Clash.brought(way,s.velocity,other.velocity)
	var given := Clash.change(closing,other.mass,s.mass,1-share)
	s.fling(Clash.change(closing,s.mass,other.mass,share),int(now))
	other.fling(given,int(now))
	var out := Wire.start(Tell.BUMPED)
	out.put_u8(s.player.seat)
	Wire.put(out,way*given)
	Wire.put(out,arm.limit_length(other.size.length()/2))
	out.put_float(closing)
	if other.pilot:
		Pilot.shove(other.pilot,way*given)
	else:
		link.send(other.player.peer,out,true)

# --- what the phones are told -----------------------------------------------

func tell_all(b: StreamPeerBuffer,sure: bool) -> void:
	for p: Match.Player in course.connected():
		link.send(p.peer,b,sure)

func tell_job(seat: int,what: Market.What,job: Market.Job) -> void:
	var p := course.players[seat]
	if p and p.peer!=0:
		link.send(p.peer,Desk.write(what,job),true)

# What everybody has earned, whenever it changes.
func tell_money() -> void:
	tell_all(Desk.write_money(market),true)

func phase_news() -> StreamPeerBuffer:
	var b := Wire.start(Tell.PHASE)
	b.put_u8(course.phase)
	b.put_u32(began)
	b.put_u32(began+int((course.clock+course.left())*1000))
	b.put_u8(course.needed)
	for place in course.places:
		b.put_u8(place)
	return b

# Seat by seat: 255 for nobody, or the vehicle, and whether it is there and ready.
func roster() -> StreamPeerBuffer:
	var b := Wire.start(Tell.ROSTER)
	for p in course.players:
		b.put_u8(Vehicle.NAMES.find(p.vehicle) if p else 255)
		b.put_u8(int(p!=null and (p.peer!=0 or p.bot))|int(p!=null and p.ready)<<1)
		b.put_u8(p.name if p else 255)
	return b

func entry(id: int) -> RefCounted:
	if traffic.ruins.entries.has(id):
		return traffic.ruins.entries[id]
	var e: RefCounted = traffic.ruins.Entry.new()
	e.spot = id
	return e

func ruin(entries: Array,push: Vector3) -> StreamPeerBuffer:
	var b := Wire.start(Tell.RUIN)
	b.put_u16(entries.size())
	for e in entries:
		b.put_u16(e.spot)
		b.put_16(e.revision)
		b.put_u8(int(e.down))
	Wire.put_small(b,push,3)
	return b

# Each phone gets the other cars, and the vehicles that matter where it is.
func picture() -> void:
	if not playing:
		return
	var round_ := beat/BEAT
	var active: Array = traffic.vehicles.filter(func(npc): return npc.loose or npc.way!=null)
	for s: Seat in here():
		if s.player.peer==0 or not s.player.ready:
			continue
		var cars := here().filter(func(o): return o!=s)
		var b := Wire.start(Tell.SNAP)
		b.put_u32(int(now))
		b.put_u8(cars.size())
		for o: Seat in cars:
			b.put_u8(o.player.seat)
			var flags := o.pose.flags
			if o.player.peer==0 and not o.pilot:
				o.pose.flags |= Is.AWAY
			o.pose.write(b)
			o.pose.flags = flags
		var near := []
		for npc in active:
			var away: float = npc.position.distance_squared_to(s.position)
			if away<SEEN*SEEN:
				near.append([away,npc])
		if near.size()>MOST:
			near.sort_custom(func(x,y): return x[0]<y[0])
			near.resize(MOST)
		for pair: Array in near:
			var npc: Body = pair[1]
			var lies: bool = npc.parked or npc.loose and (npc.sleeping or npc.freeze)
			if (round_+npc.id)%(LYING if lies else (2 if npc.loose or pair[0]<NEAR*NEAR else 6))==0:
				Wire.put_vehicle(b,npc,streets)
				if b.get_size()>1250:
					# Another one, so that a lost packet never costs all of them.
					link.send(s.player.peer,b,false)
					b = Wire.start(Tell.SNAP)
					b.put_u32(int(now))
					b.put_u8(0)
		link.send(s.player.peer,b,false)
