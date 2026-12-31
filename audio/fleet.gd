extends RefCounted
# Traffic, crashes, vehicles that roll over and street furniture that breaks.
# A crash is never a finished recording: each blow, turn in the air, slide and
# last shudder is started by what the physics did in that very step.
const Sound = preload("sound.gd")
const Motor = preload("motor.gd")
const Body = preload("../world/traffic_body.gd")
const Kind = Body.Kind
const ENGINES := 7
const RANGE := 48.0
const SCRAPES := 3
const HONKS := ["curta","media","longa"]
const TARGET := {Kind.BIKE:"moto",Kind.CAR:"carro",Kind.VAN:"van",Kind.TRUCK:"caminhao",Kind.BUS:"onibus",Kind.TOW:"caminhao"}
# With air brakes, and heard from farther away.
const HEAVY := [Kind.TRUCK,Kind.BUS,Kind.TOW]
const OBJECT := {Kind.CONE:"cone",Kind.BARRICADE:"cavalete",Kind.POLE:"poste",Kind.TREE:"arvore",Kind.CART:"carrinho",Kind.SIGNAL:"semaforo",
	Kind.BIN:"lixeira",Kind.CRATES:"caixa",Kind.BENCH:"banco",Kind.SIGN:"placa",Kind.VASE:"vaso",Kind.BOOTH:"placa",Kind.STALL:"carrinho",Kind.BAGS:"cone"}
# What each part of an object is made of, from the ground up.
const PARTS := {Kind.BARRICADE:["madeira","madeira","plastico"],Kind.POLE:["metal","metal","vidro"],Kind.TREE:["madeira","folhas","folhas"],
	Kind.CART:["metal","metal","plastico"],Kind.SIGNAL:["metal","metal","vidro"],Kind.CONE:["plastico"],
	Kind.BIN:["metal"],Kind.CRATES:["madeira","madeira","madeira","madeira"],Kind.BENCH:["pedra","pedra","madeira"],Kind.SIGN:["metal","metal"],
	Kind.VASE:["pedra","pedra","folhas"],Kind.BOOTH:["metal","plastico"],Kind.STALL:["metal","plastico","plastico"],
	Kind.BAGS:["plastico","plastico","plastico","plastico","plastico"]}
# Objects of the design that the street does not have yet, ready to be called.
const MATTER := {"arvore":"madeira","poste":"metal","cone":"plastico","grade":"metal","lixeira":"metal","carrinho":"metal","banco":"madeira","placa":"metal",
	"caixa":"madeira","cavalete":"madeira","calcada":"pedra","vidro":"vidro","vaso":"pedra","semaforo":"metal"}
const GRAVITY := Vector3.DOWN*9.8

class Ride:
	var npc: Body
	var motor: Motor
	var pace := 0.0

# One wrecked vehicle, followed from the blow until it lies still.
class Wreck:
	var npc: Body
	var speed := Vector3.ZERO
	var rested := 0.0
	var air := 0.0
	var turned := 0.0
	var rolled := false
	var moving := 0.0
	var quiet := 0.0
	var done := false
	var blows := 0
	var scraping := 0.0
	var up := 1.0
	# Which side is on the ground.
	var face := ""

# One broken object and its pieces.
class Ruin:
	var npc: Body
	var speeds: Array[Vector3] = []
	var rested := 0.0
	var count := 0
	var fell := false
	var age := 0.0

signal noise(at: Vector3,strength: float)
var hub: Node
var traffic: Node
var car: CharacterBody3D
var engines: Array[Ride] = []
var motors := {}
var wrecks := {}
var ruins := {}
var scrapes: Array = []
var beat := 0
var patience := {}
var paces := {}
var horn_rest := 0.0
var near_miss := 0.0
var later: Array = []
var presence := 1.0

func _init(sound: Node,streets: Node,driver: CharacterBody3D) -> void:
	hub = sound
	traffic = streets
	car = driver
	traffic.struck.connect(struck)
	traffic.broke.connect(broke)
	for i in SCRAPES:
		var metal: Sound.Line = hub.line("capota/arrasto_metal",car)
		var slide: Sound.Line = hub.line("capota/deslize",car)
		for l in [metal,slide]:
			l.follow = null
			l.rise = 0.04
			l.fall = 0.14
		scrapes.append([metal,slide])

