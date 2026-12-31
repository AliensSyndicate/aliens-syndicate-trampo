extends Resource
# The streets of a map as traffic and people use them. surveyor.gd works them out
# from the tables of the map; the result for the city is kept in streets.res,
# because measuring it against every wall takes too long on a phone.
const Soil = preload("soil.gd")
const HERE := "res://world/streets.res"
# Tables the result depends on. When one of them changes the file is out of date.
const TABLES := ["NODES","EDGES","BUILDINGS","DEM_HEIGHTS"]
const CELL := 40.0
# Only for people, bicycles, skates and scooters: no vehicle drives on them.
const CLOSED := ["Viaduto Santa Ifigênia"]
# Kept from one match to the next.
static var city: Resource
@export var stamp := 0
@export var data := {}

# One direction of a street, from the line where it leaves a junction to the line
# where vehicles stop for the next one.
class Way:
	var id: int
	var title: String
	var points: PackedVector2Array
	var step: float
	var length: float
	# Middle of each lane, from the left to the right of the driver.
	var lanes: PackedFloat32Array
	# Strip of asphalt that vehicles may use when they have to go around something.
	var left: float
	var right: float
	var half: float
	var start: int
	var end: int
	# Pair of lights that rules its end, or -1.
	var light: int
	# The other direction of the same asphalt, or null.
	var twin: Way
	var next: PackedInt32Array
	var busy: bool
	# Vehicles on it, in any order.
	var cars: Array = []
	# Those that are parked along its kerb, and how far to the right of the middle of the
	# street, or 0 where there is no room for them.
	var parked: Array = []
	var bay := 0.0
	# Ways out from the end of each lane.
	var turns: Array = []
	# Height at each point, in a tunnel or on a viaduct. On the ground, none.
	var deck: PackedFloat32Array
	# How much higher the road gets for each metre to the right, where it leans.
	var bank: PackedFloat32Array
	# How much traffic it is meant to have next to an avenue, and how fast it goes.
	var share := 1.0
	# For each lane, 1 if trucks may take it and 2 if buses may.
	var long: PackedByteArray
	var pace := 10.0

	static func level(heights: PackedFloat32Array,k: float) -> float:
		var i := clampi(int(k),0,heights.size()-2)
		return lerpf(heights[i],heights[i+1],clampf(k-i,0,1))

	# How many vehicles belong there, next to other streets: metres of its lanes this close
	# to a place, fewer where the street is a quiet one.
	func worth(p: Vector2,reach: float) -> float:
		var every := maxi(1,int(REACH/step))
		var inside := 0
		for i in range(every/2,points.size(),every):
			inside += int(points[i].distance_squared_to(p)<reach*reach)
		return minf(length,inside*every*step)*lanes.size()*share
	const REACH := 12.0

	# Height of the road, or NAN on the ground, which soil.gd knows.
	func rise(distance: float) -> float:
		return NAN if deck.is_empty() else level(deck,distance/step)

	# The road in one of its lanes: `right` metres from the middle of the way.
	func across(distance: float,right: float) -> float:
		if bank.is_empty():
			return rise(distance)
		return rise(distance)+level(bank,distance/step)*(right-(lanes[0]+lanes[-1])/2)

	# The road under a place of it, that far to the right of its middle.
	func ground(distance: float,right := 0.0) -> Vector3:
		var u := heading(distance)
		var p := at(distance)+Vector2(-u.y,u.x)*right
		return Soil.ground(p) if deck.is_empty() else Vector3(p.x,rise(distance),p.y)

	func at(distance: float) -> Vector2:
		var k := clampf(distance/step,0,points.size()-1.001)
		var i := int(k)
		return points[i].lerp(points[i+1],k-i)

	func heading(distance: float) -> Vector2:
		var last := points.size()-1
		var k := clampf(distance/step,0,last-0.001)
		var i := int(k)
		var a := points[mini(i+1,last)]-points[maxi(i-1,0)]
		var b := points[mini(i+2,last)]-points[i]
		return a.normalized().lerp(b.normalized(),k-i).normalized()

