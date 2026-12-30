class_name TestBench
extends SceneTree
# Not a check: drives the same way every time through the places that cost the most
# and prints what each one took, as [bench] lines. Run with tests/phone.sh bench.
# Words: names of scenes, and variants written as @one or @one+two. Without variants
# only the game as it is gets measured. The names of the profiles are variants too, and
# the others take away or bring back one technique at a time: see change().
const Phone = preload("phone.gd")
const Profile = preload("../world/view/profile.gd")
const Tiers = preload("../world/tiers.gd")
const Materials = preload("../world/materials/city_surface_materials.gd")
const Network = preload("../world/roads/network.gd")
const WARM := 90
const STEPS := 480
# Scene: street, structure or "" for any, how far along it, backwards, metres to the
# right of its middle, and what is special about it.
const SCENES := {
	paulista=["Avenida Paulista","",0.3,false,4.5,""],
	centro=["Rua Direita","",0.0,false,1.8,""],
	cruzamento=["Avenida Ipiranga","solo",0.35,false,4.5,"stand"],
	tunel=["Túnel Nove de Julho","tunel",0.0,true,3.0,""],
	viaduto=["Viaduto do Chá","",0.0,false,3.0,""],
	alto=["Avenida Paulista","",0.5,false,0.0,"high"],
	nitro=["Avenida Nove de Julho","solo",0.2,true,4.5,"nitro"],
	caos=["Avenida Paulista","",0.45,true,8.6,"nitro"],
	giro=["Avenida São João","solo",0.3,false,3.0,"spin"],
	masp=["Avenida Paulista","",0.05,false,4.5,""],
	# The green squares: a place of the map instead of a street, see line_of().
	se=["@0,0","",0.0,false,0.0,"spin"],
	republica=["@-635,45","",0.0,false,0.0,"spin"],
}
var tour: Node3D
var car: CharacterBody3D
var cam: Camera3D
var view: RID
var frames: Array[float] = []
var sums := {}
var dressed := {}
var plain := Shader.new()
var mhz := 0.0
var last := 0
var counting := false
var load_on := false
var random := RandomNumberGenerator.new()
# The clocks of a phone go up and down on their own, and the same picture takes 20 or
# 30 ms. Millions of cycles do not change, so they are what variants are compared by.
# An app may not read them, so tests/phone.sh copies them here while this runs.
const CLOCK := "user://clock"

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	preload("../services/scene_router.gd").unlocked = true
	var began := Time.get_ticks_msec()
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	tour = current_scene.get_node("Tour")
	car = tour.car
	cam = tour.get_node("Camera")
	view = root.get_viewport_rid()
	plain.code = "shader_type spatial; render_mode diffuse_burley,specular_schlick_ggx; void fragment() {ALBEDO = COLOR.rgb;ROUGHNESS = 0.88;}"
	RenderingServer.viewport_set_measure_render_time(view,true)
	for i in 30:
		await process_frame
	print("[bench] open %d ms" % (Time.get_ticks_msec()-began))
	process_frame.connect(sample)
	# As many pictures as it can.
	tour.pace.set_process(false)
	Engine.max_fps = 0
	var scenes := []
	var variants := []
	for word in Phone.words():
		if word.begins_with("@"):
			variants.append(word.substr(1))
		elif SCENES.has(word):
			scenes.append(word)
	if scenes.is_empty():
		scenes = SCENES.keys()
	if variants.is_empty():
		variants = ["base"]
	for variant: String in variants:
		for name in variant.split("+"):
			change(name,true)
		for title: String in scenes:
			await drive(title,variant)
		for name in variant.split("+"):
			change(name,false)
	print("PASS bench")
	quit()

