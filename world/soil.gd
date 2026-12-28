extends RefCounted
# Height of the solid ground, measured the first time somebody asks for a place
# and remembered. Whatever the map is made of, wheels and feet stand on the same
# surface that holds the player's car.
const CELL := 2.0
const SIDE := 32
const SPAN := CELL*SIDE
# How far above and below the expected height the ground is looked for. Decks of
# viaducts are higher than this and tunnels are deeper.
const UP := 5.0
const DOWN := 7.0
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
	rays += 1
	ray.from = Vector3(x,middle+UP,z)
	ray.to = Vector3(x,middle-DOWN,z)
	var hit := space.intersect_ray(ray)
	return NAN if hit.is_empty() else hit.position.y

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
	# The four corners are nearly always in the same chunk.
	var key := Vector2i(floori(float(i)/SIDE),floori(float(j)/SIDE))
	var x0 := i-key.x*SIDE
	var z0 := j-key.y*SIDE
	if x0<SIDE-1 and z0<SIDE-1 and chunks.has(key):
		var chunk: PackedFloat32Array = chunks[key]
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
