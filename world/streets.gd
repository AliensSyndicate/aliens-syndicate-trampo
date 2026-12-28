extends Resource
# The streets of a map as traffic and people use them. surveyor.gd works them out
# from the tables of the map; the result for the city is kept in streets.res,
# because measuring it against every wall takes too long on a phone.
const Soil = preload("soil.gd")
const HERE := "res://world/streets.res"
# Tables the result depends on. When one of them changes the file is out of date.
const TABLES := ["NODES","EDGES","BUILDINGS","DEM_HEIGHTS"]
const CELL := 40.0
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
	# Ways out from the end of each lane.
	var turns: Array = []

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

	# Where the middle of something that tall is, standing there.
	func frame(tall: float) -> Transform3D:
		var foot := Vector3(at.x,high if sure else Soil.height(at),at.y)
		var up := Vector3(lean.x,1,lean.y).normalized()
		var z := Vector3(cos(turn),0,-sin(turn)).cross(up).normalized()
		return Transform3D(Basis(up.cross(z),up,z),foot+up*(tall/2+0.015))

var ways: Array[Way] = []
var knots: Array[Knot] = []
var loops: Array[Loop] = []
var crossings: Array[Crossing] = []
var spots: Array[Spot] = []
var turns := {}
var low: Vector2
var wide: int
var kerbs: PackedByteArray
# Squares of the map to the ways, loops and spots in them.
var way_cells := {}
var walk_cells := {}
var spot_cells := {}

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
	fresh.data = surveyor.work(all.get("NODES",[]),all.get("EDGES",[]))
	fresh.unfold()
	return fresh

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
		way.busy = not way.next.is_empty()
		way.turns.resize(way.lanes.size())
		ways.append(way)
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

# The same map again, in another match: nobody is anywhere yet.
func forget() -> void:
	for w in ways:
		w.cars.clear()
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
				var u := w.heading(d)
				var p := w.at(d)+Vector2(-u.y,u.x)*lerpf(w.lanes[lane],w.lanes[leave.lane],smoothstep(0,1,float(k)/steps))
				path.add_point(Soil.ground(p))
			for p in leave.points:
				path.add_point(Soil.ground(p))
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
	t.points = steer(lane_end(w,lane,true),w.heading(w.length),lane_end(to,into,false),to.heading(0),kerb)
	t.length = 0
	for i in t.points.size()-1:
		t.length += t.points[i].distance_to(t.points[i+1])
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

# The curve that keeps farthest from the corners of the sidewalk: some turn at
# once, others go on a little further and turn the wheel more.
static func steer(a: Vector2,u: Vector2,b: Vector2,v: Vector2,shore: Callable) -> PackedVector2Array:
	var best: PackedVector2Array
	var least := INF
	for reach: float in [0.6,0.72,0.84,0.94]:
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
