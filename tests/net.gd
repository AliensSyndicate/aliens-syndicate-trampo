class_name TestNet
extends SceneTree
# A whole match on the network: one server and ten games, each in its own process, over
# a connection made worse on purpose. Every game writes down what it saw and when, and
# at the end what they saw is compared: with the others and with the server.
# Some of them misbehave: see BAD, LOST, PAUSED, CHEAT and FAST. All of them want every
# job that comes up, and those in WORKERS do what they get.
# Words: "again" plays two short matches in a row instead, with somebody who arrives in
# the middle; "look" puts one of the ten in a window and leaves pictures in build/net.
const Client = preload("../net/client.gd")
const Router = preload("../services/scene_router.gd")
const Grid = preload("../net/grid.gd")
const Wire = preload("../net/wire.gd")
const Preferences = preload("../services/preferences.gd")
const PORT := 7791
const PLAYERS := 10
const SECONDS := 44.0
# Milliseconds each way, their variation, and what gets lost.
const DELAY := 40.0
const SHAKE := 15.0
const LOSS := 0.02
# On a worse connection, off for a while, with the menu open, and two that lie.
const BAD := 5
const LOST := 6
const PAUSED := 7
const CHEAT := 8
const FAST := 9
const WORKERS := [0,1,2,3,4,5]
# They only want to run into the others.
const HUNTERS := [6,7,8,9]
const Market = preload("../work/market.gd")
const What = Market.What
# With a real phone among the ten: see tests/phone.sh net. Then the connection is the
# one that there is, and everybody waits longer for the others.
const Phone = preload("phone.gd")
var folder := ProjectSettings.globalize_path("res://build/net")
var patience := 70.0
# With minutes=10, a whole match: then what everybody saw at each moment is not compared,
# only what happened.
var seconds_played := SECONDS
var whole := false
var bad := 1.0
var failed := false
var args := {}

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func _initialize() -> void:
	for word in Phone.words():
		var pair := word.split("=")
		args[pair[0]] = pair[1] if pair.size()>1 else ""
	if args.has("phone"):
		patience = 170
	if args.has("minutes") and args.get("role","")!="short":
		seconds_played = float(args.minutes)*60
		whole = seconds_played>100
		if whole:
			patience = seconds_played+140
		bad = 0
	if OS.has_feature("android"):
		folder = "user://net"
		DirAccess.make_dir_recursive_absolute(folder)
	match args.get("role",""):
		"server": serve.call_deferred()
		"bot": play.call_deferred()
		"short": stay.call_deferred()
		_: run.call_deferred()

func save(name: String,what: Variant) -> void:
	var file := FileAccess.open(folder+"/"+name,FileAccess.WRITE)
	file.store_var(what)

func open(name: String) -> Variant:
	var file := FileAccess.open(folder+"/"+name,FileAccess.READ)
	return file.get_var() if file else null

# --- the server -------------------------------------------------------------

# The full job list spans the city. The 44 s network test needs some short
# trips starting ahead of the grid, with both stops on actual, reachable kerbs.
func nearby_jobs(market: Market) -> void:
	var front := Grid.place(0).origin
	var at := Vector2(front.x,front.z)
	var forward := Grid.forward_2d()
	var stops := []
	for way in market.streets.ways_near(at,360):
		if way.heading(0).dot(forward)<0.96 or absf(forward.cross(way.at(0)-at))>18:
			continue
		for attempt in 60:
			var stop := market.place_on(way)
			if stop and (stop.road-at).dot(forward)>70:
				stops.append(stop)
	stops.sort_custom(func(a,b): return a.road.distance_to(at)<b.road.distance_to(at))
	var next := 0
	var ahead := 70.0
	for from in stops:
		var distance: float = from.road.distance_to(at)
		if next>=PLAYERS or distance>260:
			break
		if distance<ahead:
			continue
		for to in stops:
			var gap: float = to.road.distance_to(at)-distance
			if gap<market.shortest or gap>market.longest:
				continue
			var trip := market.routes.find([from.way,from.along],forward,[to.way,to.along],true)
			if trip and trip.length<market.longest:
				var job = market.queue[next]
				job.from = from
				job.to = to
				job.length = trip.length
				job.price()
				next += 1
				ahead = distance+12
				break
	print("INFO nearby network jobs ",next)

