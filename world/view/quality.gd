extends Node
# Puts the graphics profile to work in a match. A child of the tour.
const Profile = preload("profile.gd")
const Materials = preload("../materials/city_surface_materials.gd")
const VehicleMaterials = preload("../materials/vehicle_materials.gd")
const TextureStreamer = preload("texture_streamer.gd")
# What the scene has before any profile changes it: [owner, name] to it.
static var whole := {}
var tour: Node3D
var sun: DirectionalLight3D
var air: Environment
var streamer := TextureStreamer.new()

func _ready() -> void:
	tour = get_parent()
	sun = tour.get_node("../Sun")
	air = tour.get_node("../World").environment
	apply()

func _process(dt: float) -> void:
	var spd := 0.0
	var lean := false
	if tour:
		if tour.car:
			spd = absf(tour.car.speed)
		if tour.stream:
			lean = tour.stream.lean
	streamer.tick(dt, spd, lean)

func _exit_tree() -> void:
	streamer.release()
	whole.clear()
	Materials.release()
	VehicleMaterials.release()

func apply() -> void:
	var p: Profile = Profile.open()
	var view := get_viewport()
	view.scaling_3d_scale = p.resolution
	view.mesh_lod_threshold = 1.0/p.lod
	view.use_occlusion_culling = p.occlusion
	view.anisotropic_filtering_level = p.slant as Viewport.AnisotropicFiltering
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if p.textures>=1024 else Viewport.SCREEN_SPACE_AA_DISABLED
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

static func original(owner: Object,title: String) -> Variant:
	return whole.get_or_add([owner,title],owner.get(title))

static func spark(effect: Node) -> void:
	effect.set("amount_ratio",Profile.open().particles)
