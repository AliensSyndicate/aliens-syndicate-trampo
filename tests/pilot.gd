extends SceneTree
# A controlled stretch of the starting avenue, with no random city traffic.
const Pilot = preload("../net/pilot.gd")
const Grid = preload("../net/grid.gd")
const Car = preload("../world/car.gd")
const Vehicle = preload("../world/vehicle.gd")
const DT := 1.0/60.0
var failed := false
var start := Grid.place(8)
var fwd := Grid.forward()
var right := Grid.right()
var random := RandomNumberGenerator.new()

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func box(at: Vector3,size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.transform = Transform3D(start.basis,at)
	root.add_child(body)

func driver() -> Car:
	var car := Car.new()
	car.collision_layer = 0
	car.collision_mask = 0
	root.add_child(car)
	car.take(Vehicle.open("hatch"))
	car.transform = start
	return car

func run() -> void:
	random.seed = 41
	box(start.origin+fwd*52.0-Vector3.UP*0.5,Vector3(40,1,150))
	# A post catches a corner of the front bumper, outside a centre ray.
	box(start.origin+fwd*9.0-right*0.85+Vector3.UP,Vector3(0.18,2,0.12))
	var car := driver()
	var slow := driver()
	var d := Pilot.Driver.new()
	await physics_frame
	var pushed := Pilot._safe_push(car,fwd*26.0)
	check(pushed.length()>5 and pushed.length()<7.1,"side impact cannot push a corner through a thin wall",pushed.length())
	start.origin += fwd*14.0
	for blocked in [false,true]:
		car.transform = start
		slow.transform = start
		slow.position += fwd*18.0
		slow.velocity = fwd*6.0
		var cars := [slow]
		if blocked:
			var alongside := driver()
			alongside.position += fwd*12.0+right*Pilot.PASS_WIDTH
			alongside.velocity = slow.velocity
			cars.append(alongside)
		Pilot.start(d,car,null,random)
		Pilot.launch(d,car,120.0)
		d.cruise = 21
		d.speed = 13
		var crossed := false
		var widest := 0.0
		for i in 300:
			if i%6==0:
				Pilot.look_ahead(d,car,[],6*DT,cars)
			Pilot.drive(d,car,DT,null)
			for other: Car in cars:
				other.position += other.velocity*DT
				if Pilot.overlap(car.transform,car.size,other.transform,other.size)!=Vector3.ZERO:
					crossed = true
			widest = maxf(widest,absf((car.position-start.origin).dot(right)))
		var lead := (car.position-slow.position).dot(fwd)
		var lateral := absf((car.position-start.origin).dot(right))
		if blocked:
			check(not crossed and lead< -4 and widest<0.1,"brakes with an occupied passing lane",[lead,widest])
		else:
			check(not crossed and lead>6 and widest>2 and lateral<0.5,"passes a moving car without overlap and returns to lane",[lead,widest,lateral])
	car.transform = start
	slow.transform = start
	slow.position += fwd*(car.size.z-0.6)
	car.velocity = fwd*18
	slow.velocity = Vector3.ZERO
	var other := Pilot.Driver.new()
	Pilot.resolve_bot_pair(car,d,slow,other,1000.0)
	var left := Pilot.overlap(car.transform,car.size,slow.transform,slow.size)
	check(left.length()<0.001 and other.car_hits==1 and other.drift.dot(fwd)>0,"two bumpers separate and exchange momentum",left)
	quit(int(failed))
