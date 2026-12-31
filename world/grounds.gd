extends RefCounted
# Works out where people walk away from the sidewalks: the squares, and the roadway of
# the one street where they share it with the cars, Rua 25 de Março. Also the doors of
# the shops, and where there are more people than elsewhere. Runs with the map in memory,
# in tools/streets.gd; the game only reads the result. See streets.gd, class Ground.
const Ibirapuera = preload("ibirapuera/layout.gd")
const Grid = preload("../net/grid.gd")
const Soil = preload("soil.gd")
const Plan = preload("city_plan.gd")
const Company = preload("surveyor.gd").Scene
const Gardens = preload("roads/gardens.gd")
const Kind = preload("traffic_body.gd").Kind
const Massing = preload("roads/massing.gd")
const Se = preload("se/layout.gd")
const SEED := 1307
# People walk along straight lines between points about this far apart, and as far as
# LINK when nothing is in the way: that gives them many directions.
const GRID := 6.0
const LINK := 13.5
# Free width of a path on each side of its line.
const ROOM := 0.9
# From the middle of somebody to the grass.
const LAWN := 0.5
# From the kerb to the first point: past the sidewalk.
const EDGE := 4.4
const SHARED := "Rua Vinte e Cinco de Março"
# Each cross section has a point somewhere in each part of the roadway, including
# the lanes where the cars travel. Leave room for a person's own stride at the kerb.
const STRIPS := 5
const MARGIN := 0.55
# People per point of a square or of the shared roadway, and per point of the sidewalks
# of these streets, on top of those that are everywhere.
const DENSITY := {"Praça da Sé":0.16,SHARED:0.7,"Avenida Paulista":1.0,"MASP":0.28,
	"Terminal Parque Dom Pedro II":0.12,"Terminal Bandeira":0.12}
const COMMON := 0.05
# Metres between the trees of the beds.
const GROVE := 13.0

var space: PhysicsDirectSpaceState3D
var streets: Resource
var ball := PhysicsShapeQueryParameters3D.new()
var ray := PhysicsRayQueryParameters3D.new()
var random := RandomNumberGenerator.new()
var gardens: Gardens

func _init(state: PhysicsDirectSpaceState3D,map: Resource) -> void:
	space = state
	streets = map
	ball.shape = SphereShape3D.new()
	ball.collision_mask = 1
	ray.collision_mask = 1
	random.seed = SEED

# {grounds: [[name, shared, nodes, links as pairs, doors as (node, loop, index), people
#  per node, which strip of the roadway each node is on]],
#  shops: [loop, index, x, z of the wall], busy: [loop, index, people], company: spots}
func work(parks: Array) -> Dictionary:
	gardens = Gardens.new(parks)
	var out := {grounds=[],shops=PackedFloat32Array(),busy=PackedFloat32Array(),company=[]}
	for area: Array in squares(parks):
		var g := square(area)
		if not g.is_empty():
			out.grounds.append(g)
			gather(g,out.company)
	for park in gardens.parks:
		plant(park,out.company)
	for w in streets.ways:
		if w.title==SHARED and (not w.twin or w.twin.id>w.id):
			var g := roadway(w)
			if not g.is_empty():
				out.grounds.append(g)
	shops(out.shops)
	busy(out.busy)
	return out

# The blocks that are parks, the squares of the plan inside other blocks, and the
# landmarks that stand on open ground.
func squares(parks: Array) -> Array:
	var list := []
	var plan: Array = Plan.PLACES.filter(func(p): return p[1]=="park")
	for line: PackedVector2Array in parks:
		var title := "Praça"
		var near := INF
		for p: Array in plan:
			var at := Vector2(p[2],p[3])
			var inside := Geometry2D.is_point_in_polygon(at,line)
			var away := 0.0 if inside else line[0].distance_to(at)
			if inside and away<near:
				near = away
				title = p[0]
		list.append([title,line])
	for p: Array in plan:
		if list.any(func(e): return e[0]==p[0]):
			continue
		var half := Vector2(p[4],p[5])/2+Vector2.ONE*14
		var at := Vector2(p[2],p[3])
		list.append([p[0],PackedVector2Array([at-half,at+Vector2(half.x,-half.y),at+half,at+Vector2(-half.x,half.y)])])
	for p: Array in Plan.PLACES:
		if p[0] in Plan.OPEN_SITES:
			list.append([p[0],Massing.corners(Plan.FORECOURTS.get(p[0],Plan.halves(p)[1].grow(5)))])
	return list

