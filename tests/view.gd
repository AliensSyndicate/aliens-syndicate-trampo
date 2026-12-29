class_name TestView
extends "crowd.gd"
# How the city is drawn, and that it stays the same city whatever is drawn: ground
# under the wheels at any speed, no holes between the near and the distant version,
# nothing visible left out by the occluders, a match that is the same in every graphics
# profile, and wrecks that stay where they are.
# These need the clock and the screen: streaming ranges occluders holes panel. The others
# go as fast as they can: profiles alive fair ruins tunnel debris opening lean pace.
const Traffic = preload("../world/traffic.gd")
const Profile = preload("../world/view/profile.gd")
const Ranges = preload("../world/view/ranges.gd")
const Ruins = preload("../world/ruins.gd")
const Tiers = preload("../world/tiers.gd")
const Soil = preload("../world/soil.gd")
const Sector = preload("../world/roads/sector.gd")
const Pace = preload("../world/view/pace.gd")
const Kind = Body.Kind
# Metres per second with nitro, and the most squares that may be in memory.
const NITRO := 31.0
const MOST := 30
const FOLDER := "user://views"
# Profile, street and whether backwards. Only so many metres of each: it takes real time.
const DRIVES := [["medium","Avenida Paulista",false],["medium","Avenida Nove de Julho",true],["ultra","Avenida São João",false],["ultra","Avenida do Estado",false]]
const STRETCH := 600
# Street, how far along it, and metres above it.
const PLACES := [["Avenida Paulista",0.4,1.6],["Rua Direita",0.3,1.6],["Rua São Bento",0.5,2.5],["Avenida Ipiranga",0.35,4.0],
	["Viaduto do Chá",0.3,3.0],["Túnel Nove de Julho",0.4,2.0],["Avenida Nove de Julho",0.4,9.0],["Avenida Paulista",0.6,30.0]]
var stream: Node3D

func run() -> void:
	preload("../services/scene_router.gd").unlocked = true
	await open()
	tour.set_physics_process(true)
	for i in 3:
		await physics_frame
	tour.set_physics_process(false)
	var only := wishes()
	var before := Profile.current
	for title in ["streaming","ranges","occluders","holes","profiles","alive","fair","ruins","tunnel","debris","opening","lean","pace","panel"]:
		if only.is_empty() or title in only:
			await call(title)
	use(before)
	quit(int(failed))

# A new match that waits for its first step.
func open() -> void:
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	tour = current_scene.get_node("Tour")
	crowd = tour.crowd
	traffic = tour.traffic
	car = tour.car
	cam = tour.get_node("Camera")
	stream = tour.stream
	tour.set_physics_process(false)

func use(name: String) -> void:
	Profile.take(name)
	tour.quality.apply()

# The longest stretch of a street, a point for each metre.
func street(title: String,backwards := false) -> PackedVector3Array:
	var best := PackedVector3Array()
	var line := PackedVector3Array()
	for e in tour.network.edges:
		if e.name!=title:
			continue
		if not line.is_empty() and line[-1].distance_to(e.path[0])>1:
			line = PackedVector3Array()
		line.append_array(e.path)
		if line.size()>best.size():
			best = line.duplicate()
	var curve := Curve3D.new()
	for p in best:
		if curve.point_count==0 or curve.get_point_position(curve.point_count-1).distance_to(p)>0.5:
			curve.add_point(p)
	var out := PackedVector3Array()
	for d in int(curve.get_baked_length()):
		out.append(curve.sample_baked(d))
	if backwards:
		out.reverse()
	return out

func put(at: Vector3,ahead := Vector3.FORWARD) -> void:
	car.position = at+Vector3.UP*0.3
	car.rotation = Vector3(0,atan2(-ahead.x,-ahead.z),0)
	car.velocity = Vector3.ZERO
	car.speed = 0
	tour.heading = car.rotation.y

# --- the squares come and go ------------------------------------------------

