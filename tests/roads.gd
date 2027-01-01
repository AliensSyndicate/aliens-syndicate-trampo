class_name TestRoads
extends SceneTree
# The road network on the real ground, measured by rays and driven with the car of
# the game. Parts: graph rays blocks edge (the validator), broken (what it must find),
# streets, turns, escape, jumps, dives (driving).
const Car = preload("../world/car.gd")
const Vehicle = preload("../world/vehicle.gd")
const Plan = preload("../world/city_plan.gd")
const Network = preload("../world/roads/network.gd")
const Validator = preload("../world/roads/validator.gd")
const Planner = preload("../world/roads/planner.gd")
const Relief = preload("../world/roads/relief.gd")
const Atlas = preload("../world/roads/atlas.gd")
const FRAME := 1.0/60
# Cars that drive at the same time. They do not touch each other.
const CARS := 16
# Longest flight: the slopes that end in a break give this much and no more.
const AIR := 0.75
const BREAK := 0.13
# The car touches the break with its nose or its tail this far from its middle.
const LONG := 3.0
var failed := false
var net: Network
var world: Node3D
var random := RandomNumberGenerator.new()
var driven := 0.0
var running := 0
var runs := 0
var worst_bump := 0.0
var bump_at := ""
var longest_flight := 0.0
var worst_break := 0.0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func run() -> void:
	random.seed = 2503
	var words := preload("phone.gd").words()
	var parts := Array(words) if not words.is_empty() else ["graph","rays","blocks","edge","broken","streets","turns","escape","jumps","dives"]
	net = load(Network.HERE)
	world = preload("../world/blockout.gd").new()
	root.add_child(world)
	for i in 3:
		await physics_frame
	for part: String in parts:
		var began := Time.get_ticks_msec()
		await call(part)
		print("[roads] %s in %.1f s" % [part,(Time.get_ticks_msec()-began)/1000.0])
	quit(int(failed))

func settle(v: Validator) -> void:
	for name: String in v.looked:
		var bad := v.found.filter(func(f): return f.check==name and f.severity==Validator.ERROR)
		check(bad.is_empty(),name,"%d looked at, %d wrong" % [v.looked[name],bad.size()])
		for f: Dictionary in bad.slice(0,8):
			print("     %s %s %s" % [f.id,f.at,f.text])

func graph() -> void:
	var v := Validator.new()
	v.graph(net)
	v.heights(net)
	v.details(net)
	v.reference_points(net)
	settle(v)
	var least := INF
	var where := ""
	var names := Plan.DISTRICTS.keys()
	for i in names.size():
		for j in range(i+1,names.size()):
			var a := net.nearest(Plan.DISTRICTS[names[i]])
			var b := net.nearest(Plan.DISTRICTS[names[j]])
			var ways := net.routes(a,b) if a!=b else 99
			if ways<least:
				least = ways
				where = "%s - %s" % [names[i],names[j]]
	print("[roads] %d streets, %d nodes, %d stretches, at least %d separate routes between districts (%s)" % [net.streets.size(),net.nodes.size(),net.edges.size(),least,where])
	marks()

# The city has a crossing where the network says that one belongs, and its lights stand
# at junctions of the network.
func marks() -> void:
	var streets := preload("../world/streets.gd").open(net)
	var arms := []
	for n in net.nodes:
		for a: Dictionary in n.get("arms",[]):
			arms.append([Vector2(a.crossing[0].x+a.crossing[1].x,a.crossing[0].z+a.crossing[1].z)/2,n])
	var stray := []
	var served := {}
	for c in streets.crossings:
		var middle: Vector2 = (c.ends[0]+c.ends[1])/2
		var best := 0
		for i in arms.size():
			if arms[i][0].distance_to(middle)<arms[best][0].distance_to(middle):
				best = i
		served[best] = true
		if arms[best][0].distance_to(middle)>12:
			stray.append(middle.round())
	check(stray.is_empty(),"zebra crossings where the network has a place","%d crossings, %d of %d places in use, astray: %s" % [streets.crossings.size(),served.size(),arms.size(),stray.slice(0,6)])

# Below and above every wheel, everywhere on every street.
func rays() -> void:
	var v := Validator.new()
	v.space = world.get_world_3d().direct_space_state
	for e in net.edges:
		v.drive_over(net,e)
		if e.id%12==0:
			await physics_frame
	for n in net.nodes:
		v.junction(net,n)
	settle(v)

