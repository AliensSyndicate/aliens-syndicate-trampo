extends RefCounted
# What is built on a block, seen from above. Everything between the streets is one
# solid mass, except what is meant to be open: squares, the space in front of a
# landmark or a metro entrance, and the passages of atlas.gd and below viaducts that
# lead from one street to another. Nothing else is left open: no crack between two
# buildings, no dead end and no strip beside a ramp.
#
# Two things come out of the same outline, and neither depends on the other: the lots,
# which only say what the buildings look like and share their walls exactly, and the
# masses, whose plain outline is what cars touch.
const Plan = preload("../city_plan.gd")
const Atlas = preload("atlas.gd")
# Fronts stand this far behind the sidewalk, which is not wide enough for people to pass
# behind trees and stalls otherwise.
const BACK := 0.6
# Open ground less than twice this wide is closed, and no corner that a car can be
# driven into is tighter than this.
const ROUND := 3.0
# Whatever is built less than twice this wide would be a spur in the way.
const SPUR := 1.0
# Beside open ground, buildings less than twice this deep are not worth it.
const THIN := 6.0
# A landmark or a square opens to every street that is closer than this.
const NEAR := 16.0
# Metres of open ground between a viaduct and the buildings beside it.
const ASIDE := 5.0
# And its sides open outwards this much for every metre, up to so many metres: whoever
# scrapes along them is led back to the street.
const SPLAY := 1.6
const SPLAYED := 8.0
# How far the plain outline may be from the exact one.
const OFF := 0.1
# Largest lot, in metres.
const LOT := 28.0
# And where no street sees it, in the middle of a block.
const CORE := 60.0
# Lots smaller than this look like a part of the one beside them.
const SMALL := 70.0
const FAR := 4000.0

# Ramps and decks on the ground: [outline, track id, longer outline].
var ramps := []
var decks := []
# Track id to the name of its street.
var streets := {}
var problems: Array[String] = []

func _init(paving: RefCounted) -> void:
	for id: int in paving.tracks:
		var t: Dictionary = paving.tracks[id]
		if t.solo:
			continue
		streets[id] = t.edge.name
		var last: int = t.sides[0].size()-1
		for part: Array in [[0,t.cut[0],false],[t.cut[1],last,false],[t.cut[0],t.cut[1],true]]:
			var deck: bool = part[2]
			if deck and t.edge.level<0:
				continue
			var line: PackedVector2Array = t.sides[0].slice(part[0],part[1]+1)
			var back: PackedVector2Array = t.sides[1].slice(part[0],part[1]+1)
			back.reverse()
			line.append_array(back)
			# And the same a little longer, to divide without leaving a sliver: a deck into both
			# ramps, a ramp into the junction where it begins, on both of its sides.
			var size: int = part[1]-part[0]
			var long := line.duplicate()
			if part[0]>0 or deck:
				var on := (line[size]-line[size-1]).normalized()*(0.6 if deck else 2.5)
				long[size] += on
				long[size+1] += on
			if part[0]==0 or deck:
				var on := (line[0]-line[1]).normalized()*(0.6 if deck else 2.5)
				long[0] += on
				long[-1] += on
			(decks if deck else ramps).append([turned(line),id,turned(long)])

# --- areas ------------------------------------------------------------------

# Outlines run against the clock, as those that Geometry2D gives back.
static func turned(line: PackedVector2Array) -> PackedVector2Array:
	if Geometry2D.is_polygon_clockwise(line):
		line = line.duplicate()
		line.reverse()
	return line

static func area(line: PackedVector2Array) -> float:
	var sum := 0.0
	for i in line.size():
		sum += line[i].cross(line[(i+1)%line.size()])
	return absf(sum)/2

static func outer(list: Array) -> Array:
	return list.filter(func(p): return p.size()>2 and not Geometry2D.is_polygon_clockwise(p) and area(p)>0.01)

func cut(list: Array,away: PackedVector2Array) -> Array:
	var out := []
	for p: PackedVector2Array in list:
		var left := Geometry2D.clip_polygons(p,away)
		if left.any(func(q): return Geometry2D.is_polygon_clockwise(q) and area(q)>0.5):
			problems.append("an area inside of a block at %s has no way out" % middle(away).round())
		out.append_array(outer(left))
	return out

