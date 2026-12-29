class_name TestSidewalkPicks
extends SceneTree
# Captura 3 prints reais na Avenida Paulista (no Samsung Galaxy S10 conectado via USB)
# mostrando cada uma das 3 opções de calçada para escolha visual do usuário.

const SurfaceMats = preload("../world/materials/city_surface_materials.gd")

const OPTIONS := [
	["calcada_1_paulista", "res://world/materials/textures/calcadas/calcada_opcao_1_paulista_albedo.png"],
	["calcada_2_portuguesa", "res://world/materials/textures/calcadas/calcada_opcao_2_portuguesa_albedo.png"],
	["calcada_3_geometrica", "res://world/materials/textures/calcadas/calcada_opcao_3_geometrica_albedo.png"],
]

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	print("SUITE begins TestSidewalkPicks")
	preload("../services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var tour: Node3D = current_scene.get_node("Tour")
	var cam := tour.get_node("Camera") as Camera3D
	var roads_mat := SurfaceMats.roads()
	tour.set_physics_process(false)
	for i in 20:
		await process_frame

	# Position camera close along Paulista sidewalk for unmistakable clarity!
	var q := PhysicsRayQueryParameters3D.create(Vector3(-120, 120, 922), Vector3(-120, -40, 922), 1)
	var hit: Dictionary = current_scene.get_world_3d().direct_space_state.intersect_ray(q)
	var base: Vector3 = hit.position if not hit.is_empty() else Vector3(-120, 46, 922)
	cam.position = base + Vector3(11.5, 4.4, -2.5)
	cam.look_at(base + Vector3(28.0, 0.2, 11.5))

	DirAccess.make_dir_recursive_absolute("user://views")
	for opt: Array in OPTIONS:
		var id: String = opt[0]
		var tex: Texture2D = load(opt[1])
		roads_mat.set_shader_parameter("tex_walk_paul", tex)
		roads_mat.set_shader_parameter("tex_walk_hist", tex)
		for i in 12:
			await process_frame
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("user://views/%s.png" % id)
		print("PASS captured ", id)

	print("SUITE ends")
	quit(0)
