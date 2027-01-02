extends Node3D
# People and animals of the neighbourhood: who they are, where they go, and the rule above
# all others - nobody is ever hurt. They get out of the way when a vehicle is some two
# metres from them; without room or time for that it goes through them. There is no solid
# body here: nothing slows a vehicle down, and nothing pushes a person.
const Agent = preload("agent.gd")
const Kind = Agent.Kind
const Mode = Agent.Mode
const Walks = preload("walks.gd")
const Space = preload("space.gd")
const Cast = preload("cast.gd")
const Flow = preload("../flow.gd")
const Tiers = preload("../tiers.gd")
const Body = preload("../traffic_body.gd")
const Furniture = preload("../gataki/furniture.gd")
const Signals = preload("../signals.gd")
const Soil = preload("../soil.gd")
const Streets = preload("../streets.gd")
const Company = preload("../surveyor.gd").Scene
const SEED := 2126
const ELDERS := ["grandpa","grandma"]
const KIDS := ["boy","girl"]
const CELL := 8.0
# Metres that a vehicle has yet to cover when somebody starts to get out of its way.
const REACT := 2.0
# Ordinary traffic is looked at every so many looks, as far as this from the player, and
# the vehicles that people have to walk around are listed again every so many.
const TURNS := 3
const SIGHT := 80.0
const HALT := 6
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
# In the squares the flocks are big. Their kind of scene is told apart here and not in the
# map: it is a place for pigeons with the points of a square beside it.
const PLAZAS := 5
const PLAZA_BIRDS := 30
const PLAZA := 100
# A pigeon takes off when the player comes this near, however slowly.
const FLEE := 7.0
const NOTHING := []
# People are drawn up to Cast.RANGE metres away. Beyond that nobody sees them
# come and go; closer they only do it behind a wall or outside of the view.
const EDGE := Cast.RANGE-6
const GONE := Cast.RANGE+14
# Memory limits for recently passed walkers/animals and scenes.
const MAX_ROAMER_MEMO := 200
const MAX_SCENE_MEMO := 80
# Those who stroll look for company in stretches of the sidewalk this long.
const STRETCH := 12
const SLICE := 20
# Whoever is doing one of these is never simulated in long steps.
const SWIFT := [Mode.DODGE,Mode.RUN,Mode.FLY,Mode.LAND,Mode.COME,Mode.IN,Mode.OUT]
# Getting in or out: part of the car for a moment.
const ABOARD := [Mode.IN,Mode.OUT]
const BOARDING := 0.5
# Those who can, open-door style: seconds to get in and out, and how far from the seat
# they stand beside the car. The same numbers as in art/gente/src/mocap.py.
const ENTER := 1.5
const LEAVE := 1.6
const ABEAM := 1.0
# Benches: how far in front of the seat one stands.
const AHEAD := 0.44
const BENCHES := 14
# Those who take rides or hand over orders, see work/shift.gd.
# How often somebody who passes by goes into a square, onto the shared roadway or into a
# shop, and how many of those who arrive come out of one.
const DROP_IN := {square=0.2,shared=0.4,shop=0.05}
const FROM_SHOPS := 0.3
# What they do now and then for no reason at all, away from any vehicle: how often, in
# seconds of each person, and how far it takes them, in metres for somebody 1.78 m tall
# (the same as in art/gente/src/motion.py).
const ANTICS := {trip=[700.0,0.75],tumble=[420.0,1.9],hop=[150.0,0.0]}
const FARES := ["director","clerk","cook","uncle","tourist","student","cook","musician","grandma","skater","uncle","runner","grandpa","wheels"]
# Room that the car of the player takes besides its own size, mirrors included.
const MARGIN := Vector2(0.205,0.08)
signal shouted(agent: Agent,group: String)
# For vehicles with doors: the one at that side (-1 or 1) and that far back opens or shuts.
signal door_moved(side: float,back: float,open: bool)

# Anything that moves and could reach a living being.
# Side of a square of the grid for finding another way, and the room around it.
const STEP_GRID := 0.45
const DETOUR_ROOM := 5.0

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
	# Bottom and top above the ground, and how fast it goes up.
	var low: float
	var high: float
	var climb := 0.0
	var player := false
	# Wreckage at rest: where it lies and the cells of the map it touches.
	var still := false
	var calm := 0
	var pinned: Vector3
	var cells: Array[Vector2i] = []
	var checked := 0

# People and animals with something to do in one place.
class Scene:
	var kind: int
	var members: Array[Agent] = []
	# For each of them: [along the sidewalk, towards the buildings, facing, clip]
	var places := []
	var spot: Streets.Spot

class RoamerMemo:
	var agent: Agent
	var place: Vector2
	var yaw: float
	var mode: int
	var loop: int
	var along: float
	var way: int
	var lane: float
	var want_lane: float
	var ground: int
	var path: PackedInt64Array
	var leg: int
	var leaving: bool
	var wary: bool
	var home: Vector2
	var home_yaw: float
	var home_clip: String
	var gait: String
	var frame: float
	var wander: float
	var has_pet := false
	var pet_place: Vector2
	var pet_yaw: float
	var pet_frame: float
	var pet_mode: int
	var expires_at := 0.0

class SceneMemo:
	var scene: Scene
	var spot: Streets.Spot
	var expires_at := 0.0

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
var scenes: Array[Scene] = []
# Whoever walks the streets: people and stray dogs, not their pets.
var roamers: Array[Agent] = []
var pets := {}
# Recent locations for passed-by roamers and scenes.
var roamer_memory := {} # agent.id -> RoamerMemo
var scene_memory := {} # spot.id -> SceneMemo
# Who turns up at a gathering of supporters, and where it is while there is one.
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
var fresh := true
var turning := 0.0
var last_yaw := 0.0
# Half width and half length of the car of the player, and its height.
var girth := Vector2(1.13,2.13)
var height := 1.6
# Index 0 is always the player.
var movers: Array[Mover] = []
# The one that stands for each vehicle of ordinary traffic in turn.
var guide := Mover.new()
# Vehicles at rest or nearly so, in each square of CELL metres.
var halts := {}
# Who is in each square of CELL metres. Everybody is moved to another as they walk.
var grid := {}
# Beyond this from the player, strolls take steps twice as long.
const REMOTE := 55.0
# How far behind the wall of a shop people disappear.
# From afar people are drawn up to 0.9 m behind where they are.
const DEPTH := 1.0
# People strolling along each stretch of sidewalk, and the same list being put
# together again.
var strollers := {}
var roll := {}
# The few in or near danger. Only these are simulated at every step.
var alert: Array[Agent] = []
# Where people have just jumped to, so that the next one picks another spot.
var landings: Array[Vector2] = []
# Every loose wreck and fragment; those at rest are also in the map of rubble,
# where only somebody who walks by looks for them.
var known := {}
var rubble := {}
var flow: Flow
var ball := PhysicsShapeQueryParameters3D.new()
# Microseconds spent, read and cleared by metrics.gd.
var cost := 0
var paint_cost := 0
# People and animals that got out of the way of the player.
var dodges := 0
# Where more people are than elsewhere, around the player: how many until each square
# and its places. And the part of those who arrive that go there. See grounds.gd.
var draws := []
var pull := 0.0
# Shared roadway just beyond the view in the direction of travel (ground, node).
var approaching: Array[Vector2i] = []
# Doors of shops within sight.
var shops: Array[Vector2i] = []
var doorways := preload("doorways.gd").new()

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
	add_child(doorways)
	for a in agents:
		a.tag = a.look+a.height*0.1+(0.25 if a.kind==Kind.SEAT else 0.0)
	cast.setup(agents)
	if Walks.streets:
		reset()

