extends Node3D
const Body = preload("traffic_body.gd")
const Furniture = preload("gataki/furniture.gd")
const Flow = preload("flow.gd")
const Signals = preload("signals.gd")
const Streets = preload("streets.gd")
const Soil = preload("soil.gd")
const Tiers = preload("tiers.gd")
const Ruins = preload("ruins.gd")
const Scatter = preload("view/scatter.gd")
const Ranges = preload("view/ranges.gd")
const Flora = preload("flora/flora.gd")
const Shades = preload("view/shades.gd")
const Profile = preload("view/profile.gd")
const FleetScaler = preload("view/fleet_scaler.gd")
const VehicleMaterials = preload("materials/vehicle_materials.gd")
# A body has just been swapped for its pieces.
signal broke(npc: Node)
# Something at rest or on its lane was hit: by whom it came from, and how fast.
signal struck(npc: Node,relative: Vector3,origin: Vector3)
# The driver hit something: where, how hard in metres per second, and what.
signal felt(at: Vector3,push: Vector3,npc: Node)
# The same blow as it was given, for whoever has to hear of it: see net/client.gd.
signal dealt(npc: Node,incoming: Vector3,origin: Vector3,blow: RefCounted)
const COLORS := [Color("e34936"),Color("158887"),Color("f9edca"),Color("2874ce"),Color("bdc3c9"),Color("942d53")]
# Of the buses.
const LIVERIES := [Color("c8372d"),Color("1f6fb2"),Color("2f8f4e")]
# Room that the traffic leaves around it while people get in and out.
const BERTH := Vector3(2.2,0,4)
# Chaos budget: past it, props topple whole instead of splitting.
const MAX_PIECES := 36
const MAX_BREAKS := 4
# The map is far larger than what can be alive at once: vehicles and objects
# follow the driver, and change place only where nobody sees it. These are for each
# player; those who are close to one another share the same ones.
const VEHICLES := 60
# Metres of lane for each of them on an avenue. Elsewhere there are as many fewer as
# the street is meant to have, see atlas.gd: where all the streets around are quiet,
# fewer than VEHICLES are about.
const SPACING := 45.0
# One in so many is parked, where there is a street for it, this far from the corners
# and from each other.
const PARKED := 6
const CORNER := 15.0
const SNUG := 1.6
# So many wrecks around each player are kept for as long as somebody may see them. With
# more, they leave as soon as they are out of the picture: no junction fills up for good.
const PILE := 10
# Enough for 19 out of 20 places of the city; elsewhere the nearest ones are bodies.
const STOCK := {Body.Kind.POLE:30,Body.Kind.TREE:140,Body.Kind.CART:8,Body.Kind.CONE:32,Body.Kind.BARRICADE:6,Body.Kind.SIGNAL:16,
	Body.Kind.BIN:30,Body.Kind.CRATES:20,Body.Kind.BENCH:34,Body.Kind.SIGN:12,Body.Kind.VASE:20,Body.Kind.BOOTH:11,Body.Kind.STALL:12,Body.Kind.BAGS:30}
# Metres from the driver: where vehicles show up and where they are given up.
const CLOSE := 45.0
const FAR := 175.0
const GONE := 215.0
# Up to here objects are bodies that can be hit; beyond, only a drawing.
const REACH := 100.0
# What was broken comes back whole after this long without any player this close to it.
const MENDS := 30.0
const PRESENCE := 60.0
# Memory caps for recently passed vehicles and broken sidewalk props.
const MAX_CAR_MEMO := 120
const MAX_DEBRIS_MEMO := 80
const WRECK_UNSEEN := 15.0

class CarMemo:
	var npc: Body
	var loose := false
	var parked := false
	var way: Streets.Way
	var lane := 0
	var distance := 0.0
	var offset := 0.0
	var target_offset := 0.0
	var cruise := 0.0
	var target_speed := 0.0
	var yaw := 0.0
	var temper := 1.0
	var transform := Transform3D.IDENTITY
	var linear_velocity := Vector3.ZERO
	var angular_velocity := Vector3.ZERO
	var sleeping := false
	var frozen := false
	var age := 0.0
	var at := Vector2.ZERO
	var saved_at := 0.0
	var expires_at := 0.0

class DebrisMemo:
	var spot_id := -1
	var at := Vector2.ZERO
	var meshes: Array[MeshInstance3D] = []
	var permanent := false
	var expires_at := 0.0
var streets: Streets
# How many players there may be: one on a phone, all of them on a server.
var seats := 1
# Vehicles beyond those, for whoever does not choose which ones there are.
var extra := 0
# Their cars, where they are and what they look through, in the same order. The
# first one is the player of this phone.
var cars: Array = []
# Cars of other players that are driven somewhere else: see net/local_match.gd.
var neighbours: Array = []
var places := PackedVector2Array()
var eyes: Array[Camera3D] = []
var focus := Vector2.ZERO
# Tests keep the neighbourhood alive around a place while the car is elsewhere.
var anchor := Vector2.INF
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
# Ways around each of the places, and how many vehicles there are.
var around: Array[Array] = []
var company := PackedInt32Array()
# How many each player should have around, by the streets that are there, and the share of
# each of those streets, added up.
var quota := PackedInt32Array()
var shares: Array[PackedFloat32Array] = []
# Those of them where one may park.
var bays: Array[Array] = []
# Kinds that are drawn beyond REACH.
var drawing := {}
var debris := Node3D.new()
var scatter := Scatter.new()
var shades := Shades.new()
var scaler := FleetScaler.new()
var base_lod := 1.0
# What is broken, as every player must see it.
var ruins := Ruins.new()
# Recent vehicles and broken sidewalk debris kept in memory when out of range.
var car_memory := {} # npc.id -> CarMemo
var debris_memory := {} # spot.id -> DebrisMemo
var suppress_memory := false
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
# Fastest that a loose fragment may fly.
const FLING := 26.0
# No crash throws a vehicle faster than this; the physics engine sometimes does.
const HURL := 40.0

