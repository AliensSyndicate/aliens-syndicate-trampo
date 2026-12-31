extends SceneTree
## Offline second step after tools/fleet/bake_fleet.py.
## Saves each normalized vehicle as a compressed ArrayMesh with 3 LOD levels
## in res://art/fleet/<id>.res, all sharing the single VehicleMaterials Master Material.
const Ranges = preload("../../world/view/ranges.gd")
const VehicleMaterials = preload("../../world/materials/vehicle_materials.gd")
const SOURCE := "res://build/fleet_src/baked.json"
const TARGET := "res://art/fleet/"
const LOD_METRES := [35.0, 80.0]

func _initialize() -> void:
	quit(0 if bake() else 1)

func bake() -> bool:
	var raw := FileAccess.get_file_as_string(SOURCE)
	var data: Variant = JSON.parse_string(raw)
	if not data is Dictionary:
		push_error("Run tools/fleet/bake_fleet.py first to produce " + SOURCE)
		return false
	if DirAccess.make_dir_recursive_absolute(TARGET) != OK:
		push_error("Cannot create " + TARGET)
		return false
	var mat := VehicleMaterials.master()
	var count := 0
	for id: String in data:
		var entry: Dictionary = data[id]
		var mesh := build_mesh(entry.levels)
		mesh.surface_set_material(0, mat)
		var out_path := TARGET + id + ".res"
		var err := ResourceSaver.save(mesh, out_path, ResourceSaver.FLAG_COMPRESS)
		if err != OK:
			push_error("Failed saving %s (%s)" % [out_path, error_string(err)])
			return false
		count += 1
	print("Saved %d standardized vehicle meshes to %s" % [count, TARGET])
	return true

func build_mesh(levels: Array) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var surface := []
	surface.resize(Mesh.ARRAY_MAX)
	var lods := {}
	for i in levels.size():
		var first := points.size()
		var lvl: Dictionary = levels[i]
		for v: Array in lvl.v:
			points.append(Vector3(v[0], v[1], v[2]))
			normals.append(Vector3(v[3], v[4], v[5]))
			uvs.append(Vector2(v[6], v[7]))
		var indices := PackedInt32Array(lvl.i)
		if i == 0:
			surface[Mesh.ARRAY_INDEX] = indices
		else:
			for j in indices.size():
				indices[j] += first
			lods[Ranges.edge(LOD_METRES[i - 1])] = indices
	surface[Mesh.ARRAY_VERTEX] = points
	surface[Mesh.ARRAY_NORMAL] = normals
	surface[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface, [], lods)
	return mesh
