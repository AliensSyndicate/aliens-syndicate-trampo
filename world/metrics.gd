extends Node
# Debug builds only: one [perf] line every five seconds, read with adb logcat.
const WINDOW := 5.0
var frames: Array[float] = []
var clock := 0.0
var steps := 0
var gpu := 0.0
var render := 0.0
var traffic: Node
var crowd: Node
var stage: Node
var work: Node

func _ready() -> void:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),true)

func _physics_process(_dt: float) -> void:
	steps += 1

func _process(dt: float) -> void:
	var view := get_viewport().get_viewport_rid()
	frames.append(dt*1000)
	gpu += RenderingServer.viewport_get_measured_render_time_gpu(view)
	render += RenderingServer.viewport_get_measured_render_time_cpu(view)+RenderingServer.get_frame_setup_time_cpu()
	clock += dt
	if clock<WINDOW:
		return
	frames.sort()
	var count := frames.size()
	print("[perf] fps %.0f | ms p50 %.1f p95 %.1f max %.1f | gpu %.1f render %.1f | traffic %.2f crowd %.2f x%.1f draw %.2f of %d physics max %.1f | draws %d tris %dk | wrecks %d | work %.2f | audio %.2f + %.2f voices %d mix %.1f" % [
		count/clock,percentile(0.5),percentile(0.95),frames[-1],gpu/count,render/count,
		traffic.cost/1000.0/maxi(1,steps),crowd.cost/1000.0/maxi(1,steps),float(steps)/count,crowd.paint_cost/1000.0/count,crowd.cast.shown,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)/1000,
		traffic.broken.size(),work.cost/1000.0/maxi(1,steps),
		stage.cost/1000.0/maxi(1,steps),stage.hub.cost/1000.0/count,stage.hub.active(),
		AudioServer.get_output_latency()*1000])
	frames.clear()
	traffic.cost = 0
	crowd.cost = 0
	crowd.paint_cost = 0
	stage.cost = 0
	work.cost = 0
	stage.hub.cost = 0
	steps = 0
	gpu = 0
	render = 0
	clock = 0

func percentile(share: float) -> float:
	return frames[mini(int(frames.size()*share),frames.size()-1)]
