extends Node3D
# The work of the driver of this phone: the offers on the table, the job taken, the
# people and boxes that go with it and the way there. What is offered and who gets it
# is decided in market.gd: here when the player drives alone, or in the server of the
# match, which answers through net/desk.gd.
const Job = preload("job.gd")
const Stop = Job.Stop
const State = Job.State
const Market = preload("market.gd")
const What = Market.What
const Routes = preload("routes.gd")
const Streets = preload("../world/streets.gd")
const Soil = preload("../world/soil.gd")
const Walks = preload("../world/crowd/walks.gd")
const Agent = preload("../world/crowd/agent.gd")
const Mode = Agent.Mode
const Mesher = preload("../world/mesher.gd")
const TINT := {"69":Color("ffdf00"),"ifome":Color("e2010f"),"mercado":Color("ffeb00")}
const REACH := Market.REACH
const STOPPED := Market.STOPPED
const LEVEL := Market.LEVEL
# From this close the arrow points at the place itself, if nothing is in between.
const SIGHT := 40.0
# Metres away from the route that call for another one.
const ASTRAY := 15.0
# Nobody keeps the car waiting longer than this.
const SLOWEST := 8.0
# Seconds until the server is asked again, when it does not answer.
const AGAIN := 1.0
const BAGS := 24
# The paint of the stop zone, made at the first one.
static var zone: ShaderMaterial
signal offered(job: Job)
signal accepted(job: Job)
# Somebody else was quicker.
signal taken(job: Job)
signal loaded(job: Job)
signal hurried(job: Job)
signal paid(job: Job)
# An offer whose time is over, or a job that was called off.
signal lapsed(job: Job)
# It took too long: to get there, or to deliver.
signal failed(job: Job,fetched: bool)

class Bag:
	var node: MeshInstance3D
	var holder: Agent
	var hand := 1.0
	# On its way between a hand and the car, from 0 to 1, after waiting for its turn.
	var flight := -1.0
	var turn := 0.0
	var inward := true
	# How many hang under it in the same hand.
	var pile := 0
	# Boxes do not hang: one is carried in both arms, the others lie on the ground.
	var boxed := false
	var ground := false
	var spot := Vector3.ZERO

# work/market.gd, or net/desk.gd in a match on the network.
var market: RefCounted
# What this driver may take now, in the order in which it came.
var offers: Array[Job] = []
# What this driver is doing.
var job: Job
# The offer that was asked for, until there is an answer or for a moment.
var asked := 0
var patience := 0.0
# The car waits at the kerb: see tour.gd.
var holding := false
var earned: int:
	get:
		return market.purse(0) if market else 0
# The car is close enough to stop, and it is stopped there.
var close := false
var route: Routes.Route
var in_sight := false
# Metres of the route behind the car.
var along := 0.0
var random := RandomNumberGenerator.new()
var tour: Node3D
var crowd: Node3D
var car: CharacterBody3D
var streets: Streets
var routes: Routes
var bags: Array[Bag] = []
var mark := MeshInstance3D.new()
var sack: ArrayMesh
var parcel: ArrayMesh
var waited := 0.0
# Since the server was told that this stop is done, or -1.
var told := -1.0
var hailed := false
# The boxes have changed hands at this stop.
var handed := false
# What the job is about is in the car.
var aboard := false
# The ring was drawn on ground that was really there, not only on its plan.
var level := false
var warned := false
var tick := 0
var sight := PhysicsRayQueryParameters3D.new()
# Microseconds spent, read and cleared by metrics.gd.
var cost := 0

func _ready() -> void:
	tour = get_parent()
	crowd = tour.crowd
	car = tour.car
	random.randomize()
	sight.collision_mask = 1
	if tour.net:
		market = tour.net.desk
	else:
		market = Market.new()
		market.choice = 1
	market.told.connect(hear)
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.visible = false
	add_child(mark)
	sack = bag_mesh()
	parcel = parcel_mesh()
	for i in BAGS:
		var bag := Bag.new()
		bag.node = MeshInstance3D.new()
		bag.node.mesh = sack
		bag.node.visible = false
		add_child(bag.node)
		bags.append(bag)