# The way through a junction, from one lane to another.
class Turn:
	var id: int
	var from: Way
	var lane: int
	var to: Way
	var into: int
	var points: PackedVector2Array
	var length: float
	# Fastest that anyone drives at each point, slowing down in time for the next.
	var caps := PackedFloat32Array()
	# Angle, positive to the right.
	var angle: float
	var cars: Array = []
	# Height at each point, when it leads into a tunnel or onto a viaduct, or out of it.
	var deck := PackedFloat32Array()
	# May a truck take it, and a bus: 1 or 0, or -1 before anyone asked. See wide_enough().
	var wide := PackedInt32Array([-1,-1])

	func rise(distance: float) -> float:
		return NAN if deck.is_empty() else Way.level(deck,clampf(distance/length,0,1)*(points.size()-1))

	func cap(distance: float) -> float:
		return caps[int(clampf(distance/length,0,0.9999)*(points.size()-1))]

	func at(distance: float) -> Vector2:
		var k := clampf(distance/length,0,0.9999)*(points.size()-1)
		var i := int(k)
		return points[i].lerp(points[i+1],k-i)

	func heading(distance: float) -> Vector2:
		var last := points.size()-1
		var k := clampf(distance/length,0,0.9999)*last
		var i := int(k)
		var a := points[mini(i+1,last)]-points[maxi(i-1,0)]
		var b := points[mini(i+2,last)]-points[i]
		return a.normalized().lerp(b.normalized(),k-i).normalized()

class Knot:
	var id: int
	var at: Vector2
	# Ways that arrive.
	var ways: Array[Way] = []
	# Vehicles with leave to go through, until their tail is out of it.
	var inside: Array = []

class Loop:
	var id: int
	var points: PackedVector2Array
	# Offsets of the four lanes of people, in 25 mm steps; 0 where nobody passes.
	var paths: Array
	# Index along the loop to the crossing that starts there.
	var gates := {}
	# The same to the grounds that people can go into, as (ground, node), and to the
	# doors of shops, as places on the wall.
	var openings := {}
	var shops := {}

	func inward(k: int) -> Vector2:
		var n := points.size()
		var u := points[(k+1)%n]-points[k-1 if k>0 else n-1]
		return Vector2(u.y,-u.x).normalized()

# A place to cross, from one kerb to the other.
class Crossing:
	var id: int
	var ends: PackedVector2Array
	var loops: PackedInt32Array
	var marks: PackedInt32Array
	# Lights of the vehicles that pass over it, or -1.
	var light: int
	# Who waits in each of the eight places, four on each side.
	var waiting: Array = []

# Where people walk away from the sidewalks: a square or, with `shared`, a roadway that
# they share with the vehicles. See grounds.gd.
class Ground:
	var id: int
	var title: String
	var shared: bool
	var nodes: PackedVector2Array
	# (node, loop, index) for each way in.
	var doors: Array[Vector3i] = []
	var links: PackedInt32Array
	# On a shared roadway, changes of strip mean walking across the traffic.
	var strips: PackedByteArray
	var star: AStar2D

	func route(from: int,to: int) -> PackedInt64Array:
		if not star:
			star = AStar2D.new()
			star.reserve_space(nodes.size())
			for i in nodes.size():
				star.add_point(i,nodes[i])
			for i in range(0,links.size(),2):
				star.connect_points(links[i],links[i+1])
		return star.get_id_path(from,to)

	# The closest points to a place, the nearest first.
	func closest(at: Vector2,several := 1) -> Array:
		var best := []
		for i in nodes.size():
			var d := nodes[i].distance_squared_to(at)
			if best.size()<several or d<best[-1][0]:
				best.append([d,i])
				best.sort_custom(func(p,q): return p[0]<q[0])
				best.resize(mini(best.size(),several))
		return best.map(func(e): return e[1])

class Spot:
	var id: int
	var kind: int
	var at: Vector2
	# Height of its foot, and whether it was measured.
	var high: float
	var sure: bool
	var turn: float
	# How far what is upright leans with the slope, along x and along z.
	var lean: Vector2
	var loop: int
	var index: int
	var light: int
	# The body or the group of people that is there now.
	var owner: Object
	# The scene of the crowd that is there now.
	var host: Object
	# Nothing stands there until this time of the match.
	var back := 0.0
	# A tree too big to be broken took its place: see world/flora/flora.gd.
	var gone := false

	# Where the middle of something that tall is, standing there.
	func frame(tall: float) -> Transform3D:
		var foot := Vector3(at.x,high if sure else Soil.height(at),at.y)
		var up := Vector3(lean.x,1,lean.y).normalized()
		var z := Vector3(cos(turn),0,-sin(turn)).cross(up).normalized()
		return Transform3D(Basis(up.cross(z),up,z),foot+up*(tall/2+0.015))

# Room that a parked vehicle takes, from the kerb, and what the last lane needs.
const BAY := 1.2
const BESIDE := 2.6
# Shortest street where somebody parks.
const PARKABLE := 40.0

