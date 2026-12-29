extends Node3D
signal restarted
const Plan = preload("city_plan.gd")
const Network = preload("roads/network.gd")
const Soil = preload("soil.gd")
const Streets = preload("streets.gd")
const Walks = preload("crowd/walks.gd")
const Profile = preload("view/profile.gd")
# The automatic drives start near these places.
const SIGHTS := [Vector2(-230,929),Vector2(-225,-400),Vector2(80,-610),Vector2(500,260)]
var route_index := 0
var path := Curve3D.new()
var streets: Streets
# The streets of the city. Everybody who needs them asks here.
var network: Network = load(Network.HERE)
# The solid ground can only be measured once the first physics step has begun.
var landed := false
var distance := 0.0
const MIN_MAP_SIZE := 220.0
const MAX_MAP_SIZE := 2550.0
var aerial := false:
	set(value):
		aerial = value
		traffic.billboards(not value)
		if value:
			map_user_pan = false
			map_size = 2550.0 if paused else 720.0
			map_focus = Vector2(0,-145) if paused else Vector2(car.position.x,car.position.z)
var map_focus := Vector2(0,-145)
var map_size := 2550.0
var map_user_pan := false
var car := preload("hatch.gd").new()
var paused := false
var manual := true
var controls := {}
var trigger := false
var traffic := preload("traffic.gd").new()
var crowd := preload("crowd/crowd.gd").new()
var work := preload("../work/shift.gd").new()
var stage := preload("../audio/stage.gd").new()
var quality := preload("view/quality.gd").new()
var metrics: Node
# Brings the city as the car goes. The track of the tests has none.
var stream: Node3D:
	get:
		return stream if is_instance_valid(stream) else null
var heading := 0.0
var aerial_sky: Environment

func _ready() -> void:
	var labels := preload("city_labels.gd").new()
	labels.markers = $"../Centro".markers
	add_child(labels)
	aerial_sky = $"../World".environment.duplicate()
	aerial_sky.fog_enabled = false
	aerial_sky.background_mode = Environment.BG_COLOR
	aerial_sky.background_color = Color("273448")
	car.collision_layer = 4
	car.collision_mask = 17
	add_child(car)
	add_child(traffic)
	add_child(crowd)
	add_child(work)
	traffic.broke.connect(crowd.scatter)
	traffic.struck.connect(crowd.crash)
	stream = $"../Centro".stream
	add_child(quality)
	if OS.is_debug_build() and DisplayServer.get_name()!="headless":
		metrics = preload("metrics.gd").new()
		metrics.tour = self
		metrics.traffic = traffic
		metrics.crowd = crowd
		metrics.stage = stage
		metrics.work = work
		add_child(metrics)
	Soil.survey(get_world_3d(),func(x: float,z: float) -> float: return Plan.point(x,z).y)
	settle_in(Streets.open(network))
	$Camera.position = car.position + Vector3(0,4.7,9)
	$Camera.look_at(car.position + Vector3.FORWARD*6)
	add_child(stage)

# Hands the streets of a map to everybody who lives in them.
func settle_in(map: Streets) -> void:
	streets = map
	Walks.streets = map
	traffic.settle_in(map)
	restart()

func restart() -> void:
	car.reset()
	gather()
	traffic.visible = manual
	crowd.visible = manual
	work.reset()
	work.visible = manual
	heading = 0
	paused = false
	trigger = false
	distance = 0
	controls.clear()
	restarted.emit()

# Everybody and everything starts again around the car, wherever it has been put.
func gather() -> void:
	if stream:
		stream.arrive(PackedVector3Array([car.position]))
	traffic.look_from(car.position)
	crowd.focus = traffic.focus
	traffic.reset()
	crowd.reset()

func next() -> void:
	if manual:
		manual = false
		route_index = 0
	else:
		route_index = (route_index+1)%4
	path = streets.drive(SIGHTS[route_index])
	restart()

func at(offset: float) -> Vector3:
	var p := path.sample_baked(fposmod(distance+offset,path.get_baked_length()))
	# The line was drawn before the ground under most of it was there.
	return Soil.ground(Vector2(p.x,p.z))

func _physics_process(delta: float) -> void:
	if not landed:
		landed = true
		restart()
	if not paused:
		if stream:
			stream.step(PackedVector3Array([car.position]),PackedVector3Array([car.velocity if manual else -car.basis.z*16]))
		if manual:
			var steer := float(controls.has("right") or Input.is_action_pressed("ui_right"))-float(controls.has("left") or Input.is_action_pressed("ui_left"))
			var brake := controls.has("brake") or Input.is_action_pressed("ui_down")
			var before: Transform3D = car.transform
			car.drive(delta,steer,brake,trigger)
			traffic.walkers = crowd.on_road()
			traffic.step(delta,car,$Camera)
			crowd.step(delta,car,before,traffic)
			work.step(delta)
			trigger = false
		else:
			distance += delta*16
			car.position = at(0)
			car.look_at(at(2))
			car.speed = 16
	camera_step(delta)

func pan_map(delta_px: Vector2) -> void:
	if not aerial:
		return
	var view_h := maxf(1.0,get_viewport().get_visible_rect().size.y)
	var meters_per_px := map_size/view_h
	map_focus -= delta_px*meters_per_px
	map_focus.x = clampf(map_focus.x,-1050.0,1050.0)
	map_focus.y = clampf(map_focus.y,-1050.0,1050.0)
	map_user_pan = true
	camera_step(0.0)

func zoom_map(factor: float,anchor_px := Vector2(-1,-1)) -> void:
	if not aerial or factor <= 0.001:
		return
	var view_size := get_viewport().get_visible_rect().size
	var view_h := maxf(1.0,view_size.y)
	var old_size := map_size
	var new_size := clampf(old_size/factor,MIN_MAP_SIZE,MAX_MAP_SIZE)
	if anchor_px.x >= 0.0 and anchor_px.y >= 0.0:
		var offset_px := anchor_px-view_size*0.5
		var world_anchor := map_focus+offset_px*(old_size/view_h)
		map_focus = world_anchor-offset_px*(new_size/view_h)
		map_focus.x = clampf(map_focus.x,-1050.0,1050.0)
		map_focus.y = clampf(map_focus.y,-1050.0,1050.0)
	map_size = new_size
	map_user_pan = true
	camera_step(0.0)

func camera_step(dt: float) -> void:
	var cam: Camera3D = $Camera
	if stream:
		var wide := map_size*get_viewport().get_visible_rect().size.aspect()
		stream.look_down(aerial,Rect2(map_focus-Vector2(wide,map_size)/2,Vector2(wide,map_size)))
	if aerial:
		cam.environment = aerial_sky
		cam.far = 2200.0
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = map_size
		if not paused and not map_user_pan:
			map_focus = Vector2(car.position.x,car.position.z)
		cam.position = Vector3(map_focus.x,1200.0,map_focus.y)
		cam.rotation = Vector3(-PI/2,0,0)
		cam.fov = 58
		return
	cam.environment = null
	cam.far = Profile.open().reach
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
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