func serve() -> void:
	create_timer(patience).timeout.connect(quit)
	var server: Node3D = load("res://net/server.gd").new()
	root.add_child(server)
	server.link.delay = DELAY*bad
	server.link.shake = SHAKE*bad
	server.link.loss = LOSS*bad
	# Limit trip length. The pickup radius only affects unqueued offers.
	server.market.random.seed = 41
	server.market.shortest = 60
	server.market.longest = 260
	var deals := []
	server.market.told.connect(func(seat,what,job): deals.append([server.now,seat,what,job.id,job.state]))
	var phases := []
	server.course.began.connect(func(p):
		phases.append([p,server.now])
		if p==Client.Phase.GRID and not whole and not args.has("rounds"):
			nearby_jobs(server.market)
		# What the preparation costs is not what the match costs.
		if p==Client.Phase.RUNNING:
			for key in ["cost","worst","steps"]:
				server.set(key,0))
	var log := []
	var track := []
	var step := 0
	if args.has("rounds"):
		await create_timer(66).timeout
	while server.course.phase!=Client.Phase.OVER:
		await physics_frame
		step += 1
		if server.playing and step%3==0 and not whole:
			var frame := {}
			for npc in server.traffic.vehicles:
				if npc.loose or npc.way:
					frame[npc.id] = [npc.position,npc.loose]
			log.append([server.now,frame])
			track.append([server.now,server.here().map(func(s): return [s.player.seat,s.position])])
	var ruins := down(server.traffic)
	var result := {deals=deals,purses=range(PLAYERS).map(func(i): return server.market.purse(i)),order=server.market.standings(),
		phases=phases,log=log,track=track,ruins=ruins,
		cost=server.cost/float(server.steps),worst=server.worst,
		seats=server.here().map(func(s): return {seat=s.player.seat,fixes=s.fixes,reasons=s.reasons,proof=s.proof,claims=s.claims,bumps=s.bumps}),
		sent=server.link.sent,received=server.link.received}
	# The city goes on for a while: the phones will be compared with both.
	await create_timer(4).timeout
	result.later = down(server.traffic)
	save("server",result)
	await create_timer(3).timeout
	quit()

func down(traffic: Node) -> Dictionary:
	var ruins := {}
	for e in traffic.ruins.entries.values():
		if e.down:
			ruins[e.spot] = true
	return ruins

# --- through the screens, in a window ----------------------------------------

func walk_in() -> Node:
	Preferences.write("server","127.0.0.1:%s" % args.port)
	change_scene_to_file("res://scenes/home.tscn")
	await scene_changed
	await create_timer(0.3).timeout
	await picture("inicio")
	current_scene.open(load("res://scenes/lobby.gd"))
	await create_timer(0.3).timeout
	await picture("entrada")
	var lobby: Node = current_scene.sheet
	lobby.enter.pressed.emit()
	var net: Node = lobby.net
	await create_timer(0.7).timeout
	await picture("espera")
	return net

func picture(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+"/"+name+".png")

func take_pictures(net: Node) -> void:
	var tour: Node3D = current_scene.get_node("Tour")
	var hud: Node = current_scene.get_node("HUD")
	var wanted := {"largada":[Client.Phase.GRID,2.0],"ja":[Client.Phase.RUNNING,0.7],"rua":[Client.Phase.RUNNING,4.0],"rua2":[Client.Phase.RUNNING,9.0],"menu":[Client.Phase.RUNNING,13.0],"fim":[Client.Phase.OVER,1.0]}
	while not wanted.is_empty():
		await process_frame
		var opened: bool = "menu" in wanted and net.phase==Client.Phase.RUNNING and net.now-net.began>12500 and net.now-net.began<13400
		# The window may not have the focus.
		if tour.menu!=opened:
			hud.action("pause")
		for name: String in wanted.keys():
			if net.phase==wanted[name][0] and net.now-net.began>wanted[name][1]*1000:
				wanted.erase(name)
				picture(name)

# --- one of the players -----------------------------------------------------

# Two matches in a row. The third player finds the first one running, insists, and
# takes the place of the second player, who leaves at its end.
func stay() -> void:
	create_timer(60).timeout.connect(quit)
	var me := int(args.n)
	Router.unlocked = true
	var result := {me=me,refused=[],starts=[],broken=[]}
	var net: Node
	await create_timer(1.5 if me<2 else 14.0).timeout
	while true:
		net = Client.new()
		root.add_child(net)
		net.lost.connect(func(why): result.refused.append(why))
		var tries: int = result.refused.size()
		net.join("127.0.0.1:%s" % args.port)
		while net.phase==Client.Phase.WAITING and result.refused.size()==tries:
			await physics_frame
		if result.refused.size()==tries:
			break
		net.queue_free()
		await create_timer(1).timeout
	Router.session = net
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var tour: Node3D = current_scene.get_node("Tour")
	var before := -1
	while result.starts.size()<(1 if me>0 else 2) or net.phase!=Client.Phase.OVER:
		await physics_frame
		if net.phase==Client.Phase.RUNNING:
			tour.controls["left" if me==0 else "right"] = true
			if before!=Client.Phase.RUNNING:
				result.starts.append([net.seat,net.places[net.seat],tour.car.position,net.rivals.keys()])
				result.broken.append(down(tour.traffic).size())
		before = net.phase
	result.alone = tour.traffic.known.size()
	save("short%d" % me,result)
	net.quit()
	await process_frame
	quit()

