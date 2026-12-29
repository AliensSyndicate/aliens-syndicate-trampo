extends CharacterBody3D
const Relief = preload("city_relief.gd")
const Mesher = preload("mesher.gd")

@export var top_speed := 24.0
@export var acceleration := 8.0
@export var braking := 17.0
@export var nitro_duration := 5.0
@export var reverse_delay := 0.5
@export var reverse_limit := 7.0
var reversing := false
var brake_hold := 0.0
@export var recharge := 30.0
var boost := 0.0
var cooldown := 0.0
var drift := false
var speed := 0.0
var stuck := false
# For how long it has been pushing wrecks that do not give way.
var jam := 0.0
# Whether the brake is being held, for whoever watches the car.
var pedal := false
# Somebody is getting in or out: it stays where it is.
var held := false
# Microseconds that the engine takes to move it, read and cleared by metrics.gd.
var cost := 0
var model := Node3D.new()
var wheels: Array[MeshInstance3D] = []
var lights: Array[MeshInstance3D] = []
var brake_material := StandardMaterial3D.new()

func _ready() -> void:
	floor_snap_length = 0.28
	floor_constant_speed = true
	floor_stop_on_slope = true
	# One lying capsule takes less than half of the time of three balls in a row, which
	# have the same outline: the engine compares each shape with every triangle around.
	var shape := CapsuleShape3D.new()
	shape.radius = 0.93
	shape.height = 2*(1.05+shape.radius)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = shape.radius
	collider.rotation.x = PI/2
	add_child(collider)
	add_child(model)
	var paint := Color("ffb600")
	var glass := Color("17263b")
	var body := Mesher.new()
	body.box(Vector3(0,0.66,0),Vector3(1.85,0.73,4.1),paint)
	body.box(Vector3(0,1.2,0.25),Vector3(1.65,0.55,2.45),glass)
	body.box(Vector3(0,1.51,0.25),Vector3(1.69,0.1,2.45),paint)
	body.box(Vector3(0,1.47,1.54),Vector3(1.72,0.08,0.28),glass)
	body.box(Vector3(0,0.38,2.04),Vector3(1.76,0.19,0.12),glass)
	body.box(Vector3(0,0.68,2.06),Vector3(0.57,0.21,0.04),Color.WHITE)
	brake_material.emission_enabled = true
	var tire := Mesher.new()
	tire.drum(Vector3.ZERO,0.36,0.24,Color("171a24"),16)
	var wheel_mesh := tire.commit()
	var flame := Mesher.new()
	flame.box(Vector3.ZERO,Vector3(0.26,0.1,0.45),Color.CYAN)
	var flame_mesh := flame.commit()
	for side in [-1,1]:
		body.box(Vector3(side*0.8,1.2,1.43),Vector3(0.12,0.53,0.12),paint)
		body.box(Vector3(side*0.82,1.2,0),Vector3(0.1,0.53,0.12),glass)
		body.box(Vector3(side*0.98,1.05,-0.83),Vector3(0.25,0.15,0.2),paint)
		var lamp := BoxMesh.new()
		lamp.size = Vector3(0.46,0.19,0.06)
		lamp.material = brake_material
		part(lamp,Vector3(side*0.67,0.84,2.06))
		lights.append(part(flame_mesh,Vector3(side*0.52,0.28,2.1)))
		for z in [-1.32,1.32]:
			wheels.append(part(wheel_mesh,Vector3(side*0.86,0.36,z)))
	part(body.commit(),Vector3.ZERO)
	effects(false)

func part(mesh: Mesh,pos: Vector3) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position = pos
	model.add_child(visual)
	return visual

func effects(brake: bool) -> void:
	brake_material.albedo_color = Color.WHITE if reversing else (Color("ff2626") if brake else Color("991622"))
	brake_material.emission = (Color.WHITE if reversing else Color("ff2020")) if brake else Color.BLACK
	for light in lights:
		light.visible = boost>0

# Another place to start from, such as the track of the tests.
var home: Variant = null

func reset() -> void:
	# Avenida Paulista, towards the east.
	position = Vector3(-232,0.55,934)
	position.y += Relief.terrain(position.x,position.z)
	rotation = Vector3(0,-1.5815,0)
	model.rotation = Vector3.ZERO
	velocity = Vector3.ZERO
	speed = 0
	drift = false
	reversing = false
	pedal = false
	brake_hold = 0
	jam = 0
	held = false
	if home!=null:
		transform = home
	effects(false)

# Touching a loose wreck must not act as a wall. How much speed it costs is
# settled by its mass in traffic_body.shove().
# Where two triangles of the ground meet, the engine now and then reports a ceiling
# under the wheels, and the car would stop dead on a smooth road. Nothing that is
# below the car can press it down.
func phantom() -> bool:
	for i in get_slide_collision_count():
		var contact := get_slide_collision(i)
		for j in contact.get_collision_count():
			if contact.get_normal(j).y< -0.5 and contact.get_position(j).y<position.y+0.5:
				return true
	return false