func _ready() -> void:
	probe.shape = BoxShape3D.new()
	probe.collision_mask = 26
	room.shape = BoxShape3D.new()
	room.collision_mask = 22
	sight.collision_mask = 1
	add_child(lights)
	add_child(debris)
	for i in VEHICLES*seats+extra:
		var look := looks(i)
		var npc := spawn(look[0],look[1])
		npc.lane = 0
		vehicles.append(npc)
	for kind: int in STOCK:
		spare[kind] = []
		for i: int in STOCK[kind]*seats:
			var prop := spawn(kind,Color.WHITE)
			props.append(prop)
			if kind==Body.Kind.SIGNAL:
				lights.mount(prop.model)
	for kind: int in [Body.Kind.POLE,Body.Kind.TREE,Body.Kind.SIGNAL]:
		drawing[kind] = Body.library[[kind,Color.WHITE]].lean
	if Furniture.enabled:
		var pole_far := Furniture.centered_mesh("pole_modern",Body.SIZES[Body.Kind.POLE].y)
		if pole_far:
			drawing[Body.Kind.POLE] = pole_far
	add_child(scatter)
	add_child(shades)
	shades.setup(vehicles.size()+1)
	struck.connect(func(npc: Body,relative: Vector3,_origin: Vector3):
		if npc.spot:
			fallen(npc,relative))
	adjust(Profile.open())
	if streets:
		scatter.lay(streets,drawing,Body.SIZES.map(func(v): return v.y))
		reset()

# Kind and paint of a vehicle, by its number: the same everywhere.
static func looks(i: int) -> Array:
	var kind: int = [1,0,2,1,3,1,Body.Kind.TOW,1,0,1,1,0,2,1,Body.Kind.BUS,1,2,1,0,1][i%20]
	return [kind,LIVERIES[i/20%LIVERIES.size()] if kind==Body.Kind.BUS else COLORS[(i+i/14*3)%COLORS.size()]]

# An object has just been knocked over or broken.
func fallen(prop: Body,_relative: Vector3) -> void:
	ruins.mark(prop.spot.id,prop.spot.at,true)

# The graphics profile. It changes how things look, never what they do.
func adjust(profile: Profile) -> void:
	base_lod = profile.lod
	finer = base_lod * scaler.lod_factor()
	VehicleMaterials.set_detail(scaler.detail_factor() * (0.4 if profile.reflections == 0 else 1.0))
	scatter.adjust(profile)
	shades.adjust(profile)

# The streets outlive the match: they must not remember anybody.
func _exit_tree() -> void:
	if streets:
		streets.forget()

func spawn(kind: int,paint: Color) -> Body:
	var npc := Body.new()
	npc.id = fleet.size()
	npc.setup(kind,paint)
	npc.position = below(npc)
	add_child(npc)
	fleet.append(npc)
	return npc

# Moves everything to the streets of a map.
func settle_in(map: Streets) -> void:
	streets = map
	Flora.sow(map)
	# Sidewalk trees all face the same way as they were measured: turn each one.
	for s in map.spots:
		if s.kind==Body.Kind.TREE:
			s.turn = fposmod(s.id*2.39996,TAU)
	flow.streets = map
	if is_node_ready():
		scatter.lay(streets,drawing,Body.SIZES.map(func(v): return v.y))

func restore(npc: Body) -> void:
	npc.repair()
	npc.transform = npc.next_slot
	npc.motion = Vector3.ZERO

# What is left of a broken prop when its body is needed elsewhere: static visual debris
# lying where the pieces came to rest. Trees stay until the match ends; other props stay
# for Tiers.MEMORY (and at least until the spot mends).
func leave_debris(npc: Body,permanent := true) -> void:
	var spot_id: int = npc.spot.id if npc.spot else -1
	if spot_id>=0 and debris_memory.has(spot_id):
		return
	var sources: Array = npc.fragments.map(func(f): return f.get_child(1)) if not npc.fragments.is_empty() else [npc.model]
	var created: Array[MeshInstance3D] = []
	for source: Node in sources:
		if not (source is MeshInstance3D) or not source.mesh:
			continue
		var copy := MeshInstance3D.new()
		copy.mesh = source.mesh
		copy.material_override = source.material_override
		copy.visibility_range_end = Ranges.open().fragment[0]
		debris.add_child(copy)
		copy.global_transform = source.global_transform
		created.append(copy)
	if spot_id<0 or created.is_empty():
		return
	if not permanent:
		_cap_debris_memory()
	var memo := DebrisMemo.new()
	memo.spot_id = spot_id
	memo.at = npc.spot.at
	memo.meshes = created
	memo.permanent = permanent
	memo.expires_at = INF if permanent else clock+maxf(Tiers.MEMORY,MENDS)
	debris_memory[spot_id] = memo

