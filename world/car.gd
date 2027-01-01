extends CharacterBody3D
# The vehicle of the player, whichever of the four it is: see vehicle.gd.
# Its body slides along the streets and never tips over. What is seen of it, the
# suspension, the leaning and the jolts, is worked out apart, at the end of drive(),
# and never reaches how it moves.
signal landed(force: float)
signal bumped(at: Vector3,force: float)
const Relief = preload("city_relief.gd")
const Mesher = preload("mesher.gd")
const Vehicle = preload("vehicle.gd")
const VehicleMaterials = preload("materials/vehicle_materials.gd")
const FleetCatalog = preload("fleet_catalog.gd")
# The same for all of them.
const NITRO := 1.3
const NITRO_PULL := 1.8
const GRAVITY := 21.0
# This far under the asphalt, the car has passed through it.
const SUNK := 1.0
const GRIP := 20.0
# Seconds that a drift takes to set in, and the tires to hold again.
const SLIDE_IN := 0.1
const SLIDE_OUT := 0.3
# Thrown by another player: seconds that the tires take to hold again, metres per second
# that they scrub off sideways in each second, at first and at the end, and how far it
# turns, in radians per second, and how soon that stops.
const REEL := 0.9
const SCRUB := Vector2(9,30)
const WHIRL := 2.4
const CALM := 4.0
# Metres per second lost in each second while drifting, and above the top speed.
const DRIFT_LOSS := 5.0
const COAST := 5.0
# It takes off where the street falls away this much faster than it does, in metres
# per second, and only from this speed on. Less than that it takes in its stride.
const LIP := 3.0
const TAKEOFF := 12.0
# Radians per second in the air: of its nose, and of where it is going.
const AIR_TURN := 0.9
const AIR_DRIFT := 0.3
# How far below the wheels the street still counts.
const DROP := 1.2
# Springs of what is seen of it: stiffness and damping.
const SPRING := 190.0
const DAMPING := 15.0

var data: Vehicle = Vehicle.open("hatch")
var size := Vector3.ONE
var mass := 1000.0
@export var top_speed := 24.0
@export var acceleration := 8.0
@export var braking := 17.0
@export var nitro_duration := 5.0
@export var reverse_delay := 0.5
@export var reverse_limit := 7.0
var reversing := false
var brake_hold := 0.0
@export var recharge := 30.0
# Where the wheels are, from -1 to 1.
var lock := 0.0
# 0: the tires hold, 1: they slide.
var slide := 0.0
# How steep the street under the wheels is, and how fast it was last going up.
var grade := 0.0
var carry := -INF
var crest := 0.0
var flying := false
# It left over an edge at the end of the last step.
var over := false
var ground := PackedFloat32Array([0,0,0,0])
var ray := PhysicsRayQueryParameters3D.new()
# Height, pitch and roll of the body over its wheels, and how fast they change.
var sway := Vector3.ZERO
var swing := Vector3.ZERO
var bump_rest := 0.0
# See reel().
var reeling := 0.0
var whirl := 0.0
var hop := 0.0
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
var hull := CollisionShape3D.new()
var wheels: Array[MeshInstance3D] = []
var lights: Array[MeshInstance3D] = []
var body_visual: MeshInstance3D
var brake_material := StandardMaterial3D.new()

func _ready() -> void:
	floor_snap_length = 0.28
	floor_constant_speed = true
	floor_stop_on_slope = true
	# Otherwise the engine stops the car dead, now and then, while it scrapes along a wall
	# that a street climbs towards: the corner between both is a little less than square.
	floor_block_on_wall = false
	# On top of a wreck the engine would carry the car along and, when it leaves, give it
	# the speed of the wreck too. The car pushes the wreck, so it grew at every step.
	platform_floor_layers = 0
	platform_on_leave = PLATFORM_ON_LEAVE_DO_NOTHING
	ray.collision_mask = 1
	ray.exclude = [get_rid()]
	add_child(hull)
	add_child(model)
	take(data)

# Becomes another of the vehicles.
func take(vehicle: Vehicle) -> void:
	data = vehicle
	size = data.size
	mass = data.mass
	top_speed = data.top_speed
	acceleration = data.acceleration
	braking = data.braking
	# Before it is in the world, _ready() does the rest.
	if not hull.get_parent():
		return
	# One lying capsule takes less than half of the time of three balls in a row, which
	# have the same outline: the engine compares each shape with every triangle around.
	var shape := CapsuleShape3D.new()
	shape.radius = size.x/2+0.005
	shape.height = size.z-0.14
	hull.shape = shape
	hull.position.y = shape.radius
	hull.rotation.x = PI/2
	build()

