class_name TestCrowd
extends SceneTree
# Section 23.3 of the design document: goes for people in every way that it lists. They
# must react when a vehicle is some two metres away and not before, only if they are in its
# way, and whatever still goes through somebody must not change its course at all.
const Phone = preload("phone.gd")
const C = preload("../world/circuit.gd")
const Walks = preload("../world/crowd/walks.gd")
const Agent = preload("../world/crowd/agent.gd")
const Body = preload("../world/traffic_body.gd")
const DT := 1.0/60
var failed := false
var tour: Node3D
var crowd: Node3D
var traffic: Node
var car: CharacterBody3D
var cam: Camera3D
# Who got out of the way: how far the closest vehicle was when they started, and at what
# speed. Those that it went through all the same are in the second.
var dodged := {}
var crossed_through := {}
# Started too early, or did not even notice.
var early := []
var ignored := {}
# Steps in a row inside something that stands still.
var trapped := {}
var worst := 0
var reacting := {}
var jumps := 0.0
var speeds := {}
var wildest := 0.0
var shouts := 0
const BUSY := [Agent.Mode.DODGE,Agent.Mode.RUN,Agent.Mode.SHOCK,Agent.Mode.FLY,Agent.Mode.LAND]

func _initialize() -> void:
	run.call_deferred()

