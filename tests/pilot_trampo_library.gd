class_name PilotTrampoLibrary
extends SceneTree
## Área piloto renderizada no Godot 4.8 (Mobile renderer) para aprovação artística
## da TRAMPO Texture Library (inspirada em Horizon Chase 2).
##
## NÃO altera nenhuma cena, malha ou textura de produção do jogo.
## Uso:
##   /Applications/Godot.app/Contents/MacOS/Godot --path . --script tests/pilot_trampo_library.gd

const Lib = preload("../world/materials/trampo_library/trampo_texture_library.gd")
const OUT_DIR := "res://art/trampo_texture_library/pilot"

var _world_env: WorldEnvironment
var _sun: DirectionalLight3D
var _road_mat: StandardMaterial3D
var _root3d: Node3D


func _initialize() -> void:
	run.call_deferred()


func _mat(id: String, uv := Vector3(1, 1, 1), tint := Color.WHITE) -> StandardMaterial3D:
	var base := Lib.get_material(id)
	if base == null:
		var fallback := StandardMaterial3D.new()
		fallback.albedo_color = Color.MAGENTA
		return fallback
	var m := base.duplicate(false) as StandardMaterial3D
	m.uv1_scale = uv
	m.albedo_color = tint
	return m


func _box(parent: Node3D, name_: String, size: Vector3, pos: Vector3, mat: Material, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name_
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, name_: String, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, rot_deg := Vector3.ZERO, segs := 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name_
	var mesh := CylinderMesh.new()
	mesh.top_radius = r_top
	mesh.bottom_radius = r_bot
	mesh.height = h
	mesh.radial_segments = segs
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _sphere(parent: Node3D, name_: String, r: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name_
	var mesh := SphereMesh.new()
	mesh.radius = r
	mesh.height = r * 2.0
	mesh.radial_segments = 24
	mesh.rings = 12
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.08, 0.30, 0.72, 1.0)
	sky_mat.sky_horizon_color = Color(0.62, 0.78, 0.92, 1.0)
	sky_mat.sky_curve = 0.20
	sky_mat.ground_bottom_color = Color(0.24, 0.23, 0.22, 1.0)
	sky_mat.ground_horizon_color = Color(0.55, 0.59, 0.66, 1.0)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.76, 0.80, 0.88, 1.0)
	env.ambient_light_sky_contribution = 0.36
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.78
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.56, 0.70, 0.86, 1.0)
	env.fog_depth_begin = 75.0
	env.fog_depth_end = 220.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.15
	env.adjustment_saturation = 1.12

	_world_env = WorldEnvironment.new()
	_world_env.environment = env
	_root3d.add_child(_world_env)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-40, -32, 0)
	_sun.light_color = Color(1.0, 0.90, 0.72, 1.0)
	_sun.light_energy = 1.55
	_sun.shadow_enabled = true
	_sun.shadow_bias = 0.04
	_sun.shadow_normal_bias = 0.9
	_sun.directional_shadow_max_distance = 120.0
	_root3d.add_child(_sun)


