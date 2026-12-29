class_name TestTexturedCity
extends SceneTree
# Captura screenshots reais da cidade jogável (com ruas, calçadas, prédios e árvores
# texturizados) no dispositivo físico conectado via USB e mede FPS/RAM/VRAM reais.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	print("SUITE begins TestTexturedCity")
	preload("../services/scene_router.gd").unlocked = true
	var err := change_scene_to_file("res://scenes/game.tscn")
	if err != OK:
		print("FAIL change_scene_to_file failed: ", error_string(err))
		print("SUITE ends")
		quit(1)
		return
	await scene_changed
	var tour: Node3D = current_scene.get_node("Tour")
	var car: CharacterBody3D = tour.car
	var cam := tour.get_node("Camera") as Camera3D
	tour.paused = false
	for i in 30:
		await process_frame
	print("PASS game scene loaded with textured city")

	# Measure real FPS driving on Avenida Paulista (default start)
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	for i in 90:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	times.sort()
	var sum := 0.0
	for t in times:
		sum += t
	var fps := times.size() * 1000.0 / maxf(sum, 1.0)
	print("[city-tex-perf] paulista fps %.1f p50 %.1fms p95 %.1fms draws %.0f vram %.1fMB ram %.1fMB" % [
		fps, times[times.size() / 2], times[int(times.size() * 0.95)],
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
	])
	print("PASS textured city FPS measured (%.1f fps)" % fps)

	if DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute("user://views")
		# 1. Start view (Avenida Paulista street level, real gameplay camera)
		var img1 := root.get_viewport().get_texture().get_image()
		img1.save_png("user://views/jogo_paulista_texturizada.png")
		print("PASS captured jogo_paulista_texturizada.png")

		# 2. Street-level Centro Histórico (Opção 2: Pedra Portuguesa em Ondas)
		tour.set_physics_process(false)
		await _snap(tour, car, cam, Vector2(316, -248), Vector2(342, -210), "user://views/jogo_centro_texturizado.png")
		# 3. Street-level Avenida Paulista (Opção 1: Paulista Moderna)
		await _snap(tour, car, cam, Vector2(-120, 922), Vector2(80, 922), "user://views/jogo_paulista_predios.png")
		tour.set_physics_process(true)

	print("SUITE ends")
	quit(0)

func _snap(tour: Node3D, car: CharacterBody3D, cam: Camera3D, from_xz: Vector2, look_xz: Vector2, out_path: String) -> void:
	var y_from: float = tour.network.relief_height(from_xz.x, from_xz.y) if tour.network.has_method("relief_height") else 20.0
	var dir := (look_xz - from_xz).normalized()
	var pos := Vector3(from_xz.x, y_from + 4.0, from_xz.y)
	# Raycast down to real road height!
	var q := PhysicsRayQueryParameters3D.create(Vector3(from_xz.x, 120, from_xz.y), Vector3(from_xz.x, -40, from_xz.y), 1)
	var hit: Dictionary = current_scene.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		pos = hit.position + Vector3.UP * 2.2
	car.position = pos - Vector3.UP * 1.4
	if tour.stream:
		tour.stream.arrive(PackedVector3Array([car.position]))
	for i in 25:
		await process_frame
	# Re-raycast after streaming finishes loading sector collision
	var hit2: Dictionary = current_scene.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit2.is_empty():
		pos = hit2.position + Vector3.UP * 3.6
	cam.position = pos
	cam.look_at(pos + Vector3(dir.x * 40.0, -1.5, dir.y * 40.0))
	for i in 25:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out_path)
	print("PASS captured ", out_path)