func run_again() -> void:
	var server := launch("server",["role=server","rounds=2","port=%d" % PORT,"players=2","minutes=0.12"])
	var pids := []
	for i in 3:
		pids.append(launch("short%d" % i,["role=short","n=%d" % i,"port=%d" % PORT]))
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec()-from<62000 and pids.any(func(pid): return OS.is_process_running(pid)):
		await create_timer(0.25).timeout
	OS.kill(server)
	errors()
	var all := range(3).map(func(i): return open("short%d" % i))
	check(all.all(func(r): return r!=null),"the three of them got to the end")
	if not failed:
		check(all[0].starts.size()==2,"two matches in a row for the first",all[0].starts)
		check("net_running" in all[2].refused,"the third is told that it is running",all[2].refused)
		check(all[1].starts.size()==1 and all[2].starts.size()==1 and all[2].starts[0][0]==all[1].starts[0][0],"and then takes the seat that was left",[all[1].starts,all[2].starts])
		check(all[0].starts[1][2].distance_to(Grid.place(all[0].starts[1][1]).origin)<0.5,"back on the grid")
		check(all[0].broken[1]==0,"in a city that is whole again",all[0].broken)
	quit(int(failed))

func play() -> void:
	create_timer(patience).timeout.connect(quit)
	var me := int(args.n)
	Preferences.place = "user://net_test_%d.cfg" % me
	preload("../world/vehicle.gd").current = preload("../world/vehicle.gd").NAMES[me%4]
	Router.unlocked = true
	if me==2:
		# Two steps in each picture, as in most phones.
		Engine.max_fps = 30
	var net := Client.new()
	net.link.delay = DELAY*(2.5 if me==BAD else 1.0)*bad
	net.link.shake = SHAKE*(3 if me==BAD else 1)*bad
	net.link.loss = LOSS*(3 if me==BAD else 1)*bad
	root.add_child(net)
	var over := []
	net.lost.connect(func(why): over.append(why))
	var phases := []
	net.news.connect(func():
		if phases.is_empty() or phases.back()[0]!=net.phase:
			phases.append([net.phase,net.now]))
	# The server may still be opening its door.
	await create_timer(1.5+me*0.05).timeout
	if args.has("window"):
		# This one goes in as a person does, through the screens.
		net.queue_free()
		net = await walk_in()
		net.news.connect(func():
			if phases.is_empty() or phases.back()[0]!=net.phase:
				phases.append([net.phase,net.now]))
		net.lost.connect(func(why): over.append(why))
	else:
		net.join("%s:%s" % [args.get("address","127.0.0.1"),args.port])
	while net.phase==Client.Phase.WAITING and over.is_empty():
		await physics_frame
	if args.has("window"):
		while not current_scene or not current_scene.has_node("Tour"):
			await physics_frame
		take_pictures(net)
	elif over.is_empty():
		Router.session = net
		change_scene_to_file("res://scenes/game.tscn")
		await scene_changed
	var result := {me=me,phases=phases,own=[],rivals=[],traffic=[],over=over,notes={},bytes=0}
	var tour: Node3D = current_scene.get_node("Tour") if over.is_empty() else null
	var bytes_from := 0
	var time_from := 0.0
	var step := 0
	var path: Curve3D
	var length := 0.0
	var along := 0.0
	var stuck := 0
	var marks := {}
	var frames := 0
	var seconds := 0.0
	var drawn := Engine.get_frames_drawn()
	var clock := 0
	var trades := []
	if OS.has_environment("CARRIED") and tour:
		# As the engine does it by itself.
		tour.car.platform_floor_layers = 0xffffffff
		tour.car.platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_ADD_VELOCITY
	if tour:
		for name: String in ["offered","accepted","taken","loaded","paid","lapsed"]:
			tour.work.connect(name,func(job): trades.append([net.now,name,job.id,tour.work.job!=null]))
	while over.is_empty() and net.phase!=Client.Phase.OVER:
		await physics_frame
		step += 1
		if net.phase==Client.Phase.GRID and not marks.has("grid") and step>5:
			marks.grid = [tour.car.position,-tour.car.basis.z]
		if net.phase!=Client.Phase.RUNNING:
			continue
		var car: CharacterBody3D = tour.car
		var played: float = (net.now-net.began)/1000
		if not path:
			marks.start = car.position
			bytes_from = net.link.received
			drawn = Engine.get_frames_drawn()
			clock = Time.get_ticks_msec()
			time_from = net.now
			# The first four go the same way; the rest, each to its own side.
			path = tour.streets.drive(Vector2(car.position.x,car.position.z) if me>3 else Vector2(-60,-30))
			length = path.get_baked_length()
			along = path.get_closest_offset(car.position)
		if tour.work.offers and not tour.work.asked:
			trades.append([net.now,"asked",tour.work.offers[0].id,false])
			tour.work.accept()
		# Drives like somebody in a hurry, who does not look at the traffic.
		var near := path.get_closest_offset(car.position)
		along = near
		var to: Vector3 = car.to_local(path.sample_baked(fposmod(along+7+car.speed*0.5,length)))
		var slow := false
		if tour.work.job and me in WORKERS:
			var goal: Vector2 = tour.work.heading()
			to = car.to_local(Vector3(goal.x,car.position.y,goal.y))
			slow = tour.work.close or tour.work.remaining()<car.speed*car.speed/34+7 and car.speed>4 or absf(atan2(to.x,-to.z))>0.7 and car.speed>9
		if me in HUNTERS:
			var prey := net.rivals.values().filter(func(r): return r.car.visible and not r.car.position.distance_to(car.position)>120)
			prey.sort_custom(func(a,b): return a.car.position.distance_squared_to(car.position)<b.car.position.distance_squared_to(car.position))
			if not prey.is_empty():
				var other: Node3D = prey[0].car
				# Where it will be by the time that it gets there.
				to = car.to_local(other.position+other.velocity*clampf(other.position.distance_to(car.position)/25,0,1.5))
				slow = absf(atan2(to.x,-to.z))>0.9 and car.speed>9
		tour.controls.clear()
		if stuck>0:
			stuck -= 1
			tour.controls["brake"] = true
			# Backwards the other way round, so that the nose ends up facing it.
			if absf(to.x)>1:
				tour.controls["left" if to.x>0 else "right"] = true
		else:
			if to.x>0.6:
				tour.controls["right"] = true
			elif to.x< -0.6:
				tour.controls["left"] = true
			if to.z>0 and car.speed>8 or slow:
				tour.controls["brake"] = true
			if step%120==0:
				if marks.has("was") and car.position.distance_to(marks.was)<2 and not car.held:
					stuck = 70
				marks.was = car.position
		if me%4==1 and int(played)==4:
			tour.trigger = true
		misbehave(me,played,net,tour,marks)
		result.own.append([net.now,car.position])
		# Whatever throws the car forward.
		var pace := Vector2(car.velocity.x,car.velocity.z).length()
		if pace>marks.get("pace",0.0)+2.5 and not me in [FAST,CHEAT] and marks.get("kicks",[]).size()<6:
			marks.get_or_add("kicks",[]).append([snappedf(played,0.1),snappedf(marks.get("pace",0.0),0.1),snappedf(pace,0.1)])
			if pace>car.top_speed*1.55 and marks.get("wild",[]).size()<5:
				marks.get_or_add("wild",[]).append(portrait(tour,net))
		marks.pace = pace
		if step%12==0 and not whole:
			var seen := []
			for r in net.rivals.values():
				if r.car.visible:
					seen.append([r.seat,r.car.position-r.ahead])
			result.rivals.append([net.now-Client.BEHIND,seen])
			var frame := {}
			for id: int in tour.traffic.known:
				var npc: Node3D = tour.traffic.known[id]
				frame[id] = [npc.position,npc.loose,net.now-npc.echo.heard,net.now-npc.echo.claimed]
			result.traffic.append([net.now,frame,car.position])
	frames = Engine.get_frames_drawn()-drawn
	seconds = maxf(0.1,(Time.get_ticks_msec()-clock)/1000.0)
	result.over = over
	if tour:
		# What was still on its way, the brakes and the last things that they broke.
		for i in 230:
			await physics_frame
		var ruins := down(tour.traffic)
		marks.held = tour.car.position
		for i in 40:
			await physics_frame
		marks.held = tour.car.position.distance_to(marks.held)
		# A wreck that is still rolling may push it, and so may another player.
		if tour.traffic.touching(tour.car).any(func(r): return r.collider.get("loose")==true) or net.rivals.values().any(func(r): return r.car.position.distance_to(tour.car.position)<7):
			marks.held = 0.0
		result.merge({ruins=ruins,seat=net.seat,places=net.places,fixes=net.fixes,latency=net.latency,
			hits=tour.traffic.impacts,bumps=net.bumps,trades=trades,purses=net.desk.purses,order=net.desk.order,
			rate=(net.link.received-bytes_from)/maxf(1,net.now-time_from)*1000},true)
	marks.erase("was")
	if me==0:
		check(over.is_empty() and tour!=null,"this phone played to the end")
	if frames>0:
		print("INFO pictures per second ",snappedf(frames/seconds,0.1),", one way ",snappedf(net.latency,1)," ms, corrections ",net.fixes,", ",snappedf(result.rate/1024,0.1)," KB/s")
	result.notes = marks
	save("bot%d" % me,result)
	net.quit()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Preferences.place))
	quit()

