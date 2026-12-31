extends RefCounted
# Streets, junctions, sidewalks and blocks as one single mesh. The city seen from
# above is cut into pieces that share their edges: stretches of asphalt, junctions,
# kerbs, sidewalks and what is inside the blocks. Every corner is used by all the
# pieces around it and takes its height from the same surface (relief.gd), so there
# is nothing on top of anything else, no gap and no step. What is seen is what the
# wheels touch: collision is made from the same triangles, without the painted line.
const Relief = preload("relief.gd")
const Network = preload("network.gd")
const Planner = preload("planner.gd")
const Plan = preload("../city_plan.gd")
const Tiling = preload("tiling.gd")
const Atlas = preload("atlas.gd")
const STATION := 6.0
# Kerb: a step that is seen, and a slope that a wheel still climbs: 0.15 in 0.35 is 23 degrees.
const KERB := 0.15
const BEVEL := 0.35
const LINE := 0.12
const WALL := 0.4
const PARAPET := 1.15
const ROOM := 6.5
const SLAB := 0.8
const TIE := 18.0
const GRID := 15.0
# From the end of a junction to the middle of a zebra crossing.
const ZEBRA := 2.5

const ASPHALT := Color("2f3a4a")
const AVENUE := Color("222b38")
const PAULISTA := Color("3d495a")
const MARK := Color("fff5db")
const KERBSTONE := Color("e3dccb")
const WALK := Color("c1baad")
const LAND := Color("84b28a")
const YARD := Color("a9ab9d")
const CONCRETE := Color("9ca5b3")
const LINING := Color("657381")
const TUNNEL := Color("3b4657")
const SOFFIT := Color("414f62")
const BAND := Color("f6bf49")

var net: Network
var problems: Array[String] = []
# Every triangle of the ground, for the checks. Ramps, decks and walls are not in it.
var flat := PackedVector3Array()
# Triangles by sector: positions, normals, colours and UVs, in metres.
var pieces := {}
# Edge id to its stretch of road: see lane().
var tracks := {}
# "node:edge" to how far from the node the junction ends.
var mouths := {}
# "node:edge" to the four points where the street begins, shared by both sides.
var sills := {}
# "node:edge" to the kerb from this leg to the next one, clockwise.
var corners := {}
# Node to its legs, clockwise on the plan.
var legs := {}
# What the volumes on the blocks have to stay away from: viaducts and open cuts,
# and tunnels that pass below.
var taken: Array[PackedVector2Array] = []
var under: Array[PackedVector2Array] = []
# Blocks that are squares or parks.
var green := {}
var on_ground := true
var stats := {"junctions":0,"stretches":0,"triangles":0}

func _init(network: Network) -> void:
	net = network
	Relief.use(net)

# Paint is seen, not felt: cars that ran along the line in the middle, over triangles
# as narrow as the line, were stopped dead by the physics now and then. The two sides
# of the line are one point for the collision. From one of the two to that point.
var joined := {}

func join(a: Vector3,b: Vector3) -> void:
	joined[a] = (a+b)/2
	joined[b] = joined[a]

func solid(faces: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(0,faces.size(),3):
		var a: Vector3 = joined.get(faces[i],faces[i])
		var b: Vector3 = joined.get(faces[i+1],faces[i+1])
		var c: Vector3 = joined.get(faces[i+2],faces[i+2])
		if a!=b and b!=c and c!=a:
			out.append_array([a,b,c])
	return out

func build() -> void:
	chains()
	for n in net.nodes:
		if n.level==0:
			junction(n)
	for id: int in tracks:
		if tracks[id].solo:
			stretch(id)
		else:
			structure(id)
	faces()

# --- pieces -----------------------------------------------------------------

func corner(p: Vector2,rise := 0.0) -> Vector3:
	return Vector3(p.x,Relief.height(p.x,p.y)+rise,p.y)

# A triangle that is seen, and touched, from the side that `out` points to.
func face(a: Vector3,b: Vector3,c: Vector3,colour: Color,out: Vector3,flat_shade := true) -> void:
	var cross := (c-a).cross(b-a)
	if cross.length_squared()<1e-9:
		return
	if cross.dot(out)<0:
		var t := b
		b = c
		c = t
	var middle := (a+b+c)/3
	var key := Plan.sector(middle)
	if not pieces.has(key):
		pieces[key] = [PackedVector3Array(),PackedVector3Array(),PackedColorArray(),PackedVector2Array()]
	var piece: Array = pieces[key]
	if not flat_shade and on_ground:
		flat.append_array([a,b,c])
	for p: Vector3 in [a,b,c]:
		piece[0].append(p)
		piece[1].append(out.normalized() if flat_shade else Relief.normal(p.x,p.z))
		piece[2].append(colour)
		piece[3].append(Vector2(p.x,p.z) if absf(out.y)>0.5 else Vector2(p.x+p.z,p.y))
	stats.triangles += 1

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,colour: Color,out: Vector3,flat_shade := true) -> void:
	face(a,b,c,colour,out,flat_shade)
	face(a,c,d,colour,out,flat_shade)

