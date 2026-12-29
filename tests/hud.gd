class_name TestHud
extends SceneTree
# The screen of a match: everything in its corner, apart from each other, on every
# shape of screen and in every language, and what each part says. With "-- --production"
# it is the public version, which has no tools of development.
const Edges = preload("../scenes/edges.gd")
const Clock = preload("../scenes/clock.gd")
const Preferences = preload("../services/preferences.gd")
const Client = preload("../net/client.gd")
const Job = preload("../work/job.gd")
const Market = preload("../work/market.gd")
const Car = preload("../world/car.gd")
const SCREENS := [Vector2i(1280,720),Vector2i(1520,720),Vector2i(1600,720),Vector2i(1280,960)]
# A phone with the camera in the corner, another with a notch at the left, and none.
const PHONES := [{},{cuts=[Rect2(0,0,75,101)],swipe=42.0,foot=0.0},{cuts=[Rect2(0,166,87,388)],swipe=0.0,foot=39.0},{cuts=[Rect2(1433,166,87,388)],swipe=42.0,foot=0.0}]
var failed := false
var hud: Control
var tour: Node3D

# What the ranking and the clock ask of a match on the network.
class Fake:
	extends Node
	const Phase = Client.Phase
	var phase := Phase.RUNNING
	var seat := 3
	var time := 600.0
	var roster := range(10).map(func(i): return [i%4,3 if i!=7 else 0])
	var desk := {order=range(10),purses=PackedInt32Array([0,0,0,0,0,0,0,0,0,0])}
	func left() -> float:
		return time

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func run() -> void:
	Preferences.place = "user://test_hud.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Preferences.place))
	preload("../services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	hud = current_scene.get_node("HUD")
	tour = current_scene.get_node("Tour")
	for i in 5:
		await physics_frame
	tour.set_physics_process(false)
	var public := "--production" in OS.get_cmdline_user_args()
	check(hud.tools!=public,"the public version has no tools",hud.tools)
	if public:
		await menu(false)
	else:
		await apart()
		await places()
		await north()
		await bars()
		await list()
		await menu(true)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Preferences.place))
	quit(int(failed))

func frames(count := 3) -> void:
	for i in count:
		await process_frame

# With everything on the screen that there can be at the same time.
func apart() -> void:
	var fake := Fake.new()
	root.add_child(fake)
	hud.ranking.net = fake
	hud.ranking.wait = 0
	var clock := Clock.new()
	hud.board.add_child(clock)
	clock.setup(hud.lang,fake)
	hud.clock = clock
	var texts: Dictionary = hud.lang.messages
	var before := root.size
	var wrong := []
	var least := INF
	for phone: Dictionary in PHONES:
		Edges.pretend = phone if not phone.is_empty() else {foot=0.0}
		for extent: Vector2i in SCREENS:
			root.size = extent
			for language in ["en","pt-BR","es"]:
				hud.lang.messages = {"en":texts[language],"pt-BR":texts[language],"es":texts[language]}
				# One of the longest names.
				hud.whereabouts.shown = "Avenida Brigadeiro Luís Antônio"
				hud.layout()
				await frames()
				var parts := {map=hud.minimap.get_global_rect(),name=hud.whereabouts.box(),clock=clock.box(),pause=hud.buttons.pause.get_global_rect(),ranking=hud.ranking.box(),
					cards=hud.jobs.card().merge(hud.jobs.card(Market.MOST-1)),dash=hud.dash.box(),left=hud.groups[0].get_global_rect(),right=hud.groups[1].get_global_rect()}
				var rim := Rect2(Vector2.ZERO,hud.size).grow(-Edges.RIM+0.5)
				for a: String in parts:
					if not rim.encloses(parts[a]):
						wrong.append([extent,language,a,"outside",parts[a]])
					for b: String in parts:
						if a<b and parts[a].intersects(parts[b]):
							wrong.append([extent,language,a,b])
					# The map is round: see clear_round.
					for hole: Rect2 in phone.get("cuts",[]):
						if a!="map" and parts[a].intersects(hole):
							wrong.append([extent,language,a,"under the camera"])
				least = minf(least,parts.left.position.x-maxf(Edges.RIM,phone.get("swipe",0.0)))
				if absf(clock.box().get_center().x-hud.size.x/2)>1 or absf(parts.dash.get_center().x-hud.size.x/2)>1:
					wrong.append([extent,language,"not in the middle"])
				if parts.pause.position.x<parts.clock.end.x or parts.pause.end.x>parts.ranking.position.x:
					wrong.append([extent,language,"the pause is not between clock and ranking"])
	check(wrong.is_empty(),"everything in its place, apart, 20 pixels from the rim and clear of cameras",wrong.slice(0,5))
	check(least>=0,"the thumbs keep out of the strip for swipes",least)
	Edges.pretend = {}
	hud.lang.messages = texts
	root.size = before
	hud.clock = null
	clock.queue_free()
	hud.ranking.net = tour.net
	hud.whereabouts.shown = ""
	hud.layout()
	fake.queue_free()
	await frames()

