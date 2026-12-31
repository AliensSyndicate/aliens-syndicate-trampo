class_name TestStreets
extends SceneTree
# The prepared streets against the map as it is now: up to date, connected, and
# with nothing solid where vehicles drive or people walk.
const Streets = preload("../world/streets.gd")
const Soil = preload("../world/soil.gd")
const Plan = preload("../world/city_plan.gd")
const Network = preload("../world/roads/network.gd")
const Body = preload("../world/traffic_body.gd")
const Flow = preload("../world/flow.gd")
const Car = preload("../world/car.gd")
const Tour = preload("../world/tour.gd")
var failed := false
var space: PhysicsDirectSpaceState3D
var probe := PhysicsShapeQueryParameters3D.new()

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func run() -> void:
	var net: Network = load(Network.HERE)
	var saved: Resource = load(Streets.HERE)
	check(saved.stamp==Streets.mark(net),"streets.res matches the map","otherwise run tools/godot --headless -s tools/streets.gd")
	var s := Streets.open(net) as Streets
	root.add_child(preload("../world/blockout.gd").new())
	for i in 3:
		await physics_frame
	Soil.survey(root.world_3d,func(x: float,z: float) -> float: return Plan.point(x,z).y)
	space = root.world_3d.direct_space_state
	probe.collision_mask = 1
	network(s)
	lanes(s)
	turns(s)
	ramps(s,net)
	regions(s)
	sidewalks(s)
	places(s)
	for from: Vector2 in Tour.SIGHTS:
		automatic(s,from)
	quit(int(failed))

# The drives that the button of the route shows.
func automatic(s: Streets,from: Vector2) -> void:
	var path := s.drive(from)
	var length := path.get_baked_length()
	var gap := 0.0
	var walls := 0
	var off := 0
	var before := path.sample_baked(length-0.01)
	var near := INF
	for i in int(length/2):
		var here := path.sample_baked(i*2.0)
		gap = maxf(gap,here.distance_to(before))
		before = here
		var p := Vector2(here.x,here.z)
		near = minf(near,p.distance_to(from))
		var ahead := path.sample_baked(fmod(i*2.0+1,length))-here
		var above := absf(here.y-Soil.height(p))>0.2
		walls += int(blocked(p,Vector2(ahead.x,ahead.z).normalized(),Vector3(1.8,1,2),here.y if above else NAN))
		off += int(s.kerb(p)>0.2 and not on_ramp(s,p))
	check(length>400 and gap<2.6 and near<130 and walls==0 and off==0,"an automatic drive around %s" % from,"%.0f m, gaps %.1f m, %d walls, %d off the asphalt" % [length,gap,walls,off])

func network(s: Streets) -> void:
	var length := 0.0
	for w in s.ways:
		length += w.length
	check(length>45000,"most streets carry traffic","%.1f km of carriageway" % (length/1000))
	# From any street to any other: forwards and backwards from the first one.
	for backwards in [false,true]:
		var links := {}
		for w in s.ways:
			for id in w.next:
				links.get_or_add(id if backwards else w.id,[]).append(w.id if backwards else id)
		var closed := s.ways.filter(func(w): return w.title in Streets.CLOSED).size()
		var seen := {0:true}
		var queue := [0]
		while not queue.is_empty():
			for id: int in links.get(queue.pop_back(),[]):
				if not seen.has(id):
					seen[id] = true
					queue.append(id)
		check(seen.size()==s.ways.size()-(0 if backwards else closed),"every street leads to every other"+(" and back" if backwards else ""),[seen.size(),s.ways.size(),closed])
	var car := Car.new()
	car.reset()
	var start := Vector2(car.position.x,car.position.z)
	car.free()
	var near := s.ways_near(start,60).filter(func(w): return w.at(w.length/2).distance_to(start)<150)
	check(near.any(func(w): return w.title=="Avenida Paulista" and w.lanes.size()>=2),"traffic where the match starts",near.size())

func blocked(p: Vector2,u: Vector2,size: Vector3,ground := NAN) -> bool:
	var shape := BoxShape3D.new()
	shape.size = size
	probe.shape = shape
	probe.transform = Transform3D(Basis.looking_at(Vector3(u.x,0,u.y)),(Soil.ground(p) if is_nan(ground) else Vector3(p.x,ground,p.y))+Vector3.UP*(1.0+size.y/2))
	return not space.intersect_shape(probe,1).is_empty()

