extends RefCounted
# Merges coloured boxes and drums into one mesh with one shared material, so
# identical vehicles and props are drawn together. Keep the material options
# equal to the city's: every new combination is another shader, and each one
# adds about a second to entering the game on a Galaxy S10.
static var paint: StandardMaterial3D
var tool := SurfaceTool.new()

func _init() -> void:
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	if not paint:
		paint = StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo = true

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	for v in [a,b,c,a,c,d]:
		tool.add_vertex(v)

func prism(low: Array,high: Array) -> void:
	var count := low.size()
	for i in count:
		var j := (i+1)%count
		quad(low[i],low[j],high[j],high[i])
	for i in range(1,count-1):
		for v in [high[0],high[i],high[i+1],low[0],low[i+1],low[i]]:
			tool.add_vertex(v)

func box(center: Vector3,size: Vector3,color: Color) -> void:
	tool.set_color(color.srgb_to_linear())
	var h := size/2
	var low := []
	for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		low.append(center+Vector3(corner.x*h.x,-h.y,corner.y*h.z))
	prism(low,low.map(func(p): return p+Vector3.UP*size.y))

# Wheel with its axis along X.
func drum(center: Vector3,radius: float,width: float,color: Color,sides := 12) -> void:
	tool.set_color(color.srgb_to_linear())
	var low := []
	for i in sides:
		var a := i*TAU/sides
		low.append(center+Vector3(-width/2,cos(a)*radius,-sin(a)*radius))
	prism(low,low.map(func(p): return p+Vector3.RIGHT*width))

# Upright panel, visible from both sides.
func panel(center: Vector3,size: Vector3,color: Color) -> void:
	tool.set_color(color.srgb_to_linear())
	var x := Vector3.RIGHT*size.x/2
	var y := Vector3.UP*size.y/2
	quad(center-x+y,center+x+y,center+x-y,center-x-y)
	center.z = -center.z
	quad(center+x+y,center-x+y,center-x-y,center+x-y)

func commit() -> ArrayMesh:
	tool.generate_normals()
	tool.index()
	var mesh: ArrayMesh = tool.commit()
	mesh.surface_set_material(0,paint)
	return mesh