func _build_vehicle(pos: Vector3, body_id: String, yaw_deg: float, is_van := false, is_taxi := false) -> void:
	var v := Node3D.new()
	v.position = pos
	v.rotation_degrees = Vector3(0, yaw_deg, 0)
	_root3d.add_child(v)

	var m_body := _mat(body_id)
	var m_glass := _mat("vid_corporativo_ciano")
	var m_tire := _mat("pne_banda_fosca", Vector3(2, 1, 1))
	var m_rim := _mat("met_chapa_galvanizada")
	var m_trim := _mat("bor_parachoque_trim")

	var m_head := StandardMaterial3D.new()
	m_head.albedo_color = Color("fff3c4")
	m_head.emission_enabled = true
	m_head.emission = Color("ffe9a6")
	m_head.emission_energy_multiplier = 1.2

	var m_tail := StandardMaterial3D.new()
	m_tail.albedo_color = Color("e82e24")
	m_tail.emission_enabled = true
	m_tail.emission = Color("ff3b2f")
	m_tail.emission_energy_multiplier = 1.1

	if is_van:
		_box(v, "body", Vector3(2.05, 1.35, 4.6), Vector3(0, 1.02, 0), m_body)
		_box(v, "stripe", Vector3(2.09, 0.24, 4.62), Vector3(0, 0.78, 0), _mat("aut_delivery_vermelho"))
		_box(v, "cab_glass", Vector3(1.88, 0.62, 1.15), Vector3(0, 1.48, -1.65), m_glass)
		_box(v, "bump_f", Vector3(2.12, 0.26, 0.28), Vector3(0, 0.42, -2.30), m_trim)
		_box(v, "bump_r", Vector3(2.12, 0.26, 0.28), Vector3(0, 0.42, 2.30), m_trim)
	else:
		_box(v, "chassis", Vector3(1.86, 0.68, 4.05), Vector3(0, 0.68, 0), m_body)
		_box(v, "cabin", Vector3(1.62, 0.58, 2.15), Vector3(0, 1.28, 0.12), m_body)
		_box(v, "wind_f", Vector3(1.50, 0.48, 0.14), Vector3(0, 1.28, -0.96), m_glass)
		_box(v, "wind_r", Vector3(1.50, 0.48, 0.14), Vector3(0, 1.28, 1.18), m_glass)
		_box(v, "side_g", Vector3(1.65, 0.44, 1.72), Vector3(0, 1.28, 0.10), m_glass)
		_box(v, "bump_f", Vector3(1.92, 0.22, 0.24), Vector3(0, 0.42, -2.02), m_trim)
		_box(v, "bump_r", Vector3(1.92, 0.22, 0.24), Vector3(0, 0.42, 2.02), m_trim)
		if is_taxi:
			_box(v, "taxi_sign", Vector3(0.62, 0.20, 0.26), Vector3(0, 1.66, 0.05), _mat("pla_cone_laranja", Vector3(1, 1, 1), Color("ffd83b")))
		# Lights
		_box(v, "hl_l", Vector3(0.36, 0.18, 0.08), Vector3(-0.62, 0.72, -2.03), m_head)
		_box(v, "hl_r", Vector3(0.36, 0.18, 0.08), Vector3(0.62, 0.72, -2.03), m_head)
		_box(v, "tl_l", Vector3(0.38, 0.18, 0.08), Vector3(-0.62, 0.72, 2.03), m_tail)
		_box(v, "tl_r", Vector3(0.38, 0.18, 0.08), Vector3(0.62, 0.72, 2.03), m_tail)

	# 4 Wheels
	var z_off := 1.45 if is_van else 1.28
	var x_off := 0.98 if is_van else 0.90
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_cyl(v, "tire", 0.36, 0.36, 0.26, Vector3(sx * x_off, 0.36, sz * z_off), m_tire, Vector3(0, 0, 90))
			_cyl(v, "rim", 0.21, 0.21, 0.28, Vector3(sx * x_off, 0.36, sz * z_off), m_rim, Vector3(0, 0, 90))


func _build_tree(pos: Vector3, with_flowers := false, scale_f := 1.0) -> void:
	var t := Node3D.new()
	t.position = pos
	t.scale = Vector3.ONE * scale_f
	_root3d.add_child(t)
	_box(t, "bed", Vector3(2.0, 0.12, 2.0), Vector3(0, 0.26, 0), _mat("veg_terra_roxa", Vector3(2, 2, 1)))
	_cyl(t, "trunk", 0.16, 0.28, 3.0, Vector3(0, 1.7, 0), _mat("mad_casca_tronco", Vector3(1, 2, 1)))
	var leaf_m := _mat("veg_arbusto_flores" if with_flowers else "veg_folhagem_copa", Vector3(2, 2, 1))
	_sphere(t, "crown1", 1.55, Vector3(0, 3.6, 0), leaf_m)
	_sphere(t, "crown2", 1.15, Vector3(-0.9, 3.1, 0.4), leaf_m)
	_sphere(t, "crown3", 1.05, Vector3(0.85, 3.25, -0.35), leaf_m)


