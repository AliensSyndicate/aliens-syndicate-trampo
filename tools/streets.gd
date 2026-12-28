extends SceneTree
# Works out the streets of the city against its real walls and saves them.
# Usage: tools/godot --headless -s tools/streets.gd [-- --force]
const Streets = preload("../world/streets.gd")
const Soil = preload("../world/soil.gd")
const Plan = preload("../world/city_plan.gd")
const Network = preload("../world/roads/network.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var net: Network = load(Network.HERE)
	if ResourceLoader.exists(Streets.HERE) and load(Streets.HERE).stamp==Streets.mark(net) and not "--force" in OS.get_cmdline_user_args():
		print("streets.res is up to date")
		quit()
		return
	root.add_child(preload("../world/blockout.gd").new())
	for i in 3:
		await physics_frame
	Soil.survey(root.world_3d,func(x,z): return Plan.point(x,z).y)
	var streets := Streets.draw(net,root.world_3d.direct_space_state)
	var error := ResourceSaver.save(streets,Streets.HERE,ResourceSaver.FLAG_COMPRESS)
	print("streets.res: %d ways, %d loops, %d crossings, %d places %s" % [streets.ways.size(),streets.loops.size(),streets.crossings.size(),streets.spots.size(),error_string(error)])
	quit(error)
