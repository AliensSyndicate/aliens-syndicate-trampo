class_name TestAlley
extends SceneTree
# The gaps between the buildings of the circuit are barely wider than the car,
# and turning inside one leaves it askew between two walls, with the ground
# coming and going under it. The driver must keep control all the same: reverse
# engages, and a car that is going nowhere is not falling either.
const C = preload("../world/circuit.gd")
const Car = preload("../world/car.gd")
signal done
var trapped := []
var count := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.add_child(preload("../world/blockout.gd").new())
	await physics_frame
	var left := {count=0}
	done.connect(func(): left.count -= 1)
	# In groups: a phone cannot move four hundred cars at once.
	for x in [-55,-25,25,55]:
		for z in [-83,-65,-47,-29,29,47,65,83]:
			for turn in 12:
				left.count += 1
				count += 1
				attempt(C.point(x,z)+Vector3.UP*0.02,turn*TAU/12+0.35)
			while left.count>84:
				await physics_frame
	while left.count>0:
		await physics_frame
	print("PASS " if trapped.is_empty() else "FAIL ","a car wedged between buildings can still reverse ",trapped.size()," of ",count," ",trapped.slice(0,6))
	quit(int(not trapped.is_empty()))

func attempt(place: Vector3,heading: float) -> void:
	var car := Car.new()
	car.collision_layer = 0
	root.add_child(car)
	car.position = place
	car.rotation.y = heading
	await physics_frame
	var fall := 0.0
	for i in 60:
		await physics_frame
		car.drive(1.0/60,1,false,false)
	var backed := false
	for i in 150:
		var height := car.position.y
		await physics_frame
		car.drive(1.0/60,[1.0,0.0,-1.0][i/50],true,false)
		backed = backed or car.reversing
		if absf(car.position.y-height)<0.05:
			fall = maxf(fall,-car.velocity.y)
	if not backed or fall>8:
		trapped.append([car.position,snappedf(heading,0.01),backed,snappedf(fall,0.1)])
	car.queue_free()
	done.emit()