func _build_market_stall(pos: Vector3, green := true) -> void:
	var s := Node3D.new()
	s.position = pos
	_root3d.add_child(s)
	var wood := _mat("mad_tabuas_mel", Vector3(2, 1, 1))
	var crate := _mat("mad_caixote_feira", Vector3(1, 1, 1))
	var metal := _mat("met_aco_pintado_ardosia")
	var awning := _mat("tec_toldo_verde_creme" if green else "tec_lona_vermelha_creme", Vector3(2, 1, 1))

	_box(s, "counter", Vector3(3.4, 0.95, 1.3), Vector3(0, 0.68, 0), wood)
	_box(s, "skirt", Vector3(3.44, 0.75, 1.32), Vector3(0, 0.60, 0), awning)
	for sx in [-1.6, 1.6]:
		for sz in [-0.55, 0.55]:
			_cyl(s, "pole", 0.04, 0.04, 2.5, Vector3(sx, 1.45, sz), metal)
	_box(s, "roof", Vector3(3.9, 0.14, 2.1), Vector3(0, 2.75, 0), awning, Vector3(8, 0, 0))
	# Crates, fruit, wicker baskets, cardboard delivery boxes
	_box(s, "crate1", Vector3(0.8, 0.42, 0.6), Vector3(-0.9, 1.36, 0), crate)
	_box(s, "crate2", Vector3(0.8, 0.42, 0.6), Vector3(0.1, 1.36, 0), crate)
	_sphere(s, "fruit1", 0.24, Vector3(-0.95, 1.65, 0), _mat("ali_casca_frutas_feira"))
	_sphere(s, "fruit2", 0.22, Vector3(-0.68, 1.62, 0.12), _mat("ali_casca_frutas_feira"))
	_cyl(s, "basket", 0.34, 0.26, 0.42, Vector3(1.0, 1.36, 0.05), _mat("emb_vime_cesta"))
	_box(s, "deliv1", Vector3(0.7, 0.55, 0.55), Vector3(2.2, 0.48, 0.3), _mat("emb_caixa_delivery"))
	_box(s, "deliv2", Vector3(0.55, 0.45, 0.55), Vector3(2.15, 0.96, 0.3), _mat("emb_papelao_kraft"))