# All that touches the car, for when its speed makes no sense.
func portrait(tour: Node3D,net: Node) -> Dictionary:
	var car: CharacterBody3D = tour.car
	var touched := []
	for i in car.get_slide_collision_count():
		var c := car.get_slide_collision(i)
		for j in c.get_collision_count():
			var other: Object = c.get_collider(j)
			touched.append([other.get_class(),other.get("kind"),other.get("loose"),other.get("linear_velocity"),c.get_normal(j).snappedf(0.01)])
	return {at=[snappedf((net.now-net.began)/1000,0.01),car.position.snappedf(0.1)],speed=car.velocity.snappedf(0.1),high=snappedf(car.position.y-preload("../world/soil.gd").height(Vector2(car.position.x,car.position.z)),0.01),
		ground=car.is_on_floor(),carried=car.get_platform_velocity().snappedf(0.1),boost=car.boost>0,touched=touched,
		around=tour.traffic.touching(car).map(func(r): return [r.collider.get("kind"),r.collider.get("loose"),r.collider.get("linear_velocity")]),
		rivals=net.rivals.values().filter(func(r): return r.car.position.distance_to(car.position)<6).map(func(r): return [r.seat,(r.car.position-car.position).snappedf(0.1),r.car.velocity.snappedf(0.1)])}

