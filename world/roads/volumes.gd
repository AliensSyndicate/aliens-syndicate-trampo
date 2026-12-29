extends RefCounted
# Provisional buildings on the blocks, and the closed row of them on the far side of
# the ring. They only say where something will stand: no architecture yet. massing.gd
# decides what is built and what stays open. From that come two separate things:
#
# What is seen: one building for each lot, wall to wall with its neighbours, with its
# own height and colour. Only the walls that somebody can see are made.
#
# What is touched (`shell`): one plain wall around the whole mass, without the borders
# between buildings nor any detail of their fronts. A front can get cornices, awnings
# and doors later, and cars go along it as before.
const Paving = preload("paving.gd")
const Relief = preload("relief.gd")
const Network = preload("network.gd")
const Massing = preload("massing.gd")
const Plan = preload("../city_plan.gd")
const TINTS := [Color("adbac0"),Color("edd3aa"),Color("bfccc4"),Color("cf9279"),Color("99b7c4")]
const EDGE_TINTS := [Color("8897a3"),Color("a2adb6"),Color("94a0a8"),Color("7e8c98")]
const PLINTH := Color("526777")
const EDGE_PLINTH := Color("4a5a6a")
const FAR := Color("586470")
const MASS := [Color("687482"),Color("74808d"),Color("5f6c79")]
const FLOOR := 3.1
const TALL := {"Edifício Altino Arantes":34,"Edifício Itália":36,"Edifício Martinelli":24,"Edifício Copan":30,"Edifício da FIESP":18,"Conjunto Nacional":22}
# Walls start this far below the lowest ground beside them.
const FOOT := 0.4
# Height of the solid walls over the ground beside them: higher than anything flies, and
# lower than every building, so that nothing solid stands where nothing is seen.
const SHELL := 9.0
const EDGE_SHELL := 20.0
# Beside a viaduct, the same over its road.
const OVER := 5.0
# Longest piece of a solid wall. Each piece belongs to one square of 200 m, and squares
# become solid at 280 m: traffic, at 215 m, always has its walls.
const PIECE := 40.0

var net: Network
var paving: Paving
var massing: Massing
var rng := RandomNumberGenerator.new()
var count := 0
# Triangles that are solid, by square.
var shell := {}
var problems: Array[String] = []
# The horizon, which nobody reaches: [positions, normals, colours, UVs].
var horizon := [PackedVector3Array(),PackedVector3Array(),PackedColorArray(),PackedVector2Array()]
var ring := PackedVector2Array()

func _init(from: Paving) -> void:
	paving = from
	net = from.net
	massing = Massing.new(from)

func build() -> void:
	for i in net.blocks.size():
		var b := net.blocks[i]
		# Each block has its own luck: a change in one leaves the others as they are.
		var at := Massing.middle(b.outline)
		rng.seed = hash([2503,roundi(at.x),roundi(at.y)])
		if b.outside:
			b.masses = []
			b.open = []
			perimeter(b.outline)
		else:
			fill(b)
	problems.append_array(massing.problems)

# --- blocks -----------------------------------------------------------------

func fill(b: Dictionary) -> void:
	var what := massing.plan(b,rng)
	b.masses = what.masses
	b.open = what.open
	var lots := []
	for s: Array in what.low:
		lots.append({"line":s[0],"track":s[1]})
	for s: Array in what.sites:
		lots.append(lot(s[0],TALL.get(s[1],5),TINTS[1]))
	for line: PackedVector2Array in what.lots:
		lots.append(lot(line,floors(Massing.middle(line)),TINTS[rng.randi()%TINTS.size()]))
	var own: int = what.low.size()+what.sites.size()
	# From here on every wall is known by what is on its other side.
	for l: Dictionary in lots:
		l.sides = sides(l,lots)
	for i in range(own,lots.size()):
		var l: Dictionary = lots[i]
		var street := 0.0
		for s: Array in l.sides:
			if s[2]<0:
				street += s[0].distance_to(s[1])
		# In the middle of the block nobody needs to be tall.
		if street<0.05:
			l.roof = lerpf(l.high,l.roof,0.45)
	for i in range(own,lots.size()):
		var l: Dictionary = lots[i]
		var near := deck_beside(l.line)
		l.roof = maxf(l.roof,near+OVER+1)
	for l: Dictionary in lots:
		draw(l,lots)
	count += lots.size()
	for line: PackedVector2Array in what.masses:
		harden(line,what.low)

