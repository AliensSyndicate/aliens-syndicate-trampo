extends RefCounted
# From the atlas to the graph: finds where the streets cross, puts one junction
# there, cuts what is left over beyond the last one and joins the roads of other
# levels at both of their ends. No geometry yet: only lines on a plan.
const Atlas = preload("atlas.gd")
const Network = preload("network.gd")
# An end this close to another street ends on it.
const SNAP := 15.0
# Crossings this close to each other are one junction.
const MERGE := 14.0
# A road is straight this far from a junction.
const STRAIGHT := 24.0
const STEP := 6.0
var problems: Array[String] = []
var streets: Array[Dictionary] = []
# Where streets meet: position and [street, distance along it].
var spots: Array[Dictionary] = []

func plan() -> Network:
	for s: Array in Atlas.STREETS:
		streets.append(entry(s))
	var here := meet()
	var net := Network.new()
	for s in here:
		net.add_node(s)
	for i in streets.size():
		stretch(net,i)
	for s: Array in Atlas.STRUCTURES:
		span(net,entry(s))
	for n in net.nodes:
		n.kind = "cruzamento" if n.edges.size()>=4 else ("entroncamento" if n.edges.size()==3 else "conexao")
	return net

static func entry(s: Array) -> Dictionary:
	var kind: Array = Atlas.KINDS[s[1]]
	var own: Dictionary = s[3]
	return {"name":s[0],"kind":s[1],"line":PackedVector2Array(s[2]),"lanes":own.get("lanes",kind[1]),"width":own.get("width",kind[2]),
		"walk":own.get("walk",kind[3]),"limit":own.get("grade",kind[4]),"radius":own.get("radius",kind[5]),"crest":own.get("crest",kind[6]),
		"oneway":own.get("oneway",false),"open":own.get("open",[]),"at":[]}

# --- junctions --------------------------------------------------------------

static func measure(line: PackedVector2Array,p: Vector2) -> Vector2:
	# Distance along the line to the point of it that is closest, and how far that is.
	var best := Vector2(0,INF)
	var before := 0.0
	for i in line.size()-1:
		var q := Geometry2D.get_closest_point_to_segment(p,line[i],line[i+1])
		if q.distance_to(p)<best.y:
			best = Vector2(before+q.distance_to(line[i]),q.distance_to(p))
		before += line[i].distance_to(line[i+1])
	return best

static func total(line: PackedVector2Array) -> float:
	var sum := 0.0
	for i in line.size()-1:
		sum += line[i].distance_to(line[i+1])
	return sum

static func at(line: PackedVector2Array,d: float) -> Vector2:
	for i in line.size()-1:
		var size := line[i].distance_to(line[i+1])
		if d<=size:
			return line[i].lerp(line[i+1],maxf(0,d/size))
		d -= size
	return line[-1]

func meet() -> Array[Vector2]:
	var events := []
	for i in streets.size():
		var a: PackedVector2Array = streets[i].line
		for j in range(i+1,streets.size()):
			var b: PackedVector2Array = streets[j].line
			for u in a.size()-1:
				for v in b.size()-1:
					var p: Variant = Geometry2D.segment_intersects_segment(a[u],a[u+1],b[v],b[v+1])
					if p!=null:
						events.append([p,[i,j]])
		for end: Vector2 in [a[0],a[-1]]:
			for j in streets.size():
				if j==i:
					continue
				var m := measure(streets[j].line,end)
				if m.y<SNAP:
					events.append([at(streets[j].line,m.x),[i,j]])
	for s: Array in Atlas.STRUCTURES:
		for end: Vector2 in [s[2][0],s[2][-1]]:
			var near := []
			for j in streets.size():
				var m := measure(streets[j].line,end)
				if m.y<SNAP:
					near.append([m.y,at(streets[j].line,m.x),j])
			near.sort()
			if not near.is_empty():
				events.append([near[0][1],[near[0][2]]])
	# One place for all that are close to each other.
	var group := range(events.size())
	for i in events.size():
		for j in range(i+1,events.size()):
			if events[i][0].distance_to(events[j][0])<MERGE:
				var from: int = group[j]
				var to: int = group[i]
				for k in group.size():
					if group[k]==from:
						group[k] = to
	var places: Array[Vector2] = []
	var numbers := {}
	for i in events.size():
		if not numbers.has(group[i]):
			numbers[group[i]] = places.size()
			var sum := Vector2.ZERO
			var count := 0
			for j in events.size():
				if group[j]==group[i]:
					sum += events[j][0]
					count += 1
			places.append(sum/count)
	for i in events.size():
		var n: int = numbers[group[i]]
		for s: int in events[i][1]:
			var m := measure(streets[s].line,places[n])
			if not streets[s].at.any(func(e): return e[1]==n):
				streets[s].at.append([m.x,n])
	return places

