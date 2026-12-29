extends Node3D
const Body = preload("traffic_body.gd")
const Flow = preload("flow.gd")
const Signals = preload("signals.gd")
const Streets = preload("streets.gd")
const Soil = preload("soil.gd")
const Tiers = preload("tiers.gd")
const Ruins = preload("ruins.gd")
const Scatter = preload("view/scatter.gd")
const Shades = preload("view/shades.gd")
const Profile = preload("view/profile.gd")
# A body has just been swapped for its pieces.
signal broke(npc: Node)
# Something at rest or on its lane was hit: by whom it came from, and how fast.
signal struck(npc: Node,relative: Vector3,origin: Vector3)
const COLORS := [Color("e34936"),Color("158887"),Color("f9edca"),Color("2874ce"),Color("bdc3c9"),Color("942d53")]
const HATCH := Vector3(1.85,1.5,4.1)
# Room that the traffic leaves around it while people get in and out.
const BERTH := Vector3(2.2,0,4)
# Chaos budget: past it, props topple whole instead of splitting.
const MAX_PIECES := 45
const MAX_BREAKS := 4
# The map is far larger than what can be alive at once: vehicles and objects
# follow the driver, and change place only where nobody sees it.
const VEHICLES := 120
# Enough for 19 out of 20 places of the city; elsewhere the nearest ones are bodies.
const STOCK := {Body.Kind.POLE:30,Body.Kind.TREE:40,Body.Kind.CART:8,Body.Kind.CONE:32,Body.Kind.BARRICADE:6,Body.Kind.SIGNAL:16,
	Body.Kind.BIN:30,Body.Kind.CRATES:20,Body.Kind.BENCH:12,Body.Kind.SIGN:12,Body.Kind.VASE:20,Body.Kind.BOOTH:11,Body.Kind.STALL:12}
# Metres from the driver: where vehicles show up and where they are given up.
const CLOSE := 45.0
const FAR := 175.0
const GONE := 215.0
# Up to here objects are bodies that can be hit; beyond, only a drawing.
const REACH := 100.0
# What was broken comes back whole after this long without any player this close to it.
const MENDS := 30.0
const PRESENCE := 60.0
var streets: Streets
var focus := Vector2.ZERO
# Tests keep the neighbourhood alive around a place while the car is elsewhere.
var anchor := Vector2.INF
# Whoever is looking, after the first step of a match.
var eye: Camera3D
var clock := 0.0
var flow := Flow.new()
var lights := Signals.new()
var fleet: Array[Body] = []
var vehicles: Array[Body] = []
var broken: Array[Body] = []
var props: Array[Body] = []
# Bodies without a place now, by kind.
var spare := {}
var waiting: Array[Body] = []
var nearby: Array = []
# Kinds that are drawn beyond REACH.
var drawing := {}
var scatter := Scatter.new()
var shades := Shades.new()
# What is broken, as every player must see it.
var ruins := Ruins.new()
var finer := 1.0
var cards := true
var turn := 0
var probe := PhysicsShapeQueryParameters3D.new()
var room := PhysicsShapeQueryParameters3D.new()
var sight := PhysicsRayQueryParameters3D.new()
var random := RandomNumberGenerator.new()
var impacts := 0
var breaks := 0
# Microseconds spent in step(), read and cleared by metrics.gd.
var cost := 0
# The loose ones of the fleet, and Body.turnover when they were listed.
var wrecked: Array[Body] = []
var listed := -1
# Whether something moved since the shades were last drawn.
var moved := false
var driver: Node3D
# People on the roadway, as hazards without a body.
var walkers: Array = []
# Fastest that a loose fragment may fly.
const FLING := 26.0
# No crash throws a vehicle faster than this; the physics engine sometimes does.
const HURL := 40.0