func build() -> void:
	for part_of in model.get_children():
		part_of.free()
	wheels.clear()
	lights.clear()
	body_visual = null
	var paint := data.paint
	var w := size.x
	var h := size.y
	var tail := size.z/2
	var flame := Mesher.new()
	flame.box(Vector3.ZERO,Vector3(0.26,0.1,0.45),Color.CYAN)
	var flame_mesh := flame.commit()
	for side in [-1,1]:
		lights.append(part(flame_mesh,Vector3(side*0.52,0.28,tail+0.05)))
	var fleet_mesh := FleetCatalog.load_mesh_sync(data.model_id) if not data.model_id.is_empty() else null
	if fleet_mesh:
		# Use the exact same standardized mesh, shader and proportions as the NPC fleet.
		var bb := fleet_mesh.get_aabb()
		body_visual = part(fleet_mesh, Vector3(0.0, -bb.position.y, 0.0))
		VehicleMaterials.paint_instance(body_visual, paint, Color("f4f6f8"), 0, false)
		# Keep lightweight invisible wheel anchors so suspension, dust and drift smoke work identically.
		for z: float in [-data.axle,data.axle]:
			for side in [-1,1]:
				var anchor := MeshInstance3D.new()
				anchor.position = Vector3(side*(w/2-0.07),data.wheel,z)
				model.add_child(anchor)
				wheels.append(anchor)
		effects(false)
		return
	# Procedural fallback if --sem-frota is passed or mesh is unavailable.
	var glass := Color("17263b")
	var body := Mesher.new(true, size.y)
	var front := data.cabin.x
	var back := data.cabin.y
	var middle := (front+back)/2
	# Windows all the way to the tail, unless a good part of it is closed.
	var van := data.closed<back-0.1
	var windows := (data.closed if van else back)-front
	body.box(Vector3(0,0.66,0),Vector3(w,0.73,size.z),paint)
	# The roof, what is closed under it and the windows.
	body.box(Vector3(0,h-0.05,middle),Vector3(w-0.16,0.1,back-front),paint)
	body.box(Vector3(0,(h+0.88)/2,front+windows/2),Vector3(w-0.2,h-0.95,windows),glass)
	if van:
		body.box(Vector3(0,(h+0.88)/2,(data.closed+back)/2),Vector3(w-0.06,h-0.95,back-data.closed),paint)
	if data.rack:
		for side in [-1,1]:
			body.box(Vector3(side*(w/2-0.16),h+0.06,middle+0.1),Vector3(0.06,0.07,back-front-0.5),glass)
	body.box(Vector3(0,0.38,tail-0.01),Vector3(w-0.09,0.19,0.12),glass)
	body.box(Vector3(0,0.68,tail+0.01),Vector3(0.57,0.21,0.04),Color.WHITE)
	brake_material.emission_enabled = true
	var tire := Mesher.new(true, data.wheel*2)
	tire.drum(Vector3.ZERO,data.wheel,0.24,Color("171a24"),16)
	var wheel_mesh := tire.commit()
	for side in [-1,1]:
		for z: float in [front+0.05,data.closed if van else back-0.05]:
			body.box(Vector3(side*(w/2-0.12),(h+0.88)/2,z),Vector3(0.12,h-0.95,0.12),paint)
		body.box(Vector3(side*(w/2+0.05),1.05,front+0.15),Vector3(0.25,0.15,0.2),paint)
		body.box(Vector3(side*w*0.34,0.8,-tail),Vector3(0.42,0.17,0.06),Color("fff5c6"))
		var lamp := BoxMesh.new()
		lamp.size = Vector3(0.46,0.19,0.06)
		lamp.material = brake_material
		part(lamp,Vector3(side*(w/2-0.26),0.84,tail+0.01))
	# Front left, front right, rear left and rear right.
	for z: float in [-data.axle,data.axle]:
		for side in [-1,1]:
			var wh := part(wheel_mesh,Vector3(side*(w/2-0.07),data.wheel,z))
			VehicleMaterials.paint_instance(wh, Color("171a24"))
			wheels.append(wh)
	body_visual = part(body.commit(),Vector3.ZERO)
	VehicleMaterials.paint_instance(body_visual, paint)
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
	if body_visual:
		VehicleMaterials.set_lights(body_visual, 0.0, 1.0 if brake else 0.0, 1.0 if reversing else 0.0)
	for light in lights:
		light.visible = boost>0