# --- stretches --------------------------------------------------------------

func stretch(net: Network,index: int) -> void:
	var s := streets[index]
	s.at.sort_custom(func(a,b): return a[0]<b[0])
	if s.at.size()<2:
		problems.append("%s meets the network %d times" % [s.name,s.at.size()])
		return
	var whole := total(s.line)
	for tail: float in [s.at[0][0],whole-s.at[-1][0]]:
		if tail>SNAP*2:
			problems.append("%s has %.0f m beyond its last junction" % [s.name,tail])
	for k in s.at.size()-1:
		var a: Array = s.at[k]
		var b: Array = s.at[k+1]
		connect_nodes(net,s,a[1],b[1],a[0],b[0])

func connect_nodes(net: Network,s: Dictionary,a: int,b: int,from: float,to: float) -> int:
	var line := PackedVector2Array([net.nodes[a].at])
	var d := 0.0
	for i in s.line.size():
		if i>0:
			d += s.line[i-1].distance_to(s.line[i])
		var p: Vector2 = s.line[i]
		if d>from and d<to and p.distance_to(net.nodes[a].at)>STRAIGHT and p.distance_to(net.nodes[b].at)>STRAIGHT:
			line.append(p)
	line.append(net.nodes[b].at)
	var path := PackedVector3Array()
	for p in bend(line,s.radius):
		path.append(Vector3(p.x,0,p.y))
	return net.add_edge(a,b,{"name":s.name,"kind":s.kind,"width":s.width,"walk":s.walk,"lanes":s.lanes,"oneway":s.oneway,"level":0,
		"structure":"solo","surface":"asfalto","limit":s.limit,"crest":s.crest,"path":path,"over":[]})

# Arcs instead of corners, and a point every few metres.
static func bend(line: PackedVector2Array,radius: float) -> PackedVector2Array:
	var fine := PackedVector2Array([line[0]])
	for i in range(1,line.size()-1):
		var a := line[i-1]-line[i]
		var b := line[i+1]-line[i]
		var turn := PI-absf(a.angle_to(b))
		if turn<0.004:
			fine.append(line[i])
			continue
		# A straight piece stays next to the junctions.
		var room := minf(a.length()-STRAIGHT if i==1 else a.length()/2,b.length()-STRAIGHT if i==line.size()-2 else b.length()/2)
		var cut := minf(radius*tan(turn/2),maxf(room,0.5))
		var r := cut/tan(turn/2)
		var from := line[i]+a.normalized()*cut
		var middle := line[i]+(a.normalized()+b.normalized()).normalized()*Vector2(r,cut).length()
		var arm := from-middle
		var swing := turn*(-1 if a.angle_to(b)>0 else 1)
		var count := maxi(2,ceili(r*turn))
		for k in count+1:
			fine.append(middle+arm.rotated(swing*k/count))
	fine.append(line[-1])
	# The same distance from each point to the next.
	var whole := total(fine)
	var steps := maxi(1,ceili(whole/STEP-0.01))
	var out := PackedVector2Array([fine[0]])
	for k in range(1,steps):
		out.append(at(fine,whole*k/steps))
	out.append(fine[-1])
	return out

