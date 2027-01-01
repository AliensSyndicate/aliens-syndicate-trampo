class_name TextureStreamer
extends RefCounted
## Priority-tiered dynamic texture mip streamer for Godot 4.8 Mobile.
## - Never pins duplicate full-res Texture2DArray copies in RAM/VRAM.
## - Shares a single streamed Texture2DArray binding between buildings.cor and roads.tex_floor.
## - Streams mip upgrades asynchronously via ResourceLoader.load_threaded_request.
## - Steps Tier 1/2 mips down under OS memory pressure (lean) or sustained high speed,
##   and releases all static texture references cleanly on scene exit.

const Profile = preload("profile.gd")
const Materials = preload("../materials/city_surface_materials.gd")

const MIN_CAP := 256
const HIGH_SPEED := 24.0
const CALM_SPEED := 14.0
const CHECK_INTERVAL := 0.5

# [path, tier, bindings: [[material_getter_key, uniform_name], ...]]
# Tier 0: Hero road/facade albedo (kept crispest allowed by profile)
# Tier 1: Secondary relief/detail/prop/crowd textures (stream down under speed or memory pressure)
# Tier 2: Distant ground atlas
const STREAM_ENTRIES := [
	["res://world/materials/trampo_library/textures/asfalto/asf_novo_albedo.png", 0, [["roads", "tex_asphalt"]]],
	["res://world/materials/trampo_library/textures/asfalto/asf_novo_normal.png", 0, [["roads", "nor_asphalt"]]],
	["res://world/materials/trampo_library/textures/calcadas_pedras/cal_pedra_portuguesa_ondas_albedo.png", 0, [["roads", "tex_paulista_walk"]]],
	["res://world/materials/trampo_library/textures/calcadas_pedras/cal_pedra_portuguesa_arcos_albedo.png", 1, [["roads", "tex_se_walk"]]],
	["res://world/materials/facades/cor.png", 0, [["buildings", "cor"], ["roads", "tex_floor"]]],
	["res://world/materials/facades/relevo.png", 1, [["buildings", "relevo"]]],
	["res://world/materials/trampo_library/textures/concreto_reboco/con_viaduto_albedo.png", 1, [["roads", "tex_concrete"]]],
	["res://world/materials/trampo_library/textures/terra_grama_vegetacao/veg_grama_parque_albedo.png", 1, [["roads", "tex_grass"]]],
	["res://world/materials/trampo_library/textures/terra_grama_vegetacao/veg_folhagem_copa_albedo.png", 1, [["props", "tex_foliage"]]],
	["res://world/materials/trampo_library/textures/madeira/mad_casca_tronco_albedo.png", 1, [["props", "tex_bark"]]],
	["res://world/materials/trampo_library/textures/concreto_reboco/con_cimento_queimado_albedo.png", 1, [["props", "tex_detail"]]],
]

var _tier_caps := [1024, 1024, 1024]
var _applied_caps := {} # path -> int
var _pending := {} # path -> target_cap
var _wait := 0.0
var _fast_time := 0.0
var _calm_time := 0.0
var _pressure := 0 # 0 normal, 1 high-speed/lean step-down
var swaps := 0
var _ground_mat: StandardMaterial3D
var _ground_path := "res://world/view/ground.png"
var _ground_cap := 0

func apply_profile(profile: Profile, lean: bool = false) -> void:
	_pressure = 1 if lean else 0
	var base := profile.textures
	var t0 := maxi(MIN_CAP, base)
	var t1 := maxi(MIN_CAP, base / 2 if lean else base)
	var t2 := maxi(MIN_CAP, base / 2 if lean or base <= 512 else base)
	_tier_caps = [t0, t1, t2]
	_sync_all(false)

func bind_ground(mat: StandardMaterial3D) -> void:
	_ground_mat = mat
	_sync_ground(false)

func tick(dt: float, speed_mps: float, lean: bool) -> void:
	_wait -= dt
	if _wait > 0.0:
		return
	var step := CHECK_INTERVAL
	_wait = step
	if lean:
		_pressure = 1
		_fast_time = 0.0
		_calm_time = 0.0
	elif speed_mps > HIGH_SPEED:
		_fast_time += step
		_calm_time = 0.0
		if _fast_time >= 2.0 and _pressure == 0:
			_pressure = 1
			_recompute_caps()
	elif speed_mps < CALM_SPEED:
		_calm_time += step
		_fast_time = 0.0
		if _calm_time >= 3.0 and _pressure == 1:
			_pressure = 0
			_recompute_caps()
	_poll_pending()

