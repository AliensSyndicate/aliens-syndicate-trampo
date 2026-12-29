extends Resource
# The buildings of each square with few faces, as tools/roads.gd left them for
# tools/view.gd. Numbered as x*COUNT+z. Not a part of the game.
const HERE := "res://tools/masses.res"
@export var meshes: Array[ArrayMesh] = []
