class_name VehicleMaterials
extends RefCounted
## Centralized Master Material & environment state for ALL vehicles in TRAMPO.
## Equivalents in Godot 4.8 Mobile: one shared ShaderMaterial ("Master Material")
## plus per-instance shader parameters ("Material Instances" without duplicating
## meshes, textures, or shader permutations).

const SHADER_PATH := "res://world/materials/vehicle_master.gdshader"
const DETAIL_TEX_PATH := "res://world/materials/trampo_library/textures/concreto_reboco/reb_creme_neoclassico_albedo.png"

# Semantic role values stored in mesh UV.x (must match vehicle_master.gdshader)
const ROLE_BODY := 0.00
const ROLE_GLASS := 0.10
const ROLE_TIRE := 0.20
const ROLE_RIM := 0.30
const ROLE_TRIM := 0.40
const ROLE_HEADLIGHT := 0.50
const ROLE_TAILLIGHT := 0.60
const ROLE_REVERSE := 0.70
const ROLE_BLINKER := 0.80
const ROLE_SIREN_RED := 0.90
const ROLE_SIREN_BLUE := 0.95
const ROLE_ACCENT := 1.00

static var _master: ShaderMaterial
static var _night := 0.0
static var _wet := 0.0
static var _rain := 0.0
static var _time := 0.0
static var _far_detail := 1.0

static func master() -> ShaderMaterial:
	if _master:
		return _master
	_master = ShaderMaterial.new()
	_master.shader = load(SHADER_PATH)
	if ResourceLoader.exists(DETAIL_TEX_PATH):
		_master.set_shader_parameter("tex_detail", load(DETAIL_TEX_PATH))
	apply_environment(_night, _wet, _rain)
	_master.set_shader_parameter("far_detail", _far_detail)
	return _master

## Updates global lighting/weather response across the entire fleet in one call.
static func apply_environment(night: float, wet: float, rain: float) -> void:
	_night = clampf(night, 0.0, 1.0)
	_wet = clampf(wet, 0.0, 1.0)
	_rain = clampf(rain, 0.0, 1.0)
	if not _master:
		return
	_master.set_shader_parameter("env_night", _night)
	_master.set_shader_parameter("env_wet", _wet)
	_master.set_shader_parameter("env_rain", _rain)

## Called once per visual frame to drive blinkers and emergency lightbars.
static func tick(dt: float) -> void:
	_time = fmod(_time + dt, 3600.0)
	if _master:
		_master.set_shader_parameter("env_time", _time)

## Adjusts secondary micro-grain / wet sheen budget based on graphics profile.
static func set_detail(level: float) -> void:
	_far_detail = clampf(level, 0.0, 1.0)
	if _master:
		_master.set_shader_parameter("far_detail", _far_detail)

## Applies per-instance appearance onto a MeshInstance3D using the shared Master Material.
static func paint_instance(node: MeshInstance3D, body: Color, accent: Color = Color.WHITE, livery: int = 0, siren: bool = false) -> void:
	if not node:
		return
	node.set_instance_shader_parameter("body_color", body)
	node.set_instance_shader_parameter("accent_color", accent)
	node.set_instance_shader_parameter("livery_mode", float(livery))
	node.set_instance_shader_parameter("siren_enabled", 1.0 if siren else 0.0)

## Updates dynamic lights (headlight boost, brake, reverse, blinker) on a single vehicle.
static func set_lights(node: MeshInstance3D, headlight: float, brake: float, reverse: float, blinker: float = 0.0) -> void:
	if not node:
		return
	node.set_instance_shader_parameter("lights_state", Vector4(headlight, brake, reverse, blinker))

## Infers semantic UV.x role for procedural meshes from legacy sRGB vertex color.
static func role_for_color(color: Color) -> float:
	if color.is_equal_approx(Color("192337")) or color.is_equal_approx(Color("171a24")):
		return ROLE_TIRE
	if color.is_equal_approx(Color("25425c")) or color.is_equal_approx(Color("17263b")):
		return ROLE_GLASS
	if color.is_equal_approx(Color("fff5c6")):
		return ROLE_HEADLIGHT
	if color.is_equal_approx(Color("fa3325")):
		return ROLE_TAILLIGHT
	if color.is_equal_approx(Color("ffb52e")):
		return ROLE_BLINKER
	if color.is_equal_approx(Color("4b5566")) or color.is_equal_approx(Color("bdc6cf")) or color.is_equal_approx(Color("d6dbe3")) or color.is_equal_approx(Color("e8ebee")):
		return ROLE_ACCENT
	return ROLE_BODY

## Releases the cached master material reference when leaving the match scene.
static func release() -> void:
	_master = null