# There and back again with nitro all the way, turning round at once. In real time:
# reading from the storage takes what it takes.
func streaming() -> void:
	for part: Array in DRIVES:
		var name: String = part[0]
		use(name)
		var line := street(part[1],part[2]).slice(0,STRETCH)
		put(line[0],line[3]-line[0])
		tour.gather()
		var waits: int = stream.stalls
		var gone: int = stream.departures
		stream.longest.clear()
		var most := 0
		var bare := []
		var along := 0.0
		var way := 1.0
		var ray := PhysicsRayQueryParameters3D.new()
		ray.collision_mask = 1
		var step := 0
		while way>0 or along>line.size()*0.3:
			await physics_frame
			step += 1
			along += way*NITRO/60
			if along>line.size()-3:
				way = -1.0
			var i := clampi(int(along),0,line.size()-2)
			stream.step(PackedVector3Array([line[i]]),PackedVector3Array([(line[i+1]-line[i]).normalized()*way*NITRO]))
			most = maxi(most,stream.loaded())
			if step%10==0:
				# Under the car, and as far as vehicles go.
				# Several, because one alone may fall exactly between two triangles.
				var held := false
				for off: Vector3 in [Vector3.ZERO,Vector3(0.3,0,0.2),Vector3(-0.2,0,0.3)]:
					ray.from = line[i]+off+Vector3.UP*2
					ray.to = line[i]+off+Vector3.DOWN*4
					held = held or not car.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
				if not held:
					bare.append(["under the car",i])
				for k in 12:
					var at := Vector2(line[i].x,line[i].z)+Vector2.from_angle(k*TAU/12)*Traffic.GONE
					if absf(at.x)<999 and absf(at.y)<999:
						if not stream.solid(at):
							bare.append([k,i,way])
		check(stream.stalls==waits and bare.is_empty(),"%s, %s: solid ground at %d m/s" % [name,part[1],NITRO],[line.size(),stream.stalls-waits,bare.slice(0,6)])
		check(most<=MOST and stream.departures>gone,"and only part of the city in memory",[most,stream.departures-gone,"most ms",stream.longest])

# Where one version of a square ends the other begins, and there always is one.
func ranges() -> void:
	for name: String in Profile.NAMES:
		use(name)
		var line := street("Avenida São João").slice(0,400)
		var wrong := 0
		var both := 0
		# As fast as nitro goes.
		for i in range(0,line.size(),25):
			for k in int(25/NITRO*60):
				stream.step(PackedVector3Array([line[i]]),PackedVector3Array([Vector3.ZERO]))
				await physics_frame
			for c in stream.cells.values():
				if not c.far.visible or c.far.custom_aabb!=c.box:
					wrong += 1
				if not c.ready:
					wrong += int(c.far.visibility_range_begin!=0)
					# Whatever should be complete by now is.
					wrong += int(c.box.get_center().distance_to(line[i])<Profile.open().detail-60 and stream.gap(c.bounds,Vector2(line[i].x,line[i].z))<200)
					continue
				both += 1
				for look: MeshInstance3D in c.looks:
					# Awnings, signs and balconies are on top of the walls, and may end before.
					if look.name.begins_with("Details"):
						wrong += int(look.visibility_range_end<=0 or look.visibility_range_end>c.far.visibility_range_begin or look.custom_aabb!=c.box)
						continue
					wrong += int(look.visibility_range_end!=c.far.visibility_range_begin or look.visibility_range_end_margin!=c.far.visibility_range_begin_margin or look.custom_aabb!=c.box)
		check(wrong==0 and both>50,"%s: every square is seen once from any distance" % name,[both,wrong])

# --- what is on the screen --------------------------------------------------

func picture() -> Image:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

# The camera at each place, looking all around, up and down and upside down.
func visit(look: Callable) -> void:
	current_scene.get_node("HUD").visible = false
	crowd.visible = false
	for place: Array in PLACES:
		var line := street(place[0])
		var i := int((line.size()-2)*place[1])
		put(line[i],line[i+1]-line[i])
		tour.gather()
		for k in 60:
			stream.step(PackedVector3Array([line[i]]),PackedVector3Array([Vector3.ZERO]))
			await physics_frame
		for turn in 8:
			cam.position = line[i]+Vector3.UP*place[2]
			cam.basis = Basis.looking_at(line[i+1]-line[i]).rotated(Vector3.UP,turn*TAU/8+0.2)
			cam.rotate_object_local(Vector3.RIGHT,[-0.12,0.1,-0.3,0.0][turn%4])
			cam.rotate_object_local(Vector3.BACK,[0.0,0.0,1.2,PI][turn/2])
			await look.call("%s %d" % [place[0],turn])
	current_scene.get_node("HUD").visible = true
	crowd.visible = true