func _ready() -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.89,1.48,4.95)
	probe.shape = shape
	probe.collision_mask = 26
	room.shape = BoxShape3D.new()
	room.collision_mask = 22
	sight.collision_mask = 1
	add_child(lights)
	for i in VEHICLES:
		var type: int = [1,0,2,1,3,1,2,1,0,1][i%10]
		var npc := spawn(type,COLORS[(i+i/14*3)%COLORS.size()])
		npc.lane = 0
		vehicles.append(npc)
	for kind: int in STOCK:
		spare[kind] = []
		for i: int in STOCK[kind]:
			var prop := spawn(kind,Color.WHITE)
			props.append(prop)
			if kind==Body.Kind.SIGNAL:
				lights.mount(prop.model,prop.size.y)
	for kind: int in [Body.Kind.POLE,Body.Kind.TREE,Body.Kind.SIGNAL]:
		drawing[kind] = Body.library[[kind,Color.WHITE]].lean
	add_child(scatter)
	add_child(shades)
	shades.setup(VEHICLES+1)
	struck.connect(func(npc: Body,_relative: Vector3,_origin: Vector3):
		if npc.spot:
			ruins.mark(npc.spot.id,npc.spot.at,true))
	adjust(Profile.open())
	if streets:
		scatter.lay(streets,drawing,Body.SIZES.map(func(v): return v.y))
		reset()

# The graphics profile. It changes how things look, never what they do.
func adjust(profile: Profile) -> void:
	finer = profile.lod
	scatter.adjust(profile)
	shades.adjust(profile)

# The streets outlive the match: they must not remember anybody.
func _exit_tree() -> void:
	if streets:
		streets.forget()

func spawn(kind: int,paint: Color) -> Body:
	var npc := Body.new()
	npc.setup(kind,paint)
	add_child(npc)
	npc.id = fleet.size()
	fleet.append(npc)
	return npc

# Moves everything to the streets of a map.
func settle_in(map: Streets) -> void:
	streets = map
	flow.streets = map
	if is_node_ready():
		scatter.lay(streets,drawing,Body.SIZES.map(func(v): return v.y))

func restore(npc: Body) -> void:
	npc.repair()
	npc.transform = npc.next_slot
	npc.motion = Vector3.ZERO

# Out of the way until there is a place for it.
func put_away(npc: Body) -> void:
	npc.repair()
	npc.collision_layer = 0
	npc.collision_mask = 0
	npc.motion = Vector3.ZERO
	npc.position = Vector3(0,-500,0)
	npc.next_slot = npc.transform
	npc.hide()
	if npc.lane>=0:
		flow.leave(npc)
		if not npc in waiting:
			waiting.append(npc)
	else:
		if npc.spot:
			npc.spot.owner = null
			scatter.mask(npc.spot,not ruins.standing(npc.spot.id))
			npc.spot = null
		if not npc in spare[npc.kind]:
			spare[npc.kind].append(npc)

func look_from(at: Vector3) -> void:
	focus = Vector2(at.x,at.z) if anchor==Vector2.INF else anchor
	Tiers.players = PackedVector2Array([focus])

func reset() -> void:
	eye = null
	impacts = 0
	breaks = 0
	clock = 0
	random.seed = 41
	broken.clear()
	walkers.clear()
	lights.reset()
	flow.streets = streets
	flow.reset()
	var fallen := ruins.down()
	ruins.entries.clear()
	for npc in fleet:
		put_away(npc)
	for e: Ruins.Entry in fallen:
		scatter.mask(streets.spots[e.spot],false)
	if not streets:
		return
	nearby.clear()
	arrange()
	nearby = streets.ways_near(focus,FAR)
	for npc in waiting.duplicate():
		for attempt in 200:
			if summon(npc,14):
				break

# --- vehicles come and go ---------------------------------------------------

