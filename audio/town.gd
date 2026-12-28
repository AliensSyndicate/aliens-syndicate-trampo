extends RefCounted
# The city around the car. Every region is a recipe: which beds play, how loud,
# and how often each single sound happens per minute. Between two regions the
# recipes mix by distance, so nothing starts or stops at a border.
const Sound = preload("sound.gd")
const Ground = preload("ground.gd")
const Plan = preload("../world/city_plan.gd")
const BEDS := ["fundo_longe","transito","avenida","multidao","calcada","comercio","restaurantes","vale","terminal"]
# How far beyond its own block a region is still heard, in metres.
const BORDER := 130.0
# Everywhere else, and underneath every region.
const COMMON := {
	beds={"fundo_longe":0.8,"transito":0.55,"calcada":0.5},
	often={"cidade/passa_carro":5,"cidade/passa_moto":4,"cidade/buzina_longe":5,"cidade/onibus_acelera":1.2,"cidade/onibus_freia":1.2,"cidade/passa_caminhao":1,
		"cidade/passos_andando":5,"cidade/conversa":3,"bicho/cao_longe":1.2,"cidade/bicicleta":0.8,"cidade/mala":0.5,"cidade/martelo":0.5,"cidade/porta_metalica":0.4,
		"sirene":0.35,"buzina_perto":1.5}}
const REGIONS := {
	"25 de Março":{at=["Rua 25 de Março","Ladeira Porto Geral"],
		beds={"comercio":1.0,"multidao":0.8,"fundo_longe":0.5,"transito":0.3},
		often={"cidade/camelo":11,"cidade/carrinho":7,"cidade/conversa":9,"cidade/passos_andando":14,"cidade/porta_metalica":1.6,"cidade/buzina_longe":4,"cidade/mala":2,"cidade/passa_moto":2,"cidade/passos_correndo":1.5}},
	"Mercado Municipal":{at=["Mercado Municipal"],
		beds={"comercio":0.75,"restaurantes":0.5,"multidao":0.4,"fundo_longe":0.6,"transito":0.45},
		often={"cidade/carrinho":9,"cidade/camelo":5,"cidade/passa_caminhao":4,"cidade/conversa":9,"cidade/porta_metalica":2,"motor/freio_ar":1.5,"cidade/passos_andando":8,"bicho/pombo":4}},
	"Avenida Paulista":{at=["Avenida Paulista","Conjunto Nacional","MASP"],
		beds={"avenida":1.0,"multidao":0.55,"fundo_longe":0.7,"calcada":0.4},
		often={"cidade/onibus_acelera":5,"cidade/onibus_freia":5,"cidade/passa_carro":9,"cidade/passa_moto":8,"cidade/buzina_longe":8,"cidade/passos_andando":10,"cidade/bicicleta":4,"sirene":1.1,"cidade/britadeira":0.7,"buzina_perto":3,"cidade/conversa":5,"cidade/mala":1}},
	"Sé":{at=["Praça da Sé","Catedral da Sé"],
		beds={"multidao":1.0,"calcada":0.4,"fundo_longe":0.6,"transito":0.25},
		often={"cidade/conversa":10,"cidade/sino":1.3,"bicho/pombo":8,"bicho/asas":3,"bicho/revoada":0.8,"bicho/pardal":4,"cidade/passos_andando":12,"cidade/camelo":2.5,"cidade/passos_correndo":1}},
	"República":{at=["República","Praça da República"],
		beds={"transito":0.8,"multidao":0.6,"comercio":0.35,"fundo_longe":0.6},
		often={"cidade/passa_carro":6,"cidade/onibus_freia":3,"cidade/passos_andando":10,"cidade/conversa":6,"cidade/camelo":2.5,"cidade/buzina_longe":6,"bicho/pombo":2,"bicho/bem_te_vi":1.5,"cidade/porta_metalica":0.8,"sirene":0.5}},
	"Anhangabaú":{at=["Vale do Anhangabaú"],
		beds={"vale":1.0,"fundo_longe":0.9,"calcada":0.25},
		often={"cidade/buzina_longe":6,"cidade/passos_andando":4,"bicho/pombo":3,"bicho/asas":1.5,"sirene":0.8,"cidade/bicicleta":2,"cidade/passos_correndo":1.5,"cidade/passa_caminhao":2}},
	"Liberdade":{at=["Liberdade","Praça da Liberdade","Rua Galvão Bueno"],
		beds={"restaurantes":0.9,"comercio":0.5,"calcada":0.7,"fundo_longe":0.5,"transito":0.3},
		often={"cidade/conversa":9,"cidade/passos_andando":11,"cidade/carrinho":3,"cidade/camelo":2,"cidade/bicicleta":2,"bicho/pardal":2,"cidade/porta_metalica":1}},
	"Bixiga":{at=["Bixiga","Praça Dom Orione","Rua Treze de Maio","Escadaria do Bixiga"],
		beds={"restaurantes":0.8,"calcada":0.8,"fundo_longe":0.45},
		often={"cidade/conversa":8,"bicho/cao_longe":4,"bicho/sabia":3,"bicho/bem_te_vi":2,"cidade/passos_andando":5,"cidade/passa_moto":3,"cidade/martelo":1.2,"cidade/serra":0.6,"cidade/porta_metalica":0.6}},
	"Terminais":{at=["Terminal Parque Dom Pedro II","Terminal Bandeira"],
		beds={"terminal":1.0,"multidao":0.6,"fundo_longe":0.5},
		often={"cidade/onibus_acelera":8,"cidade/onibus_freia":9,"cidade/porta_onibus":8,"motor/freio_ar":6,"cidade/passos_correndo":4,"cidade/passos_andando":10,"cidade/mala":4,"cidade/conversa":6}},
}
# Around the entrances of the metro, on top of the region.
const METRO := {"cidade/metro_trem":2.4,"cidade/metro_aviso":1.3,"cidade/catraca":7,"cidade/passos_correndo":3,"cidade/passos_andando":8,"cidade/mala":2}
const WORKS := {"cidade/britadeira":7,"cidade/martelo":5,"cidade/serra":3.5}
# Building plant heard only when close: [bed, distance].
const PLANT := {"cidade/ventilacao":22.0,"cidade/zumbido":11.0}
var hub: Node
var beds := {}
var hums := {}
var zones := {}
var stations: Array = []
var sites: Array = []
# Share of each region right now. "" is the common city.
var shares := {"":1.0}
var clock := 0.0
var beat := 0.0
var address := Vector2.ZERO
# From the acoustics: 1 deep inside a tunnel.
var covered := 0.0
var high := 0.0
var sirens: Array = []
var random := RandomNumberGenerator.new()

