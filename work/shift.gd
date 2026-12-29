extends Node3D
# The work of a match: offers come in, one at a time is taken, people or food go
# from one place to another and are paid for. Everything here lives in the match
# only; nothing is kept or sent anywhere.
const Job = preload("job.gd")
const Stop = Job.Stop
const State = Job.State
const Routes = preload("routes.gd")
const Streets = preload("../world/streets.gd")
const Soil = preload("../world/soil.gd")
const Walks = preload("../world/crowd/walks.gd")
const Agent = preload("../world/crowd/agent.gd")
const Mode = Agent.Mode
const Mesher = preload("../world/mesher.gd")
const APPS := ["meia","ifome"]
const TINT := {"meia":Color("35d0f2"),"ifome":Color("ff5b45")}
# How close to people the car has to stop, and how slow counts as stopped.
const REACH := 10.0
const STOPPED := 0.6
# A road above or below the place is another place.
const LEVEL := 3.0
# Metres in a straight line to where somebody waits, and metres of each trip.
const NEAR := 120.0
const AWAY := 380.0
const SHORTEST := 350.0
const LONGEST := 1150.0
# From this close the arrow points at the place itself, if nothing is in between.
const SIGHT := 40.0
# Farthest from the middle of the lane that anybody waits.
const LANE := 6.5
# Metres away from the route that call for another one.
const ASTRAY := 15.0
# Seconds an offer lasts, and until the next one.
const PATIENCE := 12.0
const FIRST := 4.0
const REST := 3.0
# Nobody keeps the car waiting longer than this.
const SLOWEST := 8.0
# Stretches that the map only knows by their kind.
const NAMELESS := ["trunk_link","primary_link","secondary_link","tertiary_link","trunk","primary","secondary","tertiary","residential","unclassified",""]
const BAGS := 6
signal offered(job: Job)
signal accepted(job: Job)
signal loaded(job: Job)
signal hurried(job: Job)
signal paid(job: Job)
signal lapsed(job: Job)

class Bag:
	var node: MeshInstance3D
	var holder: Agent
	var hand := 1.0
	# On its way between a hand and the car, from 0 to 1.
	var flight := -1.0
	var inward := true

# What the car can carry: people besides the driver, and boxes.
var seats := 3
var room := 2
var earned := 0
var done := 0
var job: Job
var rest := FIRST
# Seconds left to take the offer on the table.
var patience := 0.0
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
var pin := MeshInstance3D.new()
var pins := {}
var candidates: Array = []
# Where the next offer will start, while its destination is being looked for.
var origin: Stop
var deck: Array = []
var served := 0
var waited := 0.0
var hailed := false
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
	for app: String in APPS:
		pins[app] = arrow_mesh(TINT[app])
	for node: MeshInstance3D in [mark,pin]:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		add_child(node)
	var sack := bag_mesh()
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

# An arrow that points down at whoever waits.
static func arrow_mesh(tint: Color) -> ArrayMesh:
	var m := Mesher.new()
	m.box(Vector3(0,1.15,0),Vector3(0.42,0.8,0.42),tint)
	m.tool.set_color(tint.srgb_to_linear())
	var rim := [Vector3(-0.62,0.75,-0.62),Vector3(0.62,0.75,-0.62),Vector3(0.62,0.75,0.62),Vector3(-0.62,0.75,0.62)]
	for i in 4:
		for v: Vector3 in [rim[i],rim[(i+1)%4],Vector3.ZERO]:
			m.tool.add_vertex(v)
	m.quad(rim[3],rim[2],rim[1],rim[0])
	return m.commit()

# A dashed ring on the ground, as far as the car may stop.
static func ring_mesh(middle: Vector2,tint: Color) -> ArrayMesh:
	var m := Mesher.new()
	m.tool.set_color(tint.srgb_to_linear())
	const PARTS := 60
	for i in PARTS:
		if i%3==2:
			continue
		var corners := []
		for edge: Array in [[i,REACH-0.45],[i+1,REACH-0.45],[i+1,REACH],[i,REACH]]:
			var p: Vector2 = middle+Vector2.from_angle(edge[0]*TAU/PARTS)*edge[1]
			corners.append(Soil.ground(p)+Vector3.UP*0.09)
		m.quad(corners[0],corners[3],corners[2],corners[1])
	return m.commit()