func reset() -> void:
	wrecks.clear()
	ruins.clear()
	later.clear()
	patience.clear()
	paces.clear()
	for pair: Array in scrapes:
		pair[0].jump(0)
		pair[1].jump(0)

func leave() -> void:
	for e in engines:
		hub.drop(e.motor.line)
	for pair: Array in scrapes:
		hub.drop(pair[0])
		hub.drop(pair[1])

static func voice_of(npc: Body) -> String:
	match npc.kind:
		Kind.BIKE: return "moto"
		Kind.VAN: return "van"
		Kind.TRUCK, Kind.TOW: return "caminhao"
		Kind.BUS: return "onibus"
	return ["sedan","hatch","perua"][npc.get_index()%3]

func step(dt: float) -> void:
	beat += 1
	horn_rest = maxf(0,horn_rest-dt)
	near_miss = maxf(0,near_miss-dt)
	for i in range(later.size()-1,-1,-1):
		later[i][0] -= dt
		if later[i][0]<=0:
			var it: Array = later[i]
			later.remove_at(i)
			hub.at(it[1],it[2],it[3],it[4])
	if beat%12==0:
		choose()
	drive(dt)
	if beat%6==0:
		tempers(dt*6)
	follow_wrecks(dt)
	follow_ruins(dt)

func after(time: float,sound: String,place: Vector3,gain := 0.0,pitch := 1.0) -> void:
	later.append([time,sound,place,gain,pitch])

# --- engines nearby ---------------------------------------------------------

# The closest vehicles get an engine. Whoever has one keeps it for a bit longer.
func choose() -> void:
	var ear: Vector3 = hub.listener()
	var near := []
	for npc: Body in traffic.flow.cars:
		if npc.position.distance_squared_to(ear)>RANGE*RANGE or npc.loose or npc.parked or not traffic.visible:
			continue
		var d := npc.position.distance_to(ear)
		near.append([d-(6.0 if motors.has(npc) else 0.0)-(5.0 if npc.kind in HEAVY else 0.0),npc])
	near.sort_custom(func(a,b): return a[0]<b[0])
	near.resize(mini(near.size(),ENGINES))
	var kept := {}
	for item: Array in near:
		kept[item[1]] = true
	for i in range(engines.size()-1,-1,-1):
		var e := engines[i]
		if not kept.has(e.npc):
			hub.drop(e.motor.line)
			motors.erase(e.npc)
			engines.remove_at(i)
	for npc: Body in kept:
		if motors.has(npc):
			continue
		var e := Ride.new()
		e.npc = npc
		e.motor = Motor.new(voice_of(npc),hub,npc)
		e.motor.line.rise = 0.35
		e.pace = npc.cruise
		engines.append(e)
		motors[npc] = e

func drive(dt: float) -> void:
	for e in engines:
		var npc := e.npc
		if npc.loose:
			# Stalled by the crash.
			e.motor.line.set_level(0)
			continue
		var pull: float = (npc.cruise-e.pace)/dt
		e.pace = lerpf(e.pace,npc.cruise,0.2)
		var throttle := clampf(0.35+pull*0.25,0,1) if npc.cruise>0.5 else 0.05
		e.motor.step(dt,npc.cruise,throttle)
		e.motor.sing(0.75*presence)
		if e.motor.shift=="up" and npc.kind in HEAVY:
			hub.at("motor/valvula_ar",npc.position,-4)