func lanes(s: Streets) -> void:
	var walls := 0
	var off := 0
	var count := 0
	for w in s.ways:
		for d in range(1,int(w.length),8):
			var u := w.heading(d)
			for y in w.lanes:
				count += 1
				var p := w.at(d)+Vector2(-u.y,u.x)*y
				walls += int(blocked(p,u,Vector3(1.9,1,4),w.rise(d)))
				off += int(w.deck.is_empty() and s.kerb(p)>-0.8)
	check(walls==0,"no lane runs into a wall",[walls,count])
	check(off<count/200,"lanes stay on the asphalt",[off,count])

func turns(s: Streets) -> void:
	var walls := 0
	var off := 0
	var count := 0
	var flow := Flow.new()
	flow.streets = s
	var van := Body.new()
	van.add_child(van.model)
	van.kind = Body.Kind.VAN
	van.size = Body.SIZES[van.kind]
	for w in s.ways:
		for lane in w.lanes.size():
			for t: Streets.Turn in s.ways_out(w,lane):
				count += 1
				var hit := false
				for i in range(0,t.points.size(),2):
					hit = hit or blocked(t.points[i],t.heading(i),Vector3(1.6,1,2),NAN if t.deck.is_empty() else t.deck[i])
				walls += int(hit)
				if t.deck.is_empty():
					van.way = w
					van.lane = lane
					van.turn = t
					for i in ceili(t.length):
						van.distance = i
						if not on_asphalt(s,flow.slot(van),van.size):
							off += 1
							break
	check(walls==0,"no turn runs into a wall",[walls,count])
	check(off==0,"all four wheels stay on the asphalt through turns",[off,count])
	detours(flow,van)
	van.free()

func on_asphalt(s: Streets,frame: Transform3D,size: Vector3) -> bool:
	for x: float in [-0.5,0.5]:
		for z: float in [-0.32,0.32]:
			var wheel := frame*Vector3(x*size.x,0,z*size.z)
			if s.kerb(Vector2(wheel.x,wheel.z))>0:
				return false
	return true

func detours(flow: Flow,van: Body) -> void:
	var w: Streets.Way = flow.streets.ways.filter(func(way): return way.title=="Rua Vinte e Cinco de Março" and way.length>100)[0]
	flow.enter(van,w,0,w.length-16)
	var edge := w.right-w.lanes[0]-van.size.x/2
	check(not flow.fits(van,edge+0.1,[]),"no passing on the kerb")
	var obstacle := Flow.Hazard.new(van.next_slot.translated_local(Vector3.FORWARD*9),van.size,Vector3.ZERO,root)
	flow.think(van,[obstacle])
	check(van.target_speed==0 and van.target_offset==0,"wait if there is no room to merge back before the turn")
	van.committed = true
	van.distance = w.length+1
	flow.cross(van)
	van.next_slot = flow.slot(van)
	obstacle.frame = van.next_slot.translated_local(Vector3.FORWARD*7)
	flow.tick = van.stuck
	flow.think(van,[obstacle])
	check(van.target_speed==0 and van.target_offset==0,"wait behind a blocked turn without cutting the corner")
	flow.leave(van)

func on_ramp(s: Streets,p: Vector2) -> bool:
	for w in s.ways:
		if not w.deck.is_empty():
			for q in w.points:
				if q.distance_to(p)<w.half+1:
					return true
	return false

