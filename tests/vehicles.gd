class_name TestVehicles
extends SceneTree
# What sets the four vehicles apart, measured on flat ground, and what is the same for
# all of them. The table is what the numbers of world/vehicles/ come to.
const Car = preload("../world/car.gd")
const Vehicle = preload("../world/vehicle.gd")
const DT := 1.0/60
const WORK := {"hatch":[3,2],"sedan":[4,3],"perua":[4,4],"van":[1,10]}
var failed := false
var stats := {}
var running := 0

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(4000,10,4000)
	ground.add_child(shape)
	ground.position.y = -5
	root.add_child(ground)
	await physics_frame
	for i in 4:
		for part: String in ["pull","turn","drift","kerb"]:
			measure(Vehicle.NAMES[i],part,Vector3(i*300-450,0,0))
	while running>0:
		await physics_frame
	var form := "%-7s %5s %7s %7s %7s %7s %7s %7s %7s"
	print(form % ["","kg","km/h","nitro","0-90%","freia","raio 8","raio +","ângulo"])
	for name: String in Vehicle.NAMES:
		var s: Dictionary = stats[name]
		print(form % [name,"%d" % Vehicle.open(name).mass,"%.0f" % (s.top*3.6),"%.0f" % (s.nitro*3.6),"%.1f s" % s.pull,"%.0f m" % s.stop,"%.1f m" % s.tight,"%.0f m" % s.wide,"%.0f°" % s.angle])
	for name: String in Vehicle.NAMES:
		var v := Vehicle.open(name)
		var s: Dictionary = stats[name]
		check(v.id==name and [v.seats,v.room]==WORK[name],name+": people and boxes",[v.seats,v.room])
		check(absf(s.top-v.top_speed)<0.1 and absf(s.nitro/s.top-1.3)<0.01,name+": nitro gives 30%",[s.top,s.nitro])
		check(absf(s.lasts-5)<0.05 and absf(s.recharge-30)<0.05,name+": 5 s of nitro and 30 s to have it again",[s.lasts,s.recharge])
		check(s.pull>1.5 and s.pull<4.5,name+": quick off the mark",s.pull)
		check(s.stop>8 and s.stop<28,name+": stops within sight",s.stop)
		check(s.angle>18 and s.angle<65,name+": drifts at an angle and does not spin round",s.angle)
		check(s.after>s.before*0.55,name+": a drift does not eat up the speed",[s.before,s.after])
		check(s.back<0.45,name+": the tires hold again soon after the brake is let go",s.back)
		# At the higher speeds of 2026-12-30 it hops a little more.
		check(s.hop<0.16 and s.air<0.12,name+": a kerb is no ramp",[s.hop,s.air])
	var order := func(key: String) -> Array: return Vehicle.NAMES.map(func(n): return stats[n][key])
	check(order.call("tight").min()==stats.hatch.tight and order.call("tight").max()==stats.van.tight,"the hatch turns in the least room and the van in the most",order.call("tight"))
	check(order.call("top").min()==stats.van.top and stats.van.top*3.6>75,"the van is the slowest, and still fun",order.call("top"))
	check(stats.sedan.top!=stats.perua.top and stats.sedan.pull!=stats.perua.pull,"sedan and perua are not the same car")
	quit(int(failed))

func measure(name: String,part: String,at: Vector3) -> void:
	running += 1
	var car := Car.new()
	car.take(Vehicle.open(name))
	car.collision_layer = 0
	car.collision_mask = 1
	root.add_child(car)
	var s: Dictionary = stats.get_or_add(name,{})
	car.position = at+Vector3({pull=0,turn=600,drift=1200,kerb=-600}[part],0.02,{pull=900,turn=0,drift=300,kerb=300}[part])
	await physics_frame
	await call(part,car,s)
	car.queue_free()
	running -= 1

func pull(car: Car,s: Dictionary) -> void:
	var time := 0.0
	s.pull = 0.0
	for i in 600:
		await physics_frame
		car.drive(DT,0,false,false)
		time += DT
		if s.pull==0 and car.speed>=car.top_speed*0.9:
			s.pull = time
	s.top = car.speed
	s.nitro = 0.0
	s.lasts = 0.0
	s.recharge = 0.0
	for i in 60*36:
		await physics_frame
		car.drive(DT,0,false,i==0)
		s.nitro = maxf(s.nitro,car.speed)
		s.lasts += DT if car.boost>0 else 0.0
		s.recharge += DT if car.cooldown>0 else 0.0
		if car.position.z< -1500:
			car.position.z += 2000
	var from := car.position
	while car.speed>0.1:
		await physics_frame
		car.drive(DT,0,true,false)
	s.stop = from.distance_to(car.position)

func turn(car: Car,s: Dictionary) -> void:
	for goal: float in [8.0,car.top_speed]:
		var angle := 0.0
		var length := 0.0
		for i in 180:
			await physics_frame
			# Held at that speed, as a driver would do with short taps on the brake.
			car.speed = goal
			car.velocity = (car.velocity if car.velocity.length()>1 else -car.basis.z).normalized()*goal
			var was := car.rotation.y
			car.drive(DT,1,false,false)
			if i>60:
				angle += absf(wrapf(car.rotation.y-was,-PI,PI))
				length += car.speed*DT
		s["tight" if goal==8 else "wide"] = length/angle

func drift(car: Car,s: Dictionary) -> void:
	for i in 400:
		await physics_frame
		car.drive(DT,0,false,false)
	s.before = car.speed
	s.angle = 0.0
	for i in 90:
		await physics_frame
		car.drive(DT,1,true,false)
		s.angle = maxf(s.angle,rad_to_deg((-car.basis.z).angle_to(car.velocity.normalized())))
	s.after = car.speed
	s.back = 0.0
	while rad_to_deg((-car.basis.z).angle_to(car.velocity.normalized()))>4 and s.back<3:
		await physics_frame
		car.drive(DT,0,false,false)
		s.back += DT

# Up a kerb and down again at full speed.
func kerb(car: Car,s: Dictionary) -> void:
	var step := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(20,0.3,12)
	step.add_child(shape)
	root.add_child(step)
	step.position = Vector3(car.position.x,0,car.position.z-180)
	s.hop = 0.0
	s.air = 0.0
	for i in 720:
		await physics_frame
		car.drive(DT,0,false,i==300)
		s.hop = maxf(s.hop,car.position.y-0.15)
		s.air += DT if i>10 and car.flying else 0.0
	step.queue_free()
