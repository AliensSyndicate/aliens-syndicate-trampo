extends Node3D
const Body = preload("traffic_body.gd")
const Flow = preload("flow.gd")
const Signals = preload("signals.gd")
const Streets = preload("streets.gd")
const Soil = preload("soil.gd")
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
const VEHICLES := 40
const STOCK := {Body.Kind.POLE:44,Body.Kind.TREE:44,Body.Kind.CART:8,Body.Kind.CONE:16,Body.Kind.BARRICADE:8,Body.Kind.SIGNAL:16}
# Metres from the driver: where vehicles show up and where they are given up.
const CLOSE := 45.0
const FAR := 175.0
const GONE := 215.0
# Up to here objects are bodies that can be hit; beyond, only a drawing.
const REACH := 100.0
const HORIZON := 340.0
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
var drawing := {}
var drawn := {}
var drawn_at := Vector2.INF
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
		var node := MultiMeshInstance3D.new()
		node.multimesh = MultiMesh.new()
		node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		node.multimesh.mesh = Body.library[[kind,Color.WHITE]].whole
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3(-2000,-200,-2000),Vector3(4000,400,4000))
		add_child(node)
		drawing[kind] = node.multimesh
	if streets:
		reset()

# The streets outlive the match: they must not remember anybody.
func _exit_tree() -> void:
	if streets:
		streets.forget()

func spawn(kind: int,paint: Color) -> Body:
	var npc := Body.new()
	npc.setup(kind,paint)
	add_child(npc)
	fleet.append(npc)
	return npc

# Moves everything to the streets of a map.
func settle_in(map: Streets) -> void:
	streets = map
	drawn.clear()
	flow.streets = map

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
			npc.spot = null
		if not npc in spare[npc.kind]:
			spare[npc.kind].append(npc)

func look_from(at: Vector3) -> void:
	focus = Vector2(at.x,at.z) if anchor==Vector2.INF else anchor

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
	for npc in fleet:
		put_away(npc)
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
	var near := streets.spots_near(focus,REACH)
	near = near.filter(func(s): return STOCK.has(s.kind))
	near.sort_custom(func(a,b): return a.at.distance_squared_to(focus)<b.at.distance_squared_to(focus))
	var left := {}
	var wanted := {}
	for s: Streets.Spot in near:
		var have: int = left.get(s.kind,STOCK[s.kind])
		if have>0:
			left[s.kind] = have-1
			wanted[s] = true
	for prop in props:
		if prop.spot and not wanted.has(prop.spot):
			if not prop.loose:
				put_away(prop)
			elif prop.spot.at.distance_to(focus)>REACH*1.5 and prop.unseen>4:
				# Needed elsewhere. The place itself stays empty for a while.
				prop.spot.back = clock+30-prop.unseen
				put_away(prop)
	for s: Streets.Spot in wanted:
		if not s.owner and s.back<=clock and not spare[s.kind].is_empty():
			occupy(spare[s.kind].pop_back(),s)

func occupy(prop: Body,s: Streets.Spot) -> void:
	prop.spot = s
	s.owner = prop
	var high := Soil.height(s.at)
	prop.original = Transform3D(Basis(Vector3.UP,s.turn),Vector3(s.at.x,high+prop.size.y/2+0.015,s.at.y))
	prop.next_slot = prop.original
	prop.show()
	if s.kind==Body.Kind.SIGNAL:
		lights.wire(prop.model,s.light)
	restore(prop)

# Everything too far to be hit is drawn in one go per kind.
func paint_far() -> void:
	drawn_at = focus
	var size := Streets.CELL
	var from := Vector2i(((focus-Vector2.ONE*HORIZON)/size).floor())
	var to := Vector2i(((focus+Vector2.ONE*HORIZON)/size).floor())
	for kind: int in drawing:
		var high: float = Body.SIZES[kind].y/2
		var buffer := PackedFloat32Array()
		for x in range(from.x,to.x+1):
			for y in range(from.y,to.y+1):
				var cell := Vector2i(x,y)
				if not streets.spot_cells.has(cell):
					continue
				var middle := (Vector2(cell)+Vector2.ONE*0.5)*size
				var away := middle.distance_to(focus)
				if away>HORIZON:
					continue
				var close := away<REACH*1.5+size
				var key := Vector3i(x,y,kind)
				if not close and drawn.has(key):
					buffer.append_array(drawn[key])
					continue
				var part := PackedFloat32Array()
				for s: Streets.Spot in streets.spot_cells[cell]:
					if s.kind!=kind or close and (s.owner or s.back>clock):
						continue
					var c := cos(s.turn)
					var n := sin(s.turn)
					part.append_array([c,0,n,s.at.x, 0,1,0,s.high+high, -n,0,c,s.at.y])
				if not close:
					drawn[key] = part
				buffer.append_array(part)
		var mesh: MultiMesh = drawing[kind]
		mesh.instance_count = buffer.size()/12
		if not buffer.is_empty():
			mesh.buffer = buffer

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
			props[i].stand_in(cards and away>Body.FAR-(6.0 if props[i].distant else 0.0),cam.position)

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
	broken.clear()
	eye = cam
	look_from(car.position)
	var hazards: Array = [Flow.Hazard.new(car.transform,HATCH+BERTH if car.held else HATCH,car.velocity,car)]
	for npc in fleet:
		if npc.loose:
			broken.append(npc)
			if npc.lane>=0:
				flow.leave(npc)
				hazards.append(Flow.Hazard.new(npc.transform,npc.size,npc.linear_velocity,npc))
	hazards.append_array(walkers)
	lights.step(dt)
	flow.focus = focus
	flow.advance(dt,lights,hazards)
	for i in flow.cars.size():
		var npc := flow.cars[i]
		# In the distance half of them move in one step and half in the next.
		var far := not flow.near(npc,Flow.DETAIL)
		if far and (flow.tick+i)%2==0:
			continue
		npc.next_slot = flow.slot(npc)
		npc.motion = (npc.next_slot.origin-npc.position)/(dt*2 if far else dt)
		npc.transform = npc.next_slot
	for npc in broken:
		recover(npc,dt,car,cam)
	renew()
	if turn==3:
		arrange()
	elif turn==11 and focus.distance_to(drawn_at)>12:
		paint_far()
	# Whatever has just been put back is no wreck any more.
	broken = broken.filter(func(npc): return npc.loose)
	detail(cam)
	hit(car)
	cost += Time.get_ticks_usec()-began

# Undoes a step in which the solver threw something away, before it is drawn.
func settle(body: RigidBody3D,sane: Transform3D) -> Transform3D:
	if body.linear_velocity.length_squared()>HURL*HURL:
		body.transform = sane
		body.linear_velocity = body.linear_velocity.limit_length(4)
		body.angular_velocity = body.angular_velocity.limit_length(2)
	return body.transform

# Wrecks and debris return to their place only far away and out of sight.
func recover(npc: Body,dt: float,car: Node3D,cam: Camera3D) -> void:
	# Thrown over the boundary: stop simulating it, the usual rules bring it back.
	var bottom := Soil.height(Vector2(npc.position.x,npc.position.z))-14
	if npc.position.y<bottom and not npc.freeze:
		npc.freeze = true
	npc.sane = settle(npc,npc.sane)
	npc.calm(dt)
	var seen := npc.detector.is_on_screen() or car.position.distance_to(npc.position)<32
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