func misbehave(me: int,played: float,net: Node,tour: Node3D,marks: Dictionary) -> void:
	var car: CharacterBody3D = tour.car
	if me==LOST:
		if played>10 and not marks.has("lost"):
			marks.lost = played
			marks.job = [tour.work.job.id if tour.work.job else 0]
			net.link.peer.close()
			net.hang_up()
		elif marks.has("lost") and not marks.has("back") and net.online():
			marks.back = played
		elif marks.has("back") and played>marks.back+1 and marks.job.size()<2:
			marks.job.append(tour.work.job.id if tour.work.job else 0)
	elif me==PAUSED:
		var hud: Node = current_scene.get_node("HUD")
		if played>10 and not marks.has("menu"):
			hud.action("pause")
			marks.menu = [played,paused,tour.menu]
		elif played>14 and not marks.has("stood"):
			marks.stood = [car.position,car.speed]
			marks.others = net.rivals.values().map(func(r): return r.car.position)
		elif played>18 and not marks.has("moved"):
			marks.moved = car.position.distance_to(marks.stood[0])
			var far := 0.0
			var now: Array = net.rivals.values().map(func(r): return r.car.position)
			for i in now.size():
				far = maxf(far,now[i].distance_to(marks.others[i]))
			marks.others = far
			hud.action("pause")
			marks.menu.append(tour.menu)
	elif me==CHEAT:
		if played>20 and not marks.has("lied"):
			# It wants everything, says that it was there and that it has finished.
			marks.lied = tour.work.job.id if tour.work.job else 0
			for id in range(1,60):
				for kind: int in [Wire.Ask.ACCEPT,Wire.Ask.COLLECT,Wire.Ask.DELIVER]:
					net.desk.ask(kind,id)
		if played>12 and not marks.has("jumped"):
			marks.jumped = car.position
			car.position += Vector3(0,3,0)-car.basis.z*70
		elif played>13.5 and marks.has("jumped") and not marks.has("landed"):
			marks.landed = car.position.distance_to(marks.jumped)
	elif me==FAST:
		if played>12 and played<14:
			var flat := -car.basis.z*80
			car.velocity = Vector3(flat.x,car.velocity.y,flat.z)

# --- all of it --------------------------------------------------------------

func launch(name: String,words: Array) -> int:
	var line := ["--resolution","1280x590"] if "window" in words else ["--headless"]
	line += ["--path",ProjectSettings.globalize_path("res://"),"--log-file",folder+"/"+name+".log","-s","tests/net.gd","--"]
	return OS.create_process(OS.get_executable_path(),PackedStringArray(line+words))

func run() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	# What the last time left, except the pictures.
	for name in DirAccess.get_files_at(folder):
		if not name.ends_with(".png"):
			DirAccess.remove_absolute(folder+"/"+name)
	var port := "port=%d" % PORT
	if args.has("again"):
		run_again()
		return
	var minutes := "minutes=%f" % (seconds_played/60)
	var pids := [launch("server",["role=server",port,"players=%d" % PLAYERS,minutes]+(["phone"] if args.has("phone") else []))]
	for i in PLAYERS:
		if i==0 and args.has("phone"):
			continue
		pids.append(launch("bot%d" % i,["role=bot","n=%d" % i,port,minutes]+(["window"] if args.has("look") and i==0 else [])+(["phone"] if args.has("phone") else [])))
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec()-from<(patience-4)*1000 and pids.any(func(pid): return OS.is_process_running(pid)):
		await create_timer(0.25).timeout
	for pid: int in pids:
		if OS.is_process_running(pid):
			check(false,"a process did not end by itself",pids.find(pid))
			OS.kill(pid)
	# The phone's own part is brought by the script.
	for i in 80:
		if args.has("phone") and not FileAccess.file_exists(folder+"/bot0"):
			await create_timer(0.25).timeout
	compare()
	quit(int(failed))

