extends RefCounted
# What lies under a wheel. The map does not say it, so it is worked out from the
# street network and the city plan. A scenery body may answer for itself with
# set_meta("piso",name) and then its word is final. Names are those of
# audio/banco/pneu/rolagem_*.
#
# The map is somebody else's work and changes often, so nothing here depends on
# a table being there: what is missing is simply not told apart.
const Plan = preload("../world/city_plan.gd")
const Walks = preload("../world/crowd/walks.gd")
const SOFT := ["terra","grama"]
# Old streets and squares paved with stone.
const STONE := ["Ladeira Porto Geral","Largo São Francisco","Pátio do Colégio","Largo Pátio do Colégio","Largo São Bento","Praça do Patriarca","Viaduto Santa Ifigênia",
	"Rua XV de Novembro","Rua Direita","Rua São Bento","Praça Antônio Prado","Praça Dom Orione","Praça Ramos de Azevedo"]
const EARTH := ["Mirante 9 de Julho","Praça da Bandeira"]
const SLAB := ["Vale do Anhangabaú","Praça da Sé","Praça Roosevelt","Terminal Parque Dom Pedro II","Terminal Bandeira"]
# Decks and malls of concrete that are streets.
const DECK := ["Viaduto do Chá","Parque Anhangabaú"]
# Side of the squares in which streets and parks are looked up, in metres.
const CELL := 80.0

# The test circuit, while the map has one that its street network leaves out.
static var circuit := Rect2()
static var ready := false
# Where the city ends and what closes it is a barrier, not a building.
static var bounds := Rect2(-990,-990,1980,1980)
# Named places that are not streets: [area, surface].
static var patches := []
# By square of the map: [from, to, half width, surface] and [outline, surface].
static var streets := {}
static var parks := {}

static func table(from: Script,name: String,otherwise: Variant) -> Variant:
	return from.get_script_constant_map().get(name,otherwise) if from else otherwise

# The script with the streets, whatever the plan calls it.
static func network() -> Script:
	var plan: Script = Plan
	for value: Variant in plan.get_script_constant_map().values():
		if value is Script and value.get_script_constant_map().has("EDGES"):
			return value
	return null

static func survey() -> void:
	if ready:
		return
	ready = true
	circuit = table(Plan,"CIRCUIT",circuit)
	bounds = table(Plan,"PLAYABLE_BOUNDS",bounds)
	for place: Array in table(Plan,"PLACES",[]):
		for item in [[STONE,"paralelepipedo"],[EARTH,"terra"],[SLAB,"concreto"]]:
			if place[0] in item[0] and place[1]!="axis":
				var span := Vector2(place[4],place[5])
				patches.append([Rect2(Vector2(place[2],place[3])-span/2,span),item[1]])
	var web := network()
	# Corners by name or by number: [x,z,...]. Streets: [from,to,name,width,...].
	var nodes: Variant = table(web,"NODES",[])
	for edge: Array in table(web,"EDGES",[]):
		if not (nodes.has(edge[0]) and nodes.has(edge[1]) if nodes is Dictionary else maxi(edge[0],edge[1])<nodes.size()):
			continue
		var a := Vector2(nodes[edge[0]][0],nodes[edge[0]][1])
		var b := Vector2(nodes[edge[1]][0],nodes[edge[1]][1])
		var half: float = edge[3]*0.5
		var surface := "paralelepipedo" if edge[2] in STONE else ("concreto" if edge[2] in DECK else "asfalto")
		file(streets,Rect2(a,Vector2.ZERO).expand(b).grow(half),[a,b,half,surface])
	var greens: Array = table(web,"PARKS",[]).duplicate()
	for block: Array in table(web,"BLOCKS",[]):
		if block[1]=="park":
			greens.append(block[2])
	for green: Array in greens:
		var outline := PackedVector2Array(green)
		var area := Rect2(outline[0],Vector2.ZERO)
		for p in outline:
			area = area.expand(p)
		file(parks,area,[outline,"grama"])

static func file(shelf: Dictionary,area: Rect2,item: Array) -> void:
	for x in range(floori(area.position.x/CELL),floori(area.end.x/CELL)+1):
		for y in range(floori(area.position.y/CELL),floori(area.end.y/CELL)+1):
			shelf.get_or_add(Vector2i(x,y),[]).append(item)

# The street at a point, or "" away from all of them.
static func street(at: Vector2) -> String:
	var best := INF
	var found := ""
	for item: Array in streets.get(Vector2i((at/CELL).floor()),[]):
		var d := at.distance_to(Geometry2D.get_closest_point_to_segment(at,item[0],item[1]))
		if d<item[2] and d<best:
			best = d
			found = item[3]
	return found

static func on_edge(at: Vector2) -> bool:
	if not ready:
		survey()
	var close := circuit.has_area() and circuit.grow(4).has_point(at) and not circuit.grow(-2).has_point(at)
	return close or not bounds.grow(-2).has_point(at)

static func kind(p: Vector3,body: Object = null) -> String:
	if body and body.has_meta("piso"):
		return body.get_meta("piso")
	if not ready:
		survey()
	var at := Vector2(p.x,p.z)
	if circuit.has_point(at):
		return "asfalto" if Walks.on_road(at) else "calcada"
	if streets.is_empty():
		return "asfalto"
	var road := street(at)
	if road!="":
		return road
	for patch: Array in patches:
		if patch[0].has_point(at):
			return patch[1]
	for park: Array in parks.get(Vector2i((at/CELL).floor()),[]):
		if Geometry2D.is_point_in_polygon(at,park[0]):
			return park[1]
	return "calcada"