func wishes() -> PackedStringArray:
	return Phone.words()

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func run() -> void:
	preload("../services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	preload("arena.gd").install(current_scene)
	tour = current_scene.get_node("Tour")
	crowd = tour.crowd
	traffic = tour.traffic
	car = tour.car
	cam = tour.get_node("Camera")
	# The match begins once the ground can be measured.
	await physics_frame
	await physics_frame
	tour.set_physics_process(false)
	crowd.shouted.connect(func(_a,_g): shouts += 1)
	var only := wishes()
	for title in ["population","routine","space","distance","untouched","parked","sidewalks","weaving","reverse","cornered","crossings","jump","debris","chain","chase"]:
		if only.is_empty() or title in only:
			await call(title)
	quit(int(failed))

func begin(at: Vector3,heading := 0.0,speed := 0.0) -> void:
	# With the car out of the way, life goes on around the middle of the track.
	traffic.anchor = Vector2.ZERO if at.x>=200 else Vector2.INF
	tour.restart()
	if OS.has_environment("SEED"):
		crowd.random.seed = int(OS.get_environment("SEED"))
	car.position = at
	car.rotation = Vector3(0,heading,0)
	car.velocity = -car.basis.z*speed
	car.boost = 0
	car.cooldown = 0
	crowd.last_yaw = heading
	forget()
	owed = 0
	await physics_frame

func forget() -> void:
	for list in [dodged,crossed_through,early,ignored,trapped,reacting,speeds]:
		list.clear()
	worst = 0
	jumps = 0
	wildest = 0

# One tick of the real game, then an independent look for contacts.
# On a slow phone people take several of them together (STEPS), once for each picture.
func tick(steer := 0.0,brake := false,nitro := false) -> void:
	await physics_frame
	if owed==0:
		was = car.transform
		stood = crowd.agents.map(func(a): return a.drawn())
	car.drive(DT,steer,brake,nitro)
	traffic.step(DT,car,cam)
	owed += 1
	if owed>=together:
		crowd.step(DT*owed,car,was,traffic,owed)
		owed = 0
		examine(stood)

var together := maxi(1,int(OS.get_environment("STEPS")))
var owed := 0
var was: Transform3D
var stood := []

func overlap(frame: Transform3D,size: Vector3,a: Agent) -> bool:
	# Several heights of the body against the real box, wherever it is turned.
	var inverse := frame.affine_inverse()
	for part in [0.15,0.5,0.85]:
		var p: Vector3 = inverse*(Walks.ground(a.place)+Vector3.UP*(a.lift+a.height*part))
		var gap := Vector3(maxf(0,absf(p.x)-size.x/2),maxf(0,absf(p.y)-size.y/2),maxf(0,absf(p.z)-size.z/2))
		if gap.length()<(0.17 if a.kind!=Agent.Kind.BIRD else 0.05):
			return true
	return false

# The farthest a vehicle may be when somebody starts to move away: the two metres of the
# rule, their own width and the width of the step they take. Pieces tumble, which makes
# them reach farther than they are long.
const FAR := 3.05

# Metres on the ground between somebody and a box.
func away(box: Array,a: Agent) -> float:
	var p: Vector3 = box[0].affine_inverse()*(Walks.ground(a.place)+Vector3.UP)
	return Vector2(maxf(0,absf(p.x)-box[1].x/2),maxf(0,absf(p.z)-box[1].z/2)).length()

func examine(places: Array) -> void:
	# Where they are, how big, what they are and how fast they go.
	var boxes := [[car.transform.translated_local(Vector3.UP*0.8),Vector3(2.2,1.5,4.24),"car",Vector2(car.velocity.x,car.velocity.z).length()]]
	for npc in traffic.fleet:
		if npc.lane>=0 or npc.loose and npc.fragments.is_empty():
			boxes.append([npc.global_transform,npc.size,"wreck" if npc.loose else "traffic",npc.linear_velocity.length() if npc.loose else npc.cruise])
		for i in npc.fragments.size():
			boxes.append([npc.fragments[i].global_transform,npc.parts[i].size*0.96,"debris",npc.fragments[i].linear_velocity.length()])
	# Each square of 6 metres knows the boxes that may reach somebody in it.
	var squares := {}
	for box in boxes:
		var x := floori(box[0].origin.x/6)
		var z := floori(box[0].origin.z/6)
		for u in range(x-1,x+2):
			for v in range(z-1,z+2):
				squares.get_or_add(Vector2i(u,v),[]).append(box)
	for i in crowd.agents.size():
		var a: Agent = crowd.agents[i]
		# Getting in or out of the car they are inside of it on purpose.
		if a.mode==Agent.Mode.AWAY or a.mode in crowd.ABOARD:
			reacting.erase(i)
			trapped.erase(i)
			continue
		var move := a.drawn().distance_to(places[i])
		if places[i].distance_to(crowd.focus)>100 or move>20 and crowd.unnoticed(places[i]):
			# Was out of sight and has just started again somewhere else.
			move = 0
		if OS.has_environment("DETAIL") and move>0.6:
			print("  step %.2f t%d %s #%d mode %d clip %s clock %.2f span %.2f awake %d | car %.1f m away v %.1f" % [move,crowd.tick,a.name,a.id,a.mode,a.clip,a.clock,a.span,a.awake-crowd.tick,Vector2(car.position.x,car.position.z).distance_to(a.place),car.speed])
		jumps = maxf(jumps,move)
		var busy := a.mode in BUSY
		if busy and not reacting.has(i):
			# Just started. The closest thing that moves is what scared them, and it moved
			# on after they looked.
			var closest := INF
			var pace := 0.0
			var what := ""
			for box in boxes:
				if box[3]>0.4 and absf(box[0].origin.x-a.place.x)<14 and absf(box[0].origin.z-a.place.y)<14:
					var gap: float = away(box,a)
					if gap<closest:
						closest = gap
						pace = box[3]
						what = box[2]
			reacting[i] = [closest,pace,what]
			if a.kind==Agent.Kind.BIRD or trapped.get(i,0)>0 or a.speed>0 and a.clip==a.gait:
				# A flock leaves together, also because of a crash; and whoever something
				# stopped upon walks out.
				pass
			elif closest>FAR+pace*DT*together*(4 if what=="traffic" else 1)+{debris=2.5,wreck=0.4}.get(what,0.0):
				early.append("%s %.1f m from %s at %.0f m/s" % [a.name,closest,what,pace])
			else:
				dodged[i] = [closest,pace,what]
		elif not busy:
			reacting.erase(i)
		var close: Array = squares.get(Vector2i(floori(a.place.x/6),floori(a.place.y/6)),[])
		var held := false
		if not close.is_empty():
			var spot := Walks.ground(a.place)
			for box in close:
				if absf(box[0].origin.x-spot.x)<5.5 and absf(box[0].origin.z-spot.z)<5.5 and overlap(box[0],box[1],a):
					var key := "%s x %s #%d" % [box[2],a.name,a.id]
					if box[3]<0.6:
						held = true
					elif not busy and a.mode!=Agent.Mode.PLAINT and a.place.distance_to(crowd.focus)<crowd.SIGHT-5:
						ignored[key] = ignored.get(key,0)+1
					elif dodged.has(i):
						crossed_through[i] = box[3]
					if OS.has_environment("DETAIL") and (held or not busy):
						print("  t%d %s mode %d clip %s clock %.2f place %.2f %.2f lift %.2f awake %d | %.1f m/s box %s size %s" % [crowd.tick,key,a.mode,a.clip,a.clock,a.place.x,a.place.y,a.lift,a.awake-crowd.tick,box[3],box[0].origin,box[1]])
		trapped[i] = trapped.get(i,0)+together if held else 0
		worst = maxi(worst,trapped[i])

	# Nothing on the street may shoot off by itself.
	for npc in traffic.broken:
		if npc.loose and npc.fragments.is_empty():
			var speed: float = npc.linear_velocity.length()
			var id: int = npc.get_instance_id()
			if OS.has_environment("DETAIL") and speed>speeds.get(id,speed)+8:
				print("  burst t%d %.1f -> %.1f at %s car %.0f m away" % [crowd.tick,speeds[id],speed,npc.position,npc.position.distance_to(car.position)])
			speeds[id] = speed
			wildest = maxf(wildest,speed)

func verdict(title: String) -> void:
	check(wildest<45,"no vehicle shot off","%.1f m/s" % wildest)
	wildest = 0
	check(jumps<2,"nobody jumps from one place to another","%.2f m" % jumps)
	check(early.is_empty(),"nobody runs away before it is time",early.slice(0,4))
	check(ignored.values().all(func(n): return n<=TURN*together),"nobody ignores what comes at them",ignored)
	check(worst<150,"nobody stays inside of something at rest","%.1f s" % (worst/60.0))
	print("INFO ",title," ",summary())

# Ordinary traffic is looked at every three looks: that late they may notice it.
const TURN := 4

func summary() -> String:
	var closest := dodged.values().map(func(d): return d[0])
	closest.sort()
	return "%d got out of the way, starting %s m from the vehicle; it went through %d of them | longest step %.2f m" % [dodged.size(),"%.1f to %.1f" % [closest[0],closest[-1]] if closest else "-",crossed_through.size(),jumps]

func at(x: float,z: float) -> Vector3:
	return C.point(x,z)+Vector3.UP*0.03

func population() -> void:
	var kinds := {}
	var looks := {}
	for a in crowd.agents:
		kinds[a.name] = kinds.get(a.name,0)+1
		looks[a.look] = true
	check(kinds.size()==27,"twenty seven kinds of people and animals",kinds)
	check(crowd.agents.size()>180 and looks.size()>70,"a crowd with many outfits",[crowd.agents.size(),looks.size()])
	check(not kinds.has("baby"),"no babies")

# Ninety seconds of ordinary life far from the driver.
func routine() -> void:
	await begin(Vector3(300,0,300))
	var crossed := {}
	var stuck := {}
	var start: Array = crowd.agents.map(func(a): return a.place)
	var inside := 0
	var astray := 0
	var wall := PhysicsShapeQueryParameters3D.new()
	wall.shape = SphereShape3D.new()
	wall.shape.radius = 0.15
	wall.collision_mask = 1
	for i in 60*60:
		await tick()
		if i%30==0:
			for a in crowd.agents:
				if a.mode==Agent.Mode.CROSS:
					crossed[a.id] = true
				# The outer sidewalk of the track runs behind its barriers.
				if a.mode==Agent.Mode.AWAY or a.lift>0 or absf(a.place.x)>87 or absf(a.place.y)>147:
					continue
				wall.transform.origin = Walks.ground(a.place)+Vector3.UP
				inside += int(not car.get_world_3d().direct_space_state.intersect_shape(wall,1).is_empty())
				astray += int(a.mode==Agent.Mode.WALK and not a.owner and Walks.on_road(a.place))
	for i in crowd.agents.size():
		var a: Agent = crowd.agents[i]
		if not a.fixed and a.mode!=Agent.Mode.AWAY and a.place.distance_to(start[i])<2 and a.kind==Agent.Kind.PERSON:
			stuck[a.id] = a.mode
	check(crossed.size()>=6,"people cross at the lights",crossed.size())
	check(inside==0,"nobody walks through buildings",inside)
	check(astray==0,"nor strolls along the asphalt",astray)
	check(stuck.size()<4,"walkers keep walking",stuck)
	verdict("a minute of daily life")

# Nobody is drawn inside of anybody else: pairs closer than a body, where the routine has
# them and where they are seen.
func space() -> void:
	await begin(Vector3(300,0,300))
	var routine_pairs := 0
	var seen_pairs := 0
	for i in 60*45:
		await tick()
		if i<60*5 or i%20:
			continue
		var close: Array = crowd.agents.filter(func(a): return a.mode!=Agent.Mode.AWAY and not a.mode in crowd.ABOARD and a.kind==Agent.Kind.PERSON and a.seat==Vector2.INF and a.place.distance_to(crowd.focus)<30)
		for j in close.size():
			for k in range(j+1,close.size()):
				routine_pairs += int(close[j].drawn().distance_to(close[k].drawn())<0.4)
				seen_pairs += int((close[j].drawn()+close[j].nudge).distance_to(close[k].drawn()+close[k].nudge)<0.4)
	check(seen_pairs<=routine_pairs*0.35,"nobody walks through anybody",[seen_pairs,"instead of",routine_pairs])

# Along a sidewalk at each speed: when they start, and how many manage to get clear.
func distance() -> void:
	for pace: float in [2.0,6.0,12.0,20.0,30.0]:
		var all := 0
		var through := 0
		var starts := []
		for x in [9.6,-9.6,10.6]:
			await begin(at(x,97),0,pace)
			for a: Agent in crowd.agents:
				if a.place.distance_to(Vector2(car.position.x,car.position.z))<7:
					crowd.leave(a)
			var frames := int(minf(150.0/pace,20.0)*60)
			for i in frames:
				var steer := clampf((car.position.x-x)*-0.35-wrapf(car.rotation.y,-PI,PI)*-1.6,-1,1)
				# Held at that speed, whatever is on the way.
				var flat := -car.basis.z*pace
				car.velocity = Vector3(flat.x,car.velocity.y,flat.z)
				await tick(steer)
			for i: int in dodged:
				if dodged[i][2]=="car" and crowd.agents[i].kind!=Agent.Kind.BIRD:
					all += 1
					through += int(crossed_through.has(i))
					starts.append(dodged[i][0])
			check(early.is_empty() and ignored.values().all(func(n): return n<=TURN),"at %.0f m/s only those in the way react, and only then" % pace,[early.slice(0,4),ignored])
		starts.sort()
		check(all>3,"somebody was in the way at %.0f m/s" % pace,all)
		if all:
			print("INFO at %.0f m/s: %d in the way, first seen moving with the car %.2f m away (from %.2f to %.2f); it went through %d" % [pace,all,starts[all/2],starts[0],starts[-1],through])
			# At the pace of a street they all make it, or nearly.
			if pace<=6:
				check(through<=all*0.2,"at %.0f m/s they get clear" % pace,[through,all])

# The same drive over a full sidewalk and over an empty one is the same drive.
func untouched() -> void:
	var drives := []
	# The last one says how much two equal drives differ by themselves.
	for empty in [true,false,true,true]:
		await begin(at(9.6,97),0,24)
		var line := []
		for i in 60*8:
			if empty:
				for a: Agent in crowd.agents:
					if a.mode!=Agent.Mode.AWAY:
						crowd.leave(a)
			var steer := clampf((car.position.x-9.6)*-0.35-wrapf(car.rotation.y,-PI,PI)*-1.6,-1,1)
			await tick(steer,false,i==60)
			line.append([car.position,car.velocity])
		drives.append(line)
		if not empty:
			check(dodged.size()>5,"there were people on it",summary())
	var apart := func(p: int,q: int) -> Array:
		var most := [0.0,0.0,-1]
		for i in drives[p].size():
			most[0] = maxf(most[0],drives[p][i][0].distance_to(drives[q][i][0]))
			most[1] = maxf(most[1],drives[p][i][1].distance_to(drives[q][i][1]))
			if most[2]<0 and most[1]>0.001:
				most[2] = i
		return most
	# Empty drives are not all alike: the physics alternates between two of them by
	# itself. The one with people has to be like one of them.
	var people: Array = apart.call(1,2)
	var other: Array = apart.call(1,3)
	if other[0]<people[0]:
		people = other
	check(people[0]<=0.01,"people change nothing in the drive, in metres, metres per second and first step",[people,apart.call(2,3)])
	var solid: Array = crowd.find_children("*","CollisionObject3D",true,false)
	check(solid.is_empty(),"nor is there anything solid about them",solid.size())

# The car left against a wall, across the sidewalk: whoever comes goes round it, or turns
# back, but never stands there staring.
func parked() -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1,6,20)
	wall.add_child(shape)
	wall.position = C.point(12.65,40)
	current_scene.add_child(wall)
	var stuck := []
	for title in ["clerk","uncle","grandma","boy"]:
		for way in [1,-1]:
			for start in [46.0,34.0]:
				await begin(at(11.0,40),0,0)
				var a: Agent = crowd.agents.filter(func(b): return b.name==title and not b.fixed and b.mode!=Agent.Mode.AWAY)[0]
				for b in crowd.agents:
					if b!=a and b.place.distance_to(Vector2(11,40))<20:
						crowd.leave(b)
				crowd.free_corner(a)
				a.settle(Vector2(10.6,start),0,Agent.Mode.STAND)
				a.way = way
				crowd.join(a)
				var last := a.place
				var still := 0
				for i in 60*25:
					car.velocity = Vector3.ZERO
					await tick()
					if i%240==239:
						still += int(a.place.distance_to(last)<0.6 and a.mode!=Agent.Mode.AWAY and a.place.distance_to(Vector2(11,40))<8)
						last = a.place
				if still>0:
					stuck.append([title,way,start,a.mode,a.place,still])
	check(stuck.is_empty(),"nobody stands staring at a parked car",stuck)
	wall.free()

