extends Node3D
const C = preload("circuit.gd")
var route_index := 0
var path := C.route(0)
var distance := 0.0
var aerial := false:
	set(value):
		aerial = value
		traffic.billboards(not value)
var car := preload("hatch.gd").new()
var paused := false
var manual := true
var controls := {}
var trigger := false
var traffic := preload("traffic.gd").new()
var heading := 0.0

func _ready() -> void:
	car.collision_layer = 4
	car.collision_mask = 17
	add_child(car)
	add_child(traffic)
	if OS.is_debug_build() and DisplayServer.get_name()!="headless":
		var metrics := preload("metrics.gd").new()
		metrics.traffic = traffic
		add_child(metrics)
	restart()
	$Camera.position = car.position + Vector3(0,4.7,9)
	$Camera.look_at(car.position + Vector3.FORWARD*6)

func restart() -> void:
	car.reset()
	traffic.reset()
	traffic.visible = manual
	heading = 0
	paused = false
	trigger = false
	distance = 0
	controls.clear()

func next() -> void:
	if manual:
		manual = false
		route_index = 0
	else:
		route_index = (route_index+1)%4
	path = C.route(route_index)
	restart()

func at(offset: float) -> Vector3:
	return path.sample_baked(fposmod(distance+offset,path.get_baked_length()))

func _physics_process(delta: float) -> void:
	if not paused:
		if manual:
			var steer := float(controls.has("right") or Input.is_action_pressed("ui_right"))-float(controls.has("left") or Input.is_action_pressed("ui_left"))
			var brake := controls.has("brake") or Input.is_action_pressed("ui_down")
			car.drive(delta,steer,brake,trigger)
			traffic.step(delta,car,$Camera)
			trigger = false
		else:
			distance += delta*16
			car.position = at(0)
			car.look_at(at(2))
			car.speed = 16
	camera_step(delta)

func camera_step(dt: float) -> void:
	var cam: Camera3D = $Camera
	if aerial:
		cam.position = Vector3(0,234,0)
		cam.look_at(Vector3.ZERO,Vector3.RIGHT)
		cam.fov = 58
		return
	if not manual:
		cam.position = at(-10)+Vector3.UP*4.4
		cam.look_at(at(6))
		cam.fov = 58
		return
	heading = lerp_angle(heading,car.rotation.y,1-exp(-9*dt))
	var behind := Vector3.BACK.rotated(Vector3.UP,heading)
	var focus := car.position+Vector3.UP*1.3
	var desired := focus+behind*9+Vector3.UP*3.4
	var query := PhysicsRayQueryParameters3D.create(focus,desired,1,[car.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	cam.position = desired if hit.is_empty() else hit.position+hit.normal*0.3
	cam.look_at(car.position-behind*6)
	cam.fov = lerpf(cam.fov,65 if car.boost>0 else 58,1-exp(-4*dt))
