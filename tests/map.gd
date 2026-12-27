extends SceneTree
const C = preload("../world/circuit.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var city := preload("../world/blockout.gd").new()
	root.add_child(city)
	await physics_frame
	await physics_frame
	var space := city.get_world_3d().direct_space_state
	var probe := PhysicsShapeQueryParameters3D.new()
	var hull := BoxShape3D.new()
	hull.size = Vector3(2,1.5,4.2)
	probe.shape = hull
	var errors := 0
	for i in 4:
		var path := C.route(i)
		var length := path.get_baked_length()
		for j in ceili(length*2):
			var d := j*0.5
			var p := path.sample_baked(d)
			var next := path.sample_baked(fposmod(d+1,length))
			var basis := Basis.looking_at(next-p)
			probe.transform = Transform3D(basis,p+Vector3.UP*1.04)
			if not space.intersect_shape(probe,1).is_empty():
				errors += 1
			for dx in [-0.95,0.95]:
				var wheel: Vector3 = p+basis.x*dx
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(wheel+Vector3.UP,wheel-Vector3.UP))
				if hit.is_empty() or absf(hit.position.y-wheel.y)>0.12:
					if errors < 6:
						print("Floor error ",wheel)
					errors += 1
		print("Route ",i+1," length ",length," cumulative errors ",errors)
	quit(int(errors>0))
