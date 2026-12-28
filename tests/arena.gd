extends Node3D
# A test track of its own, with the shape of circuit.gd, so that the tests do not
# depend on the map of the city, which is built by other hands and changes a lot.
const C = preload("../world/circuit.gd")
const Streets = preload("../world/streets.gd")
const Soil = preload("../world/soil.gd")

# The track in the format of the tables of the city: [x, z] and
# [from, to, name, width, level].
const NODES := [[0,-140],[0,0],[0,140],[-80,0],[80,0],
	[80,-118],[58,-140],[-58,-140],[-80,-118],[-80,118],[-58,140],[58,140],[80,118]]
const EDGES := [[1,0,"Avenida",16.2,0],[2,1,"Avenida",16.2,0],[3,1,"Travessa",16.2,0],[1,4,"Travessa",16.2,0],
	[4,5,"Leste",16.2,0],[5,6,"Leste",16.2,0],[6,0,"Norte",16.2,0],[0,7,"Norte",16.2,0],[7,8,"Oeste",16.2,0],[8,3,"Oeste",16.2,0],
	[3,9,"Oeste",16.2,0],[9,10,"Oeste",16.2,0],[10,2,"Sul",16.2,0],[2,11,"Sul",16.2,0],[11,12,"Leste",16.2,0],[12,4,"Leste",16.2,0]]
static var streets: Streets

const START := Vector3(4,0.35,70)

static func start() -> Transform3D:
	return Transform3D(Basis.IDENTITY,START+Vector3.UP*C.height(START.z))

# Takes the city out of a match and puts the track, with the car on it.
static func install(scene: Node) -> void:
	var tour := scene.get_node("Tour")
	for node in tour.get_children():
		if "markers" in node:
			node.markers.clear()
	scene.get_node("Centro").free()
	scene.add_child(new())
	tour.car.home = start()
	Soil.survey(tour.get_world_3d(),level)
	tour.settle_in(map())

static func level(_x: float,z: float) -> float:
	return C.height(z)

static func map() -> Streets:
	if not streets:
		streets = Streets.draw(new_tables(),null)
	return streets

static func new_tables() -> Script:
	return load("res://tests/arena.gd")

func _init() -> void:
	var road := PackedVector3Array()
	var walk := PackedVector3Array()
	for z in range(-160,160,2):
		for x in range(-160,160,4):
			var paved := map().kerb(Vector2(x+2,z+1))<0
			quad(road if paved else walk,C.point(x,z),C.point(x+4,z),C.point(x+4,z+2),C.point(x,z+2))
	quad(road,Vector3(-12,-5,141),Vector3(-4,-3,141),Vector3(-4,-3,146),Vector3(-12,-5,146))
	solid(road,"asfalto")
	solid(walk,"calcada")
	for end in [-1,1]:
		wall(C.point(0,end*148.4)+Vector3.UP*0.8,Vector3(296,1.6,0.8),"barreira")
	for side in [-1,1]:
		for z in range(-148,148,8):
			wall(C.point(side*88.4,z+4)+Vector3.UP*0.6,Vector3(0.8,3.4,8.1),"barreira")
	# The fences are low and there is a ramp beside one of them. Nobody jumps out of the
	# track, just as nobody jumps out of the city.
	for side in [-1,1]:
		wall(Vector3(0,25,side*148.4),Vector3(296,60,0.8),"barreira")
		wall(Vector3(side*88.4,25,0),Vector3(0.8,60,296),"barreira")
	# Open ground all around, for whatever leaves the track.
	body(WorldBoundaryShape3D.new(),Vector3.DOWN*7)
	# Fronts of buildings along the outer streets.
	for side in [-1,1]:
		wall(Vector3(side*99.0,10,0),Vector3(13,50,200),"parede")

static func quad(list: PackedVector3Array,a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	list.append_array([a,b,c,a,c,d])

func solid(faces: PackedVector3Array,surface: String) -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	body(shape,Vector3.ZERO).set_meta("piso",surface)

func wall(at: Vector3,size: Vector3,sound: String) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	body(shape,at).set_meta("som",sound)

func body(shape: Shape3D,at: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = shape
	b.add_child(collider)
	b.position = at
	add_child(b)
	return b