# A vehicle that rolled over the car would press it through the street, since the car
# gives way to what it touches: the street holds, and the vehicle is thrown off.
func hold_up() -> void:
	var above: RigidBody3D
	for i in get_slide_collision_count():
		var contact := get_slide_collision(i)
		for j in contact.get_collision_count():
			if contact.get_normal(j).y< -0.5 and contact.get_collider(j) is RigidBody3D:
				above = contact.get_collider(j)
	if not above:
		return
	var ray := PhysicsRayQueryParameters3D.create(position+Vector3.UP*1.2,position,1)
	var street := get_world_3d().direct_space_state.intersect_ray(ray)
	if street and street.normal.y>0.5:
		position.y = street.position.y
	above.linear_velocity.y = maxf(above.linear_velocity.y,2.5)

func pushing() -> bool:
	var wreck := false
	for i in get_slide_collision_count():
		var contact := get_slide_collision(i)
		# One report can hold the ground and a wreck at the same time.
		for j in contact.get_collision_count():
			if contact.get_normal(j).y>0.7:
				continue
			if not contact.get_collider(j) is RigidBody3D:
				return false
			wreck = true
	return wreck

func drive(dt: float, steer: float, brake: bool, nitro: bool) -> void:
	if held:
		steer = 0
		brake = true
		nitro = false
		reversing = false
		brake_hold = 0
	pedal = brake
	if boost>0:
		boost = maxf(0,boost-dt)
		if boost == 0:
			cooldown = recharge
	else:
		cooldown = maxf(0,cooldown-dt)
		if nitro and not brake and not reversing and cooldown == 0 and is_on_floor():
			boost = nitro_duration
	# Wedged between two walls the ground may not count as floor, yet it holds the car.
	var grounded := is_on_floor() or stuck
	if not brake:
		brake_hold = 0
		if speed < 0.1:
			reversing = false
	elif grounded and speed < 0.1:
		brake_hold += dt
		if brake_hold >= reverse_delay:
			reversing = true
	elif not reversing and speed >= 0.1:
		brake_hold = 0
	drift = grounded and not reversing and brake and absf(steer)>0.1 and speed>8
	var planar := Vector3(velocity.x,0,velocity.z)
	var turn := lerpf(2.15,1.05,clampf(speed/top_speed,0,1))
	turn *= -1.0 if reversing else (1.4 if drift else 1.0)
	if grounded:
		var response := 0.8 if is_on_wall() and speed<3 else clampf(speed/3,0,1)
		rotation.y -= steer*turn*dt*response
		var forward := basis.z if reversing else -basis.z
		var grip := 2.7 if drift else 15.0
		var target := top_speed*(1.3 if boost>0 else 1.0)
		var rate := acceleration*(1.8 if boost>0 else 1.0)
		if reversing:
			target = reverse_limit if brake else 0.0
			rate = 5.0 if brake else braking
		elif brake:
			target = 0
			rate = 5.0 if drift else braking
		var magnitude := move_toward(planar.length(),target,rate*dt)
		var heading := planar.normalized().lerp(forward,1-exp(-grip*dt)).normalized()
		planar = heading*magnitude
		# Wedged, it keeps weighing down, so it drops as soon as there is room.
		velocity = Vector3(planar.x,-2.0 if stuck and not is_on_floor() else 0.0,planar.z)
		# Carry the ramp's upward velocity over its lip.
		var normal := get_floor_normal()
		if normal.y > 0 and normal.y < 0.98:
			velocity.y = maxf(0,-planar.dot(normal)/normal.y)
	else:
		velocity.y -= 21.0*dt
	var before := velocity
	var from := position
	var began := Time.get_ticks_usec()
	move_and_slide()
	cost += Time.get_ticks_usec()-began
	if is_on_ceiling():
		if phantom():
			velocity = before
		hold_up()
	# Walls on both sides hold it up without counting as floor: it falls and falls
	# and goes nowhere. A real fall covers the distance its speed says.
	stuck = before.y<-1 and not is_on_floor() and from.y-position.y< -before.y*dt*0.3
	speed = Vector2(velocity.x,velocity.z).length()
	if pushing():
		var kept := Vector2(before.x,before.z)
		var moved := Vector2(position.x-from.x,position.z-from.z).length()
		jam = jam+dt if moved<kept.length()*dt*0.25 else 0.0
		speed = kept.length()
		if jam>0.25:
			# Wedged in: it leans on them no harder than at a walk, and stands still.
			kept = kept.limit_length(3)
			speed = moved/dt
		velocity.x = kept.x
		velocity.z = kept.y
	else:
		jam = 0
	var slope := get_floor_normal() if is_on_floor() else Vector3.UP
	var pitch := atan2(slope.dot(basis.z),slope.y)
	model.rotation.x = lerp_angle(model.rotation.x,pitch,1-exp(-10*dt))
	model.rotation.z = lerpf(model.rotation.z,-steer*minf(speed*0.003,0.08),1-exp(-9*dt))
	for wheel in wheels:
		wheel.rotation.y = -steer*0.35 if wheel.position.z<0 else 0.0
	effects(brake)
	# Below the ground of the city, which goes down to -16 m by the river, and
	# below its tunnels.
	if position.y < minf(0,Relief.terrain(position.x,position.z))-12:
		reset()