func blocks() -> void:
	var v := Validator.new()
	v.space = world.get_world_3d().direct_space_state
	var z: float = Plan.PLAYABLE_BOUNDS.position.y+2
	while z<Plan.PLAYABLE_BOUNDS.end.y:
		v.row(net,z)
		z += v.limits.grade
		if int(z)%6==0:
			await physics_frame
	settle(v)

func edge() -> void:
	var v := Validator.new()
	v.space = world.get_world_3d().direct_space_state
	v.closed(net)
	settle(v)

# A check that never fails proves nothing: here the network is spoiled on purpose,
# one way at a time, and each fault has to be found, and by the right check.
func broken() -> void:
	var v := Validator.new()
	v.graph(net)
	v.heights(net)
	v.details(net)
	v.reference_points(net)
	var usual := v.errors()
	check(usual==0,"the network itself has no error",usual)
	var plain := func(e): return e.structure=="solo" and net.nodes[e.from].edges.size()==4 and net.nodes[e.to].edges.size()==4
	var street: int = net.edges.filter(plain)[20].id
	var node: int = net.edges[street].from
	spoil("rede: vias sem saída","a dead end",func(n: Network):
		for id: int in Array(n.nodes[node].edges).slice(1):
			detach(n,id,node))
	spoil("rede: componentes","a street cut off from the rest",func(n: Network):
		var a := n.add_node(Vector2(2,3))
		var b := n.add_node(Vector2(60,3))
		n.nodes[a].y = 5.0
		n.nodes[b].y = 5.0
		n.add_edge(a,b,fake(n,street,[Vector3(2,5,3),Vector3(60,5,3)])))
	spoil("rede: acesso único (pontes do grafo)","a region with one access",func(n: Network):
		var far: Array = []
		for k in 3:
			far.append(n.add_node(Vector2(1200+k*60,1200+k%2*60)))
		var from: Vector2 = n.nodes[node].at
		n.add_edge(node,far[0],fake(n,street,[Vector3(from.x,0,from.y),Vector3(1200,0,1200)]))
		for k in 3:
			var p: Vector2 = n.nodes[far[k]].at
			var q: Vector2 = n.nodes[far[(k+1)%3]].at
			n.add_edge(far[k],far[(k+1)%3],fake(n,street,[Vector3(p.x,0,p.y),Vector3(q.x,0,q.y)])))
	spoil("rede: mão única","one-way streets that all lead to one junction",func(n: Network):
		for id: int in n.nodes[node].edges:
			var e := n.edges[id]
			if e.to!=node:
				turn_round(e)
			e.oneway = true)
	spoil("nós duplicados","two junctions in one place",func(n: Network):
		n.add_node(n.nodes[node].at+Vector2(3,0)))
	spoil("segmentos","the same street twice",func(n: Network):
		n.add_edge(n.edges[street].from,n.edges[street].to,n.edges[street]))
	spoil("referências","a street that ends before its junction",func(n: Network):
		var path: PackedVector3Array = n.edges[street].path
		path[0] += Vector3(4,0,0)
		n.edges[street].path = path)
	spoil("cruzamentos sem conexão","a street across others without a junction",func(n: Network):
		var a: Vector2 = n.nodes[node].at+Vector2(30,30)
		var b := a+Vector2(260,40)
		n.add_edge(n.add_node(a),n.add_node(b),fake(n,street,[Vector3(a.x,0,a.y),Vector3(b.x,0,b.y)])))
	spoil("circuito periférico","a ring with a gap",func(n: Network):
		var id: int = n.outer_loop()[3]
		var e := n.edges[id]
		detach(n,id,e.from)
		detach(n,id,e.to))
	spoil("limites da cidade","a street out of the city",func(n: Network):
		var e := n.edges[n.outer_loop()[5]]
		var path: PackedVector3Array = e.path
		path[path.size()/2] = path[path.size()/2]*Vector3(1.15,1,1.15)
		e.path = path)
	spoil("inclinação","a street too steep",func(n: Network):
		lift(n.edges[street],n.edges[street].path.size()/2,4.0))
	spoil("altitude nos nós","a street that arrives too high",func(n: Network):
		lift(n.edges[street],0,0.4))
	spoil("altura livre","a viaduct too low",func(n: Network):
		for e in n.edges:
			if e.structure=="viaduto":
				for i in e.path.size():
					lift(e,i,-3.0))
	spoil("cobertura dos túneis","a tunnel that comes out of the ground",func(n: Network):
		for e in n.edges:
			if e.structure=="tunel":
				for i in e.path.size():
					lift(e,i,9.0))
	spoil("identidade das vias","two streets with one number",func(n: Network):
		n.streets[4].id = 3)
	spoil("dados dos trechos","a stretch without lanes",func(n: Network):
		n.edges[street].lanes = 0)
	spoil("dados dos trechos","a stretch without a density",func(n: Network):
		n.edges[street].erase("cars"))
	spoil("raio das curvas","a bend that is too tight",func(n: Network):
		n.edges[street].bend = 6.0)
	spoil("rotas entre regiões","a district with one way in",func(n: Network):
		var home := n.nearest(Plan.DISTRICTS["Mercado Municipal"])
		for id: int in Array(n.nodes[home].edges).slice(1):
			detach(n,id,Network.other(n.edges[id],home))
			detach(n,id,home))
	spoil("saídas da Praça da Sé","a square without exits",func(n: Network):
		for e in n.edges:
			var a: Vector2 = n.nodes[e.from].at
			var b: Vector2 = n.nodes[e.to].at
			if a.distance_to(Plan.START_CENTER)<110 or b.distance_to(Plan.START_CENTER)<110:
				detach(n,e.id,e.from)
				detach(n,e.id,e.to))
	if not net.brows.is_empty():
		spoil("ladeiras com salto","a slope that is too gentle",func(n: Network):
			n.brows[0].down = -0.12)
	spoil("pontos de referência","a junction without places for its lights",func(n: Network):
		n.nodes[node].arms = [])
	# And in the physics: the same rays, with the city changed under them.
	var deck: Dictionary = net.edges.filter(func(e): return e.name=="Viaduto do Chá" and e.structure=="viaduto")[0]
	var spot: Vector3 = deck.path[deck.path.size()/2]
	await disturb("pista: nada no caminho",net.edges[street],net.edges[street].path[net.edges[street].path.size()/2],0.4)
	await disturb("pista: nada no caminho",deck,spot,0.3)
	var off := Validator.new()
	off.space = world.get_world_3d().direct_space_state
	var sunk := deck.duplicate(true)
	for i in sunk.path.size():
		lift(sunk,i,1.2)
	off.drive_over(net,sunk)
	var wrong := off.found.filter(func(f): return f.check=="pista: chão sob as rodas").size()
	check(wrong>off.looked["pista: chão sob as rodas"]*0.9,"found: a deck lower than its road",wrong)
	# Without the ground of one sector there are holes, and nothing else hides them.
	var cell := Plan.sector(net.edges[street].path[net.edges[street].path.size()/2])
	var body: StaticBody3D = world.sectors[cell].find_children("*","StaticBody3D",true,false)[0]
	var layer := body.collision_layer
	body.collision_layer = 0
	await physics_frame
	await physics_frame
	var holes := Validator.new()
	holes.space = off.space
	holes.drive_over(net,net.edges[street])
	check(holes.errors()>0,"found: a street without ground",holes.errors())
	body.collision_layer = layer
	await physics_frame
	# The same for the buildings of the ring: every one of them counts.
	var open := Validator.new()
	open.space = off.space
	for b in world.find_children("*","StaticBody3D",true,false):
		for owner in b.get_shape_owners().slice(1):
			b.shape_owner_set_disabled(owner,true)
	await physics_frame
	await physics_frame
	open.closed(net)
	check(open.errors()>100,"found: a ring without buildings",open.errors())
	for b in world.find_children("*","StaticBody3D",true,false):
		for owner in b.get_shape_owners():
			b.shape_owner_set_disabled(owner,false)
	await physics_frame

