extends Node3D
# Test drive on the real Centro (solarplot.art), apart from the game's map.
#   tools/godot --path . res://tools/solarplot/drive.tscn
# It accelerates by itself. Left and right steer, down brakes (held: reverse),
# up is nitro, R starts again.
const Car = preload("../../world/car.gd")
var car := Car.new()
var camera := Camera3D.new()
var frames := 0
var peak := 0.0
var travelled := 0.0

func _ready() -> void:
	var city: Node3D = $Centro
	city.get_node("Camera").free()
	var meshes := {}
	for m: MeshInstance3D in city.find_children("*","MeshInstance3D",true,false):
		meshes[String(m.name)] = m
	# The road is drawn a few centimetres over the terrain, so the terrain alone is the floor.
	var floor_body := solid(meshes.terrain,2)
	var walls := solid(meshes.buildings,1)
	floor_body.collision_layer = 1
	walls.collision_layer = 1
	var light := Environment.new()
	light.background_mode = Environment.BG_COLOR
	light.background_color = Color("9fc4e8")
	light.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	light.ambient_light_color = Color("b8c4d8")
	light.ambient_light_energy = 0.7
	var world := WorldEnvironment.new()
	world.environment = light
	add_child(world)
	await get_tree().physics_frame
	await get_tree().physics_frame
	car.collision_layer = 4
	car.home = start(meshes.roads)
	add_child(car)
	car.reset()
	camera.far = 3000
	camera.fov = 65
	add_child(camera)
	camera.current = true
	follow(1.0)

func solid(mesh: MeshInstance3D,_kind: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := mesh.mesh.create_trimesh_shape()
	shape.backface_collision = true
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	mesh.add_child(body)
	return body

# Near the Praça da Sé, the road and heading with the longest clear way ahead.
func start(roads: MeshInstance3D) -> Transform3D:
	var space := get_world_3d().direct_space_state
	var paved := {}
	var faces := roads.global_transform*roads.mesh.get_faces()
	for i in range(0,faces.size(),3):
		var a := faces[i]
		var b := faces[i+1]
		var c := faces[i+2]
		var steps := maxi(1,ceili(maxf(a.distance_to(b),a.distance_to(c))/2.0))
		for u in steps+1:
			for v in steps+1-u:
				var p := a+(b-a)*(float(u)/steps)+(c-a)*(float(v)/steps)
				if Vector2(p.x,p.z).length()<300:
					paved[Vector2i(roundi(p.x/3),roundi(p.z/3))] = true
	var best := Transform3D(Basis.IDENTITY,Vector3(0,60,0))
	var longest := 0.0
	for cell: Vector2i in paved:
		var at := Vector2(cell)*3
		if at.length()>120:
			continue
		for k in 24:
			var way := Vector2.from_angle(TAU*k/24)
			var side := way.orthogonal()*2.0
			var reach := 0.0
			while reach<150:
				var p := at+way*(reach+3)
				if not [p,p+side,p-side].all(func(q: Vector2): return paved.has(Vector2i(roundi(q.x/3),roundi(q.y/3)))):
					break
				reach += 3
			if reach>longest:
				var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x,400,at.y),Vector3(at.x,-10,at.y),1)
				var hit := space.intersect_ray(ray)
				if hit and hit.normal.y>0.9:
					longest = reach
					best = Transform3D(Basis.looking_at(Vector3(way.x,0,way.y)),hit.position+Vector3.UP*0.35)
	print("start ",best.origin.round(),", clear way ",longest," m")
	return best

func follow(weight: float) -> void:
	var back := car.global_basis.z
	var want := car.position+back*8.5+Vector3.UP*4.2
	camera.position = camera.position.lerp(want,weight)
	camera.look_at(car.position-back*6+Vector3.UP)

func _physics_process(delta: float) -> void:
	if not car.is_inside_tree():
		return
	var auto := OS.has_environment("SOLARPLOT_AUTO")
	var before := car.position
	var steer := float(Input.is_action_pressed("ui_right"))-float(Input.is_action_pressed("ui_left"))
	car.drive(delta,steer,Input.is_action_pressed("ui_down"),Input.is_action_pressed("ui_up"))
	follow(minf(1,delta*6))
	if Input.is_physical_key_pressed(KEY_R):
		car.reset()
	if not auto:
		return
	frames += 1
	peak = maxf(peak,car.speed)
	travelled += before.distance_to(car.position)
	if frames in [30,150,400]:
		print("frame ",frames," at ",car.position.round()," speed ",snappedf(car.speed,0.1)," floor ",car.is_on_floor()," fps ",Engine.get_frames_per_second())
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://tools/solarplot/dirigindo_%d.png" % frames)
	if frames==400:
		print("travelled ",roundi(travelled)," m, top ",snappedf(peak,0.1)," m/s")
		get_tree().quit()
