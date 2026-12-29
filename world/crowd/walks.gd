extends RefCounted
# Where people can be: the sidewalks around the blocks and the crossings between
# them, as streets.gd has them. Points are Vector2(x,z). A sidewalk is a closed
# line with one point per metre; offsets grow from the road to the buildings.
const Streets = preload("../streets.gd")
const Soil = preload("../soil.gd")
const LANES := 4
static var streets: Streets
# Points of the four lanes of each sidewalk, worked out when somebody gets there.
var lanes := {}
# The streets that those lanes belong to.
var known: Streets

static func height(at: Vector2) -> float:
	return Soil.plane(at.x,at.y).x

static func ground(at: Vector2) -> Vector3:
	return Soil.ground(at)

static func on_road(at: Vector2) -> bool:
	return streets!=null and streets.kerb(at)<0

func length(loop: int) -> float:
	return streets.loops[loop].points.size()

func point(loop: int,k: int,lane: int) -> Vector2:
	var line: PackedVector2Array
	if known!=streets:
		known = streets
		lanes.clear()
	if lanes.has(loop):
		line = lanes[loop]
	else:
		line.resize(streets.loops[loop].points.size()*LANES)
	var p := line[k*LANES+lane]
	if p==Vector2.ZERO:
		var l := streets.loops[loop]
		p = l.points[k]+l.inward(k)*(maxi(1,l.paths[lane][k])/40.0-3.2)
		line[k*LANES+lane] = p
		lanes[loop] = line
	return p

# Point of a lane; both the distance along it and the lane may be fractional.
func spot(loop: int,along: float,lane: float) -> Vector2:
	var count := streets.loops[loop].points.size()
	var k := fposmod(along,count)
	var a := int(k)%count
	var b := (a+1)%count
	var low := int(lane)
	var p := point(loop,a,low).lerp(point(loop,b,low),k-floorf(k))
	if lane>low:
		p = p.lerp(point(loop,a,low+1).lerp(point(loop,b,low+1),k-floorf(k)),lane-low)
	return p

# Is there a wall across the sidewalk there?
func shut(loop: int,along: float) -> bool:
	var path: PackedByteArray = streets.loops[loop].paths[1]
	return path[posmod(int(along),path.size())]==0

# And anywhere on the way from one place to the next, leaving out where they already
# are? Long steps would jump over a short wall and end up on the street around it.
func barred(loop: int,from: float,to: float) -> bool:
	var path: PackedByteArray = streets.loops[loop].paths[1]
	var steps := range(floori(from)+1,floori(to)+1) if to>from else range(floori(to),floori(from))
	for k: int in steps:
		if path[posmod(k,path.size())]==0:
			return true
	return false

func inward(loop: int,k: int) -> Vector2:
	return streets.loops[loop].inward(k)

# Where the crossing passed between two points of a sidewalk is, if any.
func gate(loop: int,before: float,after: float) -> Streets.Crossing:
	return null if int(before)==int(after) else streets.loops[loop].gates.get(posmod(int(after),streets.loops[loop].points.size()))

# The way into a square, or the door of a shop, passed between two points: the index in
# the sidewalk, or -1.
static func passed(places: Dictionary,count: int,before: float,after: float) -> int:
	if places.is_empty() or int(before)==int(after):
		return -1
	var k := posmod(int(after),count)
	return k if places.has(k) else -1

# Eight people wait at each crossing, four on each side, keeping to the right.
static func waiting(c: Streets.Crossing,place: int) -> Vector2:
	var from := c.ends[place/4]
	var u := (c.ends[1-place/4]-from).normalized()
	return from-u*(0.1+0.7*(place/2%2))+Vector2(-u.y,u.x)*(0.35+0.7*(place%2))

# The other side, straight ahead of somebody who starts there.
static func across(c: Streets.Crossing,side: int,from: Vector2) -> Vector2:
	var u := (c.ends[1-side]-c.ends[side]).normalized()
	var beside := Vector2(-u.y,u.x)
	return c.ends[1-side]+u*0.1+beside*clampf((from-c.ends[side]).dot(beside),-1.2,1.2)
