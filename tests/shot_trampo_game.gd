class_name ShotTrampoGame
extends SceneTree
## Captura prints reais do jogo TRAMPO no Mac (Godot 4.8 Metal 4.0 Forward Mobile)
## após a aplicação da TRAMPO Texture Library inspirada em Horizon Chase 2.
##
## Uso:
##   /Applications/Godot.app/Contents/MacOS/Godot --path . --resolution 1280x720 --script tests/shot_trampo_game.gd

const OUT_DIR := "res://art/trampo_texture_library/in_game"


func _initialize() -> void:
	run.call_deferred()


func _wait_frames(n: int) -> void:
	for i in n:
		await process_frame


func _street_line(net: Resource, street_name: String, structure: String) -> PackedVector3Array:
	var line := PackedVector3Array()
	if not net:
		return line
	for e in net.edges:
		if e.name == street_name and e.structure == structure:
			var piece: PackedVector3Array = e.path
			if not line.is_empty() and line[-1].distance_to(piece[0]) > 1.0:
				break
			line.append_array(piece)
	return line


func _hide_pause_menu() -> void:
	var huds := current_scene.find_children("*", "Control", true, false).filter(func(c): return "menu" in c and "board" in c)
	for h in huds:
		if is_instance_valid(h.menu):
			h.menu.visible = false
	var tour: Node3D = current_scene.get_node_or_null("Tour")
	if tour:
		tour.paused = false
		tour.menu = false


func _snap(filename: String) -> void:
	_hide_pause_menu()
	await _wait_frames(18)
	var img := root.get_viewport().get_texture().get_image()
	var full := ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
	img.save_png(full)
	print("SAVED ", filename, " (", img.get_width(), "x", img.get_height(), ")")


func _move_to_edge(tour: Node3D, car: CharacterBody3D, cam: Camera3D, street_name: String, structure: String, t_frac: float, cam_lift := 4.4, cam_back := 9.0) -> void:
	var line := _street_line(tour.network, street_name, structure)
	if line.size() < 2:
		print("WARN edge not found: ", street_name, " / ", structure)
		return
	var idx := clampi(int((line.size() - 1) * t_frac), 0, line.size() - 2)
	var p := line[idx]
	var next_p := line[idx + 1]
	var dir := Vector2(next_p.x - p.x, next_p.z - p.z).normalized()
	await _move_to(tour, car, cam, Vector2(p.x, p.z), Vector2(p.x + dir.x * 40.0, p.z + dir.y * 40.0), cam_lift, cam_back)


func _move_to(tour: Node3D, car: CharacterBody3D, cam: Camera3D, from_xz: Vector2, look_xz: Vector2, cam_lift := 4.4, cam_back := 9.0) -> void:
	var dir := (look_xz - from_xz).normalized()
	var q := PhysicsRayQueryParameters3D.create(Vector3(from_xz.x, 140.0, from_xz.y), Vector3(from_xz.x, -40.0, from_xz.y), 1)
	var ground_y := 20.0
	if tour.network and tour.network.has_method("relief_height"):
		ground_y = float(tour.network.relief_height(from_xz.x, from_xz.y))
	car.position = Vector3(from_xz.x, ground_y + 1.0, from_xz.y)
	if tour.stream:
		tour.stream.arrive(PackedVector3Array([car.position]))
	await _wait_frames(35)
	var hit: Dictionary = current_scene.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		ground_y = hit.position.y
	car.position = Vector3(from_xz.x, ground_y + 0.55, from_xz.y)
	car.rotation = Vector3(0.0, atan2(-dir.x, -dir.y), 0.0)
	var cam_pos := Vector3(from_xz.x - dir.x * cam_back, ground_y + cam_lift, from_xz.y - dir.y * cam_back)
	cam.position = cam_pos
	cam.look_at(Vector3(from_xz.x + dir.x * 32.0, ground_y + 1.2, from_xz.y + dir.y * 32.0))


func run() -> void:
	print("SUITE begins ShotTrampoGame")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	preload("../services/scene_router.gd").unlocked = true
	var err := change_scene_to_file("res://scenes/game.tscn")
	if err != OK:
		print("FAIL could not load game.tscn: ", error_string(err))
		quit(1)
		return
	await scene_changed
	var tour: Node3D = current_scene.get_node("Tour")
	var car: CharacterBody3D = tour.car
	var cam := tour.get_node("Camera") as Camera3D
	tour.paused = false
	tour.menu = false
	await _wait_frames(45)
	_hide_pause_menu()

	# 1. Exact gameplay start view (Centro / Martins Fontes spawn)
	await _snap("01_jogo_paulista_inicio.png")

	# Measure real Mac FPS
	var t0 := Time.get_ticks_usec()
	await _wait_frames(60)
	var dt_ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("[mac-perf] fps=%.1f draws=%d vram=%.1fMB ram=%.1fMB tris=%d" % [
		60000.0 / maxf(dt_ms, 1.0),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
	])

	# Freeze player physics and tour camera override so we can frame exact road centerlines
	tour.set_physics_process(false)
	tour.set_process(false)

	# 2. Avenida Paulista exact centerline (ciclofaixa + wave pedra portuguesa + modern towers)
	await _move_to_edge(tour, car, cam, "Avenida Paulista", "solo", 0.45, 4.6, 9.2)
	await _snap("02_jogo_paulista_perto.png")

	# 3. Avenida Paulista — Rain / Wet asphalt puddles
	RenderingServer.global_shader_parameter_set("street_wet", 1.0)
	var env_node := current_scene.get_node_or_null("World") as WorldEnvironment
	var sun_node := current_scene.get_node_or_null("Sun") as DirectionalLight3D
	if sun_node:
		sun_node.light_energy = 1.05
		sun_node.light_color = Color(0.84, 0.90, 1.0)
	if env_node and env_node.environment and env_node.environment.sky:
		var sm := env_node.environment.sky.sky_material as ProceduralSkyMaterial
		if sm:
			sm.sky_top_color = Color(0.26, 0.34, 0.46)
			sm.sky_horizon_color = Color(0.58, 0.64, 0.72)
	await _snap("05_jogo_chuva_paulista.png")

	# Restore sunny morning lighting
	RenderingServer.global_shader_parameter_set("street_wet", 0.0)
	if sun_node:
		sun_node.light_energy = 1.85
		sun_node.light_color = Color(1.0, 0.91, 0.74)
	if env_node and env_node.environment and env_node.environment.sky:
		var sm := env_node.environment.sky.sky_material as ProceduralSkyMaterial
		if sm:
			sm.sky_top_color = Color(0.08, 0.28, 0.68)
			sm.sky_horizon_color = Color(0.56, 0.72, 0.88)

	# 4. Viaduto do Chá exact centerline
	await _move_to_edge(tour, car, cam, "Viaduto do Chá", "viaduto", 0.35, 4.6, 9.5)
	await _snap("03_jogo_viaduto_do_cha.png")

	# 5. Praça da Sé (arc pedra portuguesa + Catedral da Sé + palm trees)
	await _move_to(tour, car, cam, Vector2(468.0, 188.0), Vector2(525.0, 196.0), 4.8, 10.5)
	await _snap("04_jogo_praca_da_se.png")

	print("SUITE ends")
	quit(0)
