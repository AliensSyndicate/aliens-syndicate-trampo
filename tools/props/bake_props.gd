extends SceneTree
# Bakes build/props/props.json + 4 PBR atlas maps into compressed Godot ArrayMesh .res files.
# Combines bags_pile + bags_recycle_shell as a 2-surface ArrayMesh so the translucent sky-blue
# recycling bag automatically displays the 3D bottles, cans & cartons inside it!
# Usage: tools/godot --headless -s tools/props/bake_props.gd
const SOURCE := "res://build/props/props.json"
const PROPS_DIR := "res://art/props/"
const GATAKI_DIR := "res://art/gataki/"
const GATAKI_REPLACE := ["M061", "M112", "M127", "M159", "M168"]
const GLOW_MESHES := ["lamp_viaduct_glow"]
const SKIP_STANDALONE := ["bags_recycle_shell"]

func _initialize() -> void:
	quit(0 if bake() else 1)

func load_tex(file: String, mipmaps := true) -> ImageTexture:
	var img := Image.load_from_file(ProjectSettings.globalize_path(PROPS_DIR + file))
	if not img or img.is_empty():
		push_error("Missing texture: " + file)
		return null
	if mipmaps:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func bake() -> bool:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	if not data is Dictionary:
		push_error("Run tools/props/build_props.py first.")
		return false
	if DirAccess.make_dir_recursive_absolute(PROPS_DIR) != OK:
		return false

	var tex_alb := load_tex("props_atlas.png")
	var tex_nrm := load_tex("props_normal.png")
	var tex_rgh := load_tex("props_rough.png")
	var tex_mtl := load_tex("props_metal.png")
	if not tex_alb or not tex_nrm or not tex_rgh or not tex_mtl:
		return false

	# Single shared PBR material for all opaque props
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex_alb
	mat.normal_enabled = true
	mat.normal_texture = tex_nrm
	mat.normal_scale = 0.85
	mat.roughness = 1.0
	mat.roughness_texture = tex_rgh
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.metallic = 1.0
	mat.metallic_texture = tex_mtl
	mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = false
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if not save(mat, PROPS_DIR + "props_mat.res"):
		return false
	var shared_mat: StandardMaterial3D = load(PROPS_DIR + "props_mat.res")

	# Warm amber emissive material for viaduct lantern glass
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color("fff0c0")
	glow.emission_enabled = true
	glow.emission = Color("ffc85c")
	glow.emission_energy_multiplier = 1.85
	glow.roughness = 0.25
	if not save(glow, PROPS_DIR + "props_glow.res"):
		return false
	var shared_glow: StandardMaterial3D = load(PROPS_DIR + "props_glow.res")

	# Glossy semi-translucent sky-blue plastic material for recycling bag outer shell
	var recycle := StandardMaterial3D.new()
	recycle.albedo_color = Color(0.24, 0.64, 1.0, 0.56)
	recycle.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	recycle.roughness = 0.16
	recycle.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	recycle.clearcoat_enabled = true
	recycle.clearcoat = 0.65
	recycle.clearcoat_roughness = 0.18
	recycle.cull_mode = BaseMaterial3D.CULL_BACK
	if not save(recycle, PROPS_DIR + "props_recycle.res"):
		return false
	var shared_recycle: StandardMaterial3D = load(PROPS_DIR + "props_recycle.res")

	for name: String in data:
		if name in SKIP_STANDALONE:
			continue
		var entry: Dictionary = data[name]
		var mesh := ArrayMesh.new()
		add_surface(mesh, entry, shared_glow if name in GLOW_MESHES else shared_mat)
		if name == "bags_pile" and data.has("bags_recycle_shell"):
			add_surface(mesh, data["bags_recycle_shell"], shared_recycle)
		var out_dir := GATAKI_DIR if name in GATAKI_REPLACE else PROPS_DIR
		var out_path := out_dir + name + ".res"
		if not save(mesh, out_path):
			return false
		print("  %-20s -> %s  size=%s  surfs=%d  tris=%d" % [
			name, out_path, mesh.get_aabb().size, mesh.get_surface_count(), entry.indices.size() / 3
		])
	return true

func add_surface(mesh: ArrayMesh, entry: Dictionary, material: Material) -> void:
	var verts: Array = entry.vertices
	var count := verts.size()
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	points.resize(count)
	normals.resize(count)
	uvs.resize(count)
	colors.resize(count)
	for i in count:
		var v: Array = verts[i]
		points[i] = Vector3(v[0], v[1], v[2])
		normals[i] = Vector3(v[3], v[4], v[5]).normalized()
		uvs[i] = Vector2(v[6], 1.0 - v[7])
		colors[i] = Color(v[8], v[9], v[10], 1.0)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = points
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array(entry.indices)
	var idx := mesh.get_surface_count()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(idx, material)

func save(res: Resource, path: String) -> bool:
	var err := ResourceSaver.save(res, path, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_error("Failed saving %s (%s)" % [path, error_string(err)])
	return err == OK
