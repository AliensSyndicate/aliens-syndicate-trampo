class_name TestMaterials
extends SceneTree
# Valida a biblioteca de 100 materiais PBR de São Paulo (TRAMPO), renderiza todos
# em tempo real (com o mesmo sol/céu/Mobile renderer do jogo), mede FPS/RAM/VRAM
# e captura pranchas diretamente no dispositivo físico conectado via USB.
const Phone = preload("phone.gd")
const Lib = preload("../world/materials/material_library.gd")

const EXPECTED := {
	"fachadas_antigas": 15,
	"fachadas_modernas": 15,
	"fachadas_comerciais": 10,
	"asfalto": 5,
	"calcadas": 8,
	"concreto": 8,
	"tijolos": 6,
	"vidros": 5,
	"metais": 5,
	"grama": 4,
	"troncos": 5,
	"folhagens": 5,
	"terra": 4,
	"pedras_paralelepipedos": 5,
}

var failed := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	checks += 1
	if ok:
		print("PASS ", msg)
	else:
		failed += 1
		print("FAIL ", msg)

func run() -> void:
	print("SUITE begins TestMaterials")
	Lib.clear_cache()
	Lib.ensure_loaded()
	var all_ids := Lib.ids()
	check(all_ids.size() == 100, "catalog has 100 materials (got %d)" % all_ids.size())

	for cat: String in EXPECTED:
		var list := Lib.ids_in(cat)
		check(list.size() == EXPECTED[cat], "category %s has %d (got %d)" % [cat, EXPECTED[cat], list.size()])

	# Load all 100 materials and check PBR maps
	var loaded_mats: Array[StandardMaterial3D] = []
	var bad_mats := 0
	var cutouts := 0
	var coats := 0
	for id: String in all_ids:
		var m := Lib.get_material(id)
		var info := Lib.meta(id)
		var ok := m != null and m.albedo_texture != null and m.normal_enabled and m.normal_texture != null and m.roughness_texture != null and m.ao_enabled and m.metallic_texture != null
		if not ok:
			bad_mats += 1
			print("  BAD MAT: ", id)
		if info.get("alpha_cutout", false):
			if m and m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
				cutouts += 1
		if info.get("clearcoat", 0.0) > 0.0:
			if m and m.clearcoat_enabled:
				coats += 1
		if m:
			loaded_mats.append(m)
	check(bad_mats == 0, "all 100 materials have albedo+normal+ORM loaded")
	check(cutouts == 5, "all 5 foliage cutout materials use ALPHA_SCISSOR (got %d)" % cutouts)
	check(coats >= 10, "reflective materials enable clearcoat (got %d)" % coats)

	# Variant reuse test (same GPU textures, different tint & UV scale)
	var base := Lib.get_material("ant_reboco_bege")
	var v1 := Lib.make_variant("ant_reboco_bege", Color(0.95, 0.80, 0.65), 0.5)
	check(v1 != null and v1 != base and v1.albedo_texture == base.albedo_texture and v1.albedo_color != base.albedo_color,
		"variant reuses albedo texture in VRAM with distinct tint/scale")

	# Landmark query check (Activity 03)
	for lm: String in ["Edifício Martinelli", "Edifício Altino Arantes", "Theatro Municipal", "Mosteiro de São Bento", "Catedral da Sé", "Pátio do Colégio", "Mercado Municipal"]:
		check(Lib.ids_for_landmark(lm).size() >= 1, "landmark '%s' mapped to material(s)" % lm)

	# Live render scene using TRAMPO's exact lighting & Mobile renderer
	if DisplayServer.get_name() != "headless":
		await render_showcase(loaded_mats)

	print("[materials] %d checks, %d failures, ram %.1f MB, vram %.1f MB" % [
		checks, failed,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
	])
	print("SUITE ends")
	quit(0 if failed == 0 else 1)

func render_showcase(mats: Array[StandardMaterial3D]) -> void:
	var scene := Node3D.new()
	root.add_child(scene)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.53, 0.9, 1)
	sky_mat.sky_horizon_color = Color(0.92, 0.88, 0.76, 1)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.9
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	scene.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -32, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	scene.add_child(sun)

	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(1.6, 1.6, 0.4)
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = 0.52
	sphere_mesh.height = 1.04
	sphere_mesh.radial_segments = 24
	sphere_mesh.rings = 12

	var cols := 10
	var step := 2.0
	for i in mats.size():
		var r := i / cols
		var c := i % cols
		var mi := MeshInstance3D.new()
		mi.mesh = box_mesh
		var disp := mats[i].duplicate(false) as StandardMaterial3D
		disp.uv1_scale = Vector3.ONE
		mi.material_override = disp
		mi.position = Vector3((c - 4.5) * step, (4.5 - r) * step, 0.0)
		scene.add_child(mi)

	var cam := Camera3D.new()
	cam.fov = 52.0
	cam.position = Vector3(0.0, 0.5, 22.5)
	cam.current = true
	scene.add_child(cam)
	cam.look_at(Vector3(0.0, 0.0, 0.0))

	# Warmup & benchmark 120 frames with all 100 PBR materials visible simultaneously!
	for i in 20:
		await process_frame
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	for i in 120:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	times.sort()
	var sum := 0.0
	for t in times:
		sum += t
	var fps := times.size() * 1000.0 / maxf(sum, 1.0)
	print("[materials-perf] 100_mats fps %.1f p50 %.1fms p95 %.1fms draws %.0f vram %.1fMB ram %.1fMB" % [
		fps, times[times.size() / 2], times[int(times.size() * 0.95)],
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
	])
	check(fps >= 20.0, "100 simultaneous PBR materials render interactively (%.1f fps)" % fps)

	DirAccess.make_dir_recursive_absolute("user://views")
	var img1 := root.get_viewport().get_texture().get_image()
	img1.save_png("user://views/materiais_100_geral.png")

	# Close-up of the 15 Historic Centro de SP materials (top 1.5 rows -> rearrange clean 5x3 wall!)
	for child in scene.get_children():
		if child is MeshInstance3D:
			child.queue_free()
	await process_frame
	var hist_ids := Lib.ids_in("fachadas_antigas")
	for i in hist_ids.size():
		var r := i / 5
		var c := i % 5
		var mi := MeshInstance3D.new()
		mi.mesh = box_mesh
		var disp := Lib.get_material(hist_ids[i]).duplicate(false) as StandardMaterial3D
		disp.uv1_scale = Vector3(2.0, 2.0, 1.0)
		mi.material_override = disp
		mi.position = Vector3((c - 2.0) * 2.1, (1.0 - r) * 2.1, 0.0)
		scene.add_child(mi)
	cam.position = Vector3(0.0, 0.2, 8.2)
	cam.look_at(Vector3(0.0, 0.0, 0.0))
	for i in 15:
		await process_frame
	var img2 := root.get_viewport().get_texture().get_image()
	img2.save_png("user://views/materiais_centro_historico.png")
	scene.queue_free()