func _cap_debris_memory() -> void:
	var dyn := 0
	var oldest_id := -1
	var oldest_exp := INF
	for id: int in debris_memory:
		var m: DebrisMemo = debris_memory[id]
		if m.permanent:
			continue
		dyn += 1
		if m.expires_at<oldest_exp:
			oldest_exp = m.expires_at
			oldest_id = id
	if dyn>=MAX_DEBRIS_MEMO and oldest_id>=0:
		_forget_debris(oldest_id)

func _forget_debris(spot_id: int) -> void:
	if not debris_memory.has(spot_id):
		return
	var memo: DebrisMemo = debris_memory[spot_id]
	for n: MeshInstance3D in memo.meshes:
		if is_instance_valid(n):
			n.queue_free()
	debris_memory.erase(spot_id)

func _remember_car(npc: Body) -> void:
	# A turn's distance belongs to the junction, not the previous street.
	if not npc.loose and (npc.turn or npc.still>45.0):
		return
	var memo := CarMemo.new()
	memo.npc = npc
	memo.loose = npc.loose
	memo.parked = npc.parked
	memo.saved_at = clock
	memo.expires_at = clock+Tiers.MEMORY
	if npc.loose:
		memo.transform = npc.transform
		memo.linear_velocity = npc.linear_velocity
		memo.angular_velocity = npc.angular_velocity
		memo.sleeping = npc.sleeping
		memo.frozen = npc.freeze
		memo.age = npc.age
		memo.at = Vector2(npc.position.x,npc.position.z)
	elif npc.way:
		var margin := npc.size.z*0.5+1.5
		memo.way = npc.way
		memo.lane = clampi(npc.lane,0,npc.way.lanes.size()-1)
		memo.distance = clampf(npc.distance,margin,maxf(margin,npc.way.length-margin))
		memo.offset = npc.offset
		memo.target_offset = npc.target_offset
		memo.cruise = npc.cruise
		memo.target_speed = npc.target_speed
		memo.yaw = npc.yaw
		memo.temper = npc.temper
		var p: Vector2 = npc.way.at(memo.distance)
		memo.at = p
	else:
		return
	if not car_memory.has(npc.id) and car_memory.size()>=MAX_CAR_MEMO:
		var oldest_id := -1
		var oldest_time := INF
		for id: int in car_memory:
			var m: CarMemo = car_memory[id]
			if m.expires_at<oldest_time:
				oldest_time = m.expires_at
				oldest_id = id
		if oldest_id>=0:
			car_memory.erase(oldest_id)
	car_memory[npc.id] = memo

func prune_memory() -> void:
	if not car_memory.is_empty():
		for id: int in car_memory.keys():
			var m: CarMemo = car_memory[id]
			if m.expires_at<=clock:
				car_memory.erase(id)
	if not debris_memory.is_empty():
		for spot_id: int in debris_memory.keys():
			var m: DebrisMemo = debris_memory[spot_id]
			if m.permanent:
				continue
			if ruins.standing(spot_id) or (m.expires_at<=clock and not watched(Soil.ground(m.at))):
				_forget_debris(spot_id)

# --- the starting grid --------------------------------------------------------

# While the cars of a match stand on the grid, the traffic keeps out of it: nobody is
# put there, and whoever comes waits some metres behind it or ahead of it, at a line
# across the whole avenue, until the start. Set by tour.gd and net/server.gd.
const GridPlan = preload("../net/grid.gd")
const GRID_MARGIN := 18.0
const GRID_HALF_WIDTH := 16.0
const GRID_GATE_STEP := 20.0
var grid_hold := false
var _grid_gates: Array = []

static func in_grid_zone(p: Vector3,extra := 0.0) -> bool:
	var along := GridPlan.along(p)
	if along<GridPlan.back_dist()-GRID_MARGIN-extra or along>GridPlan.front_dist()+GridPlan.CLEAR_AHEAD+extra:
		return false
	if absf(GridPlan.aside(p))>GRID_HALF_WIDTH+extra:
		return false
	# A tunnel or a viaduct crossing there is another road.
	return is_nan(p.y) or absf(p.y-GridPlan.lane_point(along).y)<4.0

# Stop on either approach, including cars entering from the first side street.
# The same vehicles resume their journeys after release, without being recycled.
func grid_gates() -> Array:
	if _grid_gates.is_empty():
		var basis := Basis.looking_at(GridPlan.forward(),Vector3.UP)
		var back := GridPlan.back_dist()-GRID_MARGIN
		var front := GridPlan.front_dist()+GridPlan.CLEAR_AHEAD
		var segments := ceili((front-back)/GRID_GATE_STEP)
		for i in segments+1:
			var d := lerpf(back,front,float(i)/segments)
			var p2 := GridPlan.SEG_A+GridPlan.forward_2d()*d
			var at := Vector3(p2.x,GridPlan.lane_point(d).y,p2.y)
			_grid_gates.append(Flow.Hazard.new(Transform3D(basis,at),Vector3(GRID_HALF_WIDTH*2,2.5,1.5),Vector3.ZERO,null))
	return _grid_gates