# --- how it looks -----------------------------------------------------------

static func bag_mesh() -> ArrayMesh:
	var m := Mesher.new()
	m.box(Vector3(0,-0.21,0),Vector3(0.3,0.34,0.22),TINT.ifome)
	m.box(Vector3(0,-0.2,0),Vector3(0.31,0.09,0.23),Color.WHITE)
	m.box(Vector3(0,-0.02,0),Vector3(0.14,0.04,0.03),Color("20252e"))
	return m.commit()

static func parcel_mesh() -> ArrayMesh:
	var m := Mesher.new()
	m.box(Vector3.ZERO,Vector3(0.44,0.32,0.34),Color("c08a54"))
	m.box(Vector3.ZERO,Vector3(0.1,0.33,0.35),Color("ead9b0"))
	m.box(Vector3(0.13,0.03,0),Vector3(0.12,0.12,0.36),TINT.mercado)
	return m.commit()

# Where the car may stop: a see-through disc on the ground and a low wall around it
# that fades upwards.
static func ring_mesh(middle: Vector2,tint: Color) -> ArrayMesh:
	const PARTS := 64
	const BANDS := 8
	const WALL := 1.8
	const RAISED := 0.09
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var color := tint.srgb_to_linear()
	# Four corners, each one as [position, how solid].
	var quad := func(corners: Array) -> void:
		for i: int in [0,1,2,0,2,3]:
			st.set_color(Color(color,corners[i][1]))
			st.add_vertex(corners[i][0])
	var ground := func(turn: int,radius: float) -> Vector3:
		return Soil.ground(middle+Vector2.from_angle(turn*TAU/PARTS)*radius)+Vector3.UP*RAISED
	for i in PARTS:
		for k in BANDS:
			var corners := []
			for edge: Array in [[i,k],[i+1,k],[i+1,k+1],[i,k+1]]:
				var radius: float = REACH*edge[1]/BANDS
				corners.append([ground.call(edge[0],radius),0.55])
			quad.call(corners)
		var low: Vector3 = ground.call(i,REACH)
		var next: Vector3 = ground.call(i+1,REACH)
		quad.call([[low,0.6],[next,0.6],[next+Vector3.UP*WALL,0.0],[low+Vector3.UP*WALL,0.0]])
	st.set_material(zone_paint())
	return st.commit()

static func zone_paint() -> ShaderMaterial:
	if not zone:
		var shader := Shader.new()
		shader.code = """shader_type spatial;
render_mode unshaded,blend_mix,cull_disabled,depth_draw_never;
void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a;
}"""
		zone = ShaderMaterial.new()
		zone.shader = shader
	return zone

func show_mark() -> void:
	var stop := job.target()
	mark.mesh = ring_mesh(stop.place,TINT[job.app])
	level = tour.stream==null or tour.stream.solid(stop.place)
	mark.visible = true
	aim()

func hide_mark() -> void:
	mark.visible = false
	route = null

func _process(_dt: float) -> void:
	for bag in bags:
		carry(bag)

# Bags hang from a hand and boxes go in both arms or wait on the ground, until they fly
# to the car or from it.
func carry(bag: Bag) -> void:
	var a := bag.holder
	bag.node.visible = a!=null and a.mode!=Mode.AWAY and not (bag.flight>=0 and bag.turn>0 and not bag.inward)
	if not bag.node.visible:
		return
	var at := a.drawn()
	var facing := Vector2(sin(a.yaw),cos(a.yaw))
	var hand := bag.spot
	if bag.boxed and not bag.ground:
		hand = Walks.ground(at+facing*0.36)+Vector3.UP*(a.lift+a.height*0.55)
	elif not bag.boxed:
		var side := Vector2(-facing.y,facing.x)*0.27*bag.hand
		hand = Walks.ground(at+side)+Vector3.UP*(a.lift+a.height*0.46+bag.pile*0.24)
	bag.node.scale = Vector3.ONE
	if bag.flight>=0:
		var u := bag.flight if bag.inward else 1-bag.flight
		var boot: Vector3 = car.position+car.basis.z*car.size.z*0.22+Vector3.UP*1.1
		hand = hand.lerp(boot,u)+Vector3.UP*sin(u*PI)*0.9
		bag.node.scale = Vector3.ONE*lerpf(1,0.45,u)
	bag.node.position = hand
	if not bag.ground:
		bag.node.rotation.y = a.yaw