# Where something was at that time, in a list of [time, position].
func when(list: Array,time: float) -> Variant:
	var low := 0
	var high := list.size()-1
	if high<1 or time<list[0][0] or time>list[high][0]:
		return null
	while high-low>1:
		var middle := (low+high)/2
		if list[middle][0]<=time:
			low = middle
		else:
			high = middle
	if list[high][0]-list[low][0]>250:
		return null
	return list[low][1].lerp(list[high][1],inverse_lerp(list[low][0],list[high][0],time))

func share(list: Array,part: float) -> float:
	if list.is_empty():
		return INF
	list.sort()
	return snappedf(list[mini(list.size()-1,int(list.size()*part))],0.01)

func errors() -> void:
	var count := 0
	for name in DirAccess.get_files_at(folder):
		if name.ends_with(".log"):
			var text := FileAccess.get_file_as_string(folder+"/"+name)
			for line in text.split("\n"):
				if "SCRIPT ERROR" in line or "ERROR:" in line and not "resources still in use" in line and not "ObjectDB" in line:
					count += 1
					if count<8:
						print("  ",name,": ",line)
	check(count==0,"no errors in any of them",count)

func compare() -> void:
	errors()
	var server: Variant = open("server")
	var bots := []
	for i in PLAYERS:
		var bot: Variant = open("bot%d" % i)
		if bot:
			bots.append(bot)
	check(server!=null and bots.size()==PLAYERS,"everybody played to the end",[server!=null,bots.size()])
	if not server or bots.is_empty():
		return
	check(bots.all(func(b): return b.over.is_empty()),"nobody was left out",bots.filter(func(b): return not b.over.is_empty()).map(func(b): return [b.me,b.over]))
	bots = bots.filter(func(b): return b.has("seat") and b.notes.has("start"))
	# --- the states and the start
	var begin: Array = server.phases.filter(func(p): return p[0]==Client.Phase.RUNNING)
	var end: Array = server.phases.filter(func(p): return p[0]==Client.Phase.OVER)
	check(begin.size()==1 and end.size()==1 and absf(end[0][1]-begin[0][1]-seconds_played*1000)<300+seconds_played*5,"the server counts the time",(end[0][1]-begin[0][1])/1000)
	var spots := {}
	var aligned := true
	for b in bots:
		var at: Vector3 = b.notes.grid[0]
		var slot: int = b.places[b.seat]
		aligned = aligned and at.distance_to(Grid.place(slot).origin)<0.3 and b.notes.grid[1].dot(Grid.forward())>0.99
		spots[slot] = at
	check(spots.size()==PLAYERS and aligned,"ten different starting places facing down the avenue",spots.size())
	check(bots.all(func(b): return b.notes.start.distance_to(b.notes.grid[0])<0.3),"nobody leaves before the start")
	check(bots.all(func(b): return b.notes.held<0.5),"everybody stands still at the end",bots.map(func(b): return snappedf(b.notes.held,0.01)))
	var starts: Array = bots.map(func(b): return b.phases.filter(func(p): return p[0]==Client.Phase.RUNNING)[0][1]-begin[0][1])
	starts.sort()
	check(starts.back()-starts[0]<250,"the start reaches everybody together, in milliseconds",[snappedf(starts[0],1),snappedf(starts.back(),1)])
	var far: Array = bots.map(func(b): return snappedf(b.own.back()[1].distance_to(b.notes.start),1))
	check(far.filter(func(d): return d>60).size()>=5,"they went somewhere",far)
	if not whole:
		same_places(server,bots)
		same_ruins(server,bots)
	happened(server,bots)

