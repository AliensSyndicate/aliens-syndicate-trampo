extends Node3D
## SP02 Playable Map Controller & Visual Pipeline (Godot 4.8 Mobile)
## Implements all 20 Definition-of-Done rendering & atmosphere criteria.

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var sun: DirectionalLight3D = $Sun
@onready var cam: Camera3D = $Camera
@onready var motion_rect: ColorRect = $PostFX/MotionBlur
@onready var hud_label: Label = $PostFX/InfoLabel

var noise_tex: NoiseTexture2D
var refl_viewport: SubViewport
var refl_cam: Camera3D
var planar_mirrors: Array[MeshInstance3D] = []
var reflection_probes: Array[ReflectionProbe] = []
var volumetric_shafts: Array[MeshInstance3D] = []
var gpu_particles: Array[GPUParticles3D] = []
var cpu_particles: Array[CPUParticles3D] = []
var color_lut: GradientTexture1D

var material_stats := {
	"pbr": 0,
	"normal": 0,
	"roughness": 0,
	"ao": 0,
	"alpha": 0,
	"clearcoat": 0,
	"emissive": 0,
	"procedural_noise": 0,
}

# Landmark camera presets [name, pos, look_at] in Godot coordinates (x, y_up, z=-blender_y)
var views: Array = [
	["Av. Paulista / MASP", Vector3(-430, 44, 720), Vector3(-240, 38, 695)],
	["Vale do Anhangabaú / Viaduto do Chá", Vector3(-60, 26, -240), Vector3(-25, 10, -420)],
	["Praça da Sé / Catedral da Sé", Vector3(135, 24, -10), Vector3(145, 22, -165)],
	["Mercado Municipal / 25 de Março", Vector3(380, 28, -420), Vector3(475, 14, -590)],
	["Praça da República / Copan / Itália", Vector3(-420, 22, -320), Vector3(-370, 28, -460)],
	["Impostômetro / Rua Boa Vista", Vector3(230, 14, -150), Vector3(260, 11, -245)],
	["Bixiga / Praça Dom Orione", Vector3(-275, 28, 355), Vector3(-265, 16, 210)],
	["Estação da Luz / Pinacoteca", Vector3(20, 24, -670), Vector3(90, 16, -800)],
	["Panorama São Paulo 3 km²", Vector3(-680, 340, 620), Vector3(20, 20, -200)],
]
var view_idx := 0
var dragging := false
var touch_drag_idx := -1
var fly_forward := false
var fly_back := false
var fly_up := false
var fly_down := false
var yaw := 0.0
var pitch := -0.15
var prev_cam_pos := Vector3.ZERO
var prev_cam_rot := Vector3.ZERO
var motion_mat: ShaderMaterial

func _ready() -> void:
	_build_procedural_noise()
	_setup_hdri_and_environment()
	_setup_soft_shadows()
	_enhance_imported_pbr_materials()
	_setup_reflection_probes()
	_setup_planar_reflections()
	_setup_volumetric_light_shafts()
	_setup_particles()
	_setup_motion_blur()
	_setup_touch_hud()
	set_view(0)
	prev_cam_pos = cam.global_position
	prev_cam_rot = cam.rotation

func _setup_touch_hud() -> void:
	var layer := $PostFX
	var bar := HBoxContainer.new()
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = 24
	bar.offset_right = -24
	bar.offset_top = -102
	bar.offset_bottom = -20
	bar.add_theme_constant_override("separation", 14)
	layer.add_child(bar)

	var make_btn := func(txt: String, min_w: int = 150) -> Button:
		var b := Button.new()
		b.text = txt
		b.custom_minimum_size = Vector2(min_w, 72)
		b.add_theme_font_size_override("font_size", 24)
		b.focus_mode = Control.FOCUS_NONE
		return b

	var b_prev: Button = make_btn.call("◀ Anterior", 170)
	b_prev.pressed.connect(func(): set_view(view_idx - 1))
	bar.add_child(b_prev)

	var b_next: Button = make_btn.call("Próxima ▶", 170)
	b_next.pressed.connect(func(): set_view(view_idx + 1))
	bar.add_child(b_next)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)

	var b_down: Button = make_btn.call("▼", 88)
	b_down.button_down.connect(func(): fly_down = true)
	b_down.button_up.connect(func(): fly_down = false)
	bar.add_child(b_down)

	var b_up: Button = make_btn.call("▲", 88)
	b_up.button_down.connect(func(): fly_up = true)
	b_up.button_up.connect(func(): fly_up = false)
	bar.add_child(b_up)

	var b_back: Button = make_btn.call("Ré", 110)
	b_back.button_down.connect(func(): fly_back = true)
	b_back.button_up.connect(func(): fly_back = false)
	bar.add_child(b_back)

	var b_fwd: Button = make_btn.call("Avançar", 160)
	b_fwd.button_down.connect(func(): fly_forward = true)
	b_fwd.button_up.connect(func(): fly_forward = false)
	bar.add_child(b_fwd)