# --- the match --------------------------------------------------------------

func reset() -> void:
	streets = tour.streets
	if not routes or routes.streets!=streets:
		routes = Routes.new(streets)
	market.reset()
	if not tour.net:
		market.settle_in(streets,get_world_3d(),crowd.walks)
		market.hire(0,car,car.data.seats,car.data.room)
	offers.clear()
	job = null
	asked = 0
	holding = false
	for bag in bags:
		bag.holder = null
		bag.flight = -1
	if crowd.fares.any(func(a): return a.mode!=Mode.AWAY):
		for a: Agent in crowd.fares:
			crowd.leave(a)
	close = false
	hide_mark()

func step(dt: float) -> void:
	var began := Time.get_ticks_usec()
	tick += 1
	for bag in bags:
		if bag.flight>=0:
			bag.turn -= dt
			if bag.turn>0:
				continue
			bag.flight += dt/0.35
			if bag.flight>=1:
				bag.flight = -1
				if bag.inward:
					bag.holder = null
	patience -= dt
	if patience<=0:
		asked = 0
	market.step(dt)
	if job:
		pursue(dt)
	if tick%10==0:
		release()
	cost += Time.get_ticks_usec()-began

# --- what the market says ---------------------------------------------------

func hear(_seat: int,what: What,other: Job) -> void:
	match what:
		What.OFFER:
			if not job and not other in offers:
				offers.append(other)
				offered.emit(other)
		What.TAKEN,What.LAPSED:
			if other in offers:
				offers.erase(other)
				(taken if what==What.TAKEN else lapsed).emit(other)
			if asked==other.id:
				asked = 0
		What.GIVEN:
			begin(other)
		What.STATE:
			if other==job:
				go_on()
		What.PAID:
			if other==job:
				finish()
		What.DROPPED:
			if other==job:
				var old := job
				let_go()
				lapsed.emit(old)
		What.FAILED:
			if other==job:
				var old := job
				var fetched := aboard
				let_go()
				failed.emit(old,fetched)

# Asks for an offer: that one, or the oldest. The answer comes with hear().
func accept(id := 0) -> bool:
	if job or asked or offers.is_empty():
		return false
	asked = id if id else offers[0].id
	patience = AGAIN*2
	return market.accept(0,asked)

# The job is this driver's, or it goes on after the connection was lost.
func begin(next: Job) -> void:
	asked = 0
	offers.clear()
	if next!=job:
		job = next
		job.party.clear()
		job.guest = null
		warned = false
		gather()
		accepted.emit(job)
	holding = false
	told = -1
	hailed = false
	close = false
	aboard = job.state==State.DELIVER
	show_mark()

# The market has seen this stop: on to the next one. Or it has not, and then the car
# has to stop there again.
func go_on() -> void:
	if job.state==State.LOADING:
		job.state = State.COLLECT
	elif job.state==State.UNLOADING:
		job.state = State.DELIVER
	var fresh := aboard!=(job.state==State.DELIVER)
	aboard = job.state==State.DELIVER
	holding = false
	told = -1
	close = false
	hailed = false
	show_mark()
	if fresh and aboard:
		warned = false
		loaded.emit(job)

func let_go() -> void:
	holding = false
	told = -1
	close = false
	job = null
	hide_mark()

func finish() -> void:
	var old := job
	let_go()
	paid.emit(old)