static func common(list: Array,with: PackedVector2Array) -> Array:
	var out := []
	for p: PackedVector2Array in list:
		out.append_array(outer(Geometry2D.intersect_polygons(p,with)))
	return out

# All of them as one or more outlines. What they enclose is a part of them.
static func joined(list: Array) -> Array:
	var out := []
	for p: PackedVector2Array in list:
		var one := p
		var again := true
		while again:
			again = false
			for i in out.size():
				var both := outer(Geometry2D.merge_polygons(one,out[i]))
				if both.size()==1:
					one = both[0]
					out.remove_at(i)
					again = true
					break
		out.append(one)
	return out

static func grown(list: Array,by: float,corners := Geometry2D.JOIN_ROUND) -> Array:
	var out := []
	for p: PackedVector2Array in list:
		out.append_array(outer(Geometry2D.offset_polygon(p,by,corners)))
	return joined(out)

static func touching(a: PackedVector2Array,list: Array) -> bool:
	for wide: PackedVector2Array in Geometry2D.offset_polygon(a,0.2):
		for b: PackedVector2Array in list:
			if not Geometry2D.intersect_polygons(wide,b).is_empty():
				return true
	return false

static func middle(line: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for p in line:
		sum += p
	return sum/line.size()

# Without points that are there twice, nor threads that go out and come back.
static func clean(line: PackedVector2Array) -> PackedVector2Array:
	var out := line.duplicate()
	var i := 0
	var kept := 0
	while kept<out.size() and out.size()>3:
		var u := out[i]-out[i-1]
		var v := out[(i+1)%out.size()]-out[i]
		if u.length()<0.02 or v.length()>=0.02 and u.normalized().dot(v.normalized())< -0.98:
			out.remove_at(i)
			i = posmod(i-1,out.size())
			kept = 0
		else:
			i = (i+1)%out.size()
			kept += 1
	return out

# In separate outlines wherever one only holds together by a thread.
static func apart(list: Array) -> Array:
	return grown(shrunk(list,0.02),0.02).map(func(p): return clean(p))

# The same outline with as few points as possible, never farther from it than OFF.
static func plain(line: PackedVector2Array) -> PackedVector2Array:
	line = clean(line)
	# From the two points that are farthest apart.
	var a := 0
	var b := 0
	for i in line.size():
		if line[i].x<line[a].x:
			a = i
	for i in line.size():
		if line[i].distance_to(line[a])>line[b].distance_to(line[a]):
			b = i
	var one := PackedVector2Array()
	var two := PackedVector2Array()
	var i := a
	while i!=b:
		one.append(line[i])
		i = (i+1)%line.size()
	one.append(line[b])
	while i!=a:
		two.append(line[i])
		i = (i+1)%line.size()
	two.append(line[a])
	const Network = preload("network.gd")
	var out := Network.thin(one,OFF)
	out.append_array(Network.thin(two,OFF).slice(1,-1))
	return clean(out)

# --- what stays open ---------------------------------------------------------

static func rectangle(place: Array) -> PackedVector2Array:
	var size := Vector2(place[4],place[5])
	return corners(Rect2(Vector2(place[2],place[3])-size/2,size))

static func corners(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position,Vector2(r.end.x,r.position.y),r.end,Vector2(r.position.x,r.end.y)])

static func reach(from: Vector2,way: Vector2,outline: PackedVector2Array) -> float:
	var best := INF
	for i in outline.size():
		var hit: Variant = Geometry2D.segment_intersects_segment(from,from+way*FAR,outline[i],outline[(i+1)%outline.size()])
		if hit!=null:
			best = minf(best,from.distance_to(hit))
	return best

