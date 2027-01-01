extends RefCounted
# Heights of the whole city, solved at once. The unknowns are the surface of the
# ground (relief.gd) and the profile of each tunnel and viaduct. It starts from the
# real relief and moves, as little as it takes, until every road is within its
# limits: slope, crests and dips, level from side to side, room under the viaducts
# and over the tunnels. So roads give way to the hill and the hill to the roads.
const Dem = preload("dem.gd")
const Relief = preload("relief.gd")
const Network = preload("network.gd")
const Planner = preload("planner.gd")
const Atlas = preload("atlas.gd")
const Plan = preload("../city_plan.gd")
const Ibirapuera = null
# Real heights from docs/TRAMPO_Dados.zip (terreno_teste_m.npy, 513x513 smoothed for
# driving, already shifted to Y = altura_m - 750.0).
const DEM_REAL := "res://world/roads/dem_real.bin"
const ZERO := 750.0
# Free height for lorries and buses, and thickness of a slab.
const ROOM := 6.5
const SLAB := 0.8
const SPARE := 0.2
# Below this there is a bank instead of a deck.
const UNDER := 3.2
# The profiles of tunnels and viaducts lie on the ground this far into them.
const TIE := 18.0
# Slope from side to side that a road may keep.
const LEAN := 0.02
# Steepest slope of the ground where the match begins: see START_AREA in city_plan.gd.
const SQUARE := 0.008
# Flat ridge plateau for Avenida Paulista & MASP esplanade (matches build_real_map.py).
const PAULISTA_Y := 34.0
const SWEEPS := 320

var net: Network
var x := PackedFloat32Array()
var goal := PackedFloat32Array()
# Rows of conditions: low <= sum(weight*unknown) <= high.
var first := PackedInt32Array([0])
var which := PackedInt32Array()
var share := PackedFloat32Array()
var low := PackedFloat32Array()
var high := PackedFloat32Array()
var pull := PackedFloat32Array()
# Edge id to its first unknown.
var profiles := {}

func _init(network: Network) -> void:
	net = network

func solve() -> void:
	ground()
	for e in net.edges:
		if e.level==0:
			road(e)
		else:
			structure(e)
	square(Plan.START_AREA.grow(28))
	paulista_plateau()
	for b: Array in Atlas.BROWS:
		brow(b)
	for i in SWEEPS:
		sweep(i)
	net.relief = x.slice(0,Relief.SIDE*Relief.SIDE)
	Relief.use(net)
	var sharp: Array[Dictionary] = []
	for b: Array in Atlas.BROWS:
		sharp.append(sharpen(b))
	net.brows = sharp
	Relief.use(net)
	for n in net.nodes:
		n.y = Relief.height(n.at.x,n.at.y,net.relief)
	for e in net.edges:
		var path: PackedVector3Array = e.path
		for i in path.size():
			path[i].y = x[profiles[e.id]+i] if profiles.has(e.id) else Relief.height(path[i].x,path[i].z,net.relief)
		if profiles.has(e.id):
			path[0].y = net.nodes[e.from].y
			path[-1].y = net.nodes[e.to].y
		e.path = path
		if e.level>0:
			e.open = [bank(e,false),bank(e,true)]

# --- the real hill ----------------------------------------------------------

func ground() -> void:
	var side := Relief.SIDE
	x.resize(side*side)
	var f := FileAccess.open(DEM_REAL, FileAccess.READ)
	if f:
		var cols := f.get_32()
		var rows := f.get_32()
		var half := f.get_float()
		var raw := f.get_buffer(cols * rows * 4).to_float32_array()
		f.close()
		for j in side:
			var gz := Relief.FROM + j * Relief.CELL
			var v := clampf((gz + half) / (half * 2.0) * (rows - 1), 0.0, rows - 1.001)
			var b := int(v)
			var fz := v - b
			for i in side:
				var gx := Relief.FROM + i * Relief.CELL
				var u := clampf((gx + half) / (half * 2.0) * (cols - 1), 0.0, cols - 1.001)
				var a := int(u)
				var fx := u - a
				var k := b * cols + a
				var h0 := lerpf(raw[k], raw[k + 1], fx)
				var h1 := lerpf(raw[k + cols], raw[k + cols + 1], fx)
				x[j * side + i] = lerpf(h0, h1, fz)
	else:
		push_warning("dem_real.bin missing, falling back to zero terrain")
	goal = x.duplicate()

