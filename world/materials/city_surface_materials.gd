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
	_roads.set_shader_parameter("tex_asphalt", load("res://world/materials/trampo_library/textures/asfalto/asf_novo_albedo.png"))
	_roads.set_shader_parameter("nor_asphalt", load("res://world/materials/trampo_library/textures/asfalto/asf_novo_normal.png"))
	var walk_path := "res://world/materials/trampo_library/textures/calcadas_pedras/cal_placas_concreto_sp_albedo.png"
	_roads.set_shader_parameter("tex_walk", load(walk_path))
	_roads.set_shader_parameter("tex_paulista_walk", load("res://world/materials/trampo_library/textures/calcadas_pedras/cal_pedra_portuguesa_ondas_albedo.png"))
	_roads.set_shader_parameter("tex_se_walk", load("res://world/materials/trampo_library/textures/calcadas_pedras/cal_pedra_portuguesa_arcos_albedo.png"))
	_roads.set_shader_parameter("tex_concrete", load("res://world/materials/trampo_library/textures/concreto_reboco/con_viaduto_albedo.png"))
	_roads.set_shader_parameter("tex_grass", load("res://world/materials/trampo_library/textures/terra_grama_vegetacao/veg_grama_parque_albedo.png"))
	# O piso das praças, que vem das mesmas peças dos prédios, e o desenho dos canteiros.
	_roads.set_shader_parameter("tex_floor", load("res://world/materials/facades/cor.png"))
	_roads.set_shader_parameter("gardens", load("res://world/roads/gardens.png"))
	_roads.set_shader_parameter("kerb_map", ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RH)))
	_roads.set_shader_parameter("look_on", 0.0)
	# No railing until world/scenery.gd says where.
	_roads.set_shader_parameter("rail_decks", ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RH)))
	return _roads

static func buildings() -> ShaderMaterial:
	if _buildings:
		return _buildings
	_buildings = ShaderMaterial.new()
	_buildings.shader = load("res://world/materials/city_buildings.gdshader")
	# As peças de fachada, uma por camada. São feitas por art/fachadas/src/kit.py.
	_buildings.set_shader_parameter("cor", load("res://world/materials/facades/cor.png"))
	_buildings.set_shader_parameter("relevo", load("res://world/materials/facades/relevo.png"))
	return _buildings

static func props() -> ShaderMaterial:
	if _props:
		return _props
	_props = ShaderMaterial.new()
	_props.shader = load("res://world/materials/props_textured.gdshader")
	_props.set_shader_parameter("tex_bark", load("res://world/materials/trampo_library/textures/madeira/mad_casca_tronco_albedo.png"))
	_props.set_shader_parameter("tex_foliage", load("res://world/materials/trampo_library/textures/terra_grama_vegetacao/veg_folhagem_copa_albedo.png"))
	_props.set_shader_parameter("tex_detail", load("res://world/materials/trampo_library/textures/concreto_reboco/con_cimento_queimado_albedo.png"))
	return _props

## Releases cached static materials & texture bindings when exiting the match scene.
static func release() -> void:
	_roads = null
	_buildings = null
	_props = null