func _build_street_scene() -> void:
	# Road deck (asf_novo main, asf_antigo far lane, asf_desgastado patch)
	_road_mat = _mat("asf_novo", Vector3(4, 14, 1))
	_box(_root3d, "road_main", Vector3(14.0, 0.2, 90.0), Vector3(0, -0.1, -18), _road_mat)
	_box(_root3d, "road_worn", Vector3(4.2, 0.205, 18.0), Vector3(-4.5, -0.1, -4), _mat("asf_desgastado", Vector3(2, 5, 1)))
	_box(_root3d, "road_old", Vector3(14.0, 0.2, 30.0), Vector3(0, -0.1, -78), _mat("asf_antigo", Vector3(4, 6, 1)))

	# Central red Paulista bike lane (ciclofaixa)
	_box(_root3d, "ciclofaixa", Vector3(2.2, 0.02, 100.0), Vector3(0, 0.01, -24), _mat("sin_ciclofaixa_vermelha", Vector3(1, 20, 1)))

	# Painted yellow/white lane dashes & crosswalk zebra
	var m_white := StandardMaterial3D.new()
	m_white.albedo_color = Color("f2ebd9")
	m_white.roughness = 0.72
	for z_dash in range(18, -70, -8):
		_box(_root3d, "dash_l", Vector3(0.18, 0.02, 3.4), Vector3(-4.2, 0.015, z_dash), m_white)
		_box(_root3d, "dash_r", Vector3(0.18, 0.02, 3.4), Vector3(4.2, 0.015, z_dash), m_white)
	for x_z in range(-6, 7, 2):
		_box(_root3d, "zebra", Vector3(0.85, 0.02, 3.6), Vector3(x_z, 0.018, -14.0), m_white)

	# Drainage grate
	_box(_root3d, "grate_l", Vector3(0.9, 0.03, 1.3), Vector3(-6.4, 0.015, -2.5), _mat("mob_grade_bueiro_ferro"))
	_box(_root3d, "grate_r", Vector3(0.9, 0.03, 1.3), Vector3(6.4, 0.015, -10.5), _mat("mob_grade_bueiro_ferro"))

	# Rubber speedbump
	_box(_root3d, "bump", Vector3(5.6, 0.12, 0.9), Vector3(-4.1, 0.05, -22.0), _mat("bor_lombada_amarela", Vector3(3, 1, 1)))

	# Kerbs (meio-fio amarelo/branco)
	_box(_root3d, "kerb_l", Vector3(0.42, 0.22, 100.0), Vector3(-7.21, 0.11, -24), _mat("sin_meio_fio_amarelo", Vector3(26, 1, 1)))
	_box(_root3d, "kerb_r", Vector3(0.42, 0.22, 100.0), Vector3(7.21, 0.11, -24), _mat("sin_meio_fio_amarelo", Vector3(26, 1, 1)))

	# Left Sidewalk (Av. Paulista wave pedra portuguesa + yellow tactile strip)
	_box(_root3d, "walk_l", Vector3(9.5, 0.22, 100.0), Vector3(-12.15, 0.11, -24), _mat("cal_pedra_portuguesa_ondas", Vector3(3, 28, 1)))
	_box(_root3d, "tactile_l", Vector3(0.55, 0.23, 100.0), Vector3(-8.1, 0.115, -24), _mat("cal_piso_tatil_alerta", Vector3(1, 50, 1)))

	# Right Sidewalk (Historic Centro arcos + concrete slabs + park lawn square)
	_box(_root3d, "walk_r", Vector3(9.5, 0.22, 100.0), Vector3(12.15, 0.11, -24), _mat("cal_pedra_portuguesa_arcos", Vector3(3, 28, 1)))
	_box(_root3d, "plaza_r", Vector3(16.0, 0.22, 34.0), Vector3(24.5, 0.11, -18), _mat("cal_placas_concreto_sp", Vector3(4, 9, 1)))
	_box(_root3d, "lawn_r", Vector3(10.0, 0.24, 16.0), Vector3(20.5, 0.12, -16), _mat("veg_grama_parque", Vector3(3, 5, 1)))
	_box(_root3d, "tactile_r", Vector3(0.55, 0.23, 100.0), Vector3(8.1, 0.115, -24), _mat("cal_piso_tatil_alerta", Vector3(1, 50, 1)))

	# LEFT SIDE: Modern Paulista glass tower + Commercial storefront + Concrete viaduct overpass
	_box(_root3d, "bldg_l_ground", Vector3(10.0, 4.4, 22.0), Vector3(-21.8, 2.4, -4), _mat("fac_comercio_porta_aco", Vector3(3, 1, 1)))
	_box(_root3d, "bldg_l_tower", Vector3(10.0, 26.0, 22.0), Vector3(-21.8, 17.6, -4), _mat("fac_paulista_vidro", Vector3(3, 4, 1)))
	_box(_root3d, "bldg_l_plinth", Vector3(10.6, 1.0, 22.6), Vector3(-21.8, 0.7, -4), _mat("con_cimento_queimado", Vector3(4, 1, 1)))

	# Mid-century Art Deco building behind left tower
	_box(_root3d, "bldg_l2", Vector3(12.0, 20.0, 20.0), Vector3(-22.5, 10.2, -29), _mat("fac_centro_art_deco", Vector3(2, 4, 1)))
	_box(_root3d, "bldg_l2_trim", Vector3(12.4, 1.4, 20.4), Vector3(-22.5, 20.9, -29), _mat("reb_creme_neoclassico", Vector3(3, 1, 1)))
	_sphere(_root3d, "dome_patina", 4.6, Vector3(-22.5, 21.8, -29), _mat("met_patina_verde_cobre", Vector3(2, 2, 1)))

	# RIGHT SIDE: Bixiga colorful sobrado + Historic brick building + Commercial shop windows
	_box(_root3d, "bldg_r_shop", Vector3(10.0, 4.2, 14.0), Vector3(22.0, 2.3, -2), _mat("vid_vitrine_comercial", Vector3(3, 1, 1)))
	_box(_root3d, "bldg_r_sobrado", Vector3(10.0, 9.0, 14.0), Vector3(22.0, 8.9, -2), _mat("fac_sobrado_bixiga", Vector3(2, 2, 1)))
	_box(_root3d, "bldg_r_sobrado_roof", Vector3(10.3, 0.45, 14.3), Vector3(22.0, 13.62, -2), _mat("con_cimento_queimado", Vector3(3, 3, 1)))
	_box(_root3d, "bldg_l_tower_roof", Vector3(10.3, 0.6, 22.3), Vector3(-21.8, 30.9, -4), _mat("con_cimento_queimado", Vector3(3, 5, 1)))
	_box(_root3d, "bldg_r_brick", Vector3(10.0, 13.0, 16.0), Vector3(22.0, 6.7, -34), _mat("tij_terracota_historico", Vector3(3, 3, 1)))
	_box(_root3d, "bldg_r_salmon", Vector3(10.0, 18.0, 16.0), Vector3(22.0, 9.2, -52), _mat("reb_ocre_salmao_sp", Vector3(3, 3, 1)))
	_box(_root3d, "wall_cobogo", Vector3(0.4, 2.8, 12.0), Vector3(15.2, 1.6, -26), _mat("vid_cobogo_vidro", Vector3(3, 1, 1)))
	_box(_root3d, "wall_block", Vector3(0.5, 2.4, 8.0), Vector3(-16.0, 1.4, -44), _mat("blo_concreto_aparente", Vector3(2, 1, 1)))

	# Concrete viaduct overpass crossing in midground
	_box(_root3d, "viaduto_deck", Vector3(54.0, 1.8, 9.0), Vector3(0, 11.2, -46), _mat("con_viaduto", Vector3(8, 1, 1)))
	_box(_root3d, "viaduto_rail", Vector3(54.0, 1.0, 0.25), Vector3(0, 12.6, -41.6), _mat("met_aco_pintado_ardosia", Vector3(12, 1, 1)))
	_cyl(_root3d, "viaduto_pil_l", 1.1, 1.2, 10.6, Vector3(-10.0, 5.4, -46), _mat("con_viaduto", Vector3(2, 3, 1)))
	_cyl(_root3d, "viaduto_pil_r", 1.1, 1.2, 10.6, Vector3(10.0, 5.4, -46), _mat("con_viaduto", Vector3(2, 3, 1)))
	_box(_root3d, "util_box", Vector3(1.1, 1.6, 0.8), Vector3(-10.0, 1.0, -25.0), _mat("met_chapa_galvanizada"))
	_box(_root3d, "rust_dump", Vector3(2.0, 1.2, 1.3), Vector3(-14.2, 0.82, -32.0), _mat("met_oxidado_estilizado"))

	# Streetlights + SP blue street sign
	for pz in [-4.0, -24.0]:
		for sx in [-8.8, 8.8]:
			_cyl(_root3d, "pole", 0.08, 0.11, 7.2, Vector3(sx, 3.8, pz), _mat("met_aco_pintado_ardosia"))
			_box(_root3d, "arm", Vector3(1.8 * (-1.0 if sx > 0 else 1.0), 0.12, 0.12), Vector3(sx + (-0.9 if sx > 0 else 0.9), 7.3, pz), _mat("met_aco_pintado_ardosia"))
			_box(_root3d, "lamp", Vector3(0.55, 0.18, 0.3), Vector3(sx + (-1.6 if sx > 0 else 1.6), 7.2, pz), _mat("pla_abs_cinza"))
	_box(_root3d, "sign_sp", Vector3(1.4, 0.72, 0.08), Vector3(-8.2, 3.4, -12.8), _mat("sin_placa_rua_sp"))

	# Market stalls, bench, cones, recycling bin, tarp
	_build_market_stall(Vector3(11.4, 0.0, -4.5), true)
	_build_market_stall(Vector3(11.4, 0.0, -10.5), false)
	_box(_root3d, "bench", Vector3(0.65, 0.48, 2.2), Vector3(-10.8, 0.46, -8.5), _mat("mad_escura_verniz"))
	_box(_root3d, "bin", Vector3(0.75, 1.05, 0.75), Vector3(-10.6, 0.74, -13.0), _mat("pla_lixeira_azul"))
	for cz in [-11.5, -13.2, -15.0]:
		_cyl(_root3d, "cone", 0.05, 0.24, 0.65, Vector3(-6.0, 0.32, cz), _mat("pla_cone_laranja"))
	_box(_root3d, "tarp_cargo", Vector3(2.4, 1.6, 3.6), Vector3(-11.4, 1.02, -32.0), _mat("tec_lona_caminhao"))
	# Stylized pedestrian silhouette accent wearing urban denim
	_cyl(_root3d, "npc_jeans", 0.22, 0.24, 0.9, Vector3(9.4, 0.66, -1.5), _mat("tec_jeans_urbano"))
	_cyl(_root3d, "npc_top", 0.24, 0.22, 0.6, Vector3(9.4, 1.38, -1.5), _mat("aut_delivery_vermelho"))
	_sphere(_root3d, "npc_head", 0.19, Vector3(9.4, 1.88, -1.5), _mat("reb_creme_neoclassico"))

	# Trees
	_build_tree(Vector3(-12.2, 0.0, -18.0), false, 1.15)
	_build_tree(Vector3(18.5, 0.0, -12.0), true, 1.25)
	_build_tree(Vector3(21.5, 0.0, -21.0), false, 1.05)

	# Vehicles (HC2 "painted metal" showcase)
	_build_vehicle(Vector3(-3.8, 0.0, 0.5), "aut_taxi_marigold", 0.0, false, true)
	_build_vehicle(Vector3(3.6, 0.0, -9.5), "aut_coupe_azul_metalico", 180.0, false, false)
	_build_vehicle(Vector3(3.6, 0.0, 2.5), "aut_van_branco_perola", 180.0, true, false)