# The ground between a place and the streets that it faces.
static func fronts(place: Array,outline: PackedVector2Array) -> Array:
	var at := Vector2(place[2],place[3])
	var half := Vector2(place[4],place[5])/2
	var sides := []
	for way: Vector2 in [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]:
		var across := way.orthogonal()
		var found := []
		for k in range(-4,5):
			found.append(reach(at+way*half+across*half*k/4.05,way,outline))
		var order := found.duplicate()
		order.sort()
		sides.append([order[4],way,order])
	sides.sort_custom(func(a,b): return a[0]<b[0])
	var most: float = sides[0][0]+1.5
	if place[1]!="metro":
		most = maxf(most,NEAR)
	var out := []
	for side: Array in sides:
		if side[0]>most:
			continue
		var way: Vector2 = side[1]
		var across := way.orthogonal()
		var deep := 0.0
		for d: float in side[2]:
			if d<=maxf(NEAR,side[0])*1.6:
				deep = maxf(deep,d)
		deep += 2
		var wide := minf(deep*SPLAY,SPLAYED)
		var a := at+way*half*0.9+across*half
		var b := at+way*half*0.9-across*half
		out.append(turned(PackedVector2Array([a,b,b+way*(deep+half.length()*0.1)-across*wide,a+way*(deep+half.length()*0.1)+across*wide])))
	return out

# --- one block ---------------------------------------------------------------

# Below a deck, from street to street? The strip beside a ramp is no street.
func leads_through(piece: PackedVector2Array,outline: PackedVector2Array) -> bool:
	# Where the piece ends on the edge of the block, in how many separate places.
	var ends := []
	for i in piece.size():
		var p := piece[i]
		var q := piece[(i+1)%piece.size()]
		if p.distance_to(q)<0.3:
			continue
		var m := (p+q)/2
		for k in outline.size():
			if Geometry2D.get_closest_point_to_segment(m,outline[k],outline[(k+1)%outline.size()]).distance_to(m)<0.02:
				if not ends.any(func(e): return e.distance_to(m)<9):
					ends.append(m)
				break
	return ends.size()>1 and not ramps.any(func(r): return touching(Geometry2D.offset_polygon(piece,4)[0],[r[0]]))

