class_name CitySurfaceMaterials
extends RefCounted
## Materiais PBR compartilhados aplicados diretamente sobre as malhas existentes
## de ruas, calçadas, prédios e árvores, sem alterar geometria, colisão,
## topografia, malha viária ou regras de gameplay.

static var _roads: ShaderMaterial
static var _buildings: ShaderMaterial
static var _props: ShaderMaterial

static func roads() -> ShaderMaterial:
	if _roads:
		return _roads
	_roads = ShaderMaterial.new()
	_roads.shader = load("res://world/materials/city_roads.gdshader")
	_roads.set_shader_parameter("tex_asphalt", load("res://world/materials/textures/asfalto/asfalto_real_1_fino_albedo.png"))
	_roads.set_shader_parameter("nor_asphalt", load("res://world/materials/textures/asfalto/asfalto_real_1_fino_normal.png"))
	_roads.set_shader_parameter("tex_walk_hist", load("res://world/materials/textures/calcadas/calcada_opcao_2_portuguesa_albedo.png"))
	_roads.set_shader_parameter("nor_walk_hist", load("res://world/materials/textures/calcadas/calcada_opcao_2_portuguesa_normal.png"))
	_roads.set_shader_parameter("tex_walk_paul", load("res://world/materials/textures/calcadas/calcada_opcao_1_paulista_albedo.png"))
	_roads.set_shader_parameter("nor_walk_paul", load("res://world/materials/textures/calcadas/calcada_opcao_1_paulista_normal.png"))
	_roads.set_shader_parameter("tex_concrete", load("res://world/materials/textures/concreto/con_estrutural_viaduto_albedo.png"))
	_roads.set_shader_parameter("tex_grass", load("res://world/materials/textures/grama/gra_parque_densa_albedo.png"))
	return _roads

static func buildings() -> ShaderMaterial:
	if _buildings:
		return _buildings
	_buildings = ShaderMaterial.new()
	_buildings.shader = load("res://world/materials/city_buildings.gdshader")
	_buildings.set_shader_parameter("tex_hist_plaster", load("res://world/materials/textures/fachadas_antigas/ant_reboco_bege_albedo.png"))
	_buildings.set_shader_parameter("tex_hist_ornament", load("res://world/materials/textures/fachadas_antigas/ant_moldura_estuque_ornamento_albedo.png"))
	_buildings.set_shader_parameter("tex_mod_glass", load("res://world/materials/textures/fachadas_modernas/mod_torre_vidro_01_albedo.png"))
	_buildings.set_shader_parameter("tex_mod_grid", load("res://world/materials/textures/fachadas_modernas/mod_grade_cinza_19a_albedo.png"))
	_buildings.set_shader_parameter("tex_storefront", load("res://world/materials/textures/fachadas_comerciais/com_porta_aco_pintada_albedo.png"))
	_buildings.set_shader_parameter("tex_roof", load("res://world/materials/textures/concreto/con_cinza_medio_albedo.png"))
	return _buildings

static func props() -> ShaderMaterial:
	if _props:
		return _props
	_props = ShaderMaterial.new()
	_props.shader = load("res://world/materials/props_textured.gdshader")
	_props.set_shader_parameter("tex_bark", load("res://world/materials/textures/troncos/tro_tipuana_marrom_albedo.png"))
	_props.set_shader_parameter("tex_foliage", load("res://world/materials/textures/grama/gra_parque_densa_albedo.png"))
	_props.set_shader_parameter("tex_detail", load("res://world/materials/textures/concreto/con_cinza_medio_albedo.png"))
	return _props
