extends RefCounted
# Turns the tables of a map (points, stretches of street and buildings) into what
# traffic and people need: lanes that never overlap, junctions, sidewalks around
# the blocks, crossings and places for street furniture. See streets.gd.
const Soil = preload("soil.gd")
const Streets = preload("streets.gd")
const SEED := 2503
const STEP := 2.0
const CELL := 24.0
# Space kept between the edge of a crossing street and the line where cars stop:
# the stripes for people plus a little on both sides.
const HEAD := 4.0
# Shortest stretch between two junctions that vehicles treat as a street.
const SHORT := 7.0
# Narrowest strip a truck drives along.
const NARROW := 2.8
const LANE := 3.6
# Longest way from the stop line to the middle of the junction.
const REACH := 44.0
# Largest area, corner to corner, that is still one junction.
const BUNDLE := 95.0
# Two vehicles pass each other with the middles this far apart.
const APART := 2.35
# Middle of a vehicle at the closest it gets to the kerb when it turns.
const EDGE := -0.5

# One straight stretch as the map has it.
class Line:
	var a: Vector2
	var b: Vector2
	var u: Vector2
	var length: float
	var half: float
	var title: String
	var from: int
	var to: int
	# Runs one way only, from a to b.
	var single := false
	# In a tunnel or on a viaduct, with heights of its own: see rise().
	var deck := false
	# How much traffic it is meant to have, and how fast it goes.
	var cars := 1.0
	var pace := 10.0
	var chain := -1
	func gap(p: Vector2) -> float:
		return p.distance_to(a+u*clampf((p-a).dot(u),0,length))

