class_name TestLevel
extends SceneTree
# Nothing ends in the middle of nowhere, nothing is a step above its neighbour and
# nothing floats or is buried. Everything is measured again on the solid ground of
# the game, without the numbers that built it. Parts: exits steps drawing objects
# footing masses.
const Network = preload("../world/roads/network.gd")
const Planner = preload("../world/roads/planner.gd")
const Relief = preload("../world/roads/relief.gd")
const Sector = preload("../world/roads/sector.gd")
const Atlas = preload("../world/roads/atlas.gd")
const Plan = preload("../world/city_plan.gd")
const Streets = preload("../world/streets.gd")
const Soil = preload("../world/soil.gd")
const Walks = preload("../world/crowd/walks.gd")
const Body = preload("../world/traffic_body.gd")
const SignalKit = preload("../world/poles/signal_kit.gd")
# What nobody notices from the driver's seat, in metres.
const STEP := 0.02
# So close up, a bend of 2 cm is no change of slope: that would take 100%.
const CLOSE := 0.02
# The most that the slope may change from one half metre to the next: 12%.
const CREASE := 0.06
# As much as the end of a steep slope may bend: 23% in half a metre.
const BREAK := 0.13
# People go by a grid of 2 m, which smooths the kerb and the feet of ramps.
const HAND := 0.10
const FLOATS := 0.06
const BURIED := 0.15
var failed := false
var net: Network
var streets: Streets
var world: Node3D
var space: PhysicsDirectSpaceState3D
var ray := PhysicsRayQueryParameters3D.new()
var rays := 0

func _initialize() -> void:
	run.call_deferred()

# Fails when there is something in the list, and shows the worst of it.
func check(title: String,looked: int,bad: Array,least := 1) -> void:
	var ok := bad.is_empty() and looked>=least
	print("PASS " if ok else "FAIL ",title," %d looked at, %d wrong" % [looked,bad.size()])
	bad.sort_custom(func(a,b): return a[0]>b[0])
	for b: Array in bad.slice(0,12):
		print("     %.2f  %s  %s" % [b[0],b[1],Vector3(b[2]).snapped(Vector3.ONE*0.1)])
	failed = failed or not ok

func run() -> void:
	var words := preload("phone.gd").words()
	var parts := Array(words) if not words.is_empty() else ["exits","steps","drawing","objects","footing","masses"]
	net = load(Network.HERE)
	streets = Streets.open(net) as Streets
	Walks.streets = streets
	world = preload("../world/blockout.gd").new()
	root.add_child(world)
	for i in 3:
		await physics_frame
	space = root.world_3d.direct_space_state
	Soil.survey(root.world_3d,func(x: float,z: float) -> float: return Plan.point(x,z).y)
	ray.collision_mask = 1
	for part: String in parts:
		var began := Time.get_ticks_msec()
		rays = 0
		await call(part)
		print("[level] %s in %.1f s, %d rays" % [part,(Time.get_ticks_msec()-began)/1000.0,rays])
	quit(int(failed))

func cast(from: Vector3,to: Vector3) -> Dictionary:
	rays += 1
	ray.from = from
	ray.to = to
	return space.intersect_ray(ray)

# Height of what is solid at that place, looking down from `high`.
func below(p: Vector2,high: float,deep := 4.0) -> float:
	var hit := cast(Vector3(p.x,high,p.y),Vector3(p.x,high-deep,p.y))
	if hit.is_empty():
		# Exactly between two triangles a ray may slip through.
		hit = cast(Vector3(p.x+0.006,high,p.y+0.004),Vector3(p.x+0.006,high-deep,p.y+0.004))
	return NAN if hit.is_empty() else hit.position.y

func earth(p: Vector2) -> float:
	return below(p,Relief.height(p.x,p.y)+0.6,14)

# --- streets without a way out ----------------------------------------------