# --- the same cars
func same_places(server: Dictionary,bots: Array) -> void:
	var strange := [CHEAT,FAST,LOST]
	var begin: Array = server.phases.filter(func(p): return p[0]==Client.Phase.RUNNING)
	var own := {}
	for b in bots:
		own[b.seat] = b.own
	var gaps := []
	var bad := []
	var seen := 0
	var odd := []
	for b in bots:
		for frame: Array in b.rivals:
			for r: Array in frame[1]:
				var who: Array = bots.filter(func(o): return o.seat==r[0])
				if who.is_empty() or who[0].me in strange:
					continue
				var real: Variant = when(own[r[0]],frame[0])
				if real!=null:
					seen += 1
					var gap: float = r[1].distance_to(real)
					(bad if BAD in [b.me,who[0].me] else gaps).append(gap)
					if gap>5 and not b.me in [BAD,LOST] and who[0].me!=BAD:
						odd.append([b.me,who[0].me,snappedf((frame[0]-begin[0][1])/1000,0.01),snappedf(gap,0.1)])
	check(seen>3000 and share(gaps,0.5)<0.3 and share(gaps,0.95)<1.5,"each car is seen by the others where it was, in metres",{half=share(gaps,0.5),most=share(gaps,0.95),worst=share(gaps,1),samples=seen})
	check(odd.size()<seen*0.005,"and hardly ever somewhere else",odd.slice(0,12))
	check(share(bad,0.95)<3,"also on the worse connection",{half=share(bad,0.5),most=share(bad,0.95),worst=share(bad,1)})
	# --- the same traffic
	var tracks := {}
	for frame: Array in server.log:
		for id: int in frame[1]:
			if not tracks.has(id):
				tracks[id] = []
			tracks[id].append([frame[0],frame[1][id][0]])
	var rolling := []
	var wrecked := []
	var count := []
	for b in bots:
		if b.me in [LOST]:
			continue
		for frame: Array in b.traffic:
			count.append(float(frame[1].size()))
			for id: int in frame[1]:
				var npc: Array = frame[1][id]
				var real: Variant = when(tracks.get(id,[]),frame[0])
				if real!=null and npc[2]<1000 and npc[0].distance_to(frame[2])<150:
					(wrecked if npc[1] else rolling).append(npc[0].distance_to(real))
	check(rolling.size()>10000 and share(rolling,0.5)<0.3 and share(rolling,0.95)<1.5,"the vehicles are where the server has them, in metres",{half=share(rolling,0.5),most=share(rolling,0.95),worst=share(rolling,1),samples=rolling.size()})
	check(share(wrecked,0.5)<0.6 and share(wrecked,0.9)<3,"and so are the wrecks",{half=share(wrecked,0.5),most=share(wrecked,0.9),worst=share(wrecked,1),samples=wrecked.size()})
	check(share(count,0.1)>=30,"there is traffic for everybody",{few=share(count,0.1),half=share(count,0.5),many=share(count,1)})

func same_ruins(server: Dictionary,bots: Array) -> void:
	var wrong := {}
	for b in bots:
		for id: int in server.ruins:
			if not b.ruins.has(id) and server.later.has(id):
				wrong.get_or_add(b.me,[]).append(id)
		for id: int in b.ruins:
			if not server.later.has(id) and not server.ruins.has(id):
				wrong.get_or_add(b.me,[]).append(id)
	check(server.ruins.size()>5 and wrong.is_empty(),"the same objects are broken for everybody",[server.ruins.size(),wrong])

func happened(server: Dictionary,bots: Array) -> void:
	var strange := [CHEAT,FAST,LOST]
	var claims: Array = server.seats.map(func(s): return s.claims)
	check(claims.reduce(func(a,c): return a+c)>5,"the blows of the players reach the server",claims)
	# --- the players against each other: each blow is felt by both of them
	var bumps: Array = server.seats.map(func(s): return s.bumps)
	var felt: Array = bots.map(func(b): return b.bumps)
	var all: int = bumps.reduce(func(a,c): return a+c)
	check(all>=20 and bumps.filter(func(n): return n>0).size()>=6,"the players run into each other",[all/2,bumps])
	check(absi(felt.reduce(func(a,c): return a+c)-all)<=maxi(4,all/5),"and both of them feel the same blows",[felt,bumps])
	# --- who is believed
	var honest := {}
	for b in bots:
		if not b.me in strange:
			honest[b.me] = b.fixes
	check(honest.values().max()<=1,"nobody honest is corrected",[honest,server.seats.map(func(s): return s.reasons)])
	for b in bots:
		if b.me==CHEAT:
			check(b.fixes>0 and b.notes.get("landed",INF)<45,"a jump of 70 m is undone",[b.fixes,b.notes.get("landed")])
		elif b.me==FAST:
			check(b.fixes>0,"80 m/s are not believed",b.fixes)
		elif b.me==LOST:
			check(b.notes.has("back") and b.notes.back-b.notes.lost<6,"a lost connection comes back to the same seat",[b.notes.get("lost"),b.notes.get("back")])
		elif b.me==PAUSED:
			var n: Dictionary = b.notes
			check(n.menu[1]==false and n.menu[2] and n.moved<45 and n.others>20 and n.menu[3]==false,"the menu stops only that car, which others may still push, and not the match",[n.menu,snappedf(n.moved,0.01),snappedf(n.others,0.1)])
	trade(server,bots)
	# --- what it costs
	var rates: Array = bots.map(func(b): return snappedf(b.rate/1024,0.1))
	check(rates.max()<16,"kilobytes per second for each phone",rates)
	check(server.cost<4000,"milliseconds per step of the server",[snappedf(server.cost/1000,0.01),server.worst/1000.0])
	print("INFO refused [why, speed, most, second] ",server.seats.filter(func(s): return not s.proof.is_empty()).map(func(s): return [s.seat,s.proof.slice(0,3)]))
	for b in bots:
		for w: Dictionary in b.notes.get("wild",[]):
			print("INFO wild speed of player ",b.me,": ",w)
	print("INFO sudden speed [player, second, before, after] ",bots.map(func(b): return [b.me]+b.notes.get("kicks",[])).filter(func(k): return k.size()>1))