# Horns and air brakes: how drivers around react to being held up or cut off.
func tempers(dt: float) -> void:
	if not traffic.visible:
		return
	for npc: Body in traffic.flow.cars:
		var to := car.position-npc.position
		if npc.loose or npc.parked or to.length_squared()>3600:
			continue
		var d := to.length()
		var old: float = paces.get(npc,npc.cruise)
		paces[npc] = npc.cruise
		if npc.kind in HEAVY and old>0.5 and npc.cruise<=0.5:
			hub.at("motor/freio_ar",npc.position)
		var ahead := -to.dot(npc.basis.z)
		var side := absf(to.dot(npc.basis.x))
		var held: bool = npc.cruise<1.5 and ahead>0 and ahead<13 and side<2.4 and car.speed<4
		var wait: float = patience.get(npc,0.0)
		patience[npc] = wait+dt if held else move_toward(wait,0,dt)
		if held and wait>1.3 and horn_rest<=0:
			patience[npc] = -hub.random.randf_range(0.5,3)
			horn(npc,1 if hub.random.randf()<0.6 else 2)
		elif near_miss<=0 and horn_rest<=0 and car.speed>11 and d<4.6 and not held:
			# Shaved at speed.
			near_miss = 2.5
			horn(npc,2 if hub.random.randf()<0.5 else 1)
		elif car.speed<2 and npc.cruise>3 and d<5.5 and wait>=0 and horn_rest<=0:
			# Had to go around a car left in the middle of the lane. Not
			# everybody minds, and nobody complains twice.
			patience[npc] = -6
			if hub.random.randf()<0.4 and same_way(npc,to):
				horn(npc,0 if hub.random.randf()<0.5 else 1)
		elif npc.kind==Kind.BIKE and npc.cruise>7 and d<30 and hub.random.randf()<0.012:
			horn(npc,0)

# The car stands on the same side of the road, heading or not the same way.
func same_way(npc: Body,to: Vector3) -> bool:
	return absf(to.dot(npc.basis.x))<4.2 and to.dot(npc.basis.z)<2.5

func horn(npc: Body,long: int) -> void:
	horn_rest = hub.random.randf_range(0.35,1.1)
	hub.at("buzina/%s_%s" % [voice_of(npc),HONKS[long]],npc.position,0,1.0,npc)
	noise.emit(npc.position,0.5)

# --- the first blow ---------------------------------------------------------

func struck(npc: Body,relative: Vector3,origin: Vector3) -> void:
	var closing := maxf(0,relative.dot(Body.flat(npc.position-origin)))
	var own := origin.distance_to(car.position)<3
	var place := origin.lerp(npc.position,0.5)
	if npc.lane<0:
		if not wreck_only(npc):
			hit_object(OBJECT[npc.kind],place,closing)
		noise.emit(place,clampf(closing/22,0.15,1))
		return
	crunch(TARGET[npc.kind],npc.mass,npc.position,place,closing,own)
	var w := Wreck.new()
	w.npc = npc
	w.speed = INF*Vector3.ONE
	w.rested = 0.12
	wrecks[npc] = w

func crunch(what: String,mass: float,at: Vector3,place: Vector3,closing: float,own: bool) -> void:
	var step := 0 if closing<5.5 else (1 if closing<13 else 2)
	# Light things ring higher, heavy ones lower.
	var pitch := clampf(1.12-mass/30000-closing*0.004,0.86,1.12)
	hub.at("batida/%s_%d" % [what,step],place,clampf(closing*0.3-5,-5,3),pitch)
	if own and step>0:
		hub.at("batida/"+preload("driver.gd").side(car.to_local(at),car.size),place,-4 if step==1 else -1,pitch)
	elif step>1:
		hub.at("batida/lateral",place,-4,pitch)
	noise.emit(place,clampf(closing/18,0.2,1))

# Another player: it sounds like any other vehicle of that weight.
func clashed(other: Node3D,place: Vector3,closing: float) -> void:
	crunch("van" if other.mass>1600 else "carro",other.mass,other.position,place,closing,true)

func wreck_only(npc: Body) -> bool:
	return not OBJECT.has(npc.kind)

# --- rolling over -----------------------------------------------------------