func spoil(name: String,title: String,how: Callable) -> void:
	var copy := Network.new()
	copy.nodes = net.nodes.duplicate(true)
	copy.edges = net.edges.duplicate(true)
	copy.streets = net.streets.duplicate(true)
	copy.brows = net.brows.duplicate(true)
	how.call(copy)
	var v := Validator.new()
	v.graph(copy)
	v.heights(copy)
	v.details(copy)
	v.reference_points(copy)
	var hits := v.found.filter(func(f): return f.check==name and f.severity==Validator.ERROR)
	check(not hits.is_empty(),"found: "+title,"%s: %s" % [name,"nothing" if hits.is_empty() else hits[0].text])

# Something solid on the road.
func disturb(name: String,e: Dictionary,at: Vector3,high: float) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(8,high*2,8)
	body.add_child(shape)
	body.position = at
	world.add_child(body)
	await physics_frame
	await physics_frame
	var v := Validator.new()
	v.space = world.get_world_3d().direct_space_state
	v.drive_over(net,e)
	check(v.found.any(func(f): return f.check==name),"found: a block %.1f m high on %s" % [high,e.name],v.errors())
	body.free()
	await physics_frame

func detach(n: Network,id: int,at: int) -> void:
	var left := Array(n.nodes[at].edges)
	left.erase(id)
	n.nodes[at].edges = PackedInt32Array(left)