# masses: outlines of all that is solid. low: what closes the space below a deck, as
# [outline, track, outline of the whole deck]. sites: landmarks, as [outline, name]; free_sites: places of
# those that stand on open ground (see OPEN_SITES in city_plan.gd). lots: the rest, divided.
# open: what is not built, as [names, outline].
func plan(b: Dictionary,rng: RandomNumberGenerator) -> Dictionary:
	var outline: PackedVector2Array = shrunk([turned(b.outline)],BACK)[0]
	var sites := []
	var free_sites := []
	var open := []
	var names := []
	for place: Array in Plan.PLACES:
		if place[1]=="axis" or not Geometry2D.is_point_in_polygon(Vector2(place[2],place[3]),outline):
			continue
		var lot := turned(rectangle(place))
		if place[1]=="site":
			var halves := Plan.halves(place)
			if halves[0].has_area():
				# And the same reaching over the open ground in front of it, to divide without
				# leaving a thread there.
				var long := halves[0]
				if halves[1].has_area():
					long = long.merge(halves[1].intersection(halves[0].grow(0.05)))
				sites.append([turned(corners(halves[0])),place[0],turned(corners(long))])
			else:
				free_sites.append(place)
			if halves[1].has_area():
				# A little over what is built: areas that only touch do not become one.
				open.append(turned(corners(halves[1].grow(0.1 if halves[0].has_area() else 0.0))))
				names.append([place[0],open[-1]])
		else:
			open.append(lot)
			names.append([place[0],lot])
		if b.kind!="parque":
			for f: PackedVector2Array in fronts(place,outline):
				open.append(f)
				names.append([place[0],f])
	var ways := []
	for way: Array in Atlas.PASSAGES:
		for piece: PackedVector2Array in common([outline],turned(PackedVector2Array(way[1]))):
			ways.append(piece)
			names.append([way[0],piece])
	var low := []
	for d: Array in decks:
		for piece: PackedVector2Array in common([outline],d[0]):
			if leads_through(piece,outline):
				open.append(piece)
				names.append(["sob o "+streets[d[1]],piece])
			else:
				low.append(piece)
	# All of it at once: a square only reaches the street by the ground in front of it.
	var built := [] if b.kind=="parque" else [outline]
	for p: PackedVector2Array in joined(open+ways+low+sites.map(func(s): return s[0])):
		built = cut(built,p)
	for p: PackedVector2Array in ways:
		low = cut(low,p)
	open = joined(open+ways)
	# Leftovers beside open ground, too narrow for a building.
	var stout := grown(shrunk(built,THIN),THIN,Geometry2D.JOIN_MITER)
	var thin := built.duplicate()
	for p: PackedVector2Array in stout:
		thin = cut(thin,p)
	for p: PackedVector2Array in thin:
		if area(p)>6 and touching(p,open):
			built = cut(built,p)
	built = grown(shrunk(built,SPUR),SPUR)
	# All of it together, with the ramps, and what is too narrow between them closed.
	var here := ramps.filter(func(r): return touching(outline,[Geometry2D.offset_polygon(r[0],3)[0]]))
	var all := built+low+sites.map(func(s): return s[0])
	if all.is_empty():
		return {"masses":[],"low":[],"sites":[],"free_sites":free_sites,"lots":[],"open":[["parque",outline]]}
	var whole := shrunk(grown(all+here.map(func(r): return r[0]),ROUND),ROUND)
	for r: Array in here:
		whole = cut(whole,r[2])
	# What is left between a ramp and open ground may be too thin to stand there. With round
	# corners: sharp ones leave teeth where the line has a dent of a few millimetres.
	whole = grown(shrunk(whole,SPUR),SPUR)
	# That rounds the inner corners a little, out over the end of a cutting.
	for r: Array in here:
		whole = cut(whole,r[2])
	# No wall right beside or under a viaduct or a bridge, nor around the mouth of a
	# tunnel or of an underpass: open ground all along, down to the street. Only the
	# landmarks stay where they are.
	var clear := decks.filter(func(d): return touching(d[0],whole) or not common(whole,d[2]).is_empty())
	clear = clear.map(func(d): return [d[0],d[1]])+here.map(func(r): return [r[2],r[1]])
	for d: Array in clear:
		for strip: PackedVector2Array in outer(Geometry2D.offset_polygon(d[0],ASIDE,Geometry2D.JOIN_ROUND)):
			var left := []
			var shut := false
			for p: PackedVector2Array in whole:
				var rest_of := Geometry2D.clip_polygons(p,strip)
				# A strip that would be a hole in the middle of the block stays built.
				if rest_of.any(func(q): return Geometry2D.is_polygon_clockwise(q) and area(q)>0.5) \
						or sites.any(func(site): return not common([p],site[0]).is_empty() and not common([strip],site[0]).is_empty()):
					left.append(p)
				else:
					shut = shut or not common([p],strip).is_empty()
					left.append_array(outer(rest_of))
			whole = left
			if shut:
				for piece: PackedVector2Array in common([outline],strip):
					names.append(["ao lado do "+streets[d[1]],piece])
	whole = whole.filter(func(p): return area(p)>40).map(func(p): return plain(p))
	var out := {"masses":whole,"low":[],"sites":[],"free_sites":free_sites,"lots":[],"open":[]}
	var rest := whole.duplicate()
	for d: Array in decks:
		for piece: PackedVector2Array in apart(common(whole,d[2])):
			if area(piece)>1:
				out.low.append([piece,d[1],d[2]])
		# By the whole deck: a piece ends exactly on the front of the block, and would leave a thread.
		if out.low.any(func(l): return l[1]==d[1]):
			rest = cut(rest,d[2])
	for s: Array in sites:
		for piece: PackedVector2Array in common(rest,s[0]):
			if area(piece)>area(s[0])*0.9:
				out.sites.append([piece,s[1]])
		rest = cut(rest,s[2])
	for p: PackedVector2Array in rest:
		divide(p,whole,rng,out.lots)
	out.lots = tidied(out.lots)
	# A landmark may stand free in the middle of its square.
	var free := [outline]
	for p: PackedVector2Array in whole:
		var left := []
		for f: PackedVector2Array in free:
			left.append_array(outer(Geometry2D.clip_polygons(f,p)))
		free = left
	for p: PackedVector2Array in free:
		if area(p)<1:
			continue
		var who := []
		for n: Array in names:
			if n[0] not in who and touching(p,[n[1]]):
				who.append(n[0])
		out.open.append([who,p])
	return out

