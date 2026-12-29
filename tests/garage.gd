class_name TestGarage
extends SceneTree
# Choosing a vehicle at home and going out with it: what it carries, its size for the
# traffic and the people, its sound, and the small things that fly around when it hits.
const Vehicle = preload("../world/vehicle.gd")
const Router = preload("../services/scene_router.gd")
const Preferences = preload("../services/preferences.gd")
var failed := false

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	Preferences.place = "user://test_garage.cfg"
	Router.unlocked = true
	change_scene_to_file("res://scenes/home.tscn")
	await scene_changed
	for name: String in Vehicle.NAMES:
		current_scene.open(preload("../scenes/garage.gd"))
		await process_frame
		var shed: Control = current_scene.sheet
		shed.cards[name].pressed.emit()
		check(shed.cards.values().filter(func(c): return c.on).size()==1 and shed.cards[name].on,name+": the card is marked")
		current_scene.close()
		await process_frame
		check(Vehicle.chosen().id==name and Preferences.read("vehicle","")==name,name+": chosen and remembered")
	for name: String in Vehicle.NAMES:
		Vehicle.choose(name)
		change_scene_to_file("res://scenes/game.tscn")
		await scene_changed
		var tour := current_scene.get_node("Tour")
		for i in 90:
			await physics_frame
		var car: CharacterBody3D = tour.car
		var data := Vehicle.open(name)
		check(car.data.id==name and tour.work.market.workers[0].seats==data.seats and tour.work.market.workers[0].room==data.room,name+": goes to work with its own room",[tour.work.market.workers[0].seats,tour.work.market.workers[0].room])
		check(car.speed>5 and car.is_on_floor(),name+": drives off",car.speed)
		check(tour.stage.driver.kind==name if "driver" in tour.stage else true,name+": has its own engine")
		check(tour.crowd.girth.is_equal_approx(Vector2(data.size.x,data.size.z)/2+tour.crowd.MARGIN),name+": people know how large it is",tour.crowd.girth)
		for i in 60:
			tour.sparks.burst(car.position,Vector3.FORWARD*30,Color.RED)
			tour.sparks.puff(car.position,Vector3.UP,Color.WHITE)
		check(tour.sparks.bits.size()<=tour.sparks.ROOM,name+": no more pieces in the air than there is room for",tour.sparks.bits.size())
		for i in 90:
			await process_frame
		check(tour.sparks.bits.size()<8,name+": and they are soon gone",tour.sparks.bits.size())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Preferences.place))
	quit(int(failed))
