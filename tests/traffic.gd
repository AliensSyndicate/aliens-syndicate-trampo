extends SceneTree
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
	var tour := current_scene.get_node("Tour")
	var traffic: Node = tour.traffic
	check(traffic.flow.groups.map(func(g): return g.size())==[14,14,6,6] and traffic.fleet.size()>150,"40 vehicles and street furniture")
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
	var cone = traffic.fleet[40]
	cone.strike(Vector3.FORWARD*16,cone.position+Vector3.BACK*2)
	check(cone.loose and cone.linear_velocity.y>0,"cone")
	var barricade = traffic.fleet[45]
	barricade.strike(Vector3.FORWARD*18,barricade.position+Vector3.BACK*3)
	check(barricade.fragments.size()==3 and barricade.collision_layer==0,"three pieces")
	for i in 300:
		await physics_frame
	tour.restart()
	check(barricade.fragments.is_empty() and barricade.collision_layer==2,"restore barricade")
	quit(int(failures>0))