# --- conditions -------------------------------------------------------------

# Shares of the ground at a point, added to a row.
static func at(row: Dictionary,p: Vector2,times: float) -> void:
	var u := clampf((p.x-Relief.FROM)/Relief.CELL,1,Relief.SIDE-2.001)
	var v := clampf((p.y-Relief.FROM)/Relief.CELL,1,Relief.SIDE-2.001)
	var i := int(u)
	var j := int(v)
	var a := Relief.weights(u-i)
	var b := Relief.weights(v-j)
	for r in 4:
		for c in 4:
			var k := (j-1+r)*Relief.SIDE+i-1+c
			row[k] = row.get(k,0.0)+times*a[c]*b[r]

func add(row: Dictionary,least: float,most: float,strength := 1.0) -> void:
	var sum := 0.0
	for k: int in row:
		which.append(k)
		share.append(row[k])
		sum += row[k]*row[k]
	first.append(which.size())
	low.append(least)
	high.append(most)
	pull.append(strength/sum)

func road(e: Dictionary) -> void:
	var line := PackedVector2Array()
	var along := PackedFloat32Array([0.0])
	for p: Vector3 in e.path:
		line.append(Vector2(p.x,p.z))
		if line.size()>1:
			along.append(along[-1]+line[-1].distance_to(line[-2]))
	var count := line.size()
	var breaks := Atlas.BROWS.filter(func(b): return downhill(b)[1].id==e.id).map(func(b): return net.nearest(b[0]))
	# Solved a little inside the limit, so that what is left over stays within it.
	var limit: float = e.limit*0.94
	var broken := func(i: int,far: float) -> bool: return breaks.any(func(n): return minf(along[i] if e.from==n else INF,along[-1]-along[i] if e.to==n else INF)<far)
	for span in [1,4,16]:
		for i in range(0,count-1,maxi(1,span/2)):
			var j := mini(i+span,count-1)
			if j-i<span and span>1 and i>0:
				break
			# brow() says how steep it is there.
			if broken.call(i,Atlas.BROW+Atlas.RUN+6) or broken.call(j,Atlas.BROW+Atlas.RUN+6):
				continue
			var row := {}
			at(row,line[j],1)
			at(row,line[i],-1)
			var d := (along[j]-along[i])*limit
			add(row,-d,d,1.2 if span>1 else 1.0)
	for i in range(1,count-1):
		var a := along[i]-along[i-1]
		var b := along[i+1]-along[i]
		var row := {}
		at(row,line[i-1],b/(a+b))
		at(row,line[i+1],a/(a+b))
		at(row,line[i],-1)
		var sag: float = a*b/2/e.crest
		# Only a slope that breaks may bend down this sharply, and only there.
		add(row,-INF if broken.call(i,Atlas.BROW+12) else -sag,INF if broken.call(i,Atlas.BROW+Atlas.RUN+16) else sag)
	# Level from kerb to kerb, except where another street has a say.
	var clear := [reach(e,e.from),reach(e,e.to)]
	var half: float = e.width/2+e.walk*0.6
	for i in count:
		var room := minf(along[i]-clear[0],along[-1]-along[i]-clear[1])
		if room<0:
			continue
		var side := (line[mini(i+1,count-1)]-line[maxi(i-1,0)]).normalized().orthogonal()*half
		var row := {}
		at(row,line[i]+side,1)
		at(row,line[i]-side,-1)
		# Beside a steep street it takes some metres to become level.
		var lean := LEAN+0.05*(1-clampf(room/30,0,1))
		add(row,-lean*2*half,lean*2*half,clampf(room/12,0.1,0.8))
		if half>6:
			row = {}
			at(row,line[i]+side,0.5)
			at(row,line[i]-side,0.5)
			at(row,line[i],-1)
			add(row,-0.03,0.03,0.6)
			# Straight from the middle to each kerb, too.
			for f: float in [-1.0,1.0]:
				row = {}
				at(row,line[i]+side*f,0.5)
				at(row,line[i],0.5)
				at(row,line[i]+side*f*0.5,-1)
				add(row,-0.025,0.025,0.6)