# Between two lines with as many points in each.
func strip(a: PackedVector3Array,b: PackedVector3Array,colour: Color) -> void:
	for i in a.size()-1:
		# The shorter diagonal folds less.
		if a[i].distance_squared_to(b[i+1])<a[i+1].distance_squared_to(b[i]):
			face(a[i],b[i],b[i+1],colour,Vector3.UP,false)
			face(a[i],b[i+1],a[i+1],colour,Vector3.UP,false)
		else:
			face(a[i],b[i],a[i+1],colour,Vector3.UP,false)
			face(b[i],b[i+1],a[i+1],colour,Vector3.UP,false)

static func colour_of(e: Dictionary) -> Color:
	if e.name=="Avenida Paulista":
		return PAULISTA
	return AVENUE if e.width>=12 else ASPHALT

# --- the middle of each road ------------------------------------------------

func chains() -> void:
	for e in net.edges:
		if e.structure=="solo":
			track(e.id,[e])
	for e in net.edges:
		if e.structure in ["tunel","viaduto"]:
			var before: Dictionary = net.edges[Array(net.nodes[e.from].edges).filter(func(i): return i!=e.id)[0]]
			var after: Dictionary = net.edges[Array(net.nodes[e.to].edges).filter(func(i): return i!=e.id)[0]]
			track(e.id,[before,e,after])

func track(id: int,parts: Array) -> void:
	var line := PackedVector2Array()
	var heights := PackedFloat32Array()
	var along := PackedFloat32Array()
	var marks := []
	for e: Dictionary in parts:
		for p: Vector3 in e.path:
			var q := Vector2(p.x,p.z)
			if not line.is_empty() and line[-1].distance_to(q)<0.02:
				continue
			along.append(0.0 if line.is_empty() else along[-1]+line[-1].distance_to(q))
			line.append(q)
			heights.append(p.y)
		marks.append(along[-1])
	var first: Dictionary = parts[0]
	var solo := parts.size()==1
	tracks[id] = {"line":line,"along":along,"heights":heights,"whole":along[-1],"from":first.from,"to":parts[-1].to,"solo":solo,
		"half":first.width/2+(0.0 if solo else WALL),"walk":first.walk if solo else 2.0,"edge":parts[parts.size()/2],"open":[0.0,0.0] if solo else [marks[0],marks[2]-marks[1]]}
	for end in 2:
		var n: int = first.from if end==0 else parts[-1].to
		if not legs.has(n):
			legs[n] = []
		legs[n].append({"track":id,"end":end})

# Middle of the road, direction and height at a distance from one of its ends.
func lane(t: Dictionary,d: float) -> Array:
	var i := clampi(t.along.bsearch(d)-1,0,t.line.size()-2)
	var f := clampf((d-t.along[i])/(t.along[i+1]-t.along[i]),0,1)
	var a := direction(t,i)
	var b := direction(t,i+1)
	return [t.line[i].lerp(t.line[i+1],f),a.lerp(b,f).normalized(),lerpf(t.heights[i],t.heights[i+1],f)]

func direction(t: Dictionary,i: int) -> Vector2:
	var line: PackedVector2Array = t.line
	return ((line[mini(i+1,line.size()-1)]-line[i]).normalized()+(line[i]-line[maxi(i-1,0)]).normalized()).normalized()

# The same, seen from the node: distance from it, direction away from it.
func leg(l: Dictionary,d: float) -> Array:
	var t: Dictionary = tracks[l.track]
	var out := lane(t,d if l.end==0 else t.whole-d)
	if l.end==1:
		out[1] = -out[1]
	return out

# --- junctions --------------------------------------------------------------

