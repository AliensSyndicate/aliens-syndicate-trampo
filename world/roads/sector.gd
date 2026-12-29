extends Resource
# What tools/roads.gd saves for each square of 200 m, ready to be shown.
@export var roads: ArrayMesh
@export var volumes: ArrayMesh
# What stands out of the walls: shown only close by.
@export var details: ArrayMesh
@export var ground: ConcavePolygonShape3D
@export var walls: ConcavePolygonShape3D

static func file(cell: Vector2i) -> String:
	return "res://world/roads/sectors/%02d_%02d.res" % [cell.x,cell.y]