# Would the player notice something appearing or vanishing there?
func watched(p: Vector3) -> bool:
	if not eye:
		return false
	var away := Vector2(p.x,p.z).distance_to(focus)
	if away>GONE+60:
		return false
	# A few metres around it too: in a moment the view will have moved.
	var wide := 3+away*0.06
	for side: Vector3 in [Vector3(0,1,0),Vector3(0,3,0),Vector3(wide,2,0),Vector3(-wide,2,0),Vector3(0,2,wide),Vector3(0,2,-wide)]:
		if not eye.is_position_in_frustum(p+side):
			continue
		sight.from = eye.global_position
		sight.to = p+side
		if get_world_3d().direct_space_state.intersect_ray(sight).is_empty():
			return true
	return false

# Tries one place for a vehicle.
func summon(npc: Body,close := CLOSE) -> bool:
	if nearby.is_empty():
		return false
	var way: Streets.Way = nearby[random.randi()%nearby.size()]
	var margin := npc.size.z/2+1.5
	# Longer and wider streets deserve more of them.
	if way.length<margin*2+6 or random.randf()*160>way.length*way.lanes.size():
		return false
	var lane := random.randi()%way.lanes.size()
	if npc.kind==Body.Kind.TRUCK:
		lane = way.lanes.size()-1
	var distance := random.randf_range(margin,way.length-margin-4)
	var p := way.at(distance)
	var away := p.distance_to(focus)
	if away<close or away>FAR:
		return false
	for o: Body in way.cars:
		if not o.turn and absf(o.distance-distance)<(o.size.z+npc.size.z)/2+7 and (o.lane==lane or absf(way.lanes[o.lane]+o.offset-way.lanes[lane])<2.4):
			return false
	if distance<30:
		# Somebody may be coming out of the junction behind.
		for o: Body in streets.knots[way.start].inside:
			if o.plan and o.plan.to==way or o.turn and o.turn.to==way:
				return false
	for t: Flow.Hazard in walkers:
		if Vector2(t.frame.origin.x,t.frame.origin.z).distance_squared_to(p)<400:
			return false
	if way.twin:
		for o: Body in way.twin.cars:
			if o.offset<-0.6 and o.position.distance_to(Vector3(p.x,o.position.y,p.y))<30:
				return false
	var ground := Soil.ground(p)
	if watched(ground):
		return false
	flow.enter(npc,way,lane,distance)
	if eye:
		room.shape.size = npc.size+Vector3(0.4,-0.1,2)
		room.transform = npc.next_slot
		room.exclude = [npc.get_rid()]
		if not get_world_3d().direct_space_state.intersect_shape(room,1).is_empty():
			flow.leave(npc)
			return false
	waiting.erase(npc)
	npc.show()
	restore(npc)
	return true

# Puts a vehicle in a lane by hand.
func put(npc: Body,way: Streets.Way,lane: int,distance: float) -> void:
	put_away(npc)
	waiting.erase(npc)
	flow.enter(npc,way,lane,distance)
	npc.show()
	restore(npc)

func renew() -> void:
	if turn%8==0:
		nearby = streets.ways_near(focus,FAR)
	# One or two are looked at in each step.
	var npc := vehicles[flow.tick%vehicles.size()]
	if npc.way and not npc.loose:
		var away := Vector2(npc.position.x,npc.position.z).distance_to(focus)
		# The city never seizes up: whoever is stuck out of sight starts elsewhere.
		if (away>FAR or npc.still>45 and away>CLOSE) and not watched(npc.position):
			put_away(npc)
	if not waiting.is_empty():
		var next := waiting[flow.tick%waiting.size()]
		for attempt in 8:
			if summon(next):
				break

# --- objects follow the driver ----------------------------------------------