func junction(n: Dictionary) -> void:
	var here: Array = legs[n.id]
	for l: Dictionary in here:
		l.way = leg(l,3.0)[1]
		l.half = tracks[l.track].half
		l.walk = tracks[l.track].walk
		l.mouth = l.half*0.5+2
	here.sort_custom(func(a,b): return a.way.angle()<b.way.angle())
	# How far each corner reaches along both of its streets.
	var bends := []
	for i in here.size():
		var a: Dictionary = here[i]
		var b: Dictionary = here[(i+1)%here.size()]
		var gap := fposmod(b.way.angle()-a.way.angle(),TAU)
		var inner := minf(gap,TAU-gap)
		if inner>deg_to_rad(152):
			bends.append(null)
			for l: Dictionary in [a,b]:
				l.mouth = maxf(l.mouth,maxf(a.half,b.half)*0.6+4)
			continue
		var pa: Vector2 = n.at+a.way.orthogonal()*-a.half
		var pb: Vector2 = n.at+b.way.orthogonal()*b.half
		var cross: Vector2 = Geometry2D.line_intersects_line(pa,a.way,pb,b.way)
		var narrow: float = maxf(a.walk,b.walk)+1.2
		var r := maxf(narrow,lerpf(4.5,9.0,clampf((inner-0.8)/0.9,0,1)))
		var cut := r/tan(inner/2)
		bends.append([cross,r,cut])
		a.mouth = maxf(a.mouth,(cross-n.at).dot(a.way)+cut+0.6)
		b.mouth = maxf(b.mouth,(cross-n.at).dot(b.way)+cut+0.6)
	for l: Dictionary in here:
		# The mesh has an edge right across the street where its slope breaks.
		for b in net.brows:
			if b.node==n.id and b.way.dot(l.way)>0.95:
				if l.mouth>Atlas.BROW:
					problems.append("junction %d at %s is %.1f m deep, past the break of %s" % [n.id,n.at.round(),l.mouth,b.street])
				l.mouth = Atlas.BROW
		mouths["%d:%d:%d" % [n.id,l.track,l.end]] = l.mouth
		if l.mouth>tracks[l.track].whole*0.5-1:
			problems.append("junction %d at %s is %.0f m deep into %s, which is %.0f m long" % [n.id,n.at.round(),l.mouth,tracks[l.track].edge.name,tracks[l.track].whole])
	var rim := PackedVector2Array()
	n.arms = []
	for i in here.size():
		var a: Dictionary = here[i]
		var b: Dictionary = here[(i+1)%here.size()]
		var out := leg(a,a.mouth)
		var sill := PackedVector2Array()
		for side: float in [-a.half,-LINE,LINE,a.half]:
			sill.append(out[0]-out[1].orthogonal()*side)
		sills["%d:%d:%d" % [n.id,a.track,a.end]] = sill
		n.arms.append(arm(a,sill))
		for f: float in [0.36,0.7,1.0]:
			join(corner(n.at.lerp(sill[1],f)),corner(n.at.lerp(sill[2],f)))
		rim.append_array(sill)
		var from: Vector2 = rim[-1]
		var next := leg(b,b.mouth)
		var to: Vector2 = next[0]-next[1].orthogonal()*-b.half
		var line := PackedVector2Array([from])
		if bends[i]==null:
			# Hardly a corner: a smooth line from one kerb to the other.
			var pull := from.distance_to(to)/3
			var steps := maxi(2,ceili(from.distance_to(to)/5))
			for k in range(1,steps):
				line.append(from.bezier_interpolate(from-out[1]*pull,to-next[1]*pull,to,float(k)/steps))
		else:
			var cross: Vector2 = bends[i][0]
			var r: float = bends[i][1]
			var cut: float = bends[i][2]
			var one: Vector2 = cross+a.way*cut
			var two: Vector2 = cross+b.way*cut
			var middle: Vector2 = cross+(a.way+b.way).normalized()*Vector2(r,cut).length()
			var arm := one-middle
			var swing := arm.angle_to(two-middle)
			var steps := maxi(3,ceili(absf(swing)*r/2.2))
			for k in steps+1:
				var p := middle+arm.rotated(swing*k/steps)
				if p.distance_to(line[-1])>0.3 and p.distance_to(to)>0.3:
					line.append(p)
		line.append(to)
		corners["%d:%d:%d" % [n.id,a.track,a.end]] = line
		var wedge := line.duplicate()
		wedge.append(n.at)
		net.spaces.append(wedge)
		for k in range(1,line.size()-1):
			rim.append(line[k])
	# From the middle outwards, with rings in between: junctions are not flat.
	var wide := 0.0
	for l: Dictionary in here:
		wide = maxf(wide,l.half*2)
	var colour := AVENUE if wide>=12 else ASPHALT
	var top := corner(n.at)
	for i in rim.size():
		var p := rim[i]
		var q := rim[(i+1)%rim.size()]
		if (p-n.at).cross(q-n.at)<=0.001:
			problems.append("junction %d at %s folds over itself near %s" % [n.id,n.at.round(),p.round()])
		var a := corner(n.at.lerp(p,0.36))
		var b := corner(n.at.lerp(q,0.36))
		face(top,a,b,colour,Vector3.UP,false)
		var c := corner(n.at.lerp(p,0.7))
		var d := corner(n.at.lerp(q,0.7))
		quad(a,c,d,b,colour,Vector3.UP,false)
		quad(c,corner(p),corner(q),d,colour,Vector3.UP,false)
	stats.junctions += 1