func roomy(p: Vector2,radius: float) -> bool:
	(ball.shape as SphereShape3D).radius = radius
	ball.motion = Vector3.ZERO
	var foot := Soil.ground(p)
	ball.transform.origin = foot+Vector3.UP*(radius+0.25)
	if not space.intersect_shape(ball,1).is_empty():
		return false
	# Under the open sky: not inside a building nor under a deck. From above, because the
	# walls and roofs have only one side.
	ray.from = foot+Vector3.UP*200
	ray.to = foot+Vector3.UP
	return space.intersect_ray(ray).is_empty()

# Can somebody walk straight from one to the other?
func clear(from: Vector2,to: Vector2,radius: float,kerb: float) -> bool:
	if Ibirapuera.blocks_walk(from,to):
		return false
	var steps := ceili(from.distance_to(to))
	var before := Soil.height(from)
	for i in range(1,steps+1):
		var p := from.lerp(to,float(i)/steps)
		var high := Soil.height(p)
		if streets.kerb(p)<kerb or absf(high-before)>0.3 or not Soil.firm(p):
			return false
		before = high
	(ball.shape as SphereShape3D).radius = radius
	var start := Soil.ground(from)+Vector3.UP*(radius+0.3)
	ball.transform.origin = start
	ball.motion = Soil.ground(to)+Vector3.UP*(radius+0.3)-start
	var safe := space.cast_motion(ball)[0]
	ball.motion = Vector3.ZERO
	return safe>=1

func square(area: Array) -> Array:
	var line: PackedVector2Array = area[1]
	var box := Rect2(line[0],Vector2.ZERO)
	for p in line:
		box = box.expand(p)
	var nodes := PackedVector2Array()
	# How many points there would be without the lawns: a square draws as many people as
	# that, all of them on its paths.
	var whole := 0
	var lawns := false
	for x in ceili(box.size.x/GRID):
		for y in ceili(box.size.y/GRID):
			var p := box.position+Vector2(x+0.5+random.randf_range(-0.22,0.22),y+0.5+random.randf_range(-0.22,0.22))*GRID
			if Geometry2D.is_point_in_polygon(p,line) and streets.kerb(p)>=EDGE and Soil.firm(p) and roomy(p,ROOM):
				whole += 1
				if paved(p):
					nodes.append(p)
				else:
					lawns = true
	# The paths are narrower than the distance between those points.
	for p in gardens.trails(line,GRID):
		if Geometry2D.is_point_in_polygon(p,line) and paved(p) and not Array(nodes).any(func(n): return n.distance_to(p)<GRID*0.55) and streets.kerb(p)>=EDGE and Soil.firm(p) and roomy(p,ROOM):
			nodes.append(p)
	var out := ground(area[0],false,nodes,PackedInt32Array(),func(a: int,b: int) -> bool:
		return nodes[a].distance_to(nodes[b])<=LINK and range(1,8).all(func(k): return paved(nodes[a].lerp(nodes[b],k/8.0))) and clear(nodes[a],nodes[b],ROOM,EDGE-0.8))
	if lawns and not out.is_empty():
		out[5] *= maxf(1.0,float(whole)/out[2].size())
	return out

func paved(p: Vector2) -> bool:
	return gardens.bed(p)< -LAWN

func roadway(w: RefCounted) -> Array:
	var nodes := PackedVector2Array()
	var places := PackedInt32Array()
	var scatter := RandomNumberGenerator.new()
	scatter.seed = SEED+w.id
	var span: float = w.half-MARGIN
	for i in range(1,int(w.length/GRID)):
		for strip in STRIPS:
			var d := i*GRID+scatter.randf_range(-1.3,1.3)
			var u: Vector2 = w.heading(d)
			var side := lerpf(-span,span,(strip+scatter.randf_range(0.05,0.95))/STRIPS)
			var p: Vector2 = w.at(d)+Vector2(-u.y,u.x)*side
			if streets.kerb(p)<-0.4 and Soil.firm(p) and roomy(p,0.3):
				nodes.append(p)
				places.append(i*STRIPS+strip)
	return ground(SHARED,true,nodes,places,func(a: int,b: int) -> bool:
		var along := absi(places[a]/STRIPS-places[b]/STRIPS)
		var across := absi(places[a]%STRIPS-places[b]%STRIPS)
		return along<=1 and across<=1 and clear(nodes[a],nodes[b],0.3,-9))

