class_name TestRoom
extends SceneTree
# A room that does not fill up: one player and a server, which seats made-up players,
# drives them and pays them. Runs on the computer only: it starts a server of its own.
const Client = preload("../net/client.gd")
const Names = preload("../net/names.gd")
const PORT := 7813
var failed := false

func check(good: bool,what: String,detail: Variant = "") -> void:
	failed = failed or not good
	print("%s %s %s" % ["PASS" if good else "FAIL",what,detail])

func _initialize() -> void:
	run()

func run() -> void:
	var router = preload("../services/scene_router.gd")
	router.unlocked = true
	var server := OS.create_process(OS.get_executable_path(),["--headless","--path",ProjectSettings.globalize_path("res://"),"res://net/server.tscn","--","port=%d"%PORT,"fill=2","minutes=0.8"])
	await create_timer(2.5).timeout
	var net := Client.new()
	root.add_child(net)
	net.join("127.0.0.1:%d"%PORT)
	var until := Time.get_ticks_msec()+30000
	while net.phase==Client.Phase.WAITING and Time.get_ticks_msec()<until:
		await process_frame
	var named: Array = range(10).filter(func(i): return net.who(i)!="")
	check(net.phase!=Client.Phase.WAITING and named.size()==9,"the server completes the room with nine made-up players",[net.phase,named.size()])
	router.session = net
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	while net.phase!=Client.Phase.RUNNING and Time.get_ticks_msec()<until+30000:
		await process_frame
	await create_timer(4).timeout
	var from := {}
	for seat: int in net.rivals:
		from[seat] = net.rivals[seat].car.position
	await create_timer(30).timeout
	var gone: int = net.rivals.keys().filter(func(k): return net.rivals[k].car.visible and net.rivals[k].car.position.distance_to(from[k])>40).size()
	check(net.rivals.size()==9 and gone>=7,"the phone sees them drive",[net.rivals.size(),gone])
	while net.phase!=Client.Phase.OVER and Time.get_ticks_msec()<until+90000:
		await process_frame
	await create_timer(1).timeout
	var paid := 0
	for seat in 10:
		paid += int(seat!=net.seat and net.desk.purses[seat]>0)
	check(net.phase==Client.Phase.OVER and paid>=1,"and earn money until the end",[paid,Array(net.desk.purses)])
	net.quit()
	OS.kill(server)
	quit(int(failed))
