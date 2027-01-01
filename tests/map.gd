class_name TestMap
extends SceneTree
const Plan = preload("../world/city_plan.gd")
const Validator = preload("../world/roads/validator.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var city := preload("../world/blockout.gd").new()
	root.add_child(city)
	await physics_frame
	await physics_frame
	var space := city.get_world_3d().direct_space_state
	check_city(city,space)
	quit(int(failures>0))

var checks := 0
var failures := 0

func verify(ok: bool,detail: Variant) -> void:
	checks += 1
	if not ok:
		if failures < 12:
			print("FAIL ",detail)
		failures += 1

func check_city(city: Node3D,space: PhysicsDirectSpaceState3D) -> void:
	verify(city.sectors.size()==100 and Plan.SECTOR*Plan.COUNT==Plan.GRID*2,"sectors")
	square(city,space)
	var players := PackedVector3Array()
	for i in Plan.COUNT:
		players.append(Vector3(-900+200*i,0,-900+200*i))
	verify(Plan.nearby(players,50).size()>=8 and Plan.nearby(players,120).size()>=28,"sector interest")
	for id: Vector2i in city.sectors:
		var cell: Node3D = city.sectors[id]
		var bounds: Rect2 = cell.get_meta("bounds")
		verify(bounds.size==Vector2(200,200) and Plan.sector(Vector3(bounds.position.x,0,bounds.position.y))==id,id)
		verify(cell.find_children("*","StaticBody3D",false,false).size()==1,id)
	var districts := 0
	var stations := 0
	var titles := {}
	for marker: Marker3D in city.markers:
		var title: String = marker.get_meta("title")
		var kind: String = marker.get_meta("kind")
		verify(marker.get_parent()==city.sectors[Plan.sector(marker.position)],title)
		if kind=="district":
			districts += 1
			continue
		if kind=="metro":
			stations += 1
		var lot: Rect2 = marker.get_meta("lot")
		verify(not titles.has(title) and lot.has_area() and Rect2(-Plan.GRID,-Plan.GRID,Plan.GRID*2,Plan.GRID*2).encloses(lot),title)
		titles[title] = true
	verify(districts==12 and titles.size()==51 and stations==7,[districts,titles.size(),stations])
	# Relevo real (terreno_teste_m.npy): Paulista e Sé altas em relação ao vale do Anhangabaú e Mercadão.
	var paulista := Plan.point(154.5,769.1).y
	var historic := Plan.point(490.2,182.0).y
	var valley := Plan.point(97.4,-791.7).y
	verify(paulista>valley+20 and historic>valley+20,[paulista,historic,valley])
	# Verificar piso físico contínuo em uma grade de amostragem pelos 3 km².
	for z in range(-840,841,140):
		for x in range(-840,841,140):
			var p := Plan.point(x,z)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*80.0,p-Vector3.UP*5.0))
			verify(not hit.is_empty(),["ground",x,z])
	# O perímetro é fechado por prédios nos quatro lados, sem nenhuma passagem.
	var check := Validator.new()
	check.space = space
	check.closed(city.road_graph)
	verify(check.looked["perímetro fechado"]>3000 and check.errors()==0,check.report())
	verify(city.scenic_node != null and city.scenic_node.get_meta("playable")==false,"scenic_horizon")
	check = Validator.new()
	check.graph(city.road_graph)
	check.heights(city.road_graph)
	verify(check.errors()==0,check.report())
	landmarks(city)
	print("[levels] Paulista %.1f Historic %.1f Valley %.1f" % [paulista,historic,valley])
	print("[city] ",checks," checks, ",failures," failures | sectors ",city.sectors.size())

# Um quadrado de 2 km2 com o meio da Praça da Sé no centro exato, e a praça livre
# para a largada, com saídas para todos os lados.
func square(city: Node3D,space: PhysicsDirectSpaceState3D) -> void:
	var edge: Rect2 = Plan.PLAYABLE_BOUNDS
	verify(absf(edge.get_area()-3000000)<50 and edge.size.x==edge.size.y and edge.get_center()==Vector2.ZERO,["3 km2",edge])
	# O que está de pé tem de concordar com o número: onde os prédios fecham a cidade.
	var outline: PackedVector2Array = city.road_graph.blocks.filter(func(b): return b.outside)[0].outline
	var inside := 0.0
	var box := Rect2(outline[0],Vector2.ZERO)
	for i in outline.size():
		inside += outline[i].cross(outline[(i+1)%outline.size()])/2
		box = box.expand(outline[i])
	verify(absf(absf(inside)-3000000)<12000,["area between the buildings",inside])
	verify(edge.grow(1.5).encloses(box) and box.encloses(edge.grow(-1.5)),["the buildings stand on the limit",box])
	print("[square] limit %.1f m2, between the buildings %.1f m2" % [edge.get_area(),absf(inside)])
	var plaza: Array = Plan.PLACES.filter(func(p): return p[0]=="Praça da Sé")[0]
	verify(Vector2(plaza[2],plaza[3]).distance_to(Plan.START_CENTER)<1.0 and Plan.START_AREA.get_center().distance_to(Plan.START_CENTER)<1.0,"the Praça da Sé is the start")
	var free: Rect2 = Plan.START_AREA
	for x in range(int(free.position.x),int(free.end.x)+1,4):
		for z in range(int(free.position.y),int(free.end.y)+1,4):
			var p := Plan.point(x,z)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*80,p-Vector3.UP*5))
			verify(not hit.is_empty() and absf(hit.position.y-p.y)<0.4,["the start area is free",x,z])
	# Ruas que saem da volta da praça.
	var around := {}
	var ways := []
	for e in city.road_graph.edges:
		if e.name in ["Praça da Sé","Praça Doutor João Mendes","Praça Clóvis Beviláqua","Rua Roberto Simonsen"]:
			around[e.from] = true
			around[e.to] = true
	for e in city.road_graph.edges:
		if around.has(e.from)!=around.has(e.to):
			ways.append(e.name)
	verify(ways.size()>=6,["ways out of the square",ways])
	print("[square] ways out of the Praça da Sé: ",ways)

# Os pontos prioritários existem, cabem no quarteirão e não invadem nenhuma rua.
func landmarks(city: Node3D) -> void:
	var titles := Plan.PLACES.map(func(p): return p[0])
	for title in ["Praça da Sé","Catedral da Sé","Avenida Paulista","MASP","Edifício da FIESP","Méqui 1000","Edifício Gazeta","Conjunto Nacional","Metrô Brigadeiro","Rua 25 de Março","Mercado Municipal","Impostômetro","Vale do Anhangabaú","Viaduto do Chá","Theatro Municipal","Edifício Copan","Edifício Itália","Edifício Martinelli","Edifício Altino Arantes","Praça da República","Mosteiro de São Bento","Pátio do Colégio","Praça da Liberdade","Avenida Nove de Julho"]:
		verify(title in titles,title)
	for p: Array in Plan.PLACES:
		if p[1]!="site" and p[1]!="park" or absf(p[3])>Plan.HALF:
			continue
		var half := Vector2(p[4],p[5])/2
		var at := Vector2(p[2],p[3])
		var lot := PackedVector2Array([at-half,at+Vector2(half.x,-half.y),at+half,at+Vector2(-half.x,half.y)])
		verify(city.road_graph.blocks.any(func(b): return not b.outside and Geometry2D.clip_polygons(lot,b.outline).is_empty()),["inside its block",p[0]])
