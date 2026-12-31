class_name TestTraffic
extends SceneTree
const Kind = preload("../world/traffic_body.gd").Kind
var failures := 0

func check(ok: bool,title: String) -> void:
	print("PASS " if ok else "FAIL ", title)
	if not ok:
		failures += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	preload("../services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	preload("arena.gd").install(current_scene)
	var tour := current_scene.get_node("Tour")
	var traffic: Node = tour.traffic
	# The match begins once the ground can be measured.
	await physics_frame
	await physics_frame
	check(traffic.flow.cars.size()==traffic.VEHICLES and traffic.props.filter(func(p): return p.spot!=null).size()>60,"every vehicle and street furniture")
	# One of them just ahead, in the lane of the driver.
	for npc in traffic.vehicles:
		if absf(npc.position.x)<9 and npc.position.z>0:
			traffic.put_away(npc)
	traffic.put(traffic.fleet[0],tour.streets.ways.filter(func(w): return w.title=="Avenida" and w.points[0].y>100)[0],0,100)
	tour.car.position.x = traffic.fleet[0].position.x+0.3
	for i in 390:
		await physics_frame
		if i==280:
			check(tour.car.speed>12,"hatch retains momentum")
	check(traffic.impacts>0 and traffic.fleet[0].loose,"rear impact")
	check(traffic.fleet[0].collision_layer==16,"solid after impact")
	check(tour.car.speed>12 and tour.car.position.z<0,"driver continues")
	var hud := current_scene.get_node("HUD")
	hud.action("pause")
	var pos: Vector3 = traffic.fleet[1].position
	for i in 6:
		await process_frame
	check(traffic.fleet[1].position==pos,"pause")
	hud.action("pause")
	tour.restart()
	await physics_frame
	check(traffic.impacts==0 and not traffic.fleet[0].loose,"reset")
	var bike = traffic.fleet[1]
	var truck = traffic.fleet[4]
	for body in [bike,truck]:
		body.motion = Vector3.ZERO
		body.strike(Vector3.FORWARD*24,body.position+Vector3.BACK*3)
	check(bike.linear_velocity.length()>truck.linear_velocity.length()*2,"mass response")
	# A wreck in the air must hang still while paused and carry on afterwards.
	var height: float = bike.position.y
	var speed: Vector3 = bike.linear_velocity
	hud.action("pause")
	for i in 20:
		await process_frame
	check(absf(bike.position.y-height)<0.3 and bike.linear_velocity.distance_to(speed)<1,"wreck frozen by pause")
	hud.action("pause")
	hud.action("pause")
	hud.action("pause")
	for i in 5:
		await physics_frame
	check(bike.linear_velocity.length()>speed.length()*0.7,"wreck resumes its flight")
	var cone = traffic.props.filter(func(p): return p.spot and p.kind==Kind.CONE)[0]
	cone.strike(Vector3.FORWARD*16,cone.position+Vector3.BACK*2)
	check(cone.loose and cone.fragments.size()>1 and cone.fragments[0].linear_velocity.y>0,"cone breaks")
	var barricade = traffic.props.filter(func(p): return p.spot and p.kind==Kind.BARRICADE)[0]
	barricade.strike(Vector3.FORWARD*18,barricade.position+Vector3.BACK*3)
	check(barricade.fragments.size()>=3 and barricade.collision_layer==0,"breaks into pieces")
	for i in 300:
		await physics_frame
	tour.restart()
	check(barricade.fragments.is_empty() and barricade.model.visible and barricade.collision_layer==(2 if barricade.spot else 0),"restore barricade")
	check(traffic.props.all(func(p): return not p.loose and p.collision_layer==(2 if p.spot else 0)),"and everything else")
	quit(int(failures>0))