func follow_wrecks(dt: float) -> void:
	for npc: Body in traffic.broken:
		if npc.lane>=0 and npc.loose and not wrecks.has(npc):
			var w := Wreck.new()
			w.npc = npc
			w.speed = npc.linear_velocity
			wrecks[npc] = w
	var loudest := []
	for npc: Body in wrecks.keys():
		if not npc.loose:
			# Back on its lane, far away and in silence.
			wrecks.erase(npc)
			continue
		var w: Wreck = wrecks[npc]
		watch(w,dt)
		if w.scraping>0:
			loudest.append(w)
	loudest.sort_custom(func(a,b): return a.scraping>b.scraping)
	for i in SCRAPES:
		var metal: Sound.Line = scrapes[i][0]
		var slide: Sound.Line = scrapes[i][1]
		if i<loudest.size():
			var w: Wreck = loudest[i]
			for l in [metal,slide]:
				l.follow = w.npc
			var on_body := clampf((0.85-w.up)*2.5,0,1)
			var pitch := clampf(1.15-w.npc.mass/12000,0.7,1.15)*(0.75+w.scraping*0.4)
			metal.set_level(w.scraping*on_body*presence,pitch)
			slide.set_level(w.scraping*(1-on_body*0.4)*presence,pitch)
		else:
			metal.set_level(0)
			slide.set_level(0)

func watch(w: Wreck,dt: float) -> void:
	var npc := w.npc
	var v := npc.linear_velocity
	w.rested = maxf(0,w.rested-dt)
	w.scraping = 0
	if npc.freeze:
		w.speed = v
		return
	if w.speed.x==INF:
		w.speed = v
		return
	var jolt := (v-w.speed-GRAVITY*dt).length()
	w.speed = v
	var spin := npc.angular_velocity
	var pace := v.length()
	var touching := npc.get_contact_count()>0
	w.up = npc.basis.y.y
	if w.up<0.35:
		w.rolled = true
	if touching:
		w.air = 0
		w.turned = 0
		if pace>1.6:
			w.scraping = clampf(pace/16,0.1,1)
	elif not npc.sleeping:
		# Off the ground: the air it moves, once at take-off and every half turn.
		var first := w.air==0
		w.air += dt
		var flip := absf(spin.dot(npc.basis.z))+absf(spin.dot(npc.basis.x))
		w.turned += flip*dt
		if (first or w.turned>PI) and w.air<3 and flip+pace*0.12>2.4:
			w.turned = 0
			hub.at("ar/giro",npc.position,clampf(flip*1.6-9,-9,1),clampf(1.2-npc.mass/9000,0.65,1.2)*clampf(0.8+flip*0.05,0.8,1.3),npc)
	# A new side reaching the ground is a blow even when it only tips over.
	var face := side_down(w.up)
	var tipped := touching and w.face!="" and face!=w.face and spin.length()>0.7
	if touching and w.rested<=0:
		if tipped:
			jolt = maxf(jolt,1.5+spin.length()*0.9)
		w.face = face
	if (jolt>1.7 or tipped) and w.rested<=0:
		w.rested = 0.22 if tipped else 0.09
		w.blows += 1
		blow(w,jolt)
	# Coming to rest.
	if pace>1.2:
		w.moving += dt
		w.quiet = 0
		w.done = false
	elif w.moving>0.6 and not w.done:
		w.quiet += dt
		if w.quiet>0.35:
			w.done = true
			w.moving = 0
			if w.rolled or w.up<0.8:
				hub.at("capota/final",npc.position,-5,clampf(1.12-npc.mass/14000,0.7,1.1))
			after(0.35,"capota/repouso",npc.position,-2 if w.rolled else -8,clampf(1.1-npc.mass/14000,0.7,1.1))

static func side_down(up: float) -> String:
	return "rodas" if up>0.6 else ("teto" if up< -0.45 else "lateral")

# What it fell on, or what fell on it.
func blow(w: Wreck,jolt: float) -> void:
	var npc := w.npc
	var gain := clampf(jolt*1.1-9,-10,3)
	var pitch := clampf(1.14-npc.mass/14000,0.72,1.12)
	var metal := false
	for other in npc.get_colliding_bodies():
		if other is RigidBody3D or other is CharacterBody3D:
			metal = true
	if npc.position.distance_to(car.position)<car.speed*0.1+npc.size.z/2+2.6 and jolt>1.5:
		metal = true
	if metal:
		# Vehicles that keep hitting each other: the chain of a pile-up.
		if jolt<5:
			hub.at("batida/contato",npc.position,gain+2,pitch)
		else:
			hub.at("batida/%s_%d" % [TARGET[npc.kind],1 if jolt<11 else 2],npc.position,gain-1,pitch)
	else:
		hub.at("capota/"+side_down(w.up),npc.position,gain,pitch)
	if jolt>6:
		noise.emit(npc.position,clampf(jolt/18,0.2,1))

