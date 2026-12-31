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
	_roads.set_shader_parameter("tex_asphalt", load("res://world/materials/textures/asfalto/asfalto_real_2_urbano_albedo.png"))
	_roads.set_shader_parameter("nor_asphalt", load("res://world/materials/textures/asfalto/asfalto_real_2_urbano_normal.png"))
	var walk_path := "res://art/gataki/sidewalk.res"
	var use_gataki := not OS.get_cmdline_user_args().has("--sem-gataki") and ResourceLoader.exists(walk_path)
	_roads.set_shader_parameter("tex_walk", load(walk_path if use_gataki else "res://world/materials/textures/concreto/con_cinza_medio_albedo.png"))
	_roads.set_shader_parameter("tex_concrete", load("res://world/materials/textures/concreto/con_estrutural_viaduto_albedo.png"))
	_roads.set_shader_parameter("tex_grass", load("res://world/materials/textures/grama/gra_parque_densa_albedo.png"))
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
	_props.set_shader_parameter("tex_bark", load("res://world/materials/textures/troncos/tro_tipuana_marrom_albedo.png"))
	_props.set_shader_parameter("tex_foliage", load("res://world/materials/textures/grama/gra_parque_densa_albedo.png"))
	_props.set_shader_parameter("tex_detail", load("res://world/materials/textures/concreto/con_cinza_medio_albedo.png"))
	return _props

## Releases cached static materials & texture bindings when exiting the match scene.
static func release() -> void:
	_roads = null
	_buildings = null
	_props = null