# Along every street as a car goes, in both lanes and with nothing in front. What
# can be driven makes a network of its own, and that one is searched.
func exits() -> void:
	var shut := []
	var ways := {}
	for n in net.nodes:
		ways[n.id] = []
	var metres := 0.0
	for e in net.edges:
		var line := Planner.flat(e)
		var whole := Planner.total(line)
		var free := true
		for side: float in [-0.25,0.25]:
			var old := Vector3.INF
			for k in ceili(whole)+1:
				var d := minf(k,whole)
				var p := Planner.at(line,d)
				var u := (Planner.at(line,minf(d+0.5,whole))-Planner.at(line,maxf(d-0.5,0))).normalized()
				# Both ends are the middle of the junction, the same for all.
				p += u.orthogonal()*e.width*side*clampf(minf(d,whole-d)/12,0,1)
				var y := level(e,d)
				var h := below(p,y+2.5,4)
				if is_nan(h):
					free = false
					shut.append([9.0,e.name+": sem chão",Vector3(p.x,y,p.y)])
					break
				var here := Vector3(p.x,h,p.y)
				if old!=Vector3.INF:
					if absf(h-old.y)>0.35:
						free = false
						shut.append([absf(h-old.y),e.name+": salto",here])
						break
					for high: float in [0.6,1.4]:
						if not cast(old+Vector3.UP*high,here+Vector3.UP*high).is_empty():
							free = false
							shut.append([1.0,e.name+": fechada",here])
							break
				if not free:
					break
				old = here
			metres += whole
		if free:
			ways[e.from].append(e.to)
			ways[e.to].append(e.from)
		if e.id%20==0:
			await physics_frame
	check("every street can be driven from end to end",net.edges.size(),shut)
	print("     %.1f km in two lanes" % (metres/1000))
	var ends := []
	for id: int in ways:
		if ways[id].size()<2:
			ends.append([2.0-ways[id].size(),"%d saídas" % ways[id].size(),Vector3(net.nodes[id].at.x,net.nodes[id].y,net.nodes[id].at.y)])
	check("no dead ends",ways.size(),ends)
	check("all of it is one network",ways.size(),apart(ways))
	# Nowhere may depend on one street: closed, all the others still connect.
	var alone := []
	for e in net.edges:
		var left := ways.duplicate(true)
		left[e.from].erase(e.to)
		left[e.to].erase(e.from)
		if not apart(left).is_empty():
			alone.append([1.0,e.name,e.path[0]])
	check("no street is the only way in",net.edges.size(),alone)
	# The same for the vehicles of the game, that keep to their lanes.
	var stuck := []
	var entered := {}
	for w in streets.ways:
		for id in w.next:
			entered[id] = true
	for w in streets.ways:
		# Closed to vehicles on purpose: nothing leads in. See streets.gd.
		if w.title in streets.CLOSED:
			continue
		if w.next.is_empty() or not entered.has(w.id):
			stuck.append([1.0,w.title,Vector3(w.points[-1].x,0,w.points[-1].y)])
	check("traffic always has a way on",streets.ways.size(),stuck)

func apart(ways: Dictionary) -> Array:
	var seen := {}
	var queue: Array = [ways.keys()[0]]
	seen[queue[0]] = true
	while not queue.is_empty():
		for id: int in ways[queue.pop_back()]:
			if not seen.has(id):
				seen[id] = true
				queue.append(id)
	var out := []
	for id: int in ways:
		if not seen.has(id):
			out.append([1.0,"nó %d separado" % id,Vector3(net.nodes[id].at.x,net.nodes[id].y,net.nodes[id].at.y)])
	return out

# Height of the middle of a street, that far along it.
func level(e: Dictionary,d: float) -> float:
	var path: PackedVector3Array = e.path
	for i in path.size()-1:
		var length := Vector2(path[i+1].x-path[i].x,path[i+1].z-path[i].z).length()
		if d<=length or i==path.size()-2:
			return lerpf(path[i].y,path[i+1].y,clampf(d/maxf(length,0.001),0,1))
		d -= length
	return path[-1].y

# --- steps ------------------------------------------------------------------

# The six slopes that end in a break, where cars leave the ground: see BROWS in
# world/roads/atlas.gd. Any other bend is a fault.
func breaks_off(at: Vector3) -> bool:
	return net.brows.any(func(b):
		var off := Vector2(at.x,at.z)-b.place as Vector2
		return absf(off.dot(b.way)-Atlas.BROW)<1.5 and absf(off.cross(b.way))<b.half+1)