# Along every sidewalk at normal speed and with nitro.
func sidewalks() -> void:
	for x in [9.6,-9.6,10.6]:
		for nitro in [false,true]:
			await begin(at(x,97),0,20)
			for i in 60*9:
				var steer := clampf((car.position.x-x)*-0.35-wrapf(car.rotation.y,-PI,PI)*-1.6,-1,1)
				await tick(steer,false,nitro)
			verdict("sidewalk x=%.1f%s" % [x," with nitro" if nitro else ""])
	check(shouts>5,"people complain about it",shouts)

# Swerving onto the sidewalks at the last moment.
func weaving() -> void:
	for seed_value in 3:
		await begin(at(4 if seed_value%2 else -4,95),0,22)
		var random := RandomNumberGenerator.new()
		random.seed = seed_value+5+int(OS.get_environment("SEED"))*10
		var target := 0.0
		for i in 60*14:
			if i%22==0:
				target = random.randf_range(-11,11)
			var steer := clampf((car.position.x-target)*-0.5+wrapf(car.rotation.y,-PI,PI)*1.8,-1,1)
			await tick(steer,random.randf()<0.04,i%300==5)
		verdict("sudden swerves %d" % seed_value)

func reverse() -> void:
	for x in [9.4,-10.2]:
		await begin(at(x,24))
		for i in 60*12:
			var steer := clampf((car.position.x-x)*-0.4-wrapf(car.rotation.y,-PI,PI)*1.8,-1,1)
			await tick(steer,true)
		check(car.position.z>40,"really went backwards",car.position.z)
		verdict("reversing on the sidewalk x=%.1f" % x)

