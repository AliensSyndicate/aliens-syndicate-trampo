extends Node3D
# People and animals of the neighbourhood: who they are, where they go, and the
# rule above all others - nobody is ever touched by a vehicle or by debris.
const Agent = preload("agent.gd")
const Kind = Agent.Kind
const Mode = Agent.Mode
const Walks = preload("walks.gd")
const Cast = preload("cast.gd")
const Flow = preload("../flow.gd")
const Tiers = preload("../tiers.gd")
const Body = preload("../traffic_body.gd")
const Signals = preload("../signals.gd")
const Soil = preload("../soil.gd")
const Streets = preload("../streets.gd")
const Company = preload("../surveyor.gd").Scene
const SEED := 2126
const ELDERS := ["grandpa","grandma"]
const KIDS := ["boy","girl"]
const LAYER := 32
const SHIELDS := 32
const CELL := 8.0
# How many there are around the player: people who walk, dogs on their own, and scenes
# of each kind. Scenes need a place of the map that suits them, so some always wait.
const WALKERS := 135
const STRAYS := 12
const CARTS := 4
const STALLS := 7
const TALKS := 22
const SWEEPERS := 4
const CATS := 6
const FLOCKS := 6
const BIRDS := 11
const NOTHING := []
# People are drawn up to Cast.RANGE metres away. Beyond that nobody sees them
# come and go; closer they only do it behind a wall or outside of the view.
const EDGE := Cast.RANGE-6
const GONE := Cast.RANGE+14
# Those who stroll look for company in stretches of the sidewalk this long.
const STRETCH := 12
const SLICE := 20
# Whoever is doing one of these is never simulated in long steps.
const SWIFT := [Mode.DODGE,Mode.RUN,Mode.FLY,Mode.LAND,Mode.COME,Mode.IN,Mode.OUT]
# Getting in or out: part of the car for a moment.
const ABOARD := [Mode.IN,Mode.OUT]
const BOARDING := 0.3
# Those who take rides or hand over orders, see work/shift.gd.
const FARES := ["director","clerk","cook","uncle","tourist","student","cook","musician","grandma","skater","uncle","runner","grandpa","wheels"]
# Room that the car of the player takes besides its own size, mirrors included.
const MARGIN := Vector2(0.205,0.08)
signal shouted(agent: Agent,group: String)

# Anything that moves and could reach a living being.
class Mover:
	var at: Vector2
	var dir: Vector2
	var side: Vector2
	var speed: float
	var bend: float
	# Extents along its movement, then the real footprint and its axes.
	var wide: float
	var long: float
	var axis_x: Vector2
	var axis_z: Vector2
	var half: Vector2
	var low: float
	var high: float
	var player := false
	# The physics body when it can be pushed back; traffic on its rails cannot.
	var body: RigidBody3D
	# The vehicle, when it is ordinary traffic: it can only brake.
	var rail: Body
	var close: Array[Agent] = []
	# Wreckage at rest: where it lies and the cells of the map it touches.
	var still := false
	var calm := 0
	var pinned: Vector3
	var cells: Array[Vector2i] = []
	var checked := 0
	var drift := 0.0
	var rise := 0.0
	var sweeps := false
	var nudged := false
	# Of a vehicle on its rails: the movement that has already been worked out.
	var moved := Vector3.INF
	var looked := -9

# People and animals with something to do in one place.
class Scene:
	var kind: int
	var members: Array[Agent] = []
	# For each of them: [along the sidewalk, towards the buildings, facing, clip]
	var places := []
	var spot: Streets.Spot

var walks := Walks.new()
var others: Array = []
var cast := Cast.new()
var agents: Array[Agent] = []
var flocks: Array = []
# Loud noises since the last step, the speed of the car then, and the drivers' patience.
var blasts: Array = []
var pace := 0.0
var queued := 0
var honked := 0
var shields: Array[StaticBody3D] = []
var scenes: Array[Scene] = []
# Whoever walks the streets: people and stray dogs, not their pets.
var roamers: Array[Agent] = []
var pets := {}
# Out of the world until somebody calls them.
var fares: Array[Agent] = []
var focus := Vector2.ZERO
var town: Node
var random := RandomNumberGenerator.new()
var types: Array
var names := {}
# Steps of the match, and how many of them went by since the last look. People only have
# to be right in each picture, and a slow phone takes several steps for each one.
var tick := 0
var stride := 1
# How many looks there have been: for whatever takes turns.
var look := 0
# Vehicles in the distance that have moved since the last look.
var passed: Array = []
var fresh := true
var turning := 0.0
var last_yaw := 0.0
# Half width and half length of the car of the player, and its height.
var girth := Vector2(1.13,2.13)
var height := 1.6
# Index 0 is always the player.
var movers: Array[Mover] = []
# How many come before those of ordinary traffic: the driver and what is loose.
var solid := 1
# Who is in each square of CELL metres. Everybody is moved to another as they walk.
var grid := {}
# Beyond this from the player, strolls take steps twice as long.
const REMOTE := 55.0
# People strolling along each stretch of sidewalk, and the same list being put
# together again.
var strollers := {}
var roll := {}
# The few in or near danger. Only these are simulated at every step.
var alert: Array[Agent] = []
var fliers: Array[Agent] = []
# Moved by the last barrier in this step.
var shoved: Array[Agent] = []
# Near debris at rest.
var guarded: Array[Agent] = []
# Where people have just jumped to, so that the next one picks another spot.
var landings: Array[Vector2] = []
var walkers: Array[Agent] = []
# Is one of them there since this very step?
var stepped_off := false
# Do the vehicles know who is about on the roadway?
var watching := false
# Shields in use.
var lent := 0
# Vehicles that turn close to the kerb.
var turners: Array[Body] = []
var around: Array[Body] = []
# Every loose wreck and fragment; those at rest are also in the map of rubble,
# where only somebody who walks by looks for them.
var known := {}
var rubble := {}
var flow: Flow
var ball := PhysicsShapeQueryParameters3D.new()
# Microseconds spent, read and cleared by metrics.gd.
var cost := 0
var paint_cost := 0
var dodges := 0
var rescues := 0
var holds := 0
# Largest correction the last barrier made for the player's car, in metres.
var shift := 0.0

func _ready() -> void:
	types = Cast.library()
	for i in types.size():
		names[types[i].name] = i
	var shape := SphereShape3D.new()
	shape.radius = 0.2
	ball.shape = shape
	ball.collision_mask = 19
	random.seed = SEED
	populate()
	add_child(cast)
	for a in agents:
		a.tag = a.look+a.height*0.1+(0.25 if a.kind==Kind.SEAT else 0.0)
	cast.setup(agents)
	for i in SHIELDS:
		shields.append(shield())
	if Walks.streets:
		reset()

# Wrecks and debris bump into this instead of into a person. It must be static:
# an animatable body changing owners is read as enormous speed and hurls vehicles.
func shield() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 0
	var shape := CylinderShape3D.new()
	shape.radius = 0.5
	shape.height = 2.2
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = 1.1
	body.add_child(collider)
	body.position = Vector3(0,-60,0)
	add_child(body)
	return body

# --- who lives here --------------------------------------------------------

func create(title: String) -> Agent:
	var a := Agent.new()
	a.id = agents.size()
	a.name = title
	a.type = names[title]
	var data: Dictionary = types[a.type]
	a.clips = data.clips
	a.height = data.height
	a.look = data.look+random.randi()%int(data.looks)
	a.pace = a.clips.walk[4]/(a.clips.walk[1]/a.clips.walk[2])*random.randf_range(0.94,1.1)
	a.haste = a.clips.run[4]/(a.clips.run[1]/a.clips.run[2])
	a.warning = random.randf_range(1.0,1.45)
	match title:
		"wheels":
			a.kind = Kind.SEAT
			a.radius = 0.5
			a.warning = 2.3
		"dog","pup": a.kind = Kind.DOG
		"cat": a.kind = Kind.CAT
		"pigeon":
			a.kind = Kind.BIRD
			a.radius = 0.16
	if title in ELDERS:
		a.warning = 2.1
	elif title in KIDS:
		a.warning = 1.8
	agents.append(a)
	return a

# One more in a scene: where, looking at which angle, and doing what.
func act(scene: Scene,title: String,along: float,inward: float,facing: float,clip := "idle") -> Agent:
	var a := create(title)
	a.fixed = true
	a.home_clip = clip
	scene.members.append(a)
	scene.places.append([along,inward,facing])
	return a

func stage(kind: int) -> Scene:
	var scene := Scene.new()
	scene.kind = kind
	scenes.append(scene)
	return scene