func create(title: String) -> Agent:
	var a := Agent.new()
	a.id = agents.size()
	a.name = title
	var kin: Array = Cast.KIN.get(title,[title])
	a.type = names[kin[a.id%kin.size()]]
	var data: Dictionary = types[a.type]
	a.clips = data.clips
	a.height = data.height
	a.look = Cast.dressed(title,data.look,data.look+random.randi()%int(data.looks),a.id)
	a.pace = a.clips.walk[4]/(a.clips.walk[1]/a.clips.walk[2])*random.randf_range(0.94,1.1)
	a.haste = a.clips.run[4]/(a.clips.run[1]/a.clips.run[2])
	a.warning = random.randf_range(1.0,1.45)
	a.sway = Vector2.from_angle(random.randf()*TAU)*random.randf()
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
	var talkers := ["director","clerk","student","skater","tourist","runner","musician","courier","cook","uncle","grandma","grandpa","bigman","bigwoman","neighbor","neighborwoman","bigman","bigwoman","bigman","bigwoman"]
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
			var third := "phone" if n%4==0 and types[names[who]].clips.has("phone") else "idle"
			var doing := "talk" if i<2 else third
			# Some groups argue, others spar without touching, and in a few somebody dances.
			var mood: String = "argue" if n%6==2 and i<2 else ("fight" if n%12==5 and i<2 else ("dance" if n%8==3 and i==1 else ""))
			if types[names[who]].clips.has(mood):
				doing = mood
				away = 0.85 if mood=="fight" else away
			act(talk,who,cos(angle)*away,sin(angle)*away,atan2(-cos(angle),-sin(angle)),doing)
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
	var cast_list := ["clerk","director","tourist","student","skater","runner","musician","courier","cook","uncle","boy","girl","grandpa","grandma","wheels","police","policewoman","fan","fanwoman","bigman","bigwoman","neighbor","neighborwoman","police","policewoman","bigman","bigwoman","bigman","bigwoman"]
	for n in WALKERS:
		var a := create(cast_list[(n+n/15*4)%cast_list.size()])
		a.way = 1 if n%2 else -1
		roamers.append(a)
		# One in ten takes a dog for a walk.
		if n>=pets.size()*10+3 and a.kind==Kind.PERSON and not a.name in KIDS and a.name!="police" and a.name!="policewoman":
			var pet := create("dog" if pets.size()%2 else "pup")
			pet.owner = a
			pets[a] = pet
	for n in STRAYS:
		var dog := create("dog")
		dog.way = 1 if n%2 else -1
		roamers.append(dog)
	for title: String in FARES:
		fares.append(create(title))
	# People on the benches of the squares and sidewalks, some in pairs. They come last and
	# are chosen without chance, so that everybody else turns out the same with or without.
	var sitters := talkers.filter(func(n): return types[names[n]].clips.has("sit"))
	for n in BENCHES:
		var bench := stage(Body.Kind.BENCH)
		for i in (2 if n%3==0 else 1):
			act(bench,sitters[(n*5+i*3)%sitters.size()],-0.4 if i==0 else 0.4,0.0,0.0,"sit")
	# The flocks of the squares come last, so that everybody else turns out the same.
	for n in PLAZAS:
		var flock := stage(PLAZA)
		for i in PLAZA_BIRDS:
			var out := 0.2+0.45*sqrt(i)
			act(flock,"pigeon",cos(i*2.4)*out,sin(i*2.4)*out,fposmod(i*1.7,TAU),"wait" if i%3 else "idle").along = flocks.size()
		flocks.append(flock.members)

# --- where they are now -----------------------------------------------------

func leave(a: Agent) -> void:
	free_corner(a)
	a.settle(Vector2(90000+a.id*20,90000),0,Mode.AWAY)
	file(a)

func unnoticed(at: Vector2) -> bool:
	return at.distance_to(focus)>EDGE or not town or not town.watched(Walks.ground(at))

# Puts somebody nearby, on a sidewalk or in a square. False when that place will not do.
func deal(a: Agent,road := Vector2i(-1,-1)) -> bool:
	var found := road
	var ground := road.x
	if ground<0 and a.kind!=Kind.DOG and random.randf()<pull:
		var place := drawn_place()
		if place.z==0:
			ground = place.x
		found = Vector2i(place.x,place.y)
	elif ground<0:
		var away := sqrt(random.randf_range(0.01,1))*(GONE-4)
		var angle := random.randf()*TAU
		if movers and movers[0].speed>6 and random.randf()<0.6:
			# On the move, those just ahead of the view are the ones who will be met.
			away = random.randf_range(EDGE,GONE-4)
			angle = movers[0].dir.angle()+random.randf_range(-1.2,1.2)
		found = Walks.streets.walk_near(focus+Vector2.from_angle(angle)*away,12)
	if ground>=0 and not fits(a,ground):
		return false
	if ground<0 and (found.x<0 or walks.shut(found.x,found.y) or walks.shut(found.x,found.y+a.way*3)):
		return false
	var lane: float = ([1,3] if a.way>0 else [0,2])[random.randi()%2]
	var spot := walks.spot(found.x,found.y,lane) if ground<0 else beside_node(a,ground,found.y)
	if not opportune(spot,ground<0) or not unnoticed(spot):
		return false
	free_corner(a)
	var ahead := walks.spot(found.x,found.y+a.way*0.5,lane)-spot if ground<0 else Vector2.from_angle(random.randf()*TAU)
	a.settle(spot,atan2(ahead.x,ahead.y),Mode.WALK)
	equip(a,0.22,0.12+pull*0.3)
	a.frame = random.randf()*a.frames
	if ground<0:
		a.loop = found.x
		a.along = found.y
		a.lane = lane
		a.want_lane = lane
		if a.kind==Kind.DOG:
			a.wander = random.randf_range(6,20)
		strollers.get_or_add(Vector2i(a.loop,int(a.along)/STRETCH),[]).append(a)
	else:
		enter(a,ground,found.y)
	file(a)
	if pets.has(a):
		var pet: Agent = pets[a]
		pet.settle(spot-ahead.normalized()*0.6,a.yaw,Mode.WALK)
		pet.loop = a.loop
		file(pet)
	return true

# Is it neither too close nor too far, and is there nobody and nothing there?
func opportune(spot: Vector2,sidewalk: bool) -> bool:
	var away := spot.distance_to(focus)
	if away<9 or away>GONE or sidewalk and Walks.on_road(spot):
		return false
	var cell := Vector2i((spot/CELL).floor())
	for x in range(cell.x-1,cell.x+2):
		for y in range(cell.y-1,cell.y+2):
			for other: Agent in grid.get(Vector2i(x,y),NOTHING):
				if other.place.distance_squared_to(spot)<2.6:
					return false
	for m in movers:
		if m.at.distance_squared_to(spot)<64:
			return false
	return debris(spot).is_empty()

# What there is around the player: the places that draw people and the shops.
func sight() -> void:
	draws.clear()
	shops.clear()
	approaching.clear()
	var total := 0.0
	var map := Walks.streets
	if movers and movers[0].speed>2:
		for g in map.grounds:
			if not g.shared:
				continue
			for i in g.nodes.size():
				var delta := g.nodes[i]-focus
				var away := delta.length_squared()
				if away>=Cast.RANGE*Cast.RANGE and away<GONE*GONE and delta.dot(movers[0].dir)>Cast.RANGE*0.7:
					approaching.append(Vector2i(g.id,i))
	var reach := GONE-4
	for x in range(floori((focus.x-reach)/map.CELL),floori((focus.x+reach)/map.CELL)+1):
		for y in range(floori((focus.y-reach)/map.CELL),floori((focus.y+reach)/map.CELL)+1):
			var cell := Vector2i(x,y)
			if ((Vector2(cell)+Vector2.ONE/2)*map.CELL).distance_to(focus)>reach:
				continue
			if map.draws.has(cell):
				total += map.draws[cell][0]
				draws.append([total,map.draws[cell][1]])
			shops.append_array(map.shop_cells.get(cell,NOTHING))
	pull = minf(0.75,total/WALKERS)
	doorways.show_shops(map,shops)

func drawn_place() -> Vector3i:
	var much: float = random.randf()*draws[-1][0]
	for d: Array in draws:
		if much<=d[0]:
			return d[1][random.randi()%d[1].size()]
	return draws[-1][1][0]

# Out of a shop, in sight of everybody.
func come_out(a: Agent) -> bool:
	if shops.is_empty() or a.kind!=Kind.PERSON or pets.has(a):
		return false
	var at := shops[random.randi()%shops.size()]
	var inward := walks.inward(at.x,at.y)
	var wall: Vector2 = Walks.streets.loops[at.x].shops[at.y]
	var lane := random.randi_range(1,3)
	var to := walks.spot(at.x,at.y,lane)
	if not opportune(wall-inward*0.5,true) or to.distance_to(focus)>EDGE-10:
		return false
	free_corner(a)
	a.settle(wall+inward*DEPTH,atan2(-inward.x,-inward.y),Mode.GO)
	a.loop = at.x
	a.along = at.y
	a.lane = lane
	a.want_lane = lane
	a.goal = to
	a.after = Mode.WALK
	equip(a,0.1,0.7)
	a.play("walk")
	file(a)
	return true

# Some look at their phones as they walk and others carry a bag.
func equip(a: Agent,phones: float,bags: float) -> void:
	var luck := random.randf()
	if luck<phones and a.clips.has("text"):
		a.gait = "text"
	elif luck>=phones and luck<phones+bags and a.clips.has("carry"):
		a.gait = "carry"
	if a.mode==Mode.WALK:
		a.start(a.gait)

# How somebody stands while they wait.
func stance(a: Agent) -> String:
	if a.clips.has("phone") and (a.gait=="text" or a.gait=="walk" and random.randf()<0.25):
		return "phone"
	return "wait" if random.randf()<0.5 else "idle"

func _snapshot_roamer(a: Agent) -> RoamerMemo:
	if a.mode==Mode.AWAY or a.owner or a.fixed or a.mode in ABOARD:
		return null
	var m := RoamerMemo.new()
	m.agent = a
	m.place = a.place
	m.yaw = a.yaw
	m.loop = a.loop
	m.along = a.along
	m.way = a.way
	m.lane = a.lane
	m.want_lane = a.want_lane
	m.ground = a.ground
	m.path = a.path.duplicate()
	m.leg = a.leg
	m.leaving = a.leaving
	m.wary = a.wary
	m.home = a.home
	m.home_yaw = a.home_yaw
	m.home_clip = a.home_clip
	m.gait = a.gait
	m.frame = a.frame
	m.wander = a.wander
	if a.mode==Mode.ROAM and a.ground>=0:
		m.mode = Mode.ROAM
	elif a.mode==Mode.STAND and a.kind==Kind.DOG:
		m.mode = Mode.STAND
	else:
		m.mode = Mode.WALK
		if Walks.on_road(m.place) and Walks.streets and a.loop>=0 and a.loop<Walks.streets.loops.size():
			m.place = walks.spot(a.loop,a.along,a.lane)
			m.ground = -1
	if pets.has(a):
		var pet: Agent = pets[a]
		if pet.mode!=Mode.AWAY:
			m.has_pet = true
			m.pet_place = pet.place
			m.pet_yaw = pet.yaw
			m.pet_frame = pet.frame
			m.pet_mode = Mode.WALK
	m.expires_at = Agent.now+Tiers.MEMORY
	return m

