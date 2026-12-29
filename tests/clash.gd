class_name TestClash
extends SceneTree
# Two players run into each other: from behind, from the side, on a wheel, grazing, head
# on. The same blow is given to a vehicle of the traffic, next door, and both must be
# thrown alike; but the player stays on the wheels and has the car back at once.
# How it goes over the network is in net.gd.
const Body = preload("../world/traffic_body.gd")
const Clash = preload("../net/clash.gd")
const Client = preload("../net/client.gd")
const Car = preload("../world/car.gd")
const Vehicle = preload("../world/vehicle.gd")
const Kind = Body.Kind
const DT := 1.0/60
const HIGH := 60.0
const CELL := 90.0
const SPEEDS := [6.0,14.0,24.0]
const WAYS := ["rear","side","wheel","graze"]
const PAIRS := [["hatch","hatch"],["van","sedan"],["hatch","van"]]
var failed := false
var cases: Array[Dictionary] = []

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	rule()
	preload("../services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	preload("arena.gd").install(current_scene)
	var tour := current_scene.get_node("Tour")
	await physics_frame
	await physics_frame
	tour.set_physics_process(false)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(4000,10,4000)
	floor_body.add_child(shape)
	floor_body.position.y = HIGH-5
	current_scene.add_child(floor_body)
	for pair: Array in PAIRS:
		for way: String in WAYS:
			for speed: float in SPEEDS:
				place(tour,pair,way,speed,0,true)
		# Both of them driving.
		place(tour,pair,"rear",24,12,false)
		place(tour,pair,"side",20,14,false)
		place(tour,pair,"front",24,24,false)
	for i in 300:
		await physics_frame
		for c in cases:
			step(tour,c,i)
	report()
	quit(int(failed))

# The figures of the two rules side by side.
func rule() -> void:
	var off := []
	for kind: int in [Kind.CAR,Kind.VAN,Kind.TRUCK]:
		var mass: float = Body.MASSES[kind]
		off.append([Clash.thrown(mass,1000)-Body.IMPACTS[kind].push,Clash.spent(1000,mass)-Body.IMPACTS[kind].loss].map(func(d): return snappedf(d,0.01)))
	check(off.all(func(o): return absf(o[0])<0.06 and absf(o[1])<0.06),"a player weighs in a blow what a vehicle of the traffic does",off)
	var ahead := Vector3.FORWARD
	check(Clash.brought(ahead,ahead*20,ahead*10)==1.0 and Clash.brought(ahead,ahead*20,ahead*-20)==0.5 and Clash.brought(ahead,Vector3.ZERO,ahead*-9)==0.0,"who comes from behind hits, and head on both do")
	var both := [Clash.change(20,1000,1000,0.5),Clash.change(20,1000,1000,0.5)]
	check(both[0]==both[1] and both[0]>9 and both[0]<11,"head on, two equal cars stop each other",both)

func ride(model: String,parent: Node,at: Transform3D,speed: float) -> Car:
	var car := Car.new()
	car.take(Vehicle.open(model))
	car.collision_layer = 0
	car.collision_mask = 1
	parent.add_child(car)
	car.transform = at
	car.velocity = -at.basis.z*speed
	car.speed = speed
	return car

func place(tour: Node,pair: Array,way: String,speed: float,other: float,twin: bool) -> void:
	var n := cases.size()
	var at := Vector3((n%10-5)*CELL*2,HIGH+0.02,(n/10-3)*CELL*2)
	var c := {pair=pair,way=way,speed=speed,other=other,hit=-1,rest=0,seen=0.0,least=speed,fast=0.0,high=0.0,back=-1,twin=null}
	var sizes := [Vehicle.open(pair[0]).size,Vehicle.open(pair[1]).size]
	var turned := way in ["side","wheel"]
	var yaw := PI/2 if turned else (PI if way=="front" else 0.0)
	var aside: float = (sizes[0].x+sizes[1].x)/2-0.12 if way=="graze" else (sizes[1].z*0.33 if way=="wheel" else (0.3 if way=="front" else 0.0))
	var reach: float = (sizes[1].x if turned else sizes[1].z)/2+sizes[0].z/2
	# How long before they meet, and where the other one is then.
	var time := 0.4
	c.b = ride(pair[1],tour,Transform3D(Basis(Vector3.UP,yaw),at),other)
	c.b.position -= c.b.velocity*time
	c.a = ride(pair[0],tour,Transform3D(Basis.IDENTITY,at+Vector3(aside,0,reach+speed*time)),speed)
	c.a.top_speed = speed
	c.b.top_speed = maxf(other,1)
	c.b.held = other==0
	c.yaw = yaw
	cases.append(c)
	if twin:
		# A vehicle of the traffic as heavy as that player.
		var body := Body.new()
		body.setup(Kind.VAN if pair[1]=="van" else Kind.CAR,Color.RED)
		body.lane = 0
		tour.traffic.add_child(body)
		var far := at+Vector3(CELL,0,0)
		body.transform = Transform3D(Basis(Vector3.UP,yaw),far+Vector3.UP*(body.size.y/2+0.02))
		var car := ride(pair[0],tour,Transform3D(Basis.IDENTITY,far+Vector3(aside,0,(body.size.x if turned else body.size.z)/2+sizes[0].z/2+speed*time)),speed)
		car.collision_mask = 17
		car.top_speed = speed
		c.twin = {body=body,car=car,fast=0.0,least=speed}

func step(tour: Node,c: Dictionary,i: int) -> void:
	var a: Car = c.a
	var b: Car = c.b
	var old := b.rotation.y
	a.drive(DT,0,c.hit>=0 and i>c.hit+90,false)
	b.drive(DT,0,false,false)
	# As net/client.gd does it, on both sides at once.
	var meeting := a.velocity-b.velocity
	if i>=c.rest and Client.overlap(a.transform,a.size,b.transform,b.size)!=Vector3.ZERO:
		var blow := Body.Blow.between(a.transform,a.size,b.transform,b.size,meeting)
		var closing := meeting.dot(blow.way) if blow else 0.0
		if closing>Clash.TOUCH:
			c.rest = i+int(Clash.APART*60)
			if c.hit<0:
				c.hit = i
				c.closing = closing
				c.straight = Vector2(b.velocity.x,b.velocity.z).length()
				c.from = b.transform
			c.last = i
			var share := Clash.brought(blow.way,a.velocity,b.velocity)
			a.reel(-blow.way*Clash.change(closing,a.mass,b.mass,share),blow.at)
			b.reel(blow.way*Clash.change(closing,b.mass,a.mass,1-share),blow.at)
			b.held = false
			if c.other==0:
				b.top_speed = b.data.top_speed
	if c.hit>=0:
		var flat := Vector2(b.velocity.x,b.velocity.z)
		if i<=c.hit+20:
			c.least = minf(c.least,a.speed)
		# The blow alone, before the engine adds to it or the other one pushes again.
		if i<=c.hit+4:
			c.fast = maxf(c.fast,flat.length())
		c.seen += absf(angle_difference(old,b.rotation.y))
		c.high = maxf(c.high,b.position.y-c.from.origin.y)
		c.tilt = maxf(c.get("tilt",0.0),b.model.basis.y.angle_to(Vector3.UP))
		# Going where the nose points again, and forward.
		var ahead := Vector2(-b.basis.z.x,-b.basis.z.z)
		if flat.length()<1 or flat.normalized().dot(ahead)<0.98 or b.reeling>0:
			c.back = -1
		elif c.back<0:
			c.back = i-c.last
	if c.twin:
		var t: Dictionary = c.twin
		t.car.drive(DT,0,false,false)
		tour.traffic.hit(t.car)
		if t.body.loose:
			t.hit = t.get("hit",i)
			if i<=t.hit+20:
				t.least = minf(t.least,t.car.speed)
			if i<=t.hit+4:
				t.fast = maxf(t.fast,Vector2(t.body.linear_velocity.x,t.body.linear_velocity.z).length())

func report() -> void:
	print("quem bate, em quem  modo   veloc  | jogador: leva  mantém  anda  sobe  gira  volta em | NPC: leva  mantém")
	for c in cases:
		if c.hit<0:
			continue
		c.gone = Vector2(c.b.position.x-c.from.origin.x,c.b.position.z-c.from.origin.z).length()
		c.kept = c.least/c.speed
		print("%-6s %-6s %8s %4.0f %4.0f | %5.1f %4.0f%% %5.1f %5.2f %4.0f° %5.2f s | %s" % [c.pair[0],c.pair[1],c.way,c.speed,c.other,c.fast,c.kept*100,c.gone,c.high,rad_to_deg(c.seen),c.back/60.0,
			"%5.1f %4.0f%%" % [c.twin.fast,c.twin.least/c.speed*100] if c.twin else ""])
	# Grazing at a walk does not even count as one.
	var missed := cases.filter(func(c): return c.hit<0 and not (c.way=="graze" and c.speed<10)).map(name)
	check(missed.is_empty(),"every blow was felt",missed)
	bad("the player is thrown like a vehicle of the traffic",func(c): return c.twin and c.way!="graze" and absf(c.fast-c.twin.fast)>maxf(1.5,c.twin.fast*0.25))
	bad("and whoever hits goes on as after hitting one",func(c): return c.twin and absf(c.kept-c.twin.least/c.speed)>0.13)
	bad("nobody rolls over or flies away",func(c): return c.high>0.6 or c.tilt>0.4)
	bad("nobody ends up facing the other way",func(c): return c.seen>deg_to_rad(65))
	bad("everybody has the car back within a second and a half",func(c): return c.back<0 or c.back>90)
	bad("a graze is only a graze",func(c): return c.way=="graze" and (c.kept<0.95 or c.fast>c.speed*0.3 and c.fast>4))
	var hard := cases.filter(func(c): return c.speed>=20 and c.way!="graze")
	check(hard.all(func(c): return c.gone>4),"a hard blow is seen: it leaves the place",hard.map(func(c): return snappedf(c.gone,0.1)))
	check(cases.filter(func(c): return c.way=="wheel" and c.speed>6).all(func(c): return c.seen>0.25),"a blow on the wheel turns the car")

func name(c: Dictionary) -> String:
	return "%s>%s %s %d/%d" % [c.pair[0],c.pair[1],c.way,c.speed,c.other]

func bad(title: String,wrong: Callable) -> void:
	var list := cases.filter(func(c): return c.hit>=0).filter(wrong).map(name)
	check(list.is_empty(),title,list)