func fake(n: Network,like: int,path: Array) -> Dictionary:
	var e: Dictionary = n.edges[like].duplicate(true)
	e.path = PackedVector3Array(path)
	return e

func turn_round(e: Dictionary) -> void:
	var path: PackedVector3Array = e.path
	path.reverse()
	e.path = path
	var from: int = e.from
	e.from = e.to
	e.to = from

func lift(e: Dictionary,i: int,by: float) -> void:
	var path: PackedVector3Array = e.path
	path[i] += Vector3.UP*by
	e.path = path

# --- driving ----------------------------------------------------------------

# Every street from end to end, and the main ones and all ramps both ways. In two
# halves, so that a phone finishes each one in reasonable time.
func streets() -> void:
	await along_streets(0,1)

func streets_1() -> void:
	await along_streets(0,2)

func streets_2() -> void:
	await along_streets(1,2)

func along_streets(part: int,of: int) -> void:
	var lines := []
	var k := 0
	while k<net.edges.size():
		var chain := [net.edges[k]]
		while k+1<net.edges.size() and net.edges[k+1].name==chain[0].name and net.edges[k+1].from==chain[-1].to:
			k += 1
			chain.append(net.edges[k])
		k += 1
		var line := PackedVector3Array()
		for e: Dictionary in chain:
			line.append_array(e.path if line.is_empty() else e.path.slice(1))
		lines.append([chain[0].name,line,chain[0].width])
		if chain[0].width>=12 or chain[0].level!=0:
			var back := line.duplicate()
			back.reverse()
			lines.append([chain[0].name+" (volta)",back,chain[0].width])
	lines = range(part,lines.size(),of).map(func(i): return lines[i])
	await fleet(lines)
	check(runs==lines.size() and longest_flight<AIR and worst_bump<0.08 and worst_break<BREAK,"streets driven","%d runs, %.1f km, longest flight %.2f s, hardest bump %.3f m at %s, %.3f m over the breaks" % [lines.size(),driven/1000,longest_flight,worst_bump,bump_at,worst_break])

# Up every slope that ends in a break, with and without nitro, and down again: the car
# leaves the ground by itself, comes down on the junction and goes on.
func jumps() -> void:
	var flights := []
	for name: String in Vehicle.NAMES:
		for b in net.brows:
			for nitro: bool in [false,true]:
				leap(b,nitro,flights,name)
	while running>0:
		await physics_frame
	var least := INF
	var most := 0.0
	for f: Array in flights:
		print("     %s%s: %.2f s, %.0f m, %.1f m high, %.0f km/h, %s" % f)
		least = minf(least,f[2])
		most = maxf(most,f[2])
	check(flights.size()==net.brows.size()*8 and least>0.3 and most<0.8,"slopes jumped","%d jumps, from %.2f to %.2f s in the air" % [flights.size(),least,most])

# The same slopes, from the top. Fast enough, the car goes straight on where the street
# goes down, and has to come down on the same street and keep its speed.
func dives() -> void:
	var flights := []
	for name: String in Vehicle.NAMES:
		for b in net.brows:
			for nitro: bool in [false,true]:
				dive(b,nitro,flights,name)
	while running>0:
		await physics_frame
	for f: Array in flights:
		print("     %s%s, %s: %.2f s, %.0f m, %.1f m over the street, %.1f m aside, %.0f km/h before and %.0f after" % f)
	check(flights.size()==net.brows.size()*8 and flights.all(func(f): return f[3]<1.1 and f[5]<3 and f[6]<3.5 and f[8]>f[7]*0.9),"slopes jumped from the top","%d ways down, up to %.2f s in the air" % [flights.size(),flights.map(func(f): return f[3]).max()])