func _build_procedural_noise() -> void:
	var fnl := FastNoiseLite.new()
	fnl.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fnl.frequency = 0.035
	fnl.fractal_type = FastNoiseLite.FRACTAL_FBM
	fnl.fractal_octaves = 4
	noise_tex = NoiseTexture2D.new()
	noise_tex.width = 256
	noise_tex.height = 256
	noise_tex.seamless = true
	noise_tex.noise = fnl

func _setup_hdri_and_environment() -> void:
	var env := Environment.new()
	# 1. HDRI Sky + Image-Based Lighting (IBL)
	var sky_mat := PanoramaSkyMaterial.new()
	var hdri := load("res://ceu_sp_hdri.hdr") as Texture2D
	if hdri:
		sky_mat.panorama = hdri
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.85
	env.ambient_light_energy = 0.85
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# 2. Color Correction (AgX Filmic Tonemap + Color Grading + 1D LUT)
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.02
	env.tonemap_white = 6.0
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.55, 0.85, 1.0])
	grad.colors = PackedColorArray([
		Color(0.01, 0.015, 0.03),
		Color(0.24, 0.25, 0.27),
		Color(0.56, 0.56, 0.55),
		Color(0.89, 0.87, 0.83),
		Color(1.0, 0.99, 0.96),
	])
	color_lut = GradientTexture1D.new()
	color_lut.gradient = grad
	color_lut.width = 256
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.03
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.16
	env.adjustment_color_correction = color_lut

	# 3. HDR Glow / Bloom
	env.glow_enabled = true
	env.glow_normalized = true
	env.glow_intensity = 0.65
	env.glow_strength = 0.95
	env.glow_bloom = 0.22
	env.glow_hdr_threshold = 1.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	# 4. Atmospheric Light Scattering (aerial perspective + sun scatter)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.00055
	env.fog_light_color = Color(0.86, 0.90, 0.98)
	env.fog_light_energy = 1.1
	env.fog_sun_scatter = 0.48
	env.fog_aerial_perspective = 0.68
	env.fog_sky_affect = 0.35

	# 5. Ambient Occlusion (PBR ORM AO on all surfaces; SSAO enabled on Forward+/Compatibility)
	var renderer := RenderingServer.get_current_rendering_method()
	if renderer != "mobile":
		env.ssao_enabled = true
		env.ssao_radius = 1.6
		env.ssao_intensity = 1.35

	# 6. Volumetric Fog on Forward+ (paired with mobile-safe volumetric sun shafts everywhere)
	if renderer == "forward_plus":
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.004
		env.volumetric_fog_albedo = Color(1.0, 0.95, 0.86)
		env.volumetric_fog_anisotropy = 0.65
		env.volumetric_fog_length = 260.0

	world_env.environment = env

func _setup_soft_shadows() -> void:
	sun.light_color = Color(1.0, 0.92, 0.78)
	sun.light_energy = 1.45
	sun.light_angular_distance = 1.6
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 260.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = 2.4
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.5

func _enhance_imported_pbr_materials() -> void:
	var seen := {}
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		var m := mi.mesh
		if m == null:
			continue
		for s in m.get_surface_count():
			var mat := m.surface_get_material(s) as StandardMaterial3D
			if mat == null:
				continue
			if seen.has(mat):
				continue
			seen[mat] = true
			var mname := mat.resource_name.to_lower()
			material_stats["pbr"] += 1
			if mat.normal_enabled and mat.normal_texture != null:
				material_stats["normal"] += 1
			if mat.roughness_texture != null:
				material_stats["roughness"] += 1
			if mat.ao_enabled or mat.roughness_texture != null:
				mat.ao_enabled = true
				mat.ao_light_affect = 0.55
				if mat.ao_texture == null and mat.roughness_texture != null:
					mat.ao_texture = mat.roughness_texture
					mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
				material_stats["ao"] += 1
			# Alpha cutout maps (Folhagem & Grade)
			if "folhagem" in mname or "grade" in mname:
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				mat.alpha_scissor_threshold = 0.45
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				material_stats["alpha"] += 1
			# Clearcoat (Camada de verniz)
			if "vidro" in mname or "pastilha" in mname or "cortina" in mname or "metal" in mname or "esmalte" in mname:
				mat.clearcoat_enabled = true
				mat.clearcoat = 0.85
				mat.clearcoat_roughness = 0.12
				material_stats["clearcoat"] += 1
			# Emissive HDR materials
			if "emissivo" in mname:
				mat.emission_enabled = true
				mat.emission_energy_multiplier = 3.2
				material_stats["emissive"] += 1
			# Procedural noise macro-detail on large urban surfaces
			if "asfalto" in mname or "calcada" in mname or "reboco" in mname:
				mat.detail_enabled = true
				mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
				mat.detail_albedo = noise_tex
				mat.detail_uv_layer = BaseMaterial3D.DETAIL_UV_1
				material_stats["procedural_noise"] += 1