func _store_roamer_memo(m: RoamerMemo) -> void:
	if not m:
		return
	if not roamer_memory.has(m.agent.id) and roamer_memory.size()>=MAX_ROAMER_MEMO:
		var oldest_id := -1
		var oldest_exp := INF
		for id: int in roamer_memory:
			var other: RoamerMemo = roamer_memory[id]
			if other.expires_at<oldest_exp:
				oldest_exp = other.expires_at
				oldest_id = id
		if oldest_id>=0:
			roamer_memory.erase(oldest_id)
	roamer_memory[m.agent.id] = m

func _restore_roamer(m: RoamerMemo) -> void:
	var a := m.agent
	free_corner(a)
	a.settle(m.place,m.yaw,m.mode)
	a.loop = m.loop
	a.along = m.along
	a.way = m.way
	a.lane = m.lane
	a.want_lane = m.want_lane
	a.ground = m.ground
	a.path = m.path.duplicate()
	a.leg = m.leg
	a.leaving = m.leaving
	a.wary = m.wary
	a.home = m.home
	a.home_yaw = m.home_yaw
	a.home_clip = m.home_clip
	a.gait = m.gait
	a.frame = m.frame
	a.wander = m.wander
	if a.mode==Mode.ROAM and a.ground>=0 and a.ground<Walks.streets.grounds.size():
		var g := Walks.streets.grounds[a.ground]
		var idx: int = int(a.path[clampi(a.leg,0,a.path.size()-1)]) if not a.path.is_empty() else 0
		a.goal = beside_node(a,a.ground,clampi(idx,0,g.nodes.size()-1))
		a.start(a.gait)
	elif a.mode==Mode.WALK:
		a.start(a.gait)
		if a.ground<0:
			strollers.get_or_add(Vector2i(a.loop,int(a.along)/STRETCH),[]).append(a)
	else:
		a.start(a.home_clip)
	file(a)
	if m.has_pet and pets.has(a):
		var pet: Agent = pets[a]
		pet.settle(m.pet_place,m.pet_yaw,m.pet_mode)
		pet.loop = a.loop
		pet.frame = m.pet_frame
		file(pet)

func _spot_free_of_movers(spot: Vector2) -> bool:
	for mv in movers:
		if mv.at.distance_squared_to(spot)<64:
			return false
	return debris(spot).is_empty()

func recall_roamers() -> void:
	if roamer_memory.is_empty():
		return
	var restored := 0
	var max_dist_sq := GONE*GONE
	for id: int in roamer_memory.keys():
		var m: RoamerMemo = roamer_memory[id]
		if m.expires_at<=Agent.now:
			roamer_memory.erase(id)
			continue
		if restored>=3:
			continue
		var dist_sq := m.place.distance_squared_to(focus)
		if dist_sq>=max_dist_sq or dist_sq<81.0:
			continue
		if not unnoticed(m.place) or not _spot_free_of_movers(m.place):
			continue
		if m.has_pet and not unnoticed(m.pet_place):
			continue
		var a := m.agent
		if a.mode==Mode.AWAY:
			_restore_roamer(m)
			roamer_memory.erase(id)
			restored += 1
		elif a.place.distance_squared_to(m.place)>16.0 and unnoticed(a.place) and (not pets.has(a) or unnoticed(pets[a].place)):
			if a.place.distance_squared_to(focus)>dist_sq+100.0:
				_restore_roamer(m)
				roamer_memory.erase(id)
				restored += 1

func _remember_scene(scene: Scene) -> void:
	if not scene.spot:
		return
	var spot_id := scene.spot.id
	if not scene_memory.has(spot_id) and scene_memory.size()>=MAX_SCENE_MEMO:
		var oldest_id := -1
		var oldest_exp := INF
		for id: int in scene_memory:
			var other: SceneMemo = scene_memory[id]
			if other.expires_at<oldest_exp:
				oldest_exp = other.expires_at
				oldest_id = id
		if oldest_id>=0:
			scene_memory.erase(oldest_id)
	var m := SceneMemo.new()
	m.scene = scene
	m.spot = scene.spot
	m.expires_at = Agent.now+Tiers.MEMORY
	scene_memory[spot_id] = m

# People too far away start again somewhere closer, a couple at a time.
func renew() -> void:
	recall_roamers()
	# In a slow car nobody is left behind: there is no hurry to deal the others.
	var tried := movers[0].speed<4 and look%6>0
	var hold_sq := (GONE+40.0)*(GONE+40.0)
	for k in 3:
		var a := roamers[(look*3+k)%roamers.size()]
		# Refill the street ahead as we leave people behind. Random places around
		# the car alone tend to fill the part of the street already passed.
		if not tried and not approaching.is_empty():
			var behind := a.mode in [Mode.WALK,Mode.ROAM] and (a.place-focus).dot(movers[0].dir)<-EDGE
			if a.mode==Mode.AWAY or behind and unnoticed(a.place):
				var snap := _snapshot_roamer(a) if behind else null
				if deal(a,approaching[random.randi()%approaching.size()]):
					if snap:
						_store_roamer_memo(snap)
					tried = true
					continue
		if a.place.distance_squared_to(focus)<GONE*GONE:
			continue
		if a.mode!=Mode.AWAY and unnoticed(a.place) and (not pets.has(a) or unnoticed(pets[a].place)):
			_store_roamer_memo(_snapshot_roamer(a))
			leave(a)
			if pets.has(a):
				leave(pets[a])
		if a.mode==Mode.AWAY and not tried:
			var memo: RoamerMemo = roamer_memory.get(a.id)
			if memo and memo.expires_at>Agent.now and memo.place.distance_squared_to(focus)<hold_sq:
				continue
			tried = true
			if random.randf()<FROM_SHOPS and come_out(a):
				continue
			for attempt in 4:
				if deal(a):
					break
	if look%20==0:
		arrange()
		sight()
	if look%90==0:
		trade()

# The scenes go to the closest places that suit them, recalling recently passed ones first.
func arrange() -> void:
	for id: int in scene_memory.keys():
		if scene_memory[id].expires_at<=Agent.now:
			scene_memory.erase(id)
	var free := {}
	for scene in scenes:
		if scene.spot and scene.spot.at.distance_to(focus)>GONE and scene.members.all(func(a): return unnoticed(a.place)):
			_remember_scene(scene)
			scene.spot.host = null
			scene.spot = null
			for a in scene.members:
				leave(a)
		if not scene.spot:
			free.get_or_add(scene.kind,[]).append(scene)
	var near := Walks.streets.spots_near(focus,GONE).filter(func(s): return not s.host)
	near.sort_custom(func(p,q): return p.at.distance_squared_to(focus)<q.at.distance_squared_to(focus))
	var hold_sq := (GONE+40.0)*(GONE+40.0)
	if not scene_memory.is_empty():
		for s: Streets.Spot in near:
			if not scene_memory.has(s.id):
				continue
			if s.host:
				scene_memory.erase(s.id)
				continue
			if s.at.distance_to(focus)<7 or not unnoticed(s.at) or littered(s.at):
				continue
			var memo: SceneMemo = scene_memory[s.id]
			var sc: Scene = memo.scene
			if not sc.spot:
				if free.has(sc.kind):
					free[sc.kind].erase(sc)
				set_scene(sc,s)
				scene_memory.erase(s.id)
			elif sc.spot.at.distance_squared_to(focus)>s.at.distance_squared_to(focus)+100.0 and sc.members.all(func(a): return unnoticed(a.place)):
				_remember_scene(sc)
				sc.spot.host = null
				sc.spot = null
				for a in sc.members:
					leave(a)
				set_scene(sc,s)
				scene_memory.erase(s.id)
	if free.is_empty():
		return
	var pinned := {}
	for memo: SceneMemo in scene_memory.values():
		if memo.spot.at.distance_squared_to(focus)<hold_sq:
			pinned[memo.scene] = true
	for s: Streets.Spot in near:
		var wanted: int = PLAZA if s.kind==Company.FLOCK and in_square(s.at) else s.kind
		if s.host or not free.has(wanted) or free[wanted].is_empty() or s.at.distance_to(focus)<7 or not unnoticed(s.at) or littered(s.at):
			continue
		var pool: Array = free[wanted]
		var picked: Scene = null
		for i in range(pool.size()-1,-1,-1):
			if not pinned.has(pool[i]):
				picked = pool[i]
				pool.remove_at(i)
				break
		if not picked:
			picked = pool.pop_back()
		set_scene(picked,s)