# The other levels: every tunnel and viaduct carries traffic both ways, on its own road.
func ramps(s: Streets,net: Network) -> void:
	var wanted := {}
	for e in net.edges:
		if e.level!=0:
			wanted[e.name] = 0
	var off := 0.0
	var step := 0.0
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	for w in s.ways:
		if w.deck.is_empty():
			continue
		wanted[w.title] += 1
		for d in range(0,int(w.length),3):
			for y in w.lanes:
				var p := w.ground(d,y)
				ray.from = p+Vector3.UP*1.2
				ray.to = p+Vector3.DOWN*1.2
				var hit := space.intersect_ray(ray)
				off = maxf(off,absf(hit.position.y-p.y) if hit else 9.0)
	for w in s.ways:
		for lane in w.lanes.size():
			for t: Streets.Turn in s.ways_out(w,lane):
				if not t.deck.is_empty():
					step = maxf(step,maxf(absf(w.ground(w.length,w.lanes[lane]).y-t.deck[0]),absf(t.to.ground(0,t.to.lanes[t.into]).y-t.deck[-1])))
	var known := true
	for w in s.ways:
		if not w.deck.is_empty():
			for d in range(0,int(w.length),7):
				known = known and s.on_ramp(w.ground(d,w.lanes[-1]))
				# This one crosses no other.
				if w.title=="Túnel Nove de Julho":
					known = known and not s.on_ramp(w.ground(d)+Vector3.UP*7) and not s.on_ramp(w.ground(d)+Vector3.DOWN*3)
	check(known,"a player there is taken for being on the road, and not above or below it")
	check(wanted.values().all(func(n): return n==2),"traffic both ways in every tunnel and on every viaduct",wanted)
	check(off<0.12,"with the wheels on the road",snappedf(off,0.01))
	check(step<0.15,"and no step where a ramp begins",snappedf(step,0.01))

# What each region is meant to have.
func regions(s: Streets) -> void:
	var paulista := s.ways.filter(func(w): return w.title=="Avenida Paulista")
	check(paulista.all(func(w): return w.lanes.size()==3 and w.share==1),"three lanes each way on the Paulista",paulista.map(func(w): return w.lanes.size()))
	var slow := s.ways.filter(func(w): return w.title=="Rua Vinte e Cinco de Março")
	check(not slow.is_empty() and slow.all(func(w): return w.pace<=3) and s.ways.all(func(w): return w.pace>=4.5 or w in slow),"only the Rua 25 de Março is slow",slow.size())
	for which in s.LENGTHS.size():
		var fit := 0.0
		var all := 0.0
		for w in s.ways:
			if w.half>=5.5:
				all += w.length
				fit += w.length if w.long[-1]&(1<<which) or w.long[0]&(1<<which) else 0.0
		check(fit>all*0.8,"room for %.1f m on the wide streets" % s.LENGTHS[which],"%.0f%%" % (fit/all*100))
	var bays := s.ways.filter(func(w): return w.bay>0)
	var tight := bays.filter(func(w): return w.bay-w.lanes[-1]<Streets.BESIDE)
	check(bays.size()>50 and tight.is_empty(),"streets with room to park beside the lane","%d streets, %.1f km" % [bays.size(),bays.reduce(func(sum,w): return sum+w.length,0.0)/1000])

func sidewalks(s: Streets) -> void:
	var walls := 0
	var asphalt := 0
	var count := 0
	for l in s.loops:
		for k in range(0,l.points.size(),6):
			for lane in 4:
				if l.paths[lane][k]==0:
					continue
				count += 1
				var p: Vector2 = l.points[k]+l.inward(k)*(l.paths[lane][k]/40.0-3.2)
				asphalt += int(s.kerb(p)<0)
				walls += int(blocked(p,Vector2.UP,Vector3(0.3,0.8,0.3)))
	check(count>20000,"sidewalks around every block",[s.loops.size(),count])
	check(walls<count/500,"nobody walks through a wall",[walls,count])
	check(asphalt<count/200,"nor along the asphalt",[asphalt,count])
	check(s.crossings.size()>300 and s.crossings.any(func(c): return c.light<0),"crossings, with lights and without",s.crossings.size())

func places(s: Streets) -> void:
	var kinds := {}
	var walls := 0
	var asphalt := 0
	for p in s.spots:
		kinds[p.kind] = kinds.get(p.kind,0)+1
		if p.kind<Body.SIZES.size():
			walls += int(blocked(p.at,Vector2.UP,Vector3(0.3,2,0.3)))
			asphalt += int(s.kerb(p.at)<0)
	check(kinds.size()>=10,"furniture and scenes of every kind",kinds)
	check(walls<s.spots.size()/500 and asphalt==0,"none inside a wall or on the asphalt",[walls,asphalt])