# Where a crossing, its stop line and its light would be, on the street of that leg.
# Only places: nothing stands there because of them.
func arm(l: Dictionary,sill: PackedVector2Array) -> Dictionary:
	# People cross on the level part of a street that breaks off.
	var from: float = l.mouth-(ZEBRA*2 if l.mouth==Atlas.BROW else 0.0)
	var over := leg(l,from+ZEBRA)
	var stop := leg(l,from+ZEBRA*2+1)
	var side: Vector2 = over[1].orthogonal()
	# Cars that come to the junction have their kerb on the side of the first point.
	var near: Vector2 = over[0]+side*l.half
	var far: Vector2 = over[0]-side*l.half
	var post: Vector2 = stop[0]+stop[1].orthogonal()*(l.half+BEVEL+0.4)
	var id: int = tracks[l.track].edge.id if tracks[l.track].solo else ramp(l)
	var e := net.edges[id]
	# On a one-way street they fill the whole width, or never come this way at all.
	var into: bool = not e.oneway or l.end==1
	var line: Vector2 = stop[0]+stop[1].orthogonal()*(0.0 if e.oneway else l.half/2)
	return {"edge":id,"into":into,"mouth":l.mouth,"crossing":[corner(near),corner(far)],
		"stop":corner(line),"signal":corner(post,KERB),"ramp":not tracks[l.track].solo,"kerbs":[sill[0],sill[3]]}

# The open cut or the bank with which a tunnel or a viaduct begins.
func ramp(l: Dictionary) -> int:
	var t: Dictionary = tracks[l.track]
	var n: int = t.from if l.end==0 else t.to
	for i: int in net.nodes[n].edges:
		if net.edges[i].name==t.edge.name and net.edges[i].structure in ["corte","aterro"]:
			return i
	return -1

# --- stretches of street ----------------------------------------------------

# Distances of the cross sections, from mouth to mouth.
func stations(t: Dictionary,id: int) -> PackedFloat32Array:
	var from: float = mouths["%d:%d:0" % [t.from,id]]
	var to: float = t.whole-mouths["%d:%d:1" % [t.to,id]]
	var out := PackedFloat32Array([from])
	var stops := [t.open[0],t.whole-t.open[1],to] if not t.solo else [to]
	for stop: float in stops:
		var a := out[-1]
		var steps := maxi(1,ceili((stop-a)/STATION-0.02))
		for k in range(1,steps+1):
			out.append(lerpf(a,stop,float(k)/steps))
	return out

# The four points of a cross section, from the left kerb to the right one.
func section(t: Dictionary,id: int,at: PackedFloat32Array,i: int) -> PackedVector2Array:
	if i==at.size()-1:
		return sills["%d:%d:1" % [t.to,id]]
	if i==0:
		var out: PackedVector2Array = sills["%d:%d:0" % [t.from,id]].duplicate()
		out.reverse()
		return out
	var here := lane(t,at[i])
	var points := PackedVector2Array()
	for side: float in [-t.half,-LINE,LINE,t.half]:
		points.append(here[0]+here[1].orthogonal()*side)
	return points

func stretch(id: int) -> void:
	var t: Dictionary = tracks[id]
	var colour := colour_of(t.edge)
	var at := stations(t,id)
	var rows := [PackedVector3Array(),PackedVector3Array(),PackedVector3Array(),PackedVector3Array()]
	t.sides = [PackedVector2Array(),PackedVector2Array()]
	for i in at.size():
		var here := section(t,id,at,i)
		for k in 4:
			rows[k].append(corner(here[k]))
		join(rows[1][i],rows[2][i])
		t.sides[0].append(here[0])
		t.sides[1].append(here[3])
	strip(rows[0],rows[1],colour)
	strip(rows[2],rows[3],colour)
	for i in at.size()-1:
		var painted: bool = t.edge.width>=9 or i%2==0
		strip(rows[1].slice(i,i+2),rows[2].slice(i,i+2),MARK if painted and not t.edge.oneway else colour)
	stats.stretches += 1