func in_square(at: Vector2) -> bool:
	for g: Streets.Ground in Walks.streets.grounds:
		if not g.shared:
			for p: Vector2 in g.nodes:
				if p.distance_squared_to(at)<16.0:
					return true
	return false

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
		if scene.kind==Body.Kind.BENCH:
			# The bench of the kit has its back on its own -z; the plain one of boxes, that
			# stands in for it without the kit, on +z. Whoever sits looks away from the back.
			var kit := Furniture.enabled and Furniture.mesh("M112")!=null
			var front := Vector2(sin(s.turn),cos(s.turn))*(1.0 if kit else -1.0)
			var seat: Vector2 = s.at+Vector2(cos(s.turn),-sin(s.turn))*p[0]+front*(0.03 if kit else -0.02)
			a.settle(seat,atan2(front.x,front.y),Mode.STAND)
			a.seat = seat
			a.home = seat+front*AHEAD
			a.wander = 8+a.id*7%23
			a.pew = s.id
			a.home_clip = "sit"
		else:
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
		file(a)

func reset() -> void:
	random.seed = SEED
	town = null
	turning = 0
	fresh = true
	dodges = 0
	movers.clear()
	known.clear()
	rubble.clear()
	halts.clear()
	grid.clear()
	landings.clear()
	alert.clear()
	strollers.clear()
	roll.clear()
	roamer_memory.clear()
	scene_memory.clear()
	for scene in scenes:
		if scene.spot:
			scene.spot.host = null
		scene.spot = null
	blasts.clear()
	pace = 0
	queued = 0
	honked = 0
	for a in agents:
		a.listed = false
		a.nook = Vector2i.MAX
		leave(a)
	if not Walks.streets:
		return
	arrange()
	sight()
	for a in roamers:
		for attempt in 40:
			if deal(a):
				break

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
	var far := driver.speed*0.9+driver.long+4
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
	survey(dt)
	# Those who calmed down leave the list.
	var kept := 0
	for a in alert:
		if a.awake>tick or a.road or a.mode in SWIFT:
			alert[kept] = a
			kept += 1
		else:
			a.listed = false
	alert.resize(kept)
	for i in kept:
		var a := alert[i]
		a.last = a.place
		if a.mode==Mode.STAND and a.kind!=Kind.DOG and a.seat==Vector2.INF and a.yaw==a.home_yaw:
			a.done = tick
			continue
		var away := a.place.distance_squared_to(driver.at)
		if a.mode==Mode.WALK or a.mode==Mode.GO or a.mode==Mode.CROSS or a.mode==Mode.ROAM or a.lift>2.5 or away>2500:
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
		if a.place!=a.filed:
			file(a)
		a.done = tick
	# Everybody else takes turns: one long step each, drawn as a glide.
	for k in range(mini(stride,SLICE)-1,-1,-1):
		stroll_on(tick-k,unit,traffic)
	# Nobody inside of anybody.
	if look%2==0:
		Space.part(self,dt*2)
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
		elif not a.listed and (a.mode!=Mode.STAND or a.kind==Kind.DOG or a.kind==Kind.BIRD or a.seat!=Vector2.INF):
			var long := SLICE
			if a.place.distance_squared_to(focus)>REMOTE*REMOTE:
				long = SLICE*2
				if now-a.done<long and (now/SLICE+a.id)%2:
					continue
			a.last = a.place
			a.leap_ahead(unit*long)
			advance(a,unit*clampi(now-a.done,1,long),traffic)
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
		outline(m,other.transform,other.size,other.position.y+other.size.y/2)
		aim(m,other.velocity)
		movers.append(m)
	if known.size()>count:
		# Some were put back in their place.
		for id: int in known.keys():
			if known[id].checked<look-1:
				unpin(known[id])
				known.erase(id)
	# Vehicles that whoever is on the roadway has to walk around.
	if look%HALT==0:
		halts.clear()
		for npc in flow.cars:
			if npc.cruise<4 and not npc.aloft:
				halt(npc)
		for way in Walks.streets.ways_near(focus,60):
			for npc: Body in way.parked:
				halt(npc)

func halt(npc: Body) -> void:
	var away := npc.size.z/2+1.5
	for x in range(floori((npc.position.x-away)/CELL),floori((npc.position.x+away)/CELL)+1):
		for y in range(floori((npc.position.z-away)/CELL),floori((npc.position.z+away)/CELL)+1):
			halts.get_or_add(Vector2i(x,y),[]).append(npc)

# Who is about to be reached by each thing that moves, and who was left under one that
# has stopped. Nobody else reacts, and nothing that moves is ever slowed down or pushed.
func survey(dt: float) -> void:
	for m in movers:
		heed(m,dt)
	# Ordinary traffic takes turns.
	for i in range(look%TURNS,flow.cars.size(),TURNS):
		var npc := flow.cars[i]
		if npc.cruise>0.5 and not npc.aloft and Vector2(npc.position.x,npc.position.z).distance_squared_to(focus)<SIGHT*SIGHT:
			beside(guide,npc)
			heed(guide,dt*TURNS)

func heed(m: Mover,dt: float) -> void:
	var moving := m.speed>0.5
	# Whatever it covers until the next look counts too.
	var ahead := REACT+m.speed*dt*0.5 if moving else 0.0
	var away := m.half.length()+(maxf(FLEE,ahead) if m.player else ahead)+0.7
	for x in range(floori((m.at.x-away)/CELL),floori((m.at.x+away)/CELL)+1):
		for y in range(floori((m.at.y-away)/CELL),floori((m.at.y+away)/CELL)+1):
			for a: Agent in grid.get(Vector2i(x,y),NOTHING):
				if a.mode in ABOARD or a.place.distance_squared_to(m.at)>away*away:
					continue
				if a.kind==Kind.BIRD:
					if moving and a.lift<3 and gap(a,m)<(maxf(FLEE,ahead) if m.player else ahead):
						flutter(a,m)
				elif moving:
					var left := swept(a,m,ahead)
					if left<INF:
						react(a,m,left)
				elif not a.mode in SWIFT and inside(a,m,a.place,0):
					step_out(a,m)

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

func track(body: RigidBody3D,size: Vector3) -> void:
	var id := body.get_instance_id()
	var m: Mover = known.get(id)
	if not m:
		m = Mover.new()
		known[id] = m
	m.checked = look
	if m.still:
		if body.sleeping or body.position.distance_squared_to(m.pinned)<0.0004 and body.linear_velocity.length_squared()<0.09:
			return
		unpin(m)
	outline(m,body.global_transform,size,body.global_position.y)
	aim(m,body.linear_velocity)
	# At rest: a sixth of a second without leaving the spot, even if it trembles.
	if body.position.distance_squared_to(m.pinned)>0.0009:
		m.pinned = body.position
		m.calm = 0
	m.calm += 1
	if m.calm>10 or body.sleeping:
		m.still = true
		body.sleeping = true
		m.speed = 0
		var away := m.half.length()+1.5
		for x in range(floori((m.at.x-away)/CELL),floori((m.at.x+away)/CELL)+1):
			for y in range(floori((m.at.y-away)/CELL),floori((m.at.y+away)/CELL)+1):
				var cell := Vector2i(x,y)
				m.cells.append(cell)
				rubble.get_or_add(cell,[]).append(m)
	if m.high>-0.5 and m.low<5:
		# Under the street, or high up, it is nobody's concern.
		movers.append(m)

func unpin(m: Mover) -> void:
	for cell in m.cells:
		rubble[cell].erase(m)
		if rubble[cell].is_empty():
			rubble.erase(cell)
	m.cells.clear()
	m.still = false
	m.calm = 0

func debris(at: Vector2) -> Array:
	return rubble.get(Vector2i(floori(at.x/CELL),floori(at.y/CELL)),NOTHING)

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
	var axis := Vector2(frame.basis.z.x,frame.basis.z.z).normalized()
	m.at = Vector2(frame.origin.x,frame.origin.z)
	m.axis_z = axis
	m.axis_x = axis.orthogonal()
	m.half = Vector2(npc.size.x,npc.size.z)/2
	m.low = 0
	m.high = npc.size.y+0.3
	m.speed = npc.cruise
	m.dir = -axis
	m.side = m.axis_x
	m.wide = m.half.x
	m.long = m.half.y

func aim(m: Mover,velocity: Vector3) -> void:
	var flat := Vector2(velocity.x,velocity.z)
	m.speed = flat.length()
	m.climb = velocity.y
	if m.speed>0.3:
		m.dir = flat/m.speed
		m.side = Vector2(-m.dir.y,m.dir.x)
		m.wide = absf(m.side.dot(m.axis_x))*m.half.x+absf(m.side.dot(m.axis_z))*m.half.y
		m.long = absf(m.dir.dot(m.axis_x))*m.half.x+absf(m.dir.dot(m.axis_z))*m.half.y

# --- seeing danger ---------------------------------------------------------

# Metres that the mover still has to cover before it reaches somebody, or INF when it
# passes by. It is followed along its curve, turning with it, as far as `reach`: forwards,
# in reverse, sideways in a skid, and over the heads of people in a jump.
func swept(a: Agent,m: Mover,reach: float) -> float:
	var room := m.half+Vector2.ONE*(a.radius+0.2)
	var gone := 0.0
	while true:
		var turn := m.bend*gone
		var d := (a.place-m.at-m.dir*gone-m.side*turn*gone/2).rotated(-turn)
		if absf(d.dot(m.axis_x))<room.x and absf(d.dot(m.axis_z))<room.y and level_with(a,m,gone):
			return gone
		if gone>=reach:
			break
		gone = minf(gone+0.4,reach)
	return INF

# Is it as high as they are, once it gets there?
func level_with(a: Agent,m: Mover,gone: float) -> bool:
	var rise := 0.0
	if m.low>0.3:
		var time := gone/maxf(m.speed,0.5)
		rise = maxf(-m.low,m.climb*time-4.9*time*time)
	return a.lift<m.high+rise and a.lift+a.height>m.low+rise

