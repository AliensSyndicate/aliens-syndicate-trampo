extends SceneTree
const Plan = preload("../world/city_plan.gd")
const SPData = preload("../world/sp_osm_data.gd")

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
	verify(city.sectors.size()==100 and Plan.HALF==1000 and Plan.SECTOR*Plan.COUNT==2000,"dimensions")
	var players := PackedVector3Array()
	for i in 10:
		players.append(Vector3(-900+200*i,0,-900+200*i))
	verify(Plan.nearby(players,50).size()==10 and Plan.nearby(players,120).size()==44,"sector interest")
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
		verify(not titles.has(title) and lot.has_area() and Rect2(-1000,-1000,2000,2000).encloses(lot),title)
		titles[title] = true
	verify(districts==14 and titles.size()==57 and stations==7,[districts,titles.size(),stations])
	# Verificar relevo oficial DEM/SRTM: Paulista > Centro Histórico > Anhangabaú.
	var paulista := Plan.point(-530.2,596.5).y
	var historic := Plan.point(535.4,-36.3).y
	var valley := Plan.point(385.4,-269.7).y
	verify(paulista>historic and historic>valley,[paulista,historic,valley])
	# Verificar piso físico contínuo em uma grade de amostragem pelos 4 km².
	for z in range(-920,921,160):
		for x in range(-920,921,160):
			var p := Plan.point(x,z)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*80.0,p-Vector3.UP*5.0))
			verify(not hit.is_empty(),["ground",x,z])
	# Verificar fechamento arquitetônico contínuo nos 4 lados do perímetro.
	for t in range(-920,921,40):
		for pair in [
			[Vector2(t,-952),Vector2(t,-990)],
			[Vector2(t,952),Vector2(t,990)],
			[Vector2(-952,t),Vector2(-990,t)],
			[Vector2(952,t),Vector2(990,t)]
		]:
			var inner_p := Plan.point(pair[0].x,pair[0].y)
			var outer_p := Plan.point(pair[1].x,pair[1].y)
			var dir := (outer_p-inner_p).normalized()
			var from := inner_p-dir*4.0+Vector3.UP*2.5
			var to := inner_p+dir*8.0+Vector3.UP*2.5
			verify(not space.intersect_ray(PhysicsRayQueryParameters3D.create(from,to)).is_empty(),["perim",pair[0]])
	verify(city.scenic_node != null and city.scenic_node.get_meta("playable")==false,"scenic_horizon")
	var report: Dictionary = city.road_graph.validate()
	verify(report.ok,report)
	print("[levels] Paulista %.1f Historic %.1f Valley %.1f" % [paulista,historic,valley])
	print("[graph] ",report)
	print("[city] ",checks," checks, ",failures," failures | parks ",SPData.PARKS.size()," buildings ",SPData.BUILDINGS.size()," sectors ",city.sectors.size())
