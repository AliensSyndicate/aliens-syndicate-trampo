class_name TestImpacts
extends SceneTree
# What a blow does, for each vehicle of the player against each kind of vehicle: from
# behind, off centre, from the side, on a wheel and only grazing. Each case has a flat
# place of its own, so all of them happen at the same time.
const Body = preload("../world/traffic_body.gd")
const Kind = Body.Kind
const Car = preload("../world/car.gd")
const DT := 1.0/60
const HIGH := 60.0
const CELL := 90.0
const SPEEDS := [6.0,14.0,24.0,31.0]
static var model := "hatch"
const WAYS := ["rear","corner","side","wheel","graze"]
const KINDS := [Kind.BIKE,Kind.CAR,Kind.VAN,Kind.TRUCK,Kind.BUS]
var failed := false
var traffic: Node
var cases: Array[Dictionary] = []

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for word in OS.get_cmdline_user_args():
		model = word
	preload("../services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	preload("arena.gd").install(current_scene)
	var tour := current_scene.get_node("Tour")
	traffic = tour.traffic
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
	for kind: int in KINDS:
		for way: String in WAYS:
			for speed: float in SPEEDS:
				place(kind,way,speed)
	for i in 300:
		await physics_frame
		for c in cases:
			step(c,i)
	report()
	await astride()
	hands(tour)
	quit(int(failed))

func place(kind: int,way: String,speed: float) -> void:
	var n := cases.size()
	var at := Vector3((n%20-10)*CELL,HIGH,(n/20-8)*CELL)
	var body := Body.new()
	body.setup(kind,Color.RED)
	body.lane = 0
	var car := Car.new()
	car.take(load("res://world/vehicles/%s.tres" % model))
	car.collision_layer = 0
	car.collision_mask = 17
	var turned := way in ["side","wheel"]
	# How far to the right of the body's middle the car comes from.
	var aside := 0.0
	var reach := body.size.z/2
	if way=="corner":
		aside = body.size.x/2+car.size.x/2-0.65
	elif way=="graze":
		aside = body.size.x/2+car.size.x/2-0.12
	elif way=="wheel":
		aside = body.size.z*0.33
	if turned:
		reach = body.size.x/2
	body.transform = Transform3D(Basis(Vector3.UP,PI/2 if turned else 0.0),at+Vector3.UP*(body.size.y/2+0.02))
	traffic.add_child(body)
	traffic.add_child(car)
	car.transform = Transform3D(Basis.IDENTITY,at+Vector3(aside,0.02,reach+car.size.z/2+speed*0.25))
	car.velocity = Vector3.FORWARD*speed
	car.speed = speed
	car.top_speed = speed
	cases.append({kind=kind,way=way,speed=speed,body=body,car=car,from=body.transform,least=speed,high=0.0,tilt=0.0,spin=0.0,fast=0.0,hit=-1})

func step(c: Dictionary,i: int) -> void:
	var body: Body = c.body
	var car: Car = c.car
	car.drive(DT,0,c.hit>=0 and i>c.hit+60,false)
	traffic.hit(car)
	if body.loose and c.hit<0:
		c.hit = i
	if c.hit<0:
		return
	if i<=c.hit+20:
		c.least = minf(c.least,car.speed)
	c.high = maxf(c.high,body.position.y-c.from.origin.y)
	c.tilt = maxf(c.tilt,rad_to_deg(body.basis.y.angle_to(Vector3.UP)))
	c.spin = maxf(c.spin,body.angular_velocity.length())
	c.fast = maxf(c.fast,body.linear_velocity.length())

# What is felt in the hand goes with the size of what was hit.
func hands(tour: Node3D) -> void:
	var felt := []
	tour.vibrates = true
	for kind: int in Body.Kind.values():
		var body := Body.new()
		body.setup(kind,Color.RED)
		traffic.add_child(body)
		var each := []
		for speed: float in [4.0,25.0]:
			tour.quiet = 0
			tour.hummed = Vector2.ZERO
			tour.blow(Vector3.ZERO,Vector3.FORWARD*speed,body)
			each.append(tour.hummed)
		felt.append([Body.MASSES[kind],Body.Kind.keys()[kind],each[0],each[1]])
		body.free()
	felt.sort_custom(func(a,b): return a[0]<b[0])
	var ordered := true
	for i in range(1,felt.size()):
		for k in [2,3]:
			ordered = ordered and felt[i][k].x>=felt[i-1][k].x and felt[i][k].y>=felt[i-1][k].y
	check(ordered and felt[0][2].y>0.1,"everything that is hit is felt, the heavier the stronger",felt.map(func(f): return "%s %d ms %.2f" % [f[1],f[3].x,f[3].y]))
	check(felt[0][3].y<0.3 and felt[-1][2].y>0.7,"a cone at full speed is less than a truck at walking pace",[felt[0][3],felt[-1][2]])
	tour.quiet = 0
	tour.hummed = Vector2.ZERO
	tour.car.bumped.emit(Vector3.ZERO,15.0)
	check(tour.hummed.y>0.9,"a building is the strongest",tour.hummed)
	tour.knock(6,20)
	check(tour.hummed.y>0.9,"and a cone right after it changes nothing",tour.hummed)
	tour.quiet = 0
	tour.knock(6,20)
	tour.knock(1100,20)
	check(tour.hummed.y>0.7,"but a car right after a cone is felt",tour.hummed)
	tour.quiet = 0
	tour.hummed = Vector2.ZERO
	tour.vibrates = false
	tour.knock(5400,20)
	check(tour.hummed==Vector2.ZERO,"nothing is felt when it is turned off")

# Over wrecks in every position, rolling and sliding: the car may climb on them, but it
# never leaves faster than it came. The engine would add the speed of what it leaves.
func astride() -> void:
	var rides := []
	for i in 400:
		var at := Vector3((i%20-10)*CELL,HIGH,(i/20-8)*CELL)
		var body := Body.new()
		body.setup(KINDS[i%3],Color.BLUE)
		body.lane = 0
		traffic.add_child(body)
		var speed: float = [14.0,20.0,26.0,31.0][i/3%4]
		var turned := Basis.from_euler(Vector3(sin(i*1.3)*0.6,i*0.7,[0.0,PI/2,PI,2.6][i%4]))
		body.transform = Transform3D(turned,at+Vector3.UP*(1.0+0.3*sin(i*2.1)))
		var car := Car.new()
		car.take(load("res://world/vehicles/%s.tres" % model))
		car.collision_layer = 0
		car.collision_mask = 17
		if OS.has_environment("CARRIED"):
			car.ready.connect(func():
				car.platform_floor_layers = 0xffffffff
				car.platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_ADD_VELOCITY)
		traffic.add_child(car)
		car.transform = Transform3D(Basis.IDENTITY,at+Vector3(sin(i*2.0)*0.8,0.02,5+i%5))
		car.velocity = Vector3.FORWARD*speed
		car.speed = speed
		car.top_speed = speed
		body.strike(Vector3.FORWARD*4,body.position+Vector3.BACK*2)
		body.linear_velocity = Vector3.FORWARD*(i%7)*3
		body.angular_velocity = Vector3(sin(i*3.0),cos(i*5.0),sin(i*7.0))*4
		rides.append({car=car,top=speed,most=0.0})
	for i in 150:
		await physics_frame
		for r in rides:
			r.car.drive(DT,0,false,false)
			traffic.hit(r.car)
			r.most = maxf(r.most,Vector2(r.car.velocity.x,r.car.velocity.z).length())
	var gains: Array = rides.map(func(r): return snappedf(r.most-r.top,0.1))
	gains.sort()
	check(gains.back()<6,"a wreck under the car does not carry it away",gains.slice(-8))

func report() -> void:
	print("alvo   modo    veloc  mantém  leva  anda  sobe  tomba  gira")
	for c in cases:
		c.gone = Vector2(c.body.position.x-c.from.origin.x,c.body.position.z-c.from.origin.z).length()
		c.kept = c.least/c.speed
		print("%-6s %-7s %4.0f   %3.0f%%  %5.1f %5.1f %5.2f  %4.0f  %4.1f%s" % [Kind.keys()[c.kind],c.way,c.speed,c.kept*100,c.fast,c.gone,c.high,c.tilt,c.spin,"" if c.hit>=0 else "  (não bateu)"])
	var heavy := func(c): return c.kind!=Kind.BIKE
	check(cases.all(func(c): return c.hit>=0),"every blow was felt")
	bad("a graze throws nothing up and slows nobody down",func(c): return c.way=="graze" and heavy.call(c) and (c.high>0.2 or c.tilt>10 or c.kept<0.95))
	bad("a light blow leaves every vehicle on its wheels",func(c): return c.speed==6 and heavy.call(c) and (c.high>0.2 or c.tilt>12))
	bad("trucks and buses move with their weight and never fly",func(c): return c.kind in [Kind.TRUCK,Kind.BUS] and (c.high>0.3 or c.tilt>25))
	bad("the driver always goes on",func(c): return c.kept<0.33)
	bad("nothing leaves the ground by more than 3 m",func(c): return c.high>3)
	check(cases.any(func(c): return c.kind==Kind.CAR and c.speed==24 and c.tilt>80),"a car can roll over at 24 m/s")
	for way: String in ["rear","side"]:
		for speed: float in [14.0,24.0]:
			var taken := KINDS.map(func(k): return one(k,way,speed).fast)
			var kept := KINDS.map(func(k): return one(k,way,speed).kept)
			check(taken[0]>taken[1] and taken[1]>taken[2] and taken[2]>taken[3],"the lighter, the farther: %s at %d" % [way,speed],taken)
			check(kept[0]>kept[1] and kept[1]>kept[2] and kept[2]>kept[3],"the heavier, the harder for the driver: %s at %d" % [way,speed],kept)
	for kind: int in [Kind.CAR,Kind.VAN,Kind.TRUCK,Kind.BUS]:
		check(one(kind,"wheel",14).spin>one(kind,"side",14).spin*2,"a blow on the wheel turns it around: "+Kind.keys()[kind],[one(kind,"side",14).spin,one(kind,"wheel",14).spin])

func one(kind: int,way: String,speed: float) -> Dictionary:
	return cases.filter(func(c): return c.kind==kind and c.way==way and c.speed==speed)[0]

func bad(title: String,wrong: Callable) -> void:
	var list := cases.filter(wrong).map(func(c): return "%s %s %d" % [Kind.keys()[c.kind],c.way,c.speed])
	check(list.is_empty(),title,list)