var ways: Array[Way] = []
var knots: Array[Knot] = []
var loops: Array[Loop] = []
var crossings: Array[Crossing] = []
var spots: Array[Spot] = []
var grounds: Array[Ground] = []
# Where cars have to stop for the jobs of now: nobody parks there. See work/market.gd.
var stops := PackedVector2Array()
var turns := {}
var low: Vector2
var wide: int
var kerbs: PackedByteArray
# Squares of the map to the ways, loops and spots in them.
var way_cells := {}
var walk_cells := {}
var spot_cells := {}
# Where there are more people than elsewhere: for each square, [how many, places], and
# each place is (ground, node, 0) or (loop, index, 1).
var draws := {}
# (loop, index) of the doors of shops in each square.
var shop_cells := {}

# --- where they come from ---------------------------------------------------

# The tables of a map: those of the road network, or the constants of a script.
static func read(tables: Object) -> Dictionary:
	if tables.has_method("tables"):
		return tables.tables()
	var script: Script = tables if tables is Script else tables.get_script()
	return script.get_script_constant_map()

static func mark(tables: Object) -> int:
	if tables.has_method("tables"):
		return tables.stamp
	var sum := 0
	var all := read(tables)
	for title: String in TABLES:
		sum = hash([sum,all.get(title)])
	return sum

# The streets of the city: from the file, or worked out now when the map changed
# after the file was written. That costs time, never a wrong street.
static func open(tables: Object) -> Resource:
	var now := mark(tables)
	if city and city.stamp==now:
		city.forget()
		return city
	if ResourceLoader.exists(HERE):
		var saved: Resource = load(HERE)
		if saved and saved.stamp==now:
			city = saved
	if not city or city.stamp!=now:
		push_warning("world/streets.res is out of date; run: tools/godot --headless -s tools/streets.gd")
		city = draw(tables,null)
	city.unfold()
	return city

static func draw(tables: Object,space: PhysicsDirectSpaceState3D) -> Resource:
	var all := read(tables)
	var fresh: Resource = load("res://world/streets.gd").new()
	fresh.stamp = mark(tables)
	var surveyor: RefCounted = load("res://world/surveyor.gd").new(space)
	surveyor.spaces = all.get("SPACES",[])
	surveyor.decks = all.get("DECKS",{})
	fresh.data = surveyor.work(all.get("NODES",[]),all.get("EDGES",[]))
	fresh.unfold()
	if space:
		fresh.climb(space)
	fresh.open_lanes()
	if space:
		fresh.data.people = load("res://world/grounds.gd").new(space,fresh).work(all.get("PARKS",[]))
		fresh.data.spots.append_array(fresh.data.people.company)
		fresh.data.people.erase("company")
		fresh.inhabit(fresh.data.people)
	return fresh

# Measures the ground between the streets and the ramps, where it is neither flat nor
# as steep as the ramp. Phones cannot do it: they do not have the whole city.
func climb(space: PhysicsDirectSpaceState3D) -> void:
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	var found := {}
	data.banks = {}
	for w in ways:
		if w.deck.is_empty():
			continue
		# In the middle of its lanes: where it meets a street the road leans to a side.
		var middle: float = (w.lanes[0]+w.lanes[-1])/2
		var wide: float = w.lanes[-1]-w.lanes[0]
		var lean := PackedFloat32Array()
		lean.resize(w.deck.size())
		var leans := false
		for i in w.deck.size():
			var u := w.heading(i*w.step)
			var p := w.points[i]+Vector2(-u.y,u.x)*middle
			ray.from = Vector3(p.x,w.deck[i]+1.5,p.y)
			ray.to = Vector3(p.x,w.deck[i]-1.5,p.y)
			var hit := space.intersect_ray(ray)
			if not hit.is_empty():
				w.deck[i] = hit.position.y
			# Lanes side by side may be at different heights.
			if wide<1:
				continue
			var sides := []
			for lane: float in [w.lanes[0],w.lanes[-1]]:
				var q := w.points[i]+Vector2(-u.y,u.x)*lane
				ray.from = Vector3(q.x,w.deck[i]+0.5,q.y)
				ray.to = Vector3(q.x,w.deck[i]-0.5,q.y)
				var side := space.intersect_ray(ray)
				if not side.is_empty():
					sides.append(side.position.y)
			if sides.size()==2 and absf(sides[1]-sides[0])>0.04:
				lean[i] = (sides[1]-sides[0])/wide
				leans = true
		data.ways[w.id][12] = w.deck
		if leans:
			w.bank = lean
			data.banks[w.id] = lean
	for w in ways:
		for lane in w.lanes.size():
			for t: Turn in ways_out(w,lane):
				if t.deck.is_empty():
					continue
				for i in t.points.size():
					var p := t.points[i]
					ray.from = Vector3(p.x,t.deck[i]+1.5,p.y)
					ray.to = Vector3(p.x,t.deck[i]-1.5,p.y)
					var hit := space.intersect_ray(ray)
					if not hit.is_empty():
						t.deck[i] = hit.position.y
				found[Vector3i(w.id,lane,t.to.id)] = t.deck
	data.climbs = found

