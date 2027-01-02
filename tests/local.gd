class_name TestLocal
extends SceneTree
# The one game, as it is entered from the first screen: a match with made-up players.
const Names = preload("../net/names.gd")
const Traffic = preload("../world/traffic.gd")
const Grid = preload("../net/grid.gd")
const Cast = preload("../world/crowd/cast.gd")
var failed := false

func check(good: bool,what: String,detail: Variant = "") -> void:
	failed = failed or not good
	print("%s %s %s" % ["PASS" if good else "FAIL",what,detail])

func _initialize() -> void:
	run()

func run() -> void:
	var router = preload("../services/scene_router.gd")
	router.unlocked = true
	router.simulate = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var tour: Node3D = current_scene.get_node("Tour")
	for i in 3:
		await physics_frame
	tour.set_physics_process(false)
	var table = tour.table
	check(table!=null and tour.net==null,"a match of this phone")
	table.random.seed = 24
	tour.work.market.random.seed = 24
	tour.traffic.random.seed = 24
	table.deal()
	var dt := 1.0/60
	var in_grid := []
	var lost := {}
	var starting := {}
	var run_for := func(seconds: float):
		for i in int(seconds*60):
			tour._physics_process(dt)
			if tour.traffic.grid_hold and in_grid.is_empty():
				for npc in tour.traffic.vehicles:
					if npc.visible and Traffic.in_grid_zone(npc.position):
						in_grid.append(npc.position)
						break
			if table.phase==table.Phase.RUNNING:
				for seat in starting:
					if not table.rivals.has(seat) or table.rivals[seat].car!=starting[seat] or not starting[seat].visible:
						lost[seat] = true
			if i%20==19:
				await physics_frame
	var unique := {}
	for n in Names.ALL:
		unique[n] = true
	check(unique.size()==50,"fifty made-up players",unique.size())
	await run_for.call(5.0)
	check(table.bots.size()==9 and table.phase==table.Phase.GRID,"the room fills up and the count starts",[table.bots.size(),table.phase])
	var all := {}
	for k in range(1,10):
		all[table.who(k)] = true
	check(all.size()==9 and not all.has(""),"nine different names",all.keys())
	var from: Array = table.bots.map(func(b): return b.car.position)
	for b in table.bots:
		starting[b.seat] = b.car
	await run_for.call(table.Match.COUNT)
	check(table.phase==table.Phase.RUNNING,"the match runs")
	await run_for.call(100.0)
	var gone := 0
	var sunk := 0
	for i in 9:
		var car: Node3D = table.bots[i].car
		gone += int(car.position.distance_to(from[i])>60)
		sunk += int(car.position.y<-20)
	check(gone>=8 and sunk==0,"the others drive around the city",[gone,sunk])
	check(in_grid.is_empty() and not tour.traffic.grid_hold,"traffic waits outside the grid until release",in_grid)
	check(lost.is_empty(),"the same nine cars stay visible",lost.keys())
	# A long pickup, delivery and two stops can take over 100 seconds.
	var paid := 0
	for retry in 11:
		if retry>0:
			await run_for.call(12.0)
		paid = 0
		for k in range(1,10):
			paid += int(table.desk.purses[k]>0 and table.desk.done[k]>0)
		if paid>=8:
			break
	check(paid>=8,"the others earn money",Array(table.desk.purses))
	var crowd: Node3D = tour.crowd
	var shirts := {}
	for a in crowd.agents:
		if a.look>=Cast.SHIRT:
			shirts[a.look/Cast.SHIRT] = shirts.get(a.look/Cast.SHIRT,0)+1
	check(shirts.size()==5,"supporters of the four clubs and of Brazil in the crowd",shirts)
	var Weather = preload("../world/weather.gd")
	var seen := {}
	var sudden := 0.0
	for k in 200:
		var list: Array = Weather.plan(PackedInt32Array([k,k*7%10,k*3%10]))
		for change in list:
			seen[change[1]] = true
		for t in 600:
			var a: Vector2 = Weather.at(list,t)
			sudden = maxf(sudden,(Weather.at(list,t+1)-a).length())
			if a.y>0.01 and a.x<0.99:
				sudden = 9
	check(seen.size()==3 and sudden<0.06,"three weathers that change little by little, and rain only from a covered sky",[seen.keys(),sudden])
	check(Weather.plan(table.places)==Weather.plan(table.places.duplicate()),"every player sees the same sky")
	var Fauna = preload("../audio/fauna.gd")
	var shouts: Control = current_scene.get_node("HUD").shouts
	var lang: RefCounted = shouts.lang
	var missing := []
	for group: String in ["people","ride_rush","ride_late","ride_happy","ride_unhappy","thanks"]:
		for n in lang.lines("shouts_"+group).size():
			var key := "gente/fala_%shomem_%s_l%02d" % ["job_" if group in Fauna.JOBS else "",group,n]
			if not tour.stage.hub.has(key):
				missing.append(key)
	# The prototype voices are made by tools/voices.py and are not in git.
	check(missing.is_empty() or not FileAccess.file_exists("res://audio/banco/gente/fala_homem_people_l00.wav.import"),"every line has its voice",missing.slice(0,3))
	table.length = 1
	table.until = table.now+200
	await run_for.call(1.0)
	var order: Array = table.desk.order
	var sorted := true
	for i in order.size()-1:
		sorted = sorted and table.desk.purses[order[i]]>=table.desk.purses[order[i+1]]
	check(table.phase==table.Phase.OVER and sorted and order.size()==10,"the result, best first",order)
	var results: Control = current_scene.get_node("HUD").results
	await process_frame
	check(results.visible,"the result shows")
	var names: Array = table.names.duplicate()
	await run_for.call(13.0)
	check(table.phase!=table.Phase.OVER and table.names!=names and table.desk.purses[1]==0,"another match follows",table.phase)
	await room(router)
	quit(int(failed))

# From "Play" the room fills up on its own screen, and those in it are in the match.
func room(router: GDScript) -> void:
	router.leave()
	change_scene_to_file("res://scenes/home.tscn")
	await scene_changed
	current_scene.play.pressed.emit()
	var sheet: Control = current_scene.sheet
	var shown: Array = sheet.names
	check(sheet.there==0,"play opens a room, still empty")
	await scene_changed
	var tour: Node3D = current_scene.get_node("Tour")
	var table = tour.table
	var ready: bool = table.bots.size()==9 and tour.car.position.distance_to(table.place().origin)<0.5
	for b in table.bots:
		ready = ready and b.car.is_visible_in_tree() and b.car.transform.is_equal_approx(Grid.place(table.places[b.seat]))
	check(ready,"all ten cars in place on the first frame")
	for i in 5:
		await physics_frame
	check(table.names.slice(1)==shown and table.bots.size()==9 and table.phase==table.Phase.GRID,"and its players start the count",[table.bots.size(),table.phase])