# Under the city, each one in a place of its own. For the engine a body that is put
# somewhere is still where it was during the next step: hundreds of them in one place
# would all touch each other then.
func below(npc: Body) -> Vector3:
	return Vector3(npc.id%20*12-114,-500,npc.id/20*12-114)

# Out of the way until there is a place for it.
func put_away(npc: Body) -> void:
	if npc.loose and npc.spot and not ruins.standing(npc.spot.id):
		if npc.kind==Body.Kind.TREE:
			leave_debris(npc,true)
		elif seats==1 and not suppress_memory:
			leave_debris(npc,false)
	elif npc.lane>=0 and seats==1 and not suppress_memory and not npc.echo and (npc.way!=null or npc.loose):
		_remember_car(npc)
	npc.repair()
	npc.collision_layer = 0
	npc.collision_mask = 0
	npc.motion = Vector3.ZERO
	npc.position = below(npc)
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
	look_from_all([Vector2(at.x,at.z) if anchor==Vector2.INF else anchor])

func look_from_all(all: PackedVector2Array) -> void:
	places = all
	focus = all[0]
	Tiers.players = all
	if around.size()!=all.size():
		around.resize(all.size())
		company.resize(all.size())
		quota.resize(all.size())
		quota.fill(VEHICLES)
		shares.resize(all.size())
		bays.resize(all.size())

func reset() -> void:
	eyes.clear()
	impacts = 0
	breaks = 0
	clock = 0
	scaler.reset()
	finer = base_lod
	random.seed = 41
	broken.clear()
	lights.reset()
	for left in debris.get_children():
		left.queue_free()
	debris_memory.clear()
	car_memory.clear()
	flow.streets = streets
	flow.reset()
	var fallen := ruins.down()
	ruins.entries.clear()
	suppress_memory = true
	for npc in fleet:
		put_away(npc)
	suppress_memory = false
	for e: Ruins.Entry in fallen:
		scatter.mask(streets.spots[e.spot],false)
	if not streets:
		return
	arrange()
	populate()

# The first vehicles of a match.
func populate() -> void:
	for k in places.size():
		explore(k)
		for npc in waiting.duplicate():
			if company[k]>=quota[k]:
				break
			for attempt in 200:
				# If the few available bays are full, drive instead.
				if summon(npc,14,k,attempt<100):
					break

# --- vehicles come and go ---------------------------------------------------

# The streets around a player, and how much traffic belongs there.
func explore(k: int) -> void:
	around[k] = streets.ways_near(places[k],FAR)
	var room := 0.0
	var sums := PackedFloat32Array()
	for way: Streets.Way in around[k]:
		room += way.worth(places[k],FAR)
		sums.append(room)
	shares[k] = sums
	bays[k] = around[k].filter(func(w): return w.bay>0)
	quota[k] = mini(VEHICLES,ceili(room/SPACING))
	if seats==1:
		quota[k] = mini(quota[k],maxi(1,ceili(VEHICLES*scaler.density_factor(false))))
	count(k)

# Would any player notice something appearing or vanishing there?
func watched(p: Vector3) -> bool:
	for i in eyes.size():
		if sees(eyes[i],places[i],p):
			return true
	return false

func sees(eye: Camera3D,from: Vector2,p: Vector3) -> bool:
	var away := Vector2(p.x,p.z).distance_to(from)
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

# A vehicle that has just entered a junction has left way.cars, but its
# tail can still occupy the lane. Check both fresh and remembered vehicles.
func crossing(way: Streets.Way,lane: int,distance: float,length: float) -> bool:
	if distance<30:
		for other: Body in streets.knots[way.start].inside:
			if other.plan and other.plan.to==way or other.turn and other.turn.to==way:
				return true
	var room_left := way.length-distance-length*0.5
	if room_left>10.0:
		return false
	for other: Body in streets.knots[way.end].inside:
		if other.turn and other.turn.from==way and other.turn.lane==lane:
			if room_left+other.distance<other.size.z*0.5+Flow.GAP:
				return true
	return false

func summon(npc: Body,close := CLOSE,k := 0,may_park := true) -> bool:
	var nearby := around[k]
	if nearby.is_empty():
		return false
	# Some of the tow trucks wait by the kerb, with the road clear behind and ahead.
	if npc.id%PARKED==PARKED-1 and npc.kind in [Body.Kind.CAR,Body.Kind.VAN] or npc.kind==Body.Kind.TOW and npc.id%40==6:
		if may_park and not bays[k].is_empty():
			return leave_parked(npc,bays[k][random.randi()%bays[k].size()],close,k)
	# Longer, wider and busier streets get more of them.
	var sums := shares[k]
	var way: Streets.Way = nearby[mini(sums.bsearch(random.randf()*sums[-1]),nearby.size()-1)]
	var margin := npc.size.z/2+1.5
	if way.length<margin*2+6 or npc.kind==Body.Kind.BUS and way.half<Flow.BROAD:
		return false
	var lane := random.randi()%way.lanes.size()
	if npc.size.z>7:
		lane = way.lanes.size()-1
		if not streets.leads_on(way,lane,npc.size.z):
			lane -= 1
			if lane<0 or not streets.leads_on(way,lane,npc.size.z):
				return false
	var distance := random.randf_range(margin,way.length-margin-4)
	var p := way.at(distance)
	if grid_hold and in_grid_zone(way.ground(distance,way.lanes[lane]),12.0):
		return false
	var away := p.distance_to(places[k])
	if away<close or away>FAR or places.size()>1 and Tiers.away(p)<close:
		return false
	for o: Body in way.cars:
		if not o.turn and absf(o.distance-distance)<(o.size.z+npc.size.z)/2+7 and (o.lane==lane or absf(way.lanes[o.lane]+o.offset-way.lanes[lane])<(o.size.x+npc.size.x)/2+0.6+absf(o.yaw)*o.size.z/2):
			return false
	if crossing(way,lane,distance,npc.size.z):
		return false
	if way.twin:
		for o: Body in way.twin.cars:
			if o.offset<-0.6 and o.position.distance_to(Vector3(p.x,o.position.y,p.y))<30:
				return false
	if watched(way.ground(distance)):
		return false
	flow.enter(npc,way,lane,distance)
	return settled(npc,k)