# A step is a bend: three points half a metre apart that are not on a line. A change
# of slope bends too, but close up it hardly shows, and a step stays as it was.
# A sidewalk that turns a corner on a hill always changes its slope.
func bends(line: Array,name: String,bad: Array,creases := true) -> void:
	for i in range(1,line.size()-1):
		var a: Vector3 = line[i-1]
		var b: Vector3 = line[i]
		var c: Vector3 = line[i+1]
		var bend := absf(a.y+c.y-b.y*2)
		if is_nan(bend):
			bad.append([9.0,name+": sem chão",b])
		elif bend>STEP:
			var way := Vector2(c.x-a.x,c.z-a.z).normalized()
			var most := 0.0
			for k in range(-25,26):
				var p := Vector2(b.x,b.z)+way*k*CLOSE
				var y := lerpf(b.y,a.y if k<0 else c.y,absf(k)/25.0)+0.4
				most = maxf(most,absf(below(p-way*CLOSE,y,1.5)+below(p+way*CLOSE,y,1.5)-2*below(p,y,1.5)))
			if most>STEP:
				bad.append([most,name+": degrau",b])
			elif creases and bend>CREASE and not (bend<BREAK and breaks_off(b)):
				bad.append([bend,name+": vinco",b])

func steps() -> void:
	var along := []
	var across := []
	var looked := [0,0,0]
	for e in net.edges:
		var line := Planner.flat(e)
		var whole := Planner.total(line)
		var rows := []
		var count := ceili(whole*2)
		for k in count+1:
			var d := whole*k/count
			var p := Planner.at(line,d)
			var side := (Planner.at(line,minf(d+0.5,whole))-Planner.at(line,maxf(d-0.5,0))).normalized().orthogonal()
			var y := level(e,d)
			var row := []
			for f: float in [-0.9,-0.6,-0.3,0.0,0.3,0.6,0.9]:
				var q: Vector2 = p+side*e.width/2*f
				row.append(Vector3(q.x,below(q,y+2.5,5),q.y))
			rows.append(row)
			if k%2==0 and k>=36 and k<=count-36:
				var line_across := []
				for i in range(-int(e.width*0.9),int(e.width*0.9)+1):
					var q: Vector2 = p+side*i*0.5
					line_across.append(Vector3(q.x,below(q,y+2.5,5),q.y))
				looked[1] += line_across.size()
				bends(line_across,e.name,across)
		for f in 7:
			# At its ends the outer lines of a street are already over the kerb.
			var from := 0 if f in [2,3,4] else mini(36,count/2)
			var lane := []
			for k in range(from,count+1-from):
				lane.append(rows[k][f])
			looked[0] += lane.size()
			bends(lane,e.name,along)
		if e.id%8==0:
			await physics_frame
	check("no step along a street",looked[0],along)
	check("no step across a street",looked[1],across)
	# From each street into each of the others, as cars turn.
	var turns := []
	for n in net.nodes:
		for a: int in n.edges:
			for b: int in n.edges:
				if a>=b:
					continue
				var legs := []
				for id: int in [a,b]:
					var e := net.edges[id]
					var line := Planner.flat(e)
					var whole := Planner.total(line)
					var reach := minf(24,whole/2)
					var d := reach if e.from==n.id else whole-reach
					legs.append([Planner.at(line,d),level(e,d)])
				var points := []
				var length: float = legs[0][0].distance_to(n.at)+legs[1][0].distance_to(n.at)
				var count := ceili(length*2)
				for k in count+1:
					var t := float(k)/count
					var p: Vector2 = legs[0][0]*(1-t)*(1-t)+n.at*2*t*(1-t)+legs[1][0]*t*t
					var y: float = legs[0][1]*(1-t)*(1-t)+n.y*2*t*(1-t)+legs[1][1]*t*t
					# A sharp turn cuts over the kerb, which is no fault of the ground.
					if n.level!=0 or streets.kerb(p)<-0.3:
						points.append(Vector3(p.x,below(p,y+3,6),p.y))
					else:
						bends(points,"nó %d" % n.id,turns)
						looked[2] += points.size()
						points = []
				bends(points,"nó %d" % n.id,turns)
				looked[2] += points.size()
		if n.id%10==0:
			await physics_frame
	check("no step from one street into another",looked[2],turns)
	# Up the kerb there are 10 cm, everywhere the same, and then the sidewalk is even.
	# Beside a ramp there is a wall instead.
	var ramps := []
	for area: PackedVector2Array in net.spaces:
		var box := Rect2(area[0],Vector2.ZERO)
		for p in area:
			box = box.expand(p)
		ramps.append([box.grow(3),area])
	var kerbs := []
	var walks := []
	var seen := [0,0]
	var walk := Walks.new()
	for l in streets.loops:
		var lines := [[],[],[],[]]
		for k in l.points.size():
			var open: bool = l.paths[1][k]!=0
			var inward := l.inward(k)
			var p := l.points[k]
			if open and not ramps.any(func(b): return b[0].has_point(p)):
				# Somewhere around here is the kerb: where the ground rises most in 70 cm.
				var over := []
				for i in 20:
					var q := p-inward*(streets.kerb(p)-1.0+i*0.35)
					over.append(earth(q)-Relief.height(q.x,q.y))
				var rise := -INF
				for i in range(2,over.size()):
					if not is_nan(over[i]-over[i-2]):
						rise = maxf(rise,over[i-2]-over[i])
				seen[0] += 1
				if absf(rise-preload("../world/roads/paving.gd").KERB)>0.04:
					kerbs.append([9.0 if is_inf(rise) else absf(rise-preload("../world/roads/paving.gd").KERB),"meio-fio de %.2f m" % rise,Vector3(p.x,Relief.height(p.x,p.y),p.y)])
			for lane in 4:
				if open and l.paths[lane][k]!=0:
					var q := walk.point(l.id,k,lane)
					lines[lane].append(Vector3(q.x,earth(q),q.y))
					seen[1] += 1
				else:
					bends(lines[lane],"calçada %d" % l.id,walks,false)
					lines[lane] = []
		for line: Array in lines:
			bends(line,"calçada %d" % l.id,walks,false)
		if l.id%4==0:
			await physics_frame
	check("the kerb is the same everywhere",seen[0],kerbs)
	check("no step along a sidewalk",seen[1],walks)

