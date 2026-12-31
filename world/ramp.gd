extends AnimatableBody3D
# The lowered bed of a tow truck as something to drive on: a wedge from the road up to
# the guard behind the cab, on the layer of the ground, so that the car climbs it like
# any slope. Its tail follows the road under it. Who comes up fast enough from behind is
# thrown over the cab.
# In the frame of the model (tools/vehicles/tow.py), from the ground: y up, z to the back.
const HINGE := Vector3(0,0.926,0.9)
const TIP := Vector3(0,0.015,4.067)
const HEAD := Vector3(0,1.68,-1.72)
const HALF := 1.17
# Speed towards the cab, over that of the truck, below which nobody is thrown.
const LAUNCH := 7.0
# How far the bed may turn from the way it was drawn.
const DOWN := 0.17
const UP := 0.13

var lift := 0.0
var sight := PhysicsRayQueryParameters3D.new()
var seen := Transform3D()
# The car that was thrown, and until when it is left alone.
var thrown: Node3D
var until := 0
var guard := CollisionShape3D.new()

func _init() -> void:
	name = "Ramp"
	sync_to_physics = false
	collision_layer = 1
	collision_mask = 0
	var wedge := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for x: float in [-HALF,HALF]:
		for p: Vector2 in [Vector2(TIP.y-0.07,TIP.z),Vector2(TIP.y,TIP.z),Vector2(HEAD.y,HEAD.z),
				Vector2(HEAD.y-0.3,HEAD.z),Vector2(TIP.y-0.07,TIP.z-0.7)]:
			points.append(Vector3(x,p.x-HINGE.y,p.y-HINGE.z))
	wedge.points = points
	var deck := CollisionShape3D.new()
	deck.shape = wedge
	add_child(deck)
	# Whoever climbs too slowly to jump stops at the guard.
	var wall := BoxShape3D.new()
	wall.size = Vector3(HALF*2,0.7,0.16)
	guard.shape = wall
	guard.position = Vector3(0,HEAD.y+0.3-HINGE.y,HEAD.z-0.1-HINGE.z)
	add_child(guard)

func truck() -> Node3D:
	return get_parent()

# From the ground under the truck, as the model was drawn.
func _ground() -> Transform3D:
	var body := truck()
	return body.global_transform*Transform3D(Basis.IDENTITY,Vector3.DOWN*body.size.y*0.5)

func _physics_process(dt: float) -> void:
	var body := truck()
	var on: bool = body.is_visible_in_tree() and not body.loose
	# Who was thrown goes over the guard, without catching on it.
	guard.disabled = Time.get_ticks_msec()<until
	collision_layer = 1 if on else 0
	if not on:
		seen = Transform3D()
		return
	var frame := _ground()
	var rest := TIP-HINGE
	var reach := Vector2(rest.y,rest.z).length()
	var drawn := asin(-rest.y/reach)
	# The road under the tail: nothing that moves is on the layer of the ground.
	var tail := frame*TIP
	sight.from = tail+Vector3.UP*1.2
	sight.to = tail+Vector3.DOWN*1.6
	sight.collision_mask = 1
	sight.exclude = [get_rid(),body.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(sight)
	var want := 0.0
	if hit:
		var height: float = (frame.affine_inverse()*(hit.position as Vector3)).y
		want = clampf(asin(clampf((HINGE.y-height-0.012)/reach,-1,1))-drawn,-UP,DOWN)
	# At once when the truck shows up somewhere, gently while it drives.
	if seen==Transform3D() or seen.origin.distance_squared_to(frame.origin)>16:
		lift = want
	else:
		lift = move_toward(lift,lerpf(lift,want,1-exp(-9*dt)),0.6*dt)
	seen = frame
	position = Vector3(0,HINGE.y-body.size.y*0.5,HINGE.z)
	rotation = Vector3(lift,0,0)
	var rig: Node3D = body.rig
	if rig and rig.bed:
		rig.bed.rotation.x = lift

# Is this car using the bed, or flying over the truck? Then it is not crashing into it.
# Near the top and fast enough, it is thrown.
func rides(car: CharacterBody3D) -> bool:
	var body := truck()
	if body.loose:
		return false
	var frame := _ground()
	var at := frame.affine_inverse()*car.position
	var now := Time.get_ticks_msec()
	if car==thrown and now<until:
		return true
	# Over the cab and the guard.
	if at.y>2.1 and absf(at.x)<2.2 and at.z>-6 and at.z<7:
		return true
	# From behind, along the truck: a touch on the side is a crash like any other.
	var way := -frame.basis.z
	var along := (-car.global_basis.z).dot(way)
	# The longer the car, the farther its middle is when its nose touches the truck.
	var reach: float = TIP.z+car.size.z*0.5+1.0
	if along<0.8 or absf(at.x)>HALF+0.05 or at.z<HEAD.z-0.4 or at.z>reach:
		return false
	var closing: float = car.velocity.dot(way)-body.motion.dot(way)
	# By its nose, so that even a long car is thrown before it reaches the guard.
	if at.z-car.size.z*0.5<0.2 and at.y>0.3 and closing>=LAUNCH:
		car.hop = clampf(9.0+closing*0.15,10.0,14.0)
		guard.set_deferred("disabled",true)
		thrown = car
		until = now+1500
	return true