func show_mark() -> void:
	var stop := job.target()
	mark.mesh = ring_mesh(stop.place,TINT[job.app])
	level = tour.stream==null or tour.stream.solid(stop.place)
	mark.visible = true
	pin.mesh = pins[job.app]
	pin.visible = true
	aim()

func hide_mark() -> void:
	mark.visible = false
	pin.visible = false
	route = null

func _process(_dt: float) -> void:
	if pin.visible:
		var stop := job.target()
		var now := Agent.now
		pin.position = Vector3(stop.place.x,stop.high+2.5+sin(now*4)*0.18,stop.place.y)
		pin.rotation.y = now*2.2
	for bag in bags:
		carry(bag)

# Bags hang from a hand, or fly between a hand and the car.
func carry(bag: Bag) -> void:
	var a := bag.holder
	bag.node.visible = a!=null and a.mode!=Mode.AWAY
	if not bag.node.visible:
		return
	var at := a.drawn()
	var facing := Vector2(sin(a.yaw),cos(a.yaw))
	var side := Vector2(-facing.y,facing.x)*0.27*bag.hand
	var hand := Walks.ground(at+side)+Vector3.UP*(a.lift+a.height*0.46)
	bag.node.scale = Vector3.ONE
	if bag.flight>=0:
		var u := bag.flight if bag.inward else 1-bag.flight
		var boot := car.position+car.basis.z*0.9+Vector3.UP*1.1
		hand = hand.lerp(boot,u)+Vector3.UP*sin(u*PI)*0.9
		bag.node.scale = Vector3.ONE*lerpf(1,0.45,u)
	bag.node.position = hand
	bag.node.rotation.y = a.yaw

# --- the match --------------------------------------------------------------

func reset() -> void:
	streets = tour.streets
	if not routes or routes.streets!=streets:
		routes = Routes.new(streets)
	car.held = false
	for bag in bags:
		bag.holder = null
		bag.flight = -1
	if crowd.fares.any(func(a): return a.mode!=Mode.AWAY):
		for a: Agent in crowd.fares:
			crowd.leave(a)
	job = null
	earned = 0
	done = 0
	rest = FIRST
	patience = 0
	close = false
	candidates.clear()
	origin = null
	deck.clear()
	hide_mark()

func step(dt: float) -> void:
	var began := Time.get_ticks_usec()
	tick += 1
	for bag in bags:
		if bag.flight>=0:
			bag.flight += dt/0.45
			if bag.flight>=1:
				bag.flight = -1
				if bag.inward:
					bag.holder = null
	if not job:
		rest -= dt
		if rest<=0:
			look()
	elif job.state==State.OFFERED:
		patience -= dt
		if patience<=0:
			drop()
	else:
		pursue(dt)
	if tick%10==0:
		release()
	cost += Time.get_ticks_usec()-began

func pursue(dt: float) -> void:
	if job.state==State.DELIVER:
		job.left = maxf(0,job.left-dt)
		if job.left<10 and not warned:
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
		if close and car.speed<STOPPED and car.is_on_floor():
			arrive()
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
		crowd.shouted.emit(waiting[0],"hail" if job.app=="meia" else ("order" if job.state==State.COLLECT else "hungry"))

# --- offers -----------------------------------------------------------------

# Looks for a place to start and then for one to go to, one try at each step.
func look() -> void:
	var here := Vector2(car.position.x,car.position.z)
	if tick%90==0 or origin and origin.place.distance_to(here)<NEAR:
		origin = null
		candidates.clear()
	if not origin:
		if crowd.fares.filter(func(a): return a.mode==Mode.AWAY).size()<seats+1:
			return
		if candidates.is_empty():
			candidates = streets.ways_near(here,AWAY).filter(func(w):
				var away: float = w.at(w.length/2).distance_to(here)
				return w.length>=26 and away>NEAR and away<AWAY)
		if not candidates.is_empty():
			origin = begin_at(candidates[random.randi()%candidates.size()],here)
		return
	# Far enough and not too far, before looking any closer.
	var way: Streets.Way
	for i in 12:
		way = streets.ways[random.randi()%streets.ways.size()]
		var away := way.at(way.length/2).distance_to(origin.place)
		if away>SHORTEST*0.6 and away<LONGEST*0.75:
			break
	var to := place_on(way)
	if not to or to.place.distance_to(origin.place)<NEAR+40 or to.title==origin.title:
		return
	var trip := routes.find([origin.way,origin.along],Vector2.ZERO,[to.way,to.along])
	if trip and trip.length>SHORTEST and trip.length<LONGEST and crowd.unnoticed(origin.place):
		offer(origin,to,trip.length)
		origin = null