# Metres between somebody and the footprint of a mover.
func gap(a: Agent,m: Mover) -> float:
	var d := a.place-m.at
	return Vector2(maxf(0,absf(d.dot(m.axis_x))-m.half.x),maxf(0,absf(d.dot(m.axis_z))-m.half.y)).length()

func react(a: Agent,m: Mover,left: float) -> void:
	rouse(a)
	if a.mode==Mode.DODGE or a.mode==Mode.RUN or a.mode==Mode.SHOCK:
		# Already on it: change plans only if the landing spot is no good either, and never
		# more than some six times a second.
		if a.planned>tick-9:
			return
		if a.mode!=Mode.SHOCK:
			var here := a.place
			a.place = a.goal
			var safe := swept(a,m,REACT)==INF
			a.place = here
			if safe:
				return
	if a.kind==Kind.CAT and a.wander<=0:
		hide_cat(a)
	else:
		escape(a,m,left/maxf(m.speed,0.5))

# How fast somebody gets out of the way, in metres per second: each at their own pace,
# and the faster the vehicle the bigger the leap.
func spring(a: Agent,m: Mover) -> float:
	return 3.0 if a.kind==Kind.SEAT or a.name in ELDERS else 4.2+clampf(m.speed-6,0,16)*0.3

func escape(a: Agent,m: Mover,time: float) -> void:
	a.planned = tick
	if Agent.now-a.stamp<a.gap:
		# From where they are seen, in the middle of a long step.
		a.place = a.drawn()
		a.stamp = -1
	var others: Array[Mover] = []
	for other in movers:
		if other!=m and other.at.distance_squared_to(a.place)<256:
			others.append(other)
	# Company nearby: nobody should land on top of them.
	var company: Array[Agent] = []
	for other in alert:
		if other!=a and other.lift<1 and other.place.distance_squared_to(a.place)<16:
			company.append(other)
	var d := a.place-m.at
	var ahead := d.dot(m.dir)
	var drift := m.bend*ahead*ahead/2
	var side := d.dot(m.side)-drift
	var need := m.wide+a.radius+0.5
	var best := INF
	var goal := a.place
	for way: float in [1.0,-1.0]:
		var shift := way*need-side
		if shift*way<0:
			shift = way*0.3
		for slide: float in [0.0,0.6,-0.6,1.2]:
			# In a crowd an empty landing spot can be a step back towards the
			# oncoming car. With little time left, keep moving away from it.
			if time<0.6 and slide<0:
				continue
			var to := a.place+m.side*shift+m.dir*slide
			var price := absf(shift)+absf(slide)*0.6
			if time<0.6 and shift*side<0:
				price += absf(side)*4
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
					if inside(a,other,to,a.radius+0.2) or swept(a,other,4)<INF:
						price += 5
						break
				a.place = here
			for other: Mover in debris(to):
				if inside(a,other,to,a.radius+0.2):
					price += 5
			if price<best:
				best = price
				goal = to
	free_corner(a)
	if a.mode!=Mode.DODGE and a.mode!=Mode.RUN:
		dodges += int(m.player)
	a.patience = 1.0 if m.player else 0.0
	a.from = a.place
	a.goal = goal
	var distance := goal.distance_to(a.place)
	if distance<0.1:
		# Nowhere to go: a fright, and it passes through without touching them.
		a.mode = Mode.SHOCK
		a.clock = 0
		a.play("startle")
		return
	landings.append(goal)
	if landings.size()>10:
		landings.pop_front()
	if a.kind==Kind.DOG or a.kind==Kind.CAT or time>0.9:
		# There is time to simply walk or run aside.
		a.mode = Mode.RUN
		a.clock = 0
		a.speed = a.haste if a.kind==Kind.DOG or a.kind==Kind.CAT else clampf(distance/time*1.5,a.pace,a.haste)
		a.play("run" if a.speed>a.pace*1.6 else "walk")
		return
	var again := a.mode==Mode.DODGE
	a.mode = Mode.DODGE
	# The leap starts with a crouch; when time is short everything speeds up.
	a.span = maxf(clampf(time*0.8,0.15,0.58),distance/spring(a,m))
	a.clock = a.span*0.18 if again else 0.0
	if not again:
		a.play("leap",0.58/a.span)
	elif a.clip=="leap":
		a.rhythm = 0.58/a.span

# Left under something that has stopped: out by the nearest side, walking.
func step_out(a: Agent,m: Mover) -> void:
	rouse(a)
	free_corner(a)
	var d := a.place-m.at
	var best := INF
	a.goal = a.place
	ball.collision_mask = 1
	for way: Vector2 in [m.axis_x,-m.axis_x,m.axis_z,-m.axis_z]:
		var most := m.half.x if absf(way.dot(m.axis_x))>0.5 else m.half.y
		var to := a.place+way*(most+a.radius+0.15-d.dot(way))
		var price := a.place.distance_to(to)+(1-way_out(a.place,to))*20
		if Walks.on_road(to):
			price += 1.5
		if not vacant(a,to,m):
			price += 4
		if price<best:
			best = price
			a.goal = to
	ball.collision_mask = 19
	a.patience = 0.0
	a.from = a.place
	a.mode = Mode.RUN
	a.clock = 0
	a.speed = a.pace*1.5
	a.play("walk")

# Is no vehicle of the traffic about to go through there?
func clear_lane(at: Vector2) -> bool:
	for npc: Body in flow.cars:
		var d := at-Vector2(npc.position.x,npc.position.z)
		if d.length_squared()<400 and not npc.aloft:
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
			if a.seat!=Vector2.INF:
				bench(a,dt)
			elif a.kind==Kind.BIRD and graze(a):
				pass
			else:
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
			if a.after==Mode.STAND and a.fixed and not Walks.on_road(a.place) and a.place.distance_squared_to(a.goal)<36.0 and obstacles(a).any(func(m): return inside(a,m,a.goal,a.radius+0.05)):
				a.play("idle")
				a.face(Vector2(sin(a.home_yaw),cos(a.home_yaw)),dt*5)
			else:
				var before := a.place
				a.clock += dt
				if travel(a,a.goal,a.haste if hurry else a.pace,dt):
					arrive(a)
				else:
					var moved := a.place.distance_squared_to(before)>0.00001
					a.play(("run" if hurry else "walk") if moved else "idle")
					if not moved and a.after==Mode.STAND and a.fixed:
						a.face(Vector2(sin(a.home_yaw),cos(a.home_yaw)),dt*5)
					elif not moved and not a.seeking and (a.after==Mode.WALK or a.after==Mode.AWAY):
						a.seeking = true
						a.replan = 0
					elif (a.clock>20 or not moved and a.clock>1.5 and a.replan>tick) and (a.after==Mode.WALK or a.after==Mode.AWAY):
						# Shut in: another way.
						a.way = -a.way
						join(a)
		Mode.ROAM:
			roam(a,dt)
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
			elif travel(a,a.goal,a.speed,dt) or a.clock>4:
				settle(a)
		Mode.SHOCK:
			a.clock += dt
			if a.clock>0.75:
				settle(a)
		Mode.PAUSE:
			a.clock += dt
			if a.clock>4:
				resume(a)
		Mode.ACT:
			a.clock += dt
			if a.look_at!=Vector2.INF:
				a.face(a.look_at-a.place,dt*5)
			var u := clampf(a.clock/a.span,0,1)
			a.place = a.from.lerp(a.goal,1-(1-u)*(1-u))
			if u>=1:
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
		Mode.IN,Mode.OUT when a.clips.has("enter_l"):
			ride(a,dt)
		Mode.IN,Mode.OUT:
			a.clock += dt
			var u := clampf(a.clock/BOARDING,0,1)
			a.place = a.from.lerp(a.goal,u)
			a.size = lerpf(1,0.4,u*u) if a.mode==Mode.IN else lerpf(0.4,1,1-(1-u)*(1-u))
			if u>=1:
				if a.mode==Mode.IN:
					leave(a)
				else:
					walk_off(a)
	if a.size<1 and not a.mode in ABOARD:
		a.size = move_toward(a.size,1,dt*3)
	if a.stride>0:
		a.frame += old.distance_to(a.place)/a.stride*a.frames
	a.road = a.mode!=Mode.STAND and a.mode!=Mode.AWAY and a.mode!=Mode.ROAM and not a.mode in ABOARD and (a.mode!=Mode.WALK or a.owner) and a.lift<4.5 and Walks.on_road(a.place)

# To a point, around whatever stands in between; true on arrival.
func travel(a: Agent,to: Vector2,pace: float,dt: float) -> bool:
	var next := next_step(a,to)
	var way := next-a.place
	var length := way.length()
	var reach := pace*dt
	if length<=reach:
		a.place = next
		return next==to
	a.face(way,dt*9)
	a.place += way/length*reach
	return false

