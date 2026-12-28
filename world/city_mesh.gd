extends Node3D
const Plan = preload("city_plan.gd")
const ROAD := Color("394457")
const WHITE := Color("fff5db")
const GOLD := Color("ffbc2d")
const WALK := Color("c1baad")

class Batch:
	var visual := SurfaceTool.new()
	var solid := PackedVector3Array()
	func _init() -> void:
		visual.begin(Mesh.PRIMITIVE_TRIANGLES)
		visual.set_smooth_group(-1)

var sectors: Dictionary[Vector2i,Node3D] = {}
var markers: Array[Marker3D] = []
var batches: Dictionary[Vector2i,Batch] = {}
var scenic_batch: Batch
var scenic_node: Node3D
var road_graph: RefCounted
var alleys: Array[Dictionary] = []

func begin_city() -> void:
	frame()
	for id: Vector2i in sectors:
		batches[id] = Batch.new()
	scenic_batch = Batch.new()

# One node for each square of the city, and one for what lies beyond.
func frame() -> void:
	alleys.clear()
	for z in Plan.COUNT:
		for x in Plan.COUNT:
			var id := Vector2i(x,z)
			var cell := Node3D.new()
			cell.name = "Sector_%02d_%02d" % [x,z]
			cell.set_meta("bounds",Plan.bounds(id))
			add_child(cell)
			sectors[id] = cell
	scenic_node = Node3D.new()
	scenic_node.name = "ScenicHorizon"
	scenic_node.set_meta("playable",false)
	scenic_node.set_meta("inner_bounds",Rect2(-Plan.HALF,-Plan.HALF,Plan.HALF*2,Plan.HALF*2))
	scenic_node.set_meta("outer_bounds",Rect2(-Plan.SCENIC_OUTER,-Plan.SCENIC_OUTER,Plan.SCENIC_OUTER*2,Plan.SCENIC_OUTER*2))
	add_child(scenic_node)

# A face que atravessa um limite pertence a um só setor. Nunca fechamos
# a malha nas divisas. Os triângulos da física e do desenho são os mesmos.
func tri(a: Vector3,b: Vector3,c: Vector3,tint: Color,solid := false) -> void:
	var batch := batches[Plan.sector((a+b+c)/3.0)]
	batch.visual.set_color(tint.srgb_to_linear())
	for v: Vector3 in [a,b,c]:
		batch.visual.add_vertex(v)
		if solid:
			batch.solid.append(v)

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color,solid := false) -> void:
	var batch := batches[Plan.sector((a+c)*0.5)]
	batch.visual.set_color(tint.srgb_to_linear())
	for v: Vector3 in [a,b,c,a,c,d]:
		batch.visual.add_vertex(v)
		if solid:
			batch.solid.append(v)

func scenic_quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color) -> void:
	scenic_batch.visual.set_color(tint.srgb_to_linear())
	for v: Vector3 in [a,b,c,a,c,d]:
		scenic_batch.visual.add_vertex(v)

func finish_city() -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.88
	for id: Vector2i in batches:
		var batch := batches[id]
		batch.visual.generate_normals()
		batch.visual.index()
		var visual := MeshInstance3D.new()
		visual.mesh = batch.visual.commit()
		visual.mesh.surface_set_material(0,mat)
		sectors[id].add_child(visual)
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(batch.solid)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		var ground := StaticBody3D.new()
		ground.add_child(collider)
		sectors[id].add_child(ground)
	batches.clear()
	if scenic_batch != null:
		scenic_batch.visual.generate_normals()
		scenic_batch.visual.index()
		var svisual := MeshInstance3D.new()
		svisual.name = "HorizonMesh"
		svisual.mesh = scenic_batch.visual.commit()
		svisual.mesh.surface_set_material(0,mat)
		scenic_node.add_child(svisual)
		scenic_batch = null

func marker(title: String,kind: String,at: Vector3,lot: Rect2) -> void:
	var pin := Marker3D.new()
	pin.name = title
	pin.position = at
	pin.set_meta("title",title)
	pin.set_meta("kind",kind)
	pin.set_meta("lot",lot)
	sectors[Plan.sector(at)].add_child(pin)
	markers.append(pin)