func _build_material_swatch_rack() -> Node3D:
	var rack := Node3D.new()
	rack.position = Vector3(0, 0, 82.0)
	_root3d.add_child(rack)
	var floor_m := _mat("cal_placas_concreto_sp", Vector3(12, 8, 1))
	_box(rack, "stage", Vector3(36, 0.2, 20), Vector3(0, -0.1, 0), floor_m)
	var hero_ids := [
		"asf_novo", "asf_desgastado", "asf_molhado", "con_viaduto", "reb_ocre_salmao_sp",
		"tij_terracota_historico", "cal_pedra_portuguesa_ondas", "cal_pedra_portuguesa_arcos",
		"mad_tabuas_mel", "met_patina_verde_cobre", "aut_taxi_marigold", "aut_coupe_azul_metalico",
		"pne_banda_fosca", "veg_grama_parque", "veg_terra_roxa", "tec_toldo_verde_creme",
		"emb_caixa_delivery", "sin_ciclofaixa_vermelha",
	]
	var cols := 6
	for i in hero_ids.size():
		var rr := i / cols
		var cc := i % cols
		var x := (cc - 2.5) * 3.1
		var y := 1.4 + (2 - rr) * 2.5
		_sphere(rack, "sw_" + hero_ids[i], 0.92, Vector3(x, y, 0), _mat(hero_ids[i]))
	return rack