# The same picture with and without the occluders. A difference is something that the
# player should have seen.
func occluders() -> void:
	var bad := []
	var saved := 0.0
	var total := 0.0
	var sum := [0]
	use("high")
	await visit(func(title: String) -> void:
		# The lights on top of the police cars blink, and would be a difference.
		Engine.time_scale = 0
		root.use_occlusion_culling = true
		var a := await picture()
		var drawn := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		root.use_occlusion_culling = false
		var b := await picture()
		var all := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		sum[0] += 1
		print("[view] %s: %.0f of %.0f thousand triangles" % [title,drawn/1000,all/1000])
		Engine.time_scale = 1
		# Where two walls meet, a pixel belongs to the one that is drawn first, and that
		# changes too. Something that is missing is larger.
		for image: Image in [a,b]:
			image.shrink_x2()
			image.shrink_x2()
		var off: Dictionary = a.compute_image_metrics(b,false)
		if off.max>16:
			bad.append([title,off.max,snappedf(off.mean,0.0001)])
			DirAccess.make_dir_recursive_absolute(FOLDER)
			a.save_jpg("%s/occluded_%d.jpg" % [FOLDER,bad.size()])
			b.save_jpg("%s/occluded_%d_all.jpg" % [FOLDER,bad.size()]))
	check(bad.is_empty() and sum[0]==PLACES.size()*8,"nothing visible is left out",bad)

# With a background that is nowhere in the city, whatever is missing shines.
func holes() -> void:
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color(1,0,1)
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color.WHITE
	cam.environment = air
	for name: String in ["low","high"]:
		use(name)
		var bad := []
		await visit(func(title: String) -> void:
			var a := await picture()
			a.resize(190,90,Image.INTERPOLATE_NEAREST)
			var view := root.get_visible_rect().size
			var missing := 0
			for x in 190:
				for y in 90:
					var c := a.get_pixel(x,y)
					# Only where one looks down on the ground.
					if c.r>0.9 and c.g<0.1 and c.b>0.9 and cam.project_ray_normal(Vector2(x+0.5,y+0.5)/Vector2(190,90)*view).y< -0.12:
						missing += 1
			if missing>0:
				bad.append([title,missing])
				DirAccess.make_dir_recursive_absolute(FOLDER)
				a.save_png("%s/hole_%s_%d.png" % [FOLDER,name,bad.size()]))
		check(bad.is_empty(),"%s: no holes in the city" % name,bad)
	cam.environment = null

# --- the profiles -----------------------------------------------------------

func profiles() -> void:
	var seen := {}
	# What the player of this phone has chosen is put back at the end.
	var theirs := FileAccess.get_file_as_bytes(Profile.FILE)
	for name: String in Profile.NAMES:
		use(name)
		var p: Profile = Profile.open()
		seen[name] = [p.resolution,p.reach,p.detail,p.lod,p.textures,p.shadows]
		check(is_equal_approx(root.scaling_3d_scale,p.resolution) and current_scene.get_node("Sun").shadow_enabled==(p.shadows>0),"%s is in use" % name,seen[name])
	check(seen.low<seen.medium and seen.medium<seen.high and seen.high<seen.ultra,"each one asks for more than the one before")
	use("ultra")
	Profile.next()
	var again := Profile.current
	Profile.shared = null
	Profile.open()
	check(again=="low" and Profile.current=="low","the choice goes round and is remembered",[again,Profile.current])
	DirAccess.remove_absolute(Profile.FILE)
	Profile.shared = null
	check(Profile.open()!=null and Profile.current=="medium","without a choice it is the middle one",Profile.current)
	if not theirs.is_empty():
		FileAccess.open(Profile.FILE,FileAccess.WRITE).store_buffer(theirs)