func arrange() -> void:
	var kinds := {}
	for s: Streets.Spot in streets.spots_near(focus,REACH):
		if STOCK.has(s.kind):
			kinds.get_or_add(s.kind,[]).append(s)
	var wanted := {}
	for kind: int in kinds:
		var near: Array = kinds[kind]
		if near.size()>STOCK[kind]:
			# Not enough bodies for all of them: the nearest ones have theirs.
			near.sort_custom(func(a,b): return a.at.distance_squared_to(focus)<b.at.distance_squared_to(focus))
			near.resize(STOCK[kind])
		for s: Streets.Spot in near:
			wanted[s] = true
	for prop in props:
		if prop.spot and not wanted.has(prop.spot):
			if not prop.loose:
				put_away(prop)
			elif prop.spot.at.distance_to(focus)>REACH*1.5 and prop.unseen>4:
				# Needed elsewhere. The place itself stays empty for a while.
				prop.spot.back = clock+MENDS-prop.unseen
				put_away(prop)
	mend()
	for s: Streets.Spot in wanted:
		if not s.owner and ruins.standing(s.id) and not spare[s.kind].is_empty():
			occupy(spare[s.kind].pop_back(),s)

# Empty places get their object back once nobody has been around for long enough, and
# only where nobody sees it.
func mend() -> void:
	for e: Ruins.Entry in ruins.down():
		var s := streets.spots[e.spot]
		if s.owner:
			continue
		if Tiers.away(s.at)<PRESENCE:
			s.back = maxf(s.back,clock+MENDS)
		elif s.back<=clock and not watched(Soil.ground(s.at)):
			ruins.mark(s.id,s.at,false)
			scatter.mask(s,false)

func occupy(prop: Body,s: Streets.Spot) -> void:
	prop.spot = s
	s.owner = prop
	prop.original = s.frame(prop.size.y)
	prop.next_slot = prop.original
	prop.show()
	scatter.mask(s,true)
	if s.kind==Body.Kind.SIGNAL:
		lights.wire(prop.model,s.light)
	restore(prop)

# Cards seen from straight above would vanish, so the aerial view keeps models.
func billboards(on: bool) -> void:
	cards = on
	if not on:
		for prop in props:
			prop.stand_in(false)

# A few props per tick are enough to follow the camera.
func detail(cam: Camera3D) -> void:
	turn = (turn+1)%16
	for i in range(turn,props.size(),16):
		if props[i].spot:
			var away := cam.position.distance_to(props[i].position)
			props[i].stand_in(cards and away>minf(props[i].modelled()*finer,REACH)-(6.0 if props[i].distant else 0.0),cam.position)

func can_break() -> bool:
	var pieces := 0
	for npc in broken:
		pieces += npc.fragments.size()
	breaks += 1
	return breaks<=MAX_BREAKS and pieces<MAX_PIECES

func step(dt: float,car: CharacterBody3D,cam: Camera3D) -> void:
	var began := Time.get_ticks_usec()
	clock += dt
	breaks = 0
	moved = true
	driver = car
	if listed!=Body.turnover:
		listed = Body.turnover
		wrecked = fleet.filter(func(npc): return npc.loose)
	broken = wrecked.duplicate()
	eye = cam
	look_from(car.position)
	var hazards: Array = [Flow.Hazard.new(car.transform,HATCH+BERTH if car.held else HATCH,car.velocity,car)]
	for npc in broken:
		if npc.lane>=0:
			flow.leave(npc)
			hazards.append(Flow.Hazard.new(npc.transform,npc.size,npc.linear_velocity,npc))
	hazards.append_array(walkers)
	lights.step(dt)
	flow.focus = focus
	flow.advance(dt,lights,hazards)
	for npc in flow.due:
		if npc.distance==npc.seat and npc.offset==npc.berth and npc.lies:
			npc.motion = Vector3.ZERO
			continue
		npc.next_slot = flow.slot(npc)
		npc.motion = (npc.next_slot.origin-npc.position)/npc.lapse
		npc.transform = npc.next_slot
	for npc in broken:
		recover(npc,dt,car,cam)
	renew()
	if turn==3:
		arrange()
		scatter.thin(focus)
	# Whatever has just been put back is no wreck any more.
	if listed!=Body.turnover:
		broken = broken.filter(func(npc): return npc.loose)
	detail(cam)
	hit(car)
	cost += Time.get_ticks_usec()-began