func pursue(dt: float) -> void:
	if job.state in [State.COLLECT,State.DELIVER] and job.left<10 and not warned:
		warned = true
		hurried.emit(job)
	var stop := job.target()
	var here := Vector2(car.position.x,car.position.z)
	var distance := here.distance_to(stop.place)
	if job.state==State.COLLECT or job.state==State.DELIVER:
		if not level and distance<250 and tour.stream.solid(stop.place):
			mark.mesh = ring_mesh(stop.place,TINT[job.app])
			level = true
		follow()
		expect(distance)
		close = near(stop)
		# In the zone, one touch of the brake is enough: the car stops at once.
		if close and car.is_on_floor() and (car.speed<STOPPED or car.pedal or tour.braked):
			var fast: float = car.speed
			var way: Vector3 = car.velocity
			car.halt()
			if fast>STOPPED:
				tour.slam(fast,way)
			arrive()
	elif told<0 and distance>REACH+3:
		# Another player threw the car away from the stop: it has to come back.
		go_on()
	elif job.state==State.LOADING:
		load_up(dt)
	else:
		unload(dt)

# Close enough, on the same level and with nothing in between.
func near(stop: Stop) -> bool:
	if Vector2(car.position.x,car.position.z).distance_to(stop.place)>REACH or absf(car.position.y-stop.high)>LEVEL:
		return false
	return clear_to(stop)

func clear_to(stop: Stop) -> bool:
	sight.from = car.position+Vector3.UP
	sight.to = Vector3(stop.place.x,stop.high+1,stop.place.y)
	return get_world_3d().direct_space_state.intersect_ray(sight).is_empty()

# What people call out: where the job begins and where it ends.
const CALLS := {"69":["hail","hail"],"ifome":["order","hungry"],"mercado":["parcel","expecting"]}

# Whoever waits looks out for the car and calls when it is almost there.
func expect(distance: float) -> void:
	if distance>45 or tick%6!=0:
		return
	var waiting: Array[Agent] = job.party
	if job.state==State.DELIVER:
		waiting = []
		if job.guest:
			waiting.append(job.guest)
	for a in waiting:
		if a.mode!=Mode.STAND:
			continue
		var to: Vector2 = Vector2(car.position.x,car.position.z)-a.place
		a.home_yaw = atan2(to.x,to.y)
		a.home_clip = "talk" if a==waiting[0] else "wait"
		crowd.rouse(a)
	if not hailed and distance<28 and not waiting.is_empty():
		hailed = true
		crowd.shouted.emit(waiting[0],CALLS[job.app][int(job.state==State.DELIVER)])

# --- people and boxes -------------------------------------------------------

# Those who are not needed now. If too many still stand around from the last job, the
# farthest of them are called back.
func at_leisure(count: int) -> Array:
	var free: Array = crowd.fares.filter(func(a): return a.mode==Mode.AWAY and not a in job.party)
	if free.size()<count:
		var busy: Array = crowd.fares.filter(func(a): return a.mode!=Mode.AWAY and not a in job.party and a!=job.guest)
		busy.sort_custom(func(a,b): return a.place.distance_squared_to(crowd.focus)>b.place.distance_squared_to(crowd.focus))
		for a: Agent in busy.slice(0,count-free.size()):
			drop_bags(a)
			crowd.leave(a)
			free.append(a)
	for i in range(free.size()-1,0,-1):
		var j := random.randi()%(i+1)
		var other: Agent = free[i]
		free[i] = free[j]
		free[j] = other
	return free

# Whoever the car comes for takes their place at the kerb while nobody looks.
func gather(must := false) -> void:
	if not job.party.is_empty() or not must and not crowd.unnoticed(job.from.place):
		return
	var idle := at_leisure(job.people+3 if job.rides() else 6)
	if job.app=="ifome":
		# Whoever cooks brings the food out.
		idle = idle.filter(func(a): return a.name=="cook")+idle.filter(func(a): return a.name!="cook" and a.name!="wheels")
	else:
		idle = idle.filter(func(a): return a.name!="cook" and (job.rides() or a.name!="wheels"))+idle.filter(func(a): return a.name=="cook")
	for i in mini(maxi(1,job.people),idle.size()):
		job.party.append(idle[i])
		stand(idle[i],job.from,i)
	for i in job.boxes:
		give(job.party[0],i,job.from)

