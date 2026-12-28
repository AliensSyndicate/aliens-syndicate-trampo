extends RefCounted
# Puts the city in place. Nothing is worked out here: tools/roads.gd made the ground,
# the streets and the provisional volumes from the road network, checked them and
# saved one file for each square of 200 m.
const Plan = preload("city_plan.gd")
const CityMesh = preload("city_mesh.gd")
const Network = preload("roads/network.gd")
const Sector = preload("roads/sector.gd")

func build(city: CityMesh) -> void:
	city.road_graph = load(Network.HERE)
	city.frame()
	# All at once, on every core that is free.
	for id: Vector2i in city.sectors:
		ResourceLoader.load_threaded_request(Sector.file(id))
	for id: Vector2i in city.sectors:
		place(city.sectors[id],ResourceLoader.load_threaded_get(Sector.file(id)))
	var horizon := MeshInstance3D.new()
	horizon.name = "HorizonMesh"
	horizon.mesh = load("res://world/roads/horizon.res")
	horizon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	city.scenic_node.add_child(horizon)
	reserve_places(city)

func place(cell: Node3D,sector: Sector) -> void:
	var ground := StaticBody3D.new()
	for part: Array in [[sector.roads,sector.ground],[sector.volumes,sector.walls]]:
		if not part[0]:
			continue
		var visual := MeshInstance3D.new()
		visual.mesh = part[0]
		cell.add_child(visual)
		var collider := CollisionShape3D.new()
		collider.shape = part[1]
		ground.add_child(collider)
	cell.add_child(ground)

func reserve_places(city: CityMesh) -> void:
	for title: String in Plan.DISTRICTS:
		var c: Vector2 = Plan.DISTRICTS[title]
		city.marker(title,"district",Plan.point(c.x,c.y),Rect2())
	for entry: Array in Plan.PLACES:
		var span := Vector2(entry[4],entry[5])
		var lot := Rect2(Vector2(entry[2],entry[3])-span*0.5,span)
		city.marker(entry[0],entry[1],Plan.point(entry[2],entry[3]),lot)
