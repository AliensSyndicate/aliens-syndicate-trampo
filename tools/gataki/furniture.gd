extends SceneTree
# Offline second step after furniture.py. Each prop keeps its four original
# levels in one indexed surface. The seven street props share a single palette.
const Ranges = preload("../../world/view/ranges.gd")
const SOURCE := "res://build/gataki/"
const TARGET := "res://art/gataki/"
const MODELS := ["M061","M112","M123","M124","M127","M159","M163","M168"]
const METRES := [12.0,28.0,56.0]

func _initialize() -> void:
	quit(0 if bake() else 1)

func bake() -> bool:
	var props: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE+"furniture.json"))
	if not props is Dictionary or not props.has_all(MODELS):
		push_error("Run furniture.py on the free Blender gallery first.")
		return false
	if DirAccess.make_dir_recursive_absolute(TARGET)!=OK:
		push_error("Cannot create "+TARGET)
		return false
	var paints := {}
	for code: String in MODELS:
		var prop: Dictionary = props[code]
		var texture: String = prop.texture
		if not paints.has(texture):
			var image := Image.load_from_file(SOURCE+"Textures/"+texture)
			if not image or image.is_empty():
				push_error("Missing palette "+texture)
				return false
			var material := StandardMaterial3D.new()
			material.albedo_texture = ImageTexture.create_from_image(image)
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			material.roughness = 0.85
			var path := TARGET+texture.get_basename().trim_prefix("T_")+".res"
			if not save(material,path):
				return false
			paints[texture] = load(path)
		var mesh := combine(prop.levels)
		mesh.surface_set_material(0,paints[texture])
		if not save(mesh,TARGET+code+".res"):
			return false
		print(code," ",mesh.get_aabb().size," m, triangles ",prop.levels.map(func(l): return l.indices.size()/3))
	return true

func save(resource: Resource,path: String) -> bool:
	var result := ResourceSaver.save(resource,path,ResourceSaver.FLAG_COMPRESS)
	if result!=OK:
		push_error("Cannot save %s (%s)" % [path,error_string(result)])
	return result==OK

func combine(levels: Array) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var surface := []
	surface.resize(Mesh.ARRAY_MAX)
	var lods := {}
	for i in levels.size():
		var first := points.size()
		for v: Array in levels[i].vertices:
			points.append(Vector3(v[0],v[1],v[2]))
			normals.append(Vector3(v[3],v[4],v[5]))
			uv.append(Vector2(v[6],v[7]))
		var indices := PackedInt32Array(levels[i].indices)
		if i==0:
			surface[Mesh.ARRAY_INDEX] = indices
		else:
			for j in indices.size():
				indices[j] += first
			lods[Ranges.edge(METRES[i-1])] = indices
	surface[Mesh.ARRAY_VERTEX] = points
	surface[Mesh.ARRAY_NORMAL] = normals
	surface[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,surface,[],lods)
	return mesh