# In a loose row along the kerb.
func stand(a: Agent,stop: Stop,i: int) -> void:
	var at: Vector2 = crowd.walks.spot(stop.loop,stop.index+[0.0,1.1,-1.0,2.1][i%4],0.35*(i%2))
	crowd.post(a,at,stop.loop,stop.road-stop.place)

func give(a: Agent,i: int,stop: Stop) -> void:
	for bag in bags:
		if not bag.holder:
			bag.holder = a
			bag.hand = 1.0 if i%2==0 else -1.0
			bag.pile = i/2
			bag.flight = -1
			bag.boxed = job.app=="mercado"
			bag.node.mesh = parcel if bag.boxed else sack
			bag.ground = bag.boxed and i>0
			if bag.ground:
				# In columns beside whoever brought them, along the kerb.
				var facing := (stop.road-stop.place).normalized()
				var side := Vector2(-facing.y,facing.x)
				var at := stop.place+side*(0.75+0.5*((i-1)%3))-facing*0.15
				bag.spot = Walks.ground(at)+Vector3.UP*(0.17+0.33*((i-1)/3))
				bag.node.rotation = Vector3(0,atan2(facing.x,facing.y)+sin(i*2.4)*0.15,0)
			return

func drop_bags(a: Agent) -> void:
	for bag in bags:
		if bag.holder==a:
			bag.holder = null
			bag.flight = -1

# --- at the kerb ------------------------------------------------------------

func arrive() -> void:
	holding = true
	waited = 0
	told = -1
	handed = false
	close = true
	if job.state==State.COLLECT:
		job.state = State.LOADING
		gather(true)
	else:
		job.state = State.UNLOADING
		if job.rides():
			var side: float = crowd.side_of(job.to.place)
			var inside := job.party.filter(func(a): return a.mode==Mode.AWAY)
			for i in inside.size():
				let_out(inside[i],i,side)
			if not inside.is_empty():
				crowd.shouted.emit(inside[0],"thanks")
		else:
			welcome(true)

const DOORS := [0.55,-0.4,0.55,-0.4]

func let_out(a: Agent,i: int,side: float) -> void:
	var door: Vector2 = crowd.door_for(a,side,DOORS[i%4]+0.95*(i/2))
	var out: Vector2 = crowd.doorway(door)
	# A wall right beside the car: the other side then.
	if crowd.way_out(crowd.doorway(Vector2(0,door.y)),out)<0.9:
		door.x = -door.x
	var home: Vector2 = crowd.walks.spot(job.to.loop,job.to.index+[0.0,1.6,-1.6,3.0][i%4],1.0)
	crowd.drop_off(a,door,home,job.to.loop)

# May this one be told to walk to the car now?
static func at_hand(a: Agent) -> bool:
	return a.mode in [Mode.STAND,Mode.GO,Mode.PLAINT,Mode.SHOCK,Mode.PAUSE,Mode.WALK]

func load_up(dt: float) -> void:
	if told>=0:
		tell(dt,market.collect)
		return
	waited += dt
	var ride := job.rides()
	var ready := true
	for i in job.party.size():
		var a := job.party[i]
		if ride and a.mode==Mode.AWAY or handed:
			continue
		ready = false
		if at_hand(a) and waited>i*0.22:
			crowd.call_over(a,crowd.door_for(a,crowd.side_of(a.place),DOORS[i%4]),ride)
		if not ride and a.there:
			hand_over(a,true)
	if not ready and not handed and waited>SLOWEST:
		# Something keeps them away: do not hold the driver any longer.
		for a in job.party:
			if ride and a.mode!=Mode.AWAY:
				crowd.leave(a)
			ready = true
		if not ride:
			hand_over(job.party[0],true)
	if ready and settled():
		tell(dt,market.collect)

# This stop is done. Whoever runs the market has the last word, see hear().
func tell(dt: float,ask: Callable) -> void:
	if told<0 or told>AGAIN:
		told = 0
		ask.call(0,job.id)
	else:
		told += dt

