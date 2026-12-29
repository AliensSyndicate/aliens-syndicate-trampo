class_name TestChaos
extends SceneTree
# Phase 2 acceptance: traffic reacts to obstacles, the driver is favoured and
# street furniture breaks, stays within budget and comes back out of sight.
const C = preload("../world/circuit.gd")
const Kind = preload("../world/traffic_body.gd").Kind
const DT := 1.0/60
var failed := false
var tour: Node3D
var traffic: Node
var car: CharacterBody3D
var cam: Camera3D

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func run() -> void:
	preload("../services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	preload("arena.gd").install(current_scene)
	tour = current_scene.get_node("Tour")
	traffic = tour.traffic
	car = tour.car
	cam = tour.get_node("Camera")
	# The match begins once the ground can be measured.
	await physics_frame
	await physics_frame
	tour.set_physics_process(false)
	await parked_driver()
	await wreck_on_avenue()
	await resting_wrecks()
	await furniture()
	await rolled_over()
	await visibility()
	await budget()
	await regeneration()
	await stress()
	quit(int(failed))

# With the car out of the way, or by request, life goes on around the middle of
# the track.
func start(where: Vector3,middle := where.x>=200) -> void:
	traffic.anchor = Vector2.ZERO if middle else Vector2.INF
	tour.restart()
	car.position = where
	car.velocity = Vector3.ZERO
	car.boost = 0
	car.cooldown = 0
	# Let the physics server see the restored bodies.
	await physics_frame

func ground(x: float,z: float,lift := 0.02) -> Vector3:
	return C.point(x,z)+Vector3.UP*lift

func simulate(seconds: float,each := Callable()) -> void:
	for i in int(seconds*60):
		await physics_frame
		traffic.step(DT,car,cam)
		if each.is_valid():
			each.call()

# Traffic already on top of the spot has no chance to react, so wait for a gap.
func wait_for_gap(z: float) -> void:
	var clear := false
	while not clear:
		await simulate(0.1)
		clear = traffic.flow.cars.all(func(npc): return absf(npc.position.x)>9 or npc.position.z<z-8 or npc.position.z>z+24)

# Those who come up behind that body in its own lane, and how many of them get
# past it. Watches at least 40 s, and until three did or two minutes are over.
func stream(body: Node3D) -> Array:
	var came := {}
	var past := {}
	for i in 24:
		await simulate(5,func():
			if body!=car:
				body.unseen = 0
			for npc in traffic.flow.cars:
				var at: Vector3 = npc.position-body.position
				if npc==body or npc.basis.z.z<0.7:
					continue
				# In its own lane or in the one beside it: with few cars about, most are
				# already there.
				if absf(at.x)<(1.2 if body==car else 5.0) and at.z>8 and at.z<30:
					came[npc] = true
				elif came.has(npc) and at.z<-8:
					past[npc] = true)
		if i>=7 and past.size()>=3 and came.size()-past.size()<=1:
			break
	return [came.size(),past.size()]

func parked_driver() -> void:
	await start(Vector3(300,0,300))
	await wait_for_gap(-50)
	car.position = ground(2,-50)
	var flowed := await stream(car)
	check(traffic.impacts==0,"traffic never hits a parked driver",traffic.impacts)
	check(traffic.flow.detours>0 and flowed[1]>=3 and flowed[0]-flowed[1]<=1,"traffic goes around the parked driver",flowed)

func wreck_on_avenue() -> void:
	await start(Vector3(300,0,300))
	var wreck: Node = traffic.fleet[1]
	await wait_for_gap(-45)
	wreck.loose = true
	wreck.watch(true)
	wreck.freeze = false
	wreck.collision_layer = 16
	wreck.linear_velocity = Vector3.ZERO
	wreck.global_transform = Transform3D(Basis.IDENTITY,ground(2,-45,wreck.size.y/2+0.03))
	var spot: Vector3 = wreck.position
	var flowed := await stream(wreck)
	check(spot.distance_to(wreck.position)<0.5,"wreck is not rammed",spot.distance_to(wreck.position))
	check(flowed[1]>=2 and flowed[0]-flowed[1]<=1,"traffic keeps flowing past a wreck",flowed)

func resting_wrecks() -> void:
	var kept := {}
	var moved := {}
	for index in [1,0,2,4]:
		await start(ground(4,70,0.35))
		for other in traffic.fleet:
			other.collision_layer = 0
		var body: Node = traffic.fleet[index]
		body.loose = true
		body.watch(true)
		body.freeze = false
		body.collision_layer = 16
		body.global_transform = Transform3D(Basis.IDENTITY,ground(4,30,body.size.y/2+0.03))
		var slowest := INF
		var hit := false
		for i in 330:
			await physics_frame
			car.drive(DT,0,false,false)
			traffic.hit(car)
			hit = hit or car.position.distance_to(body.position)<3+body.size.z/2
			if hit:
				slowest = minf(slowest,car.speed)
		kept[body.kind] = slowest
		moved[body.kind] = 30-body.position.z
	check(kept[Kind.BIKE]>18,"a fallen bike barely slows the driver",kept[Kind.BIKE])
	check(kept[Kind.CAR]>12 and kept[Kind.VAN]>7,"wrecked car and van are pushed",[kept[Kind.CAR],kept[Kind.VAN]])
	check(kept[Kind.TRUCK]>2 and kept[Kind.TRUCK]<kept[Kind.VAN],"truck is a hard jolt, not a wall",kept[Kind.TRUCK])
	check(moved[Kind.TRUCK]<moved[Kind.CAR],"truck moves less than a car",moved)

func furniture() -> void:
	for kind in [Kind.POLE,Kind.TREE,Kind.CART,Kind.SIGNAL,Kind.BARRICADE,Kind.CRATES,Kind.BENCH,Kind.SIGN,Kind.VASE,Kind.BOOTH,Kind.STALL]:
		await start(Vector3(300,0,300))
		# Along the avenue: the outer streets end at a slope, and pieces would roll on.
		var props: Array = traffic.props.filter(func(p): return p.spot and p.kind==kind and absf(p.position.x)<15 and absf(p.position.z)<100)
		if props.is_empty():
			props = traffic.props.filter(func(p): return p.spot and p.kind==kind)
		if props.is_empty():
			check(false,"there is a %s around" % Kind.keys()[kind],[traffic.anchor,traffic.focus,traffic.spare[kind].size(),traffic.props.filter(func(p): return p.spot).size()])
			continue
		var prop: Node = props[0]
		var place: Transform3D = prop.global_transform
		car.position = place.origin*Vector3(1,0,1)+Vector3(0,C.height(place.origin.z)+0.02,2.3)
		car.velocity = Vector3.FORWARD*22
		traffic.hit(car)
		var parts: int = prop.fragments.size()
		var hidden: bool = not prop.model.is_visible_in_tree() and prop.collision_layer==0
		var keeps := car.velocity.length()>22*0.9
		await simulate(8)
		var resting: bool = prop.fragments.all(func(p): return p.sleeping or p.linear_velocity.length()<0.3)
		check(parts==prop.parts.size() and parts>=2 and hidden and keeps and resting,"%s breaks into its parts and settles" % Kind.keys()[kind],[parts,hidden,keeps,resting])

# A van on the roof of the car: it is thrown off, and the street holds.
func rolled_over() -> void:
	await start(ground(2,40))
	car.rotation = Vector3.ZERO
	for i in 30:
		await physics_frame
		car.drive(DT,0,true,false)
	var van: Node = traffic.vehicles.filter(func(n): return n.kind==Kind.VAN)[0]
	traffic.flow.leave(van)
	van.loose = true
	van.watch(true)
	van.freeze = false
	van.collision_layer = 16
	van.global_transform = Transform3D(Basis(Vector3.FORWARD,PI),car.position+Vector3.UP*(1.75+van.size.y/2))
	van.linear_velocity = Vector3.DOWN*9
	var lowest := 0.0
	for i in 60*5:
		await physics_frame
		car.drive(DT,sin(i*0.1),i%90>60,false)
		lowest = minf(lowest,car.position.y-C.height(car.position.z))
	check(lowest>-0.3,"nothing presses the car through the street",lowest)

# The closest object of a kind, moved to a given place.
func stand(kind: int,x: float,z: float) -> Node3D:
	var place := ground(x,z)
	var props: Array = traffic.props.filter(func(p): return p.spot and p.kind==kind)
	props.sort_custom(func(a,b): return a.position.distance_to(place)<b.position.distance_to(place))
	var prop: Node3D = props[0]
	prop.original = Transform3D(Basis.IDENTITY,ground(x,z,prop.size.y/2+0.015))
	prop.next_slot = prop.original
	traffic.restore(prop)
	return prop

# Debris may cross the view for an instant, never hide the car for long.
func visibility() -> void:
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 8
	var longest := {}
	for kind in [Kind.TREE,Kind.CART,Kind.POLE]:
		for speed in [10.0,20.0,30.0]:
			await start(ground(9.8,70,0.1))
			tour.set_physics_process(true)
			var prop := stand(kind,8.9 if kind==Kind.POLE else 10.0,40)
			car.position = ground(prop.position.x,prop.position.z+14,0.1)
			car.velocity = Vector3.FORWARD*speed
			car.top_speed = speed
			var hidden := 0.0
			for i in 150:
				await physics_frame
				# Hidden means covered across its whole width, not crossed by a thin post.
				var covered := true
				for side in [-0.8,0.0,0.8]:
					ray.from = cam.position
					ray.to = car.position+Vector3.UP+car.basis.x*side
					if car.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
						covered = false
				hidden = hidden+DT if covered else 0.0
				var name := "%s %d" % [Kind.keys()[kind],speed]
				longest[name] = snappedf(maxf(longest.get(name,0.0),hidden),0.01)
			check(prop.loose,"%s was hit at %d m/s" % [Kind.keys()[kind],speed],[car.position,car.speed,tour.crowd.holds,tour.crowd.rescues,traffic.impacts])
	car.top_speed = 24
	tour.set_physics_process(false)
	check(longest.values().max()<0.4,"debris never hides the car for long",longest)

func budget() -> void:
	await start(Vector3(300,0,300))
	var props: Array = traffic.props.filter(func(p): return p.spot and p.kind in [Kind.POLE,Kind.TREE])
	for i in props.size():
		if i%3==0:
			traffic.breaks = 0
		props[i].strike(Vector3.FORWARD*20,props[i].position+Vector3.BACK*2)
		traffic.broken = traffic.fleet.filter(func(p): return p.loose)
	var pieces := 0
	for prop in props:
		pieces += prop.fragments.size()
	check(props.all(func(p): return p.loose),"every prop still reacts past the budget",props.size())
	check(pieces<=traffic.MAX_PIECES+3,"debris stays within budget",pieces)
	await simulate(1)

func regeneration() -> void:
	await start(ground(4,70,0.35),true)
	var prop: Node = traffic.props.filter(func(p): return p.spot and p.kind==Kind.POLE and p.position.z<-60)[0]
	prop.strike(Vector3.FORWARD*20,prop.position+Vector3.BACK*2)
	cam.position = prop.position+Vector3(0,3,30)
	cam.look_at(prop.position)
	car.position = Vector3(300,0,300)
	await simulate(32)
	check(prop.loose,"debris stays while the camera watches")
	cam.look_at(cam.position+Vector3.BACK*10)
	car.position = prop.original.origin
	await simulate(32)
	check(prop.loose,"debris stays while the driver is near")
	car.position = Vector3(300,0,300)
	await simulate(25)
	check(prop.loose,"waits thirty seconds")
	await simulate(8)
	check(not prop.loose and prop.fragments.is_empty() and prop.model.visible,"comes back intact out of sight")

# Two minutes of reckless random driving with nitro.
func stress() -> void:
	seed(77)
	await start(ground(4,70,0.35))
	tour.set_physics_process(true)
	var stuck := 0.0
	var longest := 0.0
	var worst := 0.0
	var wrecks := 0
	var top := 0.0
	var fallen := 0.0
	# Five minutes in steps: the phone takes several of them in each frame.
	var begun := Engine.get_physics_frames()
	var step := 0
	var past := -1
	while step<5*60*60:
		if past<0 or step/25!=past/25:
			tour.controls.clear()
			var roll := randf()
			if roll<0.3:
				tour.controls["left"] = true
			elif roll<0.6:
				tour.controls["right"] = true
			# Reverse out like a player would when pressed against a wall.
			if stuck>1 or randf()<0.07:
				tour.controls["brake"] = true
		tour.trigger = past<0 or step/600!=past/600
		var tally := past<0 or step/30!=past/30
		await physics_frame
		past = step
		step = Engine.get_physics_frames()-begun
		stuck = stuck+DT*(step-past) if car.speed<0.6 else 0.0
		longest = maxf(longest,stuck)
		worst = maxf(worst,maxf(absf(car.position.x)-1000,absf(car.position.z)-1000))
		if tally:
			wrecks = maxi(wrecks,traffic.broken.size())
			for body in traffic.broken:
				fallen = maxf(fallen,-body.position.y)
		# What is left at the end of each step is what gets drawn.
		await process_frame
		for body in traffic.broken:
			top = maxf(top,body.linear_velocity.length())
			for piece in body.fragments:
				top = maxf(top,piece.linear_velocity.length())
	check(fallen<20,"no wreck falls forever",fallen)
	check(worst<=0,"driver stays inside the boundary",worst)
	check(longest<6,"driver is never stuck for long",longest)
	check(top<41 and is_finite(top),"no runaway impulses",top)
	check(traffic.impacts>5 and step<5*60*60+60,"plenty of chaos",[traffic.impacts,wrecks,step])