func begin_at(way: Streets.Way,here: Vector2) -> Stop:
	var stop := place_on(way)
	if not stop or stop.place.distance_to(here)<NEAR or not crowd.unnoticed(stop.place):
		return null
	var nose := Vector2(-car.basis.z.x,-car.basis.z.z)
	var trip := routes.find(routes.locate(here,nose),nose,[stop.way,stop.along])
	return stop if trip and trip.length<AWAY*2.2 else null

# A place where people can wait on the right-hand side of a street, or null.
func place_on(way: Streets.Way) -> Stop:
	if not way.busy or way.length<26 or way.title in NAMELESS:
		return null
	var stop := Stop.new()
	stop.way = way
	stop.along = random.randf_range(11,way.length-11)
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
		if crowd.walks.shut(found.x,found.y+k):
			return null
	stop.loop = found.x
	stop.index = found.y
	stop.place = crowd.walks.spot(found.x,found.y,0.0)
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
	sight.from = Walks.ground(stop.road)+Vector3.UP
	sight.to = Walks.ground(stop.place)+Vector3.UP
	if not get_world_3d().direct_space_state.intersect_ray(sight).is_empty():
		return null
	stop.title = name_of(stop.place,way.title)
	return stop

# A landmark when there is one right there, otherwise the street.
func name_of(at: Vector2,street: String) -> String:
	var best := 50.0
	var title := street
	for p: Array in tour.Plan.PLACES:
		if p[1]=="axis":
			continue
		var away := at.distance_to(Vector2(p[2],p[3]))
		if away<best:
			best = away
			title = p[0]
	return title

func offer(from: Stop,to: Stop,length: float) -> void:
	if deck.is_empty():
		deck = ["meia","ifome","meia","ifome"]
		for i in range(deck.size()-1,0,-1):
			var j := random.randi()%(i+1)
			var other: String = deck[i]
			deck[i] = deck[j]
			deck[j] = other
	var next := Job.new()
	served += 1
	next.id = served
	next.app = deck.pop_back()
	next.from = from
	next.to = to
	next.length = length
	if next.app=="meia":
		next.people = random.randi_range(1,seats)
		next.pay = roundi(7+length*0.022+(next.people-1)*2)
	else:
		next.boxes = random.randi_range(1,room)
		next.pay = roundi(6+length*0.02+(next.boxes-1)*3)
	next.limit = 14+length/8.5
	next.left = next.limit
	job = next
	patience = PATIENCE
	candidates.clear()
	var idle: Array = crowd.fares.filter(func(a): return a.mode==Mode.AWAY)
	if next.app=="ifome":
		# Whoever cooks brings the food out.
		idle = idle.filter(func(a): return a.name=="cook")+idle.filter(func(a): return a.name!="cook" and a.name!="wheels")
	else:
		idle = idle.filter(func(a): return a.name!="cook")
		for i in range(idle.size()-1,0,-1):
			var j := random.randi()%(i+1)
			var other: Agent = idle[i]
			idle[i] = idle[j]
			idle[j] = other
	for i in mini(maxi(1,next.people),idle.size()):
		next.party.append(idle[i])
		stand(idle[i],from,i)
	next.people = mini(next.people,next.party.size())
	for i in next.boxes:
		give(next.party[0],i)
	offered.emit(next)

# In a loose row along the kerb.
func stand(a: Agent,stop: Stop,i: int) -> void:
	var at: Vector2 = crowd.walks.spot(stop.loop,stop.index+[0.0,1.1,-1.0,2.1][i%4],0.35*(i%2))
	crowd.post(a,at,stop.loop,stop.road-stop.place)

func give(a: Agent,i: int) -> void:
	for bag in bags:
		if not bag.holder:
			bag.holder = a
			bag.hand = 1.0 if i%2==0 else -1.0
			bag.flight = -1
			return