func unload(dt: float) -> void:
	if told>=0:
		tell(dt,market.deliver)
		return
	waited += dt
	var ready := true
	if job.rides():
		ready = job.party.all(func(a): return a.mode!=Mode.OUT)
	elif not handed:
		var a := job.guest
		ready = false
		if a.there or waited>SLOWEST:
			for i in job.boxes:
				give(a,i,job.to)
			hand_over(a,false)
			crowd.shouted.emit(a,"thanks")
		elif at_hand(a):
			crowd.call_over(a,crowd.door_for(a,crowd.side_of(a.place),DOORS[0]),false)
	if ready and settled():
		tell(dt,market.deliver)

# Nothing is in the air any more.
func settled() -> bool:
	return bags.all(func(b): return b.flight<0)

# The bags change hands and the person goes back to the sidewalk.
func hand_over(a: Agent,inward: bool) -> void:
	handed = true
	var count := 0
	for bag in bags:
		if bag.holder==a and bag.flight<0:
			bag.flight = 0
			bag.inward = inward
			bag.turn = count*0.06
			count += 1
	a.there = false
	a.fixed = true
	a.goal = a.home
	a.after = Mode.STAND
	# Holds it out, or takes it, and then walks back.
	crowd.gesture(a,"hand",1.5 if inward else -1.5)

# Whoever is waiting for the food or for the boxes comes down while nobody looks.
func welcome(must := false) -> void:
	if job.guest or not must and not crowd.unnoticed(job.to.place):
		return
	var idle := at_leisure(4)
	var fit := idle.filter(func(a): return a.name!="cook")
	job.guest = fit[0] if not fit.is_empty() else idle[0]
	stand(job.guest,job.to,0)

# People who are done here leave the world once they are out of sight.
func release() -> void:
	if job and job.state==State.COLLECT and job.party.is_empty():
		gather()
	if job and not job.rides() and not job.guest:
		welcome()
	var a: Agent = crowd.fares[tick/10%crowd.fares.size()]
	if a.mode==Mode.AWAY or a.mode in crowd.ABOARD or job and (a in job.party or a==job.guest) and not (job.state==State.DELIVER and a in job.party):
		return
	if a.place.distance_to(crowd.focus)>25 and crowd.unnoticed(a.place):
		drop_bags(a)
		crowd.leave(a)

# --- the way there ----------------------------------------------------------

func aim() -> void:
	var here := Vector2(car.position.x,car.position.z)
	var nose := Vector2(-car.basis.z.x,-car.basis.z.z)
	var stop := job.target()
	route = routes.find(routes.locate(here,nose,car.position.y),nose,[stop.way,stop.along])
	along = 0
	in_sight = false

func follow() -> void:
	if not route:
		if tick%30==0:
			aim()
		return
	# Move on along the line while the next stretch is closer.
	var here := Vector2(car.position.x,car.position.z)
	var last := route.line.size()-1
	var best := mini(route.marks.bsearch(along),last)
	var least := route.line[best].distance_squared_to(here)
	for k in range(best+1,mini(last,best+12)+1):
		var d := route.line[k].distance_squared_to(here)
		if d<least:
			least = d
			best = k
	along = maxf(along,route.marks[best])
	if tick%6==0:
		var stop := job.target()
		in_sight = here.distance_to(stop.place)<SIGHT and absf(car.position.y-stop.high)<LEVEL and clear_to(stop)
	# Another way was taken: from here on, then.
	if least>ASTRAY*ASTRAY and tick%30==0:
		aim()

# Metres still to drive.
func remaining() -> float:
	if not job:
		return 0
	if not route:
		return Vector2(car.position.x,car.position.z).distance_to(job.target().place)
	return maxf(route.length-along,Vector2(car.position.x,car.position.z).distance_to(job.target().place))

# Where to head now: a little further along the streets, or the place itself
# once it is close and in sight.
func heading() -> Vector2:
	var stop := job.target()
	if not route or in_sight:
		return stop.place
	var want := along+clampf(10+car.speed*0.9,12,32)
	if want>=route.length:
		return stop.place
	var i := clampi(route.marks.bsearch(want),1,route.line.size()-1)
	var a := route.marks[i-1]
	return route.line[i-1].lerp(route.line[i],clampf((want-a)/maxf(0.01,route.marks[i]-a),0,1))