func unfold() -> void:
	if not ways.is_empty() or data.is_empty():
		forget()
		return
	low = data.low
	wide = data.wide
	kerbs = data.kerbs
	var first := 0
	for w: Array in data.ways:
		var way := Way.new()
		way.id = ways.size()
		way.title = data.titles[w[0]]
		way.points = data.points.slice(first,first+w[1])
		first += w[1]
		way.step = w[2]
		way.length = way.step*(way.points.size()-1)
		way.lanes = w[3]
		way.left = w[4]
		way.right = w[5]
		way.half = w[6]
		way.start = w[7]
		way.end = w[8]
		way.light = w[9]
		way.next = w[11]
		way.deck = w[12]
		way.bank = data.get("banks",{}).get(way.id,PackedFloat32Array())
		way.share = w[13]
		way.pace = w[14]
		way.long = data.long[way.id] if data.has("long") else PackedByteArray()
		if way.length>=PARKABLE and way.deck.is_empty() and way.right-BAY-way.lanes[-1]>=BESIDE:
			way.bay = way.right-BAY
		way.busy = not way.next.is_empty()
		way.turns.resize(way.lanes.size())
		ways.append(way)
	for w in ways:
		for i in range(w.next.size()-1,-1,-1):
			if ways[w.next[i]].title in CLOSED:
				w.next.remove_at(i)
		if w.title in CLOSED:
			w.busy = false
	for w in ways:
		var twin: int = data.ways[w.id][10]
		if twin>=0:
			w.twin = ways[twin]
	for at: Vector2 in data.knots:
		var k := Knot.new()
		k.id = knots.size()
		k.at = at
		knots.append(k)
	for w in ways:
		if w.busy:
			knots[w.end].ways.append(w)
			var last := -1
			var cells := {}
			for i in range(0,w.points.size(),4):
				cells[cell(w.points[i],CELL)] = true
			cells[cell(w.points[last],CELL)] = true
			for c: Vector2i in cells:
				way_cells.get_or_add(c,[]).append(w)
	first = 0
	for count: int in data.loops:
		var l := Loop.new()
		l.id = loops.size()
		l.points = data.walk.slice(first,first+count)
		for path: PackedByteArray in data.paths:
			l.paths.append(path.slice(first,first+count))
		first += count
		loops.append(l)
		for k in range(0,count,4):
			walk_cells.get_or_add(cell(l.points[k],8),PackedInt32Array()).append_array([l.id,k])
	for c: Array in data.crossings:
		var cross := Crossing.new()
		cross.id = crossings.size()
		cross.ends = [c[0],c[1]]
		cross.loops = [c[2],c[4]]
		cross.marks = [c[3],c[5]]
		cross.light = c[6]
		cross.waiting.resize(8)
		for side in 2:
			loops[cross.loops[side]].gates[cross.marks[side]] = cross
		crossings.append(cross)
	for s: Array in data.spots:
		var spot := Spot.new()
		spot.id = spots.size()
		spot.kind = s[0]
		spot.at = Vector2(s[1],s[2])
		spot.turn = s[3]
		spot.loop = s[4]
		spot.index = s[5]
		spot.light = s[6]
		spot.sure = not is_nan(s[7])
		spot.high = s[7] if spot.sure else Soil.expect(s[1],s[2])
		spot.lean = Vector2(s[8],s[9])
		spots.append(spot)
		spot_cells.get_or_add(cell(spot.at,CELL),[]).append(spot)
	if data.has("people"):
		inhabit(data.people)