# Another place to start from, such as the track of the tests.
var home: Variant = null

func reset() -> void:
	# Avenida Paulista, towards the east.
	position = Vector3(-470,0.55,693)
	position.y += Relief.terrain(position.x,position.z)
	rotation = Vector3(0,-PI/2,0)
	model.transform = Transform3D.IDENTITY
	velocity = Vector3.ZERO
	speed = 0
	lock = 0
	slide = 0
	grade = 0
	carry = -INF
	crest = 0
	flying = false
	over = false
	sway = Vector3.ZERO
	swing = Vector3.ZERO
	drift = false
	reversing = false
	pedal = false
	brake_hold = 0
	jam = 0
	held = false
	calm()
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
	var down := PhysicsRayQueryParameters3D.create(position+Vector3.UP*1.2,position,1)
	var street := get_world_3d().direct_space_state.intersect_ray(down)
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

# How high the street is under each wheel, from the bottom of the car.
func feel() -> void:
	var space := get_world_3d().direct_space_state
	for i in 4:
		var at := transform*Vector3((size.x/2-0.07)*(1 if i%2 else -1),0,data.axle*(1 if i>1 else -1))
		ray.from = at+Vector3.UP*0.9
		ray.to = at+Vector3.DOWN*DROP
		var hit := space.intersect_ray(ray)
		ground[i] = hit.position.y-position.y if hit else -DROP

# Whether the street has just fallen away from under it. A car that climbs keeps going
# up over the edge, and one that comes to a steep way down keeps going straight. The
# wheels are far apart, so a kerb is not an edge.
func takes_off(pace: float,dt: float) -> bool:
	var climb := grade*pace
	crest += dt
	if climb>=carry:
		carry = climb
		crest = 0
	elif crest>maxf(0.1,data.axle*2/maxf(pace,1)+0.02):
		carry = maxf(climb,carry-GRAVITY*dt)
	return pace>TAKEOFF and carry-climb>LIP