# With nothing in the way, or nothing but what a corner gets round, `around` is enough.
# Shut in by a wall, a post, a bench or a parked car, one looks for another way.
func next_step(a: Agent,to: Vector2) -> Vector2:
	if a.route_to.distance_squared_to(to)>0.36:
		a.route.clear()
		a.route_to = to
	while not a.route.is_empty() and a.place.distance_squared_to(a.route[0])<0.04:
		a.route.remove_at(0)
	# Only who has somewhere to be: to the car, to a door, back to their way.
	var roaming := a.mode==Mode.ROAM and a.place.distance_squared_to(focus)<900
	if tick>=a.replan and (a.mode==Mode.COME or a.mode==Mode.GO and a.seeking or roaming):
		# Something has been put across the way that was found.
		if not a.route.is_empty():
			var blocked := way_out(a.place,a.route[0])<0.97
			if not blocked:
				for m in obstacles(a):
					if between(a.place,a.route[0],m,a.radius-0.05):
						blocked = true
						break
			if blocked:
				a.route.clear()
		if a.route.is_empty() and a.place.distance_squared_to(to)>0.36:
			a.replan = tick+(60 if roaming else 20)
			var next := around(a,to)
			if way_out(a.place,next)<0.97 or a.place.distance_squared_to(next)<0.04 or next!=to and obstacles(a).any(func(m): return between(next,to,m,a.radius)):
				var strict := a.mode==Mode.GO and (a.after==Mode.WALK or a.after==Mode.AWAY)
				a.route = detour(a,to,strict)
				if strict and a.route.is_empty():
					a.clock = maxf(a.clock,21.0)
	return a.route[0] if not a.route.is_empty() else around(a,to)

# The shortest way over a fine grid of the ground between here and there, with room to
# spare on the sides. Empty when there is none, or when it is too far to think about.
func detour(a: Agent,to: Vector2,strict := false) -> PackedVector2Array:
	var low := a.place.min(to)-Vector2.ONE*DETOUR_ROOM
	var span := ((a.place.max(to)+Vector2.ONE*DETOUR_ROOM-low)/STEP_GRID).ceil()
	if span.x>64 or span.y>64:
		return PackedVector2Array()
	var map := AStarGrid2D.new()
	map.region = Rect2i(Vector2i.ZERO,Vector2i(span)+Vector2i.ONE)
	map.cell_size = Vector2.ONE*STEP_GRID
	map.offset = low
	map.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	map.update()
	var things := obstacles(a)
	var space := get_world_3d().direct_space_state
	ball.motion = Vector3.ZERO
	var start := Vector2i(((a.place-low)/STEP_GRID).round())
	var end := Vector2i(((to-low)/STEP_GRID).round())
	for x in map.region.size.x:
		for y in map.region.size.y:
			var cell := Vector2i(x,y)
			if cell==start or cell==end:
				continue
			var at := low+Vector2(cell)*STEP_GRID
			var full := things.any(func(m): return inside(a,m,at,a.radius+0.05))
			if not full:
				ball.transform = Transform3D(Basis.IDENTITY,Walks.ground(at)+Vector3.UP*0.4)
				full = not space.intersect_shape(ball,1).is_empty()
			if full:
				map.set_point_solid(cell)
			elif Walks.on_road(at):
				# Out among the traffic only when the sidewalk has no way.
				map.set_point_weight_scale(cell,4.0)
	var cells := map.get_point_path(start,end,not strict)
	# Straight from corner to corner instead of cell by cell.
	var route := PackedVector2Array()
	var from := a.place
	var i := 1
	while i<cells.size():
		var far := i
		while far+1<cells.size() and (Walks.on_road(from.lerp(cells[far+1],0.5))==Walks.on_road(cells[(i+far+1)/2])) and way_out(from,cells[far+1])>0.97 and not things.any(func(m): return between(from,cells[far+1],m,a.radius)):
			far += 1
		from = cells[far]
		route.append(from)
		i = far+1
	return route

# What stands still, or nearly so, close to somebody: vehicles and wreckage.
func obstacles(a: Agent) -> Array[Mover]:
	var list: Array[Mover] = []
	list.append_array(debris(a.place))
	for i in mini(movers.size(),1+others.size()):
		var m := movers[i] if i==0 else movers[movers.size()-i]
		if m.speed<0.8 and m.at.distance_squared_to(a.place)<100:
			list.append(m)
	for npc: Body in halts.get(Vector2i((a.place/CELL).floor()),NOTHING):
		var m := Mover.new()
		beside(m,npc)
		list.append(m)
	return list

# Where to go now in order to get to a point: the point itself or, with something in
# between, the corner that makes the way shortest.
func around(a: Agent,to: Vector2) -> Vector2:
	var margin := a.radius+0.05
	for m in obstacles(a):
		var grazing := inside(a,m,a.place,margin)
		if grazing:
			# On top of it, after a leap: off by the nearest side first.
			var off := clear_spot(a,m)
			if inside(a,m,a.place,0) and way_out(a.place,off)>0.97:
				return off
			if not between(a.place,to,m,0):
				continue
		elif not between(a.place,to,m,margin):
			continue
		var check := 0.0 if grazing else margin
		var best := INF
		var next := a.place
		for x: float in [-1.0,1.0]:
			for z: float in [-1.0,1.0]:
				var corner := m.at+m.axis_x*x*(m.half.x+margin+0.1)+m.axis_z*z*(m.half.y+margin+0.1)
				if between(a.place,corner,m,check):
					continue
				var price := a.place.distance_to(corner)+corner.distance_to(to)+(4.0 if between(corner,to,m,margin) else 0.0)
				if price<best and way_out(a.place,corner)>0.97:
					best = price
					next = corner
		return next
	return to

# Does a straight line cross the footprint of something?
func between(from: Vector2,to: Vector2,m: Mover,margin: float) -> bool:
	var first := 0.0
	var last := 1.0
	for k in 2:
		var axis := m.axis_x if k==0 else m.axis_z
		var most: float = m.half[k]+margin
		var p := (from-m.at).dot(axis)
		var step := (to-from).dot(axis)
		if absf(step)<0.0001:
			if absf(p)>=most:
				return false
			continue
		var enter := (-most-p)/step
		var leave_at := (most-p)/step
		first = maxf(first,minf(enter,leave_at))
		last = minf(last,maxf(enter,leave_at))
	return first<last

# Something has been left across the sidewalk: past it by the side or, with no room for
# that, back the same way.
func bypass(a: Agent) -> bool:
	var things := obstacles(a)
	if things.is_empty():
		return false
	var blocked := func(at: Vector2) -> bool: return things.any(func(m): return inside(a,m,at,a.radius+0.1))
	var shut := false
	for ahead: float in [0.7,1.4]:
		shut = shut or blocked.call(walks.spot(a.loop,a.along+a.way*ahead,a.lane))
	if not shut:
		return false
	for ahead in range(2,13):
		if walks.shut(a.loop,a.along+a.way*ahead):
			break
		for lane in [roundi(a.lane),1,2,0,3]:
			var to := walks.spot(a.loop,a.along+a.way*ahead,lane)
			if blocked.call(to):
				continue
			a.along = fposmod(a.along+a.way*ahead,walks.length(a.loop))
			a.lane = lane
			a.want_lane = lane
			a.goal = to
			a.after = Mode.WALK
			a.mode = Mode.GO
			a.seeking = true
			a.route.clear()
			a.replan = 0
			a.clock = 0
			return true
	a.way = -a.way
	return false

func stroll(a: Agent,dt: float) -> void:
	if a.beat%(3 if a.awake>tick else 2)==0:
		if bypass(a):
			return
		give_way(a)
		steer_clear(a)
	a.lane = move_toward(a.lane,a.want_lane,dt*0.9)
	var length := walks.length(a.loop)
	var before := a.along
	a.along += a.way*a.pace*dt*(1-a.patience)
	var gate := walks.gate(a.loop,before,a.along)
	if gate and a.kind==Kind.PERSON and tick-a.crossed>600 and random.randf()<(0.12 if a.name in ELDERS else 0.4) and queue_up(a,gate):
		return
	if a.kind==Kind.PERSON or a.kind==Kind.SEAT:
		if drop_in(a,before):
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
	if a.kind==Kind.PERSON and antic(a,dt):
		return
	if a.kind==Kind.DOG:
		a.wander -= dt
		if a.wander<0:
			a.wander = random.randf_range(6,16)
			a.mode = Mode.STAND
			a.home_yaw = a.yaw
			a.home_clip = "wait" if random.randf()<0.6 else "idle"

# Past the way into a square or the door of a shop: some go in.
func drop_in(a: Agent,before: float) -> bool:
	var l := Walks.streets.loops[a.loop]
	var k := Walks.passed(l.openings,l.points.size(),before,a.along)
	if k>=0:
		var to: Vector2i = l.openings[k]
		var shared := Walks.streets.grounds[to.x].shared
		if fits(a,to.x) and random.randf()<(DROP_IN.shared if shared else DROP_IN.square):
			enter(a,to.x,to.y)
			return true
	k = Walks.passed(l.shops,l.points.size(),before,a.along)
	if k<0 or a.kind==Kind.SEAT or pets.has(a):
		return false
	if random.randf()>=DROP_IN.shop:
		return window_shop(a,l.shops[k])
	a.goal = l.shops[k]+l.inward(k)*DEPTH
	a.after = Mode.AWAY
	a.mode = Mode.GO
	a.clock = 0
	a.play("walk")
	return true

# A post, a tree or a stall a few steps ahead: change to a lane that gets past it.
func steer_clear(a: Agent) -> void:
	if a.place.distance_squared_to(focus)>900 or (a.beat+a.id)%4:
		return
	var along := a.along+a.way*1.4
	if way_out(a.place,walks.spot(a.loop,along,a.lane))>0.95:
		return
	for lane: int in [1,2,0,3]:
		if lane!=roundi(a.lane) and way_out(a.place,walks.spot(a.loop,along,lane))>0.95:
			a.want_lane = lane
			return

