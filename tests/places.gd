class_name TestPlaces
extends SceneTree
# Where people go on the real map besides the sidewalks: the squares, the roadway of Rua
# 25 de Março and the shops; and how they move there. The car stands still by each place
# for a while. tests/places.gd -- [part...]
const Phone = preload("phone.gd")
const Agent = preload("../world/crowd/agent.gd")
const Mode = Agent.Mode
const Walks = preload("../world/crowd/walks.gd")
const Soil = preload("../world/soil.gd")
const Streets = preload("../world/streets.gd")
# Where the car stands, and the least and most people out of the sidewalks around it.
const PARTS := {se=[Vector2(-45,20),35,95],marco=[Vector2(-262,-392),25,80],paulista=[Vector2(-100,690),0,5],republica=[Vector2(-575,30),12,60],comum=[Vector2(300,-300),0,5]}
const SHARED := "Rua Vinte e Cinco de Março"
# Movements that take the body along by themselves, whatever the feet do.
const CARRIED := [Mode.DODGE,Mode.SHOCK,Mode.ACT,Mode.IN,Mode.OUT,Mode.FLY,Mode.LAND]
const SECONDS := 40
var failed := false
var ball := PhysicsShapeQueryParameters3D.new()

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,what: String,detail: Variant = "") -> void:
	failed = failed or not ok
	print("PASS " if ok else "FAIL ",what," ",detail)

