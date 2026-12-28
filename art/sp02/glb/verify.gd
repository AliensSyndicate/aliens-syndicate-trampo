extends SceneTree
var failures := 0

func require(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", what)

func _initialize() -> void:
	verify.call_deferred()

func verify() -> void:
	var scene := load("res://SP02.tscn") as PackedScene
	require(scene != null, "Could not load res://SP02.tscn")
	if not scene:
		quit(1)
		return
	var map := scene.instantiate()
	root.add_child(map)
	await process_frame
	await process_frame

	var meshes := 0
	var surfaces := 0
	var triangles := 0
	var landmarks_found := {}
	for node: MeshInstance3D in map.find_children("*", "MeshInstance3D", true, false):
		if node.name.begins_with("Espelho_") or node.name.begins_with("LuzVolumetrica_"):
			continue
		meshes += 1
		if node.name.begins_with("Marco_"):
			landmarks_found[node.name.substr(6)] = node.global_position
		var m := node.mesh
		if m == null:
			continue
		for idx in m.get_surface_count():
			surfaces += 1
			var data := m.surface_get_arrays(idx)
			if data[Mesh.ARRAY_INDEX] != null:
				triangles += int(data[Mesh.ARRAY_INDEX].size() / 3.0)
			require(data[Mesh.ARRAY_TEX_UV] != null, "Missing UV: " + node.name)
			require(data[Mesh.ARRAY_NORMAL] != null, "Missing Normal: " + node.name)

	var file := FileAccess.open("res://inventario.json", FileAccess.READ)
	require(file != null, "Missing inventario.json")
	if file:
		var manifest: Dictionary = JSON.parse_string(file.get_as_text())
		for lm in manifest.landmarks:
			var key: String = lm.key
			require(landmarks_found.has(key), "Missing landmark mesh: " + key)
			if landmarks_found.has(key):
				var p: Array = lm.godot_xyz
				var pos: Vector3 = landmarks_found[key]
				require(pos.distance_to(Vector3(p[0], p[1], p[2])) < 0.05, "Landmark position mismatch: " + key)

	# Verify all 20 Definition-of-Done rendering criteria
	var report: Dictionary = map.checklist_report()
	var passed := 0
	for k in report.keys():
		var ok: bool = report[k]
		require(ok, "Criterion failed: " + k)
		if ok:
			passed += 1

	# Cycle all landmark cameras
	for i in map.views.size():
		map.set_view(i)
		await process_frame

	print("SP02  landmarks=", landmarks_found.size(), " meshes=", meshes, " surfaces=", surfaces, " triangles=", triangles, " criteria=", passed, "/", report.size(), " stats=", map.material_stats, " errors=", failures)
	quit(int(failures > 0))
