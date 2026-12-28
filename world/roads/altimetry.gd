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
# Real metres to metres of the game, and the height that becomes zero: the valley
# of the Anhangabaú.
const SCALE := 0.6
const ZERO := 745.0
# The real data has a point every 146 m and includes the roofs of the Centro.
const BLUR := 62.0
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
	for i in SWEEPS:
		sweep(i)
	net.relief = x.slice(0,Relief.SIDE*Relief.SIDE)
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
	for j in side:
		for i in side:
			var u := clampf((Relief.FROM+i*Relief.CELL-Dem.FROM)/Dem.STEP,0,Dem.SIDE-1.001)
			var v := clampf((Relief.FROM+j*Relief.CELL-Dem.FROM)/Dem.STEP,0,Dem.SIDE-1.001)
			var a := int(u)
			var b := int(v)
			var k := b*Dem.SIDE+a
			var h := lerpf(lerpf(Dem.HEIGHTS[k],Dem.HEIGHTS[k+1],u-a),lerpf(Dem.HEIGHTS[k+Dem.SIDE],Dem.HEIGHTS[k+Dem.SIDE+1],u-a),v-b)
			x[j*side+i] = (h-ZERO)*SCALE
	var reach := int(BLUR*2.5/Relief.CELL)
	var bell := PackedFloat32Array()
	for i in range(-reach,reach+1):
		bell.append(exp(-0.5*pow(i*Relief.CELL/BLUR,2)))
	for step in [1,side]:
		var soft := x.duplicate()
		for j in side:
			for i in side:
				var here := i if step==1 else j
				var sum := 0.0
				var all := 0.0
				for d in range(maxi(-reach,-here),mini(reach,side-1-here)+1):
					var w := bell[d+reach]
					sum += w*x[j*side+i+d*step]
					all += w
				soft[j*side+i] = sum/all
		x = soft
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
	# Solved a little inside the limit, so that what is left over stays within it.
	var limit: float = e.limit*0.94
	for span in [1,4,16]:
		for i in range(0,count-1,maxi(1,span/2)):
			var j := mini(i+span,count-1)
			if j-i<span and span>1 and i>0:
				break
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
		add(row,-sag,sag)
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
		add(row,-LEAN*2*half,LEAN*2*half,clampf(room/12,0.1,0.8))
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
