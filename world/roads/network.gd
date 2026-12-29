extends Resource
# The road network of the game: junctions (nodes) joined by stretches of road
# (edges), with their heights and levels. Everything else is made from it: the
# asphalt and its collision, the streets of traffic and people, the minimap, the
# inspection view and the checks. tools/roads.gd writes it to network.res.
const HERE := "res://world/roads/network.res"

# Node: id, at (x and z), y, kind, level, edges.
#   kind: cruzamento, entroncamento, conexao, acesso, tunel, viaduto
# Edge: id, from, to, name, kind (see atlas.gd), width, walk, lanes, oneway, level,
#   structure, surface, limit (steepest slope allowed), path (middle of the road,
#   every few metres, with its height), over (what passes below or above).
#   structure: solo, corte (open cut), tunel, aterro (bank), viaduto (deck)
#   And from describe(): street (number of the street it is a part of), bend (tightest
#   curve on the plan, in metres, 0 when straight), rise (steepest slope), low and high,
#   cars and people (density it is meant to have, see atlas.gd).
# Node, once there is a mesh: arms, one for each street that arrives: edge, into (whether
#   cars may come to the junction by it, which one-way streets decide), crossing
#   (both ends of a future zebra crossing, on the kerbs), stop (middle of the line where
#   cars wait) and signal (foot of a traffic light). See paving.gd.
@export var nodes: Array[Dictionary] = []
@export var edges: Array[Dictionary] = []
# Every street with a number of its own: id, name, kinds, edges, length.
@export var streets: Array[Dictionary] = []
# Height of the ground: see relief.gd.
@export var relief := PackedFloat32Array()
# Slopes that break at a junction: see relief.gd and atlas.gd.
@export var brows: Array[Dictionary] = []
# Areas between the streets: kind, outline.
@export var blocks: Array[Dictionary] = []
# Asphalt and ramps that lie outside of the plain width of the streets: the rounded
# corners of the junctions and the ground that open cuts and banks take up.
@export var spaces: Array[PackedVector2Array] = []
# Changes whenever anything of the city does. See streets.gd.
@export var stamp := 0
# What the checks said when it was made.
@export var report := {}

func add_node(at: Vector2,kind := "",level := 0) -> int:
	nodes.append({"id":nodes.size(),"at":at,"y":0.0,"kind":kind,"level":level,"edges":PackedInt32Array()})
	return nodes.size()-1

func add_edge(from: int,to: int,data: Dictionary) -> int:
	var e := data.duplicate()
	e.id = edges.size()
	e.from = from
	e.to = to
	edges.append(e)
	nodes[from].edges.append(e.id)
	nodes[to].edges.append(e.id)
	return e.id

# Numbers the streets and writes down what can be read from the line of each edge.
func describe() -> void:
	const Atlas = preload("atlas.gd")
	var numbers := {}
	streets = []
	for e in edges:
		if not numbers.has(e.name):
			numbers[e.name] = streets.size()
			streets.append({"id":streets.size(),"name":e.name,"kinds":[],"edges":PackedInt32Array(),"length":0.0})
		var s := streets[numbers[e.name]]
		e.street = s.id
		s.edges.append(e.id)
		s.length += length(e)
		if not s.kinds.has(e.kind):
			s.kinds.append(e.kind)
		var path: PackedVector3Array = e.path
		e.low = INF
		e.high = -INF
		e.rise = 0.0
		var sharp := 0.0
		for i in path.size():
			e.low = minf(e.low,path[i].y)
			e.high = maxf(e.high,path[i].y)
			if i==0:
				continue
			var a := Vector2(path[i].x-path[i-1].x,path[i].z-path[i-1].z)
			e.rise = maxf(e.rise,absf(path[i].y-path[i-1].y)/a.length())
			if i<path.size()-1:
				var b := Vector2(path[i+1].x-path[i].x,path[i+1].z-path[i].z)
				sharp = maxf(sharp,absf(a.angle_to(b))*2/(a.length()+b.length()))
		e.bend = 1/sharp if sharp>0.0005 else 0.0
		var density: Array = Atlas.CROWDED.get(e.name,Atlas.DENSITIES[e.kind])
		e.cars = density[0]
		e.people = density[1]