func drive(dt: float, steer: float, brake: bool, nitro: bool, whip := 0.0, no_reverse := false, force_reverse := false) -> void:
	if held:
		steer = 0
		brake = true
		nitro = false
		whip = 0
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
	var grounded := (is_on_floor() or stuck) and not over
	var leaving := false
	over = false
	if force_reverse:
		brake = true
		if grounded and speed < 0.1:
			reversing = true
			brake_hold = reverse_delay
		elif not reversing:
			brake_hold = 0
	elif not brake or no_reverse:
		brake_hold = 0
		if speed < 0.1:
			reversing = false
	elif grounded and speed < 0.1:
		brake_hold += dt
		if brake_hold >= reverse_delay:
			reversing = true
	elif not reversing and speed >= 0.1:
		brake_hold = 0
	var whipping := grounded and not reversing and whip>0.0 and absf(steer)>0.1 and speed>8
	var braking_drift := grounded and not reversing and brake and absf(steer)>0.1 and speed>8
	drift = braking_drift or (whipping and whip>0.55)
	lock = move_toward(lock,steer,data.reply*dt)
	var target_slide := maxf(1.0 if braking_drift else 0.0,whip if whipping else 0.0)
	slide = move_toward(slide,target_slide,dt/(SLIDE_IN if target_slide>slide else SLIDE_OUT))
	var planar := Vector3(velocity.x,0,velocity.z)
	var turn := lerpf(data.turn_slow,data.turn_fast,clampf(speed/top_speed,0,1))
	turn *= -1.0 if reversing else lerpf(1,1.4,slide)
	rotation.y += whirl*dt
	whirl = move_toward(whirl,0,CALM*dt)
	feel()
	floor_snap_length = 0.28
	if grounded:
		var response := 0.8 if is_on_wall() and speed<3 else clampf(speed/3,0,1)
		rotation.y -= lock*turn*dt*response
		var forward := basis.z if reversing else -basis.z
		var target := top_speed*(NITRO if boost>0 else 1.0)
		if whipping and not brake:
			target *= lerpf(1.0,0.9,slide)
		var pace := planar.length()
		# It pulls hardest from a stop, and brakes hardest when it is about to.
		var share := clampf(pace/target,0,1)
		var rate := acceleration*lerpf(1.25,0.5,share*share)*(NITRO_PULL if boost>0 else 1.0)
		if pace>target:
			rate = COAST
		if reversing:
			target = reverse_limit if brake and not no_reverse else 0.0
			rate = 5.0 if brake and not no_reverse else braking
		elif brake:
			target = 0
			rate = DRIFT_LOSS if braking_drift else braking*lerpf(1.15,0.9,share)
		if reeling>0:
			planar = slither(planar,forward,target,rate,dt)
		else:
			var magnitude := move_toward(pace,target,rate*dt)
			var heading := planar.normalized().lerp(forward,1-exp(-lerpf(GRIP,data.slip,slide)*dt)).normalized()
			planar = heading*magnitude
		# Wedged, it keeps weighing down, so it drops as soon as there is room.
		velocity = Vector3(planar.x,-2.0 if stuck and not is_on_floor() else 0.0,planar.z)
		grade = (ground[0]+ground[1]-ground[2]-ground[3])/(4*data.axle)
		if is_on_floor() and not reversing:
			if takes_off(planar.dot(-basis.z),dt):
				velocity.y = carry
				floor_snap_length = 0
				leaving = true
		else:
			carry = -INF
		if hop>0:
			velocity.y = hop
			floor_snap_length = 0
			leaving = true
		hop = 0
	else:
		flying = true
		velocity.y -= GRAVITY*dt
		# A little say in the air: enough to aim, not to fly.
		rotation.y -= lock*AIR_TURN*dt
		var bent := planar.rotated(Vector3.UP,-lock*AIR_DRIFT*dt)
		velocity.x = bent.x
		velocity.z = bent.z
	var before := velocity
	var from := position
	var began := Time.get_ticks_usec()
	move_and_slide()
	cost += Time.get_ticks_usec()-began
	# The corner of a kerb is no ramp, though the engine slides it up as if it were.
	var rise := position.y-from.y-maxf(grade,0)*speed*dt
	if grounded and not leaving and rise>0.05 and not is_on_floor():
		floor_snap_length = rise+0.28
		apply_floor_snap()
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
		# In a corner the engine leaves it all of its speed, though it no longer moves.
		var real := Vector2(position.x-from.x,position.z-from.z).length()/dt
		if is_on_wall() and real<speed*0.5:
			velocity.x *= real/speed
			velocity.z *= real/speed
			speed = real
	# The nose is past the top of a slope and the engine sets it down there: that is
	# where it takes off.
	if grounded and not leaving and carry>LIP and speed>TAKEOFF and is_on_floor() and position.y<from.y-0.01 and grade*speed>LIP:
		position.y = from.y+carry*dt
		velocity.y = carry
		over = true
		flying = true
	# With its tail still on the edge it has not left yet, and tries again.
	elif leaving and not is_on_floor():
		flying = true
	elif flying and is_on_floor():
		flying = false
		# Whatever it was climbing before is of no use here.
		carry = -INF
		var force := maxf(0,-before.y)
		swing.x -= minf(force*0.22,2.2)
		if force>2:
			landed.emit(force)
	contacts(before,dt)
	settle(dt,steer)
	effects(brake)
	var ground := Relief.terrain(position.x,position.z)
	# Something heavy on top of it may press it through the asphalt, which has nothing
	# under it: back on top, where it was. A tunnel or an open cut has a floor.
	if position.y<ground-SUNK and not is_on_floor() and bottomless():
		position.y = ground+0.2
		velocity.y = 0
		carry = -INF
		flying = false
		reset_physics_interpolation()
	# Below the ground of the city, which goes down to -16 m by the river, and
	# below its tunnels.
	elif position.y < minf(0,ground)-12:
		reset()