# Only what hangs together, and what it takes to get in and out.
func ground(title: String,shared: bool,nodes: PackedVector2Array,places: PackedInt32Array,linked: Callable) -> Array:
	var next := []
	for i in nodes.size():
		next.append(PackedInt32Array())
	for i in nodes.size():
		for j in i:
			if nodes[i].distance_squared_to(nodes[j])<=LINK*LINK and linked.call(i,j):
				next[i].append(j)
				next[j].append(i)
	var most := PackedInt32Array()
	var seen := {}
	for i in nodes.size():
		if seen.has(i):
			continue
		var group := PackedInt32Array([i])
		seen[i] = true
		var at := 0
		while at<group.size():
			for j: int in next[group[at]]:
				if not seen.has(j):
					seen[j] = true
					group.append(j)
			at += 1
		if group.size()>most.size():
			most = group
	if most.size()<8:
		return []
	most.sort()
	var number := {}
	var points := PackedVector2Array()
	var strips := PackedByteArray()
	for i in most:
		number[i] = points.size()
		points.append(nodes[i])
		if shared:
			strips.append(places[i]%STRIPS)
	var links := PackedInt32Array()
	for i in most:
		for j: int in next[i]:
			if j<i:
				links.append_array([number[i],number[j]])
	# A door for each point close to a sidewalk that can be reached straight from it.
	var doors := PackedInt32Array()
	var taken := {}
	for i in points.size():
		if shared and strips[i]!=0 and strips[i]!=STRIPS-1:
			continue
		var found: Vector2i = streets.walk_near(points[i],14)
		if found.x<0 or taken.has(found):
			continue
		var l: RefCounted = streets.loops[found.x]
		if l.paths[1][found.y]==0:
			continue
		var from: Vector2 = l.points[found.y]+l.inward(found.y)*(l.paths[1 if shared else 3][found.y]/40.0-3.2)
		if from.distance_to(points[i])<(5.0 if shared else 11.0) and clear(from,points[i],0.3 if shared else 0.6,-9):
			for d in range(-3,4):
				taken[Vector2i(found.x,found.y+d)] = true
			doors.append_array([i,found.x,found.y])
	if doors.is_empty():
		return []
	return [title,shared,points,links,doors,DENSITY.get(title,COMMON),strips]

# Places in the open for people who talk and for pigeons, away from the points where
# others walk by.
func gather(g: Array,out: Array) -> void:
	var nodes: PackedVector2Array = g[2]
	var turn := random.randi()%2
	for i in range(2,nodes.size(),5):
		var p := nodes[i]+Vector2.from_angle(random.randf()*TAU)*2.7
		if streets.kerb(p)<EDGE or not Soil.firm(p) or not roomy(p,1.1) or starts_here(p) or Array(nodes).any(func(n): return n.distance_to(p)<2.0):
			continue
		var found: Vector2i = streets.walk_near(p,120)
		turn += 1
		out.append([Company.FLOCK if turn%3==0 else Company.TALK,p.x,p.y,random.randf()*TAU,found.x,found.y,-1,Soil.height(p),0.0,0.0])

# Trees in the beds of a square, and by its paths benches and the carts of the vendors.
# All of it in the grass, where nobody walks, and all of it gives way to a car.
func plant(park: RefCounted,out: Array) -> void:
	if park.custom:
		return
	if park.se:
		# Lugares fixos: as árvores são de world/se/square.gd.
		for part: Array in [[Kind.BENCH,Se.benches()],[Kind.BIN,Se.bins()],[Kind.CART,Se.carts()]]:
			for s: Array in part[1]:
				var q := Vector2(s[0],s[1])
				var found: Vector2i = streets.walk_near(q,120)
				var slope := Vector2(Soil.height(q+Vector2(0.8,0))-Soil.height(q-Vector2(0.8,0)),Soil.height(q+Vector2(0,0.8))-Soil.height(q-Vector2(0,0.8)))/1.6
				out.append([part[0],q.x,q.y,atan2(s[2],s[3]),found.x,found.y,-1,Soil.height(q),-slope.x,-slope.y])
		return
	for way: Vector2 in park.ways:
		var side := Vector2(-way.y,way.x)
		var d: float = park.place+5.0
		var turn := 0
		while d<park.box.size.length():
			turn += 1
			var edge := 1.0 if turn%2 else -1.0
			var what: int = Kind.CART if turn%4==0 else Kind.BENCH
			var q: Vector2 = park.middle+way*d+side*edge*(Gardens.PATH+(1.5 if what==Kind.CART else 0.6))
			var face := -side*edge
			# A cart shows its counter to the path and stands along it.
			stand_in_grass(what,q,atan2(face.x,face.y),park,out)
			d += 15.0
	for x in ceili(park.box.size.x/GROVE):
		for y in ceili(park.box.size.y/GROVE):
			var q: Vector2 = park.box.position+Vector2(x+0.5+random.randf_range(-0.2,0.2),y+0.5+random.randf_range(-0.2,0.2))*GROVE
			stand_in_grass(Kind.TREE,q,random.randf()*TAU,park,out)