static func shrunk(list: Array,by: float) -> Array:
	var out := []
	for p: PackedVector2Array in list:
		out.append_array(outer(Geometry2D.offset_polygon(p,-by,Geometry2D.JOIN_ROUND)))
	return out

static func inside(line: PackedVector2Array,whole: Array) -> bool:
	for p in line:
		for w: PackedVector2Array in whole:
			for i in w.size():
				if Geometry2D.get_closest_point_to_segment(p,w[i],w[(i+1)%w.size()]).distance_to(p)<1:
					return false
	return true

# Halves it across its longer side until each part is the size of a building. Both
# halves are cut along the same line, so there is nothing between them.
func divide(line: PackedVector2Array,whole: Array,rng: RandomNumberGenerator,out: Array) -> void:
	var u := Vector2.RIGHT
	var most := 0.0
	for i in line.size():
		var d := line[(i+1)%line.size()]-line[i]
		if d.length()>most:
			most = d.length()
			u = d.normalized()
	var v := u.orthogonal()
	var from := Vector2.INF
	var to := -Vector2.INF
	for p in line:
		var q := Vector2(p.dot(u),p.dot(v))
		from = from.min(q)
		to = to.max(q)
	var size := to-from
	var most_long := maxf(size.x,size.y)
	if most_long<=LOT or area(line)<SMALL or most_long<=CORE and inside(line,whole):
		out.append(line)
		return
	if size.y>size.x:
		var t := u
		u = v
		v = t
		from = Vector2(from.y,from.x)
		to = Vector2(to.y,to.x)
	var at := lerpf(from.x,to.x,rng.randf_range(0.42,0.58))
	var half := PackedVector2Array([u*at-v*FAR,u*at+v*FAR,u*(at+FAR)+v*FAR,u*(at+FAR)-v*FAR])
	half = turned(half)
	for part: Array in [outer(Geometry2D.intersect_polygons(line,half)),outer(Geometry2D.clip_polygons(line,half))]:
		for p: PackedVector2Array in part:
			if area(p)>0.01:
				divide(p,whole,rng,out)

# The smallest lots become a part of the one that they share the longest wall with.
static func tidied(lots: Array) -> Array:
	var out := lots.duplicate()
	out.sort_custom(func(a,b): return area(a)<area(b))
	var i := 0
	while i<out.size() and area(out[i])<SMALL:
		var small: PackedVector2Array = out[i]
		var best := -1
		var most := 0.1
		for k in out.size():
			if k!=i:
				var wall := shared(small,out[k])
				if wall>most:
					most = wall
					best = k
		var one := outer(Geometry2D.merge_polygons(small,out[best])) if best>=0 else []
		if one.size()!=1 or Geometry2D.triangulate_polygon(one[0]).is_empty():
			i += 1
			continue
		out[best] = one[0]
		out.remove_at(i)
		# It may still be small, and is as good as any other from here on.
		out.sort_custom(func(a,b): return area(a)<area(b))
		i = 0
	return out

# How long two lots stand wall to wall.
static func shared(a: PackedVector2Array,b: PackedVector2Array) -> float:
	var sum := 0.0
	for i in a.size():
		var p := a[i]
		var whole := p.distance_to(a[(i+1)%a.size()])
		if whole<0.01:
			continue
		var u := (a[(i+1)%a.size()]-p)/whole
		for k in b.size():
			var q := b[k]-p
			var r := b[(k+1)%b.size()]-p
			if absf(q.cross(u))<0.02 and absf(r.cross(u))<0.02:
				sum += maxf(0,minf(whole,maxf(q.dot(u),r.dot(u)))-maxf(0,minf(q.dot(u),r.dot(u))))
	return sum