# Everybody there will ever be. Where they are is decided as the driver moves.
func populate() -> void:
	var talkers := ["director","clerk","student","skater","tourist","runner","musician","courier","cook","uncle","grandma","grandpa"]
	# Everybody appears once before anyone is repeated.
	var bag := []
	var pick := func() -> String:
		if bag.is_empty():
			bag.append_array(talkers)
			for i in range(bag.size()-1,0,-1):
				var j := random.randi()%(i+1)
				var other: String = bag[i]
				bag[i] = bag[j]
				bag[j] = other
		return bag.pop_back()
	# Food carts: the vendor by the curb and customers at both ends.
	for n in CARTS:
		var cart := stage(Body.Kind.CART)
		act(cart,"cook" if n%2 else "uncle",0.3,-1.2,0.0,"talk")
		act(cart,pick.call(),-1.55,-0.3,PI/2,"idle")
		if n%2==0:
			act(cart,pick.call(),1.75,-0.45,-PI/2,"wait")
	# Street vendors behind their tables, every other one with a customer.
	for n in STALLS:
		var stall := stage(Body.Kind.STALL)
		act(stall,["uncle","cook","clerk","student"][n%4],0.2,0.75,PI,"talk")
		if n%2==0:
			act(stall,pick.call(),-0.35,-1.25,0.0,"wait")
	# Small groups talking.
	for n in TALKS:
		var talk := stage(Company.TALK)
		var several := 3 if n%2==0 else 2
		for i in several:
			var angle := i*TAU/several+0.5+n
			var who: String = pick.call()
			if i==1 and n%5==1:
				who = "wheels"
			var away := 0.62 if who!="wheels" else 0.85
			act(talk,who,cos(angle)*away,sin(angle)*away,atan2(-cos(angle),-sin(angle)),"talk" if i<2 else "idle")
	for n in SWEEPERS:
		act(stage(Company.SWEEP),"sweeper",0,0,PI/2 if n%2 else -PI/2,"wait")
	# Cats rest by the walls.
	for n in CATS:
		act(stage(Company.CAT),"cat",0,0,PI/2 if n%2 else -PI/2,"idle")
	for n in FLOCKS:
		var flock := stage(Company.FLOCK)
		for i in BIRDS:
			var angle := i*2.4
			act(flock,"pigeon",cos(angle)*(0.22+0.13*i),sin(angle)*(0.22+0.13*i),random.randf()*TAU,"wait" if i%3 else "idle").along = flocks.size()
		flocks.append(flock.members)
	var cast_list := ["clerk","director","tourist","student","skater","runner","musician","courier","cook","uncle","boy","girl","grandpa","grandma","wheels"]
	for n in WALKERS:
		var a := create(cast_list[(n+n/15*4)%cast_list.size()])
		a.way = 1 if n%2 else -1
		roamers.append(a)
		# One in ten takes a dog for a walk.
		if n>=pets.size()*10+3 and a.kind==Kind.PERSON and not a.name in KIDS:
			var pet := create("dog" if pets.size()%2 else "pup")
			pet.owner = a
			pets[a] = pet
	for n in STRAYS:
		var dog := create("dog")
		dog.way = 1 if n%2 else -1
		roamers.append(dog)
	for title: String in FARES:
		fares.append(create(title))

# --- where they are now -----------------------------------------------------

func leave(a: Agent) -> void:
	free_corner(a)
	a.settle(Vector2(90000+a.id*20,90000),0,Mode.AWAY)

func unnoticed(at: Vector2) -> bool:
	return at.distance_to(focus)>EDGE or not town or not town.watched(Walks.ground(at))

# Puts somebody on a sidewalk nearby. False when that place will not do.
func deal(a: Agent) -> bool:
	var away := sqrt(random.randf_range(0.01,1))*(GONE-4)
	var angle := random.randf()*TAU
	if movers and movers[0].speed>6 and random.randf()<0.6:
		# On the move, those just ahead of the view are the ones who will be met.
		away = random.randf_range(EDGE,GONE-4)
		angle = movers[0].dir.angle()+random.randf_range(-1.2,1.2)
	var at := focus+Vector2.from_angle(angle)*away
	var found := Walks.streets.walk_near(at,12)
	if found.x<0 or walks.shut(found.x,found.y) or walks.shut(found.x,found.y+a.way*3):
		return false
	var lane: float = ([1,3] if a.way>0 else [0,2])[random.randi()%2]
	var spot := walks.spot(found.x,found.y,lane)
	away = spot.distance_to(focus)
	if away<9 or away>GONE or Walks.on_road(spot) or not unnoticed(spot):
		return false
	for other: Agent in strollers.get(Vector2i(found.x,found.y/STRETCH),NOTHING):
		if other.place.distance_squared_to(spot)<4:
			return false
	for m in movers:
		if m.at.distance_squared_to(spot)<64:
			return false
	if not debris(spot).is_empty():
		return false
	free_corner(a)
	var ahead := walks.spot(found.x,found.y+a.way*0.5,lane)-spot
	a.settle(spot,atan2(ahead.x,ahead.y),Mode.WALK)
	a.loop = found.x
	a.along = found.y
	a.lane = lane
	a.want_lane = lane
	a.frame = random.randf()*a.frames
	if a.kind==Kind.DOG:
		a.wander = random.randf_range(6,20)
	strollers.get_or_add(Vector2i(a.loop,int(a.along)/STRETCH),[]).append(a)
	if pets.has(a):
		var pet: Agent = pets[a]
		pet.settle(spot-ahead.normalized()*0.6,a.yaw,Mode.WALK)
		pet.loop = a.loop
	return true

# People too far away start again somewhere closer, a couple at a time.
func renew() -> void:
	# In a slow car nobody is left behind: there is no hurry to deal the others.
	var tried := movers[0].speed<4 and look%6>0
	for k in 3:
		var a := roamers[(look*3+k)%roamers.size()]
		if a.place.distance_squared_to(focus)<GONE*GONE:
			continue
		if a.mode!=Mode.AWAY and unnoticed(a.place) and (not pets.has(a) or unnoticed(pets[a].place)):
			leave(a)
			if pets.has(a):
				leave(pets[a])
		if a.mode==Mode.AWAY and not tried:
			tried = true
			for attempt in 4:
				if deal(a):
					break
	if look%20==0:
		arrange()

# The scenes go to the closest places that suit them.
func arrange() -> void:
	var free := {}
	for scene in scenes:
		if scene.spot and scene.spot.at.distance_to(focus)>GONE and scene.members.all(func(a): return unnoticed(a.place)):
			scene.spot.host = null
			scene.spot = null
			for a in scene.members:
				leave(a)
		if not scene.spot:
			free.get_or_add(scene.kind,[]).append(scene)
	if free.is_empty():
		return
	var near := Walks.streets.spots_near(focus,GONE).filter(func(s): return not s.host and free.has(s.kind))
	near.sort_custom(func(p,q): return p.at.distance_squared_to(focus)<q.at.distance_squared_to(focus))
	for s: Streets.Spot in near:
		if free[s.kind].is_empty() or s.at.distance_to(focus)<7 or not unnoticed(s.at) or littered(s.at):
			continue
		set_scene(free[s.kind].pop_back(),s)

# Is there wreckage where a scene would be?
func littered(at: Vector2) -> bool:
	for m: Mover in known.values():
		if m.at.distance_to(at)<m.long+3:
			return true
	return false

func set_scene(scene: Scene,s: Streets.Spot) -> void:
	scene.spot = s
	s.host = scene
	var inward := walks.inward(s.loop,s.index)
	var along := Vector2(inward.y,-inward.x)
	var turn := atan2(inward.x,inward.y)
	for i in scene.members.size():
		var a := scene.members[i]
		var p: Array = scene.places[i]
		a.settle(s.at+along*p[0]+inward*p[1],turn+p[2],Mode.STAND)
		a.loop = s.loop
		a.frame = random.randf()*a.frames
		a.perch = s.at-inward*8.5
		if a.kind==Kind.CAT:
			# Into a gap of the wall if there is one, otherwise along it.
			var best := -1.0
			for way: Vector2 in [inward*3.2,along*7,-along*7]:
				var free := way_out(a.place,a.place+way)
				if free*way.length()>best+(2.0 if best>=0 else 0.0):
					best = free*way.length()
					a.perch = a.place+way*maxf(0,free-0.06)

func reset() -> void:
	random.seed = SEED
	town = null
	turning = 0
	fresh = true
	dodges = 0
	rescues = 0
	holds = 0
	shift = 0
	movers.clear()
	walkers.clear()
	# Otherwise they would go on counting on people of the match before.
	for npc in around:
		npc.folks.clear()
	around.clear()
	known.clear()
	rubble.clear()
	grid.clear()
	watching = false
	lent = SHIELDS
	landings.clear()
	alert.clear()
	fliers.clear()
	shoved.clear()
	guarded.clear()
	strollers.clear()
	roll.clear()
	for scene in scenes:
		if scene.spot:
			scene.spot.host = null
		scene.spot = null
	for npc: Body in turners:
		npc.sweeps = false
		npc.glanced = Vector3.INF
	turners.clear()
	blasts.clear()
	pace = 0
	queued = 0
	honked = 0
	for a in agents:
		a.listed = false
		a.nook = Vector2i.MAX
		leave(a)
		file(a)
	if not Walks.streets:
		return
	arrange()
	for a in roamers:
		for attempt in 40:
			if deal(a):
				break
	for body in shields:
		drop(body)

func _process(_dt: float) -> void:
	if not visible:
		return
	var began := Time.get_ticks_usec()
	cast.draw(get_viewport().get_camera_3d())
	paint_cost += Time.get_ticks_usec()-began

# --- every physics tick ----------------------------------------------------

func measure(car: CharacterBody3D) -> void:
	girth = Vector2(car.size.x,car.size.z)/2+MARGIN
	height = car.size.y+0.05

# The time of so many steps, in which the car came from `before`.
func step(dt: float,car: CharacterBody3D,before: Transform3D,traffic: Node,steps := 1) -> void:
	var began := Time.get_ticks_usec()
	tick += steps
	stride = steps
	look += 1
	var unit := dt/steps
	measure(car)
	turning = lerpf(turning,wrapf(car.rotation.y-last_yaw,-PI,PI)/dt,0.5)
	last_yaw = car.rotation.y
	flow = traffic.flow
	town = traffic
	focus = traffic.focus
	watch(car,traffic)
	renew()
	listen(car)
	var driver := movers[0]
	var far := driver.speed*2.3+driver.long+4
	for k in mini(stride,8):
		for i in range((tick-k)%8,agents.size(),8):
			var a := agents[i]
			var d := a.place-driver.at
			var ahead := d.dot(driver.dir)
			# Everyone around the car, unless it is leaving them behind, and whoever it may
			# reach before the next look.
			if d.length_squared()<200 and (ahead>-6 or driver.speed<4) or ahead>0 and ahead<far+6 and absf(d.dot(driver.side))<11:
				rouse(a)
	Agent.now += dt
	# After a restart or a return to the road the car may appear beside anyone.
	if fresh or before.origin.distance_squared_to(car.position)>4*stride*stride:
		fresh = false
		for a in agents:
			rouse(a)
	survey()
	# Those who calmed down leave the list.
	var kept := 0
	fliers.clear()
	for a in alert:
		if a.lift>2:
			fliers.append(a)
		if a.awake>tick or a.road or a.mode in SWIFT:
			alert[kept] = a
			kept += 1
		else:
			a.listed = false
	alert.resize(kept)
	for i in kept:
		var a := alert[i]
		a.last = a.place
		var d := a.place-driver.at
		var ahead := d.dot(driver.dir)
		# Most are not in anyone's way: leave them out with one comparison.
		if ahead>-6 and ahead<far and ((look+i)%2==0 or ahead<7) and absf(d.dot(driver.side))<9:
			beware(a)
		if a.mode==Mode.STAND and a.kind!=Kind.DOG and a.yaw==a.home_yaw:
			a.done = tick
			continue
		var away := d.length_squared()
		if a.mode==Mode.WALK or a.mode==Mode.GO or a.mode==Mode.CROSS or a.lift>2.5 or away>2500:
			# A stroll looks the same at a third of the rate, and at less in the distance.
			var pause := 3 if away<500 else (5 if away<2500 else 8)
			if tick-a.done<pause:
				continue
			# With several steps in each look it does not come out even.
			pause = maxi(pause,mini(tick-a.done,pause+stride-1))
			a.leap_ahead(unit*pause)
			advance(a,unit*pause,traffic)
		else:
			advance(a,dt,traffic)
		if a.place!=a.last and not rubble.is_empty():
			tread(a)
		if a.place!=a.filed:
			file(a)
		a.done = tick
	# Everybody else takes turns: one long step each, drawn as a glide.
	for k in range(mini(stride,SLICE)-1,-1,-1):
		stroll_on(tick-k,unit,traffic)
	protect(car,before)
	cover()
	passed.clear()
	cost += Time.get_ticks_usec()-began

