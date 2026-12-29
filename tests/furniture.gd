extends SceneTree
# Run on the real map. Pass -- --sem-gataki to verify the original drawings.
const Traffic = preload("../world/traffic.gd")
const Body = Traffic.Body
const Streets = Traffic.Streets
const Soil = Traffic.Soil
const Plan = preload("../world/city_plan.gd")
const CODES := ["M061","M112","M123","M124","M127","M159","M163","M168"]
var traffic := Traffic.new()
var car := preload("../world/car.gd").new()
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func run() -> void:
	var city := preload("../world/blockout.gd").new()
	root.add_child(city)
	root.add_child(traffic)
	car.collision_layer = 4
	root.add_child(car)
	await physics_frame
	await physics_frame
	Soil.survey(root.world_3d,func(x: float,z: float) -> float: return Plan.point(x,z).y)
	traffic.settle_in(Streets.open(city.road_graph))
	car.reset()
	var enabled := not OS.get_cmdline_user_args().has("--sem-gataki")
	for place: Vector3 in [car.position,Plan.point(-175,592),car.position]:
		traffic.look_from(place)
		traffic.reset()
		await physics_frame
		await physics_frame
		var seen := {}
		for prop in traffic.props:
			if prop.spot and prop.native_lods:
				var code := prop.model.mesh.resource_path.get_file().get_basename()
				seen[code] = prop
				var post := prop.model.get_node_or_null("BusStop")
				if post and post.visible and code!="M124":
					check(false,"a post stayed on a reused body",code)
		if not enabled:
			check(seen.is_empty(),"original models only",place)
			continue
		check(seen.has_all(CODES),"all eight models in driving range",seen.keys())
		if not seen.has_all(CODES):
			continue
		var stop: Body = seen.M124
		var board := stop.model.get_node_or_null("BusStop") as MeshInstance3D
		check(board and board.is_visible_in_tree() and board.mesh==seen.M127.model.mesh,"the bus stop has a sign")
		clearance(stop,board)
		hit(stop)
		check(stop.fragments.size()==3 and not stop.model.visible and not board.is_visible_in_tree(),"no roof or sign remains after impact")
		hit(seen.M159)
		check(not seen.M159.freeze and seen.M159.model.visible,"the hydrant moves as a whole")
	quit(int(failed))

func clearance(stop: Body,board: MeshInstance3D) -> void:
	var margin := INF
	var lift := 0.0
	var box := stop.model.global_transform*stop.model.get_aabb()
	var free := true
	for drawing: MeshInstance3D in [stop.model,board]:
		for v: Vector3 in drawing.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var p := drawing.global_transform*v
			var at := Vector2(p.x,p.z)
			margin = minf(margin,traffic.streets.kerb(at))
			if v.y<0.001:
				lift = maxf(lift,absf(p.y-Soil.exact(at)))
		box = box.merge(drawing.global_transform*drawing.get_aabb())
	for prop in traffic.props:
		if prop.spot and prop!=stop:
			free = free and not box.intersects(prop.model.global_transform*prop.model.get_aabb())
	check(margin>0,"the shelter stays on the sidewalk",margin)
	check(lift<0.04,"feet follow the slope",lift)
	check(free,"the shelter and sign clear other objects")

func hit(prop: Body) -> void:
	var direction := Vector3.FORWARD if prop.position.z<traffic.focus.y else Vector3.BACK
	car.position = prop.position-direction*2.1-Vector3.UP*(prop.size.y/2)
	car.rotation.y = PI if direction==Vector3.BACK else 0.0
	car.velocity = direction*20
	traffic.hit(car)
	check(prop.loose and not traffic.ruins.standing(prop.spot.id),"a hit marks the correct spot",prop.spot.at)