func stand_in_grass(what: int,q: Vector2,turn: float,park: RefCounted,out: Array) -> void:
	var deep: float = {Kind.TREE:1.2,Kind.BENCH:0.3,Kind.CART:1.1}[what]
	if not Geometry2D.is_point_in_polygon(q,park.line) or gardens.bed(q,park)<deep or streets.kerb(q)<EDGE or not Soil.firm(q) or starts_here(q):
		return
	if not roomy(q,{Kind.TREE:1.6,Kind.BENCH:1.0,Kind.CART:2.2}[what]) or out.any(func(s): return Vector2(s[1],s[2]).distance_to(q)<3.2):
		return
	var found: Vector2i = streets.walk_near(q,120)
	# The squares are not flat: it leans with the ground under it.
	var slope := Vector2(Soil.height(q+Vector2(0.8,0))-Soil.height(q-Vector2(0.8,0)),Soil.height(q+Vector2(0,0.8))-Soil.height(q-Vector2(0,0.8)))/1.6
	out.append([what,q.x,q.y,turn,found.x,found.y,-1,Soil.height(q),-slope.x,-slope.y])

# In the place of a car at the start of a match, or right ahead of it?
func starts_here(p: Vector2) -> bool:
	return range(Grid.PLACES).any(func(k):
		var from: Vector3 = Grid.place(k).affine_inverse()*Vector3(p.x,0,p.y)
		return absf(from.x)<2.4 and from.z<4 and from.z> -12)

# Shops: where the sidewalk has a flat wall right beside it. More of them where there
# are more people.
func shops(out: PackedFloat32Array) -> void:
	for l in streets.loops:
		var count: int = l.points.size()
		var k := random.randi()%8
		while k<count:
			var wall := front(l,k)
			if is_nan(wall.x):
				k += 3
				continue
			out.append_array([l.id,k,wall.x,wall.y])
			k += random.randi_range(16,30)

func front(l: RefCounted,k: int) -> Vector2:
	const NONE := Vector2(NAN,NAN)
	# Landmarks have doors of their own.
	for place: Array in Plan.PLACES:
		var half := Vector2(place[4],place[5])/2+Vector2.ONE*8
		if place[1]=="site" and absf(l.points[k].x-place[2])<half.x and absf(l.points[k].y-place[3])<half.y:
			return NONE
	for d in range(-2,3):
		if l.paths[3][posmod(k+d,l.points.size())]==0:
			return NONE
	var side: Vector2 = l.inward(k)
	var along := side.orthogonal()
	var middle := NONE
	for across: float in [0.0,-1.2,1.2]:
		for high: float in [0.3,2.7]:
			var from: Vector2 = l.points[k]+along*across+side*0.3
			ray.from = Soil.ground(from)+Vector3.UP*high
			ray.to = ray.from+Vector3(side.x,0,side.y)*6
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or Vector2(hit.normal.x,hit.normal.z).dot(side)>-0.985:
				return NONE
			var at := Vector2(hit.position.x,hit.position.z)
			if is_nan(middle.x):
				middle = at
			elif absf((at-middle).dot(side))>0.06:
				return NONE
	# The threshold and the sidewalk are level.
	if absf(Soil.height(middle-side*0.5)-Soil.height(l.points[k]))>0.35:
		return NONE
	return middle

func busy(out: PackedFloat32Array) -> void:
	var known := {}
	for w in streets.ways:
		var people: float = DENSITY.get(w.title,0.0)
		if people==0 or not w.deck.is_empty():
			continue
		for i in range(1,int(w.length/6)):
			var u: Vector2 = w.heading(i*6.0)
			var found: Vector2i = streets.walk_near(w.at(i*6.0)+Vector2(-u.y,u.x)*(w.right+2),9)
			if found.x>=0 and not known.has(found) and streets.loops[found.x].paths[1][found.y]>0:
				known[found] = true
				out.append_array([found.x,found.y,people])