# --- tunnels and viaducts ---------------------------------------------------

func structure(id: int) -> void:
	var t: Dictionary = tracks[id]
	var tunnel: bool = t.edge.level<0
	var at := stations(t,id)
	var rows := [PackedVector3Array(),PackedVector3Array(),PackedVector3Array(),PackedVector3Array()]
	var ground := [PackedVector2Array(),PackedVector2Array()]
	var from := at[0]
	var to := at[-1]
	var first := 0
	var last := 0
	for i in at.size():
		var d := at[i]
		if absf(d-t.open[0])<0.01:
			first = i
		if absf(d-(t.whole-t.open[1]))<0.01:
			last = i
		var here := lane(t,d)
		var points := section(t,id,at,i)
		# Out of the junction it keeps the lean of the ground, then it is level.
		var own := smoothstep(0,TIE,minf(d-from,to-d))
		var middle: Vector2 = here[0]
		var mouth := lane(t,from if d-from<to-d else to)
		var rest: float = Relief.height(mouth[0].x,mouth[0].y)-mouth[2]
		for k in 4:
			var p := points[k]
			var lean := Relief.height(p.x,p.y)-Relief.height(middle.x,middle.y)
			rows[k].append(Vector3(p.x,here[2]+(lean+rest)*(1-own),p.y))
		join(rows[1][i],rows[2][i])
		ground[0].append(points[0])
		ground[1].append(points[3])
	t.sides = ground
	t.cut = [first,last]
	t.floor = rows
	var road := TUNNEL if tunnel else AVENUE
	on_ground = false
	strip(rows[0],rows[1],road)
	strip(rows[2],rows[3],road)
	strip(rows[1],rows[2],MARK)
	on_ground = true
	for side in 2:
		var edge: PackedVector3Array = rows[side*3]
		var inner := PackedVector3Array()
		for i in edge.size():
			inner.append(edge[i].lerp(rows[2-side][i],WALL/(t.half-LINE)))
		for i in edge.size()-1:
			var out := (edge[i]-inner[i]+edge[i+1]-inner[i+1])
			out = Vector3(out.x,0,out.z).normalized()
			var covered: bool = i>=first and i<last
			if tunnel and covered:
				quad(inner[i]+Vector3.DOWN*0.2,inner[i+1]+Vector3.DOWN*0.2,inner[i+1]+Vector3.UP*ROOM,inner[i]+Vector3.UP*ROOM,LINING,-out)
				quad(inner[i]+Vector3.UP*1.1-out*0.02,inner[i+1]+Vector3.UP*1.1-out*0.02,inner[i+1]+Vector3.UP*1.4-out*0.02,inner[i]+Vector3.UP*1.4-out*0.02,BAND,-out)
				continue
			# A wall on each side: it holds the earth back and keeps cars on the road.
			var g0 := Relief.height(edge[i].x,edge[i].z)
			var g1 := Relief.height(edge[i+1].x,edge[i+1].z)
			var top0 := maxf(g0,edge[i].y)+PARAPET
			var top1 := maxf(g1,edge[i+1].y)+PARAPET
			var a := Vector3(inner[i].x,top0,inner[i].z)
			var b := Vector3(inner[i+1].x,top1,inner[i+1].z)
			var c := Vector3(edge[i+1].x,top1,edge[i+1].z)
			var d := Vector3(edge[i].x,top0,edge[i].z)
			quad(inner[i]+Vector3.DOWN*0.2,inner[i+1]+Vector3.DOWN*0.2,b,a,CONCRETE,-out)
			quad(a,b,c,d,KERBSTONE,Vector3.UP)
			var low0 := minf(g0,edge[i].y)-0.3
			var low1 := minf(g1,edge[i+1].y)-0.3
			if not tunnel and covered:
				low0 = edge[i].y-SLAB
				low1 = edge[i+1].y-SLAB
			quad(Vector3(edge[i].x,low0,edge[i].z),Vector3(edge[i+1].x,low1,edge[i+1].z),c,d,CONCRETE,out)
		# Where the wall begins, beside the junction.
		for i: int in [0,edge.size()-1]:
			var next := edge[1] if i==0 else edge[-2]
			var out := edge[i]-next
			var high := maxf(Relief.height(edge[i].x,edge[i].z),edge[i].y)+PARAPET
			quad(edge[i]+Vector3.DOWN*0.3,inner[i]+Vector3.DOWN*0.3,Vector3(inner[i].x,high,inner[i].z),Vector3(edge[i].x,high,edge[i].z),BAND,Vector3(out.x,0,out.z))
	for i in range(first,last):
		var a: Vector3 = rows[0][i]
		var b: Vector3 = rows[0][i+1]
		var c: Vector3 = rows[3][i+1]
		var d: Vector3 = rows[3][i]
		var shift := Vector3.UP*ROOM if tunnel else Vector3.DOWN*SLAB
		quad(a+shift,b+shift,c+shift,d+shift,SOFFIT,Vector3.DOWN)
	for i: int in [first,last]:
		portal(rows[0][i],rows[3][i],tunnel,rows[0][i]-rows[0][i-1 if i==first else i+1])
	if tunnel:
		for i in [first,last]:
			var a := Vector2(rows[0][i].x,rows[0][i].z)
			var b := Vector2(rows[3][i].x,rows[3][i].z)
			if minf(Relief.height(a.x,a.y),Relief.height(b.x,b.y))-maxf(rows[0][i].y,rows[3][i].y)<ROOM+0.4:
				problems.append("%s: the ground is only %.1f m above the road at the portal %s" % [t.edge.name,minf(Relief.height(a.x,a.y),Relief.height(b.x,b.y))-rows[0][i].y,a.round()])
	else:
		piers(t,rows,first,last)
	for part in [[0,first,true],[first,last,not tunnel],[last,at.size()-1,true]]:
		var keep: PackedVector2Array = ground[0].slice(part[0],part[1]+1)
		var back: PackedVector2Array = ground[1].slice(part[0],part[1]+1)
		back.reverse()
		keep.append_array(back)
		(taken if part[2] else under).append(keep)
	net.spaces.append(taken[-1])
	net.spaces.append(taken[-2 if tunnel else -3])