# A slow phone takes several steps for each picture: the shades need only the last.
func _process(_dt: float) -> void:
	if moved and is_visible_in_tree():
		var began := Time.get_ticks_usec()
		moved = false
		shades.follow(vehicles,driver,HATCH)
		cost += Time.get_ticks_usec()-began

# Undoes a step in which the solver threw something away, before it is drawn.
func settle(body: RigidBody3D,sane: Transform3D) -> Transform3D:
	if body.linear_velocity.length_squared()>HURL*HURL:
		body.transform = sane
		body.linear_velocity = body.linear_velocity.limit_length(4)
		body.angular_velocity = body.angular_velocity.limit_length(2)
	return body.transform

# In the picture, even behind a building: what the renderer leaves out depends on the
# phone, and what happens in a match must not.
static func framed(cam: Camera3D,p: Vector3,wide: float) -> bool:
	for side: Vector3 in [Vector3.ZERO,cam.basis.x*wide,-cam.basis.x*wide,Vector3.UP*wide]:
		if cam.is_position_in_frustum(p+side):
			return true
	return false

# Wrecks and debris return to their place only far away and out of sight.
func recover(npc: Body,dt: float,car: Node3D,cam: Camera3D) -> void:
	# Thrown over the boundary: stop simulating it, the usual rules bring it back.
	var bottom := Soil.height(Vector2(npc.position.x,npc.position.z))-14
	if npc.position.y<bottom and not npc.freeze:
		npc.freeze = true
	npc.sane = settle(npc,npc.sane)
	npc.calm(dt)
	var seen := framed(cam,npc.position,npc.size.z/2) or car.position.distance_to(npc.position)<32
	for i in npc.fragments.size():
		var piece := npc.fragments[i]
		npc.spots[i] = settle(piece,npc.spots[i])
		# Squeezed between two bodies a piece may shoot off or slip under the street.
		if piece.linear_velocity.length_squared()>FLING*FLING:
			piece.linear_velocity = piece.linear_velocity.limit_length(FLING)
		if piece.position.y<bottom and not piece.freeze:
			piece.freeze = true
		if cam.is_position_in_frustum(piece.position) or car.position.distance_to(piece.position)<32:
			seen = true
	npc.unseen = 0.0 if seen else npc.unseen+dt
	if npc.lane>=0:
		if npc.unseen>=5:
			put_away(npc)
		return
	if npc.unseen<30 or car.position.distance_to(npc.next_slot.origin)<40:
		return
	if cam.is_position_in_frustum(npc.next_slot.origin):
		return
	room.shape.size = npc.size+Vector3(0.4,-0.1,0.4)
	room.transform = npc.next_slot
	room.exclude = [npc.get_rid()]
	if get_world_3d().direct_space_state.intersect_shape(room,1).is_empty():
		restore(npc)
		if npc.spot:
			ruins.mark(npc.spot.id,npc.spot.at,false)

func hit(car: CharacterBody3D) -> void:
	var origin := car.position+Vector3.UP*0.8
	probe.transform = Transform3D(car.basis,origin)
	for result in get_world_3d().direct_space_state.intersect_shape(probe,16):
		var npc := result.collider as Body
		if not npc:
			# Loose debris is kicked aside, out of the view, and never slows the driver.
			var piece: RigidBody3D = result.collider
			if piece.linear_velocity.length()<car.speed*0.5:
				var side := 1.0 if (piece.position-origin).dot(car.basis.x)>=0 else -1.0
				piece.linear_velocity = car.velocity*0.6+car.basis.x*side*(3+car.speed*0.25)+Vector3.UP
		elif npc.loose:
			car.velocity -= npc.shove(car.velocity,origin)
		else:
			npc.strike(car.velocity,origin)
			if npc.loose:
				impacts += 1
				car.velocity *= 1-npc.resistance()