func stroll_on(now: int,unit: float,traffic: Node) -> void:
	var part := now%SLICE
	for i in range(part,agents.size(),SLICE):
		var a := agents[i]
		if a.mode==Mode.AWAY:
			if a.place!=a.filed:
				file(a)
			continue
		if a.mode==Mode.WALK and not a.owner:
			roll.get_or_add(Vector2i(a.loop,int(a.along)/STRETCH),[]).append(a)
		if not a.listed and a.mode in SWIFT:
			rouse(a)
		elif not a.listed and (a.mode!=Mode.STAND or a.kind==Kind.DOG):
			var long := SLICE
			if a.place.distance_squared_to(focus)>REMOTE*REMOTE:
				long = SLICE*2
				if now-a.done<long and (now/SLICE+a.id)%2:
					continue
			a.last = a.place
			a.leap_ahead(unit*long)
			advance(a,unit*clampi(now-a.done,1,long),traffic)
			if not rubble.is_empty():
				tread(a)
			if a.place!=a.last:
				meet_tips(a)
			a.done = now
			if a.road:
				rouse(a)
		if a.place!=a.filed:
			file(a)
	if part==SLICE-1:
		strollers = roll
		roll = {}

# From now on, and for a while, simulated at every step.
func rouse(a: Agent) -> void:
	if a.mode==Mode.AWAY:
		return
	a.awake = tick+12
	if not a.listed:
		a.listed = true
		alert.append(a)

func watch(car: CharacterBody3D,traffic: Node) -> void:
	movers.clear()
	var driver := Mover.new()
	driver.player = true
	# The street slopes: the ground under the two may differ.
	driver.rise = 0.25+absf(car.velocity.y)*stride/60
	outline(driver,car.transform,Vector3(girth.x*2,height,girth.y*2),car.position.y+height/2)
	aim(driver,car.velocity)
	if driver.speed>2 and not car.reversing:
		driver.bend = clampf(-turning/driver.speed,-0.25,0.25)
	movers.append(driver)
	var count := 0
	for npc: Body in traffic.broken:
		if npc.lane>=0 or npc.fragments.is_empty():
			track(npc,npc.size)
			count += 1
		for i in npc.fragments.size():
			count += 1
			track(npc.fragments[i],npc.parts[i].size)
	# The cars of the other players: everybody gets out of their way too.
	for other in others:
		var m := Mover.new()
		m.rise = 0.25
		outline(m,other.transform,other.size,other.position.y+other.size.y/2)
		aim(m,other.velocity)
		movers.append(m)
	if known.size()>count:
		# Some were put back in their place.
		for id: int in known.keys():
			if known[id].checked<look-1:
				unpin(known[id])
				known.erase(id)
	solid = movers.size()
	# Ordinary traffic matters only to those on the roadway. Which vehicles are
	# around them is looked up now and then; between looks nobody covers 9 metres.
	if walkers.is_empty():
		if watching:
			watching = false
			for npc in around:
				npc.folks.clear()
			around.clear()
	elif tick%8<stride or not watching or stepped_off:
		watching = true
		look_around(traffic.flow.cars)
	# Vehicles that turn cut the corners: their tips sweep over the kerb.
	# An eighth of them is looked at in every step, and those in the distance, which go
	# a metre at a time, whenever they move.
	for k in mini(stride,8):
		for i in range((tick-k)%8,traffic.vehicles.size(),8):
			var npc: Body = traffic.vehicles[i]
			if not npc.way or npc.tier<Tiers.SLOW:
				look_at_kerb(npc)
	for npc: Body in flow.due if stride==1 else passed:
		if npc.tier==Tiers.SLOW:
			look_at_kerb(npc)
	for npc in turners:
		if npc.folks.is_empty():
			rail(npc)
	for npc in around:
		rail(npc)

func look_at_kerb(npc: Body) -> void:
	var sweeps := false
	var at := Vector2(npc.position.x,npc.position.z)
	if npc.way and not npc.loose and at.distance_squared_to(focus)<(GONE+45)*(GONE+45):
		# Stopped, as so many are: the answer is the same.
		if npc.position==npc.glanced:
			return
		npc.glanced = npc.position
		# The tail of a truck is still over the corner a few metres into the next street.
		var bends: bool = npc.turn or npc.pass_through or npc.committed or npc.distance<npc.size.z+4
		var long: bool = npc.size.z>5
		var room: float = -npc.size.x/2-(1.8 if bends else 0.6)
		var edge := Walks.streets.kerb(at)
		sweeps = bends and long or edge>room
		if not sweeps and edge+npc.size.z*0.47>room:
			# In a bend it is the ends that go over the kerb, even while it waits there.
			var end: Vector2 = Vector2(npc.basis.z.x,npc.basis.z.z)*npc.size.z*0.47
			sweeps = Walks.streets.kerb(at+end)>room or Walks.streets.kerb(at-end)>room
	else:
		npc.glanced = Vector3.INF
	if sweeps!=npc.sweeps:
		npc.sweeps = sweeps
		npc.edge.clear()
		if sweeps:
			turners.append(npc)
		else:
			turners.erase(npc)

# One more vehicle for the present step.
func rail(npc: Body) -> void:
	if npc.loose or not npc.way:
		return
	if not npc.guide:
		npc.guide = Mover.new()
		npc.guide.rail = npc
	var m: Mover = npc.guide
	m.close.clear()
	m.sweeps = npc.sweeps
	if m.pinned!=npc.position or m.moved!=npc.motion:
		m.pinned = npc.position
		m.moved = npc.motion
		beside(m,npc)
	movers.append(m)

# Each vehicle learns who is on the roadway within 26 metres. The squares of 32 metres
# leave out nearly all of them at once.
func look_around(cars: Array[Body]) -> void:
	for npc in around:
		npc.folks.clear()
	around.clear()
	var squares := {}
	for a in walkers:
		var x := floori((a.place.x-26)/32)
		var y := floori((a.place.y-26)/32)
		for square: Vector2i in [Vector2i(x,y),Vector2i(x+1,y),Vector2i(x,y+1),Vector2i(x+1,y+1)]:
			squares[square] = true
	for npc in cars:
		var x := npc.position.x
		var y := npc.position.z
		if not squares.has(Vector2i(floori(x/32),floori(y/32))):
			continue
		for a in walkers:
			if absf(a.place.x-x)<26 and absf(a.place.y-y)<26:
				npc.folks.append(a)
		if not npc.folks.is_empty():
			around.append(npc)

# Who is around each moving thing other than the player.
func survey() -> void:
	for i in range(1,movers.size()):
		var m := movers[i]
		if m.rail:
			# Stopped at the lights, it matters only to who walks right beside it.
			var touching := m.half.y+2.4+m.speed*0.12
			var near := touching+(m.speed*1.3 if m.speed>1.5 and (look+i)%3==0 else 0.0)
			for a: Agent in m.rail.folks:
				var gap := a.place.distance_squared_to(m.at)
				if gap<near*near:
					if gap<touching*touching:
						m.close.append(a)
					if m.speed>1.5 and (look+i)%3==0:
						var time := menace(a,m,0.3)
						if time<a.warning*0.8:
							react(a,m,time)
			if m.sweeps:
				var npc := m.rail
				if (npc.done>flow.tick-stride if npc.tier==Tiers.SLOW else (look+npc.id)%(3 if m.speed>0.3 else 9)==0):
					kerb(m)
				m.close.append_array(m.rail.edge)
			continue
		# Whoever was close a moment ago still is: looking around every other step
		# is enough, since what matters is checked again against the list.
		if m.looked==look-1:
			continue
		m.looked = look
		m.close.clear()
		var away := minf(14,m.half.length()+1.9+m.speed*1.4)
		for x in range(floori((m.at.x-away)/CELL),floori((m.at.x+away)/CELL)+1):
			for y in range(floori((m.at.y-away)/CELL),floori((m.at.y+away)/CELL)+1):
				for a: Agent in grid.get(Vector2i(x,y),NOTHING):
					notice(a,m)

# People on the pavement within reach of a vehicle that is turning.
func kerb(m: Mover) -> void:
	var edge: Array = m.rail.edge
	edge.clear()
	var away := m.half.y+1.8
	for x in range(floori((m.at.x-away)/CELL),floori((m.at.x+away)/CELL)+1):
		for y in range(floori((m.at.y-away)/CELL),floori((m.at.y+away)/CELL)+1):
			for a: Agent in grid.get(Vector2i(x,y),NOTHING):
				if not a.road and a.lift<m.high and inside(a,m,a.place,a.radius+0.9+m.speed*0.04):
					rouse(a)
					edge.append(a)