func accept() -> bool:
	if not job or job.state!=State.OFFERED:
		return false
	job.state = State.COLLECT
	hailed = false
	warned = false
	show_mark()
	accepted.emit(job)
	return true

func drop() -> void:
	var old := job
	old.state = State.LAPSED
	job = null
	rest = REST
	lapsed.emit(old)

# --- at the kerb ------------------------------------------------------------

func arrive() -> void:
	car.held = true
	waited = 0
	close = true
	if job.state==State.COLLECT:
		job.state = State.LOADING
	else:
		job.state = State.UNLOADING
		if job.app=="ifome" and job.guest==null:
			welcome(true)
		if job.app=="meia":
			var side: float = crowd.side_of(job.to.place)
			for i in job.party.size():
				let_out(job.party[i],i,side)
			crowd.shouted.emit(job.party[0],"thanks")
	pin.visible = false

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
	waited += dt
	var ride := job.app=="meia"
	var ready := true
	for i in job.party.size():
		var a := job.party[i]
		if ride and a.mode==Mode.AWAY:
			continue
		ready = false
		if at_hand(a) and waited>i*0.22:
			crowd.call_over(a,crowd.door_for(a,crowd.side_of(a.place),DOORS[i%4]),ride)
		if not ride and a.there:
			hand_over(a,true)
			ready = true
	if not ready and waited>SLOWEST:
		# Something keeps them away: do not hold the driver any longer.
		for a in job.party:
			if ride and a.mode!=Mode.AWAY:
				crowd.leave(a)
		if not ride:
			hand_over(job.party[0],true)
		ready = true
	if ready:
		car.held = false
		job.state = State.DELIVER
		close = false
		hailed = false
		show_mark()
		loaded.emit(job)

func unload(dt: float) -> void:
	waited += dt
	var ready := true
	if job.app=="meia":
		ready = job.party.all(func(a): return a.mode!=Mode.OUT)
	else:
		var a := job.guest
		ready = false
		if a.there or waited>SLOWEST:
			for i in job.boxes:
				give(a,i)
			hand_over(a,false)
			crowd.shouted.emit(a,"thanks")
			ready = true
		elif at_hand(a):
			crowd.call_over(a,crowd.door_for(a,crowd.side_of(a.place),DOORS[0]),false)
	if ready:
		finish()

# The bags change hands and the person goes back to the sidewalk.
func hand_over(a: Agent,inward: bool) -> void:
	for bag in bags:
		if bag.holder==a and bag.flight<0:
			bag.flight = 0
			bag.inward = inward
	a.there = false
	a.fixed = true
	a.goal = a.home
	a.after = Mode.STAND
	a.mode = Mode.GO

func finish() -> void:
	car.held = false
	close = false
	job.state = State.DONE
	job.bonus = roundi(job.pay*0.5*job.left/job.limit)
	earned += job.pay+job.bonus
	done += 1
	var old := job
	job = null
	rest = REST
	hide_mark()
	paid.emit(old)

# Whoever is waiting for the food comes down while nobody looks.
func welcome(must := false) -> void:
	if not must and not crowd.unnoticed(job.to.place):
		return
	for a: Agent in crowd.fares:
		if a.mode==Mode.AWAY and a.name!="cook" and not a in job.party:
			job.guest = a
			stand(a,job.to,0)
			return

# People who are done here leave the world once they are out of sight.
func release() -> void:
	if job and job.active() and job.app=="ifome" and not job.guest:
		welcome()
	var a: Agent = crowd.fares[tick/10%crowd.fares.size()]
	if a.mode==Mode.AWAY or a.mode in crowd.ABOARD or job and (a in job.party or a==job.guest) and not (job.state==State.DELIVER and a in job.party):
		return
	if a.place.distance_to(crowd.focus)>25 and crowd.unnoticed(a.place):
		for bag in bags:
			if bag.holder==a:
				bag.holder = null
				bag.flight = -1
		crowd.leave(a)

# --- the way there ----------------------------------------------------------

func aim() -> void:
	var here := Vector2(car.position.x,car.position.z)
	var nose := Vector2(-car.basis.z.x,-car.basis.z.z)
	var stop := job.target()
	route = routes.find(routes.locate(here,nose),nose,[stop.way,stop.along])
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