# By the kerb, between two corners and apart from whoever is there already.
func leave_parked(npc: Body,way: Streets.Way,close: float,k: int) -> bool:
	# Beyond a tow truck there must be road to land on.
	var ahead := 35.0 if npc.kind==Body.Kind.TOW else CORNER
	# And only on avenues and wide streets, away from whoever walks in the narrow ones.
	if way.length<CORNER+ahead or npc.kind==Body.Kind.TOW and way.half<Flow.BROAD:
		return false
	# Leave clearance for a bus even alongside a wide parked tow truck.
	var offset := way.bay-way.lanes[-1]-maxf(0,npc.size.x-1.8)
	if offset<(npc.size.x+Body.SIZES[Body.Kind.BUS].x)*0.5+0.4:
		return false
	var distance := random.randf_range(CORNER,way.length-ahead)
	var at := way.ground(distance,way.bay)
	var p := Vector2(at.x,at.z)
	if grid_hold and in_grid_zone(at,6.0):
		return false
	var away := p.distance_to(places[k])
	if away<close or away>FAR or places.size()>1 and Tiers.away(p)<close:
		return false
	for o: Body in way.parked:
		if absf(o.distance-distance)<(o.size.z+npc.size.z)/2+SNUG:
			return false
	for stop in streets.stops:
		if stop.distance_squared_to(p)<225:
			return false
	if watched(at):
		return false
	flow.park(npc,way,distance)
	return settled(npc,k)

# Is there really room for it there? Then it is.
func settled(npc: Body,k: int) -> bool:
	if not eyes.is_empty():
		room.shape.size = npc.size+Vector3(0.4,-0.1,2)
		room.transform = npc.next_slot
		room.exclude = [npc.get_rid()]
		if not get_world_3d().direct_space_state.intersect_shape(room,1).is_empty():
			flow.leave(npc)
			return false
	waiting.erase(npc)
	npc.show()
	restore(npc)
	company[k] += 1
	return true

# How many vehicles a player has around.
func count(k: int) -> void:
	company[k] = 0
	if seats>1:
		for npc in vehicles:
			if npc.visible and Vector2(npc.position.x,npc.position.z).distance_squared_to(places[k])<FAR*FAR:
				company[k] += 1
	else:
		company[k] = VEHICLES-waiting.size()

# Puts a vehicle in a lane by hand.
func put(npc: Body,way: Streets.Way,lane: int,distance: float) -> void:
	car_memory.erase(npc.id)
	var prev_suppress := suppress_memory
	suppress_memory = true
	put_away(npc)
	suppress_memory = prev_suppress
	waiting.erase(npc)
	flow.enter(npc,way,lane,distance)
	npc.show()
	restore(npc)