func _set_rain_mode(enabled: bool) -> void:
	if enabled:
		_road_mat = _mat("asf_molhado", Vector3(4, 14, 1))
		(_root3d.get_node("road_main") as MeshInstance3D).material_override = _road_mat
		var sky := _world_env.environment.sky.sky_material as ProceduralSkyMaterial
		sky.sky_top_color = Color(0.24, 0.30, 0.40, 1.0)
		sky.sky_horizon_color = Color(0.56, 0.62, 0.70, 1.0)
		_world_env.environment.ambient_light_energy = 0.78
		_world_env.environment.fog_light_color = Color(0.52, 0.58, 0.66, 1.0)
		_sun.light_energy = 0.85
		_sun.light_color = Color(0.84, 0.90, 1.0, 1.0)
	else:
		_road_mat = _mat("asf_novo", Vector3(4, 14, 1))
		(_root3d.get_node("road_main") as MeshInstance3D).material_override = _road_mat
		var sky := _world_env.environment.sky.sky_material as ProceduralSkyMaterial
		sky.sky_top_color = Color(0.08, 0.30, 0.72, 1.0)
		sky.sky_horizon_color = Color(0.62, 0.78, 0.92, 1.0)
		_world_env.environment.ambient_light_energy = 0.65
		_world_env.environment.fog_light_color = Color(0.56, 0.70, 0.86, 1.0)
		_sun.light_energy = 1.55
		_sun.light_color = Color(1.0, 0.90, 0.72, 1.0)