# A long step may end under the tip of a vehicle that looked around a moment ago.
func meet_tips(a: Agent) -> void:
	var x := a.place.x
	var y := a.place.y
	for npc: Body in turners:
		var at := npc.position
		if absf(at.x-x)<5.5 and absf(at.z-y)<5.5 and npc.guide:
			var m: Mover = npc.guide
			if not a in m.close and not a.road and a.lift<m.high and inside(a,m,a.place,a.radius+0.9):
				rouse(a)
				npc.edge.append(a)
				m.close.append(a)

# Puts somebody in the square where they are now.
func file(a: Agent) -> void:
	a.filed = a.place
	var cell := Vector2i((a.place/CELL).floor())
	if cell==a.nook:
		return
	var old: Variant = grid.get(a.nook)
	if old!=null:
		old.erase(a)
		if old.is_empty():
			grid.erase(a.nook)
	a.nook = cell
	if a.mode==Mode.AWAY:
		return
	var list: Variant = grid.get(cell)
	if list==null:
		grid[cell] = [a]
	else:
		list.append(a)

func notice(a: Agent,m: Mover) -> void:
	var gap := a.place.distance_squared_to(m.at)
	if gap>200:
		return
	if m.speed>0.5:
		if a.awake<tick+6:
			rouse(a)
		if m.speed>1.5:
			var time := menace(a,m,0.3)
			if time<a.warning*0.8:
				react(a,m,time)
	var reach := m.half.length()+2.1+m.speed*0.12
	if gap<reach*reach:
		m.close.append(a)

func track(body: RigidBody3D,size: Vector3) -> void:
	var id := body.get_instance_id()
	var m: Mover = known.get(id)
	if not m:
		m = Mover.new()
		m.body = body
		known[id] = m
	m.checked = look
	if m.still:
		if not m.nudged and body.sleeping or not m.nudged and body.position.distance_squared_to(m.pinned)<0.0004 and body.linear_velocity.length_squared()<0.09:
			return
		unpin(m)
	outline(m,body.global_transform,size,body.global_position.y)
	aim(m,body.linear_velocity)
	# How far any point of it may go in one step: the tips of a spinning plank
	# are much faster than its middle.
	m.drift = minf((m.speed+body.angular_velocity.length()*m.half.length())*stride/60,0.5)
	m.rise = 0.15+absf(body.linear_velocity.y)*stride/60
	# At rest: a sixth of a second without leaving the spot, even if it trembles.
	if body.position.distance_squared_to(m.pinned)>0.0009:
		m.pinned = body.position
		m.calm = 0
	m.calm += 1
	if m.calm>10 or body.sleeping:
		m.still = true
		body.sleeping = true
		var away := m.half.length()+0.7
		for x in range(floori((m.at.x-away)/CELL),floori((m.at.x+away)/CELL)+1):
			for y in range(floori((m.at.y-away)/CELL),floori((m.at.y+away)/CELL)+1):
				var cell := Vector2i(x,y)
				m.cells.append(cell)
				if rubble.has(cell):
					rubble[cell].append(m)
				else:
					rubble[cell] = [m]
	elif m.high>-0.5 and (m.low<5 or in_flight(m)):
		# Under the street, or high up with no bird around, it is nobody's concern.
		movers.append(m)

func in_flight(m: Mover) -> bool:
	for a in fliers:
		if a.place.distance_squared_to(m.at)<150:
			return true
	return false

func unpin(m: Mover) -> void:
	for cell in m.cells:
		rubble[cell].erase(m)
		if rubble[cell].is_empty():
			rubble.erase(cell)
	m.cells.clear()
	m.still = false
	m.nudged = false
	m.calm = 0

func debris(at: Vector2) -> Array:
	return rubble.get(Vector2i(floori(at.x/CELL),floori(at.y/CELL)),NOTHING)

# Walking into wreckage at rest: step back or, when squeezed, push it aside.
func tread(a: Agent) -> void:
	for m: Mover in debris(a.place):
		if inside(a,m,a.place,a.radius+0.12):
			if vacant(a,clear_spot(a,m),m):
				step_back(a,m)
			elif inside(a,m,a.place,a.radius):
				if inside(a,m,a.last,a.radius) or not vacant(a,a.last,m):
					push_off(a,m)
				else:
					# No room beyond it: stay on this side and walk the other way.
					a.place = a.last
					if a.mode==Mode.WALK and not a.owner:
						a.way = -a.way
						join(a,1.5)

# Footprint of a box in any position, even upside down.
func outline(m: Mover,frame: Transform3D,size: Vector3,middle: float) -> void:
	m.at = Vector2(frame.origin.x,frame.origin.z)
	var parts: Array[Vector2] = []
	var best := 0
	var tall := 0.0
	for i in 3:
		var axis: Vector3 = frame.basis[i]*size[i]/2
		parts.append(Vector2(axis.x,axis.z))
		tall += absf(axis.y)
		if parts[i].length_squared()>parts[best].length_squared():
			best = i
	m.axis_z = parts[best].normalized()
	m.axis_x = m.axis_z.orthogonal()
	m.half = Vector2.ZERO
	for part in parts:
		m.half += Vector2(absf(part.dot(m.axis_x)),absf(part.dot(m.axis_z)))
	var ground := Walks.height(m.at)
	m.low = middle-tall-ground
	m.high = middle+tall-ground

# The same for a vehicle in its lane, always upright: far less to work out.
func beside(m: Mover,npc: Body) -> void:
	var frame := npc.transform
	var size := npc.size
	var motion := npc.motion
	var axis := Vector2(frame.basis.z.x,frame.basis.z.z).normalized()
	var across := axis.orthogonal()
	m.at = Vector2(frame.origin.x,frame.origin.z)
	m.axis_z = axis
	m.axis_x = across
	m.half = Vector2(size.x,size.z)/2
	m.low = 0
	m.high = size.y+0.3
	m.speed = Vector2(motion.x,motion.z).length()
	m.dir = -axis
	m.side = across
	m.wide = size.x/2
	m.long = size.z/2

func aim(m: Mover,velocity: Vector3) -> void:
	var flat := Vector2(velocity.x,velocity.z)
	m.speed = flat.length()
	if m.speed>0.3:
		m.dir = flat/m.speed
		m.side = Vector2(-m.dir.y,m.dir.x)
		m.wide = absf(m.side.dot(m.axis_x))*m.half.x+absf(m.side.dot(m.axis_z))*m.half.y
		m.long = absf(m.dir.dot(m.axis_x))*m.half.x+absf(m.dir.dot(m.axis_z))*m.half.y

# --- seeing danger ---------------------------------------------------------

# Seconds until the mover reaches the agent, or INF when it will pass by.
func menace(a: Agent,m: Mover,extra: float) -> float:
	if m.speed<0.8:
		return INF
	var d := a.place-m.at
	var ahead := d.dot(m.dir)
	if ahead<-m.long-a.radius or ahead>m.speed*3+m.long+2:
		return INF
	var side := d.dot(m.side)
	var room := m.wide+a.radius+extra
	if absf(side)>room and absf(side-m.bend*ahead*ahead/2)>room and side*(side-m.bend*ahead*ahead/2)>0:
		return INF
	return maxf(0,ahead-m.long-a.radius)/m.speed

func beware(a: Agent) -> void:
	a.calm = maxf(0,a.calm-stride/60.0)
	a.cornered = false
	if a.kind==Kind.BIRD:
		if a.mode==Mode.STAND or a.mode==Mode.RUN or a.mode==Mode.LAND:
			flutter(a)
		return
	var time := menace(a,movers[0],0.3)
	if time<a.warning:
		react(a,movers[0],time)
		return
	var driver := movers[0]
	if driver.speed<5:
		return
	var distance := driver.at.distance_to(a.place)
	if a.kind==Kind.CAT:
		if a.mode==Mode.STAND and distance<5+driver.speed*0.45 and (a.place-driver.at).dot(driver.dir)>-3:
			hide_cat(a)
	elif a.calm<=0 and not a.eager and driver.speed>9 and distance<4.6 and (a.mode==Mode.WALK or a.mode==Mode.STAND):
		# A close shave: some jump, some only mind their own business.
		a.calm = 5
		if a.id%3!=0:
			a.mode = Mode.SHOCK
			a.clock = 0
			a.play("startle")

func react(a: Agent,m: Mover,time: float) -> void:
	if a.mode in ABOARD:
		return
	if a.kind==Kind.BIRD:
		if a.mode==Mode.STAND or a.mode==Mode.RUN:
			a.mode = Mode.RUN
			a.clock = 0
			a.span = 1
			a.from = (a.place-m.at).normalized()
		return
	if a.mode==Mode.DODGE or a.mode==Mode.RUN:
		# Already leaving: change plans only if the landing spot became unsafe,
		# and never more than some six times a second.
		if a.planned>tick-9:
			return
		var here := a.place
		a.place = a.goal
		var still := menace(a,m,0.1)
		a.place = here
		if still==INF or a.clock<0.06:
			return
	escape(a,m,time)