# The jobs: what each one heard and got, against what the server did.
func trade(server: Dictionary,bots: Array) -> void:
	var by_seat := {}
	for b in bots:
		by_seat[b.seat] = b
	var of := func(what: int) -> Array: return server.deals.filter(func(d): return d[2]==what)
	var owners := {}
	var twice := []
	for d: Array in of.call(What.GIVEN):
		if owners.has(d[3]) and owners[d[3]]!=d[1]:
			twice.append(d)
		owners[d[3]] = d[1]
	check(owners.size()>=PLAYERS and twice.is_empty(),"no job has two owners",[owners.size(),twice])
	# Who thought that they had one.
	var wrong := []
	var disputed := 0
	var losers := 0
	var asked := {}
	for b in bots:
		for t: Array in b.trades:
			if t[1]=="accepted" and owners.get(t[2])!=b.seat:
				wrong.append([b.me,t[2],owners.get(t[2])])
			elif t[1]=="asked":
				asked.get_or_add(t[2],[]).append(b)
	for id: int in asked:
		disputed += int(asked[id].size()>1)
		for b: Dictionary in asked[id]:
			if owners.get(id)==b.seat:
				continue
			losers += 1
			if b.trades.any(func(t): return t[2]==id and t[1]=="accepted") or not b.trades.any(func(t): return t[2]==id and t[1] in ["taken","lapsed"]) and not b.me in [LOST,CHEAT]:
				wrong.append([b.me,id,"not told"])
	check(wrong.is_empty() and disputed>=3,"whoever was late is told, and only the owner has the job",[disputed,"disputed",losers,"late",wrong.slice(0,5)])
	# The same offers for all of them, at the same time.
	var missing := []
	var spread := []
	var sent := {}
	for d: Array in of.call(What.OFFER):
		sent.get_or_add(d[3],[]).append(d)
	for id: int in sent:
		var times := []
		for d: Array in sent[id]:
			var b: Dictionary = by_seat.get(d[1],{})
			if b.is_empty() or b.me in [LOST,CHEAT] or server.phases.back()[1]-d[0]<1000:
				continue
			var got: Array = b.trades.filter(func(t): return t[1]=="offered" and t[2]==id and t[0]>d[0]-200)
			# It may have got another one while this was on its way.
			if got.is_empty() and not b.trades.any(func(t): return t[1]=="accepted" and absf(t[0]-d[0])<600):
				missing.append([b.me,id])
			elif not got.is_empty() and b.me!=BAD and d[0]==sent[id][0][0]:
				times.append(got[0][0]-d[0])
		if times.size()>1:
			spread.append(times.max()-times.min())
	check(missing.is_empty(),"every offer gets to everybody it is for",missing.slice(0,5))
	check(share(spread,0.9)<250,"at the same moment, in milliseconds",{half=share(spread,0.5),most=share(spread,0.9)})
	check(bots.all(func(b): return b.trades.all(func(t): return t[1]!="offered" or not t[3])),"nobody hears of offers during a job")
	var paid: Array = of.call(What.PAID)
	check(paid.size()>=(seconds_played/15 if whole else 1) and paid.all(func(d): return by_seat.has(d[1]) and by_seat[d[1]].trades.any(func(t): return t[1]=="paid" and t[2]==d[3])),"jobs are done and paid",[paid.size(),server.purses])
	check(bots.all(func(b): return Array(b.purses)==server.purses and Array(b.order)==server.order),"everybody sees the same money and the same winner",server.order)
	for b in bots:
		if b.me==LOST and b.notes.get("job",[]).size()==2 and b.notes.job[0]>0:
			check(b.notes.job[0]==b.notes.job[1],"the job is still there after losing the connection",b.notes.job)
		elif b.me==CHEAT:
			check(b.notes.has("lied") and server.purses[b.seat]==0 and (whole or owners.values().count(b.seat)<=1),"lies about a job get nothing",[b.notes.get("lied"),server.purses[b.seat]])
