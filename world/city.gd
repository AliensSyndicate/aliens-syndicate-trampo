extends RefCounted
# Puts the city in place. Nothing is worked out here: tools/roads.gd made the ground,
# the streets and the buildings from the road network, checked them and
# saved one file for each square of 200 m. In a match view/stream.gd brings only the
# squares around the player; tools and tests want the whole city.
const Plan = preload("city_plan.gd")
const CityMesh = preload("city_mesh.gd")
const Network = preload("roads/network.gd")
const Sector = preload("roads/sector.gd")
const SurfaceMats = preload("materials/city_surface_materials.gd")
const GatakiRoads = preload("gataki/roads.gd")
# Metres to the middle of a square up to where what stands out of its walls is seen:
# cornices, awnings, signs and balconies.
const DETAILS := 200.0

func build(city: CityMesh,whole := true) -> void:
	city.road_graph = load(Network.HERE)
	city.frame()
	if whole:
		fill(city)
	var horizon := MeshInstance3D.new()
	horizon.name = "HorizonMesh"
	horizon.mesh = load("res://world/roads/horizon.res")
	horizon.set_surface_override_material(1,SurfaceMats.buildings())
	horizon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	city.scenic_node.add_child(horizon)
	var walks := GatakiRoads.crosswalks(city.road_graph)
	if walks:
		city.scenic_node.add_child(walks)
	reserve_places(city)

func fill(city: CityMesh) -> void:
	# All at once, on every core that is free.
	for id: Vector2i in city.sectors:
		ResourceLoader.load_threaded_request(Sector.file(id))
	for id: Vector2i in city.sectors:
		place(city.sectors[id],ResourceLoader.load_threaded_get(Sector.file(id)),true,true,true,city.road_graph.stamp)

# The ground, the buildings or both. Returns what it has put there. When it is not solid
# yet, whoever asks for it puts the body in the world later.
static func place(cell: Node3D,sector: Sector,ground_too := true,volumes_too := true,solid := true,stamp := -1) -> Array[Node]:
	var parts: Array[Node] = []
	var ground := StaticBody3D.new()
	var roads := (GatakiRoads.visual(sector,stamp) if stamp>=0 else sector.roads) if ground_too else null
	for part: Array in [[roads,sector.ground,SurfaceMats.roads()],[sector.volumes if volumes_too else null,sector.walls,SurfaceMats.buildings()]]:
		if not part[0]:
			continue
		var visual := MeshInstance3D.new()
		visual.mesh = part[0]
		visual.set_surface_override_material(0,part[2])
		cell.add_child(visual)
		parts.append(visual)
		# Without a CollisionShape3D: handing it a shape this large takes up to 13 ms on a
		# Galaxy S10, in the middle of the match.
		ground.shape_owner_add_shape(ground.create_shape_owner(ground),part[1])
	if volumes_too and sector.details:
		var details := MeshInstance3D.new()
		details.name = "Details"
		details.mesh = sector.details
		details.set_surface_override_material(0,SurfaceMats.buildings())
		details.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		details.visibility_range_end = DETAILS
		cell.add_child(details)
		parts.append(details)
	if solid:
		cell.add_child(ground)
	parts.append(ground)
	return parts

func reserve_places(city: CityMesh) -> void:
	for title: String in Plan.DISTRICTS:
		var c: Vector2 = Plan.DISTRICTS[title]
		city.marker(title,"district",Plan.point(c.x,c.y),Rect2())
	for entry: Array in Plan.PLACES:
		var span := Vector2(entry[4],entry[5])
		var lot := Rect2(Vector2(entry[2],entry[3])-span*0.5,span)
		city.marker(entry[0],entry[1],Plan.point(entry[2],entry[3]),lot)