func inhabit(people: Dictionary) -> void:
	for g: Array in people.grounds:
		var area := Ground.new()
		area.id = grounds.size()
		area.title = g[0]
		area.shared = g[1]
		area.nodes = g[2]
		area.links = g[3]
		area.strips = g[6]
		for i in range(0,g[4].size(),3):
			area.doors.append(Vector3i(g[4][i],g[4][i+1],g[4][i+2]))
			loops[g[4][i+1]].openings[g[4][i+2]] = Vector2i(area.id,g[4][i])
		grounds.append(area)
		for i in area.nodes.size():
			draw_to(area.nodes[i],Vector3i(area.id,i,0),g[5])
	var list: PackedFloat32Array = people.shops
	for i in range(0,list.size(),4):
		var l := loops[int(list[i])]
		var k := int(list[i+1])
		l.shops[k] = Vector2(list[i+2],list[i+3])
		shop_cells.get_or_add(cell(l.points[k],CELL),[]).append(Vector2i(l.id,k))
	list = people.busy
	for i in range(0,list.size(),3):
		draw_to(loops[int(list[i])].points[int(list[i+1])],Vector3i(int(list[i]),int(list[i+1]),1),list[i+2])

func draw_to(at: Vector2,place: Vector3i,many: float) -> void:
	var square: Array = draws.get_or_add(cell(at,CELL),[0.0,[]])
	square[0] += many
	square[1].append(place)

# The same map again, in another match: nobody is anywhere yet.
func forget() -> void:
	stops.clear()
	for w in ways:
		w.cars.clear()
		w.parked.clear()
	for t: Turn in turns.values():
		t.cars.clear()
	for k in knots:
		k.inside.clear()
	for c in crossings:
		c.waiting.fill(null)
	for s in spots:
		s.owner = null
		s.host = null
		s.back = 0

static func cell(p: Vector2,size: float) -> Vector2i:
	return Vector2i(floori(p.x/size),floori(p.y/size))

# --- asking -----------------------------------------------------------------

# Metres from the nearest kerb: negative on the asphalt, at most 7 away from it.
func kerb(p: Vector2) -> float:
	var x := (p.x-low.x)/2
	var y := (p.y-low.y)/2
	var i := int(x)
	var j := int(y)
	if x<0 or y<0 or i>=wide-1 or j>=wide-1:
		return 7.0
	x -= i
	y -= j
	var k := j*wide+i
	return lerpf(lerpf(kerbs[k],kerbs[k+1],x),lerpf(kerbs[k+wide],kerbs[k+wide+1],x),y)/17-8

static func around(cells: Dictionary,p: Vector2,reach: float,size: float) -> Array:
	var found := {}
	for x in range(floori((p.x-reach)/size),floori((p.x+reach)/size)+1):
		for y in range(floori((p.y-reach)/size),floori((p.y+reach)/size)+1):
			for item: Object in cells.get(Vector2i(x,y),[]):
				found[item] = true
	return found.keys()

func ways_near(p: Vector2,reach: float) -> Array:
	return around(way_cells,p,reach,CELL)

func spots_near(p: Vector2,reach: float) -> Array:
	return around(spot_cells,p,reach,CELL).filter(func(s): return s.at.distance_squared_to(p)<reach*reach)

# Closest sidewalk: (loop, index), or (-1, 0) when there is none within reach.
func walk_near(p: Vector2,reach := 24.0) -> Vector2i:
	var found := Vector2i(-1,0)
	var best := INF
	var wide_search := 1
	while found.x<0 and wide_search*8<=reach+8:
		var c := cell(p,8)
		for x in range(c.x-wide_search,c.x+wide_search+1):
			for y in range(c.y-wide_search,c.y+wide_search+1):
				var list: PackedInt32Array = walk_cells.get(Vector2i(x,y),PackedInt32Array())
				for n in range(0,list.size(),2):
					var d := loops[list[n]].points[list[n+1]].distance_squared_to(p)
					if d<best:
						best = d
						found = Vector2i(list[n],list[n+1])
		wide_search += 1
	if found.x<0:
		return found
	var l := loops[found.x]
	var count := l.points.size()
	var middle := found.y
	for k in range(middle-4,middle+5):
		var d := l.points[posmod(k,count)].distance_squared_to(p)
		if d<best:
			best = d
			found.y = posmod(k,count)
	return found

