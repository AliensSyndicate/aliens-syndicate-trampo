extends RefCounted
# The shape of the place, felt with one ray per step. A roof overhead means a
# tunnel: the open air fades and the car starts to echo. Walls on both sides make
# a street ring a little. It reads the real scenery, so any tunnel the map gains
# works without being registered.
const LOOKS := [Vector3(0,1,0),Vector3(-1,0.15,0),Vector3(0,1,-0.9),Vector3(1,0.15,0),Vector3(0,1,0.9),Vector3(-1,1,0),Vector3(1,1,0)]
const ROOF := [0,2,4]
const REACH := 26.0
var hits := PackedFloat32Array()
var turn := 0
var ray := PhysicsRayQueryParameters3D.new()
# 0 in the open, 1 deep inside.
var covered := 0.0
# 0 in a square, 1 in a narrow street.
var walls := 0.0
var reverb: AudioEffectReverb
var door: AudioEffectLowPassFilter
var street := -1
var outdoors := -1
var shown := -1.0

func _init() -> void:
	hits.resize(LOOKS.size())
	hits.fill(1)
	ray.collision_mask = 1
	street = AudioServer.get_bus_index("Street")
	outdoors = AudioServer.get_bus_index("Outdoors")
	if street>=0:
		reverb = AudioServer.get_bus_effect(street,0)
	if outdoors>=0:
		door = AudioServer.get_bus_effect(outdoors,0)

func step(dt: float,space: PhysicsDirectSpaceState3D,frame: Transform3D) -> void:
	turn = (turn+1)%LOOKS.size()
	ray.from = frame.origin+Vector3.UP*1.6
	var way: Vector3 = (Basis(Vector3.UP,frame.basis.get_euler().y)*LOOKS[turn]).normalized()
	ray.to = ray.from+way*REACH
	var hit := space.intersect_ray(ray)
	hits[turn] = 1.0 if hit.is_empty() else ray.from.distance_to(hit.position)/REACH
	var roof := 0.0
	for i: int in ROOF:
		roof += float(hits[i]<0.7)
	# A footbridge is not a tunnel: two of three looks must meet something.
	covered = move_toward(covered,1.0 if roof>=2 else 0.0,dt/0.9)
	var sides := (2-hits[1]-hits[3]+(1-hits[5])+(1-hits[6]))/4
	walls = lerpf(walls,clampf(sides*1.3,0,1),1-exp(-dt/0.7))
	apply()

func apply() -> void:
	var now := covered+walls*0.1
	if absf(now-shown)<0.004 or not reverb or not door:
		return
	shown = now
	reverb.wet = lerpf(0.03+walls*0.07,0.42,covered)
	reverb.room_size = lerpf(0.32+walls*0.22,0.86,covered)
	reverb.damping = lerpf(0.6,0.28,covered)
	door.cutoff_hz = 20000*pow(0.035,covered)
	AudioServer.set_bus_volume_db(outdoors,-13*covered)

func reset() -> void:
	covered = 0
	hits.fill(1)
	shown = -1
	apply()
