class_name TestWork
extends "crowd.gd"
# The work of a match on the real map: offers that suit the car, streets that
# lead there, people who get in and out untouched, and the right money.
const Soil = preload("../world/soil.gd")
const Shift = preload("../work/shift.gd")
const Job = Shift.Job
const State = Shift.State
const Mode = Agent.Mode
const PLACES := [Vector2(-230,929),Vector2(-225,-400),Vector2(80,-610),Vector2(500,260),Vector2(410,-428)]
var work: Shift
var hud: Control
var events := {}

func run() -> void:
	preload("../services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	tour = current_scene.get_node("Tour")
	hud = current_scene.get_node("HUD")
	crowd = tour.crowd
	traffic = tour.traffic
	car = tour.car
	cam = tour.get_node("Camera")
	work = tour.work
	for name: String in ["offered","accepted","loaded","hurried","paid","lapsed"]:
		work.connect(name,func(_job): events[name] = events.get(name,0)+1)
	for i in 3:
		await physics_frame
	tour.set_physics_process(false)
	var only := wishes()
	for title in ["offers","rules","screen","boarding","rides","meals","shift"]:
		if only.is_empty() or title in only:
			await call(title)
	quit(int(failed))

func go(steps: int,brake := false) -> void:
	for i in steps:
		await physics_frame
		tour.controls = {"brake":true} if brake else {}
		var places: Array = crowd.agents.map(func(a): return a.drawn())
		tour._physics_process(DT)
		examine(places)

# Starts again somewhere else and waits for an offer of one of the services.
func ask(app: String,seed: int,at: Vector2 = PLACES[0]) -> Job:
	tour.restart()
	touches.clear()
	jumps = 0
	wildest = 0
	events.clear()
	work.random.seed = seed
	stand_at(at)
	if app!="":
		work.deck = [app]
	work.rest = 0
	for i in 600:
		if work.job:
			break
		await go(1,true)
	return work.job

func stand_at(at: Vector2) -> void:
	var found := work.routes.locate(at)
	put(found[0].at(found[1]),found[0].heading(found[1]),0)

func put(at: Vector2,u: Vector2,speed: float) -> void:
	car.position = Soil.ground(at)+Vector3.UP*0.2
	car.rotation = Vector3(0,atan2(-u.x,-u.y),0)
	car.velocity = Vector3(u.x,0,u.y)*speed
	car.speed = speed
	car.boost = 0
	tour.heading = car.rotation.y
	crowd.last_yaw = car.rotation.y
	traffic.look_from(car.position)
	crowd.focus = traffic.focus

# On the lane next to the kerb, that far before a stop.
func bring(stop: Job.Stop,before: float,speed: float) -> void:
	var from: float = maxf(0,stop.along-before)
	var u := stop.way.heading(from)
	var at: Vector2 = stop.way.at(from)+Vector2(-u.y,u.x)*stop.way.lanes[-1]
	# Straight to the place, for there may be a bend in between.
	var last: Vector2 = stop.way.heading(stop.along)
	var goal: Vector2 = stop.way.at(stop.along)+Vector2(-last.y,last.x)*stop.way.lanes[-1]
	put(at,(goal-at).normalized() if goal.distance_to(at)>6 else u,speed)
	# Nobody else may be in the place where the car has just been put.
	traffic.reset()

func flat() -> Vector2:
	return Vector2(car.position.x,car.position.z)

# --- what is offered --------------------------------------------------------

func offers() -> void:
	var jobs: Array[Job] = []
	var wrong := []
	var slowest := 0
	var total := 0
	for seed in 60:
		var place: Vector2 = PLACES[seed%PLACES.size()]
		tour.restart()
		work.random.seed = seed
		work.seats = [3,4,4,1][seed%4]
		work.room = [2,3,4,10][seed%4]
		stand_at(place)
		await physics_frame
		var began := work.tick
		for i in 900:
			work.tick += 1
			work.look()
			if work.job:
				break
			if i%60==59:
				await physics_frame
		var job := work.job
		if not job:
			wrong.append([seed,"no offer"])
			continue
		slowest = maxi(slowest,work.tick-began)
		total += work.tick-began
		jobs.append(job)
		if job.people>work.seats or job.boxes>work.room or job.people+job.boxes<1 or job.people*job.boxes>0:
			wrong.append([seed,"load",job.people,job.boxes])
		if (job.app=="meia")!=(job.people>0) or job.app=="meia" and job.party.size()!=job.people:
			wrong.append([seed,"service",job.app,job.people,job.party.size()])
		for stop: Job.Stop in [job.from,job.to]:
			var kerb: float = tour.streets.kerb(stop.place)
			if kerb<0.2 or tour.streets.kerb(stop.road)>0 or stop.place.distance_to(stop.road)>5:
				wrong.append([seed,"not by a kerb",stop.title,kerb])
			var u := stop.way.heading(stop.along)
			var lane := stop.way.at(stop.along)+Vector2(-u.y,u.x)*stop.way.lanes[-1]
			if lane.distance_to(stop.place)>Shift.REACH*0.75:
				wrong.append([seed,"far from the lane",stop.title,lane.distance_to(stop.place)])
			if stop.title=="" or stop.title.contains("_link"):
				wrong.append([seed,"nameless",stop.title])
		for a in job.party:
			if Walks.on_road(a.place) or a.mode!=Mode.STAND or a.place.distance_to(flat())<100:
				wrong.append([seed,"badly placed",a.name,a.place])
	work.seats = 3
	work.room = 2
	check(jobs.size()==60 and wrong.is_empty(),"offers suit the car and wait on the sidewalk",[jobs.size(),wrong.slice(0,5)])
	check(slowest<240,"the search does not take long","%d steps at most, %d on average" % [slowest,total/maxi(1,jobs.size())])
	check(jobs.any(func(j): return j.app=="meia") and jobs.any(func(j): return j.app=="ifome"),"both services come up")
	var short := jobs.filter(func(j): return j.length<600)
	var long := jobs.filter(func(j): return j.length>900)
	var mean := func(list: Array) -> float: return list.reduce(func(sum,j): return sum+j.pay,0.0)/maxi(1,list.size())
	check(not short.is_empty() and not long.is_empty() and mean.call(long)>mean.call(short)*1.2,"longer trips pay more",[snappedf(mean.call(short),0.1),snappedf(mean.call(long),0.1)])
	var walls := 0
	var grass := 0
	var points := 0
	var gap := 0.0
	var off := 0.0
	var far := 0.0
	var sight := PhysicsRayQueryParameters3D.new()
	sight.collision_mask = 1
	var space := car.get_world_3d().direct_space_state
	for job in jobs:
		var route := work.routes.find([job.from.way,job.from.along],Vector2.ZERO,[job.to.way,job.to.along])
		off = maxf(off,absf(route.length-job.length)+absf(route.marks[-1]/route.length-1)*100)
		far = maxf(far,route.line[-1].distance_to(job.to.place))
		for i in range(1,route.line.size()):
			points += 1
			var a := route.line[i-1]
			var b := route.line[i]
			gap = maxf(gap,a.distance_to(b))
			grass += int(tour.streets.kerb(b)>1)
			sight.from = Soil.ground(a)+Vector3.UP*1.2
			sight.to = Soil.ground(b)+Vector3.UP*1.2
			if a!=b and not space.intersect_ray(sight).is_empty():
				walls += 1
				if OS.has_environment("DETAIL"):
					print("  wall from %s to %s on the way from %s to %s" % [a,b,job.from.title,job.to.title])
			if OS.has_environment("DETAIL") and a.distance_to(b)>45:
				print("  hole of %.0f m from %s to %s" % [a.distance_to(b),a,b])
	check(walls==0 and grass<points*0.01,"routes follow the streets, never through a wall",[points,walls,grass])
	check(gap<45 and off<3,"and have no holes",[snappedf(gap,0.1),snappedf(off,0.01)])
	check(far<Shift.REACH*1.6,"they end where the car may stop",snappedf(far,0.1))

# --- what does not count ----------------------------------------------------

func rules() -> void:
	var job := await ask("meia",3)
	check(work.job==job and job.state==State.OFFERED and not work.mark.visible,"an offer waits for an answer")
	await go(int(Shift.PATIENCE*60)+5,true)
	check(job.state==State.LAPSED and work.earned==0 and events.get("lapsed",0)==1,"without one it goes away",[job.state,events])
	job = await ask("meia",4)
	check(work.accept() and not work.accept() and job.state==State.COLLECT,"accepted only once")
	check(job.party.size()==job.people and job.party.all(func(a): return a.mode==Mode.STAND),"people wait at the kerb",job.people)
	bring(job.from,30,20)
	var passed := false
	for i in 150:
		await go(1)
		passed = passed or work.close
	check(passed and job.state==State.COLLECT and not car.held and flat().distance_to(job.from.place)>10,"driving past picks nobody up",snappedf(car.speed,0.1))
	bring(job.from,2,0)
	car.position.y += 6
	check(not work.near(job.from),"nor does a road above")
	# From the other side of the nearest building.
	var behind := false
	for i in 24:
		var at: Vector2 = job.from.place+Vector2.from_angle(i*TAU/24)*9.5
		car.position = Soil.ground(at)+Vector3.UP*0.2
		var ray := PhysicsRayQueryParameters3D.create(car.position+Vector3.UP,Walks.ground(job.from.place)+Vector3.UP,1)
		if not car.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			behind = behind or work.near(job.from)
	check(not behind,"nor through a wall")
	bring(job.from,3,0)
	await go(2,true)
	check(job.state==State.LOADING and car.held,"stopped beside them the car waits")
	var spot := car.position
	await go(12)
	check(car.position.distance_to(spot)<0.05,"without rolling away",snappedf(car.position.distance_to(spot),0.001))
	tour.restart()
	check(work.job==null and not car.held and work.earned==0 and not work.mark.visible and crowd.fares.all(func(a): return a.mode==Mode.AWAY) and work.bags.all(func(b): return b.holder==null),"starting again clears everything")
	tour.next()
	for i in 400:
		await physics_frame
		tour._physics_process(DT)
	check(work.job==null and not work.visible,"no offers during the automatic drive")
	tour.manual = true

# The traffic waits for whoever is getting in: nobody is kept away from the door.
func boarding() -> void:
	var slowest := 0.0
	var late := []
	for seed in range(10,22):
		var job := await ask("meia",seed,PLACES[seed%PLACES.size()])
		work.accept()
		await stop_at(job.from,State.COLLECT)
		var steps := 0
		while job.state==State.LOADING and steps<700:
			await go(1)
			steps += 1
		slowest = maxf(slowest,steps/60.0)
		if job.state!=State.DELIVER or steps>6*60:
			late.append([seed,job.people,job.state,steps])
	check(late.is_empty(),"everybody gets in quickly",[late,"%.1f s at most" % slowest])
	verdict("nobody touched while boarding")

# --- a whole job ------------------------------------------------------------

func rides() -> void:
	for seed: int in [11,12,13,14]:
		await whole("meia",seed)

func meals() -> void:
	for seed: int in [21,22,23,24]:
		await whole("ifome",seed)

func stop_at(stop: Job.Stop,state: int) -> int:
	bring(stop,24,9)
	var steps := 0
	while work.job and work.job.state==state and steps<500:
		var gap: float = stop.along-work.routes.locate(flat(),-Vector2(car.basis.z.x,car.basis.z.z))[1] if steps%4==0 else INF
		await go(1,gap<5 or car.speed<1 or steps>0 and tour.controls.has("brake"))
		steps += 1
		if OS.has_environment("DETAIL") and steps%60==0:
			print("  stop_at %s: car %s gap %.1f speed %.1f close %s state %d" % [stop.place,flat(),gap,car.speed,work.close,work.job.state if work.job else -1])
	return steps

func whole(app: String,seed: int) -> void:
	var title := "%s %d" % [app,seed]
	var job := await ask(app,seed,PLACES[seed%PLACES.size()])
	work.accept()
	await stop_at(job.from,State.COLLECT)
	var steps := 0
	while job.state==State.LOADING and steps<700:
		await go(1)
		steps += 1
	var aboard := job.party.filter(func(a): return a.mode==Mode.AWAY).size()
	check(job.state==State.DELIVER and steps<Shift.SLOWEST*60-5 and aboard==job.people,title+": picked up",[job.people,job.boxes,"%.1f s" % (steps/60.0)])
	await go(40)
	check(not car.held and car.speed>1,title+": the car goes on",snappedf(car.speed,0.1))
	if app=="ifome":
		check(work.bags.all(func(b): return b.holder==null),title+": the bags are in the car")
		check(job.guest!=null,title+": somebody waits for them")
	job.left = job.limit*0.5
	await stop_at(job.to,State.DELIVER)
	steps = 0
	while work.job and steps<700:
		await go(1)
		steps += 1
	check(job.state==State.DONE and steps<Shift.SLOWEST*60-5,title+": delivered","%.1f s" % (steps/60.0))
	var worth: int = job.pay+job.bonus
	check(work.earned==worth and job.bonus>job.pay*0.15 and job.bonus<=ceili(job.pay*0.25),title+": paid, more for being quick",[job.pay,job.bonus,work.earned])
	if app=="meia":
		check(job.party.all(func(a): return a.mode!=Mode.AWAY and a.place.distance_to(job.to.place)<14),title+": everybody got out there")
	else:
		check(work.bags.filter(func(b): return b.holder==job.guest).size()==job.boxes,title+": every bag was handed over")
	await go(150)
	var lost := job.party.filter(func(a): return a.mode in [Mode.COME,Mode.IN,Mode.OUT] or a.mode!=Mode.AWAY and a.size<1).size()
	check(lost==0,title+": back to ordinary life",lost)
	check(events=={"offered":1,"accepted":1,"loaded":1,"paid":1} or events=={"offered":2,"accepted":1,"loaded":1,"paid":1},title+": announced once each",events)
	verdict(title+": nobody touched")

# --- on the screen ----------------------------------------------------------

func screen() -> void:
	var job := await ask("meia",5)
	hud.set_process(true)
	var before := root.size
	var texts: Dictionary = hud.lang.messages
	var clash := []
	var tight := []
	for extent: Vector2i in [Vector2i(1280,720),Vector2i(1520,720),Vector2i(1600,720),Vector2i(1280,960)]:
		root.size = extent
		for language in ["en","pt-BR","es"]:
			hud.lang.messages = {"en":texts[language],"pt-BR":texts[language],"es":texts[language]}
			for i in 3:
				await process_frame
			var card: Rect2 = hud.jobs.card().grow(10)
			var others: Array = hud.buttons.values()+[hud.minimap]
			for other: Control in others:
				if other.is_visible_in_tree() and other.get_global_rect().intersects(card):
					clash.append([extent,language,other.name])
			if not Rect2(Vector2.ZERO,hud.size).encloses(card):
				clash.append([extent,language,card])
			for key in ["offer_accept","job_stop","job_wait","job_fetch_meia","job_fetch_ifome","job_take"]:
				if hud.jobs.width(hud.lang.msg(key),25)>hud.jobs.WIDE-24:
					tight.append([language,key])
	root.size = before
	hud.lang.messages = texts
	for i in 3:
		await process_frame
	check(clash.is_empty(),"the offer is clear of every button",clash.slice(0,4))
	check(tight.is_empty(),"its words fit",tight)
	check(hud.jobs.fit("Avenida Brigadeiro Luís Antônio do Outro Lado",22,300).ends_with("…"),"a long name is cut short")
	# One finger steers, the other one answers.
	touch(0,hud.buttons.left.get_global_rect().get_center(),true)
	check(tour.controls.has("left"),"one finger steers")
	touch(1,hud.jobs.card().get_center(),true)
	check(job.state==State.COLLECT and tour.controls.has("left"),"a second finger takes the offer",job.state)
	touch(1,hud.jobs.card().get_center(),false)
	touch(0,hud.buttons.left.get_global_rect().get_center(),false)
	await process_frame
	check(hud.minimap.goal.visible and hud.minimap.goal.position.distance_to(hud.minimap.size/2)<hud.minimap.SIDE/2,"the place is on the small map")
	check(not hud.jobs.offering() and hud.jobs.guiding(),"and an arrow leads there")
	# Ahead on the route is where it points.
	stand_at(PLACES[0])
	work.aim()
	tour.camera_step(1.0)
	await process_frame
	for i in 80:
		hud.jobs._process(0.05)
	var line: PackedVector2Array = work.route.line
	var k := work.route.marks.bsearch(18.0)
	var real: Vector2 = line[k]-flat()
	check(absf(angle_difference(hud.minimap.ahead.angle_to(real),hud.jobs.turn))<0.5,"along the street",[snappedf(hud.jobs.turn,0.01),snappedf(hud.minimap.ahead.angle_to(real),0.01)])
	job = await ask("ifome",6)
	hud.action("pause")
	touch(0,hud.jobs.card().get_center(),true)
	touch(0,hud.jobs.card().get_center(),false)
	check(job.state==State.OFFERED,"nothing is accepted during a pause")
	hud.action("pause")

func touch(finger: int,at: Vector2,down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = at
	event.pressed = down
	hud._input(event)

# --- driving it for real ----------------------------------------------------

# A driver who only follows the arrow, through the traffic, from job to job.
func shift() -> void:
	tour.restart()
	touches.clear()
	jumps = 0
	events.clear()
	work.random.seed = 77+int(OS.get_environment("SEED"))
	var stuck := 0.0
	var back := 0.0
	var trips := []
	var idle := 0
	work.paid.connect(func(job): trips.append([job.app,roundi(job.length),roundi(job.limit-job.left),job.pay,job.bonus]))
	for i in 210*60:
		await physics_frame
		if work.job and work.job.state==State.OFFERED:
			work.accept()
		idle += int(work.job==null)
		var steer := 0.0
		var brake := false
		if work.job and work.job.active():
			var goal: Vector2 = work.heading()
			var to := car.to_local(Vector3(goal.x,car.position.y,goal.y))
			steer = atan2(to.x,-to.z)
			var away: float = work.remaining()
			brake = work.close or away<car.speed*car.speed/34+7 and car.speed>4 or absf(steer)>0.7 and car.speed>9
		stuck = stuck+DT if car.speed<1 and not car.held and not work.close else 0.0
		if stuck>0.6:
			back = 1.6
			stuck = 0
		back -= DT
		tour.controls.clear()
		if absf(steer)>0.05 and absf(steer)*3>fposmod(i*0.37,1):
			tour.controls["left" if (steer<0)==(back<=0) else "right"] = true
		if brake or back>0:
			tour.controls["brake"] = true
		var places: Array = crowd.agents.map(func(a): return a.drawn())
		tour._physics_process(DT)
		examine(places)
		if OS.has_environment("DETAIL") and i%180==0:
			print("  %d s at %s, %.0f m/s, %s, %.0f m left, close %s, stuck %.1f" % [i/60,flat().round(),car.speed,"no job" if not work.job else "%s %d to %s" % [work.job.app,work.job.state,work.job.target().place.round()],work.remaining(),work.close,stuck])
		if trips.size()>=3:
			break
	check(trips.size()>=2,"following the arrow gets the work done",trips)
	check(trips.all(func(t): return t[4]>0),"with time to spare",work.earned)
	check(idle<60*30,"there is always something to do","%d s without an offer" % (idle/60))
	verdict("nobody touched on the way")