# A closed drive through the wider streets around a place, always in the
# direction of the traffic: out for a while, then back by the shortest way.
func drive(from: Vector2,hops := 14) -> Curve3D:
	var first: Way
	var near := ways_near(from,120)
	for w: Way in near if near else ways:
		if not first or w.half*20-w.at(w.length/2).distance_to(from)>first.half*20-first.at(first.length/2).distance_to(from):
			first = w
	var before := {}
	for w in ways:
		for id in w.next:
			before.get_or_add(id,[]).append(w.id)
	var home := {first.id:0}
	var queue := [first.id]
	while not queue.is_empty():
		var id: int = queue.pop_front()
		for other: int in before.get(id,[]):
			if not home.has(other):
				home[other] = home[id]+1
				queue.append(other)
	var line: Array[Way] = [first]
	var seen := {first.id:true}
	while line.size()==1 or line[-1]!=first:
		var best: Way
		var most := -INF
		for id in line[-1].next:
			var w := ways[id]
			var worth := -float(home[id]) if line.size()>hops else w.half+minf(w.length,80)/20-(30.0 if seen.has(id) else 0.0)
			if worth>most:
				most = worth
				best = w
		line.append(best)
		seen[best.id] = true
	line.pop_back()
	var path := Curve3D.new()
	path.bake_interval = 0.3
	path.closed = true
	var lane := 0
	for i in line.size()+1:
		var w := line[i%line.size()]
		var to := line[(i+1)%line.size()]
		var leave: Turn
		for n in w.lanes.size():
			for t: Turn in ways_out(w,n):
				if t.to==to and (not leave or absi(n-lane)<absi(leave.lane-lane)):
					leave = t
		if i>0:
			var steps := ceili(w.length/3)
			for k in steps:
				var d := w.length*k/steps
				path.add_point(w.ground(d,lerpf(w.lanes[lane],w.lanes[leave.lane],smoothstep(0,1,float(k)/steps))))
			for k in leave.points.size():
				var p := leave.points[k]
				path.add_point(Soil.ground(p) if leave.deck.is_empty() else Vector3(p.x,leave.deck[k],p.y))
		lane = leave.into
	return path

# --- through the junctions --------------------------------------------------

# Where a lane may go. The left lane turns left, the right one turns right, all
# of them go straight on, and nobody is left without a way out.
func ways_out(w: Way,lane: int) -> Array:
	if w.turns[lane]!=null:
		return w.turns[lane]
	var list := []
	var last := w.lanes.size()-1
	for strict in [true,false]:
		for id in w.next:
			var to := ways[id]
			var angle := w.heading(w.length).angle_to(to.heading(0))
			if strict and (angle>0.6 and lane!=last or angle<-0.6 and lane!=0):
				continue
			var ends := PackedVector2Array()
			for n in to.lanes.size():
				ends.append(lane_end(to,n,false))
			var into := pick(lane_end(w,lane,true),w.heading(w.length),lane,last,angle,ends)
			list.append(turn(w,lane,to,into,angle))
		if not list.is_empty():
			break
	w.turns[lane] = list
	return list

# Is that on the road of a tunnel or of a viaduct, or flying a little above it?
func on_ramp(at: Vector3,below := 1.5,above := 6.0) -> bool:
	var p := Vector2(at.x,at.z)
	for w in ways:
		if w.deck.is_empty() or w.points[w.points.size()/2].distance_to(p)>w.length/2+12:
			continue
		var near := 0
		for i in w.points.size():
			if w.points[i].distance_squared_to(p)<w.points[near].distance_squared_to(p):
				near = i
		if w.points[near].distance_to(p)<w.half+4 and at.y>w.deck[near]-below and at.y<w.deck[near]+above:
			return true
	return false

# Does something this long go through a turn without brushing against those who wait at the
# lines of the same junction, or have just left it? A bus cuts the corner by more than
# anyone else.
const LONG := 7.0
const LENGTHS := [8.0,10.4]
const WAITING := Vector2(2.5,9.0)
func wide_enough(t: Turn,long: float) -> bool:
	if long<LONG:
		return true
	var which := int(long>9)
	if t.wide[which]<0:
		t.wide[which] = int(sweep(t,Vector2(2.8,LENGTHS[which]+0.4)))
	return t.wide[which]==1

# May it be in this lane? Then there is a way out of it, and another out of the next.
func leads_on(w: Way,lane: int,long: float) -> bool:
	return long<LONG or w.long[lane]&(2 if long>9 else 1)!=0

# Finds the lanes where trucks and buses may go for ever without a corner that is too
# tight: all of them, less those with no way out, less those that only lead there...
func open_lanes() -> void:
	var lanes := []
	for w in ways:
		w.long = PackedByteArray()
		w.long.resize(w.lanes.size())
		w.long.fill(3)
		for lane in w.lanes.size():
			lanes.append([w,lane])
	for which in LENGTHS.size():
		var changed := true
		while changed:
			changed = false
			for item: Array in lanes:
				var w: Way = item[0]
				if leads_on(w,item[1],LENGTHS[which]) and not ways_out(w,item[1]).any(func(t): return wide_enough(t,LENGTHS[which]) and leads_on(t.to,t.into,LENGTHS[which])):
					w.long[item[1]] &= ~(1<<which)
					changed = true
	data.long = ways.map(func(w): return w.long)