# --- what is drawn and what is solid ----------------------------------------

# Every corner of the ground that is drawn, against the solid one under it.
func drawing() -> void:
	var off := []
	var looked := 0
	for id: Vector2i in world.sectors:
		var sector: Sector = load(Sector.file(id))
		var arrays := sector.roads.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in points.size():
			if normals[i].y<0.9:
				continue
			looked += 1
			var p := points[i]
			var h := below(Vector2(p.x,p.z),p.y+0.4,1.2)
			if is_nan(h) or absf(h-p.y)>0.03:
				# On the very edge of a wall the ray meets one side or the other.
				if near(p):
					continue
				off.append([9.0 if is_nan(h) else absf(h-p.y),"desenho e chão diferentes",p])
		await physics_frame
	check("what is drawn is where the wheels are",looked,off)

func near(p: Vector3) -> bool:
	for k in 8:
		var q := Vector2(p.x,p.z)+Vector2.RIGHT.rotated(TAU*k/8)*0.05
		var h := below(q,p.y+0.4,1.2)
		if not is_nan(h) and absf(h-p.y)<0.03:
			return true
	return false

# --- things on the sidewalks ------------------------------------------------

# Every post, tree, light, cart, cone and barricade, where the game draws it: the
# four corners of its foot on the ground, and nothing solid over it.
func objects() -> void:
	var floating := []
	var sunk := []
	var road := []
	var through := []
	var looked := {}
	for s in streets.spots:
		if s.kind<Body.Kind.CONE or s.kind>=Body.SIZES.size():
			continue
		looked[s.kind] = looked.get(s.kind,0)+1
		var name: String = Body.Kind.keys()[s.kind]
		var size: Vector3 = Body.SIZES[s.kind]
		var frame := s.frame(size.y)
		for corner: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1),Vector2.ZERO]:
			var foot := frame*(Vector3(corner.x*size.x,-size.y,corner.y*size.z)/2)
			var off := foot.y-earth(Vector2(foot.x,foot.z))
			if is_nan(off) or off>FLOATS:
				floating.append([9.0 if is_nan(off) else off,name,foot])
			elif off<-BURIED:
				sunk.append([-off,name,foot])
		var arms: Array = [Vector2.ZERO]
		if s.kind==Body.Kind.TREE:
			arms.append_array([Vector2(-1.5,-1.5),Vector2(1.5,-1.5),Vector2(1.5,1.5),Vector2(-1.5,1.5)])
		elif s.kind==Body.Kind.POLE:
			arms.append(Vector2(-2.3,0))
		elif s.kind==Body.Kind.SIGNAL:
			arms.append(Vector2(-SignalKit.plan(s,streets).arm,0))
		for arm: Vector2 in arms:
			var top := frame*Vector3(arm.x,size.y/2,arm.y)
			var ground := earth(Vector2(top.x,top.z))
			if not is_nan(ground) and not cast(Vector3(top.x,ground+0.3,top.z),top).is_empty():
				through.append([1.0,name,top])
				break
		if s.kind!=Body.Kind.CONE and s.kind!=Body.Kind.BARRICADE and streets.kerb(s.at)<0.1:
			road.append([0.1-streets.kerb(s.at),name,frame.origin])
	var all := 0
	for kind: int in looked:
		print("     %d %s" % [looked[kind],Body.Kind.keys()[kind]])
		all += looked[kind]
	check("no object floats",all,floating,1000)
	check("no object is buried",all,sunk,1000)
	check("nothing stands on the asphalt",all,road,1000)
	check("nothing grows through a deck",all,through,1000)

