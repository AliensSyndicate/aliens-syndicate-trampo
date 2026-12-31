extends SceneTree
# Where the full trees and the palms of world/scenery.gd go: open ground, away from the
# streets, the walls and the trees that are already there; and how far into a block each
# metre of the map is, for the kerbs of the street shaders. Run it after tools/flora.gd.
# Usage: tools/godot --headless -s tools/scenery.gd
const Scenery = preload("../world/scenery.gd")
const Se = preload("../world/se/layout.gd")
const Sector = preload("../world/roads/sector.gd")
const Relief = preload("../world/roads/relief.gd")
const Plan = preload("../world/city_plan.gd")
const Flora = preload("../world/flora/flora.gd")
const Streets = preload("../world/streets.gd")
const STEP := 14.0
# Room past the edge of a street, which the pavement takes.
const ROOM := 4.0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var net = load("res://world/roads/network.res")
	Relief.use(net)
	for x in Plan.COUNT:
		for z in Plan.COUNT:
			var s: Resource = load(Sector.file(Vector2i(x,z)))
			for shape: Shape3D in [s.ground,s.walls]:
				if shape:
					var body := StaticBody3D.new()
					var part := CollisionShape3D.new()
					part.shape = shape
					body.add_child(part)
					root.add_child(body)
	for i in 3:
		await physics_frame
	# What already stands: the thick trees and every place of the streets.
	var taken := {}
	var near := func(at: Vector2) -> Vector2i: return Vector2i((at/8.0).floor())
	var flora := Flora.open()
	for key: String in flora.places:
		if key.begins_with("thick") or key.begins_with("tall"):
			var list: PackedFloat32Array = flora.places[key]
			for i in range(0,list.size(),5):
				taken.get_or_add(near.call(Vector2(list[i],list[i+2])),[]).append(Vector2(list[i],list[i+2]))
	for spot in Streets.open(net).spots:
		taken.get_or_add(near.call(spot.at),[]).append(spot.at)
	var random := RandomNumberGenerator.new()
	random.seed = 1938
	var out := PackedFloat32Array()
	var space := root.world_3d.direct_space_state
	var half := 1414.21356/2.0
	var x := -half+STEP/2
	while x<half:
		var z := -half+STEP/2
		while z<half:
			var at := Vector2(x+random.randf_range(-3,3),z+random.randf_range(-3,3))
			var luck := random.randf()
			var yaw := random.randf()*TAU
			var size := random.randf_range(0.8,1.15)
			z += STEP
			if luck>0.8 or Se.CLEAR.has_point(at) or street(net,at):
				continue
			var cell: Vector2i = near.call(at)
			var close := false
			for dx in [-1,0,1]:
				for dz in [-1,0,1]:
					close = close or taken.get(cell+Vector2i(dx,dz),[]).any(func(p: Vector2): return p.distance_to(at)<5.0)
			if close:
				continue
			var ground := Relief.height(at.x,at.y)
			# Clear around the trunk and under the crown.
			var high := NAN
			for off: Vector2 in [Vector2.ZERO,Vector2(2.5,0),Vector2(-2.5,0),Vector2(0,2.5),Vector2(0,-2.5)]:
				var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x+off.x,ground+150,at.y+off.y),Vector3(at.x+off.x,ground-10,at.y+off.y))
				var hit := space.intersect_ray(ray)
				if hit.is_empty() or absf(hit.position.y-ground)>1.0:
					high = NAN
					break
				if off==Vector2.ZERO:
					high = hit.position.y
			if not is_nan(high):
				out.append_array([at.x,high,at.y,yaw,size,2 if luck<0.28 else (1 if luck<0.4 else 0)])
		x += STEP
	var saved := Resource.new()
	saved.set_meta("places",out)
	saved.set_meta("kerbs",kerbs(net))
	print("scenery.res: %d trees, %s" % [out.size()/6,error_string(ResourceSaver.save(saved,Scenery.HERE,ResourceSaver.FLAG_COMPRESS))])
	quit()

# Metres from the nearest kerb of each metre of the map: positive inside of the block,
# negative on the asphalt. Places far from all of them read FAR.
const MAP := 1600
const FAR := 10.0
func kerbs(net) -> Image:
	var best := PackedFloat32Array()
	best.resize(MAP*MAP)
	best.fill(FAR)
	for block: Dictionary in net.blocks:
		var line: PackedVector2Array = block.kerb
		var turn := 0.0
		for i in line.size():
			turn += line[i].cross(line[(i+1)%line.size()])
		# The line around the whole city has the blocks outside of it.
		var inward := signf(turn)*(-1.0 if block.outside else 1.0)
		for i in line.size():
			var a := line[i]
			var b := line[(i+1)%line.size()]
			if a.distance_squared_to(b)<0.0001:
				continue
			for x in range(maxi(floori(minf(a.x,b.x)-FAR)+MAP/2,0),mini(ceili(maxf(a.x,b.x)+FAR)+MAP/2,MAP)):
				for y in range(maxi(floori(minf(a.y,b.y)-FAR)+MAP/2,0),mini(ceili(maxf(a.y,b.y)+FAR)+MAP/2,MAP)):
					var at := Vector2(x+0.5-MAP/2,y+0.5-MAP/2)
					var far := Geometry2D.get_closest_point_to_segment(at,a,b).distance_to(at)
					if far<absf(best[y*MAP+x]):
						best[y*MAP+x] = far*(1.0 if (b-a).cross(at-a)*inward>=0 else -1.0)
	var picture := Image.create(MAP,MAP,false,Image.FORMAT_RH)
	for y in MAP:
		for x in MAP:
			picture.set_pixel(x,y,Color(best[y*MAP+x],0,0))
	return picture

func street(net,at: Vector2) -> bool:
	for e: Dictionary in net.edges:
		if e.structure=="tunel":
			continue
		var line: PackedVector3Array = e.path
		var room: float = e.width/2+ROOM
		for i in line.size()-1:
			if Geometry2D.get_closest_point_to_segment(at,Vector2(line[i].x,line[i].z),Vector2(line[i+1].x,line[i+1].z)).distance_to(at)<room:
				return true
	for area: PackedVector2Array in net.spaces:
		if Geometry2D.is_point_in_polygon(at,area):
			return true
	return false