func _setup_reflection_probes() -> void:
	# Local IBL probes for key districts
	var probe_specs := [
		["Probe_Paulista", Vector3(-240, 42, 700), Vector3(360, 120, 220)],
		["Probe_Anhangabau", Vector3(-30, 18, -340), Vector3(260, 100, 320)],
		["Probe_Se", Vector3(140, 20, -160), Vector3(240, 100, 240)],
	]
	for spec in probe_specs:
		var probe := ReflectionProbe.new()
		probe.name = spec[0]
		probe.position = spec[1]
		probe.size = spec[2]
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.intensity = 0.85
		probe.box_projection = true
		add_child(probe)
		reflection_probes.append(probe)

func _setup_planar_reflections() -> void:
	refl_viewport = SubViewport.new()
	refl_viewport.name = "PlanarReflectionViewport"
	refl_viewport.size = Vector2i(512, 512)
	refl_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	refl_viewport.world_3d = get_viewport().world_3d
	add_child(refl_viewport)

	refl_cam = Camera3D.new()
	refl_cam.name = "PlanarReflectionCamera"
	refl_cam.cull_mask = 1  # Exclude layer 2 (the mirror planes themselves)
	refl_cam.far = cam.far
	refl_cam.fov = cam.fov
	refl_viewport.add_child(refl_cam)

	var shader := load("res://shaders/planar_reflection.gdshader") as Shader
	var mirror_specs := [
		# [name, godot_pos, size_xz]
		["Espelho_Republica", Vector3(-367.0, 0.62, -459.0), Vector2(16.0, 12.0)],
		["Espelho_Anhangabau", Vector3(-35.0, 0.14, -405.0), Vector2(28.0, 56.0)],
		["Espelho_Se", Vector3(148.0, 0.14, -155.0), Vector2(18.0, 14.0)],
		["Espelho_MASP", Vector3(-255.0, 26.14, 688.0), Vector2(44.0, 18.0)],
	]
	for spec in mirror_specs:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("reflection_tex", refl_viewport.get_texture())
		mat.set_shader_parameter("noise_tex", noise_tex)
		var plane := PlaneMesh.new()
		plane.size = spec[2]
		var mi := MeshInstance3D.new()
		mi.name = spec[0]
		mi.mesh = plane
		mi.material_override = mat
		mi.position = spec[1]
		mi.layers = 2  # Visible to main camera (mask 3), hidden from reflection camera (mask 1)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		planar_mirrors.append(mi)
	cam.cull_mask = 3

func _setup_volumetric_light_shafts() -> void:
	var shader := load("res://shaders/volumetric_shaft.gdshader") as Shader
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("noise_tex", noise_tex)
	var shaft_positions := [
		Vector3(-255, 58, 690),   # Paulista / MASP sunbeam
		Vector3(-35, 36, -380),   # Vale do Anhangabaú sunbeam
		Vector3(145, 36, -155),   # Praça da Sé sunbeam
		Vector3(465, 34, -580),   # Mercado Municipal sunbeam
		Vector3(-365, 32, -455),  # Praça da República sunbeam
	]
	var cyl := CylinderMesh.new()
	cyl.top_radius = 9.0
	cyl.bottom_radius = 22.0
	cyl.height = 85.0
	cyl.radial_segments = 16
	cyl.cap_top = false
	cyl.cap_bottom = false
	for idx in shaft_positions.size():
		var mi := MeshInstance3D.new()
		mi.name = "LuzVolumetrica_%d" % idx
		mi.mesh = cyl
		mi.material_override = mat
		mi.position = shaft_positions[idx]
		mi.rotation_degrees = Vector3(22, -30, 14)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		volumetric_shafts.append(mi)