func dive(b: Dictionary,nitro: bool,flights: Array,name: String) -> void:
	running += 1
	var line := Planner.flat(net.edges[b.edge])
	if net.edges[b.edge].from!=b.node:
		line.reverse()
	var car := Car.new()
	car.take(Vehicle.open(name))
	car.collision_layer = 4
	car.collision_mask = 1
	world.add_child(car)
	var way: Vector2 = b.way
	var p: Vector2 = b.place-way*9
	car.position = Vector3(p.x,Relief.height(p.x,p.y)+0.1,p.y)
	car.rotation.y = atan2(-way.x,-way.y)
	var pace: float = car.top_speed*(1.3 if nitro else 1.0)
	car.velocity = Vector3(way.x,0,way.y)*pace
	car.speed = pace
	car.boost = 5.0 if nitro else 0.0
	var air := 0.0
	var best := [0.0,0.0]
	var from := Vector3.ZERO
	var high := 0.0
	var aside := 0.0
	var least := pace
	var reach := minf(Planner.total(line)-14,75)
	for i in 300:
		await physics_frame
		var here := Vector2(car.position.x,car.position.z)
		var found := Planner.measure(line,here)
		var d := found.x
		if d>reach:
			break
		var aim := Planner.at(line,d+10)
		var to := car.to_local(Vector3(aim.x,car.position.y,aim.y))
		car.drive(FRAME,clampf(atan2(to.x,-to.z)*4,-1,1),false,false)
		if d>1:
			aside = maxf(aside,here.distance_to(Planner.at(line,d)))
		if car.is_on_floor():
			if air>best[0]:
				best = [air,from.distance_to(car.position)]
			air = 0
			least = minf(least,car.speed)
		else:
			if air==0:
				from = car.position
			air += FRAME
			high = maxf(high,car.position.y-Relief.height(here.x,here.y))
	flights.append([b.street," (nitro)" if nitro else "",name,best[0],best[1],high,aside,pace*3.6,least*3.6])
	car.queue_free()
	running -= 1

func leap(b: Dictionary,nitro: bool,flights: Array,name: String) -> void:
	running += 1
	var line := Planner.flat(net.edges[b.edge])
	if net.edges[b.edge].from!=b.node:
		line.reverse()
	var start := minf(Planner.total(line)-8,95)
	var p := Planner.at(line,start)
	var u := (Planner.at(line,start-3)-p).normalized()
	var car := Car.new()
	car.collision_layer = 4
	car.collision_mask = 1
	car.take(Vehicle.open(name))
	world.add_child(car)
	car.position = Vector3(p.x,Relief.height(p.x,p.y)+0.3,p.y)
	car.rotation.y = atan2(-u.x,-u.y)
	car.velocity = Vector3(u.x,0,u.y)*12
	car.speed = 12
	var air := 0.0
	var best := ["",0.0,0.0,0.0]
	var from := Vector3.ZERO
	var high := 0.0
	var pace := 0.0
	var landed := false
	for i in 420:
		await physics_frame
		var here := Vector2(car.position.x,car.position.z)
		var d := Planner.measure(line,here).x
		var aim := Planner.at(line,d-9) if d>9 else b.place-b.way*60 as Vector2
		var to := car.to_local(Vector3(aim.x,car.position.y,aim.y))
		car.drive(FRAME,clampf(atan2(to.x,-to.z)*4,-1,1),false,nitro and i>40)
		driven += car.speed*FRAME
		if car.is_on_floor():
			if air>best[1]:
				best = [air,air,from.distance_to(car.position),pace]
				landed = true
			air = 0
		elif i>30:
			if air==0:
				from = car.position
				pace = car.speed*3.6
			air += FRAME
			high = maxf(high,car.position.y-Relief.height(here.x,here.y))
		if (here-b.place).dot(b.way)< -30:
			break
	var past: float = (Vector2(car.position.x,car.position.z)-b.place).dot(b.way)
	if landed and past< -28 and car.speed>15:
		flights.append([b.street," (nitro)" if nitro else "",best[1],best[2],high,best[3],name])
	else:
		check(false,b.street,"landed %s, %.0f m past the junction at %.0f m/s" % [landed,-past,car.speed])
	car.queue_free()
	running -= 1