# --- a match goes on, seen or not -------------------------------------------

func play(name: String,steps: int,each := Callable()) -> void:
	use(name)
	Tiers.near = 40.0
	Tiers.middle = 110.0
	tour.work.random.seed = 5
	tour.restart()
	tour.work.random.seed = 5
	for i in steps:
		await physics_frame
		tour.controls = {"right":true} if i/90%4==1 else ({"left":true} if i/90%4==3 else {})
		tour.trigger = i==400
		tour._physics_process(DT)
		if each.is_valid():
			each.call(i)

# Vehicles that nobody looks at go as fast as those in the picture, near and far.
func alive() -> void:
	var last := {}
	var ways := {seen=[0.0,0],unseen=[0.0,0],far=[0.0,0]}
	var fewest := [99]
	await play("medium",2400,func(i: int) -> void:
		if i%60>0:
			return
		fewest[0] = mini(fewest[0],traffic.flow.cars.size()+traffic.broken.size())
		for npc: Node3D in traffic.flow.cars:
			var before: Vector3 = last.get(npc,npc.position)
			last[npc] = npc.position
			var move := before.distance_to(npc.position)
			if move>25:
				continue
			var away := Vector2(npc.position.x,npc.position.z).distance_to(traffic.focus)
			for key: String in ["seen" if cam.is_position_in_frustum(npc.position) else "unseen"]+(["far"] if away>Tiers.middle else []):
				ways[key][0] += move
				ways[key][1] += 1)
	var pace := {}
	for key: String in ways:
		pace[key] = snappedf(ways[key][0]/maxi(1,ways[key][1]),0.01)
	check(pace.unseen>pace.seen*0.5 and pace.far>1.5,"traffic goes on where nobody looks, in m/s",pace)
	check(fewest[0]>=34,"and nobody disappears",fewest[0])

# The very same match in two profiles, down to the last vehicle and passer-by. Each one
# starts from a new scene: whoever plays again finds everybody in another order. What is
# hit stays where it was hit. The physics engine does not tumble a wreck twice in the
# same way, not even in the same profile, and one centimetre changes all that follows.
func fair() -> void:
	var states := {}
	var hits := [0]
	for run_name: Array in [["low","low"],["low again","low"],["ultra","ultra"]]:
		Profile.take(run_name[1])
		await open()
		var notes := []
		await play(run_name[1],1500,func(i: int) -> void:
			land()
			for npc: Body in traffic.broken:
				npc.freeze = true
				for piece in npc.fragments:
					piece.freeze = true
			hits[0] = maxi(hits[0],traffic.impacts)
			if i%10==9:
				notes.append(everybody()))
		states[run_name[0]] = notes
	var again := parting(states["low"],states["low again"])
	check(again.is_empty(),"the same match twice is the same",again)
	var other := parting(states["low"],states["ultra"])
	check(other.is_empty(),"and in the lowest and the highest profile too",other)
	check(hits[0]>0,"with crashes in it",hits[0])

# Reading a square takes what it takes. Here it always takes the same number of steps.
func land() -> void:
	for c in stream.cells.values():
		while c.asked and ResourceLoader.load_threaded_get_status(Sector.file(c.id))==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			OS.delay_usec(200)

func everybody() -> Dictionary:
	var all := {"car":car.position.snapped(Vector3.ONE*0.01)}
	for i in traffic.fleet.size():
		all["body %d" % i] = [traffic.fleet[i].loose,traffic.fleet[i].position.snapped(Vector3.ONE*0.01)]
	for a: Agent in crowd.agents:
		all["%s %d" % [a.name,a.id]] = [a.mode,a.place.snapped(Vector2.ONE*0.01)]
	return all

# Where two matches stop being the same: the step, how many differ there and the first few.
func parting(one: Array,other: Array) -> Array:
	for i in one.size():
		if one[i]!=other[i]:
			var who: Array = one[i].keys().filter(func(k): return one[i][k]!=other[i][k])
			return [i*10+9,who.size(),who.slice(0,4).map(func(k): return [k,one[i][k],other[i][k]])]
	return []

