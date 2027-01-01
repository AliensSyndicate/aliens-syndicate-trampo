class_name TrampoTextureLibrary
extends RefCounted
## Central access helper for the original HC2-inspired TRAMPO Texture Library.
## Provides shared StandardMaterial3D resources, atlases, trim sheets and lightweight
## tinted variants without duplicating textures in mobile VRAM.

const CATALOG_PATH := "res://world/materials/trampo_library/catalog.json"

static var _loaded := false
static var _items: Dictionary[String, Dictionary] = {}
static var _by_category: Dictionary[String, Array] = {}
static var _cache: Dictionary[String, StandardMaterial3D] = {}

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var text := FileAccess.get_file_as_string(CATALOG_PATH)
	if text.is_empty():
		push_warning("TrampoTextureLibrary: catalog missing at %s" % CATALOG_PATH)
		return
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for entry: Dictionary in parsed.get("materials", []):
		var id: String = entry.get("id", "")
		var cat: String = entry.get("categoria", "")
		if id.is_empty():
			continue
		_items[id] = entry
		if not _by_category.has(cat):
			_by_category[cat] = []
		_by_category[cat].append(id)

static func ids() -> Array[String]:
	ensure_loaded()
	return _items.keys()

static func categories() -> Array[String]:
	ensure_loaded()
	return _by_category.keys()

static func ids_in(category: String) -> Array:
	ensure_loaded()
	return _by_category.get(category, []).duplicate()

static func meta(id: String) -> Dictionary:
	ensure_loaded()
	return _items.get(id, {})

static func get_material(id: String) -> StandardMaterial3D:
	ensure_loaded()
	if _cache.has(id):
		return _cache[id]
	var info := meta(id)
	if info.is_empty():
		return null
	var mat := load(info.tres) as StandardMaterial3D
	if mat:
		_cache[id] = mat
	return mat

static func make_variant(id: String, tint: Color, uv_scale := 1.0, roughness_override := -1.0) -> StandardMaterial3D:
	var base := get_material(id)
	if base == null:
		return null
	var v := base.duplicate(false) as StandardMaterial3D
	v.albedo_color = tint
	v.uv1_scale = Vector3(uv_scale, uv_scale, 1.0)
	if roughness_override >= 0.0:
		v.roughness = clampf(roughness_override, 0.05, 1.0)
	return v

static func clear_cache() -> void:
	_cache.clear()
