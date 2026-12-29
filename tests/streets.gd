class_name TestStreets
extends SceneTree
# The prepared streets against the map as it is now: up to date, connected, and
# with nothing solid where vehicles drive or people walk.
const Streets = preload("../world/streets.gd")
const Soil = preload("../world/soil.gd")
const Plan = preload("../world/city_plan.gd")
const Network = preload("../world/roads/network.gd")
const Body = preload("../world/traffic_body.gd")
const Hatch = preload("../world/hatch.gd")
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
		walls += int(blocked(p,Vector2(ahead.x,ahead.z).normalized(),Vector3(1.8,1,2)))
		off += int(s.kerb(p)>0.2)
	check(length>400 and gap<2.6 and near<130 and walls==0 and off==0,"an automatic drive around %s" % from,"%.0f m, gaps %.1f m, %d walls, %d off the asphalt" % [length,gap,walls,off])

func network(s: Streets) -> void:
	var length := 0.0
	for w in s.ways:
		length += w.length
	check(length>70000,"most streets carry traffic","%.1f km of carriageway" % (length/1000))
	# From any street to any other: forwards and backwards from the first one.
	for backwards in [false,true]:
		var links := {}
		for w in s.ways:
			for id in w.next:
				links.get_or_add(id if backwards else w.id,[]).append(w.id if backwards else id)
		var seen := {0:true}
		var queue := [0]
		while not queue.is_empty():
			for id: int in links.get(queue.pop_back(),[]):
				if not seen.has(id):
					seen[id] = true
					queue.append(id)
		check(seen.size()==s.ways.size(),"every street leads to every other"+(" and back" if backwards else ""),[seen.size(),s.ways.size()])
	var car := Hatch.new()
	car.reset()
	var start := Vector2(car.position.x,car.position.z)
	car.free()
	var near := s.ways_near(start,60).filter(func(w): return w.at(w.length/2).distance_to(start)<150)
	check(near.any(func(w): return w.title=="Avenida Paulista" and w.lanes.size()>=2),"traffic where the match starts",near.size())

func blocked(p: Vector2,u: Vector2,size: Vector3) -> bool:
	var shape := BoxShape3D.new()
	shape.size = size
	probe.shape = shape
	probe.transform = Transform3D(Basis.looking_at(Vector3(u.x,0,u.y)),Soil.ground(p)+Vector3.UP*(1.0+size.y/2))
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
				walls += int(blocked(p,u,Vector3(1.9,1,4)))
				off += int(s.kerb(p)>-0.8)
	check(walls==0,"no lane runs into a wall",[walls,count])
	check(off<count/200,"lanes stay on the asphalt",[off,count])

func turns(s: Streets) -> void:
	var walls := 0
	var off := 0
	var count := 0
	for w in s.ways:
		for lane in w.lanes.size():
			for t: Streets.Turn in s.ways_out(w,lane):
				count += 1
				var worst := -9.0
				var hit := false
				for i in range(0,t.points.size(),2):
					worst = maxf(worst,s.kerb(t.points[i]))
					hit = hit or blocked(t.points[i],t.heading(i),Vector3(1.6,1,2))
				walls += int(hit)
				off += int(worst>0.2)
	check(walls==0,"no turn runs into a wall",[walls,count])
	check(off<count/50,"turns stay on the asphalt",[off,count])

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
	check(s.crossings.size()>600 and s.crossings.any(func(c): return c.light<0),"crossings, with lights and without",s.crossings.size())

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
