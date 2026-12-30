extends Node3D
# Sunny, cloudy or rainy, always by day, changing little by little during a match. Which
# it is comes out of what all the players of a match already know, as in net/rally.gd, so
# everybody sees the same sky. The light, the fog, the street, the rain that falls and
# the sound follow two numbers: how covered the sky is and how much rain, from 0 to 1.
enum Kind { SUN, CLOUD, RAIN }
const NAMES := ["sunny","cloudy","rainy"]
const CLOUD := [0.0,1.0,1.0]
const RAIN := [0.0,0.0,0.75]
# Seconds that a change takes.
const CHANGE := 40.0
const DROPS := 700

var cloud := 0.0
var rain := 0.0
var world: WorldEnvironment
var sun: DirectionalLight3D
var tour: Node3D
var drops := GPUParticles3D.new()
var sky: ProceduralSkyMaterial
var base := {}
var wait := 0.0

# [[seconds of the match, kind], ...]: how it starts and how it changes.
static func plan(places: PackedInt32Array) -> Array:
	var random := RandomNumberGenerator.new()
	random.seed = hash(places)+1
	var luck := random.randf()
	var kind: int = Kind.SUN if luck<0.6 else (Kind.CLOUD if luck<0.85 else Kind.RAIN)
	var list := [[0.0,kind]]
	for span: Vector2 in [Vector2(90,240),Vector2(330,480)]:
		var at := random.randf_range(span.x,span.y)
		# One step at a time: the rain never comes out of a clear sky.
		kind = Kind.CLOUD if kind!=Kind.CLOUD else (Kind.SUN if random.randf()<0.5 else Kind.RAIN)
		if random.randf()<0.8:
			list.append([at,kind])
		else:
			kind = list.back()[1]
	return list

# [cloud, rain] at that second.
static func at(list: Array,seconds: float) -> Vector2:
	var now := Vector2(CLOUD[list[0][1]],RAIN[list[0][1]])
	for change: Array in list.slice(1):
		var u := smoothstep(0.0,1.0,(seconds-change[0])/CHANGE)
		now = now.lerp(Vector2(CLOUD[change[1]],RAIN[change[1]]),u)
	return now

func _ready() -> void:
	tour = get_parent()
	world = tour.get_node("../World")
	sun = tour.get_node("../Sun")
	world.environment = world.environment.duplicate()
	world.environment.sky = world.environment.sky.duplicate()
	sky = world.environment.sky.sky_material.duplicate()
	world.environment.sky.sky_material = sky
	var e := world.environment
	base = {top=sky.sky_top_color,horizon=sky.sky_horizon_color,sun=sun.light_energy,tint=sun.light_color,
		ambient=e.ambient_light_energy,fog=e.fog_light_color,far=e.fog_depth_end,near=e.fog_depth_begin,
		saturation=e.adjustment_saturation}
	rainfall()
	show_sky()

# Streaks around the camera: they cost the same wherever the car is.
func rainfall() -> void:
	var fall := ParticleProcessMaterial.new()
	fall.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fall.emission_box_extents = Vector3(16,1,16)
	fall.direction = Vector3.DOWN
	fall.spread = 2.0
	fall.initial_velocity_min = 20.0
	fall.initial_velocity_max = 25.0
	fall.gravity = Vector3.ZERO
	var streak := QuadMesh.new()
	streak.size = Vector2(0.018,0.6)
	var water := StandardMaterial3D.new()
	water.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.albedo_color = Color(0.82,0.87,0.95,0.38)
	water.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	water.billboard_keep_scale = true
	streak.material = water
	drops.amount = DROPS
	drops.lifetime = 0.7
	drops.preprocess = 0.7
	drops.local_coords = false
	drops.process_material = fall
	drops.draw_pass_1 = streak
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drops.visibility_aabb = AABB(Vector3(-30,-30,-30),Vector3(60,60,60))
	drops.emitting = false
	add_child(drops)

func _process(dt: float) -> void:
	var table: Node = tour.table
	if table:
		var running: bool = table.phase==table.Phase.RUNNING
		var seconds: float = (table.now-table.began)/1000.0 if running else (600.0 if table.phase==table.Phase.OVER else 0.0)
		var goal := at(plan(table.places),seconds)
		cloud = goal.x
		rain = goal.y
	wait -= dt
	if wait<=0:
		wait = 0.2
		show_sky()
	var camera: Camera3D = tour.get_node("Camera")
	var falling: bool = rain>0.02 and not tour.aerial and tour.stage.space.covered<0.5
	drops.emitting = falling
	drops.visible = falling
	if falling:
		drops.amount_ratio = clampf(rain*1.3,0.05,1.0)
		var ahead := -camera.global_basis.z
		drops.global_position = camera.global_position+Vector3(ahead.x*9,9,ahead.z*9)

# Everything that the two numbers change. The street stays easy to read: what the sun
# gives up, the light of the sky takes over.
func show_sky() -> void:
	var e := world.environment
	var heavy := rain
	sky.sky_top_color = base.top.lerp(Color(0.46,0.52,0.60),cloud).lerp(Color(0.30,0.35,0.43),heavy)
	sky.sky_horizon_color = base.horizon.lerp(Color(0.76,0.78,0.80),cloud).lerp(Color(0.56,0.60,0.66),heavy)
	sun.light_energy = base.sun*(1.0-0.55*cloud-0.12*heavy)
	sun.light_color = base.tint.lerp(Color(0.88,0.90,0.95),cloud)
	sun.shadow_opacity = 1.0-0.65*cloud
	e.ambient_light_energy = base.ambient+0.22*cloud
	e.fog_light_color = base.fog.lerp(Color(0.70,0.73,0.77),cloud).lerp(Color(0.55,0.60,0.67),heavy)
	e.fog_depth_end = base.far-180.0*heavy
	e.fog_depth_begin = base.near-60.0*heavy
	e.adjustment_saturation = base.saturation-0.1*cloud
	RenderingServer.global_shader_parameter_set("street_wet",tour.stage.sky.wet if tour.stage.sky else rain)
	RenderingServer.global_shader_parameter_set("wind",0.25+0.2*cloud+0.55*rain)
	# Outside a match nobody decides the weather: whoever asks for one keeps it.
	if tour.stage.sky and tour.table:
		tour.stage.sky.set_weather(rain,0.15+0.35*rain,0.3 if rain>0.6 else 0.0)

func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("street_wet",0.0)