# Tries to bring back a recently passed vehicle (wrecked, parked, or driving) into range.
func recall_cars(k: int) -> bool:
	if seats!=1 or car_memory.is_empty():
		return false
	for id: int in car_memory.keys():
		var m: CarMemo = car_memory[id]
		if m.expires_at<=clock:
			car_memory.erase(id)
			continue
		var away := m.at.distance_to(places[k])
		if away>FAR or away<12.0:
			continue
		if grid_hold and in_grid_zone(Vector3(m.at.x,NAN,m.at.y),12.0):
			continue
		if not m.loose and company[k]>=quota[k]:
			continue
		var npc := m.npc
		if not is_instance_valid(npc):
			car_memory.erase(id)
			continue
		if npc.loose:
			continue
		if npc.way!=null:
			if npc.position.distance_to(Vector3(places[k].x,npc.position.y,places[k].y))<=CLOSE or watched(npc.position):
				continue
		if m.loose:
			var wrecks := 0
			for other in vehicles:
				wrecks += int(other.loose)
			if wrecks>=PILE*places.size():
				continue
			if watched(m.transform.origin):
				continue
			if not eyes.is_empty():
				room.shape.size = npc.size+Vector3(0.2,-0.1,0.2)
				room.transform = m.transform
				room.exclude = [npc.get_rid()]
				if not get_world_3d().direct_space_state.intersect_shape(room,1).is_empty():
					continue
			var prev_suppress := suppress_memory
			suppress_memory = true
			put_away(npc)
			suppress_memory = prev_suppress
			waiting.erase(npc)
			npc.repair()
			npc.loose = true
			npc.transform = m.transform
			npc.next_slot = m.transform
			npc.sane = m.transform
			npc.collision_layer = 16
			npc.watch(true)
			npc.freeze = m.frozen
			npc.linear_velocity = m.linear_velocity
			npc.angular_velocity = m.angular_velocity
			npc.sleeping = m.sleeping
			npc.age = m.age
			npc.unseen = 0.0
			npc.show()
			broken.append(npc)
			car_memory.erase(id)
			count(k)
			return true
		if not m.way:
			car_memory.erase(id)
			continue
		if m.parked:
			var at := m.way.ground(m.distance,m.way.bay)
			if watched(at):
				continue
			var blocked := false
			for o: Body in m.way.parked:
				if o!=npc and absf(o.distance-m.distance)<(o.size.z+npc.size.z)/2+SNUG:
					blocked = true
					break
			if blocked:
				continue
			var prev_slot := npc.next_slot
			var probe_slot := m.way.ground(m.distance,m.way.bay)
			if not eyes.is_empty():
				var u := m.way.heading(m.distance)
				room.shape.size = npc.size+Vector3(0.4,-0.1,2)
				room.transform = Transform3D(Basis.looking_at(Vector3(u.x,0,u.y)),probe_slot+Vector3.UP*(npc.size.y*0.5+0.025))
				room.exclude = [npc.get_rid()]
				if not get_world_3d().direct_space_state.intersect_shape(room,1).is_empty():
					continue
			var prev_suppress := suppress_memory
			suppress_memory = true
			put_away(npc)
			suppress_memory = prev_suppress
			flow.park(npc,m.way,m.distance)
			npc.offset = m.offset
			npc.target_offset = m.target_offset
			npc.next_slot = flow.slot(npc)
			if not settled(npc,k):
				npc.next_slot = prev_slot
				count(k)
				continue
			car_memory.erase(id)
			count(k)
			return true
		var at_d := m.way.ground(m.distance)
		if watched(at_d):
			continue
		var lane := clampi(m.lane,0,m.way.lanes.size()-1)
		var occupied := false
		for o: Body in m.way.cars:
			if o!=npc and not o.turn and absf(o.distance-m.distance)<(o.size.z+npc.size.z)/2+5.0 and o.lane==lane:
				occupied = true
				break
		if occupied or crossing(m.way,lane,m.distance,npc.size.z):
			continue
		if not eyes.is_empty():
			var u := m.way.heading(m.distance)
			room.shape.size = npc.size+Vector3(0.4,-0.1,2)
			room.transform = Transform3D(Basis.looking_at(Vector3(u.x,0,u.y)),at_d+Vector3.UP*(npc.size.y*0.5+0.025))
			room.exclude = [npc.get_rid()]
			if not get_world_3d().direct_space_state.intersect_shape(room,1).is_empty():
				continue
		var prev_slot_d := npc.next_slot
		var prev_suppress := suppress_memory
		suppress_memory = true
		put_away(npc)
		suppress_memory = prev_suppress
		flow.enter(npc,m.way,lane,m.distance)
		npc.offset = m.offset
		npc.target_offset = m.target_offset
		npc.cruise = m.cruise
		npc.target_speed = m.target_speed
		npc.yaw = m.yaw
		npc.temper = m.temper
		npc.next_slot = flow.slot(npc)
		if not settled(npc,k):
			npc.next_slot = prev_slot_d
			count(k)
			continue
		car_memory.erase(id)
		count(k)
		return true
	return false

func _pick_waiting() -> Body:
	var fallback: Body = waiting[flow.tick%waiting.size()]
	if seats!=1 or car_memory.is_empty():
		return fallback
	for i in mini(waiting.size(),12):
		var cand: Body = waiting[(flow.tick+i)%waiting.size()]
		var m: CarMemo = car_memory.get(cand.id)
		if not m or m.expires_at<=clock or m.at.distance_squared_to(focus)>(FAR+60.0)*(FAR+60.0):
			return cand
	return fallback

func renew() -> void:
	if turn%8==0 or seats>1:
		explore(flow.tick%places.size())
	if turn==0:
		prune_memory()
	# One or two are looked at in each step, for each player.
	for i in seats:
		var npc := vehicles[(flow.tick*seats+i)%vehicles.size()]
		if npc.way and not npc.loose:
			var away := Tiers.away(Vector2(npc.position.x,npc.position.z))
			var excess := seats==1 and company[0]>quota[0] and away>CLOSE
			# The city never seizes up: whoever is stuck out of sight starts elsewhere.
			if (away>FAR or excess or npc.still>45 and away>CLOSE) and not watched(npc.position):
				put_away(npc)
				if seats==1:
					count(0)
	for k in places.size():
		if seats==1 and recall_cars(k):
			continue
		if waiting.is_empty():
			return
		if company[k]>=quota[k]:
			continue
		var next := _pick_waiting()
		for attempt in 8:
			if summon(next,CLOSE,k):
				car_memory.erase(next.id)
				break

# --- objects follow the driver ----------------------------------------------

