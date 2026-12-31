class_name ShaderPrewarm
extends Node3D
## Compiles critical spatial shader pipelines during the first 2 frames of a match
## behind the camera near plane, eliminating first-sight compilation hitches on mobile.
## Safe no-op in headless mode.

const SHADERS := [
	"res://world/materials/city_roads.gdshader",
	"res://world/materials/city_buildings.gdshader",
	"res://world/materials/props_textured.gdshader",
	"res://world/materials/vehicle_master.gdshader",
	"res://world/crowd/living.gdshader",
	"res://world/flora/card.gdshader",
	"res://world/flora/flora.gdshader",
	"res://world/view/shade.gdshader",
]

var _frames := 2

static func launch(camera: Camera3D) -> void:
	if DisplayServer.get_name() == "headless" or not camera:
		return
	var node := ShaderPrewarm.new()
	camera.add_child(node)
	node.position = Vector3(0.0, 0.0, -1.5)

func _ready() -> void:
	var quad := QuadMesh.new()
	# Tiny but non-degenerate so mobile TBDR still binds and compiles the PSO.
	quad.size = Vector2(0.008, 0.008)
	var i := 0
	for path: String in SHADERS:
		if not ResourceLoader.exists(path):
			continue
		var shader := load(path) as Shader
		if not shader:
			continue
		var mat := ShaderMaterial.new()
		mat.shader = shader
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3((float(i % 4) - 1.5) * 0.02, (float(i / 4) - 0.5) * 0.02, 0.0)
		add_child(mi)
		i += 1

func _process(_dt: float) -> void:
	_frames -= 1
	if _frames <= 0:
		queue_free()
