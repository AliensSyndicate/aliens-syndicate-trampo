extends SceneTree
var failures := 0

func require(ok: bool,what: String) -> void:
	if not ok:
		failures += 1
		printerr(what)

func _initialize() -> void:
	verify.call_deferred()

func verify() -> void:
	var scene := load("res://SP01.tscn") as PackedScene
	if not scene:
		quit(1)
		return
	var map := scene.instantiate()
	root.add_child(map)
	await process_frame
	var sites := {}
	var surfaces := 0
	var meshes := 0
	var triangles := 0
	for node: MeshInstance3D in map.find_children("*","MeshInstance3D",true,false):
		meshes += 1
		var id := node.name.left(3)
		if id.is_valid_int():
			sites[id.to_int()] = node.global_position
		var m := node.mesh
		for idx in m.get_surface_count():
			surfaces += 1
			var data := m.surface_get_arrays(idx)
			triangles += int(data[Mesh.ARRAY_INDEX].size()/3.0)
			require(data[Mesh.ARRAY_COLOR] != null,"Missing color: "+node.name)
			var mat := m.surface_get_material(idx) as StandardMaterial3D
			require(mat != null and mat.vertex_color_use_as_albedo,"Missing Tint: "+node.name)
		require(node.global_transform.basis.get_scale().is_equal_approx(Vector3.ONE),"Scale: "+node.name)
	var file := FileAccess.open(ProjectSettings.globalize_path("res://").path_join("../inventario.json"),FileAccess.READ)
	if not file:
		quit(1)
		return
	var manifest: Dictionary = JSON.parse_string(file.get_as_text())
	for site in manifest.sites:
		var p: Array = site.godot_xyz
		var pos: Vector3 = sites.get(int(site.id),Vector3.INF)
		require(pos.distance_to(Vector3(p[0],p[1],p[2]))<0.001,site.model)
	var expected := 0
	for sector in manifest.sectors.values():
		expected += int(sector.objects)
	require(meshes==expected,"Unexpected mesh count")
	for id in 7:
		map.get_node("Camera").set_view(id)
		await process_frame
	print("SP01  sites=",sites.size()," meshes=",meshes," surfaces=",surfaces," triangles=",triangles," errors=",failures)
	quit(int(failures>0))