static func other(e: Dictionary,n: int) -> int:
	return e.to if e.from==n else e.from

static func length(e: Dictionary) -> float:
	var sum := 0.0
	var path: PackedVector3Array = e.path
	for i in path.size()-1:
		sum += path[i].distance_to(path[i+1])
	return sum

# Direction in which an edge leaves a node, on the plan.
func heading(e: Dictionary,n: int) -> Vector2:
	var path: PackedVector3Array = e.path
	var a := path[0] if e.from==n else path[-1]
	var b := path[1] if e.from==n else path[-2]
	return Vector2(b.x-a.x,b.z-a.z).normalized()

# --- connectivity -----------------------------------------------------------

func on_ground(e: Dictionary) -> bool:
	return e.structure=="solo"

func everything(_e: Dictionary) -> bool:
	return true

# Sets of nodes that can reach each other, largest first (breadth first).
func components(use := everything) -> Array:
	var sets := []
	var seen := {}
	for n in nodes:
		if seen.has(n.id) or not Array(n.edges).any(func(i): return use.call(edges[i])):
			continue
		var queue := [n.id]
		seen[n.id] = true
		var k := 0
		while k<queue.size():
			for i: int in nodes[queue[k]].edges:
				var to := other(edges[i],queue[k])
				if use.call(edges[i]) and not seen.has(to):
					seen[to] = true
					queue.append(to)
			k += 1
		sets.append(queue)
	sets.sort_custom(func(a,b): return a.size()>b.size())
	return sets

# Nodes with a single way in.
func terminals(use := everything) -> Array:
	return nodes.filter(func(n): return Array(n.edges).filter(func(i): return use.call(edges[i])).size()==1).map(func(n): return n.id)

# Edges and nodes that a whole region depends on (depth first, Tarjan).
func weak(use := everything) -> Dictionary:
	var order := {}
	var low := {}
	var bridges := []
	var joints := {}
	for first in nodes:
		if order.has(first.id):
			continue
		order[first.id] = order.size()
		low[first.id] = order[first.id]
		var stack := [[first.id,-1,0]]
		var children := 0
		while not stack.is_empty():
			var top: Array = stack[-1]
			var at: int = top[0]
			if top[2]<nodes[at].edges.size():
				var i: int = nodes[at].edges[top[2]]
				top[2] += 1
				if i==top[1] or not use.call(edges[i]):
					continue
				var to := other(edges[i],at)
				if order.has(to):
					low[at] = mini(low[at],order[to])
				else:
					order[to] = order.size()
					low[to] = order[to]
					children += int(at==first.id)
					stack.append([to,i,0])
				continue
			stack.pop_back()
			if stack.is_empty():
				continue
			var up: int = stack[-1][0]
			low[up] = mini(low[up],low[at])
			if low[at]>order[up]:
				bridges.append(top[1])
			if up!=first.id and low[at]>=order[up]:
				joints[up] = true
		if children>1:
			joints[first.id] = true
	return {"bridges":bridges,"joints":joints.keys()}

# How many ways lead from one node to another without using any street twice, up to
# `most` (Ford and Fulkerson, every edge once).
func routes(a: int,b: int,most := 9) -> int:
	# Edge to the node it is used towards.
	var used := {}
	for count in most:
		var back := {a:-1}
		var queue := [a]
		var k := 0
		while k<queue.size() and not back.has(b):
			for i: int in nodes[queue[k]].edges:
				var to := other(edges[i],queue[k])
				if not back.has(to) and used.get(i,-1)!=to:
					back[to] = i
					queue.append(to)
			k += 1
		if not back.has(b):
			return count
		var at := b
		while at!=a:
			var i: int = back[at]
			var from := other(edges[i],at)
			# Against the way it was used: both give it up.
			if used.has(i):
				used.erase(i)
			else:
				used[i] = at
			at = from
	return most

