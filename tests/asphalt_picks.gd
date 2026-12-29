class_name TestAsphaltPicks
extends SceneTree
# Captura 3 prints reais com a câmera de gameplay (logo atrás do hatch amarelo na Av. Paulista)
# no Samsung Galaxy S10 conectado via USB, comparando os 3 asfaltos reais CC0 (Poly Haven).

const SurfaceMats = preload("../world/materials/city_surface_materials.gd")

const OPTIONS := [
	[
		"asfalto_real_1_fino",
		"res://world/materials/textures/asfalto/asfalto_real_1_fino_albedo.png",
		"res://world/materials/textures/asfalto/asfalto_real_1_fino_normal.png",
	],
	[
		"asfalto_real_2_urbano",
		"res://world/materials/textures/asfalto/asfalto_real_2_urbano_albedo.png",
		"res://world/materials/textures/asfalto/asfalto_real_2_urbano_normal.png",
	],
	[
		"asfalto_real_3_grosso",
		"res://world/materials/textures/asfalto/asfalto_real_3_grosso_albedo.png",
		"res://world/materials/textures/asfalto/asfalto_real_3_grosso_normal.png",
	],
]

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	print("SUITE begins TestAsphaltPicks")
	preload("../services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var tour: Node3D = current_scene.get_node("Tour")
	var roads_mat := SurfaceMats.roads()
	# Let gameplay settle cleanly with the hatch, traffic, pedestrians and Paulista sun
	for i in 35:
		await process_frame
	tour.set_physics_process(false)

	DirAccess.make_dir_recursive_absolute("user://views")
	for opt: Array in OPTIONS:
		var id: String = opt[0]
		roads_mat.set_shader_parameter("tex_asphalt", load(opt[1]))
		roads_mat.set_shader_parameter("nor_asphalt", load(opt[2]))
		for i in 12:
			await process_frame
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("user://views/%s.png" % id)
		print("PASS captured ", id, " px=", img.get_pixel(img.get_width() / 2, int(img.get_height() * 0.80)))

	print("SUITE ends")
	quit(0)