# --- what is broken stays broken --------------------------------------------

func ruins() -> void:
	use("medium")
	tour.restart()
	cam.position = Vector3(0,900,0)
	cam.look_at(Vector3(0,2000,1))
	var known := []
	traffic.ruins.changed.connect(func(e): known.append([e.spot,e.down,e.revision]))
	var near: Array = traffic.props.filter(func(p): return p.spot and p.kind in [Kind.POLE,Kind.TREE,Kind.SIGNAL])
	near.sort_custom(func(a,b): return a.position.distance_squared_to(car.position)<b.position.distance_squared_to(car.position))
	var prop: Node3D = near[0]
	var spot = prop.spot
	prop.strike(Vector3.FORWARD*20,prop.position+Vector3.BACK*2)
	check(not traffic.ruins.standing(spot.id) and known==[[spot.id,true,1]],"what breaks is written down",known)
	check(traffic.ruins.of_square(traffic.ruins.entries[spot.id].square).size()==1,"and found by its square")
	# Away from there, without a jump, until its pieces are needed elsewhere.
	var home: Vector3 = car.position
	var steps := func(count: int,at: Vector3) -> void:
		for i in count:
			await physics_frame
			car.position = car.position.move_toward(at,15)
			stream.step(PackedVector3Array([car.position]),PackedVector3Array([Vector3.ZERO]))
			traffic.step(DT,car,cam)
	await steps.call(500,home+Vector3(0,0,-200))
	check(prop.spot!=spot and not traffic.ruins.standing(spot.id) and traffic.scatter.hidden.has(spot),"far away nothing stands there either",[prop.spot!=spot,traffic.scatter.hidden.has(spot)])
	await steps.call(400,home)
	check(spot.owner==null and not traffic.ruins.standing(spot.id),"coming back it is still down")
	traffic.clock += 100
	await steps.call(60,home)
	check(not traffic.ruins.standing(spot.id),"and stays so while the player is around")
	await steps.call(40,home+Vector3(0,0,-200))
	cam.position = Vector3(spot.at.x,spot.high+6,spot.at.y+12)
	cam.look_at(Vector3(spot.at.x,spot.high,spot.at.y))
	traffic.clock += 100
	await steps.call(60,home+Vector3(0,0,-200))
	check(not traffic.ruins.standing(spot.id),"and while somebody watches")
	cam.position = Vector3(0,900,0)
	cam.look_at(Vector3(0,2000,1))
	await steps.call(60,home+Vector3(0,0,-200))
	check(traffic.ruins.standing(spot.id) and not traffic.scatter.hidden.has(spot),"then it is whole again",known.back())
	# Another player tells what happened in another order.
	var book := Ruins.new()
	check(book.merge(7,Vector2(10,10),true,3) and not book.merge(7,Vector2(10,10),false,2) and not book.standing(7),"old news changes nothing")
	check(book.merge(7,Vector2(10,10),false,4) and book.standing(7),"new ones do")

