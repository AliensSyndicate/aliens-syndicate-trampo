extends Node
# Puts the graphics profile to work in a match. A child of the tour.
const Profile = preload("profile.gd")
const Materials = preload("../materials/city_surface_materials.gd")
# What the scene and the materials have before any profile takes some of it away:
# [owner, name] to it. They are shared by all matches, so it is taken down only once.
static var whole := {}
var tour: Node3D
var sun: DirectionalLight3D
var air: Environment

func _ready() -> void:
	tour = get_parent()
	sun = tour.get_node("../Sun")
	air = tour.get_node("../World").environment
	apply()

func apply() -> void:
	var p: Profile = Profile.open()
	var view := get_viewport()
	view.scaling_3d_scale = p.resolution
	view.mesh_lod_threshold = 1.0/p.lod
	view.use_occlusion_culling = p.occlusion
	view.anisotropic_filtering_level = p.slant as Viewport.AnisotropicFiltering
	sun.shadow_enabled = p.shadows>0
	sun.directional_shadow_max_distance = maxf(1,p.shadows)
	sun.directional_shadow_mode = p.shadow_parts as DirectionalLight3D.ShadowMode
	RenderingServer.directional_shadow_atlas_set_size(p.shadow_size,true)
	RenderingServer.directional_soft_shadow_filter_set_quality(p.shadow_soft as RenderingServer.ShadowQuality)
	air.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED if p.reflections==0 else Environment.REFLECTION_SOURCE_BG
	air.sky.radiance_size = Sky.RADIANCE_SIZE_64 if p.reflections<2 else Sky.RADIANCE_SIZE_256
	air.fog_aerial_perspective = 0.0 if p.haze==0 else 0.35
	air.fog_sun_scatter = original(air,"fog_sun_scatter") if p.haze==2 else 0.0
	# Effects join this group; those that start later ask spark().
	for effect in get_tree().get_nodes_in_group("particles"):
		spark(effect)
	for paint: ShaderMaterial in [Materials.roads(),Materials.buildings(),Materials.props()]:
		for u: Dictionary in paint.shader.get_shader_uniform_list():
			# The plan of the squares is a drawing, not a surface: smaller, it would lose its lines.
			if u.type==TYPE_OBJECT and u.name!="gardens":
				var texture: Texture = whole.get_or_add([paint,u.name],paint.get_shader_parameter(u.name))
				paint.set_shader_parameter(u.name,p.fit_pages(texture) if texture is TextureLayered else p.fit_texture(texture))
	tour.traffic.adjust(p)
	tour.crowd.cast.adjust(p)
	if tour.stream:
		tour.stream.adjust()

static func original(owner: Object,title: String) -> Variant:
	return whole.get_or_add([owner,title],owner.get(title))

static func spark(effect: Node) -> void:
	effect.set("amount_ratio",Profile.open().particles)