func arrange() -> void:
	var wanted := {}
	for here in places:
		var kinds := {}
		for s: Streets.Spot in streets.spots_near(here,REACH):
			if STOCK.has(s.kind):
				kinds.get_or_add(s.kind,[]).append(s)
		for kind: int in kinds:
			var near: Array = kinds[kind]
			if near.size()>STOCK[kind]:
				# Not enough bodies for all of them: the nearest ones have theirs.
				near.sort_custom(func(a,b): return a.at.distance_squared_to(here)<b.at.distance_squared_to(here))
				near.resize(STOCK[kind])
			for s: Streets.Spot in near:
				wanted[s] = true
	for prop in props:
		if prop.spot and not wanted.has(prop.spot):
			if not prop.loose:
				put_away(prop)
			elif Tiers.away(prop.spot.at)>REACH*1.5 and prop.unseen>4:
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
		# A broken tree stays broken until the end of the match.
		if s.owner or s.kind==Body.Kind.TREE:
			continue
		if Tiers.away(s.at)<PRESENCE:
			s.back = maxf(s.back,clock+MENDS)
		elif s.back<=clock and not watched(Soil.ground(s.at)):
			ruins.mark(s.id,s.at,false)
			_forget_debris(s.id)
			scatter.mask(s,false)

func occupy(prop: Body,s: Streets.Spot) -> void:
	prop.spot = s
	s.owner = prop
	prop.original = s.frame(prop.size.y)
	prop.next_slot = prop.original
	if s.kind==Body.Kind.TREE:
		prop.dress(Body.variant_of(s.id))
	Furniture.place(prop,streets)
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
func scatter_and_cards(cam: Camera3D) -> void:
	if turn==4:
		scatter.thin(focus)
	for i in range(turn,props.size(),16):
		if props[i].spot:
			var away := cam.position.distance_to(props[i].position)
			# A card near the car is seen for what it is: a slow phone does not pull that in.
			var fine := 1.0 if props[i].kind==Body.Kind.TREE else maxf(1.0,finer)
			props[i].stand_in(cards and away>minf(props[i].modelled()*fine,REACH)-(6.0 if props[i].distant else 0.0),cam.position)

func can_break() -> bool:
	var pieces := 0
	for npc in broken:
		pieces += npc.fragments.size()
	breaks += 1
	return breaks<=MAX_BREAKS and pieces<=MAX_PIECES-Body.MOST

func step(dt: float,car: CharacterBody3D,cam: Camera3D) -> void:
	var began := Time.get_ticks_usec()
	driver = car
	cars = [car]+neighbours
	eyes = [cam]
	look_from(car.position)
	live(dt)
	scatter_and_cards(cam)
	hit(car)
	cost += Time.get_ticks_usec()-began

# One step of everybody and everything around the players.
func live(dt: float) -> void:
	clock += dt
	breaks = 0
	moved = true
	list_wrecks()
	var hazards: Array = []
	for car: Node3D in cars:
		hazards.append(Flow.Hazard.new(car.transform,car.size+BERTH if car.held else car.size,car.velocity,car))
	for npc in broken:
		if npc.lane>=0:
			flow.leave(npc)
			hazards.append(Flow.Hazard.new(npc.transform,npc.size,npc.linear_velocity,npc))
	if grid_hold:
		hazards.append_array(grid_gates())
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
	look_after(dt)
	renew()
	turn = (turn+1)%16
	if turn==4:
		arrange()
	# Whatever has just been put back is no wreck any more.
	if listed!=Body.turnover:
		broken = broken.filter(func(npc): return npc.loose)

func list_wrecks() -> void:
	if listed!=Body.turnover:
		listed = Body.turnover
		wrecked = fleet.filter(func(npc): return npc.loose)
	broken = wrecked.duplicate()

# A slow phone takes several steps for each picture: the shades need only the last.
func _process(dt: float) -> void:
	VehicleMaterials.tick(dt)
	if is_visible_in_tree() and driver:
		if DisplayServer.get_name()!="headless" and Engine.time_scale==1:
			var target_fps := 60
			var host := get_parent()
			if host and "pace" in host and host.pace:
				target_fps = host.pace.rate
			var work_ms := -1.0
			var vp := get_viewport()
			if vp:
				var rid := vp.get_viewport_rid()
				var cpu_ms := RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
				var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(rid)
				var measured := maxf(cpu_ms, gpu_ms)
				if measured > 0.0:
					work_ms = measured
			if scaler.sample(dt, work_ms, target_fps):
				finer = base_lod * scaler.lod_factor()
				VehicleMaterials.set_detail(scaler.detail_factor() * (0.4 if Profile.open().reflections == 0 else 1.0))
				if vp:
					vp.mesh_lod_threshold = 1.0/maxf(0.4,finer)
	if moved and driver and is_visible_in_tree():
		var began := Time.get_ticks_usec()
		moved = false
		shades.follow(vehicles,driver,driver.size)
		for npc in vehicles:
			if npc.visible:
				npc.poll_mesh()
				npc.update_lights(not npc.loose and (npc.cruise < npc.target_speed - 0.5 or npc.cruise < 0.2), npc.loose)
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
func framed(p: Vector3,wide: float) -> bool:
	for cam in eyes:
		for side: Vector3 in [Vector3.ZERO,cam.basis.x*wide,-cam.basis.x*wide,Vector3.UP*wide]:
			if cam.is_position_in_frustum(p+side):
				return true
	return false

# Metres to the nearest car.
func beside(p: Vector3) -> float:
	var least := INF
	for car: Node3D in cars:
		least = minf(least,car.position.distance_to(p))
	return least