# Somebody against the wall with the car coming along it: no way out, so it goes through
# them without slowing down.
func cornered() -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1,6,20)
	wall.add_child(shape)
	wall.position = C.point(12.65,40)
	current_scene.add_child(wall)
	for title in ["wheels","grandma","boy","dog"]:
		await begin(at(10.9,62),0,24)
		var a: Agent = crowd.agents.filter(func(b): return b.name==title and b.mode!=Agent.Mode.AWAY)[0]
		var own := [a.fixed,a.owner]
		# Nobody else in between.
		for b in crowd.agents:
			if b!=a and absf(b.place.x-12)<4 and absf(b.place.y-46)<20:
				crowd.leave(b)
		crowd.free_corner(a)
		a.settle(Vector2(11.5,40),0,Agent.Mode.STAND)
		a.wander = 99
		a.fixed = true
		a.owner = null
		var slowest := INF
		for i in 60*4:
			var steer := clampf((car.position.x-10.9)*-0.4+wrapf(car.rotation.y,-PI,PI)*1.6,-1,1)
			await tick(steer)
			if absf(car.position.z-40)<6:
				slowest = minf(slowest,car.speed)
		check(car.position.z<30 and slowest>18,"the car goes on",[car.position.z,slowest])
		verdict("against the wall: "+title)
		a.fixed = own[0]
		a.owner = own[1]
	wall.free()