# --- the other levels -------------------------------------------------------

func span(net: Network,s: Dictionary) -> void:
	var ends := []
	for p: Vector2 in [s.line[0],s.line[-1]]:
		var n := net.nearest(p)
		if net.nodes[n].at.distance_to(p)>SNAP:
			problems.append("%s does not reach a junction at %s" % [s.name,p])
			return
		ends.append(n)
	var id := connect_nodes(net,s,ends[0],ends[1],0,total(s.line))
	var e := net.edges[id]
	e.level = -1 if s.kind=="tunnel" else 1
	e.structure = "tunel" if s.kind=="tunnel" else "viaduto"
	e.surface = "concreto"
	e.open = s.open
	# Everything it passes on the way, with the distance along it.
	var line := flat(e)
	for o in net.edges:
		if o.id==id:
			continue
		var other := flat(o)
		var before := 0.0
		for i in line.size()-1:
			for j in other.size()-1:
				var p: Variant = Geometry2D.segment_intersects_segment(line[i],line[i+1],other[j],other[j+1])
				if p==null or p.distance_to(net.nodes[ends[0]].at)<1 or p.distance_to(net.nodes[ends[1]].at)<1:
					continue
				var u := (line[i+1]-line[i]).normalized()
				var v := (other[j+1]-other[j]).normalized()
				e.over.append({"edge":o.id,"at":before+line[i].distance_to(p),"place":p,"sine":absf(u.cross(v)),"width":o.width+2*o.walk})
			before += line[i].distance_to(line[i+1])

static func flat(e: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector3 in e.path:
		out.append(Vector2(p.x,p.z))
	return out

# After the heights are known: cuts, banks, tunnels and decks become stretches of
# their own, with a node at each portal and at each abutment.
static func split(net: Network) -> void:
	var old := net.edges.duplicate()
	net.edges = []
	for n in net.nodes:
		n.edges = PackedInt32Array()
	for e in old:
		if e.level==0:
			net.add_edge(e.from,e.to,e)
	for e in old:
		if e.level==0:
			continue
		var tunnel: bool = e.level<0
		var path: PackedVector3Array = e.path
		var line := flat(e)
		var whole := total(line)
		var before: int = e.from
		var marks := [0.0,e.open[0],whole-e.open[1],whole]
		for k in 3:
			var piece := PackedVector3Array()
			var d := 0.0
			for i in path.size():
				if i>0:
					var size := line[i].distance_to(line[i-1])
					for m: float in [marks[k],marks[k+1]]:
						if m>d+0.01 and m<d+size-0.01:
							piece.append(path[i-1].lerp(path[i],(m-d)/size))
					d += size
				if d>=marks[k]-0.01 and d<=marks[k+1]+0.01:
					piece.append(path[i])
			var to: int = e.to
			if k<2:
				var p := piece[-1]
				to = net.add_node(Vector2(p.x,p.z),"tunel" if tunnel else "viaduto",e.level)
				net.nodes[to].y = p.y
			var part: Dictionary = e.duplicate()
			part.path = piece
			part.structure = ("tunel" if tunnel else "viaduto") if k==1 else ("corte" if tunnel else "aterro")
			part.over = e.over.filter(func(o): return o.at>=marks[k] and o.at<marks[k+1]).map(func(o): 
				var own: Dictionary = o.duplicate()
				own.at -= marks[k]
				return own)
			part.erase("open")
			net.add_edge(before,to,part)
			before = to
	for n in net.nodes:
		if n.level==0:
			n.kind = "cruzamento" if n.edges.size()>=4 else ("entroncamento" if n.edges.size()==3 else "conexao")
			if Array(n.edges).any(func(i): return net.edges[i].level!=0):
				n.kind = "acesso"