# --- the square and the slopes that break -----------------------------------

func paulista_plateau() -> void:
	# Keep the entire Avenida Paulista and MASP terrace level (flat ridge, real SP feel).
	for e in net.edges:
		if e.name != "Avenida Paulista":
			continue
		for p: Vector3 in e.path:
			var row := {}
			at(row, Vector2(p.x, p.z), 1.0)
			add(row, PAULISTA_Y - 0.15, PAULISTA_Y + 0.15, 1.4)
			for off_z: float in [-12.0, 12.0]:
				var side_row := {}
				at(side_row, Vector2(p.x, p.z + off_z), 1.0)
				add(side_row, PAULISTA_Y - 0.25, PAULISTA_Y + 0.25, 1.1)
	# Keep the MASP free-span lot flat at Paulista height so the belvedere aligns smoothly.
	for x_p in range(-186, -116, 14):
		for z_p in [706.0, 725.5, 746.0]:
			var mrow := {}
			at(mrow, Vector2(x_p, z_p), 1.0)
			add(mrow, PAULISTA_Y - 0.15, PAULISTA_Y + 0.15, 1.3)

func square(a: Rect2) -> void:
	const N := 6
	for i in N+1:
		for j in N+1:
			var p := a.position+a.size*Vector2(i,j)/N
			for step: Vector2i in [Vector2i(1,0),Vector2i(0,1),Vector2i(N/2,0),Vector2i(0,N/2)]:
				if i+step.x>N or j+step.y>N:
					continue
				var q := a.position+a.size*Vector2(i+step.x,j+step.y)/N
				var row := {}
				at(row,q,1)
				at(row,p,-1)
				var most := p.distance_to(q)*SQUARE
				add(row,-most,most,1.4)

# The street that goes down from a junction, and the direction in which it leaves.
func downhill(b: Array) -> Array:
	var from: Dictionary = net.nodes[net.nearest(b[0])]
	var to := net.nearest(b[1])
	for i: int in from.edges:
		if net.edges[i].level==0 and Network.other(net.edges[i],from.id)==to:
			return [from,net.edges[i],net.heading(net.edges[i],from.id)]
	push_error("no street from %s to %s" % b)
	return []

# A place on that street, so far from the middle of the junction.
func along_street(here: Array,d: float) -> Vector2:
	var line := Planner.flat(here[1])
	if here[1].from!=here[0].id:
		line.reverse()
	return here[0].at+here[2]*d if d<0 else Planner.at(line,d)

func brow(b: Array) -> void:
	var here := downhill(b)
	const EDGE := Atlas.BROW
	const FOOT := Atlas.BROW+Atlas.RUN
	const STEEP := Atlas.STEEP
	var whole := Network.length(here[1])
	# Level from the middle of the junction to the break, steep right below it, and from
	# there on as steep as any other street.
	# The grid needs some 20 m to bend, so what counts is where it is before and after.
	var parts := [[-3.0,EDGE-9,-0.005,0.005],[EDGE-9,EDGE+9,-STEEP*0.48,-STEEP*0.46],[EDGE-9,EDGE+12,-STEEP*0.555,-STEEP*0.535],[EDGE+9,FOOT,-STEEP*0.97,-STEEP*0.9]]
	var d0 := FOOT+16
	while d0<whole-6:
		parts.append([d0,minf(d0+6,whole),-here[1].limit*0.94,here[1].limit*0.94])
		d0 += 6
	for part: Array in parts:
		var row := {}
		at(row,along_street(here,part[1]),1)
		at(row,along_street(here,part[0]),-1)
		var d: float = part[1]-part[0]
		add(row,part[2]*d,part[3]*d,1.4)
	# And no ridge: from one sidewalk to the other it is as high as in the middle.
	for d in range(3,int(FOOT)+7,4):
		var middle := along_street(here,d)
		for side: float in [-1.0,-0.5,0.5,1.0]:
			var row := {}
			var off: float = side*(here[1].width/2+here[1].walk)
			at(row,middle+here[2].orthogonal()*off,1)
			at(row,middle,-1)
			add(row,-absf(off)*0.02,absf(off)*0.02,1.0)

