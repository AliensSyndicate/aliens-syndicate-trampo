extends Resource
# What tools/flora.gd makes out of the models of the kit and of the map.
const HERE := "res://art/vegetacao/flora.res"
# Trees of thin trunk: {whole, parts: [{mesh, center, size}], card}, around the middle
# of a tree of TALL metres, as traffic_body.gd wants them.
@export var thin: Array = []
# Cards of the thin trees for the MultiMesh: one mesh, the column comes with each one.
@export var far: ArrayMesh
# Trees of thick trunk: {mesh, card, radius, height}, standing on the ground.
@export var thick: Array = []
# "bush", "bloom", "grass", "flower".
@export var small := {}
# Beds of grass where the ground has none painted, in map coordinates.
@export var lawns: ArrayMesh
# How many places the streets had when the two lists below were made.
@export var spots := 0
# Trees that can be broken, added to the places of the streets: [x, height, z, loop, index].
@export var grove := PackedFloat32Array()
# Places of the streets where a tall tree of thick trunk stands instead.
@export var tall := PackedInt32Array()
# Kind to [x, y, z, yaw, scale] of each one. Thick trees are "thick0", "thick1",
# and the tall ones of the streets "tall0", "tall1".
@export var places := {}