func _setup_particles() -> void:
	# 1. GPUParticles3D: sunlit urban dust, falling leaves, fountain mist & tunnel steam
	var gpu_specs := [
		["GPU_Poeira_Paulista", Vector3(-255, 34, 695), Vector3(60, 14, 30), Color(1.0, 0.94, 0.78, 0.55), Vector3(0.4, 0.15, 0.1), 120, 0.18],
		["GPU_Folhas_Trianon", Vector3(-255, 38, 800), Vector3(45, 10, 45), Color(0.55, 0.78, 0.34, 0.85), Vector3(0.8, -0.7, 0.3), 80, 0.35],
		["GPU_Nevoa_Anhangabau", Vector3(-35, 2.5, -405), Vector3(18, 2.0, 32), Color(0.85, 0.94, 1.0, 0.45), Vector3(0.1, 1.4, 0.1), 140, 0.65],
		["GPU_Vapor_Tunel9Julho", Vector3(-165, 24, 640), Vector3(14, 3.0, 10), Color(0.92, 0.92, 0.95, 0.4), Vector3(0.2, 1.8, -0.4), 90, 0.9],
	]
	for spec in gpu_specs:
		var gp := GPUParticles3D.new()
		gp.name = spec[0]
		gp.position = spec[1]
		gp.amount = spec[5]
		gp.lifetime = 4.5
		gp.preprocess = 1.5
		gp.visibility_aabb = AABB(-spec[2] * 1.5, spec[2] * 3.0)
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = spec[2] * 0.5
		pm.direction = spec[4].normalized()
		pm.initial_velocity_min = 0.6
		pm.initial_velocity_max = 1.8
		pm.gravity = Vector3(0, spec[4].y * 0.4, 0)
		pm.scale_min = spec[6] * 0.7
		pm.scale_max = spec[6] * 1.3
		pm.color = spec[3]
		gp.process_material = pm
		var quad := QuadMesh.new()
		quad.size = Vector2(spec[6], spec[6])
		var qmat := StandardMaterial3D.new()
		qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qmat.vertex_color_use_as_albedo = true
		quad.material = qmat
		gp.draw_pass_1 = quad
		add_child(gp)
		gpu_particles.append(gp)

	# 2. CPUParticles3D: circling urban birds/pigeons above Praça da Sé & República
	var cpu_specs := [
		["CPU_Passaros_Se", Vector3(145, 28, -165), Color(0.92, 0.91, 0.88, 0.95)],
		["CPU_Passaros_Republica", Vector3(-367, 24, -459), Color(0.86, 0.88, 0.90, 0.95)],
	]
	for spec in cpu_specs:
		var cp := CPUParticles3D.new()
		cp.name = spec[0]
		cp.position = spec[1]
		cp.amount = 24
		cp.lifetime = 8.0
		cp.preprocess = 2.0
		cp.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		cp.emission_sphere_radius = 22.0
		cp.gravity = Vector3(0, 0.05, 0)
		cp.orbit_velocity_min = 0.12
		cp.orbit_velocity_max = 0.28
		cp.tangential_accel_min = 1.0
		cp.tangential_accel_max = 2.5
		cp.color = spec[2]
		var bird := PrismMesh.new()
		bird.size = Vector3(0.65, 0.18, 0.42)
		var bmat := StandardMaterial3D.new()
		bmat.vertex_color_use_as_albedo = true
		bird.material = bmat
		cp.mesh = bird
		add_child(cp)
		cpu_particles.append(cp)

func _setup_motion_blur() -> void:
	var shader := load("res://shaders/motion_blur.gdshader") as Shader
	motion_mat = ShaderMaterial.new()
	motion_mat.shader = shader
	motion_rect.material = motion_mat
	motion_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_view(index: int) -> void:
	view_idx = posmod(index, views.size())
	var v: Array = views[view_idx]
	cam.global_position = v[1]
	cam.look_at(v[2], Vector3.UP)
	yaw = cam.rotation.y
	pitch = cam.rotation.x
	if hud_label:
		hud_label.text = "SP02 • %s  (%d/%d)  [Espaço/Setas: vistas | WASD+Mouse: voar | Esc: sair]" % [v[0], view_idx + 1, views.size()]

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				get_tree().quit()
			KEY_SPACE, KEY_RIGHT:
				set_view(view_idx + 1)
			KEY_LEFT:
				set_view(view_idx - 1)
	elif event is InputEventScreenTouch:
		if event.pressed and touch_drag_idx == -1:
			touch_drag_idx = event.index
		elif not event.pressed and event.index == touch_drag_idx:
			touch_drag_idx = -1
	elif event is InputEventScreenDrag and event.index == touch_drag_idx:
		yaw -= event.relative.x * 0.0045
		pitch = clampf(pitch - event.relative.y * 0.0045, -1.45, 1.45)
		cam.rotation = Vector3(pitch, yaw, 0.0)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = event.pressed
	elif event is InputEventMouseMotion and dragging:
		yaw -= event.relative.x * 0.004
		pitch = clampf(pitch - event.relative.y * 0.004, -1.45, 1.45)
		cam.rotation = Vector3(pitch, yaw, 0.0)

