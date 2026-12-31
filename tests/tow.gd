extends SceneTree
# The vehicles made of parts and the ramp of the tow truck: who is in the traffic, what
# turns, and the jump over the cab from behind, parked and driving.
const Body = preload("../world/traffic_body.gd")
const Kind = Body.Kind
const Car = preload("../world/car.gd")
const Vehicle = preload("../world/vehicle.gd")
const Rig = preload("../world/rig.gd")
const Catalog = preload("../world/fleet_catalog.gd")
const Traffic = preload("../world/traffic.gd")
const DT := 1.0/60
const HIGH := 60.0
var failed := false
var traffic: Node

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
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
	fleet()
	await wheels()
	await slopes()
	var still := await jump(Vector3(0,HIGH,0),0.0,26.0,false)
	var boosted := await jump(Vector3(80,HIGH,0),0.0,26.0,true)
	var rolling := await jump(Vector3(160,HIGH,0),9.0,30.0,false)
	var slow := await jump(Vector3(240,HIGH,0),0.0,5.0,false)
	for pair: Array in [["parked",still],["with nitro",boosted],["driving",rolling]]:
		var r: Dictionary = pair[1]
		check(not r.crashed and r.high>2.6 and r.past>2.0,"the car jumps over the cab, truck "+pair[0],r)
		check(r.landed and r.left>12,"and drives on after landing, truck "+pair[0],r)
	check(boosted.far>still.far,"nitro carries it farther",[still.far,boosted.far])
	check(not slow.crashed and slow.high<2.2 and slow.past<0,"an almost stopped car climbs and is not thrown",slow)
	check(await side(Vector3(320,HIGH,0)),"a blow on the side is a crash like any other")
	# The longer cars touch the truck with their middle farther back.
	var x := 400.0
	for id: String in Vehicle.NAMES:
		for c: Array in [[0.0,14.0],[0.0,26.0],[9.0,20.0]]:
			var r := await jump(Vector3(x,HIGH,0),c[0],c[1],false,id)
			x += 80
			check(not r.crashed and r.high>2.6 and r.past>2.0,"%s jumps at %d, truck at %d" % [id,c[1],c[0]],r)
	quit(int(failed))

func fleet() -> void:
	var seen := {}
	var kinds := {}
	for i in Traffic.VEHICLES:
		var look: Array = Traffic.looks(i)
		var entry := Catalog.pick(i,look[0])
		seen[entry.id] = seen.get(entry.id,0)+1
		kinds.get_or_add(look[0],{})[entry.id] = true
	print("fleet ",seen)
	check(seen.get("spin_taxi",0)>=2 and seen.get("awbme_hatch",0)+seen.get("cosmo_mobil",0)>0,"taxis among the other cars",seen.get("spin_taxi",0))
	check(kinds[Kind.BIKE].keys().size()==2 and kinds[Kind.BIKE].has("moto_scooter") and kinds[Kind.BIKE].has("moto_street"),"both motorbikes at once",kinds[Kind.BIKE].keys())
	check(kinds[Kind.BUS].keys()==["bus_eletrico"],"every bus is the electric one")
	check(kinds[Kind.TRUCK].keys()==["vuc_bongo"],"every truck is the VUC")
	check(seen.get("guincho_accelo",0)==3,"three tow trucks")
	var paints := {}
	for i in 400:
		paints[Catalog.pick(i,Kind.BIKE).body] = true
	check(paints.size()>=12,"motorbikes in many colours",paints.size())

func wheels() -> void:
	for id: String in ["spin_taxi","bus_eletrico","vuc_bongo","guincho_accelo","moto_scooter","moto_street"]:
		var rig := Rig.new(id)
		current_scene.add_child(rig)
		rig.position = Vector3(0,HIGH+20,0)
		await process_frame
		await process_frame
		var rest: Array = rig.wheels.map(func(w): return w.spun.basis)
		# Standing: nothing turns.
		await process_frame
		var stood: bool = range(rig.wheels.size()).all(func(i): return rig.wheels[i].spun.basis.is_equal_approx(rest[i]))
		# A left bend: a little forward and a little round each picture.
		for i in 40:
			rig.rotation.y += 0.01
			rig.position += -rig.global_basis.z*0.2
			await process_frame
		var turned: bool = range(rig.wheels.size()).all(func(i): return not rig.wheels[i].spun.basis.is_equal_approx(rest[i]))
		var steers: bool = rig.fork.basis.get_euler().y>0.005 if rig.fork else rig.wheels.all(func(w): return (w.pivot.rotation.y>0.02)==w.front)
		check(stood and turned and steers,"wheels roll and the front ones steer: "+id,[stood,turned,steers,rig.wheels.size()])
		if rig.fork:
			check(rig.lean.rotation.z>0.03,"leans into the bend: "+id,rig.lean.rotation.z)
		rig.free()