# A vehicle in a hurry, some streets away.
class Siren:
	var line: Sound.Line
	var node := Node3D.new()
	var speed: Vector3
	var left: float
	var span: float

func _init(sound: Node) -> void:
	hub = sound
	for name: String in BEDS:
		var l: Sound.Line = hub.line("cidade/"+name)
		l.rise = 1.4
		l.fall = 1.6
		beds[name] = l
	var tunnel: Sound.Line = hub.line("cidade/tunel")
	tunnel.player.bus = &"Street"
	tunnel.rise = 0.7
	tunnel.fall = 0.9
	beds["tunel"] = tunnel
	for name: String in PLANT:
		var l: Sound.Line = hub.line(name)
		l.gain -= 6
		l.rise = 0.6
		l.fall = 0.6
		hums[name] = l
	survey()

# Addresses of the plan. A name the map drops simply stops counting.
func survey() -> void:
	# Now, while the match loads, and not under the first wheel.
	Ground.survey()
	var areas := {}
	for place: Array in Ground.table(Plan,"PLACES",[]):
		var span := Vector2(place[4],place[5])
		areas[place[0]] = Rect2(Vector2(place[2],place[3])-span/2,span)
		if place[1]=="metro":
			stations.append(Vector2(place[2],place[3]))
	var districts: Dictionary = Ground.table(Plan,"DISTRICTS",{})
	for title: String in districts:
		if not areas.has(title):
			areas[title] = Rect2(districts[title]-Vector2.ONE*45,Vector2.ONE*90)
	for region: String in REGIONS:
		zones[region] = []
		for title: String in REGIONS[region].at:
			if areas.has(title):
				zones[region].append(areas[title])
	# Road works at three busy corners.
	for title in ["Praça da Bandeira","Largo São Francisco","Praça Roosevelt"]:
		if areas.has(title):
			sites.append(areas[title].get_center())

static func gap(area: Rect2,p: Vector2) -> float:
	return Vector2(maxf(0,maxf(area.position.x-p.x,p.x-area.end.x)),maxf(0,maxf(area.position.y-p.y,p.y-area.end.y))).length()

func locate(p: Vector3) -> void:
	address = Vector2(p.x,p.z)
	var total := 0.0
	var found := {}
	for region: String in zones:
		var near := INF
		for area: Rect2 in zones[region]:
			near = minf(near,gap(area,address))
		var share := smoothstep(BORDER,0,near)
		if share>0:
			found[region] = share
			total += share
	var scale := 1/maxf(1,total)
	shares = {"":clampf(1-total,0,1)}
	for region: String in found:
		shares[region] = found[region]*scale

func bed_level(name: String) -> float:
	var sum: float = COMMON.beds.get(name,0.0)*(0.3+0.7*shares[""])
	for region: String in shares:
		if region!="":
			sum += REGIONS[region].beds.get(name,0.0)*shares[region]
	return minf(1,sum)

func rate(sound: String) -> float:
	var sum: float = COMMON.often.get(sound,0.0)*(0.35+0.65*shares[""])
	for region: String in shares:
		if region!="":
			sum += REGIONS[region].often.get(sound,0.0)*shares[region]
	return sum

