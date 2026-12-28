extends RefCounted
# Height of the ground anywhere in the city: one smooth surface (a cubic B-spline
# over a grid) for the streets, the sidewalks and the blocks alike. Nothing on the
# ground has a height of its own, so nothing can be a step above its neighbour.
const CELL := 10.0
const SIDE := 217
const FROM := -1080.0
# Heights that rule the surface, from network.res.
static var field := PackedFloat32Array()

static func open() -> void:
	if field.is_empty():
		field = load("res://world/roads/network.res").relief

static func weights(t: float) -> Vector4:
	var u := 1-t
	return Vector4(u*u*u,3*t*t*t-6*t*t+4,3*u*u*u-6*u*u+4,t*t*t)/6

static func slopes(t: float) -> Vector4:
	var u := 1-t
	return Vector4(-u*u,3*t*t-4*t,-(3*u*u-4*u),t*t)/2

static func height(x: float,z: float,from := field) -> float:
	var u := clampf((x-FROM)/CELL,1,SIDE-2.001)
	var v := clampf((z-FROM)/CELL,1,SIDE-2.001)
	var i := int(u)
	var j := int(v)
	var a := weights(u-i)
	var b := weights(v-j)
	var sum := 0.0
	for r in 4:
		var k := (j-1+r)*SIDE+i-1
		sum += b[r]*(a.x*from[k]+a.y*from[k+1]+a.z*from[k+2]+a.w*from[k+3])
	return sum

# How much it rises per metre, along x and along z.
static func slope(x: float,z: float,from := field) -> Vector2:
	var u := clampf((x-FROM)/CELL,1,SIDE-2.001)
	var v := clampf((z-FROM)/CELL,1,SIDE-2.001)
	var i := int(u)
	var j := int(v)
	var a := weights(u-i)
	var b := weights(v-j)
	var da := slopes(u-i)
	var db := slopes(v-j)
	var sum := Vector2.ZERO
	for r in 4:
		var k := (j-1+r)*SIDE+i-1
		sum.x += b[r]*(da.x*from[k]+da.y*from[k+1]+da.z*from[k+2]+da.w*from[k+3])
		sum.y += db[r]*(a.x*from[k]+a.y*from[k+1]+a.z*from[k+2]+a.w*from[k+3])
	return sum/CELL

static func normal(x: float,z: float,from := field) -> Vector3:
	var g := slope(x,z,from)
	return Vector3(-g.x,1,-g.y).normalized()
