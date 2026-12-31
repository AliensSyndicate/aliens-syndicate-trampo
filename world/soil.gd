extends RefCounted
# Height of the solid ground, measured the first time somebody asks for a place
# and remembered. Whatever the map is made of, wheels and feet stand on the same
# surface that holds the player's car.
const CELL := 2.0
const BITS := 5
const SIDE := 1<<BITS
const NONE: PackedFloat32Array = []
const SPAN := CELL*SIDE
# Streets and sidewalks are this far below and above their expected height at most.
# Whatever is farther is a deck, a ramp or a wall: nobody stands there, and next to
# it the ground goes on as planned.
const BELOW := 0.12
const ABOVE := 0.25
const KERB := 0.15
# Without a plan it is looked for this far up and down.
const UP := 5.0
const DOWN := 12.0
static var space: PhysicsDirectSpaceState3D
# Expected height at (x,z), from the plan of the map.
static var guess := Callable()
static var chunks := {}
static var ray := PhysicsRayQueryParameters3D.new()
static var rays := 0

static func survey(world: World3D,expected := Callable()) -> void:
	space = world.direct_space_state
	guess = expected
	chunks.clear()
	ray.collision_mask = 1

static func expect(x: float,z: float) -> float:
	return guess.call(x,z) if guess.is_valid() else 0.0

static func probe(x: float,z: float) -> float:
	var middle := expect(x,z)
	if not space:
		return NAN
	if guess.is_valid():
		var close := look(x,z,middle+ABOVE,middle-BELOW)
		if not is_nan(close):
			return close
		return NAN if is_nan(look(x,z,middle+UP,middle-DOWN)) else middle+KERB
	return look(x,z,middle+UP,middle-DOWN)

static func look(x: float,z: float,from: float,to: float) -> float:
	rays += 1
	ray.from = Vector3(x,from,z)
	ray.to = Vector3(x,to,z)
	var hit := space.intersect_ray(ray)
	return NAN if hit.is_empty() else hit.position.y

# Is there really ground there, or is it the space of a ramp?
static func firm(at: Vector2) -> bool:
	var middle := expect(at.x,at.y)
	return not guess.is_valid() or not is_nan(look(at.x,at.y,middle+ABOVE,middle-BELOW))

# The very height at one place, without the neighbours.
static func exact(at: Vector2) -> float:
	var h := probe(at.x,at.y)
	return height(at) if is_nan(h) else h

static func node(i: int,j: int) -> float:
	var key := Vector2i(floori(float(i)/SIDE),floori(float(j)/SIDE))
	var chunk: PackedFloat32Array
	if chunks.has(key):
		chunk = chunks[key]
	else:
		chunk.resize(SIDE*SIDE)
		chunk.fill(NAN)
		chunks[key] = chunk
	var index := (j-key.y*SIDE)*SIDE+i-key.x*SIDE
	var h := chunk[index]
	if is_nan(h):
		h = probe(i*CELL,j*CELL)
		if is_nan(h):
			# Nothing solid there, or not yet: asked again next time.
			return expect(i*CELL,j*CELL)
		chunk[index] = h
		chunks[key] = chunk
	return h

# Height and the two slopes, along x and along z.
static func plane(x: float,z: float) -> Vector3:
	var u := x/CELL
	var v := z/CELL
	var i := floori(u)
	var j := floori(v)
	u -= i
	v -= j
	var a: float
	var b: float
	var c: float
	var d: float
	# The four corners are nearly always in the same chunk. SIDE is a power of two, so
	# its bits tell the chunk from the place in it.
	var x0 := i&(SIDE-1)
	var z0 := j&(SIDE-1)
	var chunk: PackedFloat32Array
	if x0<SIDE-1 and z0<SIDE-1:
		chunk = chunks.get(Vector2i(i>>BITS,j>>BITS),NONE)
	if not chunk.is_empty():
		var at := z0*SIDE+x0
		a = chunk[at]
		b = chunk[at+1]
		c = chunk[at+SIDE]
		d = chunk[at+SIDE+1]
		if is_nan(a) or is_nan(b) or is_nan(c) or is_nan(d):
			a = node(i,j)
			b = node(i+1,j)
			c = node(i,j+1)
			d = node(i+1,j+1)
	else:
		a = node(i,j)
		b = node(i+1,j)
		c = node(i,j+1)
		d = node(i+1,j+1)
	var near := lerpf(a,b,u)
	var far := lerpf(c,d,u)
	return Vector3(lerpf(near,far,v),lerpf(b-a,d-c,v)/CELL,(far-near)/CELL)

static func height(at: Vector2) -> float:
	return plane(at.x,at.y).x

static func ground(at: Vector2) -> Vector3:
	return Vector3(at.x,plane(at.x,at.y).x,at.y)