# Nodes that cannot be reached, or left, when one-way streets are obeyed.
func one_way_traps(use := everything) -> Array:
	var bad := {}
	var start := -1
	for n in nodes:
		if Array(n.edges).any(func(i): return use.call(edges[i])):
			start = n.id
			break
	for backwards in [false,true]:
		var seen := {start:true}
		var queue := [start]
		while not queue.is_empty():
			var at: int = queue.pop_back()
			for i: int in nodes[at].edges:
				var e := edges[i]
				if not use.call(e) or e.oneway and (e.from==at)==backwards:
					continue
				var to := other(e,at)
				if not seen.has(to):
					seen[to] = true
					queue.append(to)
		for n in nodes:
			if not seen.has(n.id) and Array(n.edges).any(func(i): return use.call(edges[i])):
				bad[n.id] = true
	return bad.keys()

func nearest(at: Vector2,level := 0) -> int:
	var best := -1
	var least := INF
	for n in nodes:
		var d: float = at.distance_squared_to(n.at)
		if n.level==level and d<least:
			least = d
			best = n.id
	return best

# The streets around everything else, in order: from the southernmost node, always
# the street most to the outside, until it is back. Edges, or nothing if it is open.
func outer_loop() -> Array:
	var start := 0
	for n in nodes:
		if n.level==0 and n.at.y>nodes[start].at.y:
			start = n.id
	var at := start
	var from := Vector2.DOWN
	var out := []
	while out.size()<edges.size():
		var best := -1
		var least := INF
		for i: int in nodes[at].edges:
			if not on_ground(edges[i]) or not out.is_empty() and i==out[-1]:
				continue
			var turn := fposmod(from.angle_to(heading(edges[i],at)),TAU)
			if turn<least:
				least = turn
				best = i
		if best<0:
			return []
		out.append(best)
		at = other(edges[best],at)
		from = heading(edges[best],at)
		if at==start:
			return out
	return []

# --- for the rest of the game -----------------------------------------------

# The same roads as plain tables of straight stretches: points [x,z,level] and
# stretches [from,to,name,width,level,oneway,density of the traffic,its pace]. Level 0 is
# the ground, where people are; the ramps, tunnels and decks of the other levels are -1
# and 1, and "DECKS" has the line of each of them with its heights.
var plain := {}

func tables() -> Dictionary:
	if not plain.is_empty():
		return plain
	const Atlas = preload("atlas.gd")
	var decks := {}
	var points := []
	var lines := []
	for n in nodes:
		points.append([snappedf(n.at.x,0.01),snappedf(n.at.y,0.01),n.level])
	for e in edges:
		var line := PackedVector2Array()
		for p: Vector3 in e.path:
			line.append(Vector2(p.x,p.z))
		var before: int = e.from
		var kept := thin(line,0.2)
		if e.level!=0:
			decks.get_or_add(e.name,[]).append(e.path)
		var pace: float = Atlas.SLOW.get(e.name,Atlas.PACES[e.kind])
		for i in range(1,kept.size()):
			var to: int = e.to
			if i<kept.size()-1:
				to = points.size()
				points.append([snappedf(kept[i].x,0.01),snappedf(kept[i].y,0.01),e.level])
			lines.append([before,to,e.name,e.width,e.level,int(e.oneway),e.cars,pace])
			before = to
	var parks := []
	for b in blocks:
		if b.kind=="parque":
			parks.append(b.outline)
	plain = {"NODES":points,"EDGES":lines,"PARKS":parks,"SPACES":spaces,"DECKS":decks}
	return plain

# The fewest points that stay this close to the line (Douglas and Peucker).
static func thin(line: PackedVector2Array,off: float) -> PackedVector2Array:
	var far := 0.0
	var at := 0
	for i in range(1,line.size()-1):
		var d := line[i].distance_to(Geometry2D.get_closest_point_to_segment(line[i],line[0],line[-1]))
		if d>far:
			far = d
			at = i
	if far<=off:
		return PackedVector2Array([line[0],line[-1]])
	var out := thin(line.slice(0,at+1),off)
	out.append_array(thin(line.slice(at),off).slice(1))
	return out