# Around the ring, and at random through the junctions, ramps and all.
func turns() -> void:
	var lines := []
	var loop := net.outer_loop()
	loop.append(loop[0])
	lines.append(["circuito periférico",route(loop,loop_start(loop)),14.0])
	var back := loop.duplicate()
	back.reverse()
	lines.append(["circuito periférico (volta)",route(back,loop_start(back)),14.0])
	var visits := {}
	for i in 28:
		var at := random.randi()%net.nodes.size()
		var first := at
		var list := []
		while list.size()<10:
			var best := -1
			var least := INF
			for id: int in net.nodes[at].edges:
				if not list.is_empty() and id==list[-1]:
					continue
				var value: float = visits.get(id,0)+random.randf()*0.5
				if value<least:
					least = value
					best = id
			visits[best] = visits.get(best,0)+1
			list.append(best)
			at = Network.other(net.edges[best],at)
		lines.append(["percurso %d" % i,route(list,first),7.0])
	await fleet(lines)
	check(runs==lines.size() and longest_flight<AIR and worst_bump<0.08 and worst_break<BREAK,"routes driven","%d routes, %d of %d stretches, %.1f km, longest flight %.2f s, hardest bump %.3f m at %s, %.3f m over the breaks" % [lines.size(),visits.size(),net.edges.size(),driven/1000,longest_flight,worst_bump,bump_at,worst_break])

# Against the houses on the outside of the ring, with nitro and from every angle: for
# as long as it takes, nobody gets out, nor on top of anything.
func escape() -> void:
	var loop := net.outer_loop()
	for i in CARS:
		charge(net.edges[loop[i*loop.size()/CARS]])
	while running>0:
		await physics_frame
	check(runs==CARS and driven>CARS*300,"nobody gets out of the city","%d cars, %.1f km along the ring, at most %.1f m above the ground" % [runs,driven/1000,worst_bump])

func charge(e: Dictionary) -> void:
	running += 1
	var car := Car.new()
	car.collision_layer = 4
	car.collision_mask = 1
	world.add_child(car)
	var why := ""
	var steer := 0.0
	var back := 0
	for i in 60*60:
		if i%600==0:
			# Back to some place of the ring, aimed at the outside.
			var path: PackedVector3Array = e.path
			car.position = path[random.randi()%path.size()]+Vector3.UP*0.4
			var out := Vector2(car.position.x,car.position.z)
			out = Vector2(signf(out.x),0) if absf(out.x)>absf(out.y) else Vector2(0,signf(out.y))
			out = out.rotated(random.randf_range(-1.3,1.3))
			car.rotation.y = atan2(-out.x,-out.y)
			car.velocity = Vector3(out.x,0,out.y)*31
			car.speed = 31
			car.boost = 5
		if i%25==0:
			steer = random.randf_range(-1,1)
			back = 60 if car.speed<1 else maxi(0,back-25)
		await physics_frame
		var before := car.position
		car.drive(FRAME,steer,back>0,true)
		driven += minf(before.distance_to(car.position),1)
		var high := car.position.y-Relief.height(car.position.x,car.position.z)
		worst_bump = maxf(worst_bump,high)
		if not Plan.PLAYABLE_BOUNDS.grow(4).has_point(Vector2(car.position.x,car.position.z)) or high< -8:
			why = "out of the city"
			break
		if car.is_on_floor() and high>4 and e.level==0 and near_ramp(car.position)>20:
			why = "on a roof"
			break
	runs += 1
	if why!="":
		check(false,e.name,"%s at %s" % [why,car.position.round()])
	car.queue_free()
	running -= 1

func near_ramp(at: Vector3) -> float:
	var best := INF
	for e in net.edges:
		if e.structure!="solo":
			best = minf(best,Planner.measure(Planner.flat(e),Vector2(at.x,at.z)).y)
	return best

func loop_start(list: Array) -> int:
	var a: Dictionary = net.edges[list[0]]
	var b: Dictionary = net.edges[list[1]]
	return a.from if a.to==b.from or a.to==b.to else a.to

# The middle of those stretches, one after the other, with round corners.
func route(list: Array,start: int) -> PackedVector3Array:
	var line := PackedVector3Array()
	var at := start
	for id: int in list:
		var e := net.edges[id]
		var path: PackedVector3Array = e.path.duplicate()
		if e.from!=at:
			path.reverse()
		at = Network.other(e,at)
		if not line.is_empty():
			var room := 16.0
			var end := line[-1]
			while line.size()>1 and line[-1].distance_to(end)<room:
				line.remove_at(line.size()-1)
			var k := 0
			while k<path.size()-2 and path[k].distance_to(end)<room:
				k += 1
			var a := line[-1]
			var b := path[k]
			for t in [0.2,0.4,0.6,0.8]:
				var p := a.lerp(end,t).lerp(end.lerp(b,t),t)
				line.append(p)
			path = path.slice(k)
		line.append_array(path)
	return line

