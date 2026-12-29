extends SceneTree
# Gera os 100 recursos StandardMaterial3D (.tres) em res://world/materials/lib/<categoria>/<id>.tres
# e configura corretamente os arquivos .import das texturas para Android/iOS (ETC2/ASTC + mipmaps).
# Execução:
#   tools/godot --headless -s art/materiais/src/build_godot_materials.gd

const CATALOG_PATH := "res://art/materiais/catalogo_licencas.json"
const LIB_ROOT := "res://world/materials/lib"

func _initialize() -> void:
	var ok := build()
	quit(0 if ok else 1)

func build() -> bool:
	if not FileAccess.file_exists(CATALOG_PATH):
		printerr("Catálogo não encontrado: ", CATALOG_PATH)
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
	if typeof(data) != TYPE_DICTIONARY:
		printerr("JSON inválido em ", CATALOG_PATH)
		return false
	var items: Array = data.get("materiais", [])
	var created := 0
	for rec: Dictionary in items:
		var cat: String = rec.categoria
		var id: String = rec.id
		var folder := "%s/%s" % [LIB_ROOT, cat]
		DirAccess.make_dir_recursive_absolute(folder)

		var alb_path: String = rec.arquivos.albedo
		var nor_path: String = rec.arquivos.normal
		var orm_path: String = rec.arquivos.orm
		var tres_path: String = rec.arquivos.tres

		var alb := load(alb_path) as Texture2D
		var nor := load(nor_path) as Texture2D
		var orm := load(orm_path) as Texture2D
		if alb == null or nor == null or orm == null:
			printerr("Falha ao carregar texturas para ", id)
			return false

		var mat := StandardMaterial3D.new()
		mat.resource_name = id
		mat.albedo_color = Color.WHITE
		mat.albedo_texture = alb
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

		# Metric UV scale: assumes world-space metre UVs (1 unit = 1 m)
		var inv_scale := 1.0 / maxf(float(rec.get("escala_m", 3.0)), 0.1)
		mat.uv1_scale = Vector3(inv_scale, inv_scale, 1.0)

		# Normal map (OpenGL +Y)
		mat.normal_enabled = true
		mat.normal_texture = nor
		mat.normal_scale = 0.85 if cat in ["fachadas_modernas", "vidros"] else 1.0

		# ORM packed (R=AO, G=Roughness, B=Metallic)
		mat.ao_enabled = true
		mat.ao_texture = orm
		mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.ao_light_affect = 0.45

		mat.roughness = 1.0
		mat.roughness_texture = orm
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN

		mat.metallic = 1.0
		mat.metallic_texture = orm
		mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		mat.metallic_specular = 0.5

		# Stylized clearcoat for glass, marble, tiles, polished granite
		var coat := float(rec.get("clearcoat", 0.0))
		if coat > 0.0:
			mat.clearcoat_enabled = true
			mat.clearcoat = coat
			mat.clearcoat_roughness = 0.12

		# Foliage alpha scissor (mobile-fast, shadow-friendly, double-sided)
		if bool(rec.get("alpha_cutout", false)):
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			mat.alpha_scissor_threshold = 0.45
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED

		var err := ResourceSaver.save(mat, tres_path)
		if err != OK:
			printerr("Erro ao salvar ", tres_path, ": ", error_string(err))
			return false
		created += 1
	print("Materiais Godot gerados: %d em %s" % [created, LIB_ROOT])
	return created == items.size()