# Takes something away to see what it costs, and puts it back.
func change(name: String,on: bool) -> void:
	var sun: DirectionalLight3D = current_scene.get_node("Sun")
	var air: Environment = current_scene.get_node("World").environment
	if name in Profile.NAMES:
		Profile.take(name if on else "medium")
		tour.quality.apply()
		return
	if not on and name!="base":
		# Whatever a variant changed, the profile puts back.
		tour.quality.apply()
	match name:
		"shadowless": sun.shadow_enabled = not on
		"half": root.scaling_3d_scale = 0.7 if on else Profile.open().resolution
		"sharp": root.scaling_3d_scale = 1.0 if on else Profile.open().resolution
		# Everything behind the buildings is drawn too.
		"unoccluded": root.use_occlusion_culling = Profile.open().occlusion and not on
		# The complete city as far as the eye can see, all of it in memory.
		"whole":
			for c in tour.stream.cells.values():
				if on and not c.ready:
					tour.stream.put(c)
			tour.stream.set("pinned",on)
			for c in tour.stream.cells.values():
				tour.stream.dress(c)
		# Every model as detailed as from up close.
		"lodless": root.mesh_lod_threshold = 0.0 if on else 1.0/Profile.open().lod
		# The shadows as they were: four pictures of the city, up to 100 m.
		"foursplits":
			if on:
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				sun.directional_shadow_max_distance = 100
				RenderingServer.directional_shadow_atlas_set_size(2048,true)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
		"unreflecting": if on: air.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		"reflecting": if on: air.reflected_light_source = Environment.REFLECTION_SOURCE_BG
		"fogless": air.fog_enabled = not on
		"ungraded": air.adjustment_enabled = not on
		# The colours of the map alone, without the textures of the streets, the buildings
		# and the things.
		"untextured":
			for paint: ShaderMaterial in [Materials.roads(),Materials.buildings(),Materials.props()]:
				if on:
					dressed[paint] = paint.shader
				paint.shader = plain if on else dressed[paint]
		# The fronts without relief, without awnings, signs and balconies, and the complete
		# squares of the city only from closer by.
		"flat": Materials.buildings().set_shader_parameter("relief_reach",0.01 if on else 70.0)
		"bare":
			for c in tour.stream.cells.values():
				for look in c.looks:
					if look.name.begins_with("Details"):
						look.visible = not on
		"closer":
			Profile.open().detail = 220.0 if on else 320.0
			for c in tour.stream.cells.values():
				tour.stream.dress(c)
		"scatterless": tour.traffic.scatter.visible = not on
		# As it was before the models of the kit: trees of boxes and nothing else growing.
		"oldveg": old_vegetation(on)
		# Trees become cards as close as they did at first.
		"neartrees": preload("../world/view/ranges.gd").open().tree = PackedFloat32Array([40.0 if on else 80.0])
		# Every vehicle worked out as if it were beside the player.
		"untiered":
			Tiers.near = 9999.0 if on else 40.0
			Tiers.middle = 9999.0 if on else 110.0
		"citiless": current_scene.get_node("Centro").visible = not on
		"nobody": tour.crowd.visible = not on
		"carless": tour.traffic.visible = not on
		"hudless": current_scene.get_node("HUD").visible = not on
		# The game as it is played: 60 pictures or a steady 30.
		"paced":
			tour.pace.set_process(on)
			Engine.max_fps = tour.pace.limit(tour.pace.rate) if on else 0
		# As if on a slower phone: every picture takes from 12 to 24 ms more.
		"heavy": load_on = on
		"skyless": cam.environment = tour.aerial_sky if on else null

func old_vegetation(on: bool) -> void:
	var Body = preload("../world/traffic_body.gd")
	var Flora = preload("../world/flora/flora.gd")
	for node in tour.get_children():
		if node.get_script()==Flora:
			node.visible = not on
	var box: ArrayMesh = Body.outline(Body.Kind.TREE,Color.WHITE,1).commit()
	for variant in Flora.open().thin.size():
		var look: Dictionary = Body.tree(variant)
		if on:
			look = {whole=box,parts=look.parts,card=Body.picture(Body.Kind.TREE,Color.WHITE),lean=box}
		Body.library[[Body.Kind.TREE,Color.WHITE,variant]] = look
	for prop in tour.traffic.props:
		if prop.kind==Body.Kind.TREE and prop.key.size()>2:
			prop.model.mesh = Body.library[prop.key].whole
			prop.distant = false
	for patch in tour.traffic.scatter.patches:
		if patch.many.use_custom_data:
			patch.many.mesh = box if on else Flora.open().far

func line_of(title: String) -> PackedVector3Array:
	var s: Array = SCENES[title]
	if s[0].begins_with("@"):
		var xz: PackedFloat64Array = s[0].substr(1).split_floats(",")
		var at := Vector3(xz[0],preload("../world/soil.gd").height(Vector2(xz[0],xz[1])),xz[1])
		return PackedVector3Array([at,at+Vector3.FORWARD*6])
	var best := PackedVector3Array()
	var line := PackedVector3Array()
	for e in tour.network.edges:
		if e.name!=s[0] or s[1] and e.structure!=s[1]:
			continue
		if not line.is_empty() and line[-1].distance_to(e.path[0])>1:
			line = PackedVector3Array()
		line.append_array(e.path)
		if line.size()>best.size():
			best = line.duplicate()
	if s[3]:
		best.reverse()
	return best