func sweep(t: Turn,size: Vector2) -> bool:
	var line := PackedVector2Array()
	var reach := int(size.y)
	for i in range(-reach,0):
		line.append(t.points[0]+t.from.heading(t.from.length)*i)
	for i in ceili(t.length):
		line.append(t.at(i))
	for i in reach:
		line.append(t.points[-1]+t.to.heading(0)*i)
	var others := []
	for w in knots[t.from.end].ways:
		for lane in w.lanes.size():
			if w!=t.from or lane!=t.lane:
				var u := w.heading(w.length)
				others.append(Transform2D(u,Vector2(-u.y,u.x),lane_end(w,lane,true)-u*WAITING.y/2))
	for id in t.from.next:
		var w := ways[id]
		for lane in w.lanes.size():
			if w!=t.to or lane!=t.into:
				var u := w.heading(0)
				others.append(Transform2D(u,Vector2(-u.y,u.x),lane_end(w,lane,false)+u*WAITING.y/2))
	var axle := roundi(size.y*0.32)
	for i in range(axle,line.size()-axle):
		var u := (line[i+axle]-line[i-axle]).normalized()
		var here := Transform2D(u,Vector2(-u.y,u.x),(line[i+axle]+line[i-axle])/2)
		for car: Transform2D in others:
			if here.origin.distance_squared_to(car.origin)<110 and overlap(here,size,car,WAITING):
				return false
	return true

# Two rectangles, each with a frame and a size [across, along].
static func overlap(a: Transform2D,size_a: Vector2,b: Transform2D,size_b: Vector2) -> bool:
	var gap := b.origin-a.origin
	for axis: Vector2 in [a.x,a.y,b.x,b.y]:
		if absf(gap.dot(axis))*2>=absf(a.x.dot(axis))*size_a.y+absf(a.y.dot(axis))*size_a.x+absf(b.x.dot(axis))*size_b.y+absf(b.y.dot(axis))*size_b.x:
			return false
	return true

# The lane where a turn ends, given where each of them starts.
static func pick(p: Vector2,u: Vector2,lane: int,last: int,angle: float,ends: PackedVector2Array) -> int:
	var out := ends.size()-1
	if angle>=0.6:
		return maxi(0,out-(last-lane))
	if angle<-2.4:
		return out
	if angle<=-0.6:
		return mini(out,lane)
	# Straight on: the lane that lies ahead.
	var into := 0
	for n in out+1:
		if absf((ends[n]-p).cross(u))<absf((ends[into]-p).cross(u)):
			into = n
	return into

static func lane_end(w: Way,lane: int,end: bool) -> Vector2:
	var u := w.heading(w.length if end else 0.0)
	return w.points[-1 if end else 0]+Vector2(-u.y,u.x)*w.lanes[lane]

func turn(w: Way,lane: int,to: Way,into: int,angle: float) -> Turn:
	var t := Turn.new()
	t.id = turns.size()
	t.from = w
	t.lane = lane
	t.to = to
	t.into = into
	t.angle = angle
	t.points = steer(lane_end(w,lane,true),w.heading(w.length),lane_end(to,into,false),to.heading(0),with_ramps(kerb,mouth(w,true),w.half,mouth(to,false),to.half))
	t.length = 0
	for i in t.points.size()-1:
		t.length += t.points[i].distance_to(t.points[i+1])
	if w.deck or to.deck:
		t.deck = data.get("climbs",{}).get(Vector3i(w.id,lane,to.id),PackedFloat32Array())
		if t.deck.size()!=t.points.size():
			var from := w.ground(w.length,w.lanes[lane]).y
			var onto := to.ground(0,to.lanes[into]).y
			t.deck = PackedFloat32Array(range(t.points.size()).map(func(i): return lerpf(from,onto,float(i)/(t.points.size()-1))))
	var step := t.length/(t.points.size()-1)
	t.caps.resize(t.points.size())
	t.caps.fill(12)
	for i in range(t.points.size()-2,-1,-1):
		var fastest := 12.0
		if i>0:
			fastest = clampf(sqrt(3.4/maxf(bend(t.points,i),0.001)),2.2,12)
		t.caps[i] = minf(fastest,sqrt(t.caps[i+1]*t.caps[i+1]+6*step))
	turns[t.id] = t
	return t

# Curvature of a line at one of its points, and the largest of all.
static func bend(line: PackedVector2Array,i: int) -> float:
	var a := line[i]-line[i-1]
	var b := line[i+1]-line[i]
	return absf(a.angle_to(b))/maxf(0.2,(a.length()+b.length())/2)