# Wrecks down in a tunnel, far below the streets, and so many of them at a time that they
# would block it for the rest of the match.
func tunnel() -> void:
	use("low")
	tour.restart()
	var way = tour.streets.ways.filter(func(w): return w.title=="Túnel Nove de Julho")[0]
	# Where it is deepest, away from both ends.
	var along := 60.0
	for d in range(60,int(way.length)-60,10):
		if Soil.expect(way.at(d).x,way.at(d).y)-way.rise(d)>Soil.expect(way.at(along).x,way.at(along).y)-way.rise(along):
			along = d
	var u: Vector2 = way.heading(along)
	put(way.ground(along,way.lanes[-1]),Vector3(u.x,0,u.y))
	for i in 90:
		await physics_frame
		stream.step(PackedVector3Array([car.position]),PackedVector3Array([Vector3.ZERO]))
	traffic.look_from(car.position)
	traffic.reset()
	cam.position = car.position+Vector3.UP*2
	cam.look_at(cam.position+Vector3(u.x,-0.05,u.y))
	var steps := func(count: int) -> void:
		for i in count:
			await physics_frame
			traffic.step(DT,car,cam)
	await steps.call(30)
	var depth: float = Soil.height(Vector2(car.position.x,car.position.z))-car.position.y
	check(depth>8 and not way.cars.is_empty(),"traffic deep down in a tunnel",[snappedf(depth,0.1),way.cars.size()])
	var hit: Array = way.cars.duplicate()
	hit.sort_custom(func(a,b): return a.position.distance_squared_to(car.position)<b.position.distance_squared_to(car.position))
	hit = hit.slice(0,3)
	for npc in hit:
		npc.strike(Vector3(u.x,0.1,u.y)*14,npc.position-Vector3(u.x,0,u.y)*2)
	await steps.call(20)
	check(hit.all(func(npc): return npc.loose and not npc.freeze and npc.linear_velocity.length()>1),"a blow throws them as anywhere else")
	await steps.call(400)
	var off := 0.0
	for npc in hit:
		if npc.loose:
			var near := INF
			var high := 0.0
			for i in way.points.size():
				var d: float = way.points[i].distance_to(Vector2(npc.position.x,npc.position.z))
				if d<near:
					near = d
					high = way.deck[i]
			off = maxf(off,absf(npc.position.y-high))
	check(off<2.5,"and they come to rest on its road",snappedf(off,0.01))
	# More than anybody could drive through, twenty metres behind.
	var pile: Array = traffic.vehicles.filter(func(npc): return npc.way!=null and not npc.loose).slice(0,traffic.PILE+8)
	for i in pile.size():
		var at: Vector3 = way.ground(along-19-3*(i/3),way.lanes[0]-2+3*(i%3))+Vector3.UP
		pile[i].transform = Transform3D(Basis.looking_at(Vector3(u.x,0,u.y)),at)
		pile[i].next_slot = pile[i].transform
		pile[i].motion = Vector3.ZERO
		pile[i].strike(Vector3(u.x,0,u.y)*2,at-Vector3(u.x,0,u.y)*2)
	await steps.call(10)
	var wrecks := func() -> int: return traffic.vehicles.filter(func(npc): return npc.loose).size()
	var before: int = wrecks.call()
	await steps.call(200)
	check(before>traffic.PILE+5 and wrecks.call()==traffic.PILE,"a pile of wrecks thins out behind the player",[before,wrecks.call()])

func debris() -> void:
	use("low")
	tour.restart()
	var most := 0
	var props: Array = traffic.props.filter(func(p): return p.spot and p.kind in Body.FRAGILE)
	for prop: Node3D in props:
		traffic.breaks = 0
		prop.strike(Vector3.FORWARD*20,prop.position+Vector3.BACK*2)
	for i in int((Tiers.TIRED*2+2)*60):
		await physics_frame
		traffic.step(DT,car,cam)
		if i%30==0:
			var pieces := 0
			for prop: Node3D in traffic.broken:
				pieces += prop.fragments.size()
			most = maxi(most,pieces)
	var moving := 0
	var short := true
	for prop: Node3D in traffic.broken:
		for piece: RigidBody3D in prop.fragments:
			moving += int(not piece.sleeping)
			for look in piece.find_children("*","MeshInstance3D",true,false):
				short = short and look.visibility_range_end==Ranges.open().fragment[0]
	check(most>5 and most<=Traffic.MAX_PIECES+3,"pieces stay within their number",[props.size(),most])
	check(moving==0,"and come to rest in time",moving)
	check(short,"and are not drawn from afar")

# --- memory and pace --------------------------------------------------------