# Now and then somebody stops to look at a shop window, or at the phone in front of it.
func window_shop(a: Agent,door: Vector2) -> bool:
	if a.kind!=Kind.PERSON or a.place.distance_squared_to(focus)>1600 or random.randf()>=0.12 or not calm(a.place,12.0):
		return false
	var doing := ["wait","idle","phone","talk"].filter(func(c): return a.clips.has(c))
	a.mode = Mode.ACT
	a.clock = 0
	a.span = random.randf_range(2.5,6.0)
	a.from = a.place
	a.goal = a.place
	a.look_at = door
	a.play(doing[random.randi()%doing.size()])
	return true

# --- squares and the shared roadway ----------------------------------------

# Among the vehicles go only those who can step aside in time.
func fits(a: Agent,ground: int) -> bool:
	return not Walks.streets.grounds[ground].shared or a.kind==Kind.PERSON and not pets.has(a) and not a.name in ELDERS and not a.name in KIDS

func beside_node(a: Agent,ground: int,node: int) -> Vector2:
	var g := Walks.streets.grounds[ground]
	return g.nodes[node]+a.sway*(0.25 if g.shared else 0.6)

func enter(a: Agent,ground: int,node: int) -> void:
	free_corner(a)
	a.crossing = null
	a.ground = ground
	a.path = PackedInt64Array([node])
	a.leg = 0
	a.leaving = false
	a.wary = false
	a.patience = 0
	a.goal = beside_node(a,ground,node)
	a.clock = 0
	a.mode = Mode.ROAM
	a.play("walk")

func roam(a: Agent,dt: float) -> void:
	if a.clock<0:
		# Standing somewhere, or waiting for a gap between the vehicles.
		a.clock += dt
		if a.clock>=0:
			set_off(a)
		return
	a.clock += dt
	if a.wary and cut_off(a):
		a.play("idle")
		return
	a.play("walk")
	if not a.wary and antic(a,dt):
		return
	if travel(a,a.goal,a.pace*(1.35 if a.wary else 1.0),dt):
		if a.grudge>tick:
			a.grudge = 0
			complain(a)
			return
		a.leg += 1
		set_off(a)
	elif a.clock>25:
		# Shut in by something: from the closest point again.
		resume(a)

# On to the next point, or somewhere else from the last one.
func set_off(a: Agent) -> void:
	var g := Walks.streets.grounds[a.ground]
	if a.leg>=a.path.size():
		if a.leaving:
			join(a)
			return
		var here := a.path[-1]
		if not g.shared and random.randf()<0.4:
			a.leg = a.path.size()
			a.clock = -random.randf_range(3,11)
			a.play(stance(a))
			return
		var to := -1
		a.leaving = random.randf()<(0.08 if g.shared else 0.5)
		for attempt in 3:
			var other := g.doors[random.randi()%g.doors.size()].x if a.leaving else random.randi()%g.nodes.size()
			if to<0 or g.nodes[other].distance_squared_to(a.place)>g.nodes[to].distance_squared_to(a.place):
				to = other
			# Keep walking for a stretch without drawing everybody to the two ends.
			if g.shared and g.nodes[to].distance_squared_to(a.place)>=18*18:
				break
		a.path = g.route(here,maxi(to,0))
		a.leg = mini(1,a.path.size()-1)
	a.wary = g.shared and a.leg>0 and g.strips[a.path[a.leg]]!=g.strips[a.path[a.leg-1]]
	a.goal = beside_node(a,a.ground,a.path[a.leg])
	a.clock = 0
	if a.wary and not gap_in(a):
		a.clock = -random.randf_range(0.4,1.1)
		a.play("idle")

# Is there time to cross one lane of vehicles that crawl?
func gap_in(a: Agent) -> bool:
	var middle := (a.place+a.goal)/2
	for m in movers:
		if m.speed>1.5 and m.at.distance_to(middle)<8+m.speed*2.5 and (middle-m.at).dot(m.dir)>-6:
			return false
	for npc: Body in flow.cars:
		var d := middle-Vector2(npc.position.x,npc.position.z)
		if npc.aloft or d.length_squared()>1600:
			continue
		var dir := -Vector2(npc.basis.z.x,npc.basis.z.z)
		var ahead := d.dot(dir)
		if absf(d.cross(dir))<npc.size.x/2+1.6 and ahead>-npc.size.z/2-1.2 and ahead<npc.size.z/2+1.5+npc.cruise*3.2:
			return false
	return true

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
	a.seeking = false
	if a.grudge>tick:
		a.grudge = 0
		complain(a)
		return
	if a.after==Mode.AWAY:
		# Into the shop.
		leave(a)
		return
	a.mode = a.after
	if a.seat!=Vector2.INF and a.mode==Mode.STAND:
		# Back in front of the bench: a moment, then down again.
		a.phase = 2
		a.wander = 0.3
	a.patience = 0
	if a.mode==Mode.WALK:
		a.play("walk")
	elif a.mode==Mode.STAND:
		a.play(a.home_clip)
	elif a.mode==Mode.WAIT:
		a.play(stance(a))

# Back to the routine after a fright.
func resume(a: Agent) -> void:
	a.clock = 0
	a.look_at = Vector2.INF
	# Done getting up or sitting down: whoever runs the bench takes it from here.
	if a.mode==Mode.ACT and a.seat!=Vector2.INF and a.phase in [1,3]:
		a.mode = Mode.STAND
		return
	if a.fixed:
		a.goal = a.home
		a.after = Mode.STAND
		if a.place.distance_to(a.home)<0.05:
			arrive(a)
			return
	elif a.owner:
		a.mode = Mode.WALK
		return
	elif a.ground>=0:
		var nodes := Walks.streets.grounds[a.ground].closest(a.place,4)
		var next: int = nodes[0]
		for node: int in nodes:
			if way_out(a.place,beside_node(a,a.ground,node))>0.97:
				next = node
				break
		enter(a,a.ground,next)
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
	a.seeking = not obstacles(a).is_empty()
	a.route.clear()
	a.replan = 0
	a.play("walk")

# Return to the nearest free point of the route.
func join(a: Agent,skip := 0.0) -> void:
	free_corner(a)
	a.crossing = null
	a.ground = -1
	var found := Walks.streets.walk_near(a.place,40)
	if found.x<0:
		# Thrown far from any street: start again when nobody looks.
		a.mode = Mode.PAUSE
		a.clock = 0
		a.play("idle")
		return
	a.loop = found.x
	var things := obstacles(a)
	var best := INF
	for ahead: float in [0.8,2.0,-1.0,3.5,5.0]:
		var along := fposmod(found.y+a.way*(ahead+skip),walks.length(a.loop))
		if walks.shut(a.loop,along):
			continue
		for lane in Walks.LANES:
			var to := walks.spot(a.loop,along,lane)
			if things.any(func(m): return inside(a,m,to,a.radius+0.1)):
				continue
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
	a.seeking = not things.is_empty()
	a.route.clear()
	a.replan = 0
	a.clock = 0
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
	var clip := "angry" if (a.id+dodges)%2==0 else "scold"
	a.play(clip)
	a.span = a.frames/a.rate
	if a.kind==Kind.PERSON or a.kind==Kind.SEAT:
		shouted.emit(a,"elder" if a.name in ELDERS else ("child" if a.name in KIDS else ("seat" if a.kind==Kind.SEAT else "people")))

# --- rides and orders ------------------------------------------------------

# One movement from its beginning to its end, going that far ahead, and then back to
# whatever they were doing. Backwards with a negative tempo.
func gesture(a: Agent,clip: String,tempo := 1.0,ahead := 0.0) -> void:
	free_corner(a)
	a.look_at = Vector2.INF
	a.mode = Mode.ACT
	a.clock = 0
	a.play(clip,tempo)
	a.span = a.frames/a.rate/absf(tempo)
	a.from = a.place
	a.goal = a.place+Vector2(sin(a.yaw),cos(a.yaw))*ahead
	rouse(a)
	a.awake = tick+ceili(a.span*60)+12

# Somebody buys something from one of the vendors around.
func trade() -> void:
	var near := scenes.filter(func(s): return s.spot!=null and (s.kind==Body.Kind.CART or s.kind==Body.Kind.STALL) and s.members.size()>1 and s.spot.at.distance_squared_to(focus)<2500)
	if near.is_empty():
		return
	var scene: Scene = near[random.randi()%near.size()]
	if scene.members.all(func(a): return a.mode==Mode.STAND and a.yaw==a.home_yaw):
		gesture(scene.members[0],"give")
		gesture(scene.members[1],"give",-1.0)

# Trips, falls and jumps for joy. Nothing to do with the traffic: only where no vehicle
# moves nearby. True when somebody has just begun.
func antic(a: Agent,dt: float) -> bool:
	for title: String in ANTICS:
		if not a.clips.has(title) or title=="hop" and not a.name in KIDS or random.randf()>=dt/ANTICS[title][0]:
			continue
		var most: float = ANTICS[title][1]*a.height/1.78
		var to := a.place+Vector2(sin(a.yaw),cos(a.yaw))*(most+0.4)
		if Walks.on_road(a.place) or Walks.on_road(to) or not calm(a.place,18.0 if most>0 else 9.0) or way_out(a.place,to)<0.98:
			return false
		gesture(a,title,1.0,most)
		return true
	return false