func truck(at: Vector3) -> Body:
	var body := Body.new()
	body.setup(Kind.TOW,Color.WHITE)
	body.lane = 0
	body.transform = Transform3D(Basis.IDENTITY,at+Vector3.UP*body.size.y/2)
	traffic.add_child(body)
	return body

# Height of the tip of the bed over the floor.
func tail(body: Body) -> float:
	var ramp: Node3D = body.ramp
	return (ramp.global_transform*(ramp.TIP-ramp.HINGE)).y

func slopes() -> void:
	var body := truck(Vector3(-200,HIGH,0))
	for i in 30:
		await physics_frame
	check(absf(tail(body)-HIGH)<0.05,"the tail rests on the road",tail(body)-HIGH)
	body.free()
	# A road that drops behind the truck, and one that rises.
	for slope: float in [0.06,-0.06]:
		var at := Vector3(-260-slope*500,HIGH+10,0)
		var road := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(8,0.4,30)
		road.add_child(shape)
		road.transform = Transform3D(Basis(Vector3.RIGHT,slope),at+Vector3.DOWN*0.2)
		current_scene.add_child(road)
		var other := truck(at)
		for i in 60:
			await physics_frame
		var ground := at.y-sin(slope)*other.ramp.TIP.z
		check(absf(tail(other)-ground)<0.08,"and follows a slope of %.2f" % slope,tail(other)-ground)
		other.free()

func drive_car(at: Vector3,speed: float,id := "hatch") -> Car:
	var car := Car.new()
	car.take(load("res://world/vehicles/%s.tres" % id))
	car.collision_layer = 0
	car.collision_mask = 17
	traffic.add_child(car)
	car.transform = Transform3D(Basis.IDENTITY,at)
	car.velocity = Vector3.FORWARD*speed
	car.speed = speed
	car.top_speed = speed
	return car

func jump(at: Vector3,pace: float,speed: float,nitro: bool,id := "hatch") -> Dictionary:
	var body := truck(at)
	for i in 10:
		await physics_frame
	var car := drive_car(at+Vector3(0,0.02,16),speed,id)
	var out := {crashed=false,high=0.0,past=-99.0,landed=false,far=0.0,left=0.0}
	var up := false
	for i in 200:
		body.motion = Vector3.FORWARD*pace
		body.position += body.motion*DT
		car.drive(DT,0,false,nitro and not out.landed)
		traffic.hit(car)
		await physics_frame
		out.crashed = out.crashed or body.loose
		var height := car.position.y-HIGH
		out.high = maxf(out.high,height)
		# Metres past the nose of the truck.
		out.past = maxf(out.past,body.position.z-4.07-car.position.z)
		up = up or height>2.0
		if up and not out.landed and car.is_on_floor() and height<0.3:
			out.landed = true
			out.far = body.position.z-car.position.z
			out.left = car.speed
		if out.landed or speed<10 and i>150:
			break
	car.free()
	body.free()
	return out

func side(at: Vector3) -> bool:
	var body := truck(at)
	for i in 10:
		await physics_frame
	var car := drive_car(at+Vector3(8,0.02,1.5),18.0)
	car.rotation.y = PI/2
	car.velocity = Vector3.LEFT*18
	for i in 60:
		car.drive(DT,0,false,false)
		traffic.hit(car)
		await physics_frame
		if body.loose:
			break
	var crashed := body.loose
	car.free()
	# The sound of the wreck still follows it: it is put away, not freed.
	body.hide()
	return crashed