# Whoever plays one match after the other has the same memory in each one, and bodies
# never touch each other just because all of them wait in one place.
func opening() -> void:
	var rows := []
	var most := 0
	for k in 4:
		if k>0:
			change_scene_to_file("res://scenes/home.tscn")
			await scene_changed
			for i in 5:
				await process_frame
			await open()
			tour.set_physics_process(true)
		for i in 60:
			await physics_frame
			most = maxi(most,int(Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)))
			if i==30:
				# Everybody changes place at once.
				tour.restart()
		rows.append([Performance.get_monitor(Performance.OBJECT_NODE_COUNT),Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),snappedf(Performance.get_monitor(Performance.MEMORY_STATIC)/1048576,0.1)])
	tour.set_physics_process(false)
	check(most<2000,"bodies that wait do not touch each other",most)
	check(absf(rows[3][0]-rows[1][0])<30 and absf(rows[3][1]-rows[1][1])<10 and rows[3][2]<rows[1][2]+2,"one match after the other leaves nothing behind: nodes, resources, MB",rows)

# What happens when the phone runs out of memory.
func lean() -> void:
	use("ultra")
	tour.restart()
	var here := PackedVector3Array([car.position])
	var still := PackedVector3Array([Vector3.ZERO])
	for i in 2400:
		stream.step(here,still)
		if i%60==0:
			await physics_frame
	var full: int = stream.loaded()
	stream.propagate_notification(NOTIFICATION_OS_MEMORY_WARNING)
	var kept: int = stream.loaded()
	check(kept<full*0.8,"squares are given back when the phone asks for memory",[full,kept])
	var bare := []
	for c in stream.cells.values():
		var gap: float = stream.gap(c.bounds,Vector2(car.position.x,car.position.z))
		if gap<stream.SOLID and not c.ready or gap<stream.FIRM and not c.firm:
			bare.append(c.id)
		if not c.far.visible or c.ready and c.far.visibility_range_begin!=stream.LEAN:
			bare.append(["not seen",c.id])
	check(bare.is_empty(),"but the solid ground stays, and all of the city is still seen",bare)
	for i in 1200:
		stream.step(here,still)
		if i%60==0:
			await physics_frame
	check(stream.loaded()<=kept+2,"and they do not come back in this match",stream.loaded())
	await open()
	check(not stream.lean,"the next one starts afresh")

func pace() -> void:
	var p := Pace.new()
	p.set_process(false)
	var feed := func(seconds: float,took: float) -> void:
		for i in int(seconds/took):
			p.note(took)
	feed.call(30,1.0/60)
	check(p.rate==60,"who holds 60 pictures keeps them")
	feed.call(3,1.0/35)
	feed.call(10,1.0/60)
	check(p.rate==60,"a heavy moment changes nothing")
	feed.call(8,1.0/40)
	check(p.rate==30,"who does not gets a steady 30")
	feed.call(50,1.0/30)
	check(p.rate==30,"for a while")
	feed.call(12,1.0/30)
	check(p.rate==60,"then 60 are tried again")
	feed.call(8,1.0/45)
	feed.call(100,1.0/30)
	check(p.rate==30,"after another failure it waits longer",p.wait)
	while p.rate==30:
		p.note(1.0/30)
	feed.call(70,1.0/60)
	feed.call(8,1.0/45)
	check(p.rate==30 and p.wait==Pace.AGAIN,"and starts over once 60 have held",p.wait)
	p.take(60)
	for i in 40:
		p.note(1.2)
	check(p.rate==60,"being away is not being slow")
	p.free()

# The numbers on the screen of a debug build, in every language.
func panel() -> void:
	var box: Control = current_scene.get_node("HUD").diagnosis
	check(box!=null,"the diagnosis is there")
	if not box:
		return
	tour.set_physics_process(true)
	box.rate.pressed.emit()
	for i in 400:
		await process_frame
		if paused:
			tour.paused = false
			paused = false
	var now: Dictionary = tour.metrics.report()
	var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://localization/messages.json"))
	for tongue: String in words:
		if words[tongue] is Dictionary and words[tongue].has("diagnosis"):
			var text: String = words[tongue].diagnosis.format(now)
			check(not "{" in text,"%s: every number is there" % tongue,text.replace("\n"," / "))
	check(Engine.max_fps in [0,30,60] and now.fps<=66,"no more than 60 pictures",[Engine.max_fps,now.fps])
	check(now.peak>=now.ram and now.pairs>0 and now.most!="0.0","percentiles, memory and pairs are measured",[now.peak,now.ram,now.pairs,now.most])
	tour.set_physics_process(false)
