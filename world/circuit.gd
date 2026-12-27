extends RefCounted

const R := 40.0
const END := 100.0

static func height(z: float) -> float:
	var t := clampf((absf(z)-12)/76,0,1)
	return -signf(z)*5*t*t*(3-2*t)

static func point(x: float,z: float) -> Vector3:
	return Vector3(x,height(z),z)

static func route(index: int) -> Curve3D:
	var path := Curve3D.new()
	path.bake_interval = 0.3
	var side := 1 if index == 0 else -1
	if index >= 2:
		var end := 1 if index == 2 else -1
		for x in range(-64,65,2):
			path.add_point(point(x,0))
		for i in range(1,17):
			var a := i*PI/32
			path.add_point(point(64+16*sin(a),end*16*(1-cos(a))))
		for z in range(18,101,2):
			path.add_point(point(80,end*z))
		# Return via a straight connector between the outer curves.
		for i in range(1,33):
			var a := i*PI/64
			path.add_point(point(40+40*cos(a),end*(100+40*sin(a))))
		for x in range(38,-41,-2):
			path.add_point(point(x,end*140))
		for i in range(1,33):
			var a := i*PI/64
			path.add_point(point(-40-40*sin(a),end*(100+40*cos(a))))
		for z in range(98,15,-2):
			path.add_point(point(-80,end*z))
		for i in range(1,16):
			var a := i*PI/32
			path.add_point(point(-64-16*cos(a),end*16*(1-sin(a))))
	else:
		for z in range(70,-101,-2):
			path.add_point(point(0,z))
		for i in range(1,65):
			var a := i*PI/64
			path.add_point(point(side*40*(1-cos(a)),-100-40*sin(a)))
		for z in range(-98,101,2):
			path.add_point(point(side*80,z))
		for i in range(1,65):
			var a := i*PI/64
			path.add_point(point(side*40*(1+cos(a)),100+40*sin(a)))
		for z in range(98,71,-2):
			path.add_point(point(0,z))
	path.closed = true
	return path