# Wall across the end of the ground above a tunnel, or below a deck.
func portal(a: Vector3,b: Vector3,tunnel: bool,into: Vector3) -> void:
	var out := -Vector3(into.x,0,into.z).normalized() if tunnel else Vector3(into.x,0,into.z).normalized()
	var steps := 4
	for k in steps:
		var p := a.lerp(b,float(k)/steps)
		var q := a.lerp(b,float(k+1)/steps)
		var g := Relief.height(p.x,p.z)
		var h := Relief.height(q.x,q.z)
		if tunnel:
			var high := Vector3(p.x,g+PARAPET,p.z)
			var next := Vector3(q.x,h+PARAPET,q.z)
			var back := -out*WALL
			quad(p+Vector3.UP*ROOM,q+Vector3.UP*ROOM,next,high,CONCRETE,out)
			quad(p+Vector3.UP*ROOM+out*0.02,q+Vector3.UP*ROOM+out*0.02,q+Vector3.UP*(ROOM+0.5)+out*0.02,p+Vector3.UP*(ROOM+0.5)+out*0.02,BAND,out)
			quad(high,next,next+back,high+back,KERBSTONE,Vector3.UP)
			quad(Vector3(p.x,g-0.3,p.z)+back,Vector3(q.x,h-0.3,q.z)+back,next+back,high+back,CONCRETE,-out)
		else:
			quad(Vector3(p.x,g-0.3,p.z),Vector3(q.x,h-0.3,q.z),q+Vector3.DOWN*SLAB,p+Vector3.DOWN*SLAB,CONCRETE,out)

func piers(t: Dictionary,rows: Array,first: int,last: int) -> void:
	# In pairs, where there is neither a street nor another road underneath.
	var since := 0.0
	for i in range(first+1,last):
		since += rows[1][i].distance_to(rows[1][i-1])
		if since<20:
			continue
		var middle: Vector3 = (rows[0][i]+rows[3][i])/2
		if on_road(Vector2(middle.x,middle.z),t.half+2.5):
			continue
		since = 0
		for side: int in [0,3]:
			var p: Vector3 = middle.lerp(rows[side][i],0.62)
			var along: Vector3 = rows[side][i+1]-rows[side][i]
			along = Vector3(along.x,0,along.z).normalized()*0.7
			var across := Vector3(-along.z,0,along.x)
			var foot := Relief.height(p.x,p.z)-0.5
			# Into the slab, which slopes over it.
			var head := p.y-SLAB+0.2
			var ring := [p-along-across,p+along-across,p+along+across,p-along+across]
			for k in 4:
				var a: Vector3 = ring[k]
				var b: Vector3 = ring[(k+1)%4]
				quad(Vector3(a.x,foot,a.z),Vector3(b.x,foot,b.z),Vector3(b.x,head,b.z),Vector3(a.x,head,a.z),CONCRETE,(a+b)/2-p)

