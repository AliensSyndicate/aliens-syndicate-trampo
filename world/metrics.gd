extends Node
# Debug builds only: one [perf] line every five seconds, read with adb logcat, and
# the numbers of the diagnosis on the screen (scenes/diagnosis.gd).
const Profile = preload("view/profile.gd")
const Ranges = preload("view/ranges.gd")
const Tiers = preload("tiers.gd")
const WINDOW := 5.0
# Milliseconds from which a picture is felt as a stop.
const STOP := 50.0
const SHORT := 0.5
var frames: Array[float] = []
var clock := 0.0
var steps := 0
var gpu := 0.0
var render := 0.0
var script_time := 0.0
var traffic: Node
var crowd: Node
var stage: Node
var work: Node
var tour: Node3D
# The last half second: frames, seconds, milliseconds of processor and of graphics.
var recent := [0,0.0,0.0,0.0]
var latest := {fps=0.0,frame=0.0,cpu=0.0,gpu=0.0}
# The last window: half of the pictures and all but one in twenty took no longer than this.
var spread := {half=0.0,most=0.0,worst=0.0}
# Pictures that took longer than STOP and seconds played, in the whole match.
var stops := 0
var played := 0.0
var began := 0
# When the scripts of the last step ended, and the microseconds that the engine took from
# there to the next step or to the picture: that is where it moves whatever is loose.
var ended := 0
var solver := 0

# The first and the last node to run in each frame: the time between them, physics
# included, is what the game itself takes.
class Edge extends Node:
	var tell: Callable
	func _process(_dt: float) -> void:
		tell.call()
	func _physics_process(_dt: float) -> void:
		tell.call()

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),true)
	var first := Edge.new()
	first.process_priority = -4096
	first.process_physics_priority = -4096
	first.tell = func():
		if began==0:
			began = Time.get_ticks_usec()
		if ended>0:
			solver += Time.get_ticks_usec()-ended
			ended = 0
	add_child(first)
	process_physics_priority = 4096
	process_priority = 4096

func _physics_process(_dt: float) -> void:
	steps += 1
	ended = Time.get_ticks_usec()

func _process(dt: float) -> void:
	var view := get_viewport().get_viewport_rid()
	var own := (Time.get_ticks_usec()-began)/1000.0
	began = 0
	var drawing := RenderingServer.viewport_get_measured_render_time_cpu(view)+RenderingServer.get_frame_setup_time_cpu()
	var graphics := RenderingServer.viewport_get_measured_render_time_gpu(view)
	frames.append(dt*1000)
	if not get_tree().paused:
		played += dt
		stops += int(dt*1000>STOP)
	gpu += graphics
	render += drawing
	script_time += own
	clock += dt
	recent[0] += 1
	recent[1] += dt
	recent[2] += own+drawing
	recent[3] += graphics
	if recent[1]>=SHORT:
		latest = {fps=recent[0]/recent[1],frame=recent[1]*1000/recent[0],cpu=recent[2]/recent[0],gpu=recent[3]/recent[0]}
		recent = [0,0.0,0.0,0.0]
	if clock<WINDOW:
		return
	frames.sort()
	var count := frames.size()
	spread = {half=percentile(0.5),most=percentile(0.95),worst=frames[-1]}
	print("[perf] fps %.0f | ms p50 %.1f p95 %.1f max %.1f | gpu %.1f render %.1f main %.1f | car %.2f net %.2f camera %.2f engine %.2f traffic %.2f crowd %.2f x%.1f draw %.2f of %d physics max %.1f | draws %d tris %dk | wrecks %d | sectors %d waits %d | work %.2f | audio %.2f + %.2f voices %d mix %.1f | pace %d stops %d in %d s | bodies %d pairs %d ram %.0f of %.0f vram %.0f" % [
		count/clock,percentile(0.5),percentile(0.95),frames[-1],gpu/count,render/count,script_time/count,
		tour.costs.drive/1000.0/maxi(1,steps),tour.costs.net/1000.0/maxi(1,steps),tour.costs.view/1000.0/maxi(1,steps),solver/1000.0/maxi(1,steps),traffic.cost/1000.0/maxi(1,steps),crowd.cost/1000.0/maxi(1,steps),float(steps)/count,crowd.paint_cost/1000.0/count,crowd.cast.shown,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)/1000,
		traffic.broken.size(),tour.stream.loaded() if tour.stream else 0,tour.stream.stalls if tour.stream else 0,work.cost/1000.0/maxi(1,steps),
		stage.cost/1000.0/maxi(1,steps),stage.hub.cost/1000.0/count,stage.hub.active(),
		AudioServer.get_output_latency()*1000,
		tour.pace.rate,stops,played,Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS),
		Performance.get_monitor(Performance.MEMORY_STATIC)/1048576,OS.get_static_memory_peak_usage()/1048576.0,Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576])
	frames.clear()
	tour.car.cost = 0
	tour.costs = {drive=0,net=0,view=0}
	solver = 0
	traffic.cost = 0
	crowd.cost = 0
	crowd.paint_cost = 0
	stage.cost = 0
	work.cost = 0
	stage.hub.cost = 0
	steps = 0
	gpu = 0
	render = 0
	script_time = 0
	clock = 0

func percentile(share: float) -> float:
	return frames[mini(int(frames.size()*share),frames.size()-1)]

# Everything the diagnosis shows. Lists go from the nearest level to the farthest.
func report() -> Dictionary:
	var out := latest.duplicate()
	out.profile = Profile.current
	out.pace = tour.pace.rate
	out.most = "%.1f" % spread.most
	out.worst = "%.1f" % spread.worst
	out.stops = stops
	out.pairs = int(Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS))
	out.voices = stage.hub.active()
	out.draws = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	out.tris = roundi(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)/1000)
	out.objects = int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	out.bodies = int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS))
	out.ram = roundi(Performance.get_monitor(Performance.MEMORY_STATIC)/1048576)
	out.peak = roundi(OS.get_static_memory_peak_usage()/1048576.0)
	out.vram = roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576)
	var eye := get_viewport().get_camera_3d().global_position
	var lod: float = Profile.open().lod
	var cars := [0,0,0,0]
	var tiers := [0,0,0]
	for npc in traffic.vehicles:
		if npc.way or npc.loose:
			var level := 0
			for end: float in Ranges.open().vehicle:
				level += int(npc.position.distance_to(eye)>end*lod)
			cars[level] += 1
			tiers[Tiers.level(Vector2(npc.position.x,npc.position.z))] += 1
	out.cars = " ".join(cars)
	out.tiers = " ".join(tiers)
	var people := [0,0,0]
	for slot in crowd.cast.types.size()*3:
		people[slot%3] += crowd.cast.counts[slot]
	out.people = " ".join(people)
	var props := [0,0,0]
	for prop in traffic.props:
		if prop.spot:
			props[int(prop.distant)] += 1
	for p in traffic.scatter.patches:
		if p.node.visible and p.middle.distance_to(Vector2(eye.x,eye.z))<p.node.visibility_range_end:
			props[2] += p.many.instance_count
	out.props = " ".join(props)
	out.pieces = traffic.broken.reduce(func(sum,npc): return sum+npc.fragments.size(),0)
	out.sectors = 0
	out.city = "-"
	if tour.stream:
		out.sectors = tour.stream.loaded()
		var full := 0
		for c in tour.stream.cells.values():
			full += int(c.ready and c.box.get_center().distance_to(eye)<tour.stream.detail())
		out.city = "%d %d" % [full,tour.stream.cells.size()-full]
	return out