func bottomless() -> bool:
	var ray := PhysicsRayQueryParameters3D.create(position+Vector3.UP*0.1,position+Vector3.DOWN*40,1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

# Blows against walls and whatever else does not give way.
func contacts(before: Vector3,dt: float) -> void:
	bump_rest = maxf(0,bump_rest-dt)
	if bump_rest>0 or not is_on_wall():
		return
	for i in get_slide_collision_count():
		var contact := get_slide_collision(i)
		var normal := contact.get_normal()
		var force := -before.dot(normal)
		if normal.y<0.5 and force>3 and contact.get_collider() is StaticBody3D:
			bump_rest = 0.2
			jolt(normal*force*0.6)
			bumped.emit(contact.get_position(),force)
			return

# Stands still at once.
# The body pitches forward on its springs and swings back.
func dive(hard: float) -> void:
	sway.x += 0.1*hard
	sway.y -= 0.2*hard
	swing.y -= 0.9*hard

func halt() -> void:
	velocity = Vector3.ZERO
	speed = 0
	slide = 0
	drift = false
	reversing = false
	calm()

# Thrown by another player, as a vehicle of the traffic would be, but on its wheels and
# with somebody at the wheel: it slides away, turns according to where it was hit, may
# leave the ground for a moment, and the driver has it back in less than a second.
func reel(change: Vector3,at: Vector3) -> void:
	change.y = 0
	velocity += change
	var gain := change.length()
	var arm := at-position
	# Hit again before it has recovered, it does not turn as much.
	whirl = clampf(whirl+(arm.z*change.x-arm.x*change.z)*4/(size.x*size.x+size.z*size.z)*(0.4 if reeling>0 else 1.0),-WHIRL,WHIRL)
	reeling = maxf(reeling,clampf(gain/10,0.1,REEL))
	hop = clampf((gain-9)*0.36,0,4)
	jolt(change)
	var local := change*basis
	swing += Vector3(0,clampf(-local.z*0.15,-3,3),clampf(local.x*0.2,-3.5,3.5))

func calm() -> void:
	reeling = 0
	whirl = 0
	hop = 0

# While the tires slide, the speed it was given goes on by itself, whatever way the nose
# points, and what the engine and the brakes do is added to it.
func slither(planar: Vector3,forward: Vector3,target: float,rate: float,dt: float) -> Vector3:
	var ahead := planar.dot(forward)
	var aside := planar-forward*ahead
	aside = aside.move_toward(Vector3.ZERO,lerpf(SCRUB.y,SCRUB.x,reeling/REEL)*dt)
	reeling = maxf(0,reeling-dt)
	if ahead< -0.5:
		# Thrown backwards: the wheels stop it before they pull it forward.
		rate = maxf(rate,braking)
		reeling = maxf(reeling,dt)
	return forward*move_toward(ahead,target,rate*dt)+aside

# A push that the body shows over its wheels, in metres per second.
func jolt(push: Vector3) -> void:
	var local := push*basis
	swing += Vector3(minf(push.length()*0.05,1),clampf(-local.z*0.12,-2,2),clampf(local.x*0.16,-2.4,2.4))

# The body over its springs, and each wheel on the street under it.
func settle(dt: float,steer: float) -> void:
	var goal := Vector3.ZERO
	if flying:
		goal.y = clampf(atan2(velocity.y,maxf(speed,8))*0.6,-0.35,0.35)
	else:
		var wide := size.x-0.14
		goal.x = clampf((ground[0]+ground[1]+ground[2]+ground[3])/4,-0.6,0.4)
		goal.y = atan2(ground[0]+ground[1]-ground[2]-ground[3],4*data.axle)
		goal.z = clampf(atan2(ground[1]+ground[3]-ground[0]-ground[2],2*wide),-0.35,0.35)
		# It dips when it brakes, sits back when it pulls and leans out of a bend.
		goal.y += -0.035 if pedal and speed>1 and not reversing else (0.03 if boost>0 else 0.0)
		goal.z += steer*minf(speed*0.003,0.08)
	# Two short steps, so that stiff springs never swing out.
	for i in 2:
		swing += ((goal-sway)*SPRING-swing*DAMPING)*dt/2
		sway += swing*dt/2
	# As far as the springs let it.
	var rest := Vector3(clampf(sway.x,goal.x-0.14,goal.x+0.12),clampf(sway.y,goal.y-0.3,goal.y+0.3),clampf(sway.z,goal.z-0.3,goal.z+0.3))
	for i in 3:
		if rest[i]!=sway[i]:
			sway[i] = rest[i]
			swing[i] = 0
	model.position.y = sway.x
	model.rotation = Vector3(sway.y,0,sway.z)
	for i in 4:
		var wheel := wheels[i]
		var above := (model.transform*Vector3(wheel.position.x,data.wheel,wheel.position.z)).y-data.wheel
		var reach := -0.12 if flying else clampf(ground[i]-above,-0.15,0.15)
		wheel.position.y = lerpf(wheel.position.y,data.wheel+reach,1-exp(-25*dt))
		wheel.rotation.y = -lock*0.35 if i<2 else 0.0