# Whatever is loose keeps to what is possible, and is known to be seen or not.
func steady(npc: Body,dt: float) -> void:
	# Thrown over the boundary: stop simulating it, the usual rules bring it back.
	# In a tunnel the road itself is far below the ground.
	var bottom := minf(Soil.height(Vector2(npc.position.x,npc.position.z)),npc.next_slot.origin.y)-14
	if npc.position.y<bottom and not npc.freeze:
		npc.freeze = true
	npc.sane = settle(npc,npc.sane)
	npc.calm(dt)
	var close := 32.0 if excess<=0 or npc.lane<0 else 14.0
	var seen := framed(npc.position,npc.size.z/2) or beside(npc.position)<close
	for i in npc.fragments.size():
		var piece := npc.fragments[i]
		npc.spots[i] = settle(piece,npc.spots[i])
		# Squeezed between two bodies a piece may shoot off or slip under the street.
		if piece.linear_velocity.length_squared()>FLING*FLING:
			piece.linear_velocity = piece.linear_velocity.limit_length(FLING)
		if piece.position.y<bottom and not piece.freeze:
			piece.freeze = true
		if not seen and (framed(piece.position,0) or beside(piece.position)<close):
			seen = true
	npc.unseen = 0.0 if seen else npc.unseen+dt

# Once it lies still, a wreck is looked at only one step in so many: after a while there
# are dozens of them.
const DOZE := 8
# Vehicles in pieces beyond those that are kept, see PILE.
var excess := 0

func look_after(dt: float) -> void:
	if turn%DOZE==0:
		excess = -PILE*places.size()
		for npc in broken:
			excess += int(npc.lane>=0)
	for i in broken.size():
		var npc := broken[i]
		if not asleep(npc):
			recover(npc,dt)
		elif (i+turn)%DOZE==0:
			recover(npc,dt*DOZE)

func asleep(npc: Body) -> bool:
	if not npc.sleeping and not npc.freeze:
		return false
	for piece in npc.fragments:
		if not piece.sleeping and not piece.freeze:
			return false
	return true

# Wrecks and debris return to their place only far away and out of sight.
func recover(npc: Body,dt: float) -> void:
	if npc.spot and npc.kind==Body.Kind.TREE:
		return
	steady(npc,dt)
	if npc.lane>=0:
		var limit := WRECK_UNSEEN if excess<=0 else 1.0
		if npc.unseen>=limit:
			var prev_suppress := suppress_memory
			if excess>0:
				suppress_memory = true
			put_away(npc)
			suppress_memory = prev_suppress
			excess -= 1
		return
	if npc.unseen<30 or beside(npc.next_slot.origin)<40:
		return
	if framed(npc.next_slot.origin,0):
		return
	room.shape.size = npc.size+Vector3(0.4,-0.1,0.4)
	room.transform = npc.next_slot
	room.exclude = [npc.get_rid()]
	if get_world_3d().direct_space_state.intersect_shape(room,1).is_empty():
		restore(npc)
		if npc.spot:
			ruins.mark(npc.spot.id,npc.spot.at,false)
			_forget_debris(npc.spot.id)

# What a car touches now. A little longer than the car, for how far it goes in one step.
func touching(car: Node3D) -> Array[Dictionary]:
	var box: Vector3 = car.size+Vector3(0.04,-0.07,0.85)
	if probe.shape.size!=box:
		probe.shape.size = box
	probe.transform = Transform3D(car.basis,car.position+Vector3.UP*(box.y/2+0.06))
	return get_world_3d().direct_space_state.intersect_shape(probe,16)

func hit(car: CharacterBody3D) -> void:
	var touched := touching(car)
	var box: Vector3 = probe.shape.size
	var origin := probe.transform.origin
	for result in touched:
		var npc := result.collider as Body
		if not npc:
			# Loose debris is kicked aside, out of the view, and never slows the driver.
			var piece: RigidBody3D = result.collider
			if piece.linear_velocity.length()<car.speed*0.5:
				var side := 1.0 if (piece.position-origin).dot(car.basis.x)>=0 else -1.0
				piece.linear_velocity = car.velocity*0.6+car.basis.x*side*(3+car.speed*0.25)+Vector3.UP
			continue
		var vehicle: bool = Body.drives(npc.kind)
		# On the bed of a tow truck, or over it.
		if npc.ramp and npc.ramp.rides(car):
			continue
		if npc.loose:
			var lost: Vector3 = npc.shove(car.velocity,origin,Body.Blow.between(probe.transform,box,npc.transform,npc.size),car.mass)
			car.velocity -= lost
			if vehicle and lost.length()>1 and car==driver:
				felt.emit(npc.position,lost,npc)
			continue
		# Beside each other, or going apart: nothing happened yet.
		var blow := Body.Blow.between(probe.transform,box,npc.transform,npc.size,car.velocity-npc.motion) if vehicle else null
		if vehicle and not blow:
			continue
		var closing: Vector3 = car.velocity-npc.motion
		npc.strike(car.velocity,origin,blow,car.mass)
		if npc.loose:
			impacts += 1
			dealt.emit(npc,car.velocity,origin,blow)
			if vehicle:
				var push: Vector3 = blow.way*maxf(0,closing.dot(blow.way))
				car.velocity -= push*npc.resistance(car.mass)
				if car==driver:
					felt.emit(blow.at,push,npc)
			else:
				car.velocity *= 1-npc.resistance(car.mass)
				if car==driver:
					felt.emit(npc.position,closing,npc)