# Feet and wheels follow Soil, which keeps the ground every two metres.
func footing() -> void:
	var people := []
	var wheels := []
	var looked := [0,0]
	var walks := Walks.new()
	for l in streets.loops:
		for lane in Walks.LANES:
			for k in l.points.size():
				if l.paths[lane][k]==0:
					continue
				var p := walks.point(l.id,k,lane)
				looked[0] += 1
				var off := Soil.height(p)-earth(p)
				if is_nan(off) or absf(off)>HAND:
					people.append([9.0 if is_nan(off) else absf(off),"%+.2f m" % off,Vector3(p.x,Soil.height(p),p.y)])
		if l.id%4==0:
			await physics_frame
	for w in streets.ways:
		for lane in w.lanes:
			for k in int(w.length)+1:
				var u := w.heading(k)
				var p := w.at(k)+Vector2(-u.y,u.x)*lane
				looked[1] += 1
				# On a viaduct and in a tunnel the wheels follow the way and not the ground.
				var wheel := Soil.height(p) if w.deck.is_empty() else w.across(k,lane)
				var off := wheel-(earth(p) if w.deck.is_empty() else below(p,wheel+0.6,1.5))
				if is_nan(off) or absf(off)>FLOATS and not (absf(off)<BREAK and breaks_off(Vector3(p.x,0,p.y))):
					wheels.append([9.0 if is_nan(off) else absf(off),"%s %+.2f m" % [w.title,off],Vector3(p.x,wheel,p.y)])
		if w.id%30==0:
			await physics_frame
	check("people walk on the ground",looked[0],people)
	if OS.has_environment("LIST"):
		var groups := {}
		for f: Array in people:
			var cell := Vector2i((Vector2(f[2].x,f[2].z)/30).round())
			var g: Array = groups.get_or_add(cell,[0,0.0,f[2]])
			g[0] += 1
			if f[0]>g[1]:
				g[1] = f[0]
				g[2] = f[2]
		for g: Array in groups.values():
			var best := [INF,""]
			for e in net.edges:
				var m := Planner.measure(Planner.flat(e),Vector2(g[2].x,g[2].z)).y
				if m<best[0]: best = [m,e.name+" "+e.structure]
			print("walk %d worst %.2f at %s, %.1f m from %s" % [g[0],g[1],g[2].snapped(Vector3.ONE*0.1),best[0],best[1]])
	check("traffic drives on the ground",looked[1],wheels)