# The grid rounds the break off over some 30 m. What is missing between that and two
# planes that meet at the break is kept apart, for relief.gd to add.
func sharpen(b: Array) -> Dictionary:
	var here := downhill(b)
	var p: Vector2 = here[0].at
	var u: Vector2 = here[2]
	var e: Dictionary = here[1]
	var h := func(d: float) -> float:
		var q := along_street(here,d)
		return Relief.height(q.x,q.y)
	var best := [INF]
	for i in range(3,15):
		for j in range(7,15):
			var from: float = Atlas.BROW-i
			var to: float = Atlas.BROW+j
			var up: float = h.call(from+0.5)-h.call(from-0.5)
			var down: float = h.call(to+0.5)-h.call(to-0.5)
			var tilt: float = (h.call(to)-h.call(from)-up*i)/j
			# Steep enough and no more; then, as little of a corner at the foot as can be.
			var bad := maxf(0,absf(tilt+Atlas.STEEP*0.97)-0.004)*100+absf(down-tilt)+absf(up)*4
			if bad<best[0]:
				best = [bad,from,to,up,down]
	var rise := PackedFloat32Array()
	var from: float = best[1]
	var top: float = h.call(from)+best[3]*(Atlas.BROW-from)
	for k in int(best[2]-from)+1:
		var d := from+k
		var plane: float = h.call(from)+best[3]*k if d<=Atlas.BROW else lerpf(top,h.call(best[2]),(d-Atlas.BROW)/(best[2]-Atlas.BROW))
		rise.append(maxf(0,plane-h.call(d)))
	e.limit = maxf(e.limit,Atlas.STEEP+0.01)
	return {"node":here[0].id,"street":e.name,"place":p,"way":u,"from":from,"rise":rise,"half":e.width/2+e.walk+1,"up":best[3],"down":(h.call(best[2])-top)/(best[2]-Atlas.BROW),"edge":e.id}

# How far the junction reaches into an edge, roughly.
func reach(e: Dictionary,n: int) -> float:
	var most := 0.0
	for i: int in net.nodes[n].edges:
		if i!=e.id:
			most = maxf(most,net.edges[i].width/2)
	return most+5

func structure(e: Dictionary) -> void:
	var path: PackedVector3Array = e.path
	var count := path.size()
	var base := x.size()
	profiles[e.id] = base
	var along := PackedFloat32Array([0.0])
	for i in range(1,count):
		along.append(along[-1]+Vector2(path[i].x-path[i-1].x,path[i].z-path[i-1].z).length())
	var a := ground_at(path[0])
	var b := ground_at(path[-1])
	for i in count:
		x.append(lerpf(a,b,along[i]/along[-1]))
	goal.resize(x.size())
	var limit: float = e.limit*0.92
	for span in [1,3,9]:
		for i in range(0,count-span,maxi(1,span/2)):
			var d := (along[i+span]-along[i])*limit
			add({base+i:-1.0,base+i+span:1.0},-d,d)
	for i in range(1,count-1):
		var u := along[i]-along[i-1]
		var v := along[i+1]-along[i]
		var sag: float = u*v/2/e.crest
		add({base+i-1:v/(u+v),base+i+1:u/(u+v),base+i:-1.0},-sag,sag)
	var below: bool = e.level<0
	var half: float = e.width/2+1.5
	for i in count:
		var p := Vector2(path[i].x,path[i].z)
		var side := Vector2(path[mini(i+1,count-1)].x-path[maxi(i-1,0)].x,path[mini(i+1,count-1)].z-path[maxi(i-1,0)].z).normalized().orthogonal()*half
		if minf(along[i],along[-1]-along[i])<TIE:
			var row := {base+i:-1.0}
			at(row,p,1)
			add(row,0,0)
			var next := i+1 if along[i]<TIE else i-1
			row = {}
			at(row,Vector2(path[next].x,path[next].z),1)
			at(row,p,-1)
			var rise: float = absf(along[next]-along[i])*limit
			add(row,-rise,rise,1.3)
			row = {}
			at(row,p+side,1)
			at(row,p-side,-1)
			add(row,-LEAN*half,LEAN*half,0.7)
			continue
		var covered: bool = below and along[i]>e.open[0]-3 and along[i]<along[-1]-e.open[1]+3
		for o: Dictionary in e.over:
			var other: Dictionary = net.edges[o.edge]
			var near: bool = absf(along[i]-o.at)<(o.width/2+half)/maxf(o.sine,0.5)+2
			covered = covered or other.level==0 and near
			if other.level<0 and near and not self.covered(o):
				# A deck over an open cut: room above the road in the cut.
				var line := Planner.flat(other)
				var least := 0
				for j in line.size():
					if line[j].distance_to(p)<line[least].distance_to(p):
						least = j
				add({base+i:1.0,profiles[other.id]+least:-1.0},ROOM+SLAB+SPARE,INF)
		if not covered:
			# Never a viaduct in a ditch, or a tunnel on a bank.
			for q: Vector2 in [p+side,p-side]:
				var row := {base+i:-1.0 if below else 1.0}
				at(row,q,1.0 if below else -1.0)
				add(row,0,INF)
			continue
		for q: Vector2 in [p,p+side,p-side]:
			var row := {base+i:-1.0 if below else 1.0}
			at(row,q,1.0 if below else -1.0)
			add(row,ROOM+SLAB+SPARE,INF)