# Is there a street, or an open cut, this close?
func on_road(p: Vector2,margin: float) -> bool:
	for e in net.edges:
		if e.structure not in ["solo","corte"]:
			continue
		var line := Planner.flat(e)
		for i in line.size()-1:
			if Geometry2D.get_closest_point_to_segment(p,line[i],line[i+1]).distance_to(p)<e.width/2+margin:
				return true
	return false

# --- blocks -----------------------------------------------------------------

func order(n: int,id: int,end: int) -> int:
	for i in legs[n].size():
		if legs[n][i].track==id and legs[n][i].end==end:
			return i
	return -1

# Walks around every area between the streets, with the area on the left hand.
func faces() -> void:
	var done := {}
	for start: String in corners:
		if done.has(start):
			continue
		var kerb := PackedVector2Array()
		var walk := PackedFloat32Array()
		var names := {}
		var key := start
		while not done.has(key):
			done[key] = true
			var parts := key.split(":")
			var n := int(parts[0])
			var i := order(n,int(parts[1]),int(parts[2]))
			var a: Dictionary = legs[n][i]
			var b: Dictionary = legs[n][(i+1)%legs[n].size()]
			var turn: PackedVector2Array = corners[key]
			for k in turn.size()-1:
				kerb.append(turn[k])
				walk.append(lerpf(a.walk,b.walk,smoothstep(0,1,float(k)/(turn.size()-1))))
			var t: Dictionary = tracks[b.track]
			names[t.edge.name] = true
			# Out along the next street, on the side of this block.
			var side: PackedVector2Array = t.sides[1 if b.end==0 else 0].duplicate()
			var to: int = t.to if b.end==0 else t.from
			if b.end==1:
				side.reverse()
			if t.solo:
				for k in side.size()-1:
					kerb.append(side[k])
					walk.append(b.walk)
				key = "%d:%d:%d" % [to,b.track,1-b.end]
				continue
			# A ramp ends inside the block: go around it.
			var back: PackedVector2Array = t.sides[0 if b.end==0 else 1].duplicate()
			var size: int = side.size()
			var reach: int = t.cut[0] if b.end==0 else size-1-t.cut[1]
			if b.end==1:
				back.reverse()
			for k in reach+1:
				kerb.append(side[k])
				walk.append(b.walk)
			for k in range(1,4):
				kerb.append(side[reach].lerp(back[reach],k/4.0))
				walk.append(b.walk)
			for k in range(reach,0,-1):
				kerb.append(back[k])
				walk.append(b.walk)
			key = "%d:%d:%d" % [n,b.track,b.end]
		block(kerb,walk,names.keys())

static func area(line: PackedVector2Array) -> float:
	var sum := 0.0
	for i in line.size():
		sum += line[i].cross(line[(i+1)%line.size()])
	return sum/2

