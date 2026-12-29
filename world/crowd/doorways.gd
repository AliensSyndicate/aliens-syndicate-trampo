extends MultiMeshInstance3D
# The open doors of the shops that people go into and come out of: the ones close to the
# player, in a single draw. Where they are is in streets.gd; see also grounds.gd.
const Soil = preload("../soil.gd")
const MOST := 160
const WIDE := 1.5
const TALL := 2.3
const AWNINGS := [Color("c8452f"),Color("e0a526"),Color("2f6f8f"),Color("3d7a4a"),Color("e9e2d2"),Color("7a4a86")]
var shown: Array[Vector2i] = []

func _ready() -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = build()
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	cast_shadow = SHADOW_CASTING_SETTING_OFF

static func build() -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(a: Vector3,b: Vector3,c: Vector3,d: Vector3,low: Color,high: Color) -> void:
		# a and b below, c and d above them.
		var normal := (c-a).cross(b-a).normalized()
		for v: Array in [[a,low],[c,high],[b,low],[b,low],[c,high],[d,high]]:
			tool.set_normal(normal)
			tool.set_color(v[1])
			tool.add_vertex(v[0])
	var half := WIDE/2
	var foot := -0.25
	var dark := Color(0.05,0.045,0.04)
	quad.call(Vector3(-half,foot,0.02),Vector3(half,foot,0.02),Vector3(-half,TALL,0.02),Vector3(half,TALL,0.02),Color(0.16,0.11,0.07),dark)
	# The frame.
	var frame := Color(0.62,0.6,0.56)
	for side: float in [-1.0,1.0]:
		var x := side*half
		var l := x-0.06
		var r := x+0.06
		quad.call(Vector3(l,foot,0.1),Vector3(r,foot,0.1),Vector3(l,TALL+0.1,0.1),Vector3(r,TALL+0.1,0.1),frame,frame)
		quad.call(Vector3(l,foot,0),Vector3(l,foot,0.1),Vector3(l,TALL+0.1,0),Vector3(l,TALL+0.1,0.1),frame,frame)
		quad.call(Vector3(r,foot,0.1),Vector3(r,foot,0),Vector3(r,TALL+0.1,0.1),Vector3(r,TALL+0.1,0),frame,frame)
	quad.call(Vector3(-half,TALL,0.1),Vector3(half,TALL,0.1),Vector3(-half,TALL+0.1,0.1),Vector3(half,TALL+0.1,0.1),frame,frame)
	# The awning, over the heads of everybody.
	var out := 0.95
	var w := half+0.35
	var white := Color(1,1,1)
	var under := Color(0.4,0.4,0.4)
	quad.call(Vector3(-w,TALL+0.2,out),Vector3(w,TALL+0.2,out),Vector3(-w,TALL+0.65,0),Vector3(w,TALL+0.65,0),white,white)
	quad.call(Vector3(-w,TALL+0.02,out),Vector3(w,TALL+0.02,out),Vector3(-w,TALL+0.2,out),Vector3(w,TALL+0.2,out),white,white)
	quad.call(Vector3(-w,TALL+0.65,0),Vector3(w,TALL+0.65,0),Vector3(-w,TALL+0.2,out),Vector3(w,TALL+0.2,out),under,under)
	var mesh := tool.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.85
	mesh.surface_set_material(0,material)
	return mesh

func show_shops(streets: Resource,list: Array[Vector2i]) -> void:
	if list==shown:
		return
	shown = list.duplicate()
	var count := mini(list.size(),MOST)
	for i in count:
		var at := list[i]
		var l: RefCounted = streets.loops[at.x]
		var side: Vector2 = l.inward(at.y)
		var wall: Vector2 = l.shops[at.y]
		var back := Vector3(-side.x,0,-side.y)
		var foot := Soil.height(wall-side*0.4)
		multimesh.set_instance_transform(i,Transform3D(Basis(Vector3.UP.cross(back),Vector3.UP,back),Vector3(wall.x,foot,wall.y)))
		multimesh.set_instance_color(i,AWNINGS[(at.x*7+at.y)%AWNINGS.size()])
	multimesh.visible_instance_count = count