# Is the tunnel that something passes over already under the ground there?
func covered(o: Dictionary) -> bool:
	var t: Dictionary = net.edges[o.edge]
	var line := Planner.flat(t)
	var d := Planner.measure(line,o.place).x
	return d>t.open[0]+5 and d<Planner.total(line)-t.open[1]-5

# How far a viaduct goes on a bank before there is room below it.
func bank(e: Dictionary,backwards: bool) -> float:
	var path: PackedVector3Array = e.path.duplicate()
	if backwards:
		path.reverse()
	var whole := Planner.total(Planner.flat(e))
	var most := INF
	for o: Dictionary in e.over:
		if net.edges[o.edge].level==0 or not covered(o):
			most = minf(most,(whole-o.at if backwards else o.at)-(o.width/2+e.width/2+(1 if net.edges[o.edge].level==0 else 7))/maxf(o.sine,0.5))
	var d := 0.0
	for i in range(1,path.size()):
		d += Vector2(path[i].x-path[i-1].x,path[i].z-path[i-1].z).length()
		if d>=TIE*1.5 and path[i].y-Relief.height(path[i].x,path[i].z,net.relief)>UNDER:
			break
	return minf(d,most)

func ground_at(p: Vector3) -> float:
	return Relief.height(p.x,p.z,x.slice(0,Relief.SIDE*Relief.SIDE))

# --- the work ---------------------------------------------------------------

# Goes over all conditions and moves what each one is made of just enough to meet
# it. In between, the ground is pulled back to the real relief and smoothed.
func sweep(turn: int) -> void:
	var side := Relief.SIDE
	if turn<SWEEPS-90:
		var hold := 0.012 if turn<SWEEPS/2 else 0.004
		for k in side*side:
			x[k] += (goal[k]-x[k])*hold
		if turn%2==0:
			for step in [1,side]:
				for j in range(2,side-2):
					for i in range(2,side-2):
						var k := j*side+i
						x[k] += (4*(x[k-step]+x[k+step])-x[k-2*step]-x[k+2*step]-6*x[k])*0.03
	var rows := low.size()
	for n in rows:
		var r := n if turn%2==0 else rows-1-n
		var sum := 0.0
		var to := first[r+1]
		for t in range(first[r],to):
			sum += share[t]*x[which[t]]
		var miss := 0.0
		if sum<low[r]:
			miss = low[r]-sum
		elif sum>high[r]:
			miss = high[r]-sum
		else:
			continue
		miss *= pull[r]
		for t in range(first[r],to):
			x[which[t]] += miss*share[t]