# The names that the GDD gives as examples.
func places() -> void:
	var part: Control = hud.whereabouts
	var got := {}
	for spot: Array in [["Avenida Paulista",Vector2(-470,690)],["Praça da Sé",Vector2(0,0)],["Praça da República",Vector2(-635,45)],["Vale do Anhangabaú",Vector2(-302,-71)]]:
		var at := Vector3(spot[1].x,preload("../world/city_plan.gd").point(spot[1].x,spot[1].y).y,spot[1].y)
		got[spot[0]] = part.name_at(at,Vector2.RIGHT)
	for e: Dictionary in tour.network.edges:
		if e.name=="Rua Vinte e Cinco de Março" and not got.has("Rua 25 de Março"):
			var i: int = e.path.size()/2
			var way: Vector3 = e.path[mini(i+1,e.path.size()-1)]-e.path[maxi(i-1,0)]
			got["Rua 25 de Março"] = part.name_at(e.path[i],Vector2(way.x,way.z).normalized())
	check(got.size()==5 and got.keys().all(func(k): return got[k]==k),"the place has the name that people use",got)
	# On every street, going along it.
	var wrong := {}
	var count := 0
	for e: Dictionary in tour.network.edges:
		var i: int = e.path.size()/2
		var way: Vector3 = e.path[mini(i+1,e.path.size()-1)]-e.path[maxi(i-1,0)]
		var name_of: String = part.name_at(e.path[i],Vector2(way.x,way.z).normalized())
		count += 1
		if name_of!=preload("../world/city_plan.gd").said(e.name) and not name_of.begins_with("Praça") and not name_of.begins_with("Largo") and not name_of.begins_with("Vale"):
			wrong[e.name] = name_of
	check(wrong.is_empty(),"every street says its own name, above and below the others too",[count,wrong])
	# A corner gone past does not change it, and a change fades in without moving.
	tour.car.position = Vector3(-470,preload("../world/city_plan.gd").point(-470,690).y,690)
	part.shown = ""
	part.coming = ""
	part.wait = 0
	part._process(0.05)
	for i in 8:
		part._process(0.05)
	var first: String = part.shown
	var at: Vector2 = part.box().position
	part.coming = "Rua Pamplona"
	part.lasted = 0
	part.wait = 9
	part._process(0.3)
	var held: String = part.shown
	var alphas := []
	for i in 14:
		part._process(0.05)
		alphas.append(part.modulate.a)
	check(first=="Avenida Paulista" and held==first and part.shown=="Rua Pamplona" and part.modulate.a==1 and alphas.min()<0.4,"it changes after a moment, with a short fade",[first,held,part.shown,snappedf(alphas.min(),0.01)])
	check(part.box().position.y==at.y,"and stays where it is")

func north() -> void:
	var map: Control = hud.minimap
	var off := 0.0
	var middle: Vector2 = map.size/2
	for i in 8:
		var yaw := i*TAU/8+0.2
		tour.car.position = Vector3(-300,300,0)
		tour.car.rotation = Vector3(0,yaw,0)
		tour.heading = yaw
		tour.camera_step(0.0)
		map.follow()
		var real: Vector2 = map.spot(map.here+Vector2(0,-60))-map.spot(map.here)
		off = maxf(off,absf(real.angle_to(map.north.position-middle)))
	check(map.north.visible and off<0.01,"the N shows where north is",snappedf(off,0.001))
	# Where to fetch and to deliver.
	var job := Job.new()
	job.app = "ifome"
	job.from = Job.Stop.new()
	job.to = Job.Stop.new()
	job.from.place = map.here+Vector2(30,0)
	job.to.place = map.here+Vector2(0,900)
	job.state = Job.State.COLLECT
	tour.work.job = job
	map.follow()
	check(map.goal.visible and map.drop.visible and map.goal.position.distance_to(map.spot(job.from.place))<0.1 and map.drop.position.distance_to(middle)<map.SIDE/2,"both ends of a job are on the map")
	job.state = Job.State.DELIVER
	map.follow()
	check(not map.goal.visible and map.drop.visible and map.drop.scale.x==1,"then only where to deliver")
	tour.work.job = null
	map.follow()
	check(not map.goal.visible and not map.drop.visible,"and nothing without a job")