func escape(a: Agent,m: Mover,time: float) -> void:
	a.planned = tick
	var others: Array[Mover] = []
	for other in movers:
		if other!=m and other.at.distance_squared_to(a.place)<256:
			others.append(other)
	# Company nearby: nobody should land on top of them.
	var company: Array[Agent] = []
	if a.kind!=Kind.BIRD:
		for other in alert:
			if other!=a and other.lift<1 and other.place.distance_squared_to(a.place)<16:
				company.append(other)
	var d := a.place-m.at
	var ahead := d.dot(m.dir)
	var drift := m.bend*ahead*ahead/2
	var side := d.dot(m.side)-drift
	var need := m.wide+a.radius+(0.75 if a.warning>1.5 else 0.5)
	var best := INF
	var goal := a.place
	for way: float in [1.0,-1.0]:
		var shift := way*need-side
		if shift*way<0:
			shift = way*0.3
		for slide: float in [0.0,0.6,-0.6,1.2,-1.2,2.1]:
			var to := a.place+m.side*shift+m.dir*slide
			var price := absf(shift)+absf(slide)*0.6
			if Walks.on_road(to):
				price += 1.8 if clear_lane(to) else 5.0
			for taken in landings:
				if taken.distance_squared_to(to)<0.36:
					price += 0.9
			for other in company:
				var spot := other.goal if other.mode==Mode.DODGE else other.place
				var span := a.radius+other.radius+0.1
				if spot.distance_squared_to(to)<span*span:
					price += 1.3
			# Going back across the path of the vehicle is the last choice.
			if price>=best:
				continue
			var safe := way_out(a.place,to)
			if safe<0.98:
				price += (1-safe)*6
				to = a.place.lerp(to,maxf(0,safe-0.08))
			if price<best and not others.is_empty():
				var here := a.place
				a.place = to
				for other in others:
					if inside(a,other,to,a.radius+0.2) or menace(a,other,0.3)<1.4:
						price += 5
						break
				a.place = here
			for other: Mover in debris(to):
				if inside(a,other,to,a.radius+0.2):
					price += 5
			if price<best:
				best = price
				goal = to
	var reach := (goal-m.at).dot(m.side)-drift
	a.cornered = m.player and absf(reach)<m.wide+a.radius+0.12
	if goal.distance_to(a.place)<0.05:
		return
	if a.mode!=Mode.DODGE and a.mode!=Mode.RUN:
		dodges += int(m.player)
	free_corner(a)
	a.from = a.place
	a.goal = goal
	a.patience = 1.0 if m.player else 0.0
	landings.append(goal)
	if landings.size()>10:
		landings.pop_front()
	var distance := goal.distance_to(a.place)
	if a.kind==Kind.DOG or a.kind==Kind.CAT or (time>1.1 and a.kind==Kind.PERSON and distance>1.6 and not a.name in ELDERS):
		a.mode = Mode.RUN
		a.clock = 0
		a.play("run")
		return
	var again := a.mode==Mode.DODGE
	a.mode = Mode.DODGE
	# The jump starts with a crouch; when time is short everything speeds up.
	a.span = clampf(time*0.62,0.26,0.85 if a.kind==Kind.SEAT else 0.58)
	# Quick, but still a leap: beyond this the last barrier takes over.
	a.span = maxf(a.span,distance/4.2)
	a.clock = a.span*0.18 if again else 0.0
	if not again:
		a.play("leap",0.58/a.span)
	elif a.clip=="leap":
		a.rhythm = 0.58/a.span

# Is no vehicle of the traffic about to go through there?
func clear_lane(at: Vector2) -> bool:
	for npc: Body in flow.cars:
		var d := at-Vector2(npc.position.x,npc.position.z)
		if d.length_squared()<400:
			var dir := -Vector2(npc.basis.z.x,npc.basis.z.z)
			var ahead := d.dot(dir)
			if ahead> -npc.size.z/2-0.6 and ahead<npc.size.z/2+0.8+npc.cruise*1.4 and absf(d.cross(dir))<npc.size.x/2+0.7:
				return false
	return true

# Fraction of the way that is free of walls, props and wrecks.
func way_out(from: Vector2,to: Vector2) -> float:
	var start := Walks.ground(from)+Vector3.UP*0.4
	ball.transform = Transform3D(Basis.IDENTITY,start)
	ball.motion = Walks.ground(to)+Vector3.UP*0.4-start
	var result := get_world_3d().direct_space_state.cast_motion(ball)
	return result[0]

# --- living ----------------------------------------------------------------

func advance(a: Agent,dt: float,traffic: Node) -> void:
	var old := a.place
	a.beat += 1
	match a.mode:
		Mode.WALK:
			if a.owner:
				follow(a,dt)
			else:
				stroll(a,dt)
		Mode.STAND:
			a.play(a.home_clip)
			a.face(Vector2(sin(a.home_yaw),cos(a.home_yaw)),dt*5)
			if a.kind==Kind.DOG:
				a.wander -= dt
				if a.wander<0:
					a.wander = random.randf_range(9,24)
					a.mode = Mode.WALK
					a.play("walk")
		Mode.GO:
			# Nobody lingers on the roadway.
			var hurry := a.haste>2 and Walks.on_road(a.place)
			a.play("run" if hurry else "walk")
			if travel(a,a.goal,a.haste if hurry else a.pace,dt):
				arrive(a)
		Mode.WAIT:
			wait(a,dt,traffic.lights,traffic)
		Mode.CROSS:
			cross(a,dt,traffic)
		Mode.DODGE:
			a.clock += dt
			var u := clampf((a.clock/a.span-0.16)/0.84,0,1)
			a.place = a.from.lerp(a.goal,1-(1-u)*(1-u))
			if a.kind==Kind.SEAT:
				a.face(a.goal-a.from,dt*9)
			else:
				a.face(a.goal-a.from,dt*7)
			if a.clock>a.span+0.38:
				settle(a)
		Mode.RUN:
			a.clock += dt
			if a.kind==Kind.BIRD:
				scurry(a,dt)
			elif travel(a,a.goal,a.haste,dt):
				settle(a)
		Mode.SHOCK:
			a.clock += dt
			if a.clock>0.75:
				if a.id%2==0 or a.kind==Kind.DOG:
					complain(a)
				else:
					resume(a)
		Mode.PAUSE:
			a.clock += dt
			if a.clock>4:
				resume(a)
		Mode.PLAINT:
			a.clock += dt
			a.face(movers[0].at-a.place,dt*6)
			if a.clock>a.span:
				resume(a)
		Mode.FLY,Mode.LAND:
			fly(a,dt)
		Mode.COME:
			come(a,dt)
		Mode.IN,Mode.OUT:
			a.clock += dt
			var u := clampf(a.clock/BOARDING,0,1)
			a.place = a.from.lerp(a.goal,u)
			a.size = lerpf(1,0.25,u) if a.mode==Mode.IN else lerpf(0.25,1,u)
			if u>=1:
				if a.mode==Mode.IN:
					leave(a)
				else:
					walk_off(a)
	if a.size<1 and not a.mode in ABOARD:
		a.size = move_toward(a.size,1,dt*3)
	if a.stride>0:
		a.frame += old.distance_to(a.place)/a.stride*a.frames
	a.road = a.mode!=Mode.STAND and a.mode!=Mode.AWAY and not a.mode in ABOARD and (a.mode!=Mode.WALK or a.owner) and a.lift<4.5 and Walks.on_road(a.place)

# Straight to a point; true on arrival.
func travel(a: Agent,to: Vector2,pace: float,dt: float) -> bool:
	var gap := to-a.place
	var length := gap.length()
	var reach := pace*dt
	if length<=reach:
		a.place = to
		return true
	a.face(gap,dt*9)
	a.place += gap/length*reach
	return false

func stroll(a: Agent,dt: float) -> void:
	if a.beat%(9 if a.awake>tick else 2)==0:
		give_way(a)
	a.lane = move_toward(a.lane,a.want_lane,dt*0.9)
	var length := walks.length(a.loop)
	var before := a.along
	a.along += a.way*a.pace*dt*(1-a.patience)
	var gate := walks.gate(a.loop,before,a.along)
	if gate and a.kind==Kind.PERSON and tick-a.crossed>600 and random.randf()<(0.12 if a.name in ELDERS else 0.4) and queue_up(a,gate):
		return
	if walks.barred(a.loop,before,a.along+a.way):
		# The sidewalk ends at a wall: back the same way.
		a.along = before
		a.way = -a.way
	a.along = fposmod(a.along,length)
	var to := walks.spot(a.loop,a.along,a.lane)
	if a.patience>=1:
		a.play("idle")
	else:
		a.play("walk")
		a.face(to-a.place,dt*6)
	a.place = to
	if a.kind==Kind.DOG:
		a.wander -= dt
		if a.wander<0:
			a.wander = random.randf_range(6,16)
			a.mode = Mode.STAND
			a.home_yaw = a.yaw
			a.home_clip = "wait" if random.randf()<0.6 else "idle"

# Everybody strolling up to a few metres ahead of or behind somebody.
func beside_them(a: Agent) -> Array:
	var part := int(a.along)/STRETCH
	var list: Array = strollers.get(Vector2i(a.loop,part),NOTHING)
	var inside_it := a.along-part*STRETCH
	if inside_it<2.5:
		list = list+strollers.get(Vector2i(a.loop,part-1),NOTHING)
	elif inside_it>STRETCH-2.5:
		list = list+strollers.get(Vector2i(a.loop,part+1),NOTHING)
	return list

# Slower people ahead: change sides or shorten the pace.
func give_way(a: Agent) -> void:
	a.patience = 0
	var company := beside_them(a)
	for other: Agent in company:
		if other==a or other.loop!=a.loop or other.mode!=Mode.WALK:
			continue
		var gap := (other.along-a.along)*a.way
		if gap>0 and gap<2.4 and absf(other.lane-a.lane)<0.8:
			var side := a.want_lane+(1 if a.want_lane<1.5 else -1)
			if other.way!=a.way and a.way>0 and gap>0.8:
				return
			if (int(a.lane)+a.id)%2==0 and a.want_lane>0 and a.want_lane<3:
				side = a.want_lane-1
			var clear := true
			for third: Agent in company:
				if third!=a and third.mode==Mode.WALK and absf(third.lane-side)<0.8 and absf(third.along-a.along)<1.6:
					clear = false
					break
			if clear:
				a.want_lane = side
			elif gap<1.2 and other.way==a.way:
				a.patience = clampf(1-other.pace/a.pace,0.1,1)
			return

func follow(a: Agent,dt: float) -> void:
	var boss := a.owner as Agent
	var facing := Vector2(sin(boss.yaw),cos(boss.yaw))
	var beside := facing.orthogonal()*0.62*(1 if a.id%2 else -1)
	var to := boss.place-facing*0.35+beside
	if not boss.road and Walks.streets.kerb(to)<0.5:
		# Never between its owner and the traffic.
		to -= beside*2
	var gap := a.place.distance_to(to)
	if gap>0.25+0.25*int(a.clip=="idle"):
		var pace := clampf(gap*2.2,0.6,a.haste)
		a.play("run" if pace>a.pace*2.3 else "walk")
		travel(a,to,pace,dt)
	else:
		a.play("idle")