func lot(line: PackedVector2Array,levels: int,tint: Color) -> Dictionary:
	var high := -INF
	for i in line.size():
		for f: float in [0.0,0.5]:
			var p := line[i].lerp(line[(i+1)%line.size()],f)
			high = maxf(high,Relief.height(p.x,p.y))
	return {"line":line,"high":high,"roof":high+levels*FLOOR,"tint":tint,"track":-1}

func floors(p: Vector2) -> int:
	# Tall in the Centro and on the Paulista, low in between.
	var near := clampf(1-p.distance_to(Vector2(-271,-71))/650,0,1)
	if p.y>599:
		near = 0.8
	return int(lerpf(3,15,near)*rng.randf_range(0.7,1.35))+1

# The walls of a lot, from corner to corner of everything around it:
# [from, to, number of the lot on the other side or -1].
func sides(l: Dictionary,lots: Array) -> Array:
	var out := []
	var line: PackedVector2Array = l.line
	for i in line.size():
		var a := line[i]
		var b := line[(i+1)%line.size()]
		var whole := a.distance_to(b)
		if whole<0.01:
			continue
		var u := (b-a)/whole
		var stops := [0.0,whole]
		var near := []
		for k in lots.size():
			if lots[k]==l:
				continue
			var other: PackedVector2Array = lots[k].line
			var touches := false
			for j in other.size():
				var p := other[j]
				var q := other[(j+1)%other.size()]
				var d := (p-a).dot(u)
				if absf((p-a).cross(u))<0.02 and d>0.02 and d<whole-0.02:
					stops.append(d)
					touches = true
				touches = touches or absf((p-a).cross(u))<0.02 and absf((q-a).cross(u))<0.02
			if touches:
				near.append(k)
		stops.sort()
		for j in stops.size()-1:
			if stops[j+1]-stops[j]<0.02:
				continue
			# All outlines run the same way round, so outside is always on the same side.
			var m: Vector2 = a+u*(stops[j]+stops[j+1])/2+u.orthogonal()*0.05
			var beyond := -1
			for k: int in near:
				if Geometry2D.is_point_in_polygon(m,lots[k].line):
					beyond = k
			out.append([a+u*stops[j],a+u*stops[j+1],beyond,m])
	return out

func draw(l: Dictionary,lots: Array) -> void:
	for s: Array in l.sides:
		var a: Vector2 = s[0]
		var c: Vector2 = s[1]
		var out: Vector2 = s[3]-(a+c)/2
		var up := Vector3(out.x,0,out.y)
		if l.track>=0:
			# What closes the space below a viaduct ends inside of its deck.
			if s[2]<0:
				var foot := lowest(a,c)
				paving.quad(Vector3(a.x,foot,a.y),Vector3(c.x,foot,c.y),Vector3(c.x,below(l.track,c),c.y),Vector3(a.x,below(l.track,a),a.y),PLINTH,up)
			continue
		if s[2]<0:
			wall(a,c,lowest(a,c),l.high+3.2,l.roof,PLINTH,l.tint,out)
			continue
		var other: Dictionary = lots[s[2]]
		var from: float = minf(below(other.track,a),below(other.track,c)) if other.track>=0 else other.roof
		if l.roof-from>0.05:
			paving.quad(Vector3(a.x,from,a.y),Vector3(c.x,from,c.y),Vector3(c.x,l.roof,c.y),Vector3(a.x,l.roof,a.y),l.tint,up)
	if l.track>=0:
		return
	cover(l.line,func(_p): return l.roof,l.tint)