func breaks_off(at: Vector3) -> bool:
	return net.brows.any(func(b):
		var off := Vector2(at.x,at.z)-b.place as Vector2
		return absf(off.dot(b.way)-Atlas.BROW)<LONG and absf(off.cross(b.way))<b.half+1)

func fleet(lines: Array) -> void:
	lines = lines.duplicate()
	while not lines.is_empty() or running>0:
		while running<CARS and not lines.is_empty():
			ride(lines.pop_front())
		await physics_frame

func ride(job: Array) -> void:
	running += 1
	var curve := Curve3D.new()
	for p: Vector3 in job[1]:
		curve.add_point(p)
	# A point every metre, and how fast the bends after it allow.
	var length := curve.get_baked_length()
	var count := int(length)
	var way := PackedVector3Array()
	for k in count+1:
		way.append(curve.sample_baked(k*length/count))
	var turn := PackedFloat32Array()
	for k in count+1:
		var a := way[mini(k+4,count)]-way[k]
		var b := way[k]-way[maxi(k-4,0)]
		turn.append(absf(Vector2(a.x,a.z).angle_to(Vector2(b.x,b.z)))/4 if k>3 and k<count-3 else 0.0)
	var allowed := PackedFloat32Array()
	for k in count+1:
		var sharp := 0.0
		for j in range(k,mini(k+28,count)+1,2):
			sharp = maxf(sharp,turn[j])
		allowed.append(clampf(sqrt(9.0/maxf(sharp,0.001)),6,40))
	var car := Car.new()
	car.collision_layer = 4
	car.collision_mask = 1
	world.add_child(car)
	var ahead := way[7]-way[1]
	car.transform = Transform3D(Basis(Vector3.UP,atan2(-ahead.x,-ahead.z)),way[1]+Vector3.UP*0.4)
	var why := "time"
	var at := 1
	var flight := 0.0
	var calm := 3
	var heights := [car.position.y,car.position.y]
	var walls := 0
	for i in int(length/3*60):
		await physics_frame
		var before := car.position
		# Forwards only: roads cross over others.
		while at<count and way[at+1].distance_squared_to(before)<way[at].distance_squared_to(before):
			at += 1
		var target := car.to_local(way[mini(at+4+int(car.speed*0.35),count)])
		var pace := car.speed
		car.drive(FRAME,clampf(atan2(target.x,-target.z)*5,-1,1),car.speed>allowed[at],allowed[at]>38)
		# Nothing on a road takes a third of the speed away between two steps.
		if pace>6 and car.speed<pace*0.67:
			why = "stopped dead, from %.1f to %.1f m/s," % [pace,car.speed]
			break
		var moved := before.distance_to(car.position)
		driven += moved
		var off := Vector2(car.position.x-way[at].x,car.position.z-way[at].z).length()
		if moved>2:
			why = "leap"
			break
		if off>job[2]/2+3:
			why = "%.1f m off the street" % off
			break
		if absf(car.position.y-way[at].y)>1.6:
			why = "%.1f m off the ground" % (car.position.y-way[at].y)
			break
		# Coming down after a jump is a blow by nature, not a fault of the street.
		calm = calm+1 if not car.flying else 0
		flight = flight+FRAME if car.flying else 0.0
		if i>40 and (calm==0 or calm>2):
			longest_flight = maxf(longest_flight,flight)
			var bump := absf(car.position.y-2*heights[0]+heights[1])
			# Going down over the end of a steep slope: 23% at 31 m/s, one step long.
			if breaks_off(car.position):
				worst_break = maxf(worst_break,bump)
			elif bump>worst_bump and flight==0:
				worst_bump = bump
				bump_at = "%s %s" % [job[0],car.position.round()]
		heights = [car.position.y,heights[0]]
		walls += int(car.is_on_wall())
		if walls>30:
			why = "against a wall"
			break
		if at>=count-9:
			why = "arrived"
			break
	runs += 1
	if why!="arrived":
		check(false,job[0],"%s after %d of %d m at %s" % [why,at,count,car.position.round()])
	car.queue_free()
	running -= 1