# Moves a closed line towards the inside of the block.
static func inset(line: PackedVector2Array,by: PackedFloat32Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var size := line.size()
	for i in size:
		var a := (line[i]-line[i-1]).normalized().orthogonal()
		var b := (line[(i+1)%size]-line[i]).normalized().orthogonal()
		out.append(line[i]+(a+b)/maxf(1+a.dot(b),0.4)*by[i])
	return out

func block(kerb: PackedVector2Array,walk: PackedFloat32Array,names: Array) -> void:
	var bevel := PackedFloat32Array()
	bevel.resize(kerb.size())
	bevel.fill(BEVEL)
	var outside := area(kerb)>0
	var edge := inset(kerb,bevel)
	var inner := inset(kerb,walk)
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	var back := PackedVector3Array()
	for i in kerb.size()+1:
		var k := i%kerb.size()
		low.append(corner(kerb[k]))
		high.append(corner(edge[k],KERB))
		back.append(corner(inner[k],KERB))
		if i>0 and (inner[k]-inner[i-1]).dot(kerb[k]-kerb[i-1])<=0:
			problems.append("the sidewalk of %s folds over itself at %s" % [names,kerb[k].round()])
	strip(low,high,KERBSTONE)
	strip(high,back,WALK)
	net.blocks.append({"outside":outside,"names":names,"kerb":kerb,"outline":inner,"kind":"","area":absf(area(inner))})
	if outside:
		return
	for place: Array in Plan.PLACES:
		if place[1]=="park" and place[4]*place[5]>net.blocks[-1].area*0.2 and Geometry2D.is_point_in_polygon(Vector2(place[2],place[3]),inner):
			green[net.blocks.size()-1] = true
			net.blocks[-1].kind = "parque"
	fill(net.blocks.size()-1,inner,names)

# Ground inside a block. Its corners are those of the sidewalk, plus a loose grid.
func fill(id: int,outline: PackedVector2Array,names: Array) -> void:
	var points := outline.duplicate()
	var box := Rect2(outline[0],Vector2.ZERO)
	for p in outline:
		box = box.expand(p)
	var x := ceilf(box.position.x/GRID)*GRID
	while x<box.end.x:
		var y := ceilf(box.position.y/GRID)*GRID
		while y<box.end.y:
			var p := Vector2(x,y)
			if Geometry2D.is_point_in_polygon(p,outline) and clearance(p,outline)>6:
				points.append(p)
			y += GRID
		x += GRID
	var shape := Tiling.new(points,outline.size())
	var sum := 0.0
	var used := {}
	for t: PackedInt32Array in shape.triangles:
		if t.is_empty():
			continue
		var p := points[t[0]]
		var q := points[t[1]]
		var r := points[t[2]]
		sum += absf((q-p).cross(r-p))/2
		for k in 3:
			used[Vector2i(t[k],t[(k+1)%3])] = true
		face(corner(p,KERB),corner(q,KERB),corner(r,KERB),LAND if green.has(id) else YARD,Vector3.UP,false)
	var missing := 0
	for i in outline.size():
		var j := (i+1)%outline.size()
		missing += int(not used.has(Vector2i(i,j)) and not used.has(Vector2i(j,i)))
	if missing>0 or absf(sum-absf(area(outline)))>0.5:
		problems.append("block %d of %s: %d edges missing, %.1f m2 off" % [id,names,missing,sum-absf(area(outline))])

static func clearance(p: Vector2,line: PackedVector2Array) -> float:
	var least := INF
	for i in line.size():
		least = minf(least,Geometry2D.get_closest_point_to_segment(p,line[i],line[(i+1)%line.size()]).distance_to(p))
	return least

# Lines where the ground ends: around the ramps and along the last buildings.
func edges() -> Array:
	var out := []
	for id: int in tracks:
		var t: Dictionary = tracks[id]
		if t.solo:
			continue
		for part: Array in [[0,t.cut[0]],[t.cut[1],t.sides[0].size()-1]]:
			var line := PackedVector2Array()
			for side in 2:
				line.append_array(t.sides[side].slice(part[0],part[1]+1))
			for k: int in part:
				for f in [0.25,0.5,0.75]:
					line.append(t.sides[0][k].lerp(t.sides[1][k],f))
				for row in [1,2]:
					line.append(Vector2(t.floor[row][k].x,t.floor[row][k].z))
				var middle: Vector3 = (t.floor[1][k]+t.floor[2][k])/2
				line.append(Vector2(middle.x,middle.z))
			out.append(line)
	for b in net.blocks:
		if b.outside:
			out.append(b.outline)
	return out

# Area of all that is inside of those lines, on the plan.
func span() -> float:
	var sum := 0.0
	for b in net.blocks:
		if b.outside:
			sum += absf(area(b.outline))
	for id: int in tracks:
		var t: Dictionary = tracks[id]
		if t.solo:
			continue
		for part: Array in [[0,t.cut[0]],[t.cut[1],t.sides[0].size()-1]]:
			var line: PackedVector2Array = t.sides[0].slice(part[0],part[1]+1)
			var back: PackedVector2Array = t.sides[1].slice(part[0],part[1]+1)
			back.reverse()
			line.append_array(back)
			sum -= absf(area(line))
	return sum

# --- result -----------------------------------------------------------------

static func mesh(piece: Array,material: Material) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(material)
	for i in piece[0].size():
		tool.set_normal(piece[1][i])
		tool.set_color(piece[2][i].srgb_to_linear())
		tool.set_uv(piece[3][i])
		tool.add_vertex(piece[0][i])
	tool.index()
	return tool.commit()