# Does nothing move around there?
func calm(at: Vector2,reach: float) -> bool:
	for m in movers:
		if m.speed>0.5 and m.at.distance_squared_to(at)<reach*reach:
			return false
	return flow.cars.all(func(npc): return npc.cruise<0.5 or Vector2(npc.position.x,npc.position.z).distance_squared_to(at)>reach*reach)

# Puts somebody by the kerb, waiting.
func post(a: Agent,at: Vector2,loop: int,facing: Vector2) -> void:
	a.fixed = true
	a.home_clip = "wait"
	a.settle(at,atan2(facing.x,facing.y),Mode.STAND)
	a.eager = true
	a.loop = loop
	a.frame = random.randf()*a.frames
	file(a)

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
			if a.clips.has("enter_l"):
				board(a,true)
				return
			a.mode = Mode.IN
			a.clock = 0
			a.from = a.place
			a.goal = doorway(Vector2(0,a.door.y))
			a.play("board",a.clips.board[1]/a.clips.board[2]/BOARDING)
		else:
			a.there = true

# Sitting, getting up, standing for a while and sitting down again. The agent is on the
# seat while the pose says so, and in front of it while standing.
func bench(a: Agent,dt: float) -> void:
	# Knocked over: whoever was on it gets on their feet and stays there.
	if town and not town.ruins.standing(a.pew):
		a.place = a.home
		a.seat = Vector2.INF
		a.home_clip = "idle"
		return
	a.wander -= dt
	match a.phase:
		0:
			a.play("sit")
			if a.wander<0:
				a.phase = 1
				gesture(a,"standup")
		1:
			# Up: from now on the agent is where the pose left the body.
			a.place = a.home
			a.last = a.place
			a.play("idle")
			a.old_frame = a.pose()
			a.phase = 2
			a.wander = random.randf_range(3,8)
		2:
			a.play("idle")
			if a.wander<0:
				a.place = a.seat
				a.last = a.place
				a.phase = 3
				gesture(a,"sitdown")
				a.old_frame = a.pose()
		3:
			a.play("sit")
			a.phase = 0
			a.wander = random.randf_range(12,35)

# Getting in or out of the car, by the side of the door. The pose carries the body from
# one to the other; the agent stays on the seat, and goes along if the car creeps.
func ride(a: Agent,dt: float) -> void:
	var car := movers[0]
	var side := signf(a.door.x)
	var inward := a.mode==Mode.IN
	a.clock += dt
	a.place = doorway(Vector2(a.door.x-side*ABEAM,a.door.y))
	a.yaw = atan2(-car.axis_z.x,-car.axis_z.y)
	if a.clock<(ENTER if inward else LEAVE) and (inward or car.speed<3):
		return
	door_moved.emit(side,a.door.y,false)
	if inward:
		leave(a)
		return
	a.place = doorway(a.door)
	a.yaw = atan2(car.axis_x.x*side,car.axis_x.y*side)
	a.play("idle")
	a.old_frame = a.pose()
	walk_off(a)

func board(a: Agent,inward: bool) -> void:
	var side := signf(a.door.x)
	a.mode = Mode.IN if inward else Mode.OUT
	a.clock = 0
	a.play(("enter_" if inward else "exit_")+("r" if side>0 else "l"))
	a.old_frame = a.pose()
	a.place = doorway(Vector2(a.door.x-side*ABEAM,a.door.y))
	a.yaw = atan2(-movers[0].axis_z.x,-movers[0].axis_z.y)
	door_moved.emit(side,a.door.y,true)
	rouse(a)

# Out of the car by a door and on to a place on the sidewalk.
func drop_off(a: Agent,door: Vector2,home: Vector2,loop: int) -> void:
	var out := doorway(door)
	var facing := out-movers[0].at
	a.fixed = false
	a.settle(doorway(Vector2(0,door.y)),atan2(facing.x,facing.y),Mode.OUT)
	a.door = door
	if a.clips.has("exit_l"):
		a.home = home
		a.loop = loop
		board(a,false)
		return
	a.size = 0.4
	a.from = a.place
	a.goal = out
	a.home = home
	a.loop = loop
	a.play("board",-a.clips.board[1]/a.clips.board[2]/BOARDING)
	rouse(a)

# From the car to the sidewalk, and from then on just another person.
func walk_off(a: Agent) -> void:
	# Out of the car and on their way: round whatever stands between.
	a.seeking = true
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
		if npc.cruise<1.5 or npc.aloft:
			continue
		var d := middle-Vector2(npc.position.x,npc.position.z)
		var away := d.length()
		# Far enough to brake, or already past the stripes.
		if away<half+6+npc.cruise*2.4 and d.dot(Vector2(-npc.basis.z.x,-npc.basis.z.z))>-3:
			return false
	return true

func cross(a: Agent,dt: float,traffic: Node) -> void:
	a.clock += dt
	if a.beat%4==0 or a.awake<=tick and not a.road:
		a.patience = float(a.clock>0.4 and cut_off(a))
	if a.patience>0:
		a.play("idle")
		return
	var late := a.crossing and open(traffic.lights,a.crossing)<1.0
	a.crossed = tick
	a.play("run" if late and a.haste>2 else "walk")
	if travel(a,a.goal,a.haste*0.8 if late else a.pace*1.4,dt):
		a.way = 1 if random.randf()<0.5 else -1
		join(a)

# Is a vehicle about to pass right ahead of somebody on the roadway? The traffic does
# not wait for people, so it is they who let it go by.
func cut_off(a: Agent) -> bool:
	var way := (a.goal-a.place).normalized()
	for npc: Body in flow.cars:
		var d := a.place-Vector2(npc.position.x,npc.position.z)
		if npc.cruise<0.5 or npc.aloft or d.length_squared()>400:
			continue
		var dir := -Vector2(npc.basis.z.x,npc.basis.z.z)
		var across := dir.orthogonal()
		var side := d.dot(across)
		var room := absf(side)-npc.size.x/2-a.radius
		# In front of it already: the sooner they leave the better.
		if room<0.1 or room>1.7 or side*way.dot(across)>=0:
			continue
		var ahead := d.dot(dir)
		if ahead>-npc.size.z/2-0.5 and ahead<npc.size.z/2+1+npc.cruise*1.6:
			return true
	return false

func hide_cat(a: Agent) -> void:
	a.mode = Mode.RUN
	a.clock = 0
	a.from = a.place
	a.goal = a.perch
	a.speed = a.haste
	a.wander = 1
	a.planned = tick
	a.play("run")

# On the ground a flock walks about together: every few seconds they all move the same
# way, each keeping its place among the others, then stop to peck. Without chance, so that
# it is the same for every player.
func graze(a: Agent) -> bool:
	var flock := int(a.along)
	var turn := (tick+flock*131)/420
	var to := a.home+Vector2.from_angle(turn*2.4+flock)*1.4*float(turn%2)
	if a.place.distance_squared_to(to)<0.09 or way_out(a.place,to)<0.95:
		return false
	a.goal = to
	a.after = Mode.STAND
	a.mode = Mode.GO
	a.clock = 0
	a.play("walk")
	return true

# Pigeons: they take off as the player comes near, run from other slow vehicles and take
# off before fast ones, and one bird that leaves takes the whole flock with it.
func flutter(a: Agent,m: Mover) -> void:
	# GO: one that is walking back to its place.
	if a.mode!=Mode.STAND and a.mode!=Mode.GO and a.mode!=Mode.RUN and a.mode!=Mode.LAND:
		return
	rouse(a)
	var away := a.place-m.at
	if not m.player and m.speed<3.5 and a.mode!=Mode.LAND:
		if a.mode==Mode.STAND:
			a.mode = Mode.RUN
			a.clock = -1.2
			a.from = away.normalized().rotated(a.id%5*0.3-0.6)
			a.span = 0
		return
	for bird: Agent in flocks[int(a.along)]:
		if bird.mode==Mode.STAND or bird.mode==Mode.GO or bird.mode==Mode.RUN and bird.span==0 or bird.mode==Mode.LAND and bird.lift<3:
			rouse(bird)
			var flying := bird.mode==Mode.LAND
			bird.mode = Mode.FLY if flying else Mode.RUN
			# The closest first, and a wave through the others.
			bird.clock = 0.0 if flying else -0.03*minf(6,bird.place.distance_to(a.place)*2)
			bird.span = 1
			away = bird.place-m.at
			var ahead := away.dot(m.dir)
			var side := signf(away.dot(m.side)-m.bend*ahead*ahead/2)
			bird.from = (m.side*(side if side!=0 else 1.0)+m.dir*0.35).normalized()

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
			if bird.mode!=Mode.STAND and bird.mode!=Mode.GO and not (bird.mode==Mode.RUN and bird.span==0):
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

# --- the other side of the rule --------------------------------------------

# Is somebody within the footprint of something, and as high as it is?
func inside(a: Agent,m: Mover,at: Vector2,margin: float) -> bool:
	if a.lift>m.high or a.lift+a.height<m.low:
		return false
	var d := at-m.at
	return absf(d.dot(m.axis_x))<m.half.x+margin and absf(d.dot(m.axis_z))<m.half.y+margin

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