func arrive(a: Agent) -> void:
	if a.grudge>tick:
		a.grudge = 0
		complain(a)
		return
	a.mode = a.after
	a.patience = 0
	if a.mode==Mode.WALK:
		a.play("walk")
	elif a.mode==Mode.STAND:
		a.play(a.home_clip)
	elif a.mode==Mode.WAIT:
		a.play("wait" if a.id%2 else "idle")

# Back to the routine after a fright.
func resume(a: Agent) -> void:
	a.calm = maxf(a.calm,2)
	if a.fixed:
		a.goal = a.home
		a.after = Mode.STAND
		if a.place.distance_to(a.home)<0.05:
			arrive(a)
			return
	elif a.owner:
		a.mode = Mode.WALK
		return
	elif a.crossing and Walks.on_road(a.place):
		# Caught halfway: finish the crossing on the nearest side.
		var c: Streets.Crossing = a.crossing
		var side := 0 if a.place.distance_squared_to(c.ends[1])<a.place.distance_squared_to(c.ends[0]) else 1
		a.goal = Walks.across(c,side,a.place)
		a.mode = Mode.CROSS
		a.clock = 0
		a.play("walk")
		return
	else:
		join(a)
		return
	a.mode = Mode.GO
	a.play("walk")

# Return to the nearest free point of the route.
func join(a: Agent,skip := 0.0) -> void:
	free_corner(a)
	a.crossing = null
	var found := Walks.streets.walk_near(a.place,40)
	if found.x<0:
		# Thrown far from any street: start again when nobody looks.
		a.mode = Mode.PAUSE
		a.clock = 0
		a.play("idle")
		return
	a.loop = found.x
	var best := INF
	for ahead: float in [0.8,2.0,-1.0,3.5,5.0]:
		var along := fposmod(found.y+a.way*(ahead+skip),walks.length(a.loop))
		if walks.shut(a.loop,along):
			continue
		for lane in Walks.LANES:
			var to := walks.spot(a.loop,along,lane)
			var price := a.place.distance_to(to)+absf(ahead)*0.2
			if price<best and way_out(a.place,to)>0.97:
				best = price
				a.goal = to
				a.along = along
				a.lane = lane
				a.want_lane = lane
	if best==INF:
		a.along = found.y
		a.goal = walks.spot(a.loop,a.along,a.lane)
	a.after = Mode.WALK
	a.mode = Mode.GO
	a.play("walk")

# After the dodge: complain about the driver, or simply carry on.
func settle(a: Agent) -> void:
	if a.kind==Kind.CAT:
		if a.wander>0:
			# Hidden: wait for the street to calm down.
			a.play("idle")
			if movers[0].at.distance_to(a.home)<17 and movers[0].speed>2:
				return
			a.wander = 0
		resume(a)
	else:
		var angry := a.patience>0 and not a.eager
		a.patience = 0
		if angry and Walks.on_road(a.place):
			# First to safety, then the complaint.
			a.grudge = tick+240
			resume(a)
		elif angry and movers[0].at.distance_to(a.place)<26:
			complain(a)
		else:
			resume(a)

func complain(a: Agent) -> void:
	a.mode = Mode.PLAINT
	a.clock = 0
	a.calm = 6
	var clip := "angry" if (a.id+dodges)%2==0 else "scold"
	a.play(clip)
	a.span = a.frames/a.rate
	if a.kind==Kind.PERSON or a.kind==Kind.SEAT:
		shouted.emit(a,"elder" if a.name in ELDERS else ("child" if a.name in KIDS else ("seat" if a.kind==Kind.SEAT else "people")))

# --- rides and orders ------------------------------------------------------

# Puts somebody by the kerb, waiting.
func post(a: Agent,at: Vector2,loop: int,facing: Vector2) -> void:
	a.fixed = true
	a.home_clip = "wait"
	a.settle(at,atan2(facing.x,facing.y),Mode.STAND)
	a.eager = true
	a.loop = loop
	a.frame = random.randf()*a.frames

# Off to a door of the car: to get in, or only to hand something over.
func call_over(a: Agent,door: Vector2,ride: bool) -> void:
	free_corner(a)
	a.door = door
	a.there = false
	a.mode = Mode.COME
	a.after = Mode.IN if ride else Mode.STAND
	a.clock = 0
	rouse(a)

# Which side of the car somebody is on: -1 is the left.
func side_of(at: Vector2) -> float:
	return 1.0 if (at-movers[0].at).dot(movers[0].axis_x)>0 else -1.0

# Where a door is on the ground.
func doorway(door: Vector2) -> Vector2:
	return movers[0].at+movers[0].axis_x*door.x+movers[0].axis_z*door.y

func door_for(a: Agent,side: float,along: float) -> Vector2:
	return Vector2(side*(girth.x+a.radius+0.12),along)

func come(a: Agent,dt: float) -> void:
	var car := movers[0]
	var d := a.place-car.at
	var across := d.dot(car.axis_x)
	var along := d.dot(car.axis_z)
	var to := a.door
	if a.there:
		a.play("idle")
		a.face(car.at-a.place,dt*8)
		return
	# Around the corner of the car, never through it.
	if across*signf(a.door.x)<absf(a.door.x)-0.06:
		var clear := girth.y+a.radius+0.12
		to = Vector2(a.door.x,along) if absf(along)>clear-0.06 else Vector2(across,clear*(1 if along>=0 else -1))
	a.play("run")
	if travel(a,doorway(to),maxf(a.haste*0.9,2.6),dt) and to==a.door:
		if a.after==Mode.IN:
			a.mode = Mode.IN
			a.clock = 0
			a.from = a.place
			a.goal = doorway(Vector2(0,a.door.y))
			a.play("leap",2)
		else:
			a.there = true

# Out of the car by a door and on to a place on the sidewalk.
func drop_off(a: Agent,door: Vector2,home: Vector2,loop: int) -> void:
	var out := doorway(door)
	var facing := out-movers[0].at
	a.fixed = false
	a.settle(doorway(Vector2(0,door.y)),atan2(facing.x,facing.y),Mode.OUT)
	a.size = 0.25
	a.from = a.place
	a.goal = out
	a.home = home
	a.loop = loop
	a.play("leap",2)
	rouse(a)

# From the car to the sidewalk, and from then on just another person.
func walk_off(a: Agent) -> void:
	a.size = 1
	a.eager = false
	a.goal = a.home
	a.after = Mode.WALK
	a.mode = Mode.GO
	var found := Walks.streets.walk_near(a.home,8)
	if found.x>=0:
		a.loop = found.x
		a.along = found.y
		a.way = 1 if random.randf()<0.5 else -1
		a.lane = 1
		a.want_lane = 1
		a.goal = walks.spot(a.loop,a.along,a.lane)

# --- crossing the street ---------------------------------------------------

func queue_up(a: Agent,c: Streets.Crossing) -> bool:
	var side := 0 if c.loops[0]==a.loop and (c.loops[1]!=a.loop or c.ends[0].distance_squared_to(a.place)<c.ends[1].distance_squared_to(a.place)) else 1
	for place in range(side*4,side*4+4):
		if not c.waiting[place]:
			c.waiting[place] = a
			a.corner = place
			a.crossing = c
			a.goal = Walks.waiting(c,place)
			a.after = Mode.WAIT
			a.mode = Mode.GO
			a.clock = 0
			return true
	return false

func free_corner(a: Agent) -> void:
	if a.corner>=0:
		a.crossing.waiting[a.corner] = null
		a.corner = -1

# Seconds that people have from now on, before the light of the street opens.
static func open(lights: Signals,c: Streets.Crossing) -> float:
	return 99.0 if c.light<0 else lights.open(c.light)

func wait(a: Agent,dt: float,lights: Signals,traffic: Node) -> void:
	a.clock += dt
	if not a.crossing or a.corner<0:
		join(a)
		return
	var c: Streets.Crossing = a.crossing
	var to := Walks.across(c,a.corner/4,a.place)
	a.face(to-a.place,dt*5)
	if a.beat%(12 if a.awake>tick else 2)!=0:
		return
	var time := open(lights,c)
	if time>a.place.distance_to(to)/(a.pace*1.4)+0.5 and quiet(a,to,traffic):
		free_corner(a)
		a.goal = to
		a.mode = Mode.CROSS
		a.clock = 0
		a.patience = 0
		a.play("walk")
	elif a.clock>45:
		free_corner(a)
		join(a)

# Nobody steps off the curb in front of something that is still moving.
func quiet(a: Agent,to: Vector2,traffic: Node) -> bool:
	for m in movers:
		if m.speed>1.5 and m.at.distance_to((a.place+to)/2)<10+m.speed*2.5 and (a.place-m.at).dot(m.dir)>-9:
			return false
	var middle := (a.place+to)/2
	var half := a.place.distance_to(to)/2
	for npc: Body in traffic.flow.cars:
		if npc.cruise<1.5:
			continue
		var d := middle-Vector2(npc.position.x,npc.position.z)
		var away := d.length()
		# Far enough to brake, or already past the stripes.
		if away<half+6+npc.cruise*2.4 and d.dot(Vector2(-npc.basis.z.x,-npc.basis.z.z))>-3:
			return false
	return true

