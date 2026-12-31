extends RefCounted
# Merges coloured boxes and drums into one mesh with one shared material, so
# identical vehicles and props are drawn together. Keep the material options
# equal to the city's: every new combination is another shader, and each one
# adds about a second to entering the game on a Galaxy S10.
const Ranges = preload("view/ranges.gd")
const SurfaceMats = preload("materials/city_surface_materials.gd")
const VehicleMaterials = preload("materials/vehicle_materials.gd")
static var paint: Material
var tool := SurfaceTool.new()
var vehicle_mode := false
var height_span := 1.0

func _init(as_vehicle := false, total_height := 1.0) -> void:
	vehicle_mode = as_vehicle
	height_span = maxf(0.1, total_height)
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	if not paint:
		paint = SurfaceMats.props()

func _add_v(v: Vector3) -> void:
	if vehicle_mode:
		tool.set_uv(Vector2(tool.get_meta("role", 0.0), clampf((v.y + height_span * 0.5) / height_span, 0.0, 1.0)))
	tool.add_vertex(v)

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	for v in [a,b,c,a,c,d]:
		_add_v(v)

func prism(low: Array,high: Array,closed := true) -> void:
	var count := low.size()
	for i in count:
		var j := (i+1)%count
		quad(low[i],low[j],high[j],high[i])
	if not closed:
		return
	for i in range(1,count-1):
		for v in [high[0],high[i],high[i+1],low[0],low[i+1],low[i]]:
			_add_v(v)

func box(center: Vector3,size: Vector3,color: Color,closed := true) -> void:
	tool.set_color(color.srgb_to_linear())
	if vehicle_mode:
		tool.set_meta("role", VehicleMaterials.role_for_color(color))
	var h := size/2
	var low := []
	for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		low.append(center+Vector3(corner.x*h.x,-h.y,corner.y*h.z))
	prism(low,low.map(func(p): return p+Vector3.UP*size.y),closed)

# A full rubbish bag standing on its base: round in the middle, tied at the top.
func bag(center: Vector3,size: Vector3,color: Color) -> void:
	tool.set_color(color.srgb_to_linear())
	var rings := []
	# [height, width] as parts of the size.
	for ring: Array in [[-0.5,0.66],[-0.3,1.0],[0.05,0.94],[0.3,0.5],[0.38,0.14],[0.5,0.26]]:
		var points := []
		for i in 8:
			var a := i*TAU/8
			# Never quite round: it is full of odds and ends.
			var bulge: float = ring[1]*(1.0 if i%3 else 0.9)
			points.append(center+Vector3(cos(a)*size.x*bulge/2,size.y*ring[0],sin(a)*size.z*bulge/2))
		rings.append(points)
	for i in rings.size()-1:
		prism(rings[i],rings[i+1],false)
	for i in range(1,7):
		for v in [rings[-1][0],rings[-1][i],rings[-1][i+1],rings[0][0],rings[0][i+1],rings[0][i]]:
			_add_v(v)

# Wheel with its axis along X.
func drum(center: Vector3,radius: float,width: float,color: Color,sides := 12) -> void:
	tool.set_color(color.srgb_to_linear())
	if vehicle_mode:
		tool.set_meta("role", VehicleMaterials.ROLE_TIRE)
	var low := []
	for i in sides:
		var a := i*TAU/sides
		low.append(center+Vector3(-width/2,cos(a)*radius,-sin(a)*radius))
	prism(low,low.map(func(p): return p+Vector3.RIGHT*width))

# Upright panel, visible from both sides.
func panel(center: Vector3,size: Vector3,color: Color) -> void:
	tool.set_color(color.srgb_to_linear())
	if vehicle_mode:
		tool.set_meta("role", VehicleMaterials.role_for_color(color))
	var x := Vector3.RIGHT*size.x/2
	var y := Vector3.UP*size.y/2
	quad(center-x+y,center+x+y,center+x-y,center-x-y)
	center.z = -center.z
	quad(center+x+y,center-x+y,center-x-y,center+x-y)

# One mesh. With simpler versions of itself and the metres from which each of them is
# enough, the engine chooses between them by itself.
func commit(simpler: Array = [],metres := PackedFloat32Array()) -> ArrayMesh:
	var all := arrays()
	var levels := {}
	var attrs: Array[int] = [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR]
	if vehicle_mode:
		attrs.append(Mesh.ARRAY_TEX_UV)
	for i in simpler.size():
		var other: Array = simpler[i].arrays()
		var first: int = all[Mesh.ARRAY_VERTEX].size()
		for part: int in attrs:
			all[part] = all[part]+other[part]
		var order := PackedInt32Array()
		for k: int in other[Mesh.ARRAY_INDEX]:
			order.append(first+k)
		levels[Ranges.edge(metres[i])] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,all,[],levels)
	mesh.surface_set_material(0,VehicleMaterials.master() if vehicle_mode else paint)
	return mesh

func arrays() -> Array:
	tool.generate_normals()
	tool.index()
	return tool.commit_to_arrays()
