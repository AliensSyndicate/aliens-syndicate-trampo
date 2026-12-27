extends SceneTree
var car := preload("../world/hatch.gd").new()
var failed := false

func check(value: bool, title: String) -> void:
	print("PASS " if value else "FAIL ",title," ",car.position," ",car.speed)
	failed = failed or not value

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.add_child(preload("../world/blockout.gd").new())
	root.add_child(car)
	car.reset()
	for i in 220:
		await physics_frame
		car.drive(1.0/60,0,false,false)
	check(car.speed>23 and car.position.z<25 and car.is_on_floor(),"acceleration")
	for i in 40:
		await physics_frame
		car.drive(1.0/60,0,false,i==0)
	check(car.speed>30 and car.boost>4,"nitro")
	for i in 20:
		await physics_frame
		car.drive(1.0/60,1,true,false)
	check(car.drift and car.rotation.y< -0.25 and car.velocity.x>0,"drift")
	for i in 110:
		await physics_frame
		car.drive(1.0/60,0,true,false)
	check(car.speed<0.1 and not car.reversing,"brake before reverse")
	var stop := car.position
	for i in 100:
		await physics_frame
		car.drive(1.0/60,0,true,false)
	check(car.reversing and car.speed<=7.01 and (car.position-stop).dot(car.basis.z)>2,"held brake reverses")
	for i in 50:
		await physics_frame
		car.drive(1.0/60,0,false,false)
	check(not car.reversing and car.velocity.dot(-car.basis.z)>1 and car.cooldown>29,"automatic forward and recharge")
	car.position = Vector3(-30,-4.95,143.5)
	car.rotation.y = -PI/2
	car.velocity = Vector3.RIGHT*22
	var peak := -5.0
	for i in 125:
		await physics_frame
		car.drive(1.0/60,0,false,false)
		peak = maxf(peak,car.position.y)
	check(peak> -2.7 and car.position.x>10 and car.is_on_floor(),"jump and landing, peak "+str(peak))
	car.reset()
	for i in 800:
		await physics_frame
		car.drive(1.0/60,0,false,true)
	check(car.position.z< -120 and car.position.z> -148 and car.boost==0,"outer barrier and cooldown")
	for i in 120:
		await physics_frame
		car.drive(1.0/60,1,false,false)
	check(car.position.x>7,"steer away from wall")
	quit(int(failed))
