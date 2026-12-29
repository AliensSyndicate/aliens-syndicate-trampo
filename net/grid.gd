extends RefCounted
# The start of every match: ten places in a circle in the Praça da Sé, with the cars
# back to back and their noses pointing out.
const Relief = preload("../world/city_relief.gd")
const PLACES := 10
const RADIUS := 17.0
# Between two directions of the compass, so that no car has the cathedral ahead.
const TURN := TAU/20

static func place(k: int) -> Transform3D:
	var out := Vector3.RIGHT.rotated(Vector3.UP,TURN+k*TAU/PLACES)
	var at := out*RADIUS
	at.y = Relief.terrain(at.x,at.z)+0.05
	return Transform3D(Basis.looking_at(out),at)

# Who starts where: each number of the list is the place of that seat.
static func deal(random: RandomNumberGenerator) -> PackedInt32Array:
	var order := PackedInt32Array(range(PLACES))
	for i in range(PLACES-1,0,-1):
		var k := random.randi_range(0,i)
		var other := order[k]
		order[k] = order[i]
		order[i] = other
	return order