func drive(title: String,variant: String) -> void:
	var s: Array = SCENES[title]
	var line := line_of(title)
	var curve := Curve3D.new()
	for p in line:
		if curve.point_count==0 or curve.get_point_position(curve.point_count-1).distance_to(p)>0.5:
			curve.add_point(p)
	var length := curve.get_baked_length()
	var along: float = length*s[2]
	tour.restart()
	var here := curve.sample_baked(along)
	var ahead := (curve.sample_baked(minf(along+3,length))-here).normalized()
	var right := ahead.cross(Vector3.UP).normalized()
	car.position = here+right*s[4]+Vector3.UP*0.4
	car.rotation.y = atan2(-ahead.x,-ahead.z)
	tour.heading = car.rotation.y
	# Everybody starts around this place.
	tour.gather()
	tour.set_physics_process(s[5]!="high")
	if s[5]=="high":
		cam.position = here+Vector3.UP*28
		cam.look_at(here+Vector3(0,-6,-160))
	for i in WARM+STEPS:
		if i==WARM:
			start()
		await physics_frame
		tour.controls.clear()
		match s[5]:
			"high": continue
			"stand":
				# Going nowhere and turning nowhere: the junction does the work.
				tour.work.holding = true
				continue
			"spin":
				tour.work.holding = true
				car.rotation.y += (3.2 if i/80%2==0 else -4.0)/60
				continue
		var at := car.position
		while along<length and curve.sample_baked(along).distance_to(at)<8+car.speed*0.3+s[4]:
			along += 0.5
		var u := (curve.sample_baked(minf(along+1,length))-curve.sample_baked(minf(along,length-1))).normalized()
		var goal: Vector3 = curve.sample_baked(along)+Vector3(-u.z,0,u.x)*s[4]
		if along>=length:
			goal = at-car.basis.z*20
		var to := car.to_local(Vector3(goal.x,at.y,goal.z))
		var steer := atan2(to.x,-to.z)
		if absf(steer)>0.05 and absf(steer)*3>fposmod(i*0.37,1):
			tour.controls["left" if steer<0 else "right"] = true
		tour.trigger = s[5]=="nitro" and i==30
	stop(title,variant)
	tour.work.holding = false
	tour.set_physics_process(true)

func start() -> void:
	frames.clear()
	sums.clear()
	tour.traffic.cost = 0
	tour.metrics.recent = [0,0.0,0.0,0.0]
	last = Time.get_ticks_usec()
	counting = true

func sample() -> void:
	# On a computer another window may take the focus, and the match pauses by itself.
	# Not in a step of the physics: the engine complains when bodies wake up in one.
	if paused:
		tour.paused = false
		paused = false
	var now := Time.get_ticks_usec()
	if load_on:
		OS.delay_usec(random.randi_range(12000,24000))
	if not counting:
		return
	frames.append((now-last)/1000.0)
	last = now
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(view)
	# Empty in the instant in which it is being written.
	var clock := FileAccess.get_file_as_string(CLOCK).to_float()/1000
	if clock>0:
		mhz = clock
	for pair: Array in [["gpu",gpu],["mhz",mhz],["mcycles",gpu*mhz/1000],
		["render",RenderingServer.viewport_get_measured_render_time_cpu(view)+RenderingServer.get_frame_setup_time_cpu()],
		["cpu",tour.metrics.latest.cpu],
		["physics",Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000],
		["draws",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)],
		["ktris",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)/1000],
		["objects",Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)],
		["bodies",Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)]]:
		sums[pair[0]] = sums.get(pair[0],0.0)+pair[1]

func stop(title: String,variant: String) -> void:
	counting = false
	frames.remove_at(0)
	var total := 0.0
	for f in frames:
		total += f
	var sorted := frames.duplicate()
	sorted.sort()
	# How much one picture differs from the next: what is seen as a tremble.
	var tremble := 0.0
	for i in range(1,frames.size()):
		tremble += absf(frames[i]-frames[i-1])
	var text := "[bench] %s %s fps %.1f p50 %.1f p95 %.1f max %.1f tremble %.1f" % [variant,title,frames.size()*1000/total,sorted[sorted.size()/2],sorted[int(sorted.size()*0.95)],sorted[-1],tremble/(frames.size()-1)]
	for key: String in sums:
		text += " %s %.1f" % [key,sums[key]/(frames.size()+1)]
	text += " traffic %.2f sectors %d waits %d" % [tour.traffic.cost/1000.0/STEPS,tour.stream.loaded(),tour.stream.stalls]
	print(text+" ram %.0f vram %.0f" % [Performance.get_monitor(Performance.MEMORY_STATIC)/1048576,Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576])