# Straight through people crossing at a green light for them.
func crossings() -> void:
	for turn in 3:
		await begin(Vector3(300,0,300))
		var ready := false
		for i in 60*60:
			await tick()
			var crossing: Array = crowd.agents.filter(func(b): return b.mode==Agent.Mode.CROSS and b.crossing and absf(b.crossing.ends[0].x)<10 and absf(b.crossing.ends[0].y)<20 and b.clock>2+turn)
			if crossing.size()>0:
				ready = true
				var end := signf(crossing[0].place.y)
				car.position = at(clampf(crossing[0].place.x,-6,6),end*10+end*34)
				car.rotation = Vector3(0,0.0 if end>0 else PI,0)
				crowd.last_yaw = car.rotation.y
				car.velocity = -car.basis.z*(24+turn*3.6)
				break
		check(ready,"somebody was crossing")
		forget()
		for i in 60*4:
			await tick(0,false,turn==2)
		verdict("speeding through the crossing %d" % turn)
	# Scared out of the queue, somebody gives the place back.
	var queued: Array = []
	for i in 60*60:
		await tick()
		queued = crowd.agents.filter(func(b): return b.corner>=0)
		if queued.size()>0:
			break
	check(queued.size()>0,"somebody was in the queue")
	if queued.size()>0:
		var a: Agent = queued[0]
		var c = a.crossing
		var place := a.corner
		crowd.join(a)
		check(a.corner<0 and not c.waiting[place],"the place in the queue is given back",a.corner)
		crowd.leave(a)