# --- buildings, walls and pillars -------------------------------------------

# The lowest side of every upright face has the ground above it, all along: seen
# from the street, nothing shows daylight underneath.
func masses() -> void:
	# The faces of one wall may belong to two sectors: all of them together. Of those
	# over the same line only the lowest side counts.
	var feet := {}
	for id: Vector2i in world.sectors:
		var sector: Sector = load(Sector.file(id))
		for part: Array in [["prédio",sector.walls],["estrutura",sector.ground]]:
			if not part[1]:
				continue
			var faces: PackedVector3Array = part[1].get_faces()
			for i in range(0,faces.size(),3):
				var normal := (faces[i+1]-faces[i]).cross(faces[i+2]-faces[i]).normalized()
				if absf(normal.y)>0.1:
					continue
				for k in 3:
					var a := faces[i+k]
					var b := faces[i+(k+1)%3]
					if Vector2(a.x-b.x,a.z-b.z).length()<0.05 or faces[i+(k+2)%3].y<(a.y+b.y)/2:
						continue
					var p := Vector2i((Vector2(a.x,a.z)*20).round())
					var q := Vector2i((Vector2(b.x,b.z)*20).round())
					var key := Vector4i(p.x,p.y,q.x,q.y) if p<q else Vector4i(q.x,q.y,p.x,p.y)
					if not feet.has(key) or a.y+b.y<feet[key][0].y+feet[key][1].y:
						feet[key] = [a,b,normal,part[0]]
		await physics_frame
	var floating := []
	var looked := 0
	for side: Array in feet.values():
		var a: Vector3 = side[0]
		var b: Vector3 = side[1]
		var count := maxi(1,ceili(a.distance_to(b)/2))
		for k in count:
			var p := a.lerp(b,(k+0.5)/count)
			looked += 1
			if looked%4000==0:
				await physics_frame
			# From just under the face, going down: is the ground still below?
			var gap := INF
			for way: float in [0.12,-0.12]:
				var q: Vector3 = p+side[2]*way
				var h := below(Vector2(q.x,q.z),p.y-0.01,30)
				gap = minf(gap,INF if is_nan(h) else p.y-h)
			# The foot of a parapet is inside of the deck, and so is the side of a slab.
			if gap!=INF and gap>FLOATS and not held(p,side[2]):
				floating.append([gap,side[3],p])
	check("no wall ends above the ground",looked,floating)
	if OS.has_environment("LIST"):
		var groups := {}
		for f: Array in floating:
			var cell := Vector2i((Vector2(f[2].x,f[2].z)/40).round())
			var g: Array = groups.get_or_add(cell,[0,0.0,f[2],f[1]])
			g[0] += 1
			if f[0]>g[1]:
				g[1] = f[0]
				g[2] = f[2]
		for g: Array in groups.values():
			print("wall %d worst %.2f %s at %s" % [g[0],g[1],g[3],g[2].snapped(Vector3.ONE*0.1)])

func held(p: Vector3,normal: Vector3) -> bool:
	for way: float in [0.12,-0.12]:
		var q := p+normal*way
		# Deep in the ground, perhaps with a tunnel farther down.
		if not cast(Vector3(q.x,maxf(Relief.height(q.x,q.z)+0.3,q.y),q.z),q+Vector3.DOWN*FLOATS).is_empty():
			return true
		if not cast(q+Vector3.UP*0.6,q+Vector3.DOWN*FLOATS).is_empty() or not cast(q+Vector3.DOWN*FLOATS,q+Vector3.UP*0.6).is_empty():
			return true
		# A band painted on a wall that goes on below it.
		if not cast(q+Vector3.DOWN*0.05,p-normal*way+Vector3.DOWN*0.05).is_empty():
			return true
	return false
