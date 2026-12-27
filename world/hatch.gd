extends CharacterBody3D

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
var model := Node3D.new()
var wheels: Array[MeshInstance3D] = []
var lights: Array[MeshInstance3D] = []
var brake_material := StandardMaterial3D.new()

func _ready() -> void:
	floor_snap_length = 0.28
	floor_constant_speed = true
	floor_stop_on_slope = true
	for z in [-1.05,0.0,1.05]:
		var collider := CollisionShape3D.new()
		var shape := SphereShape3D.new()
		shape.radius = 0.93
		collider.shape = shape
		collider.position = Vector3(0,0.93,z)
		add_child(collider)
	add_child(model)
	var paint := Color("ffb600")
	var glass := Color("17263b")
	part(Vector3(0,0.66,0),Vector3(1.85,0.73,4.1),paint)
	part(Vector3(0,1.2,0.25),Vector3(1.65,0.55,2.45),glass)
	part(Vector3(0,1.51,0.25),Vector3(1.69,0.1,2.45),paint)
	part(Vector3(0,1.47,1.54),Vector3(1.72,0.08,0.28),glass)
	part(Vector3(0,0.38,2.04),Vector3(1.76,0.19,0.12),glass)
	part(Vector3(0,0.68,2.06),Vector3(0.57,0.21,0.04),Color.WHITE)
	for side in [-1,1]:
		part(Vector3(side*0.8,1.2,1.43),Vector3(0.12,0.53,0.12),paint)
		part(Vector3(side*0.82,1.2,0),Vector3(0.1,0.53,0.12),glass)
		part(Vector3(side*0.98,1.05,-0.83),Vector3(0.25,0.15,0.2),paint)
		var lamp := part(Vector3(side*0.67,0.84,2.06),Vector3(0.46,0.19,0.06),Color.RED)
		lamp.material_override = brake_material
		lights.append(part(Vector3(side*0.52,0.28,2.1),Vector3(0.26,0.1,0.45),Color.CYAN))
		for z in [-1.32,1.32]:
			var wheel := MeshInstance3D.new()
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 0.36
			cylinder.bottom_radius = 0.36
			cylinder.height = 0.24
			cylinder.radial_segments = 16
			var rubber := StandardMaterial3D.new()
			rubber.albedo_color = Color("171a24")
			cylinder.material = rubber
			wheel.mesh = cylinder
			wheel.position = Vector3(side*0.86,0.36,z)
			wheel.rotation.z = PI/2
			model.add_child(wheel)
			wheels.append(wheel)
	effects(false)

func part(pos: Vector3,dimensions: Vector3,tint: Color) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mesh.material = mat
	visual.mesh = mesh
	visual.position = pos
	model.add_child(visual)
	return visual

func effects(brake: bool) -> void:
	brake_material.albedo_color = Color.WHITE if reversing else (Color("ff2626") if brake else Color("991622"))
	brake_material.emission_enabled = brake
	brake_material.emission = Color.WHITE if reversing else Color("ff2020")
	for light in lights:
		light.visible = boost>0

func reset() -> void:
	position = Vector3(4,0.35,70)
	position.y += preload("circuit.gd").height(position.z)
	rotation = Vector3.ZERO
	model.rotation = Vector3.ZERO
	velocity = Vector3.ZERO
	speed = 0
	drift = false
	reversing = false
	brake_hold = 0
	effects(false)

func drive(dt: float, steer: float, brake: bool, nitro: bool) -> void:
	if boost>0:
		boost = maxf(0,boost-dt)
		if boost == 0:
			cooldown = recharge
	else:
		cooldown = maxf(0,cooldown-dt)
		if nitro and not brake and not reversing and cooldown == 0 and is_on_floor():
			boost = nitro_duration
	var grounded := is_on_floor()
	if not brake:
		brake_hold = 0
		if speed < 0.1:
			reversing = false
	elif grounded and speed < 0.1:
		brake_hold += dt
		if brake_hold >= reverse_delay:
			reversing = true
	elif not reversing:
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
		velocity = Vector3(planar.x,0,planar.z)
		# Carry the ramp's upward velocity over its lip.
		var normal := get_floor_normal()
		if normal.y > 0 and normal.y < 0.98:
			velocity.y = maxf(0,-planar.dot(normal)/normal.y)
	else:
		velocity.y -= 21.0*dt
	move_and_slide()
	speed = Vector2(velocity.x,velocity.z).length()
	var slope := get_floor_normal() if is_on_floor() else Vector3.UP
	var pitch := atan2(slope.dot(basis.z),slope.y)
	model.rotation.x = lerp_angle(model.rotation.x,pitch,1-exp(-10*dt))
	model.rotation.z = lerpf(model.rotation.z,-steer*minf(speed*0.003,0.08),1-exp(-9*dt))
	for wheel in wheels:
		wheel.rotation.y = -steer*0.35 if wheel.position.z<0 else 0.0
	effects(brake)
	if position.y < -12:
		reset()