func bars() -> void:
	var car: Car = tour.car
	var dash: Control = hud.dash
	car.boost = 0
	car.cooldown = 0
	car.speed = 0
	dash._process(0)
	check(dash.fuel==1 and dash.pace==0,"full of nitro and standing still",[dash.fuel,dash.pace])
	# The same rules as in the car, without driving it.
	var burn := []
	car.boost = car.nitro_duration
	while car.boost>0:
		dash._process(0)
		burn.append(dash.fuel)
		car.boost = maxf(0,car.boost-1/60.0)
	car.cooldown = car.recharge
	var fill := []
	while car.cooldown>0:
		dash._process(0)
		fill.append(dash.fuel)
		car.cooldown = maxf(0,car.cooldown-1/60.0)
	dash._process(0)
	fill.append(dash.fuel)
	var step := 0.0
	for line: Array in [burn,fill]:
		for i in line.size()-1:
			step = maxf(step,absf(line[i+1]-line[i]))
	check(absf(burn.size()/60.0-5)<0.05 and absf(fill.size()/60.0-30)<0.05 and step<0.005 and fill[-1]==1 and fill[0]==0,"empty in 5 s, full in 30 s, little by little",[burn.size()/60.0,fill.size()/60.0,snappedf(step,0.0001)])
	car.speed = car.top_speed
	dash._process(0)
	var usual: float = dash.pace
	car.speed = car.top_speed*Car.NITRO
	dash._process(0)
	check(usual>0.7 and usual<0.78 and dash.pace==1 and dash.shown==roundi(car.top_speed*Car.NITRO*3.6),"red only with nitro",[snappedf(usual,0.01),dash.shown])
	check(absf(dash.bars.position.y+dash.BARS.y/2-(dash.box().get_center().y))<10,"the number is beside the middle of the bars")
	car.speed = 0

func list() -> void:
	var fake := Fake.new()
	root.add_child(fake)
	var ranking: Control = hud.ranking
	ranking.net = fake
	fake.desk.purses[3] = 120
	fake.desk.purses[8] = 95
	fake.desk.order = [3,8,0,1,2,4,5,6,7,9]
	ranking.wait = 0
	ranking._process(0.01)
	check(ranking.rows.size()==10 and ranking.rows[0]==[3,120,true,true] and ranking.rows[1]==[8,95,false,true],"ten rows, best first",ranking.rows.slice(0,2))
	check(ranking.shine>0 and ranking.rows.filter(func(r): return not r[3]).map(func(r): return r[0])==[7],"new money shines, who left is dimmed")
	check(ranking.box().get_area()/(hud.size.x*hud.size.y)<0.07,"small on the screen",snappedf(ranking.box().get_area()/(hud.size.x*hud.size.y),0.001))
	var clock := Clock.new()
	hud.board.add_child(clock)
	clock.setup(hud.lang,fake)
	var said := []
	for state: Array in [[Client.Phase.GRID,4.0],[Client.Phase.RUNNING,599.4],[Client.Phase.RUNNING,61.0],[Client.Phase.RUNNING,0.2],[Client.Phase.OVER,9.0]]:
		fake.phase = state[0]
		fake.time = state[1]
		clock._process(0)
		said.append(Clock.words(clock.shown))
	check(said==["10:00","10:00","01:01","00:01","00:00"],"the clock goes from 10:00 to 00:00",said)
	clock.queue_free()
	ranking.net = tour.net
	fake.queue_free()

func press(key: String) -> void:
	hud.buttons[key].pressed.emit()
	await frames()

func menu(tools: bool) -> void:
	var finger := InputEventScreenTouch.new()
	finger.index = 1
	finger.pressed = true
	finger.position = hud.buttons.pause.get_global_rect().get_center()
	var steer := InputEventScreenTouch.new()
	steer.pressed = true
	steer.position = hud.buttons.left.get_global_rect().get_center()
	hud._input(steer)
	check(tour.controls.has("left"),"a thumb steers")
	hud._input(finger)
	await frames()
	check(tour.paused and paused and hud.menu.visible and not hud.pad.visible and tour.controls.is_empty(),"another finger opens the menu")
	var shown: Array = hud.buttons.keys().filter(func(k): return hud.buttons[k].is_visible_in_tree())
	var wanted := ["resume","settings","leave"]+(["view","route","roads","areas","sectors","limits","fps","restart"] if tools else [])
	shown.sort()
	wanted.sort()
	check(shown==wanted,"with what belongs in it and nothing else",shown)
	await press("settings")
	check(hud.sheet!=null and not hud.menu.visible,"the settings open from it")
	hud.sheet.take("alternative")
	hud.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames()
	check(hud.sheet==null and hud.menu.visible and hud.sides[0]==["brake","nitro"],"the back button closes them, and the new layout is there",hud.sides)
	if tools:
		await press("areas")
		check(hud.inspection.layers.areas and hud.buttons.areas.button_pressed,"a tool stays on")
		await press("view")
		check(tour.aerial and not hud.menu.visible and hud.buttons.street.is_visible_in_tree() and not hud.minimap.visible,"the map takes its place")
		await press("street")
		check(not tour.aerial and hud.menu.visible,"and gives it back")
	await press("resume")
	check(not tour.paused and not paused and not hud.menu.visible and hud.pad.visible,"and the game goes on")
	hud.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames()
	check(hud.menu.visible,"the back button opens the menu, it does not leave")
	await press("resume")