func _snap(cam: Camera3D, pos: Vector3, target: Vector3, filename: String) -> void:
	cam.position = pos
	cam.look_at(target)
	for i in 12:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	var full := ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
	img.save_png(full)
	print("SAVED ", filename, " (", img.get_width(), "x", img.get_height(), ")")


func run() -> void:
	print("SUITE begins PilotTrampoLibrary")
	Lib.clear_cache()
	Lib.ensure_loaded()
	print("Loaded ", Lib.ids().size(), " materials across ", Lib.categories().size(), " categories")

	_root3d = Node3D.new()
	root.add_child(_root3d)
	_build_environment()
	_build_street_scene()
	_build_material_swatch_rack()

	var cam := Camera3D.new()
	cam.fov = 56.0
	cam.far = 400.0
	cam.current = true
	_root3d.add_child(cam)

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	if DisplayServer.get_name() != "headless":
		# 1. Rear chase gameplay camera (matches Paulista gameplay feel)
		await _snap(cam, Vector3(-3.0, 4.2, 10.5), Vector3(0.0, 1.8, -22.0), "01_piloto_rua_paulista.png")
		# 2. Elevated diorama 3/4 view showing all 15 material categories
		await _snap(cam, Vector3(24.0, 18.0, 18.0), Vector3(-2.0, 4.0, -18.0), "02_piloto_diorama_esquina.png")
		# 3. Rain / Wet asphalt mode
		_set_rain_mode(true)
		await _snap(cam, Vector3(-3.0, 4.2, 10.5), Vector3(0.0, 1.8, -22.0), "03_piloto_chuva_molhado.png")
		_set_rain_mode(false)
		# 4. Close-up Material Swatch Rack inside Godot 4.8 Mobile lighting
		await _snap(cam, Vector3(0.0, 4.4, 96.5), Vector3(0.0, 3.8, 82.0), "04_piloto_close_materiais.png")
	else:
		for i in 6:
			await process_frame
		print("HEADLESS mode: scene verified (no screenshots)")

	print("[pilot-perf] draws=%d vram=%.1fMB ram=%.1fMB tris=%d" % [
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
	])
	print("SUITE ends")
	quit(0)