static func sharpest(line: PackedVector2Array) -> float:
	var most := 0.0
	for i in range(1,line.size()-1):
		most = maxf(most,bend(line,i))
	return most

# The ground between two streets, when one of them or both are ramps: where their road
# begins it is as good as asphalt. Each mouth is a direction, its right and a place.
const LIP := 16.0
static func with_ramps(shore: Callable,out: Variant,wide_out: float,into: Variant,wide_into: float) -> Callable:
	if out==null and into==null:
		return shore
	return func(p: Vector2) -> float:
		var least: float = shore.call(p)
		for side: Array in [[out,wide_out],[into,wide_into]]:
			if side[0]!=null:
				var mouth: Transform2D = side[0]
				var gap := p-mouth.origin
				if absf(gap.dot(mouth.x))<LIP:
					least = minf(least,absf(gap.dot(mouth.y))-side[1])
		return least

# Its end or its beginning, for a ramp, or null.
static func mouth(w: Way,at_end: bool) -> Variant:
	if w.deck.is_empty():
		return null
	var u := w.heading(w.length if at_end else 0.0)
	return Transform2D(u,Vector2(-u.y,u.x),w.points[-1 if at_end else 0])

# The curve that keeps farthest from the corners of the sidewalk: some turn at
# once, others go on a little further and turn the wheel more.
static func steer(a: Vector2,u: Vector2,b: Vector2,v: Vector2,shore: Callable) -> PackedVector2Array:
	var best: PackedVector2Array
	var least := INF
	# On a long, oblique corner the driver may need to turn a little beyond
	# the intersection of the two tangents to clear the kerb with the inside wheels.
	for reach: float in [0.6,0.72,0.84,0.94,1.08]:
		var line := curve(a,u,b,v,reach)
		var worst := -INF
		for p in line:
			worst = maxf(worst,shore.call(p))
		if worst<least-0.05 and (best.is_empty() or sharpest(line)<0.6):
			least = worst
			best = line
		if worst<-1.2:
			break
	return best

# A smooth line from one place and direction to another, about a metre per point.
static func curve(a: Vector2,u: Vector2,b: Vector2,v: Vector2,handle := 0.6) -> PackedVector2Array:
	var gap := b-a
	var reach_a := gap.length()*0.36
	var reach_b := reach_a
	var cross := u.cross(v)
	if u.dot(v)<-0.6:
		reach_a = gap.length()*0.68
		reach_b = reach_a
	elif absf(cross)>0.3:
		# Up to where both lines meet, when it is ahead of one and behind the other.
		var s := gap.cross(v)/cross
		var t := gap.cross(u)/cross
		if s>0.5 and t<-0.5:
			reach_a = minf(s*handle,gap.length())
			reach_b = minf(-t*handle,gap.length())
	var p := a+u*reach_a
	var q := b-v*reach_b
	var fine := PackedVector2Array()
	var total := 0.0
	for i in 41:
		fine.append(a.bezier_interpolate(p,q,b,i/40.0))
		if i>0:
			total += fine[i].distance_to(fine[i-1])
	var count := maxi(2,roundi(total))
	var line := PackedVector2Array([a])
	var k := 0
	var before := 0.0
	var size := fine[0].distance_to(fine[1])
	for i in range(1,count):
		var d := i*total/count
		while d>before+size and k<39:
			before += size
			k += 1
			size = fine[k].distance_to(fine[k+1])
		line.append(fine[k].lerp(fine[k+1],clampf((d-before)/maxf(size,0.0001),0,1)))
	line.append(b)
	return line

# How far along the first turn the middle of a vehicle has to be for the second
# one to be free: zero when they never come close. Vehicles are taken to be BODY
# long; whoever asks adds what a longer one has more.
const BODY := 4.4
var clashes := {}
func clash(a: Turn,b: Turn) -> float:
	var key := Vector2i(a.id,b.id)
	if clashes.has(key):
		return clashes[key]
	var last := 0.0
	var u := b.heading(b.length)
	var path := b.points.duplicate()
	for i in range(1,4):
		path.append(b.points[-1]+u*i)
	var out := a.heading(a.length)
	var steps := ceili(a.length+BODY)
	for i in range(steps,-1,-1):
		var d := minf(i,a.length)
		var p := a.at(d)+out*(i-d)
		var h := a.heading(d)
		for q in path:
			var r := q-p
			if absf(r.dot(h))<BODY/2+1.3 and absf(r.cross(h))<2.7:
				last = i+1
				break
		if last>0:
			break
	clashes[key] = last
	return last
