class_name TestLife
extends "crowd.gd"
# The whole game on the real map: a driver goes through the city, sometimes well
# behaved, sometimes over the sidewalks with nitro. Vehicles, objects and people
# must be there wherever the car goes, never touch anybody, and never come or go
# in front of the player.
const Traffic = preload("../world/traffic.gd")
const Soil = preload("../world/soil.gd")
const Mode = Agent.Mode
# Where each drive begins: the start of the match, the old centre, the valley of
# the 23 de Maio and the low districts.
const DRIVES := {paulista=Vector2(-598,592),centro=Vector2(-556,-141),se=Vector2(-60,-30),baixada=Vector2(79,-169)}
const SECONDS := 50
var path: Curve3D
var popped := {}
var closest := INF
# The camera one step ago.
var view: Transform3D
var ray := PhysicsRayQueryParameters3D.new()
var wall := PhysicsShapeQueryParameters3D.new()

func run() -> void:
	preload("../services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	tour = current_scene.get_node("Tour")
	crowd = tour.crowd
	traffic = tour.traffic
	car = tour.car
	cam = tour.get_node("Camera")
	ray.collision_mask = 1
	wall.shape = SphereShape3D.new()
	wall.shape.radius = 0.15
	wall.collision_mask = 1
	for i in 3:
		await physics_frame
	tour.set_physics_process(false)
	var only := wishes()
	if only.is_empty() or "start" in only:
		start()
	for title: String in DRIVES:
		if only.is_empty() or title in only:
			await drive(title)
	quit(int(failed))

func start() -> void:
	var near: Array = crowd.agents.filter(func(a): return a.mode!=Mode.AWAY and a.place.distance_to(traffic.focus)<crowd.EDGE)
	check(near.size()>35,"people where the match starts",near.size())
	var about: int = traffic.vehicles.filter(func(npc): return npc.way!=null).size()
	check(about==traffic.quota[0],"and traffic",[about,traffic.quota[0]])
	check(traffic.props.filter(func(p): return p.spot!=null).size()>15,"and objects on the sidewalks",traffic.props.filter(func(p): return p.spot!=null).size())

func seen(at: Vector3) -> bool:
	if at.distance_to(cam.position)>95 or not cam.is_position_in_frustum(at):
		return false
	ray.from = cam.position
	ray.to = at
	return car.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func pop(what: String,at: Vector3) -> void:
	if seen(at):
		popped[what] = popped.get(what,0)+1
		closest = minf(closest,at.distance_to(cam.position))
		if OS.has_environment("DETAIL"):
			print("  %s t%d %s, %.0f m from the camera, which moved %.2f m and turned %.1f degrees; car at %s, %.0f m/s" % [what,crowd.tick,at,at.distance_to(cam.position),cam.position.distance_to(view.origin),rad_to_deg((cam.basis.z).angle_to(view.basis.z)),car.position,car.speed])

func drive(title: String) -> void:
	path = tour.streets.drive(DRIVES[title])
	tour.restart()
	forget()
	popped.clear()
	closest = INF
	var random := RandomNumberGenerator.new()
	random.seed = title.hash()+int(OS.get_environment("SEED"))
	tour.work.random.seed = random.seed
	var along := 0.0
	var length := path.get_baked_length()
	car.position = path.sample_baked(0)
	car.look_at(path.sample_baked(3))
	car.position = Soil.ground(Vector2(car.position.x,car.position.z))+Vector3.UP*0.3
	crowd.last_yaw = car.rotation.y
	tour.heading = car.rotation.y
	# Everybody starts around this place.
	tour.gather()
	await physics_frame
	await physics_frame
	var stuck := 0.0
	var back := 0.0
	var swerve := 0.0
	var fewest := [999,999]
	var deserted := 0
	var astray := 0
	var who := []
	var walled := 0
	var travelled := 0.0
	var height := 0.0
	for i in SECONDS*60:
		await physics_frame
		# The place of the route ahead of the car, and how far from its middle.
		var here := car.position
		while path.sample_baked(fposmod(along,length)).distance_to(Vector3(here.x,path.sample_baked(fposmod(along,length)).y,here.z))<7+car.speed*0.25:
			along += 0.5
		if i%150==0:
			swerve = 0.0 if i<600 or i/150%3==0 else random.randf_range(-7,7)
		var goal := path.sample_baked(fposmod(along,length))
		var ahead := (path.sample_baked(fposmod(along+1,length))-goal).normalized()
		goal += Vector3(-ahead.z,0,ahead.x)*swerve
		var to := car.to_local(Vector3(goal.x,here.y,goal.z))
		var steer := atan2(to.x,-to.z)
		stuck = stuck+DT if car.speed<1 else 0.0
		if stuck>0.6:
			back = 1.6
			stuck = 0
		back -= DT
		tour.controls.clear()
		if absf(steer)>0.05:
			# On and off, like a thumb on the button.
			if absf(steer)*3>fposmod(i*0.37,1):
				tour.controls["left" if (steer<0)==(back<=0) else "right"] = true
		if back>0 or absf(steer)>0.7 and car.speed>9:
			tour.controls["brake"] = true
		tour.trigger = i%700==650
		var places: Array = crowd.agents.map(func(a): return [a.drawn(),a.mode==Mode.AWAY,a.lift])
		var lanes: Array = traffic.vehicles.map(func(n): return n.position)
		var props: Array = traffic.props.map(func(p): return p.spot)
		view = cam.transform
		tour._physics_process(DT)
		examine(places.map(func(p): return p[0]))
		travelled += here.distance_to(car.position)
		height = maxf(height,absf(car.position.y-Soil.height(Vector2(car.position.x,car.position.z))))
		for k in crowd.agents.size():
			var a: Agent = crowd.agents[k]
			if a.mode==Mode.AWAY and places[k][1] or a.drawn().distance_to(places[k][0])<3:
				continue
			if not places[k][1]:
				pop("person gone",Walks.ground(places[k][0])+Vector3.UP*(1+places[k][2]))
			if a.mode!=Mode.AWAY:
				pop("person new",Walks.ground(a.place)+Vector3.UP)
		for k in traffic.vehicles.size():
			var npc: Node3D = traffic.vehicles[k]
			if npc.position.distance_to(lanes[k])>3:
				pop("vehicle gone",lanes[k])
				pop("vehicle new",npc.position)
		for k in traffic.props.size():
			var prop: Node3D = traffic.props[k]
			if prop.spot!=props[k] and not traffic.drawing.has(prop.kind):
				if props[k]:
					pop("object gone",Soil.ground(props[k].at)+Vector3.UP*0.5)
				if prop.spot:
					pop("object new",prop.position)
		if OS.has_environment("DETAIL") and i%300==0:
			print("  %d s at %s, %.0f m/s: %d people close, %d without a place" % [i/60,traffic.focus.round(),car.speed,crowd.agents.filter(func(a): return a.mode!=Mode.AWAY and a.place.distance_to(traffic.focus)<crowd.EDGE).size(),crowd.roamers.filter(func(a): return a.mode==Mode.AWAY).size()])
		if i%30==0:
			fewest[0] = mini(fewest[0],traffic.vehicles.filter(func(n): return n.way or n.loose).size())
			var company: int = crowd.agents.filter(func(a): return a.mode!=Mode.AWAY and a.place.distance_to(traffic.focus)<crowd.EDGE).size()
			fewest[1] = mini(fewest[1],company)
			# Beside a park or at the edge of the map there is less sidewalk to fill.
			if company<45 and company<sidewalk(traffic.focus,crowd.EDGE)*0.07:
				deserted += 1
			for a: Agent in crowd.agents:
				if a.mode!=Mode.WALK or a.owner or a.place.distance_to(traffic.focus)>90:
					continue
				# Cutting a corner by the width of a foot is not walking on the street.
				if Walks.streets.kerb(a.place)<-0.25:
					astray += 1
					who.append("%d s %s #%d at %s, %.2f m from the kerb, lane %.2f to %.2f, loop %d along %.1f, awake %d" % [i/60,a.name,a.id,a.place,Walks.streets.kerb(a.place),a.lane,a.want_lane,a.loop,a.along,a.awake-crowd.tick])
				wall.transform.origin = Walks.ground(a.place)+Vector3.UP
				for hit in car.get_world_3d().direct_space_state.intersect_shape(wall,1):
					walled += 1
					if OS.has_environment("DETAIL"):
						print("  %d s wall at %s, ground %.2f, box %s, loop %d along %.1f lane %.2f, %s" % [i/60,a.place,Walks.height(a.place),hit.collider.get_child(hit.shape).shape.get("size") if hit.collider.get_child_count()>hit.shape else "",a.loop,a.along,a.lane,hit.collider.get_path()])
	check(travelled>SECONDS*8,"%s: a long drive" % title,"%.0f m" % travelled)
	check(fewest[0]>=32,"traffic all the way",fewest[0])
	check(deserted==0,"people all the way",[fewest[1],deserted])
	check(astray==0 and walled==0,"nobody strolls on the asphalt or through walls",[astray,walled,who.slice(0,3)])
	# The camera may clear a parapet just as something starts far behind it.
	check(popped.is_empty() or popped.values().max()==1 and closest>60,"nothing comes or goes in front of the player",[popped,closest])
	verdict("%s: nobody hurt" % title)

# Metres of sidewalk up to that far from a point.
func sidewalk(at: Vector2,reach: float) -> int:
	var metres := 0
	for loop in tour.streets.loops:
		for p: Vector2 in loop.points:
			metres += int(p.distance_to(at)<reach)
	return metres
