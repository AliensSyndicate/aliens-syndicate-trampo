class_name TestDrive
extends SceneTree
const Car = preload("../world/car.gd")
const Plan = preload("../world/city_plan.gd")
const Arena = preload("arena.gd")
const Network = preload("../world/roads/network.gd")
var car := Car.new()
var failed := false
var pending := 0
var graph: Network

func check(value: bool, title: String,vehicle: Car = null) -> void:
	if not vehicle:
		vehicle = car
	print("PASS " if value else "FAIL ",title," ",vehicle.position," ",vehicle.speed)
	failed = failed or not value

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	# The car alone, on a track that does not change with the map.
	var track := Arena.new()
	root.add_child(track)
	root.add_child(car)
	car.collision_layer = 4
	car.home = Arena.start()
	car.reset()
	for i in 220:
		await physics_frame
		car.drive(1.0/60,0,false,false)
	check(car.speed>23 and car.position.z<25 and car.is_on_floor(),"acceleration")
	for i in 40:
		await physics_frame
		car.drive(1.0/60,0,false,i==0)
	check(car.speed>car.top_speed*1.25 and car.boost>4,"nitro")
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
	# Two wrecks that will not budge, closer together than the car is wide.
	car.reset()
	var ahead := -car.basis.z
	var wrecks: Array[RigidBody3D] = []
	for side in [-1,1]:
		var wreck := RigidBody3D.new()
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(2,2,4)
		collider.shape = shape
		wreck.add_child(collider)
		wreck.freeze = true
		wreck.transform = Transform3D(car.basis,car.position+ahead*14+car.basis.x*side*1.8+Vector3.UP)
		track.add_child(wreck)
		wrecks.append(wreck)
	for i in 240:
		await physics_frame
		car.drive(1.0/60,0,false,false)
	var caught := car.position
	check(car.speed<1 and caught.distance_to(car.home.origin)>5,"caught between wrecks it does not claim to be moving")
	for i in 110:
		await physics_frame
		car.drive(1.0/60,0,true,false)
	check(car.reversing and car.speed<=7.01 and (car.position-caught).dot(ahead)< -2,"and backs out of there")
	for wreck in wrecks:
		wreck.free()
	car.reset()
	car.position = Vector3(-30,-4.95,143.5)
	car.rotation.y = -PI/2
	car.velocity = Vector3.RIGHT*22
	var peak := -5.0
	for i in 125:
		await physics_frame
		car.drive(1.0/60,0,false,false)
		peak = maxf(peak,car.position.y)
	check(peak> -2.7 and car.position.x>10 and car.is_on_floor(),"jump and landing, peak "+str(peak))
	# Now the city itself. These independent runs share its collision shapes and
	# the same physics ticks. No car collides with another.
	track.free()
	root.add_child(preload("../world/blockout.gd").new())
	graph = load(Network.HERE)
	await physics_frame
	await physics_frame
	# Avenues without a pillar or a plinth standing on them: this is about the driving, and
	# whether the way is clear is a matter for the test of the map.
	for title in ["Rua da Consolação","Avenida Nove de Julho","Avenida São João","Avenida Rio Branco"]:
		for direction: int in [1,-1]:
			crossing(title,direction)
	car.home = null
	car.reset()
	for i in 90:
		await physics_frame
		car.drive(1.0/60,0,i>30,false)
	check(car.is_on_floor(),"the match starts on the ground")
	# A match may go down to the river without being sent back to the start.
	var lowest := Vector2.ZERO
	for n in graph.nodes:
		if n.level==0 and n.y<Plan.point(lowest.x,lowest.y).y:
			lowest = n.at
	car.reset()
	car.position = Plan.point(lowest.x,lowest.y)+Vector3.UP*0.3
	for i in 60:
		await physics_frame
		car.drive(1.0/60,0,i>20,false)
	check(Vector2(car.position.x,car.position.z).distance_to(lowest)<20,"the lowest street is not a fall")
	car.reset()
	# From the ring road in the north, straight at the edge of the map.
	var gate: Vector2 = graph.nodes[graph.edges.filter(func(e): return e.name=="Rua da Cantareira")[0].from].at
	car.position = Plan.point(gate.x,gate.y)+Vector3.UP*0.3
	car.rotation = Vector3.ZERO
	for i in 800:
		await physics_frame
		car.drive(1.0/60,0,false,true)
	check(car.position.z<=gate.y+1 and car.position.z> -960 and car.boost==0,"outer barrier and cooldown")
	var wall := car.position
	for i in 120:
		await physics_frame
		car.drive(1.0/60,1,false,false)
	check(car.position.distance_to(wall)>3 and car.speed>5,"steer away from wall")
	while pending>0:
		await physics_frame
	quit(int(failed))

# The middle of a street, from its first junction to its last.
func avenue(title: String) -> PackedVector2Array:
	var line := PackedVector2Array()
	for e in graph.edges:
		if e.name==title:
			for p: Vector3 in e.path.slice(0 if line.is_empty() else 1):
				line.append(Vector2(p.x,p.z))
	return line

# The curve only guides the steering and measures departure from the street.
# The height is only checked against falling through: the drawn street may be some
# way off the solid ground, which is for the test of the map to say.
# Every position after launch comes from the normal controller of the car.
func crossing(title: String,direction: int) -> void:
	pending += 1
	var line := avenue(title)
	if direction<0:
		line.reverse()
	var path := Curve3D.new()
	path.bake_interval = 2.0
	for i in line.size()-1:
		var steps := maxi(1,ceili(line[i].distance_to(line[i+1])/2))
		for k in steps:
			var at := line[i].lerp(line[i+1],float(k)/steps)
			path.add_point(Plan.point(at.x,at.y))
	var length := path.get_baked_length()
	var vehicle := Car.new()
	vehicle.collision_layer = 4
	vehicle.collision_mask = 1
	car.add_sibling(vehicle)
	vehicle.position = path.sample_baked(0)+Vector3.UP*0.3
	var ahead := path.sample_baked(6)-vehicle.position
	vehicle.rotation.y = atan2(-ahead.x,-ahead.z)
	var reached := false
	var fastest := 0.0
	var why := "time"
	for i in int(length/20*60)+600:
		await physics_frame
		var before := vehicle.position
		var travel := path.get_closest_offset(before)
		var target := vehicle.to_local(path.sample_baked(minf(travel+10,length)))
		vehicle.drive(1.0/60,clampf(atan2(target.x,-target.z)*7,-1,1),false,true)
		fastest = maxf(fastest,vehicle.speed)
		var gap := vehicle.position-path.sample_baked(travel)
		# A ceiling reported under the wheels is a slip of the engine: see car.gd.
		if vehicle.is_on_wall() or vehicle.is_on_ceiling() and not vehicle.phantom():
			why = "wall"
			break
		if before.distance_to(vehicle.position)>2:
			why = "leap"
			break
		if Vector2(gap.x,gap.z).length()>6 or gap.y< -4:
			why = "off the street"
			break
		if travel>=length-1:
			reached = vehicle.speed>15
			why = "arrived"
			break
	check(reached and length>250 and fastest>28,"%s dir %d | %d m, max speed %.1f, %s" % [title,direction,length,fastest,why],vehicle)
	vehicle.queue_free()
	pending -= 1