func run() -> void:
	preload("../services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var tour: Node = current_scene.get_node("Tour")
	ball.shape = SphereShape3D.new()
	ball.shape.radius = 0.2
	ball.collision_mask = 1
	for i in 3:
		await physics_frame
	var only := Phone.words()
	if only.is_empty() or "map" in only:
		map(tour)
	for title: String in PARTS:
		if only.is_empty() or title in only:
			await stay(tour,title)
	quit(int(failed))

func walled(at: Vector2) -> bool:
	ball.transform = Transform3D(Basis.IDENTITY,Soil.ground(at)+Vector3.UP*0.95)
	return not root.world_3d.direct_space_state.intersect_shape(ball,1).is_empty()

func map(tour: Node) -> void:
	var streets: Resource = tour.streets
	var titles := {}
	var lost := 0
	var inside := 0
	var cut := 0
	for g in streets.grounds:
		titles[g.title] = titles.get(g.title,0)+g.nodes.size()
		for door: Vector3i in g.doors:
			lost += int(g.route(door.x,0).is_empty())
		for p: Vector2 in g.nodes:
			inside += int(walled(p))
			cut += int(g.shared!=(streets.kerb(p)<0.6))
	check(titles.has("Praça da Sé") and titles.has(SHARED) and titles.size()>=8,"squares to walk in",titles)
	check(lost==0,"every way in leads everywhere",lost)
	check(inside==0,"no path goes into a wall",inside)
	check(cut==0,"squares are away from the vehicles, and only the shared roadway is on it",cut)
	check(streets.grounds.all(func(g): return g.shared==(g.title==SHARED)),"nobody strolls on the roadway of another street")
	var shops := 0
	for l in streets.loops:
		shops += l.shops.size()
	check(shops>800,"doors of shops",shops)
	# The trees of the Praça da Sé are solid ones of world/se, and its benches (12, see
	# traffic_body.gd) are places of the streets.
	var Se = preload("../world/se/layout.gd")
	var green := [Se.palms().size()+Se.trees().size()+Se.jacarandas().size(),streets.spots.filter(func(s): return s.kind==12 and s.at.length()<70).size()]
	check(green[0]>8 and green[1]>8,"trees and benches in the Praça da Sé",green)

func stay(tour: Node,title: String) -> void:
	var crowd: Node = tour.crowd
	var spot: Vector2 = PARTS[title][0]
	var best := INF
	var home := Vector3.ZERO
	var street: Streets.Way
	for w in tour.streets.ways_near(spot,40):
		for i in int(w.length):
			if w.at(i).distance_to(spot)<best:
				best = w.at(i).distance_to(spot)
				home = w.ground(i,w.lanes[-1])+Vector3.UP*0.1
				street = w
	tour.car.position = home
	tour.car.velocity = Vector3.ZERO
	tour.gather()
	var away := 0
	var walls := {}
	var astray := {}
	var clips := {}
	var gliding := {}
	var marching := {}
	var slip := 0.0
	var into := 0
	var out := 0
	var acts := {}
	var rude := 0
	var modes := []
	var places := []
	var frames := []
	var samples := 0
	var across := [0,0,0,0,0]
	for i in SECONDS*60:
		tour.car.position = home
		tour.car.velocity = Vector3.ZERO
		await physics_frame
		for a: Agent in crowd.agents:
			if modes.size()<=a.id:
				modes.append(a.mode)
				places.append(a.place)
				frames.append([a.clip,a.frame])
				continue
			var moved: float = a.place.distance_to(places[a.id])
			var same: bool = modes[a.id]==a.mode
			if modes[a.id]==Mode.GO and a.mode==Mode.AWAY and a.after==Mode.AWAY:
				into += 1
			elif modes[a.id]==Mode.AWAY and a.mode==Mode.GO:
				out += 1
			if a.mode==Mode.ACT and not same:
				acts[a.clip] = acts.get(a.clip,0)+1
				rude += int(a.clip in crowd.ANTICS and not crowd.calm(a.place,8))
			if same and a.mode!=Mode.AWAY and not a.mode in CARRIED and a.kind!=Agent.Kind.BIRD and a.awake>crowd.tick and frames[a.id][0]==a.clip and moved<2:
				# Feet: a step of the drawing for each step of the way.
				if a.stride>0:
					var steps: float = (a.frame-frames[a.id][1])/a.frames*a.stride
					slip = maxf(slip,absf(steps-moved))
				elif moved>0.02:
					gliding[a.clip] = gliding.get(a.clip,0)+1
			modes[a.id] = a.mode
			places[a.id] = a.place
			frames[a.id] = [a.clip,a.frame]
		if i%60!=59:
			continue
		samples += 1
		for a: Agent in crowd.agents:
			if a.mode==Mode.AWAY or a.kind>Agent.Kind.SEAT:
				continue
			clips[a.clip] = clips.get(a.clip,0)+1
			if a.mode==Mode.ROAM:
				away += 1
				if title=="marco" and a.stride>0 and tour.streets.grounds[a.ground].shared:
					var side := lateral(street,a.place)/street.half
					if absf(side)<1:
						across[floori((side+1)*2.5)] += 1
				if walled(a.place):
					walls["%s %s" % [a.name,a.place.round()]] = true
				if Walks.on_road(a.place) and not tour.streets.grounds[a.ground].shared:
					astray[a.name] = astray.get(a.name,0)+1
			elif a.mode==Mode.WALK and Walks.on_road(a.place):
				astray[a.name] = astray.get(a.name,0)+1
	for clip: String in clips:
		clips[clip] = snappedf(clips[clip]/float(samples),0.1)
	check(away>=PARTS[title][1]*samples and away<=PARTS[title][2]*samples,title+": people away from the sidewalks",snappedf(away/float(samples),0.1))
	if title=="marco":
		check(street.title==SHARED and across.min()>=4*samples,"walking across the full width of the 25 de Março",across.map(func(n): return snappedf(float(n)/samples,0.1)))
	check(walls.is_empty(),title+": nobody inside a wall",walls)
	check(astray.is_empty(),title+": nobody strolls among the vehicles elsewhere",astray)
	check(slip<0.02,title+": feet do not slide, in metres",snappedf(slip,0.0001))
	check(gliding.is_empty(),title+": and nobody glides standing still",gliding)
	check(rude==0,title+": nobody falls next to a vehicle",acts)
	if title!="se" and title!="republica":
		check(into+out>0,title+": people go into shops and come out",[into,out])
	check(clips.has("text") and clips.has("carry"),title+": what they do",clips)

# Measure the actual walkers against the centreline, independently of their routes.
func lateral(w: Streets.Way,p: Vector2) -> float:
	var nearest := INF
	var side := 0.0
	for i in w.points.size()-1:
		var a := w.points[i]
		var b := w.points[i+1]
		var delta := p-Geometry2D.get_closest_point_to_segment(p,a,b)
		if delta.length_squared()<nearest:
			nearest = delta.length_squared()
			side = (b-a).normalized().cross(delta)
	return side
