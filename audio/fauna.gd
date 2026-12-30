extends RefCounted
# People, dogs, cats, birds and trees. Nobody is ever hit in this game, so there
# is no sound of impact or pain here: only surprise, complaint and escape.
const Sound = preload("sound.gd")
const Agent = preload("../world/crowd/agent.gd")
const Mode = Agent.Mode
const Kind = Agent.Kind
const Body = preload("../world/traffic_body.gd")
const VOICES := {"director":"mulher","cook":"mulher","student":"mulher","runner":"mulher","grandma":"idosa","grandpa":"idoso","boy":"crianca","girl":"crianca"}
const CRIES := ["ei","opa","oh","ah"]
const JOBS := ["hail","order","hungry","thanks","parcel","expecting","ride_rush","ride_late","ride_happy","ride_unhappy"]
var speech: Sound.Voice
var started := -1
var phrase := ""
const FLEEING := [Mode.DODGE,Mode.RUN,Mode.FLY]
const SONGS := ["bicho/bem_te_vi","bicho/sabia","bicho/pardal"]
var hub: Node
var crowd: Node
var traffic: Node
var car: CharacterBody3D
var modes := PackedInt32Array()
var trees: Array = []
var leaves: Sound.Line
var leaves_rain: Sound.Line
var beat := 0
var clock := 0.0
var calm := {}
# Set by the weather, 0 to 1.
var wind := 0.15
var rain := 0.0
var presence := 1.0
var random := RandomNumberGenerator.new()

func _init(sound: Node,people: Node,streets: Node,driver: CharacterBody3D) -> void:
	hub = sound
	crowd = people
	traffic = streets
	car = driver
	leaves = hub.line("natureza/copa_vento")
	leaves.rise = 0.8
	leaves.fall = 0.8
	leaves_rain = hub.line("natureza/copa_chuva")
	leaves_rain.rise = 0.8
	leaves_rain.fall = 0.8
	for prop in traffic.props:
		if prop.kind==Body.Kind.TREE:
			trees.append(prop)
	reset()

func reset() -> void:
	silence()
	modes.resize(crowd.agents.size())
	for i in modes.size():
		modes[i] = crowd.agents[i].mode
	calm.clear()

func leave() -> void:
	hub.drop(leaves)
	hub.drop(leaves_rain)

func spot(a: Agent) -> Vector3:
	return Vector3(a.place.x,crowd.walks.height(a.place)+a.lift+a.height*0.8,a.place.y)

# The same animal or person is not heard again right away.
func ready_to(a: Agent,rest: float) -> bool:
	if calm.get(a.id,-99.0)>clock-rest:
		return false
	calm[a.id] = clock
	return true

func step(dt: float) -> void:
	beat += 1
	clock += dt
	if not crowd.visible:
		leaves.set_level(0)
		leaves_rain.set_level(0)
		return
	changes()
	if beat%15==0:
		idle(dt*15)
	if beat%10==5:
		foliage(dt*10)

# Who has just changed what they were doing.
func changes() -> void:
	var at := Vector2(car.position.x,car.position.z)
	var takeoffs := 0
	var birds := Vector3.ZERO
	var agents: Array = crowd.agents
	# Everyone twice in six steps would be wasteful; danger is always listed.
	for a: Agent in crowd.alert:
		var now := a.mode
		var old := modes[a.id]
		if now==old:
			continue
		modes[a.id] = now
		if a.kind==Kind.BIRD:
			if now==Mode.FLY and old!=Mode.LAND:
				takeoffs += 1
				birds += spot(a)
			continue
		if not now in FLEEING or old in FLEEING or a.place.distance_to(at)>32:
			continue
		match a.kind:
			Kind.DOG:
				if ready_to(a,1.5):
					hub.at("bicho/cao_%s_%s" % [size_of(a),"susto" if car.speed>9 else "alerta"],spot(a))
					hub.at("bicho/patas_cao",spot(a))
			Kind.CAT:
				if ready_to(a,1.5):
					hub.at("bicho/gato_susto" if car.speed>6 else "bicho/miado_alerta",spot(a))
					hub.at("bicho/patas_gato",spot(a))
			_:
				if a.kind!=Kind.SEAT and ready_to(a,0.8):
					hub.at("cidade/passos_correndo",spot(a),4)
				if not speaking() and random.randf()<0.3 and ready_to(a,-1):
					hub.at("gente/susto",spot(a))
	if beat%30==0:
		for i in agents.size():
			modes[i] = agents[i].mode
	if takeoffs>=3:
		hub.at("bicho/revoada",birds/takeoffs)
	elif takeoffs>0:
		hub.at("bicho/asas",birds/takeoffs)

static func size_of(a: Agent) -> String:
	return "pequeno" if a.name=="pup" else "grande"

static func voice_of(a: Agent) -> String:
	return VOICES.get(a.name,"homem")