func _process(dt: float) -> void:
	# Free-fly camera movement (keyboard + touch buttons)
	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W) or fly_forward: move -= cam.global_basis.z
	if Input.is_key_pressed(KEY_S) or fly_back: move += cam.global_basis.z
	if Input.is_key_pressed(KEY_A): move -= cam.global_basis.x
	if Input.is_key_pressed(KEY_D): move += cam.global_basis.x
	if Input.is_key_pressed(KEY_E) or fly_up: move += Vector3.UP
	if Input.is_key_pressed(KEY_Q) or fly_down: move -= Vector3.UP
	if move.length_squared() > 0.0:
		var spd := 180.0 if Input.is_key_pressed(KEY_SHIFT) else 75.0
		cam.global_position += move.normalized() * spd * dt
	if hud_label:
		var v: Array = views[view_idx]
		hud_label.text = "SP02 • %s (%d/%d) | %d FPS | Arraste para olhar" % [v[0], view_idx + 1, views.size(), Engine.get_frames_per_second()]

	# Sync Planar Reflection camera across nearest mirror plane height
	if refl_cam and planar_mirrors.size() > 0:
		var best_y := planar_mirrors[0].global_position.y
		var best_d := INF
		for m in planar_mirrors:
			var d := cam.global_position.distance_squared_to(m.global_position)
			if d < best_d:
				best_d = d
				best_y = m.global_position.y
		var p := cam.global_position
		refl_cam.global_position = Vector3(p.x, 2.0 * best_y - p.y, p.z)
		refl_cam.rotation = Vector3(-cam.rotation.x, cam.rotation.y, -cam.rotation.z)
		refl_cam.fov = cam.fov

	# Drive Motion Blur shader from camera angular & linear velocity
	if motion_mat and dt > 0.0001:
		var dpos := (cam.global_position - prev_cam_pos) / dt
		var drot := (cam.rotation - prev_cam_rot) / dt
		var forward_speed := absf(dpos.dot(-cam.global_basis.z))
		var blur_vec := Vector2(drot.y * 0.008, -drot.x * 0.008)
		var radial := clampf(forward_speed * 0.00014, 0.0, 0.022)
		motion_mat.set_shader_parameter("blur_vector", blur_vec)
		motion_mat.set_shader_parameter("radial_strength", radial)
		prev_cam_pos = cam.global_position
		prev_cam_rot = cam.rotation

func checklist_report() -> Dictionary:
	var env := world_env.environment
	return {
		"materiais_pbr": material_stats["pbr"] > 0,
		"mapa_de_normais": material_stats["normal"] > 0,
		"mapa_alfa": material_stats["alpha"] > 0,
		"mapa_de_sombras": sun.shadow_enabled,
		"luz_baseada_em_imagem": env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY and reflection_probes.size() > 0,
		"materiais_emissivos": material_stats["emissive"] > 0,
		"reflexo_planar": refl_viewport != null and planar_mirrors.size() > 0,
		"particulas_na_gpu": gpu_particles.size() > 0,
		"camada_de_verniz": material_stats["clearcoat"] > 0,
		"luz_volumetrica": volumetric_shafts.size() > 0,
		"brilho_hdr": env.glow_enabled,
		"ruido_procedural": noise_tex != null and material_stats["procedural_noise"] > 0,
		"mapa_rugosidade": material_stats["roughness"] > 0,
		"desfoque_de_movimento": motion_mat != null,
		"oclusao_de_ambiente": material_stats["ao"] > 0,
		"ceu_hdri": env.sky != null and env.sky.sky_material is PanoramaSkyMaterial and (env.sky.sky_material as PanoramaSkyMaterial).panorama != null,
		"sombra_suave": sun.shadow_blur >= 1.5 and sun.light_angular_distance > 0.0,
		"dispersao_de_luz": env.fog_enabled and env.fog_sun_scatter > 0.0 and env.fog_aerial_perspective > 0.0,
		"particulas": cpu_particles.size() > 0 and gpu_particles.size() > 0,
		"correcao_de_cor": env.adjustment_enabled and env.adjustment_color_correction != null and env.tonemap_mode == Environment.TONE_MAPPER_AGX,
	}
