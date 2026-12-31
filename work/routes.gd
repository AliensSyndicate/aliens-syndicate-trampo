extends RefCounted
# The way from one place of the city to another, along the same streets and the
# same turns that the traffic uses, always in their direction: so it never goes
# through a wall. Whoever drives is free to know better.
const Streets = preload("../world/streets.gd")
const Soil = preload("../world/soil.gd")
# Closer than this in height, the two roads are taken for the same.
const LEVEL := 1.5
# What it costs, in metres, to turn the car around, and to stop on the other
# side of the street.
const TURN_BACK := 35.0
const ACROSS := 18.0

class Route:
	# Metres to drive, and the line to follow, a point every couple of metres.
	var length := 0.0
	var line := PackedVector2Array()
	# Metres from the start to each point of the line.
	var marks := PackedFloat32Array()

var streets: Streets
# The start, the middle and the end of each street.
var net := AStar2D.new()

func _init(map: Streets) -> void:
	streets = map
	for w in map.ways:
		if w.busy:
			for i in 3:
				net.add_point(w.id*3+i,w.at(w.length*i/2))
			net.connect_points(w.id*3,w.id*3+1,false)
			net.connect_points(w.id*3+1,w.id*3+2,false)
	# Only the turns that the traffic makes: others would cut a corner.
	for w in map.ways:
		# A closed street has no points here, though it still has ways out.
		if not w.busy:
			continue
		for id in w.next:
			if map.ways[id].busy:
				net.connect_points(w.id*3+2,id*3,false)

# The street somebody is on and how far along it: [way, metres], or [] when none
# is close. Among the two directions of a street, the one they are facing. With their
# height, the road they are really on, where one passes over another.
func locate(p: Vector2,nose := Vector2.ZERO,high := NAN) -> Array:
	var found := []
	var best := INF
	for reach: float in [40.0,110.0]:
		for w: Streets.Way in streets.ways_near(p,reach):
			var near := 0
			var least := INF
			var last := w.points.size()-1
			for i in range(0,last+4,4):
				var d := w.points[mini(i,last)].distance_squared_to(p)
				if d<least:
					least = d
					near = mini(i,last)
			for i in range(maxi(0,near-3),mini(last,near+3)+1):
				var d := w.points[i].distance_squared_to(p)
				if d<least:
					least = d
					near = i
			var price := sqrt(least)+(1-nose.dot(w.heading(near*w.step)))*5
			if not is_nan(high):
				price += maxf(0,absf((Soil.expect(p.x,p.y) if w.deck.is_empty() else w.deck[near])-high)-LEVEL)*10
			if price<best:
				best = price
				found = [w,near*w.step]
		if best<reach:
			break
	return found

# The same place in the other direction of the street, or [].
static func opposite(place: Array) -> Array:
	var w: Streets.Way = place[0]
	return [w.twin,w.twin.length*(1-place[1]/w.length)] if w.twin and w.twin.busy else []

# The shortest drive between two places given as in locate(), or null.
func find(from: Array,nose: Vector2,to: Array) -> Route:
	if from.is_empty() or to.is_empty():
		return null
	var best := []
	var least := INF
	for start: Array in [from,opposite(from)]:
		for stop: Array in [to,opposite(to)]:
			if start.is_empty() or stop.is_empty():
				continue
			var first: Streets.Way = start[0]
			var last: Streets.Way = stop[0]
			var extra := ACROSS if last!=to[0] else 0.0
			if nose!=Vector2.ZERO and nose.dot(first.heading(start[1]))<0:
				extra += TURN_BACK
			if first==last and stop[1]>=start[1]:
				if stop[1]-start[1]+extra<least:
					least = stop[1]-start[1]+extra
					best = [[first,start[1],stop[1]]]
				continue
			var ids := net.get_id_path(first.id*3+2,last.id*3)
			if ids.is_empty():
				continue
			var legs := [[first,start[1],first.length]]
			for id in ids:
				if id%3==1:
					var w := streets.ways[id/3]
					legs.append([w,0.0,w.length])
			legs.append([last,0.0,stop[1]])
			for i in legs.size():
				extra += legs[i][2]-legs[i][1]
				if i>0:
					extra += (legs[i-1][0] as Streets.Way).points[-1].distance_to((legs[i][0] as Streets.Way).points[0])
			if extra<least:
				least = extra
				best = legs
	return null if best.is_empty() else lay(best)

# Puts stretches one after the other: [way, from, to] in metres along each.
func lay(legs: Array) -> Route:
	var route := Route.new()
	for i in legs.size():
		var w: Streets.Way = legs[i][0]
		var a: float = legs[i][1]
		var b: float = legs[i][2]
		if i>0:
			route.line.append_array(through(legs[i-1][0],w))
		route.line.append(w.at(a))
		var low := ceili(a/w.step+0.01)
		var high := floori(b/w.step-0.01)
		if high>=low:
			route.line.append_array(w.points.slice(low,high+1))
		route.line.append(w.at(b))
	route.marks.resize(route.line.size())
	for i in range(1,route.line.size()):
		route.length += route.line[i].distance_to(route.line[i-1])
		route.marks[i] = route.length
	return route

func through(from: Streets.Way,to: Streets.Way) -> PackedVector2Array:
	for lane in from.lanes.size():
		for t: Streets.Turn in streets.ways_out(from,lane):
			if t.to==to:
				return t.points
	return PackedVector2Array()
