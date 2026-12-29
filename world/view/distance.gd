extends Resource
# The city as it is seen from afar: one mesh and one occluder for each square of
# 200 m. tools/view.gd makes it from the finished sectors and saves it here. It is
# small enough to stay in memory all the time, so there is always a city to look at,
# whatever stream.gd is still loading.
const HERE := "res://world/view/distance.res"
# Colour of the ground, seen from above: about one pixel per metre.
const GROUND := "res://world/view/ground.png"
const Materials = preload("../materials/city_surface_materials.gd")
# The network it was made from. See roads/network.gd.
@export var stamp := 0
# The looks of the streets that the ground was painted with.
@export var look := 0
# Numbered as x*COUNT+z.
@export var meshes: Array[ArrayMesh] = []
@export var occluders: Array[ArrayOccluder3D] = []
# Box around everything that a square holds, near or far. Both versions use it, so
# that they are exactly as far from the camera and one goes when the other comes.
@export var boxes: Array[AABB] = []
static var now := 0

# The shader of the streets and the names of its textures, in one number. Taken down
# before the first profile puts smaller textures in their place.
static func looks() -> int:
	if now==0:
		var paint := Materials.roads()
		var all := paint.shader.code
		for u: Dictionary in paint.shader.get_shader_uniform_list():
			if u.type==TYPE_OBJECT:
				all += paint.get_shader_parameter(u.name).resource_path
		now = all.hash()
	return now