# The line ID matches the same array position in every subtitle language.
# The leading l keeps Catalog.title from treating it as a random take.
static func speech_key(a: Agent,group: String,index: int) -> String:
	return "gente/fala_%s%s_%s_l%02d" % ["job_" if group in JOBS else "",voice_of(a),group,index]

# The mixer may already have reassigned our emitter to a different sound.
func speaking() -> bool:
	return speech!=null and speech.born==started and speech.sound==phrase and speech.busy()

func silence() -> void:
	if speaking():
		speech.player.stop()
	speech = null

# `from` is where the voice is when the speaker rides in the car.
func speak(a: Agent,group: String,index: int,from := Vector3.INF) -> float:
	if speaking() or a.kind not in [Kind.PERSON,Kind.SEAT]:
		return 0.0
	phrase = speech_key(a,group,index)
	if not hub.has(phrase):
		phrase = "gente/%s_%s" % [voice_of(a),hub.one_of(CRIES)]
	speech = hub.at(phrase,spot(a) if from==Vector3.INF else from,1)
	if not speech:
		return 0.0
	started = speech.born
	return speech.player.stream.get_length()/speech.player.pitch_scale

# Small life near a car that is slow or stopped.
func idle(dt: float) -> void:
	var ear: Vector3 = hub.listener()
	var at := Vector2(ear.x,ear.z)
	var steps := 0
	var company := []
	# Only the squares of the crowd within earshot.
	var reach: float = 30/crowd.CELL
	for x in range(floori(at.x/crowd.CELL-reach),floori(at.x/crowd.CELL+reach)+1):
		for y in range(floori(at.y/crowd.CELL-reach),floori(at.y/crowd.CELL+reach)+1):
			company.append_array(crowd.grid.get(Vector2i(x,y),[]))
	var first: int = random.randi()%maxi(1,company.size())
	for k in company.size():
		var a: Agent = company[(first+k)%company.size()]
		var d := a.place.distance_squared_to(at)
		if d>900:
			continue
		match a.kind:
			Kind.DOG:
				var near := a.place.distance_to(Vector2(car.position.x,car.position.z))
				if near<6 and car.speed<3 and random.randf()<0.25*dt and ready_to(a,6):
					hub.at("bicho/rosnado",spot(a))
				elif near<16 and car.speed>5 and random.randf()<0.5*dt and ready_to(a,5):
					hub.at("bicho/cao_%s_alerta" % size_of(a),spot(a))
				elif random.randf()<0.045*dt and ready_to(a,8):
					hub.at("bicho/cao_"+size_of(a),spot(a))
			Kind.CAT:
				if d<400 and random.randf()<0.05*dt and ready_to(a,10):
					hub.at("bicho/miado",spot(a))
			Kind.BIRD:
				if d<300 and a.lift<0.1 and random.randf()<0.03*dt and ready_to(a,4):
					hub.at("bicho/pombo",spot(a))
			_:
				if d<110 and steps<2 and a.mode in [Mode.WALK,Mode.GO,Mode.CROSS] and a.kind==Kind.PERSON and ready_to(a,2.3):
					steps += 1
					hub.at("cidade/passos_andando",spot(a))

func foliage(dt: float) -> void:
	var ear: Vector3 = hub.listener()
	var green := 0.0
	for tree in trees:
		if tree.loose:
			continue
		var d: float = tree.position.distance_to(ear)
		if d<18:
			green += 1-d/18
		if d<45 and random.randf()<0.013*dt*(1-rain):
			hub.at(hub.one_of(SONGS),tree.position+Vector3.UP*2)
		if d<16 and random.randf()<0.10*wind*wind*dt:
			hub.at("natureza/galho",tree.position+Vector3.UP)
		if d<16 and random.randf()<0.12*wind*dt:
			hub.at("natureza/folhas_caindo",tree.position)
	green = clampf(green*0.6,0,1)
	leaves.set_level(green*(0.25+0.75*wind)*presence,0.9+wind*0.25)
	leaves_rain.set_level(green*rain*presence)

# Horns, crashes, explosions and thunder: the birds in the trees within earshot leave.
# The flocks on the ground are part of the match, and the crowd sends them up itself.
func startled(at: Vector3,strength: float) -> void:
	if not crowd.visible:
		return
	for flock: Array in crowd.flocks:
		if flock[0].home.distance_to(Vector2(at.x,at.z))<6+26*strength:
			return
	if strength>0.6 and ready_to_group("trees",3.0):
		for tree in trees:
			if tree.position.distance_to(at)<9+14*strength:
				hub.at("bicho/revoada",tree.position+Vector3.UP*2,-3)
				return

func ready_to_group(name: String,rest: float) -> bool:
	if calm.get(name,-99.0)>clock-rest:
		return false
	calm[name] = clock
	return true