func cover(line: PackedVector2Array,height: Callable,tint: Color) -> void:
	var order := Geometry2D.triangulate_polygon(line)
	if order.is_empty():
		problems.append("a roof at %s cannot be made" % line[0].round())
	for i in range(0,order.size(),3):
		var p: Array[Vector3] = []
		for k in 3:
			var q := line[order[i+k]]
			p.append(Vector3(q.x,height.call(q),q.y))
		paving.face(p[0],p[1],p[2],tint,Vector3.UP)

# Foot of a wall: below the ground everywhere along it.
func lowest(a: Vector2,c: Vector2) -> float:
	var steps := maxi(1,ceili(a.distance_to(c)/3))
	var low := INF
	for k in steps+1:
		var p := a.lerp(c,float(k)/steps)
		low = minf(low,Relief.height(p.x,p.y))
	return low-FOOT

func wall(a: Vector2,c: Vector2,foot: float,plinth: float,roof: float,dark: Color,tint: Color,out: Vector2) -> void:
	var up := Vector3(out.x,0,out.y)
	paving.quad(Vector3(a.x,foot,a.y),Vector3(c.x,foot,c.y),Vector3(c.x,plinth,c.y),Vector3(a.x,plinth,a.y),dark,up)
	paving.quad(Vector3(a.x,plinth,a.y),Vector3(c.x,plinth,c.y),Vector3(c.x,roof,c.y),Vector3(a.x,roof,a.y),tint,up)

# --- viaducts ---------------------------------------------------------------

func road(track: int,p: Vector2) -> float:
	var t: Dictionary = paving.tracks[track]
	var best := INF
	var y := 0.0
	for i in t.line.size()-1:
		var q := Geometry2D.get_closest_point_to_segment(p,t.line[i],t.line[i+1])
		if q.distance_to(p)<best:
			best = q.distance_to(p)
			var whole: float = t.line[i].distance_to(t.line[i+1])
			y = lerpf(t.heights[i],t.heights[i+1],t.line[i].distance_to(q)/whole)
	return y

# Just inside of the slab.
func below(track: int,p: Vector2) -> float:
	return road(track,p)-Paving.SLAB+0.3

# The highest road of a viaduct that runs right beside it.
func deck_beside(line: PackedVector2Array) -> float:
	var top := -INF
	for d: Array in massing.decks:
		if Massing.touching(line,[d[0]]):
			for p in line:
				top = maxf(top,road(d[1],p))
	return top

# --- what is solid ----------------------------------------------------------

func solid(a: Vector3,b: Vector3,c: Vector3,out: Vector3) -> void:
	var cross := (c-a).cross(b-a)
	if cross.length_squared()<1e-9:
		return
	var key := Plan.sector((a+b+c)/3)
	if not shell.has(key):
		shell[key] = PackedVector3Array()
	shell[key].append_array([a,b,c] if cross.dot(out)>0 else [a,c,b])

# One wall all around, cut only where the ground bends or it gets too long, and a lid.
func harden(line: PackedVector2Array,low: Array) -> void:
	var parts := [[line,-1]]
	for d: Array in low:
		var left := []
		for p: Array in parts:
			for q: PackedVector2Array in Massing.apart(Massing.outer(Geometry2D.clip_polygons(p[0],d[2]))):
				left.append([q,p[1]])
		parts = left
	for d: Array in low:
		if not Massing.common([line],d[0]).is_empty():
			parts.append(d)
	for part: Array in parts:
		var track: int = part[1]
		var over := deck_beside(part[0])+OVER
		var top := func(p: Vector2) -> float:
			return below(track,p) if track>=0 else maxf(Relief.height(p.x,p.y)+SHELL,over)
		var points := bent(part[0])
		fence(points,top)
		var order := Geometry2D.triangulate_polygon(points)
		if order.is_empty():
			problems.append("the mass at %s cannot be closed from above" % points[0].round())
		for i in range(0,order.size(),3):
			var p: Array[Vector3] = []
			for k in 3:
				var q := points[order[i+k]]
				p.append(Vector3(q.x,top.call(q),q.y))
			# Three corners in one line make no lid, only a splinter standing on its edge.
			if absf((p[2]-p[0]).cross(p[1]-p[0]).normalized().y)>0.1:
				solid(p[0],p[1],p[2],Vector3.UP)