func cross(a: Agent,dt: float,traffic: Node) -> void:
	a.clock += dt
	var way := (a.goal-a.place).normalized()
	# A car stopped over the stripes: wait for it instead of walking into it.
	if a.beat%5==0 or a.awake<=tick and not a.road:
		a.patience = 0.0
		for npc: Body in traffic.flow.cars:
			var d := Vector2(npc.position.x,npc.position.z)-a.place
			if absf(d.x)<9 and absf(d.y)<9:
				var ahead := d.dot(way)
				var frame := npc.transform.basis
				var size := npc.size
				var reach := (absf(frame.x.x*way.x+frame.x.z*way.y)*size.x+absf(frame.z.x*way.x+frame.z.z*way.y)*size.z)/2
				var width := (absf(frame.x.x*way.y-frame.x.z*way.x)*size.x+absf(frame.z.x*way.y-frame.z.z*way.x)*size.z)/2
				if absf(d.cross(way))<width+0.45 and ahead>0 and ahead-reach<1.1+npc.cruise*0.25:
					a.patience = 1.0
	if a.patience>0 and a.clock>0.4:
		a.play("idle")
		return
	var late := a.crossing and open(traffic.lights,a.crossing)<1.0
	a.crossed = tick
	a.play("run" if late and a.haste>2 else "walk")
	if travel(a,a.goal,a.haste*0.8 if late else a.pace*1.4,dt):
		a.way = 1 if random.randf()<0.5 else -1
		join(a)

# People on the roadway, for the drivers of the traffic to see and respect.
func on_road() -> Array:
	var began := Time.get_ticks_usec()
	var list := []
	walkers.clear()
	stepped_off = false
	for a in alert:
		if not a.road:
			continue
		walkers.append(a)
		stepped_off = stepped_off or a.walked<look-1
		a.walked = look
		var facing := Vector2(sin(a.yaw),cos(a.yaw))
		# The space ahead of someone walking is taken too.
		var ahead := 0.9 if a.mode==Mode.CROSS else 0.2
		var center := a.place+facing*ahead
		var frame := Transform3D(Basis(Vector3.UP,a.yaw),Walks.ground(center)+Vector3.UP*0.9)
		list.append(Flow.Hazard.new(frame,Vector3(0.8,1.8,0.8+ahead*2),Vector3.ZERO,null))
	cost += Time.get_ticks_usec()-began
	return list

# --- animals ---------------------------------------------------------------

func hide_cat(a: Agent) -> void:
	a.mode = Mode.RUN
	a.clock = 0
	a.goal = a.perch
	a.wander = 1
	a.play("run")

# Pigeons: run from a slow car, take off before a fast one, and one bird that
# leaves takes the whole flock with it.
func flutter(a: Agent) -> void:
	for m in movers:
		if m.speed<0.8:
			continue
		var d := a.place-m.at
		var distance := d.length()
		var ahead := d.dot(m.dir)
		if distance>4.5+m.speed*0.75 or (ahead<-1 and distance>4.5):
			continue
		if absf(d.dot(m.side)-m.bend*ahead*ahead/2)>m.wide+3.5 and distance>5:
			continue
		if m.speed<3.5 and distance>3.2:
			if a.mode==Mode.STAND:
				a.mode = Mode.RUN
				a.clock = -1.2
				a.from = d.normalized().rotated(a.id%5*0.3-0.6)
				a.span = 0
			continue
		var fast := menace(a,m,1.0)<0.9
		for bird: Agent in flocks[int(a.along)]:
			if bird.mode==Mode.STAND or bird.mode==Mode.RUN and bird.span==0 or bird.mode==Mode.LAND and bird.lift<3:
				var flying := bird.mode==Mode.LAND
				bird.mode = Mode.FLY if flying else Mode.RUN
				bird.clock = -(0.0 if fast else 0.12+0.05*(bird.id%7))
				bird.span = 1
				var away := bird.place-m.at
				var side := signf(away.dot(m.side)-m.bend*ahead*ahead/2)
				bird.from = (m.side*(side if side!=0 else 1.0)+m.dir*0.35).normalized()
				if flying:
					bird.clock = 0
		return

# The loud noises that send the flocks up: crashes, the horns behind a car that is in the
# way and those of a vehicle shaved at speed. They are worked out here and not by the
# sound, which follows the pictures drawn: the match is the same on every device.
func listen(car: CharacterBody3D) -> void:
	for blast: Array in blasts:
		startle(blast[0],blast[1])
	blasts.clear()
	var driver := movers[0]
	var lost: float = pace-car.speed
	pace = car.speed
	if lost>5 and not fresh:
		startle(driver.at,6+26*clampf(lost/20,0.2,1))
	if look%10:
		return
	honked = maxi(0,honked-1)
	var behind: Body
	for npc: Body in flow.cars:
		var to := driver.at-Vector2(npc.position.x,npc.position.z)
		var away := to.length_squared()
		if away>170:
			continue
		if driver.speed<4 and npc.cruise<1.5:
			var way := Vector2(-npc.basis.z.x,-npc.basis.z.z)
			if to.dot(way)>0 and absf(to.cross(way))<2.4:
				behind = npc
		elif driver.speed>11 and away<21 and honked==0:
			honked = 15
			startle(driver.at,19)
	queued = queued+1 if behind else 0
	if queued>8:
		queued = -9
		startle(Vector2(behind.position.x,behind.position.z),19)

# Something has just been hit, by anybody.
func crash(npc: Body,relative: Vector3,origin: Vector3) -> void:
	var closing := maxf(0,relative.dot(Body.flat(npc.position-origin)))
	var place := origin.lerp(npc.position,0.5)
	blasts.append([Vector2(place.x,place.z),6+26*clampf(closing/(22.0 if npc.lane<0 else 18.0),0.2,1)])

# A loud noise sends up every flock that hears it. Returns how many birds left.
func startle(at: Vector2,reach: float) -> int:
	var count := 0
	for flock: Array in flocks:
		if flock[0].home.distance_squared_to(at)>reach*reach:
			continue
		for bird: Agent in flock:
			if bird.mode!=Mode.STAND and not (bird.mode==Mode.RUN and bird.span==0):
				continue
			bird.mode = Mode.RUN
			bird.clock = -0.05-0.05*(bird.id%7)
			bird.span = 1
			var away := bird.place-at
			bird.from = away.normalized() if away.length_squared()>0.01 else Vector2.RIGHT
			rouse(bird)
			count += 1
	return count

func scurry(a: Agent,dt: float) -> void:
	a.play("run")
	a.face(a.from,dt*14)
	var to := a.place+a.from*a.haste*1.7*dt
	if a.span>0 or a.home.distance_to(to)<2.4:
		a.place = to
	if a.clock>=0:
		if a.span>0:
			a.mode = Mode.FLY
			a.clock = 0
			a.speed = 2.5
			a.play("leap",random.randf_range(0.9,1.15))
		else:
			a.mode = Mode.GO
			a.goal = a.home
			a.after = Mode.STAND
			a.play("walk")

func fly(a: Agent,dt: float) -> void:
	a.clock += dt
	# Circles over the street, never over the buildings.
	var road := a.perch
	var facing := Vector2(sin(a.yaw),cos(a.yaw))
	if a.mode==Mode.FLY:
		var high := 5.0+a.id%5*0.6
		if movers[0].at.distance_squared_to(a.place)<250:
			# Clear of the camera that follows the car.
			high += 3.5
		a.lift = move_toward(a.lift,high,dt*(4.2 if a.lift<2.4 else 2.4))
		if a.clock<0.7:
			a.face(a.from,dt*9)
		else:
			var angle := a.id*0.7+a.clock*1.15
			a.face(road+Vector2(cos(angle),sin(angle))*(4.0+a.id%4)-a.place,dt*3.4)
		a.speed = move_toward(a.speed,6.5,dt*12)
		if a.clock>1.2:
			a.play("leap" if fmod(a.clock+a.id,2.4)<1.5 else "angry",0.75)
		var driver := movers[0]
		if a.clock>5+a.id%4*0.5 and (driver.at.distance_to(a.home)>19 or driver.speed<1 and driver.at.distance_to(a.home)>7):
			a.mode = Mode.LAND
			for m: Mover in known.values():
				if m.at.distance_squared_to(a.home)<30:
					# Wreckage where they used to eat: keep circling for a while.
					a.mode = Mode.FLY
					a.clock = 3.5
					break
	else:
		var gap := a.home-a.place
		var distance := gap.length()
		a.face(gap,dt*5)
		a.speed = move_toward(a.speed,clampf(distance*1.3,0.7,6.0),dt*9)
		a.lift = minf(move_toward(a.lift,distance*0.55,dt*2.6),a.lift)
		a.play("leap" if distance<2.6 else "angry",0.9)
		if distance<0.12+a.speed*dt and a.lift<0.12:
			a.place = a.home
			a.lift = 0
			a.speed = 0
			a.mode = Mode.STAND
			a.play(a.home_clip)
			return
		if distance<0.5:
			a.place += gap*minf(1,dt*4)
			a.lift = move_toward(a.lift,0,dt*1.2)
			return
	facing = Vector2(sin(a.yaw),cos(a.yaw))
	a.place += facing*a.speed*dt

# --- the last barrier ------------------------------------------------------

func drop(body: StaticBody3D) -> void:
	if body.collision_layer!=0:
		body.collision_layer = 0
		body.position = Vector3(0,-60,0)

# Solid shields around whoever is close to a flying wreck or piece of debris.
func cover() -> void:
	var used := 0
	for i in range(1,solid):
		var m := movers[i]
		if not m.body or m.speed<0.5 and m.low<0.5:
			continue
		for a in m.close:
			if used<SHIELDS and a.lift<2 and a.shielded!=tick:
				guard(a,shields[used])
				used += 1
	# Debris at rest may be kicked at any moment.
	if look%4==0:
		guarded.clear()
		if not rubble.is_empty():
			for a in alert:
				for m: Mover in debris(a.place):
					var near := m.half.length()+1.2
					if a.place.distance_squared_to(m.at)<near*near:
						guarded.append(a)
						break
	for a in guarded:
		if used<SHIELDS and a.lift<2 and a.shielded!=tick:
			guard(a,shields[used])
			used += 1
	for k in range(used,lent):
		drop(shields[k])
	lent = used

func guard(a: Agent,body: StaticBody3D) -> void:
	a.shielded = tick
	body.collision_layer = LAYER
	body.position = Walks.ground(a.place)+Vector3.UP*a.lift