# --- things that break ------------------------------------------------------

func hit_object(object: String,place: Vector3,closing: float) -> void:
	hub.at("quebra/%s_golpe" % object,place,clampf(closing*0.45-7,-9,2),clampf(1.06-closing*0.003,0.9,1.06))

# The intact model has just been swapped for its parts.
func broke(npc: Node) -> void:
	if not OBJECT.has(npc.kind):
		return
	var r := Ruin.new()
	r.npc = npc
	for piece: RigidBody3D in npc.fragments:
		r.speeds.append(piece.linear_velocity)
	ruins[npc] = r
	after(0.035,"quebra/%s_quebra" % OBJECT[npc.kind],npc.position,-1)
	if npc.kind==Kind.TREE:
		after(0.25,"natureza/folhas_caindo",npc.position,6)

# For objects of the design that have no body in the street yet: the same three
# moments, on a clock instead of on their pieces.
func destroy(object: String,place: Vector3,force := 12.0) -> void:
	hit_object(object,place,force)
	after(0.035,"quebra/%s_quebra" % object,place,clampf(force*0.3-5,-6,1))
	after(0.42,"quebra/%s_queda" % object,place,clampf(force*0.3-6,-8,0))
	after(0.7,"quebra/pedaco_"+MATTER.get(object,"metal"),place,-3)
	noise.emit(place,clampf(force/22,0.15,1))

func follow_ruins(dt: float) -> void:
	for npc: Body in traffic.broken:
		if npc.lane<0 and npc.loose and not ruins.has(npc):
			var fresh := Ruin.new()
			fresh.npc = npc
			fresh.speeds = [npc.linear_velocity]
			ruins[npc] = fresh
	for npc: Body in ruins.keys():
		if not npc.loose:
			ruins.erase(npc)
			continue
		var r: Ruin = ruins[npc]
		r.rested = maxf(0,r.rested-dt)
		r.age += dt
		var bodies: Array = npc.fragments if not npc.fragments.is_empty() else [npc]
		if r.speeds.size()!=bodies.size():
			r.speeds.resize(bodies.size())
			for i in bodies.size():
				r.speeds[i] = bodies[i].linear_velocity
			continue
		for i in bodies.size():
			var piece: RigidBody3D = bodies[i]
			if piece.sleeping or piece.freeze:
				continue
			var v := piece.linear_velocity
			var jolt := (v-r.speeds[i]-GRAVITY*dt).length()
			r.speeds[i] = v
			# Only blows worth hearing, few of them, and never two at once.
			if jolt<2.3 or r.rested>0 or r.age<0.08:
				continue
			r.count += 1
			if r.count>7:
				continue
			r.rested = 0.09
			var gain := clampf(jolt*1.2-10,-11,1)
			# The first good landing is the fall; light things land softly.
			if not r.fell and (jolt>4 or r.age>minf(0.3,npc.size.y*0.13) or npc.fragments.is_empty()):
				r.fell = true
				hub.at("quebra/%s_queda" % OBJECT[npc.kind],piece.position,gain+2)
			else:
				var stuff: Array = PARTS[npc.kind]
				hub.at("quebra/pedaco_"+stuff[mini(i,stuff.size()-1)],piece.position,gain)
		# Kicked again later on, it may be heard again.
		if r.count>7 and r.age>4:
			r.count = 4
			r.age = 1

# --- explosions, for the day the design has them ------------------------------

func explode(place: Vector3,size: String) -> void:
	var force: float = {"pequena":0.5,"media":0.8,"intensa":1.0}[size]
	hub.at("explosao/"+size,place)
	hub.at("explosao/onda",place,-10+force*10)
	after(0.12,"explosao/arremesso",place,-8+force*8)
	after(0.3,"explosao/estilhacos",place,-8+force*8)
	after(0.16,"explosao/eco",place,-10+force*10,1.15-force*0.3)
	noise.emit(place,2*force)
