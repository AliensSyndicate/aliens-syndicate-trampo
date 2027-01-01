extends RefCounted
# Height of the ground anywhere in the city: one smooth surface (a cubic B-spline
# over a grid) for the streets, the sidewalks and the blocks alike. Nothing on the
# ground has a height of its own, so nothing can be a step above its neighbour.
const CELL := 10.0
const SIDE := 201
const FROM := -1000.0
# Heights that rule the surface, from network.res.
static var field := PackedFloat32Array()
# Breaks of slopes, sharper than the grid can hold: what the smooth surface lacks to be
# two planes that meet. Each has place, way (downhill), from, rise (every metre), half
# (width that is whole), and the squares of the grid that it touches are in `near`.
static var brows: Array = []
static var near := {}
const FADE := 14.0

static func use(net: Resource) -> void:
	field = net.relief
	brows = net.brows
	near = {}
	for i in brows.size():
		var b: Dictionary = brows[i]
		var reach: float = maxf(absf(b.from),absf(b.from+b.rise.size()))+b.half+FADE
		for x in range(cell(b.place.x-reach),cell(b.place.x+reach)+1):
			for z in range(cell(b.place.y-reach),cell(b.place.y+reach)+1):
				near.get_or_add(Vector2i(x,z),[]).append(i)

static func cell(at: float) -> int:
	return floori(at/50)

static func extra(x: float,z: float) -> float:
	var sum := 0.0
	for i: int in near.get(Vector2i(cell(x),cell(z)),[]):
		var b: Dictionary = brows[i]
		var off := Vector2(x,z)-b.place as Vector2
		var d: float = off.dot(b.way)-b.from
		var rise: PackedFloat32Array = b.rise
		if d<=0 or d>=rise.size()-1:
			continue
		var k := int(d)
		sum += lerpf(rise[k],rise[k+1],d-k)*(1-smoothstep(b.half,b.half+FADE,absf(off.cross(b.way))))
	return sum

static func open() -> void:
	if field.is_empty():
		use(load("res://world/roads/network.res"))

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
	return sum if near.is_empty() else sum+extra(x,z)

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
	if near.has(Vector2i(cell(x),cell(z))):
		sum += Vector2(extra(x+0.5,z)-extra(x-0.5,z),extra(x,z+0.5)-extra(x,z-0.5))*CELL
	return sum/CELL

static func normal(x: float,z: float,from := field) -> Vector3:
	var g := slope(x,z,from)
	return Vector3(-g.x,1,-g.y).normalized()