# Something has just broken: its pieces start clear of whoever is beside it.
func scatter(npc: Body) -> void:
	for i in npc.fragments.size():
		var m := Mover.new()
		m.body = npc.fragments[i]
		outline(m,m.body.global_transform,npc.parts[i].size,m.body.global_position.y)
		for a in agents:
			if a.place.distance_squared_to(m.at)<25:
				rouse(a)
				if inside(a,m,a.place,a.radius+0.1):
					push_off(a,m,0.1)

func inside(a: Agent,m: Mover,at: Vector2,margin: float) -> bool:
	if a.lift>m.high+m.rise or a.lift+a.height<m.low-m.rise:
		return false
	var d := at-m.at
	return absf(d.dot(m.axis_x))<m.half.x+margin and absf(d.dot(m.axis_z))<m.half.y+margin

# Whatever the prediction missed is settled here, before anything is drawn:
# the person is moved out of the way or, if there is no way out, the car stops.
func protect(car: CharacterBody3D,before: Transform3D) -> void:
	var pushed: Array[Mover] = []
	for i in range(1,movers.size()):
		if apart(movers[i]):
			pushed.append(movers[i])
	for m in pushed:
		apart(m)
	var driver := movers[0]
	var limit := INF
	for a in alert:
		if a.awake<=tick or a.mode in ABOARD:
			continue
		if a.place.distance_squared_to(driver.at)<9 and inside(a,driver,a.place,a.radius):
			if driver.speed<0.5:
				if not vacant(a,clear_spot(a,driver),driver) and not rescue(a,driver,1.7) and pressed(a,before):
					hold(car,before)
				elif inside(a,driver,a.place,a.radius):
					step_back(a,driver)
			elif not rescue(a,driver,0.95):
				hold(car,before)
		if a.cornered:
			var gap := (a.place-driver.at).dot(driver.dir)-driver.long-a.radius
			if gap>-0.5:
				limit = minf(limit,sqrt(70*maxf(0,gap-0.35)))
	# Someone moved away from the car may have met wreckage: now it gives way.
	for turn in 2:
		var touched := false
		for i in range(1,solid):
			var m := movers[i]
			if m.body and not m.close.is_empty():
				# It still moves in this step, after this check.
				for a in m.close:
					if inside(a,m,a.place,a.radius+m.drift):
						push_off(a,m,m.drift)
						touched = true
		if not touched:
			break
	# A long piece between two people may have no room for that much margin.
	for turn in 2:
		var touched := false
		for i in range(1,solid):
			var m := movers[i]
			if m.body:
				for a in m.close:
					if inside(a,m,a.place,a.radius) and not rescue(a,m,1.0):
						push_off(a,m)
						touched = true
		if not touched:
			break
	for a in shoved:
		for m: Mover in debris(a.place):
			if inside(a,m,a.place,a.radius):
				push_off(a,m)
	shoved.clear()
	if driver.speed>limit:
		# No way out for somebody ahead: the car gives in.
		var slow := limit/driver.speed
		car.velocity.x *= slow
		car.velocity.z *= slow
		car.speed = limit

# Was it the car that came closer in this step?
func pressed(a: Agent,before: Transform3D) -> bool:
	var m := Mover.new()
	outline(m,before,Vector3(girth.x*2,height,girth.y*2),before.origin.y+height/2)
	return not inside(a,m,a.last,a.radius)

# True when the thing itself had to be moved, which may have put it over others.
func apart(m: Mover) -> bool:
	var moved := false
	for a in m.close:
		if m.rail and m.speed>0.5 and a.lift<m.high and a.road:
			brake(a,m)
		if m.speed<0.5:
			if inside(a,m,a.place,a.radius+0.12):
				if m.rail:
					make_room(a,m)
				elif vacant(a,clear_spot(a,m),m):
					step_back(a,m)
				elif inside(a,m,a.place,a.radius):
					push_off(a,m)
					moved = true
		elif inside(a,m,a.place,a.radius) and not rescue(a,m,1.0):
			if m.rail:
				retreat(m)
			else:
				push_off(a,m)
			moved = true
	return moved

# Somebody jumped in front of the traffic: the driver stamps on the brake.
func brake(a: Agent,m: Mover) -> void:
	var d := a.place-m.at
	var gap := d.dot(m.dir)-m.long-a.radius
	if gap>-0.5 and absf(d.dot(m.side))<m.wide+a.radius+0.15:
		m.rail.cruise = minf(m.rail.cruise,sqrt(40*maxf(0,gap-0.4)))

# Last resort for traffic: undo the movement of this step and stay there.
func retreat(m: Mover) -> void:
	var npc := m.rail
	npc.distance -= npc.stride
	npc.stride = 0
	npc.cruise = 0
	npc.next_slot = flow.slot(npc)
	npc.transform = npc.next_slot
	npc.motion = Vector3.ZERO
	beside(m,npc)
	m.pinned = Vector3.INF
	m.speed = 0

# Debris with nowhere to send the person: it is the debris that moves.
func push_off(a: Agent,m: Mover,margin := 0.0) -> void:
	if not is_instance_valid(m.body):
		return
	var d := a.place-m.at
	var x := d.dot(m.axis_x)
	var z := d.dot(m.axis_z)
	var deep_x := m.half.x+a.radius+margin+0.04-absf(x)
	var deep_z := m.half.y+a.radius+margin+0.04-absf(z)
	var back := -m.axis_x*deep_x*(1 if x>=0 else -1) if deep_x<deep_z else -m.axis_z*deep_z*(1 if z>=0 else -1)
	m.at += back
	m.body.global_position += Vector3(back.x,0,back.y)
	if m.still:
		# It may settle somewhere else: look at it again.
		m.nudged = true
		m.body.sleeping = false
	var normal := back.normalized()
	var toward := Vector2(m.body.linear_velocity.x,m.body.linear_velocity.z).dot(normal)
	if toward<0:
		m.body.linear_velocity -= Vector3(normal.x,0,normal.y)*toward*1.3

func rescue(a: Agent,m: Mover,most: float) -> bool:
	var d := a.place-m.at
	var x := d.dot(m.axis_x)
	var z := d.dot(m.axis_z)
	var out_x := m.half.x+a.radius+0.03
	var out_z := m.half.y+a.radius+0.03
	var exits := [
		m.axis_x*((out_x if x>=0 else -out_x)-x),
		m.axis_z*((out_z if z>=0 else -out_z)-z),
		m.axis_x*((-out_x if x>=0 else out_x)-x)]
	if absf(exits[1].length())<absf(exits[0].length()):
		exits = [exits[1],exits[0],exits[2]]
	for exit: Vector2 in exits:
		# Farther than an arm's length would look like vanishing.
		if exit.length()>most or way_out(a.place,a.place+exit)<0.97:
			continue
		if not vacant(a,a.place+exit,m):
			continue
		if m.player:
			rescues += 1
			shift = maxf(shift,exit.length())
		a.place += exit
		shoved.append(a)
		a.from = a.place
		var further := a.place+exit.normalized()*0.7
		a.goal = a.place+exit.normalized()*0.7*maxf(0,way_out(a.place,further)-0.1)
		if a.kind==Kind.BIRD:
			a.lift = maxf(a.lift,0.4)
			a.mode = Mode.FLY
			a.play("leap")
		elif a.mode!=Mode.DODGE:
			free_corner(a)
			a.mode = Mode.DODGE
			a.span = 0.3
			a.clock = 0
			a.patience = 1.0 if m.player else 0.0
			a.play("leap",1.9)
		return true
	return false

func vacant(a: Agent,at: Vector2,but: Mover) -> bool:
	for m in movers:
		if m!=but and m.at.distance_squared_to(at)<64 and inside(a,m,at,a.radius):
			return false
	for m: Mover in debris(at):
		if m!=but and inside(a,m,at,a.radius):
			return false
	return true

# The nearest place beside something.
func clear_spot(a: Agent,m: Mover) -> Vector2:
	var d := a.place-m.at
	var x := d.dot(m.axis_x)
	var z := d.dot(m.axis_z)
	if m.half.x-absf(x)<m.half.y-absf(z):
		x = (m.half.x+a.radius+0.13-absf(x))*(1 if x>=0 else -1)
		return a.place+m.axis_x*x
	z = (m.half.y+a.radius+0.13-absf(z))*(1 if z>=0 else -1)
	return a.place+m.axis_z*z

# Beside something that stands still. Squeezed against something else, it is
# better to leave by the side.
func make_room(a: Agent,m: Mover) -> void:
	if vacant(a,clear_spot(a,m),m) or not rescue(a,m,1.7):
		step_back(a,m)

# Walked into something that is standing still.
func step_back(a: Agent,m: Mover) -> void:
	var d := a.place-m.at
	a.place = clear_spot(a,m)
	shoved.append(a)
	if a.kind==Kind.BIRD:
		if a.lift<0.1 and a.mode!=Mode.STAND:
			# Somebody parked on the landing spot: another lap.
			a.mode = Mode.FLY
			a.from = d.normalized()
			a.yaw = atan2(d.x,d.y)
			a.clock = 0
			a.play("leap")
	elif a.mode==Mode.DODGE or a.mode==Mode.RUN:
		a.from = a.place
		a.goal = a.place
	elif a.mode==Mode.WALK and not a.owner:
		a.way = -a.way
		join(a,1.5)
	elif a.mode==Mode.GO:
		if a.after==Mode.WALK:
			a.way = -a.way
			join(a,1.5)
		else:
			a.mode = Mode.PAUSE
			a.clock = 0
			a.play("idle")

func hold(car: CharacterBody3D,before: Transform3D) -> void:
	holds += 1
	car.transform = before
	car.velocity = Vector3.ZERO
	car.speed = 0
	outline(movers[0],before,Vector3(girth.x*2,height,girth.y*2),before.origin.y+height/2)
	movers[0].speed = 0
	for a in alert:
		if a.awake>tick and not a.mode in ABOARD and a.place.distance_squared_to(movers[0].at)<9 and inside(a,movers[0],a.place,a.radius):
			if inside(a,movers[0],a.last,a.radius):
				make_room(a,movers[0])
			else:
				a.place = a.last