func _recompute_caps() -> void:
	var base: int = Profile.open().textures
	_tier_caps[0] = maxi(MIN_CAP, base)
	_tier_caps[1] = maxi(MIN_CAP, base / 2 if _pressure > 0 else base)
	_tier_caps[2] = maxi(MIN_CAP, base / 2 if _pressure > 0 or base <= 512 else base)
	_sync_all(true)

func _material_for(key: String) -> ShaderMaterial:
	match key:
		"roads": return Materials.roads()
		"buildings": return Materials.buildings()
		"props": return Materials.props()
	return null

func _sync_all(threaded: bool) -> void:
	for entry in STREAM_ENTRIES:
		var path: String = entry[0]
		var target: int = _tier_caps[int(entry[1])]
		var current: int = _applied_caps.get(path, -1)
		if current == target and not _pending.has(path):
			continue
		if threaded and target > current:
			_request(path, target)
		else:
			_apply_path(path, target, entry[2])
	_sync_ground(threaded)

func _sync_ground(threaded: bool) -> void:
	if not _ground_mat:
		return
	var target: int = _tier_caps[2]
	if _ground_cap == target:
		return
	if threaded and target > _ground_cap:
		_request(_ground_path, target)
	elif ResourceLoader.exists(_ground_path):
		var tex: Texture2D = load(_ground_path)
		if tex:
			_ground_mat.albedo_texture = _fit_tex(tex, target)
			_ground_cap = target
			swaps += 1

func _request(path: String, target: int) -> void:
	if _pending.get(path, -1) == target:
		return
	_pending[path] = target
	ResourceLoader.load_threaded_request(path)

func _poll_pending() -> void:
	if _pending.is_empty():
		return
	for path in _pending.keys():
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var target: int = _pending[path]
		_pending.erase(path)
		if status != ResourceLoader.THREAD_LOAD_LOADED:
			continue
		var res := ResourceLoader.load_threaded_get(path)
		if not res:
			continue
		if path == _ground_path and _ground_mat and res is Texture2D:
			_ground_mat.albedo_texture = _fit_tex(res, target)
			_ground_cap = target
			swaps += 1
			continue
		for entry in STREAM_ENTRIES:
			if entry[0] == path:
				_bind_resource(res, target, entry[2])
				_applied_caps[path] = target
				swaps += 1
				break

func _apply_path(path: String, target: int, bindings: Array) -> void:
	if not ResourceLoader.exists(path):
		return
	var res := load(path)
	if not res:
		return
	_bind_resource(res, target, bindings)
	_applied_caps[path] = target
	swaps += 1

func _bind_resource(res: Resource, cap: int, bindings: Array) -> void:
	var fitted: Texture
	if res is TextureLayered:
		fitted = _fit_pages(res, cap)
	elif res is Texture2D:
		fitted = _fit_tex(res, cap)
	if not fitted:
		return
	for b in bindings:
		var mat := _material_for(b[0])
		if mat:
			mat.set_shader_parameter(b[1], fitted)
	preload("../gataki/roads.gd").sync_shared()

static func _fit_img(image: Image, cap: int) -> Image:
	while maxi(image.get_width(), image.get_height()) > cap and image.has_mipmaps():
		image = Image.create_from_data(
			image.get_width() / 2,
			image.get_height() / 2,
			true,
			image.get_format(),
			image.get_data().slice(image.get_mipmap_offset(1))
		)
	return image

static func _fit_tex(texture: Texture2D, cap: int) -> Texture2D:
	if maxi(texture.get_width(), texture.get_height()) <= cap:
		return texture
	var image := texture.get_image()
	return ImageTexture.create_from_image(_fit_img(image, cap)) if image else texture

static func _fit_pages(pages: TextureLayered, cap: int) -> TextureLayered:
	if maxi(pages.get_width(), pages.get_height()) <= cap:
		return pages
	var list: Array[Image] = []
	for i in pages.get_layers():
		var page := pages.get_layer_data(i)
		if not page:
			return pages
		list.append(_fit_img(page, cap))
	var small := Texture2DArray.new()
	small.create_from_images(list)
	return small

func stats() -> Dictionary:
	return {
		"tier0": _tier_caps[0],
		"tier1": _tier_caps[1],
		"tier2": _tier_caps[2],
		"pressure": _pressure,
		"pending": _pending.size(),
		"swaps": swaps,
	}

func release() -> void:
	for path in _pending.keys():
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			ResourceLoader.load_threaded_get(path)
	_pending.clear()
	_applied_caps.clear()
	_ground_mat = null
	_ground_cap = 0
