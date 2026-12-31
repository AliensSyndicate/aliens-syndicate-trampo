extends Node3D
# The passengers of the Luz: the people of the streets, on the platforms, the benches
# and the footbridge. Only seen: no car gets there, so nobody has anything to dodge.
const Cast = preload("../crowd/cast.gd")
const Agent = preload("../crowd/agent.gd")
const Soil = preload("../soil.gd")

const WHO := ["director","clerk","student","skater","tourist","runner","musician","courier","cook","uncle","grandma","grandpa"]
# Height of the platforms and of the footbridge above the floor of the station.
var deck: float
var bridge: float
var cast := Cast.new()
var agents: Array[Agent] = []
# Those who stroll: [agent, from, to, height, on the way back].
var strolls := []
var random := RandomNumberGenerator.new()
var names := {}
var types: Array

func _init(platform: float,footbridge: float) -> void:
	deck = platform
	bridge = footbridge
	random.seed = 1901

func _ready() -> void:
	types = Cast.library()
	for i in types.size():
		names[types[i].name] = i
	# Waiting by the edge of a platform, looking at the line: [z, which way the line is].
	for edge: Array in [[-566.1,-1.0],[-572.6,1.0],[-577.9,-1.0],[-584.6,1.0],[-589.9,-1.0],[-596.6,1.0]]:
		var x := -676.0+random.randf()*6.0
		while x<-590.0:
			var at := Vector2(x,edge[0]+random.randf_range(-0.25,0.25))
			stand(at,(0.0 if edge[1]>0 else PI)+random.randf_range(-0.5,0.5),["idle","wait","phone","text"])
			# Some came together.
			if random.randf()<0.3:
				var a := stand(at+Vector2(1.0,0),-PI/2,["talk"])
				agents[-2].yaw = PI/2
				agents[-2].play("talk")
				a.play("talk")
			x += random.randf_range(7.0,13.0)
	# Strolling along each platform, clear of the lamps and benches in the middle.
	for z: float in [-563.0,-564.6,-573.8,-576.7,-585.8,-588.7,-598.2]:
		for i in 4:
			var a := one()
			var x0 := -677.0+random.randf()*8.0
			var x1 := -590.0-random.randf()*8.0
			walker(a,Vector2(x0,z),Vector2(x1,z),deck,random.randf())
	# Across the footbridge.
	for i in 7:
		walker(one(),Vector2(-658.0+random.randf()*2.0,-600.0),Vector2(-658.0+random.randf()*2.0,-562.5),bridge,i/7.0)
	# On the benches, which begin 4 m after their lamp: see station.gd.
	for z: float in [-575.25,-587.25]:
		var x := -681.4+7.0+5.2
		while x<-589.0:
			if random.randf()<0.7:
				var a := one(true)
				a.settle(Vector2(x+random.randf_range(-0.7,0.7),z),PI,Agent.Mode.STAND)
				a.lift = deck-Soil.plane(a.place.x,a.place.y).x
				a.play("sit")
				# Already seated, not on the way from standing.
				a.began = Agent.now-1
			x += 12.0
	add_child(cast)
	for a in agents:
		a.tag = a.look+a.height*0.1
	cast.setup(agents)

func one(sits := false) -> Agent:
	var title: String = WHO[random.randi()%WHO.size()]
	while sits and not types[names[title]].clips.has("sit"):
		title = WHO[random.randi()%WHO.size()]
	var a := Agent.new()
	a.id = agents.size()
	a.name = title
	a.type = names[title]
	var data: Dictionary = types[a.type]
	a.clips = data.clips
	a.height = data.height
	a.look = Cast.dressed(title,data.look,data.look+random.randi()%int(data.looks),a.id+100000)
	a.pace = a.clips.walk[4]/(a.clips.walk[1]/a.clips.walk[2])*random.randf_range(0.9,1.1)
	agents.append(a)
	return a

func stand(at: Vector2,facing: float,doing: Array) -> Agent:
	var a := one()
	a.settle(at,facing,Agent.Mode.STAND)
	a.lift = deck-Soil.plane(at.x,at.y).x
	var can := doing.filter(func(c): return a.clips.has(c))
	a.play(can[random.randi()%can.size()] if can else "idle")
	a.frame = random.randf()*a.frames
	return a

func walker(a: Agent,from: Vector2,to: Vector2,high: float,done: float) -> void:
	a.settle(from.lerp(to,done),0.0,Agent.Mode.WALK)
	a.face(to-from,TAU)
	a.frame = random.randf()*a.frames
	a.lift = high-Soil.plane(a.place.x,a.place.y).x
	strolls.append([a,from,to,high,false])

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	# Far from the station nobody is moved.
	if not cam or Vector2(cam.global_position.x+633,cam.global_position.z+575).length()>Cast.RANGE+60:
		cast.visible = false
		return
	cast.visible = true
	for s: Array in strolls:
		var a: Agent = s[0]
		var goal: Vector2 = s[1] if s[4] else s[2]
		# Keeping to the right of those who come the other way.
		goal.y += -0.35 if s[4] else 0.35
		var old := a.place
		a.place = a.place.move_toward(goal,a.pace*delta)
		a.frame += old.distance_to(a.place)/a.stride*a.frames
		a.face(goal-old,delta*6.0)
		a.lift = s[3]-Soil.plane(a.place.x,a.place.y).x
		if a.place==goal:
			s[4] = not s[4]
	cast.draw(cam)