# Flying over and landing among people.
func jump() -> void:
	for x in [9.5,4.0]:
		await begin(at(x,70)+Vector3.UP*4,0,26)
		car.velocity.y = 4
		for i in 60*5:
			await tick()
		verdict("landing from a jump at x=%.1f" % x)

# Trees, posts and carts broken right beside people.
func debris() -> void:
	for x in [9.0,-10.0,8.4]:
		await begin(at(x,98),0,30)
		var broke := 0
		for i in 60*8:
			var steer := clampf((car.position.x-x)*-0.4+wrapf(car.rotation.y,-PI,PI)*1.6,-1,1)
			await tick(steer,false,true)
			broke = maxi(broke,traffic.broken.size())
		check(broke>3,"furniture was broken",broke)
		verdict("debris around people x=%.1f" % x)

# Vehicles thrown at the sidewalks.
func chain() -> void:
	for turn in 3:
		await begin(Vector3(300,0,300))
		for i in 40:
			await tick()
		var thrown := 0
		for npc in traffic.flow.cars.duplicate():
			if absf(npc.position.x)<9 and absf(npc.position.z)<95:
				var side := signf(npc.position.x)
				var push := Vector3(side*(14+turn*5),0,-6)
				npc.strike(push+npc.motion,npc.position-push.normalized()*2)
				if npc.loose:
					npc.linear_velocity = Vector3(side*(9+turn*5),2+turn*1.5,npc.linear_velocity.z*0.5)
					thrown += 1
		for i in 60*6:
			await tick()
		check(thrown>=3,"vehicles were thrown",thrown)
		verdict("thrown vehicles %d" % turn)

# A driver who does nothing but chase people around.
func chase() -> void:
	for turn in 2:
		await begin(at(4,60-turn*int(OS.get_environment("SEED"))*7),0,15)
		var prey: Agent
		for i in 60*25:
			if i%180==0:
				var near: Array = crowd.agents.filter(func(b): return b.mode!=Agent.Mode.AWAY and b.kind!=Agent.Kind.BIRD and b.place.distance_to(Vector2(car.position.x,car.position.z))>6+turn*4)
				near.sort_custom(func(b,c): return b.place.distance_squared_to(Vector2(car.position.x,car.position.z))<c.place.distance_squared_to(Vector2(car.position.x,car.position.z)))
				prey = near[0]
			var to := car.to_local(Vector3(prey.place.x,car.position.y,prey.place.y))
			await tick(clampf(atan2(to.x,-to.z)*2.2,-1,1),false,i%500==0)
		verdict("chasing people %d" % turn)