# The same line with a point wherever the ground beside it is no longer straight.
func bent(line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in line.size():
		bend(line[i],line[(i+1)%line.size()],out)
	return out

func bend(a: Vector2,b: Vector2,out: PackedVector2Array) -> void:
	var off := 0.0
	for f: float in [0.25,0.5,0.75]:
		var p := a.lerp(b,f)
		off = maxf(off,absf(Relief.height(p.x,p.y)-lerpf(Relief.height(a.x,a.y),Relief.height(b.x,b.y),f)))
	if a.distance_to(b)>PIECE or off>FOOT/2 and a.distance_to(b)>4:
		bend(a,(a+b)/2,out)
		bend((a+b)/2,b,out)
	else:
		out.append(a)

func fence(points: PackedVector2Array,top: Callable) -> void:
	for i in points.size():
		var a := points[i]
		var c := points[(i+1)%points.size()]
		var m := (a+c)/2+(c-a).normalized().orthogonal()*0.02
		var out := (c-a).orthogonal()*(-1.0 if Geometry2D.is_point_in_polygon(m,points) else 1.0)
		var up := Vector3(out.x,0,out.y)
		var foot := lowest(a,c)
		var p := Vector3(a.x,foot,a.y)
		var q := Vector3(c.x,foot,c.y)
		var r := Vector3(c.x,top.call(c),c.y)
		var s := Vector3(a.x,top.call(a),a.y)
		solid(p,q,r,up)
		solid(p,r,s,up)

# --- the edge of the world --------------------------------------------------

# One building against the next, all the way round, with their fronts on the line of
# the sidewalk: no street, passage or garage leads out.
func perimeter(outline: PackedVector2Array) -> void:
	var deep := PackedFloat32Array()
	deep.resize(outline.size())
	deep.fill(28)
	var back := Paving.inset(outline,deep)
	ring = back
	enclose(outline)
	var size := outline.size()
	var i := 0
	while i<size:
		var j := i
		var wide := 0.0
		var want := rng.randf_range(20,34)
		while j<size and wide<want:
			wide += outline[j].distance_to(outline[(j+1)%size])
			j += 1
		var levels := rng.randi_range(6,11)
		var middle := outline[i].lerp(outline[j%size],0.5)
		if middle.y>660:
			levels = rng.randi_range(9,16)
		var tint: Color = EDGE_TINTS[rng.randi()%EDGE_TINTS.size()]
		var low := INF
		var high := -INF
		for k in range(i,j+1):
			for p in [outline[k%size],back[k%size]]:
				var h := Relief.height(p.x,p.y)
				low = minf(low,h)
				high = maxf(high,h)
		var roof := high+levels*3.4
		for k in range(i,j):
			var a := outline[k]
			var c := outline[(k+1)%size]
			var d := back[(k+1)%size]
			var e := back[k]
			wall(a,c,low-2,high+4,roof,EDGE_PLINTH,tint,a-e)
			wall(e,d,low-2,high+4,roof,EDGE_PLINTH,tint,e-a)
			paving.quad(Vector3(a.x,roof,a.y),Vector3(c.x,roof,c.y),Vector3(d.x,roof,d.y),Vector3(e.x,roof,e.y),tint,Vector3.UP)
		var first := outline[i]
		var last := outline[j%size]
		wall(first,back[i],low-2,high+4,roof,EDGE_PLINTH,tint,first-outline[(i+1)%size])
		wall(last,back[j%size],low-2,high+4,roof,EDGE_PLINTH,tint,last-outline[(j-1)%size])
		count += 1
		i = j
	scenery()

# Solid, it is a single wall as well, with a ledge on top as deep as the buildings.
func enclose(outline: PackedVector2Array) -> void:
	var line := Massing.turned(outline)
	# No corner of the street is tighter than a car can come out of.
	var free := Massing.grown(Massing.shrunk([line],Massing.ROUND),Massing.ROUND)
	line = Massing.plain(free[0])
	var points := bent(line)
	var deep := PackedFloat32Array()
	deep.resize(points.size())
	deep.fill(28)
	var back := Paving.inset(points,deep)
	if Massing.area(back)<Massing.area(points):
		deep.fill(-28)
		back = Paving.inset(points,deep)
	for i in points.size():
		var k := (i+1)%points.size()
		var a := points[i]
		var c := points[k]
		var foot := lowest(a,c)
		var up := Vector3(-a.x-c.x,0,-a.y-c.y)
		var top := func(p: Vector2) -> float: return Relief.height(p.x,p.y)+EDGE_SHELL
		var r := Vector3(c.x,top.call(c),c.y)
		var s := Vector3(a.x,top.call(a),a.y)
		solid(Vector3(a.x,foot,a.y),Vector3(c.x,foot,c.y),r,up)
		solid(Vector3(a.x,foot,a.y),r,s,up)
		solid(s,r,Vector3(back[k].x,r.y,back[k].y),Vector3.UP)
		solid(s,Vector3(back[k].x,r.y,back[k].y),Vector3(back[i].x,s.y,back[i].y),Vector3.UP)

func far(a: Vector3,b: Vector3,c: Vector3,tint: Color,out: Vector3) -> void:
	if (c-a).cross(b-a).dot(out)<0:
		var t := b
		b = c
		c = t
	for p: Vector3 in [a,b,c]:
		horizon[0].append(p)
		horizon[1].append(out.normalized())
		horizon[2].append(tint)
		horizon[3].append(Vector2(p.x,p.z))

func scenery() -> void:
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i+1)%ring.size()]
		var p := a*(Plan.SCENIC_OUTER/maxf(absf(a.x),absf(a.y)))
		var q := b*(Plan.SCENIC_OUTER/maxf(absf(b.x),absf(b.y)))
		var ha := Relief.height(a.x,a.y)
		var hb := Relief.height(b.x,b.y)
		far(Vector3(a.x,ha,a.y),Vector3(b.x,hb,b.y),Vector3(q.x,hb-4,q.y),FAR,Vector3.UP)
		far(Vector3(a.x,ha,a.y),Vector3(q.x,hb-4,q.y),Vector3(p.x,ha-4,p.y),FAR,Vector3.UP)
	var s := -Plan.HALF+50
	var away := Plan.HALF+220
	while s<Plan.HALF:
		for side: Array in [[Vector2(s,-away),Vector2(70,140),68.0],[Vector2(s,away),Vector2(70,140),82.0],[Vector2(-away,s),Vector2(140,70),62.0],[Vector2(away,s),Vector2(140,70),62.0]]:
			var at: Vector2 = side[0]
			var half: Vector2 = side[1]/2
			var foot := Relief.height(at.x,at.y)-6
			var roof: float = foot+rng.randf_range(26,side[2])
			var tint: Color = MASS[rng.randi()%MASS.size()]
			var lot := [at-half,at+Vector2(half.x,-half.y),at+half,at+Vector2(-half.x,half.y)]
			for i in 4:
				var a: Vector2 = lot[i]
				var b: Vector2 = lot[(i+1)%4]
				var out := (a+b)/2-at
				far(Vector3(a.x,foot,a.y),Vector3(b.x,foot,b.y),Vector3(b.x,roof,b.y),tint,Vector3(out.x,0,out.y))
				far(Vector3(a.x,foot,a.y),Vector3(b.x,roof,b.y),Vector3(a.x,roof,a.y),tint,Vector3(out.x,0,out.y))
			far(Vector3(lot[0].x,roof,lot[0].y),Vector3(lot[1].x,roof,lot[1].y),Vector3(lot[2].x,roof,lot[2].y),tint,Vector3.UP)
			far(Vector3(lot[0].x,roof,lot[0].y),Vector3(lot[2].x,roof,lot[2].y),Vector3(lot[3].x,roof,lot[3].y),tint,Vector3.UP)
		s += 100