# Stretches joined from one junction to the next.
class Chain:
	var id: int
	var title: String
	var half: float
	var single := false
	var deck := false
	var cars := 0.0
	var pace := 0.0
	var lines: Array[Line] = []
	var ends := [-1,-1]
	var points := PackedVector2Array()
	var step := STEP
	# First and last sample where vehicles run in lanes; the rest is junction.
	var first := -1
	var last := -1
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	# Who crosses at each sample.
	var across := {}
	var lanes: Array[PackedFloat32Array] = [PackedFloat32Array(),PackedFloat32Array()]
	static func heading(points: PackedVector2Array,i: int) -> Vector2:
		return (points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
	func room() -> float:
		return (last-first)*step if first>=0 else 0.0

var lines: Array[Line] = []
var cells := {}
var chains: Array[Chain] = []
var places := PackedVector2Array()
var group := PackedInt32Array()
# Area taken by each junction made of several points.
var boxes := {}
var space: PhysicsDirectSpaceState3D
var ball := PhysicsShapeQueryParameters3D.new()
# [point added, line that crosses there]
var meetings := {}
var notes := {}
var told := false
# Other areas without sidewalk: rounded corners, ramps.
var spaces: Array = []
# Name of each tunnel and viaduct -> the lines along its middle, with their heights.
var decks := {}
# Two roads this far above one another have nothing to do with each other.
const STOREY := 2.5

func _init(world: PhysicsDirectSpaceState3D = null) -> void:
	space = world
	ball.shape = SphereShape3D.new()
	ball.collision_mask = 1

# --- the tables -------------------------------------------------------------

func gather(nodes: Array,edges: Array) -> void:
	for n: Array in nodes:
		places.append(Vector2(n[0],n[1]))
	var twins := []
	for e: Array in edges:
		if int(e[4])!=0 and not decks.has(e[2]):
			continue
		var l := Line.new()
		l.deck = int(e[4])!=0
		l.from = int(e[0])
		l.to = int(e[1])
		l.a = places[l.from]
		l.b = places[l.to]
		l.length = l.a.distance_to(l.b)
		if l.length<0.5:
			# The same place twice.
			twins.append([l.from,l.to])
			continue
		l.u = (l.b-l.a)/l.length
		l.half = float(e[3])/2
		l.title = e[2]
		if e.size()>5:
			# The map itself says which streets run one way.
			told = true
			l.single = bool(e[5])
		if e.size()>7:
			l.cars = e[6]
			l.pace = e[7]
		var id := lines.size()
		lines.append(l)
		var margin := Vector2.ONE*(l.half+14)
		var low := (l.a.min(l.b)-margin)/CELL
		var high := (l.a.max(l.b)+margin)/CELL
		for x in range(floori(low.x),floori(high.x)+1):
			for y in range(floori(low.y),floori(high.y)+1):
				var key := Vector2i(x,y)
				if cells.has(key):
					cells[key].append(id)
				else:
					cells[key] = PackedInt32Array([id])

	for pair: Array in twins:
		for l in lines:
			if l.from==pair[1]:
				l.from = pair[0]
			if l.to==pair[1]:
				l.to = pair[0]

# Height of the road of a tunnel or of a viaduct, or of the ground.
func rise(deck: bool,title: String,p: Vector2) -> float:
	if not deck:
		return Soil.expect(p.x,p.y)
	var best := INF
	var high := 0.0
	for line: PackedVector3Array in decks[title]:
		for i in line.size()-1:
			var a := Vector2(line[i].x,line[i].z)
			var b := Vector2(line[i+1].x,line[i+1].z)
			var k := clampf((p-a).dot(b-a)/a.distance_squared_to(b),0,1)
			var d := p.distance_squared_to(a.lerp(b,k))
			if d<best:
				best = d
				high = lerpf(line[i].y,line[i+1].y,k)
	return high

# Does one pass over the other there? Only near its ends is a ramp beside the streets.
func apart(a: Chain,p: Vector2,deck: bool,title: String,q: Vector2) -> bool:
	return (a.deck or deck) and absf(rise(a.deck,a.title,p)-rise(deck,title,q))>STOREY

func beside(p: Vector2) -> PackedInt32Array:
	return cells.get(Vector2i(floori(p.x/CELL),floori(p.y/CELL)),PackedInt32Array())

# The map draws the two sides of an avenue as two streets, each in the direction
# of its traffic. Such a twin on the left means that this side runs one way.
func directions() -> void:
	if told:
		return
	for i in lines.size():
		var l := lines[i]
		var votes := 0
		for t in [0.2,0.5,0.8]:
			var p := l.a.lerp(l.b,t)
			for j in beside(p):
				var o := lines[j]
				if j==i or absf(l.u.cross(o.u))>0.3:
					continue
				var along := (p-o.a).dot(o.u)
				if along<-1 or along>o.length+1:
					continue
				var y := -(p-o.a-o.u*along).dot(l.u.orthogonal()*-1)
				var same := o.title==l.title
				var against := l.u.dot(o.u)<0
				if same and (against and y<0 and y>-26 or not against and absf(y)<l.half+o.half+1) or not same and against and y<0 and y>-(l.half+o.half-1):
					votes += 1
					break
		l.single = votes>=2

# --- from junction to junction ----------------------------------------------

func join() -> void:
	var touching := {}
	for i in lines.size():
		for n in [lines[i].from,lines[i].to]:
			if touching.has(n):
				touching[n].append(i)
			else:
				touching[n] = [i]
	for i in lines.size():
		if lines[i].chain>=0:
			continue
		var list := [i]
		var ends := [lines[i].from,lines[i].to]
		for side in 2:
			while true:
				var at: int = ends[side]
				var here := lines[list[0 if side==0 else -1]]
				var next := follow(here,at,touching[at])
				if next<0 or next in list:
					break
				if side==0:
					list.push_front(next)
				else:
					list.append(next)
				ends[side] = lines[next].from if lines[next].to==at else lines[next].to
		var c := Chain.new()
		c.id = chains.size()
		c.ends = ends
		c.half = INF
		var total := 0.0
		var one := 0.0
		var against := 0.0
		var names := {}
		var corners := PackedVector2Array([places[ends[0]]])
		var at: int = ends[0]
		for k: int in list:
			var l := lines[k]
			l.chain = c.id
			c.lines.append(l)
			c.half = minf(c.half,l.half)
			names[l.title] = names.get(l.title,0.0)+l.length
			total += l.length
			c.deck = c.deck or l.deck
			c.cars += l.cars*l.length
			c.pace += l.pace*l.length
			var forward := l.from==at
			if l.single:
				one += l.length
				if not forward:
					against += l.length
			at = l.to if forward else l.from
			corners.append(places[at])
		c.cars /= total
		c.pace /= total
		c.single = one>total*0.4
		if c.single and against>one*0.5:
			corners.reverse()
			c.ends.reverse()
		var best := -1.0
		for title: String in names:
			if names[title]>best and title!="":
				best = names[title]
				c.title = title
		sample(c,corners,total)
		chains.append(c)

# The stretch that simply carries on after this one, or -1.
func follow(l: Line,at: int,others: Array) -> int:
	if others.size()!=2:
		return -1
	var next: int = others[0] if lines[others[0]]!=l else others[1]
	var o := lines[next]
	if o==l or o.chain>=0 or absf(o.half-l.half)>1.3:
		return -1
	var go := l.u if l.to==at else -l.u
	var on := o.u if o.from==at else -o.u
	if go.dot(on)<0.6:
		return -1
	if l.single and o.single and (l.to==at)!=(o.from==at):
		return -1
	return next

func sample(c: Chain,corners: PackedVector2Array,total: float) -> void:
	var count := maxi(1,roundi(total/STEP))
	c.step = total/count
	var k := 0
	var before := 0.0
	var size := corners[0].distance_to(corners[1])
	for i in count+1:
		var d := i*c.step
		while d>before+size and k<corners.size()-2:
			before += size
			k += 1
			size = corners[k].distance_to(corners[k+1])
		c.points.append(corners[k].lerp(corners[k+1],clampf((d-before)/size,0,1)))
	# Bends instead of corners.
	for turn in 2:
		var soft := c.points.duplicate()
		for i in range(1,count):
			var span := mini(mini(i,count-i),2)
			var sum := Vector2.ZERO
			for d in range(-span,span+1):
				sum += c.points[i+d]
			soft[i] = sum/(span*2+1)
		c.points = soft

# --- where vehicles fit -----------------------------------------------------

# For every sample, the strip that belongs to this street alone. NAN inside the
# area of a junction, where somebody else crosses.
func strips() -> void:
	for c in chains:
		var count := c.points.size()
		c.left.resize(count)
		c.right.resize(count)
		for i in count:
			var p := c.points[i]
			var u := Chain.heading(c.points,i)
			var side := Vector2(-u.y,u.x)
			var left := -c.half
			var right := c.half
			var shared := false
			for j in beside(p):
				var o := lines[j]
				if o.chain==c.id:
					continue
				# Even when the place is already taken: all who cross there meet.
				var along := clampf((p-o.a).dot(o.u),0,o.length)
				var to := o.a+o.u*along-p
				var d := to.length()
				if d<c.half+o.half+HEAD+1 and apart(c,p,o.deck,o.title,p+to):
					continue
				if absf(u.cross(o.u))<0.42:
					if d>c.half+o.half+0.5 or absf(to.dot(u))>2.5:
						continue
					var y := to.dot(side)
					if absf(y)<1:
						shared = true
					elif y<0:
						left = maxf(left,y/2)
					else:
						right = minf(right,y/2)
				elif minf(d,minf(o.gap(p+side*(c.half-1)),o.gap(p-side*(c.half-1))))<o.half+HEAD:
					shared = true
					c.across.get_or_add(i,[]).append(j)
			if shared:
				c.left[i] = NAN
				continue
			if c.deck:
				# Between its two walls, and nothing stands there.
				left = maxf(left,PARAPET-c.half)
				right = minf(right,c.half-PARAPET)
			elif space:
				var strip := open_strip(p,side,left,right)
				left = strip.x
				right = strip.y
			c.left[i] = left
			c.right[i] = right

# Half of a wall and a bit of room, on each side of a deck.
const PARAPET := 0.45

# The part of the strip around its middle that is free of walls and pillars.
func open_strip(p: Vector2,side: Vector2,left: float,right: float) -> Vector2:
	var middle := 0.0 if left<-1 and right>1 else (left+right)/2
	for way: float in [-1.0,1.0]:
		var y := middle
		var end := left if way<0 else right
		while (end-y)*way>0.6:
			if solid(p+side*y,1.0,1.5):
				if y==middle:
					return Vector2(NAN,0)
				end = y-way
				break
			y += way*1.2
		if way<0:
			left = end
		else:
			right = end
	return Vector2(left,right)

func solid(p: Vector2,radius: float,high: float,ground := NAN) -> bool:
	(ball.shape as SphereShape3D).radius = radius
	ball.transform = Transform3D(Basis.IDENTITY,(Soil.ground(p) if is_nan(ground) else Vector3(p.x,ground,p.y))+Vector3.UP*high)
	return not space.intersect_shape(ball,1).is_empty()

# Pieces of the chain where a strip of that width is free all along.
func runs(c: Chain,width: float,both: bool) -> Array[Vector2i]:
	var list: Array[Vector2i] = []
	var start := -1
	for i in c.points.size()+1:
		var ok := i<c.points.size() and not is_nan(c.left[i]) and (minf(-c.left[i],c.right[i])*2 if both else c.right[i]-c.left[i])>=width
		if ok and start<0:
			start = i
		elif not ok and start>=0:
			if (i-1-start)*c.step>=SHORT:
				list.append(Vector2i(start,i-1))
			start = -1
	return list

static func extent(list: Array[Vector2i]) -> int:
	var sum := 0
	for r in list:
		sum += r.y-r.x
	return sum

func divide() -> void:
	var pieces: Array[Chain] = []
	for c in chains:
		var one := runs(c,NARROW,false)
		var best := one
		var lanes := 1
		if not c.single:
			var two := runs(c,NARROW*2,true)
			c.single = extent(two)<extent(one)*0.7
			if not c.single:
				best = two
		# More lanes only when they run nearly the whole way.
		for n in [3,2]:
			var wide := runs(c,n*(1 if c.single else 2)*3.0+0.4,not c.single)
			if not wide.is_empty() and extent(wide)>=extent(best)*0.85:
				best = wide
				lanes = n
				break
		if best.is_empty():
			pieces.append(c)
		for k in best.size():
			var part := c if best.size()==1 else cut(c)
			part.id = pieces.size()
			part.first = best[k].x
			part.last = best[k].y
			# Between two pieces somebody crosses: one more junction, joined to
			# those of the crossing street that are right there.
			if k>0:
				part.ends[0] = pieces[-1].ends[1]
			if k<best.size()-1:
				part.ends[1] = places.size()
				places.append(c.points[(best[k].y+best[k+1].x)/2])
				for i in range(best[k].y+1,best[k+1].x):
					for j: int in c.across.get(i,[]):
						meetings[Vector2i(part.ends[1],j)] = true
			lay(part,lanes)
			pieces.append(part)
	chains = pieces

static func cut(c: Chain) -> Chain:
	var part := Chain.new()
	part.title = c.title
	part.half = c.half
	part.deck = c.deck
	part.cars = c.cars
	part.pace = c.pace
	part.single = c.single
	part.points = c.points
	part.step = c.step
	part.left = c.left
	part.right = c.right
	part.ends = c.ends.duplicate()
	return part

func lay(c: Chain,lanes: int) -> void:
	var left := -INF
	var right := INF
	for i in range(c.first,c.last+1):
		left = maxf(left,c.left[i])
		right = minf(right,c.right[i])
	if c.single:
		c.lanes = [spread(left,right,lanes),PackedFloat32Array()]
	else:
		var half := minf(-left,right)
		# With two lanes painted, the one by the kerb is for those who park.
		if lanes==1 and half>=PARKING:
			half /= 2
		# Avenida Paulista reserves the central 4.0 m corridor for the red bidirectional ciclofaixa + curbs.
		var inner := 2.0 if c.title=="Avenida Paulista" else 0.0
		c.lanes = [spread(inner,half,lanes),spread(inner,half,lanes)]

# Half of the narrowest street with a lane to drive and another one to park.
const PARKING := 5.6

# Middle of each lane between two edges, from the left to the right.
static func spread(left: float,right: float,lanes: int) -> PackedFloat32Array:
	var list := PackedFloat32Array()
	var width := minf(LANE,(right-left-0.2)/lanes)
	# What is left over stays by the kerb.
	var start := left+0.1+minf(0.3,(right-left-0.2-width*lanes)/2)
	for n in lanes:
		list.append(start+width*(n+0.5))
	return list

# --- junctions --------------------------------------------------------------

func root(n: int) -> int:
	while group[n]!=n:
		group[n] = group[group[n]]
		n = group[n]
	return n

# Points of the map that make one junction: those joined by stretches too short
# to hold a lane of their own.
func bundle() -> void:
	group.resize(places.size())
	for i in group.size():
		group[i] = i
	for m: Vector2i in meetings:
		var l := lines[m.y]
		var near := l.from if places[l.from].distance_squared_to(places[m.x])<places[l.to].distance_squared_to(places[m.x]) else l.to
		if places[near].distance_to(places[m.x])<26:
			unite(m.x,near)
	mend()
	var short := chains.filter(func(c): return c.first<0)
	short.sort_custom(func(a,b): return a.points.size()<b.points.size())
	notes.short = short.size()
	for c: Chain in short:
		unite(c.ends[0],c.ends[1])

# Ends of streets that the map leaves loose a few metres from where they should
# meet, and the two sides of an avenue that stops at a tunnel or a viaduct.
func mend() -> void:
	var count := {}
	for l in lines:
		for n in [l.from,l.to]:
			count[n] = count.get(n,0)+1
	var near := {}
	for n: int in count:
		near.get_or_add(Vector2i((places[n]/26).floor()),[]).append(n)
	var titles := {}
	for l in lines:
		titles[l.from] = l.title
		titles[l.to] = l.title
	notes.mended = 0
	for n: int in count:
		if count[n]!=1:
			continue
		var cell := Vector2i((places[n]/26).floor())
		var best := -1
		var least := 26.0
		for x in range(-1,2):
			for y in range(-1,2):
				for o: int in near.get(cell+Vector2i(x,y),[]):
					var d := places[n].distance_to(places[o])
					if o!=n and d<least and (d<9 or count[o]==1 and titles[o]==titles[n]):
						best = o
						least = d
		if best>=0:
			notes.mended += 1
			unite(n,best)

func unite(a: int,b: int,limit := BUNDLE) -> void:
	a = root(a)
	b = root(b)
	if a==b:
		return
	var box: Rect2 = boxes.get(a,Rect2(places[a],Vector2.ZERO)).merge(boxes.get(b,Rect2(places[b],Vector2.ZERO)))
	if box.size.length()>limit:
		notes.apart = notes.get("apart",0)+1
		return
	group[b] = a
	boxes[a] = box

# One direction of a chain between two junctions.
class Way:
	var id: int
	var chain: Chain
	var back := false
	var lanes: PackedFloat32Array
	# Junction where it begins and where it ends, -1 when it leads nowhere.
	var start := -1
	var end := -1
	var next: Array[int] = []
	var busy := false
	# Position and direction at one of its two mouths, in the travel direction.
	func mouth(at_end: bool) -> Transform2D:
		var i := chain.last if at_end!=back else chain.first
		var u := Chain.heading(chain.points,i)*(-1 if back else 1)
		return Transform2D(u,Vector2(-u.y,u.x),chain.points[i])

var ways: Array[Way] = []
# Junction (as the point that stands for it) to the ways that arrive and leave.
var arriving := {}
var leaving := {}

func network() -> void:
	for c in chains:
		if c.first<0:
			continue
		for back in [false,true]:
			if c.lanes[int(back)].is_empty():
				continue
			var w := Way.new()
			w.id = ways.size()
			w.chain = c
			w.back = back
			w.lanes = c.lanes[int(back)]
			ways.append(w)
	untangle()
	ways = ways.filter(func(w): return w.chain.first>=0)
	for i in ways.size():
		ways[i].id = i
	# Two junctions whose ways through run over each other are one.
	for turn in 4:
		connect_ways()
		var pairs := crossed()
		notes.crossed = pairs.size()
		if pairs.is_empty():
			break
		for pair: Array in pairs:
			if turn<3:
				unite(pair[0].end,pair[2].end,BUNDLE*1.4)
			else:
				pair[0].next.erase(pair[1])
	circulate()

func connect_ways() -> void:
	leaving.clear()
	arriving.clear()
	for w in ways:
		var c := w.chain
		var tips := [-1,-1]
		if places[c.ends[0]].distance_to(c.points[c.first])<REACH:
			tips[0] = root(c.ends[0])
		if places[c.ends[1]].distance_to(c.points[c.last])<REACH:
			tips[1] = root(c.ends[1])
		w.start = tips[int(w.back)]
		w.end = tips[1-int(w.back)]
		w.next.clear()
		if w.start>=0:
			leaving.get_or_add(w.start,[]).append(w)
		if w.end>=0:
			arriving.get_or_add(w.end,[]).append(w)
	notes.turns = 0
	var tight := []
	var reached := {}
	for w in ways:
		merge(w)
	for w in ways:
		var out := w.mouth(true)
		for back in [false,true]:
			# Only at the end of an avenue: back along its other side.
			if back and not w.next.is_empty():
				break
			for o: Way in leaving.get(w.end,[]):
				if o.chain!=w.chain and (turn_back(out,o.mouth(false)) if back else turn_fits(out,o.mouth(false))):
					if passes(w,o,EDGE):
						w.next.append(o.id)
						reached[o] = true
					elif passes(w,o,0.0):
						tight.append([w,o])
					else:
						notes.turns += 1
	# Closer to the kerb only where there is no other way out or no other way in.
	for pair: Array in tight:
		if pair[0].next.is_empty() or not reached.has(pair[1]):
			pair[0].next.append(pair[1].id)
			reached[pair[1]] = true
		else:
			notes.turns += 1

# The line that each lane follows to get into another street.
func path(w: Way,to: Way,lane: int) -> PackedVector2Array:
	var a := w.mouth(true)
	var b := to.mouth(false)
	var ends := PackedVector2Array()
	for y in to.lanes:
		ends.append(b.origin+b.y*y)
	var from := a.origin+a.y*w.lanes[lane]
	return Streets.steer(from,a.x,ends[Streets.pick(from,a.x,lane,w.lanes.size()-1,a.x.angle_to(b.x),ends)],b.x,asphalt(w,to))

# Metres from the edge of the road on the way from one street to another: the kerb, or
# the walls of a ramp, which no sidewalk goes around.
func asphalt(w: Way,to: Way) -> Callable:
	return Streets.with_ramps(kerb,w.mouth(true) if w.chain.deck else null,w.chain.half,to.mouth(false) if to.chain.deck else null,to.chain.half)

# Ways through different junctions that touch: [way, next, other way, its next]
func crossed() -> Array:
	var cells_of := {}
	var pairs := []
	var seen := {}
	for w in ways:
		for id in w.next:
			for lane in w.lanes.size():
				for p in path(w,ways[id],lane):
					var cell := Vector2i((p/3).floor())
					for x in range(-1,2):
						for y in range(-1,2):
							for q: Array in cells_of.get(cell+Vector2i(x,y),[]):
								if q[1].end!=w.end and p.distance_squared_to(q[0])<6:
									var key := Vector4i(w.id,id,q[1].id,q[2])
									if not seen.has(key):
										seen[key] = true
										pairs.append([w,id,q[1],q[2]])
					cells_of.get_or_add(cell,[]).append([p,w,id])
	return pairs

# Each lane has a way to get there without running over a wall or over the lanes
# of the other streets of the junction, and without turning on the spot.
func passes(w: Way,to: Way,edge: float) -> bool:
	for lane in w.lanes.size():
		if not fits_through(w,to,lane,edge):
			return false
	return true

# When something solid stands in one lane of an avenue, that lane ends one
# junction earlier and the others go on.
func merge(w: Way) -> void:
	for o: Way in leaving.get(w.end,[]):
		if o.chain==w.chain or o.chain.title!=w.chain.title or absf(w.mouth(true).x.angle_to(o.mouth(false).x))>0.35:
			continue
		var kept := PackedFloat32Array()
		for lane in w.lanes.size():
			if fits_through(w,o,lane,0.0):
				kept.append(w.lanes[lane])
		if not kept.is_empty() and kept.size()<w.lanes.size():
			w.lanes = kept
			notes.merged = notes.get("merged",0)+1

func fits_through(w: Way,to: Way,lane: int,edge: float) -> bool:
	var angle := w.mouth(true).x.angle_to(to.mouth(false).x)
	var line := path(w,to,lane)
	var shore := asphalt(w,to)
	if Streets.sharpest(line)>(0.62 if absf(angle)<2.3 else 0.8):
		return false
	for p in line:
		# Not over the corner of the sidewalk either.
		if shore.call(p)>edge:
			return false
		var cell := Vector2i((p/3).floor())
		for x in range(-1,2):
			for y in range(-1,2):
				for q: Array in carpet.get(cell+Vector2i(x,y),[]):
					if q[1]!=w.chain and q[1]!=to.chain and p.distance_squared_to(q[0])<4.8 and not (q[1].deck and absf(rise(true,q[1].title,q[0])-Soil.expect(p.x,p.y))>STOREY):
						return false
	if space:
		# A ramp has already left the ground where its lanes begin.
		var bends := w.chain.deck or to.chain.deck
		var from := rise(w.chain.deck,w.chain.title,line[0]) if bends else 0.0
		var into := rise(to.chain.deck,to.chain.title,line[-1]) if bends else 0.0
		for i in range(0,line.size(),2):
			if solid(line[i],1.25,1.6,lerpf(from,into,float(i)/(line.size()-1)) if bends else NAN):
				return false
	return true

# Where two streets of the map run over each other the longer one keeps its lanes.
# What it finds stays in carpet: points of all lanes, by square: [point, chain].
var carpet := {}
func untangle() -> void:
	var order := ways.duplicate()
	order.sort_custom(func(a,b): return a.chain.room()>b.chain.room())
	var out := {}
	for w: Way in order:
		if out.has(w.chain):
			continue
		var mine := {}
		var free := true
		for lane in w.lanes:
			for i in range(w.chain.first,w.chain.last+1):
				var u := Chain.heading(w.chain.points,i)*(-1 if w.back else 1)
				var p := w.chain.points[i]+Vector2(-u.y,u.x)*lane
				var cell := Vector2i((p/3).floor())
				for x in range(-1,2):
					for y in range(-1,2):
						for q: Array in carpet.get(cell+Vector2i(x,y),[]):
							if q[1]!=w.chain and p.distance_squared_to(q[0])<APART*APART and not apart(w.chain,p,q[1].deck,q[1].title,q[0]):
								free = false
				mine.get_or_add(cell,[]).append([p,w.chain])
			if not free:
				break
		if not free:
			out[w.chain] = true
			continue
		for cell: Vector2i in mine:
			carpet.get_or_add(cell,[]).append_array(mine[cell])
	notes.tangled = out.size()
	for chain: Chain in out:
		chain.first = -1

static func turn_fits(out: Transform2D,into: Transform2D) -> bool:
	if out.x.dot(into.x)<-0.64:
		return false
	# The way in has to be ahead, not beside or behind.
	return (into.origin-out.origin).dot(out.x)>1.5

static func turn_back(out: Transform2D,into: Transform2D) -> bool:
	var gap := into.origin-out.origin
	return out.x.dot(into.x)<-0.8 and gap.dot(out.y)<-5 and gap.dot(out.y)>-22 and absf(gap.dot(out.x))<16

# Only streets from which every other can be reached carry traffic: nobody ever
# drives into a dead end. The largest such set, found in one pass (Tarjan).
func circulate() -> void:
	var order := PackedInt32Array()
	var low := PackedInt32Array()
	order.resize(ways.size())
	order.fill(-1)
	low.resize(ways.size())
	var open := PackedInt32Array()
	var inside := {}
	var count := 0
	var best: Array = []
	var weight := 0.0
	for first in ways.size():
		if order[first]>=0:
			continue
		var calls := [[first,0]]
		order[first] = count
		low[first] = count
		count += 1
		open.append(first)
		inside[first] = true
		while not calls.is_empty():
			var top: Array = calls[-1]
			var at: int = top[0]
			if top[1]<ways[at].next.size():
				var to: int = ways[at].next[top[1]]
				top[1] += 1
				if order[to]<0:
					order[to] = count
					low[to] = count
					count += 1
					open.append(to)
					inside[to] = true
					calls.append([to,0])
				elif inside.has(to):
					low[at] = mini(low[at],order[to])
				continue
			calls.pop_back()
			if not calls.is_empty():
				low[calls[-1][0]] = mini(low[calls[-1][0]],low[at])
			if low[at]==order[at]:
				var set := []
				var length := 0.0
				while true:
					var one := open[-1]
					open.remove_at(open.size()-1)
					inside.erase(one)
					set.append(one)
					length += ways[one].chain.room()
					if one==at:
						break
				if length>weight:
					weight = length
					best = set
	for id: int in best:
		ways[id].busy = true
	notes.busy = weight

# --- sidewalks --------------------------------------------------------------

# Distance to the nearest kerb every two metres, negative on the asphalt.
const GRID := 2.0
const BAND := 7.0
# How far from the kerb the middle of the sidewalk is.
const WALK := 1.9
# Lanes of people, from the kerb to the buildings, around that middle.
const PATHS := [-1.05,-0.35,0.75,1.4]
const LOW := -1.65
const HIGH := 1.65
# Under a deck people need room for the head too: a ball of 30 cm at this height.
const HEADROOM := 1.9
var low := Vector2.ZERO
var wide := 0
var field := PackedFloat32Array()

# The sidewalk around one block: a closed line with a point every metre.
class Loop:
	var points := PackedVector2Array()
	# Largest offset that is free of walls, and where nobody fits.
	var limit := PackedFloat32Array()
	# [index, offset, half length, half width] of what stands on it.
	var clutter := []
	var paths: Array[PackedFloat32Array] = []
	# Indices where people cross the street.
	var gates := PackedInt32Array()
	func inward(k: int) -> Vector2:
		var n := points.size()
		var u := points[posmod(k+1,n)]-points[posmod(k-1,n)]
		return Vector2(u.y,-u.x).normalized()
	func bend(k: int) -> float:
		return absf(inward(k-3).angle_to(inward(k+3)))

var loops: Array[Loop] = []

func kerbs() -> void:
	var a := Vector2.INF
	var b := -Vector2.INF
	# Sidewalks are on the ground: decks have none, and their ramps are in `spaces`.
	var roads: Array[Line] = []
	roads.assign(lines.filter(func(l): return not l.deck))
	for l in roads:
		a = a.min(l.a).min(l.b)
		b = b.max(l.a).max(l.b)
	low = ((a-Vector2.ONE*24)/GRID).floor()*GRID
	wide = ceili(maxf(b.x-low.x,b.y-low.y)/GRID)+14
	field.resize(wide*wide)
	field.fill(BAND)
	for l in roads:
		var pieces := ceili(l.length/20)
		for n in pieces:
			var p := l.a.lerp(l.b,float(n)/pieces)
			var q := l.a.lerp(l.b,float(n+1)/pieces)
			var margin := Vector2.ONE*(l.half+BAND)
			var from := Vector2i(((p.min(q)-margin-low)/GRID).ceil())
			var to := Vector2i(((p.max(q)+margin-low)/GRID).floor())
			for y in range(maxi(from.y,0),mini(to.y,wide-1)+1):
				var row := y*wide
				for x in range(maxi(from.x,0),mini(to.x,wide-1)+1):
					var at := low+Vector2(x,y)*GRID-l.a
					var d := (at-l.u*clampf(at.dot(l.u),0,l.length)).length()-l.half
					if d<field[row+x]:
						field[row+x] = d
	for area: PackedVector2Array in spaces:
		var box := Rect2(area[0],Vector2.ZERO)
		for p in area:
			box = box.expand(p)
		box = box.grow(BAND)
		var from := Vector2i(((box.position-low)/GRID).ceil())
		var to := Vector2i(((box.end-low)/GRID).floor())
		for y in range(maxi(from.y,0),mini(to.y,wide-1)+1):
			for x in range(maxi(from.x,0),mini(to.x,wide-1)+1):
				var p := low+Vector2(x,y)*GRID
				var d := INF
				for i in area.size():
					d = minf(d,p.distance_to(Geometry2D.get_closest_point_to_segment(p,area[i],area[(i+1)%area.size()])))
				if Geometry2D.is_point_in_polygon(p,area):
					d = -d
				field[y*wide+x] = minf(field[y*wide+x],d)

func kerb(p: Vector2) -> float:
	var v := (p-low)/GRID
	var x := int(v.x)
	var y := int(v.y)
	if x<0 or y<0 or x>=wide-1 or y>=wide-1:
		return BAND
	v -= Vector2(x,y)
	var k := y*wide+x
	return lerpf(lerpf(field[k],field[k+1],v.x),lerpf(field[k+wide],field[k+wide+1],v.x),v.y)

# Marching squares: the line at a fixed distance from every kerb closes around
# each block by itself, whatever the shape of its streets. Blocks on the left.
const SIDES := {1:[3,0],2:[0,1],4:[1,2],8:[2,3],3:[3,1],6:[0,2],12:[1,3],9:[2,0],7:[3,2],11:[2,1],13:[1,0],14:[0,3],5:[3,0,1,2],10:[0,1,2,3]}

func blocks() -> void:
	var next := {}
	for y in wide-1:
		for x in wide-1:
			var k := y*wide+x
			var a := field[k]
			if a>=BAND:
				continue
			var bits := int(a>WALK)+2*int(field[k+1]>WALK)+4*int(field[k+wide+1]>WALK)+8*int(field[k+wide]>WALK)
			if bits==0 or bits==15:
				continue
			# Each side of a cell has one number for both cells that share it.
			var keys := [k*2,(k+1)*2+1,(k+wide)*2,k*2+1]
			var pair: Array = SIDES[bits]
			for i in range(0,pair.size(),2):
				next[keys[pair[i]]] = keys[pair[i+1]]
	while not next.is_empty():
		var first: int = next.keys()[0]
		var line := PackedVector2Array()
		var at := first
		while next.has(at):
			line.append(cut_point(at))
			var to: int = next[at]
			next.erase(at)
			at = to
		if at==first:
			close(line)

func cut_point(key: int) -> Vector2:
	var k := key/2
	var step := wide if key%2 else 1
	var a := field[k]
	var b := field[k+step]
	var at := low+Vector2(k%wide,k/wide)*GRID
	return at+(Vector2.DOWN if key%2 else Vector2.RIGHT)*GRID*clampf((WALK-a)/(b-a),0,1)

func close(line: PackedVector2Array) -> void:
	var total := 0.0
	var count := line.size()
	for i in count:
		total += line[i].distance_to(line[(i+1)%count])
	if total<60:
		return
	var l := Loop.new()
	var steps := roundi(total)
	var k := 0
	var before := 0.0
	var size := line[0].distance_to(line[1])
	for i in steps:
		var d := i*total/steps
		while d>before+size:
			before += size
			k += 1
			size = line[k%count].distance_to(line[(k+1)%count])
		l.points.append(line[k%count].lerp(line[(k+1)%count],0 if size==0 else (d-before)/size))
	for turn in 3:
		var soft := l.points.duplicate()
		for i in steps:
			soft[i] = (l.points[i-1]+l.points[i]*2+l.points[(i+1)%steps])/4
		l.points = soft
	l.limit.resize(steps)
	for i in steps:
		l.limit[i] = open_walk(l.points[i],l.inward(i)) if space else 3.6
	if space:
		# Corners of walls may stick out between one point and the next.
		for i in steps:
			var j := (i+1)%steps
			var between := open_walk((l.points[i]+l.points[j])/2,(l.inward(i)+l.inward(j)).normalized())
			l.limit[i] = minf(l.limit[i],between)
			l.limit[j] = minf(l.limit[j],between)
	loops.append(l)

# How far towards the buildings a person can go from the kerb.
func open_walk(p: Vector2,side: Vector2) -> float:
	(ball.shape as SphereShape3D).radius = 0.3
	var from := p-side*1.3
	var safe := 1.0
	# Where the chest fits and where the head does.
	for high: float in [0.95,HEADROOM]:
		var start := Soil.ground(from)+Vector3.UP*high
		ball.transform = Transform3D(Basis.IDENTITY,start)
		ball.motion = Soil.ground(p+side*3.4)+Vector3.UP*high-start
		if not space.intersect_shape(ball,1).is_empty():
			ball.motion = Vector3.ZERO
			return -INF
		safe = minf(safe,space.cast_motion(ball)[0])
	ball.motion = Vector3.ZERO
	return -1.3+4.7*safe

# --- crossings and lights ---------------------------------------------------

# A junction, in the order used by streets.gd.
class Knot:
	var id: int
	var at := Vector2.ZERO
	var axis := Vector2.ZERO
	var lit := false
	var ways: Array = []

var knots := {}
# [kerb, other kerb, loop, index, other loop, index, junction, axis]
var crossings := []
# [kind, x, z, turn, loop, index]
var spots := []
var pins := {}

func junctions() -> void:
	for key: int in arriving:
		var k := Knot.new()
		k.id = knots.size()
		var count := 0
		var widest := 0.0
		for w: Way in arriving[key]+leaving.get(key,[]):
			var into: bool = w.end==key
			var mouth := w.mouth(into)
			k.at += mouth.origin
			count += 1
			if w.chain.half+w.chain.room()/1000>widest:
				widest = w.chain.half+w.chain.room()/1000
				k.axis = mouth.x
			if into and w.busy:
				k.ways.append(w)
		k.at /= count
		knots[key] = k
	# Lights where two real streets meet, not one right after the other.
	var order: Array = knots.values().filter(func(k): return k.ways.size()>=2)
	order.sort_custom(func(a,b): return weight(a)>weight(b))
	var lit: Array[Vector2] = []
	for k: Knot in order:
		var best := [0.0,0.0]
		for w: Way in k.ways:
			var side := axis_of(k,w.mouth(true).x)
			best[side] = maxf(best[side],w.chain.half)
		if minf(best[0],best[1])<3.9 or maxf(best[0],best[1])<4.9:
			continue
		if lit.any(func(p): return p.distance_to(k.at)<58):
			continue
		k.lit = true
		lit.append(k.at)
	notes.lit = lit.size()

static func weight(k: Knot) -> float:
	var sum := 0.0
	for w: Way in k.ways:
		sum += w.chain.half
	return sum

static func axis_of(k: Knot,u: Vector2) -> int:
	return 0 if absf(k.axis.dot(u))>0.7 else 1

func pin() -> void:
	for i in loops.size():
		for k in range(0,loops[i].points.size(),2):
			pins.get_or_add(Vector2i((loops[i].points[k]/6).floor()),PackedInt32Array()).append_array([i,k])

# The loop that passes by a place: (loop, index), or (-1, 0).
func near_loop(p: Vector2,reach: float) -> Vector2i:
	var best := reach
	var found := Vector2i(-1,0)
	var cell := Vector2i((p/6).floor())
	for x in range(-1,2):
		for y in range(-1,2):
			var list: PackedInt32Array = pins.get(cell+Vector2i(x,y),PackedInt32Array())
			for n in range(0,list.size(),2):
				var d := loops[list[n]].points[list[n+1]].distance_to(p)
				if d<best:
					best = d
					found = Vector2i(list[n],list[n+1])
	return found

func stripes() -> void:
	pin()
	var seen := {}
	for c in chains:
		if c.first<0 or c.deck:
			continue
		for tip in 2:
			var key := root(c.ends[tip])
			if not knots.has(key) or places[c.ends[tip]].distance_to(c.points[c.first if tip==0 else c.last])>=REACH:
				continue
			var u := Chain.heading(c.points,c.first if tip==0 else c.last)*(-1 if tip==0 else 1)
			var p: Vector2 = c.points[c.first if tip==0 else c.last]+u*2.0
			var side := Vector2(-u.y,u.x)
			var a := shore(p,side)
			var b := shore(p,-side)
			if a.z<0 or b.z<0:
				continue
			var ka := Vector2(a.x,a.y)
			var kb := Vector2(b.x,b.y)
			# From kerb to kerb of this street, not out over the junction.
			if ka.distance_to(kb)>minf(25,c.half*2+9) or not dry(ka,kb):
				continue
			var cell := Vector2i(((ka+kb)/2/5).round())
			var again := false
			for x in range(-1,2):
				for y in range(-1,2):
					again = again or seen.has(cell+Vector2i(x,y))
			if again:
				continue
			seen[cell] = true
			var k: Knot = knots[key]
			var la := near_loop(ka+side*(WALK-0.4),2.6)
			var lb := near_loop(kb-side*(WALK-0.4),2.6)
			loops[la.x].gates.append(la.y)
			loops[lb.x].gates.append(lb.y)
			# Those who wait there stand by the kerb; the others pass behind them.
			loops[la.x].clutter.append([la.y,-1.2,1.2,0.75])
			loops[lb.x].clutter.append([lb.y,-1.2,1.2,0.75])
			crossings.append([ka,kb,la.x,la.y,lb.x,lb.y,k.id if k.lit else -1,axis_of(k,u)])

# The kerb on one side, where there is a sidewalk and not a mere island.
func shore(p: Vector2,side: Vector2) -> Vector3:
	var t := 0.0
	while t<25:
		t += 0.25
		var at := p+side*t
		if kerb(at)>=0.4:
			var l := near_loop(at+side*(WALK-0.4),2.6)
			if l.x>=0 and loops[l.x].limit[l.y]>0.8:
				return Vector3(at.x,at.y,1)
			t += 1
	return Vector3(0,0,-1)

func dry(a: Vector2,b: Vector2) -> bool:
	if not space:
		return true
	(ball.shape as SphereShape3D).radius = 0.4
	var start := Soil.ground(a)+Vector3.UP
	ball.transform = Transform3D(Basis.IDENTITY,start)
	ball.motion = Soil.ground(b)+Vector3.UP-start
	var free := space.intersect_shape(ball,1).is_empty() and space.cast_motion(ball)[0]>0.99
	ball.motion = Vector3.ZERO
	return free

# --- what stands on the sidewalk --------------------------------------------

const Kind = preload("traffic_body.gd").Kind
const SIZES = preload("traffic_body.gd").SIZES
# Company for the crowd, beyond the kinds of traffic_body.gd.
enum Scene { TALK = 20, SWEEP, CAT, FLOCK }
# What comes along a sidewalk, one after the other, a place every so many metres.
const PLAY := -1
const WORKS := -2
const EVERY := 4
const ROW := [Kind.POLE,Kind.BIN,Kind.TREE,Scene.TALK,Kind.VASE,Kind.CRATES,Kind.TREE,Kind.SIGN,PLAY,Kind.POLE,Kind.BENCH,Scene.TALK,Kind.BIN,
	Kind.TREE,Kind.STALL,Kind.CONE,Scene.TALK,Kind.VASE,Kind.POLE,WORKS,Kind.BIN,Kind.TREE,Scene.TALK,Kind.BOOTH,PLAY,Kind.CRATES]
# Half of the room that each takes, along the sidewalk and across it.
const ROOM := {Kind.POLE:Vector2(0.15,0.15),Kind.TREE:Vector2(0.23,0.23),Kind.CART:Vector2(2.1,1.05),Kind.BARRICADE:Vector2(1.2,0.3),Kind.CONE:Vector2(0.25,0.25),
	Kind.BIN:Vector2(0.28,0.28),Kind.CRATES:Vector2(0.55,0.3),Kind.BENCH:Vector2(0.85,0.3),Kind.SIGN:Vector2(0.1,0.35),Kind.VASE:Vector2(0.4,0.4),
	Kind.BOOTH:Vector2(0.45,0.45),Kind.STALL:Vector2(1.9,0.85),Kind.BAGS:Vector2(0.65,0.5),Scene.TALK:Vector2(1,1),Scene.FLOCK:Vector2(0.9,0.9),Scene.SWEEP:Vector2(0.8,0.55)}

func furnish(random: RandomNumberGenerator) -> void:
	# Posts of the lights first: they have the place they need.
	for k: Knot in knots.values():
		if not k.lit:
			continue
		for w: Way in k.ways:
			var m := w.mouth(true)
			var right := m.y
			var p := m.origin-m.x*0.5
			var t := 0.0
			while t<20 and kerb(p+right*t)<0.5:
				t += 0.25
			var at := p+right*t
			var l := near_loop(at+right*1.4,3)
			if t>=20 or l.x<0:
				continue
			spots.append([Kind.SIGNAL,at.x,at.y,atan2(-m.x.x,-m.x.y),l.x,l.y,k.id*2+axis_of(k,m.x)])
			stand(l,at,Vector2(0.2,0.2))
	for i in loops.size():
		var l := loops[i]
		var count := l.points.size()
		var taken := {}
		var clear := PackedByteArray()
		clear.resize(count)
		clear.fill(1)
		for g in l.gates:
			for d in range(-5,6):
				clear[posmod(g+d,count)] = 0
		for t: Array in l.clutter:
			for d in range(-3,4):
				clear[posmod(t[0]+d,count)] = 0
		for k in count:
			if l.limit[k]<1.6 or l.bend(k)>0.35:
				clear[k] = 0
		# Something every four metres, as on a busy street: lamps and trees keep their
		# rhythm, small things fill the kerb, and people stop in between.
		var turn := random.randi()%ROW.size()
		for k in range(random.randi()%EVERY,count-3,EVERY):
			turn += 1
			var what: int = ROW[turn%ROW.size()]
			if what==PLAY:
				what = [Scene.FLOCK,Scene.CAT,Scene.FLOCK,Scene.SWEEP][random.randi()%4]
			elif what==WORKS:
				what = Kind.CART if random.randf()<0.55 else Kind.BARRICADE
			var half: Vector2 = ROOM.get(what,Vector2.ZERO)
			if not vacant(clear,k,maxi(1,ceili(half.x))) or crammed(l,k,half.x,taken):
				continue
			taken[k] = half.x
			var inward := l.inward(k)
			var out := atan2(inward.x,inward.y)
			var across := atan2(-inward.y,inward.x)
			match what:
				Kind.POLE: put(l,i,k,what,-1.1,across,half)
				Kind.TREE: put(l,i,k,what,0.0,0.0,half)
				Kind.SIGN: put(l,i,k,what,-1.2,across,half)
				Kind.BIN,Kind.VASE: put(l,i,k,what,-1.15,0.0,half)
				Kind.CRATES: put(l,i,k,what,-1.15,out,half)
				Kind.BENCH: put(l,i,k,what,-1.1,out+PI,half)
				Kind.BOOTH: put(l,i,k,what,-0.95,out+PI,half)
				Kind.CART: put(l,i,k,what,0.2,out,half,-0.3)
				Kind.STALL: put(l,i,k,what,-0.6,out,half,-0.55)
				Kind.CONE:
					put(l,i,k,what,-1.0,0.0,half)
					if clear[posmod(k+1,count)]:
						put(l,i,k+1,what,-1.0,0.0,half)
				Kind.BARRICADE:
					put(l,i,k,what,-0.6,out,half)
					for d in [-2,2]:
						if clear[posmod(k+d,count)]:
							put(l,i,k+d,Kind.CONE,-1.0,0.0,Vector2.ZERO)
				Scene.TALK: put(l,i,k,what,-0.65,out,half)
				Scene.CAT: put(l,i,k,what,1.45,out,half)
				Scene.FLOCK: put(l,i,k,what,-0.7,out,half)
				Scene.SWEEP: put(l,i,k,what,-0.8,out,half)

	rubbish()

# Heaps of rubbish bags put out by the kerb, one, two or three together, here and there.
# With numbers of its own, so that nothing else of the city moves.
func rubbish() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 3012
	for i in loops.size():
		var l := loops[i]
		var count := l.points.size()
		if count<16 or random.randf()>0.85:
			continue
		var placed := 0
		for attempt in 60:
			var k := random.randi()%count
			if not free_kerb(l,k):
				continue
			var heaps := random.randi_range(1,3)
			for n in heaps:
				if not free_kerb(l,k+n*2):
					break
				var inward := l.inward(posmod(k+n*2,count))
				put(l,i,k+n*2,Kind.BAGS,-1.05,atan2(inward.x,inward.y)+random.randf_range(-0.3,0.3),ROOM[Kind.BAGS])
			placed += 1
			if placed==2:
				break

# Sidewalk wide enough, away from crossings, and with nothing on it yet.
func free_kerb(l: Loop,k: int) -> bool:
	var count := l.points.size()
	k = posmod(k,count)
	if l.limit[k]<1.6 or l.bend(k)>0.2:
		return false
	for g in l.gates:
		if absi(posmod(k-g+count/2,count)-count/2)<6:
			return false
	for t: Array in l.clutter:
		if absi(posmod(k-t[0]+count/2,count)-count/2)<t[2]+0.8:
			return false
	return true

# Is it too close to what already stands along the sidewalk?
func crammed(l: Loop,k: int,half: float,taken: Dictionary) -> bool:
	var count := l.points.size()
	for d in range(-5,6):
		var other: Variant = taken.get(posmod(k+d,count))
		if other!=null and absi(d)<other+half+0.7:
			return true
	return false

static func vacant(clear: PackedByteArray,k: int,reach: int) -> bool:
	for d in range(-reach,reach+1):
		if clear[posmod(k+d,clear.size())]==0:
			return false
	return true

func put(l: Loop,i: int,k: int,kind: int,offset: float,turn: float,half: Vector2,middle := INF) -> void:
	k = posmod(k,l.points.size())
	var at := l.points[k]+l.inward(k)*offset
	if not roomy(kind,at,turn):
		return
	spots.append([kind,at.x,at.y,turn,i,k,-1])
	if half!=Vector2.ZERO:
		l.clutter.append([k,offset if middle==INF else middle,half.x,half.y])

# Places over the foot of each kind, on its own axes, that have to be free up to its
# height: nothing grows through the deck of a viaduct.
const CROWNS := {Kind.TREE:[Vector2(-1.6,-1.6),Vector2(1.6,-1.6),Vector2(1.6,1.6),Vector2(-1.6,1.6)],
	Kind.POLE:[Vector2(-1.2,0),Vector2(-2.4,0)],Kind.STALL:[Vector2(-0.9,-0.6),Vector2(0.9,-0.6),Vector2(0.9,0.6),Vector2(-0.9,0.6)],Kind.CART:[Vector2(-1.1,-0.9),Vector2(1.1,-0.9),Vector2(1.1,0.8),Vector2(-1.1,0.8)]}

func roomy(kind: int,at: Vector2,turn: float) -> bool:
	if not space or kind>=Scene.TALK:
		return true
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	for part: Vector2 in [Vector2.ZERO]+CROWNS.get(kind,[]):
		var foot := Soil.ground(at+part.rotated(-turn))
		ray.from = foot+Vector3.UP*0.4
		ray.to = foot+Vector3.UP*(SIZES[kind].y+0.5)
		if not space.intersect_ray(ray).is_empty():
			return false
	return true

# How a thing stands: [height of its foot, lean of what is upright along x, along z].
# Posts, booths and trees are upright, in the ground up to the lowest corner. Carts,
# barricades and cones lie on the slope with all of their feet.
func footing(kind: int,at: Vector2,turn: float) -> Array:
	if not space:
		return [NAN,0.0,0.0]
	if kind>=Scene.TALK:
		return [Soil.height(at),0.0,0.0]
	var half := Vector2(SIZES[kind].x,SIZES[kind].z)/2
	var h := []
	for corner: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		h.append(Soil.exact(at+(corner*half).rotated(-turn)))
	if kind in [Kind.POLE,Kind.TREE,Kind.SIGNAL,Kind.SIGN,Kind.BOOTH]:
		# Too steep for something that stands upright: one side of it would be buried.
		if h.max()-h.min()>0.13:
			return [NAN,0.0,0.0]
		return [h.min()-0.015,0.0,0.0]
	# Nor where the ground twists or sinks under it, with a part of it in the air.
	if absf(h[0]-h[1]+h[2]-h[3])/4>0.04 or (h[0]+h[1]+h[2]+h[3])/4-Soil.exact(at)>0.04:
		return [NAN,0.0,0.0]
	var slope := Vector2(h[1]+h[2]-h[0]-h[3],h[2]+h[3]-h[0]-h[1])/4/half
	var lean := -slope.rotated(-turn)
	return [(h[0]+h[1]+h[2]+h[3])/4,lean.x,lean.y]

func stand(at: Vector2i,p: Vector2,half: Vector2) -> void:
	var l := loops[at.x]
	l.clutter.append([at.y,(p-l.points[at.y]).dot(l.inward(at.y)),half.x,half.y])

# The four lanes of each loop bend around everything that stands on it.
func pave() -> void:
	for l in loops:
		var count := l.points.size()
		var near := {}
		for t: Array in l.clutter:
			var reach := ceili(t[2]+1.3)
			for d in range(-reach,reach+1):
				if absf(d)<t[2]+1.3:
					near.get_or_add(posmod(t[0]+d,count),[]).append(t)
		for want: float in PATHS:
			var line := PackedFloat32Array()
			line.resize(count)
			for k in count:
				line[k] = pass_by(l,k,want,near.get(k,[]))
			for turn in 2:
				var soft := line.duplicate()
				for k in count:
					soft[k] = (line[k-1]+line[k]+line[(k+1)%count])/3
				line = soft
			# Smoothing may not push anybody into the corner of a wall.
			for k in count:
				line[k] = minf(line[k],maxf(LOW,minf(l.limit[k],minf(l.limit[k-1],l.limit[(k+1)%count]))-0.15))
				# Around a tight corner the edge comes closer than the line says.
				while line[k]<0 and kerb(l.points[k]+l.inward(k)*line[k])<0.45:
					line[k] += 0.05
			l.paths.append(line)
		if space:
			walk_through(l)

# Walks every lane from end to end. Whatever is still in the way, such as a thin
# wall across the sidewalk, closes it there.
func walk_through(l: Loop) -> void:
	var count := l.points.size()
	(ball.shape as SphereShape3D).radius = 0.18
	var closed := {}
	for line: PackedFloat32Array in l.paths:
		var before := Soil.ground(l.points[-1]+l.inward(count-1)*line[-1])
		for k in count:
			var here := Soil.ground(l.points[k]+l.inward(k)*line[k])
			if l.limit[k]>=-0.9 or l.limit[k-1]>=-0.9:
				var at := Vector2(here.x,here.z)
				var blocked := not Soil.firm(at) or absf(Soil.exact(at)-here.y)>0.09
				for high: float in [0.95,HEADROOM]:
					ball.transform.origin = before+Vector3.UP*high
					ball.motion = here-before
					blocked = blocked or space.cast_motion(ball)[0]<1
					# What it is already inside of does not stop a motion.
					ball.transform.origin = here+Vector3.UP*high
					ball.motion = Vector3.ZERO
					blocked = blocked or not space.intersect_shape(ball,1).is_empty()
				if blocked:
					closed[k] = true
					closed[posmod(k-1,count)] = true
			before = here
	ball.motion = Vector3.ZERO
	notes.closed = notes.get("closed",0)+closed.size()
	for k: int in closed:
		l.limit[k] = -INF
		# And so is what is left between two walls, maybe the inside of a building.
		for d in range(2,14):
			if closed.has((k+d)%count):
				for e in d:
					l.limit[(k+e)%count] = -INF
				break
	# A few metres left open between two closed places lead nowhere.
	for k in count:
		if l.limit[k-1]>=-0.9 or l.limit[k]<-0.9:
			continue
		var size := 1
		while size<8 and l.limit[(k+size)%count]>=-0.9:
			size += 1
		if size<8 and not range(size).any(func(e): return l.gates.has((k+e)%count)):
			for e in size:
				l.limit[(k+e)%count] = -INF

func pass_by(l: Loop,k: int,want: float,things: Array) -> float:
	var top := minf(HIGH,l.limit[k]-0.15)
	if things.is_empty():
		return clampf(want,LOW,maxf(LOW,top))
	var best := INF
	var answer := want
	for n in 34:
		var offset := LOW+n*0.1
		if offset>top:
			break
		var hit := false
		for t: Array in things:
			if absf(offset-t[1])<t[3]+0.36:
				hit = true
				break
		if not hit and absf(offset-want)<best:
			best = absf(offset-want)
			answer = offset
	return answer

# --- the result -------------------------------------------------------------

func work(nodes: Array,edges: Array) -> Dictionary:
	gather(nodes,edges)
	if lines.is_empty():
		return {}
	directions()
	join()
	strips()
	divide()
	bundle()
	kerbs()
	network()
	blocks()
	junctions()
	stripes()
	var random := RandomNumberGenerator.new()
	random.seed = SEED
	furnish(random)
	pave()
	return pack()

func pack() -> Dictionary:
	var out := {low=low,wide=wide,titles=PackedStringArray(),points=PackedVector2Array(),ways=[],knots=PackedVector2Array(),
		loops=PackedInt32Array(),walk=PackedVector2Array(),paths=[],crossings=[],spots=spots}
	var near := PackedByteArray()
	near.resize(field.size())
	for i in field.size():
		near[i] = clampi(roundi((field[i]+8)*17),0,255)
	out.kerbs = near
	var lit := {}
	for k: Knot in knots.values():
		out.knots.append(k.at)
		if k.lit:
			# Neighbours do not change all together.
			lit[k.id] = (lit.size()*3)%4
	var title := {}
	var number := {}
	for w in ways:
		if w.busy:
			number[w.id] = number.size()
	var twins := {}
	for w in ways:
		if w.busy:
			twins.get_or_add(w.chain.id,[]).append(w.id)
	for w in ways:
		if not w.busy:
			continue
		var c := w.chain
		if not title.has(c.title):
			title[c.title] = out.titles.size()
			out.titles.append(c.title)
		var line := c.points.slice(c.first,c.last+1)
		if w.back:
			line.reverse()
		out.points.append_array(line)
		var left := -c.half
		var right := c.half
		if c.single or c.deck:
			left = -INF
			right = INF
			for i in range(c.first,c.last+1):
				left = maxf(left,c.left[i])
				right = minf(right,c.right[i])
		var heights := PackedFloat32Array()
		if c.deck:
			for p in line:
				heights.append(rise(true,c.title,p))
		var next := PackedInt32Array()
		for id in w.next:
			if ways[id].busy:
				next.append(number[id])
		var end: Knot = knots[w.end]
		var light: int = lit[end.id]*2+axis_of(end,w.mouth(true).x) if end.lit else -1
		var other := -1
		for id: int in twins[c.id]:
			if id!=w.id:
				other = number[id]
		out.ways.append([title[c.title],line.size(),c.step,w.lanes,left,right,c.half,knots[w.start].id if knots.has(w.start) else -1,end.id,light,other,next,
			heights,c.cars,c.pace])
	for i in 4:
		out.paths.append(PackedByteArray())
	for l in loops:
		out.loops.append(l.points.size())
		out.walk.append_array(l.points)
		for i in 4:
			var path := PackedByteArray()
			path.resize(l.points.size())
			for k in path.size():
				path[k] = 0 if l.limit[k]<-0.9 else clampi(roundi((l.paths[i][k]+3.2)*40),1,255)
			out.paths[i].append_array(path)
	for c: Array in crossings:
		out.crossings.append([c[0],c[1],c[2],c[3],c[4],c[5],lit[c[6]]*2+c[7] if c[6]>=0 else -1])
	for s: Array in spots:
		if s[0]==Kind.SIGNAL:
			s[6] = lit[s[6]/2]*2+s[6]%2
		s.append_array(footing(s[0],Vector2(s[1],s[2]),s[3]))
	if space:
		out.spots = spots.filter(func(s): return s[0]==Kind.SIGNAL or not is_nan(s[-3]))
	return out