func step(dt: float,p: Vector3) -> void:
	clock += dt
	beat -= dt
	if beat<=0:
		beat = 0.25
		locate(p)
		mix(p)
		happen(0.25,p)
	for i in range(sirens.size()-1,-1,-1):
		drive_siren(sirens[i],dt)
		if sirens[i].left<=0:
			hub.drop(sirens[i].line)
			sirens[i].node.queue_free()
			sirens.remove_at(i)

func mix(p: Vector3) -> void:
	for name: String in BEDS:
		# From far above only the wide hum of the city is left.
		var above := 1.0 if name=="fundo_longe" else 1-high*0.85
		beds[name].set_level(bed_level(name)*above*(1-covered*0.6))
	beds.tunel.set_level(covered)
	# Air conditioning and transformers, on spots that repeat along the fronts.
	var spot := Vector2(wrapf(p.x,-37,37),wrapf(p.z,-31,31)).length()
	var other := Vector2(wrapf(p.x+20,-53,53),wrapf(p.z+11,-47,47)).length()
	hums["cidade/ventilacao"].set_level(smoothstep(PLANT["cidade/ventilacao"],3,spot)*(1-high)*(1-covered))
	hums["cidade/zumbido"].set_level(smoothstep(PLANT["cidade/zumbido"],2,other)*(1-high)*(1-covered))

func happen(dt: float,p: Vector3) -> void:
	var sounds := {}
	for sound: String in COMMON.often:
		sounds[sound] = true
	for region: String in shares:
		if region!="":
			for sound: String in REGIONS[region].often:
				sounds[sound] = true
	for sound: String in sounds:
		chance(sound,rate(sound),dt,p)
	for station: Vector2 in stations:
		var d := station.distance_to(address)
		if d<55:
			for sound: String in METRO:
				chance(sound,METRO[sound]*(1-d/55),dt,p,Vector3(station.x,p.y+1.2,station.y))
	for site: Vector2 in sites:
		var d := site.distance_to(address)
		if d<150:
			for sound: String in WORKS:
				chance(sound,WORKS[sound],dt,p,Vector3(site.x,p.y+1.2,site.y))

func chance(sound: String,per_minute: float,dt: float,p: Vector3,place := Vector3.INF) -> void:
	if random.randf()>per_minute*dt/60*(1-high)*(1-covered*0.8):
		return
	if sound=="sirene":
		call_siren(p,hub.one_of(["policia","ambulancia","bombeiro"]))
		return
	if sound=="buzina_perto":
		sound = "buzina/%s_%s" % [hub.one_of(["hatch","sedan","perua","van","moto","onibus"]),hub.one_of(["curta","media"])]
	if not hub.has(sound):
		return
	if place==Vector3.INF:
		place = around(sound,p)
	hub.at(sound,place)

# On foot things happen close by; engines are a block away.
func around(sound: String,p: Vector3) -> Vector3:
	var near := Vector2(14,38)
	if sound.begins_with("cidade/passos") or sound.begins_with("cidade/mala"):
		near = Vector2(3.5,10)
	elif sound.begins_with("cidade/conversa") or sound.begins_with("bicho/pombo"):
		near = Vector2(5,18)
	elif sound.begins_with("cidade/buzina_longe") or sound.begins_with("bicho/cao_longe") or sound=="cidade/sino":
		near = Vector2(50,130)
	elif sound.begins_with("cidade/passa") or sound.begins_with("cidade/onibus") or sound.begins_with("buzina"):
		near = Vector2(22,60)
	return p+Vector3.FORWARD.rotated(Vector3.UP,random.randf()*TAU)*random.randf_range(near.x,near.y)+Vector3.UP*1.2

func call_siren(p: Vector3,kind: String) -> void:
	if sirens.size()>=2:
		return
	var s := Siren.new()
	hub.world.add_child(s.node)
	var way := random.randf()*TAU
	var heading := Vector3.FORWARD.rotated(Vector3.UP,way)
	s.span = random.randf_range(14,22)
	s.left = s.span
	s.speed = heading*random.randf_range(13,19)
	s.node.position = p-s.speed*s.span/2+heading.cross(Vector3.UP)*random.randf_range(45,110)*(1 if random.randf()<0.5 else -1)
	s.line = hub.line("emergencia/sirene_"+kind,s.node)
	s.line.rise = 1.2
	s.line.fall = 1.5
	sirens.append(s)

func drive_siren(s: Siren,dt: float) -> void:
	s.left -= dt
	s.node.position += s.speed*dt
	s.line.set_level(clampf(minf(s.left,s.span-s.left)/2.5,0,1)*(1-covered*0.7))

func reset() -> void:
	beat = 0

func leave() -> void:
	for name: String in beds:
		hub.drop(beds[name])
	for name: String in hums:
		hub.drop(hums[name])
	for s: Siren in sirens:
		hub.drop(s.line)
		s.node.queue_free()
	sirens.clear()
