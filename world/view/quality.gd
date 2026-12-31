extends Node
# Puts the graphics profile to work in a match. A child of the tour.
const Profile = preload("profile.gd")
const Materials = preload("../materials/city_surface_materials.gd")
const VehicleMaterials = preload("../materials/vehicle_materials.gd")
const TextureStreamer = preload("texture_streamer.gd")
const PerformanceGovernor = preload("governor.gd")
const ShaderPrewarm = preload("prewarm.gd")
const ThermalBridge = preload("thermal_bridge.gd")
# What the scene has before any profile changes it: [owner, name] to it.
static var whole := {}
var tour: Node3D
var sun: DirectionalLight3D
var air: Environment
var streamer := TextureStreamer.new()
var governor := PerformanceGovernor.new()
var thermal := ThermalBridge.new()
var _last_drs := -1.0
var _prewarmed := false

func _ready() -> void:
	tour = get_parent()
	sun = tour.get_node("../Sun")
	air = tour.get_node("../World").environment
	if DisplayServer.get_name() != "headless":
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	apply()
	if not _prewarmed and tour and tour.has_node("Camera"):
		_prewarmed = true
		ShaderPrewarm.launch(tour.get_node("Camera") as Camera3D)

func _process(dt: float) -> void:
	var spd := 0.0
	var lean := false
	if tour:
		if tour.car:
			spd = absf(tour.car.speed)
		if tour.stream:
			lean = tour.stream.lean
	streamer.tick(dt, spd, lean)
	if DisplayServer.get_name() != "headless" and Engine.time_scale == 1 and not get_tree().paused:
		if thermal.tick(dt):
			set_thermal_level(thermal.level)
		var vp := get_viewport()
		var rid := vp.get_viewport_rid()
		var cpu_ms := RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
		var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(rid)
		var work_ms := maxf(cpu_ms, gpu_ms)
		if work_ms > 0.0:
			var target_fps := 60
			if tour and "pace" in tour and tour.pace:
				target_fps = tour.pace.rate
			thermal.report_frame_work(work_ms, target_fps)
			if governor.sample(dt, work_ms, target_fps):
				_apply_dynamic(governor.state())

## Entry point for native OS thermal plugins (Android ADPF / iOS ProcessInfo.thermalState).
func set_thermal_level(next_thermal: int) -> void:
	if tour and "pace" in tour and tour.pace:
		tour.pace.thermal_level = clampi(next_thermal, 0, 3)
	if governor.set_thermal_level(next_thermal):
		_apply_dynamic(governor.state())

func _exit_tree() -> void:
	thermal.close()
	streamer.release()
	whole.clear()
	Materials.release()
	VehicleMaterials.release()

func apply() -> void:
	var p: Profile = Profile.open()
	var view := get_viewport()
	governor.configure(p)
	_last_drs = p.resolution
	view.scaling_3d_scale = p.resolution
	view.mesh_lod_threshold = 1.0/p.lod
	view.use_occlusion_culling = p.occlusion
	view.anisotropic_filtering_level = p.slant as Viewport.AnisotropicFiltering
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if p.reflections>0 else Viewport.SCREEN_SPACE_AA_DISABLED
	sun.shadow_enabled = p.shadows>0
	sun.directional_shadow_max_distance = maxf(1,p.shadows)
	sun.directional_shadow_mode = p.shadow_parts as DirectionalLight3D.ShadowMode
	RenderingServer.directional_shadow_atlas_set_size(p.shadow_size,true)
	RenderingServer.directional_soft_shadow_filter_set_quality(p.shadow_soft as RenderingServer.ShadowQuality)
	air.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED if p.reflections==0 else Environment.REFLECTION_SOURCE_BG
	air.sky.radiance_size = Sky.RADIANCE_SIZE_64 if p.reflections<2 else Sky.RADIANCE_SIZE_256
	air.glow_enabled = p.haze>0
	air.fog_aerial_perspective = 0.0 if p.haze==0 else 0.35
	air.fog_sun_scatter = original(air,"fog_sun_scatter") if p.haze==2 else 0.0
	# Effects join this group; those that start later ask spark().
	for effect in get_tree().get_nodes_in_group("particles"):
		spark(effect)
	streamer.apply_profile(p, tour.stream.lean if tour.stream else false)
	tour.traffic.adjust(p)
	tour.crowd.cast.adjust(p)
	if tour.stream:
		tour.stream.adjust()
		streamer.bind_ground(tour.stream.paint)

func _apply_dynamic(s: Dictionary) -> void:
	var view := get_viewport()
	var next_res: float = s.resolution
	# Only touch scaling_3d_scale on real 0.05 steps to avoid Vulkan framebuffer churn.
	if absf(next_res - _last_drs) >= 0.049:
		_last_drs = next_res
		view.scaling_3d_scale = next_res
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if s.fxaa else Viewport.SCREEN_SPACE_AA_DISABLED
	air.glow_enabled = s.glow
	var shadow_dist: float = s.shadow_dist
	sun.shadow_enabled = shadow_dist > 0.0
	sun.directional_shadow_max_distance = maxf(1.0, shadow_dist)
	RenderingServer.directional_soft_shadow_filter_set_quality(int(s.shadow_soft) as RenderingServer.ShadowQuality)
	var ratio: float = s.particles
	for effect in get_tree().get_nodes_in_group("particles"):
		effect.set("amount_ratio", ratio)
	if tour and tour.traffic and tour.traffic.scatter:
		tour.traffic.scatter.share = float(s.clutter)
		if tour.car:
			tour.traffic.scatter.thin(Vector2(tour.car.position.x, tour.car.position.z))

static func original(owner: Object,title: String) -> Variant:
	return whole.get_or_add([owner,title],owner.get(title))

static func spark(effect: Node) -> void:
	effect.set("amount_ratio",Profile.open().particles)
