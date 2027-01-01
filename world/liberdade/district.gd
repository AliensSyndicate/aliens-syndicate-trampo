extends Node3D
# Região da Liberdade (São Paulo) — versão aprimorada:
# - Elementos culturais e de rua totalmente destrutíveis via BreakableProps:
#   cerejeiras (sakura), bordos verdes, postes vermelhos Suzuranto (com lanternas
#   e bandeiras Nobori), barracas gastronômicas, barracas com guarda-sol, lanternas
#   de pedra tōrō, bancos, balizadores e postes dos arcos festivos.
# - Marcos fixos não destrutíveis e 100% acessíveis de carro:
#   • 4 grandes Torii vermelhos (vãos totalmente livres)
#   • Lago de carpas com shader de água animada, borda baixa de pedra e ponte
#     vermelha arqueada Taiko-bashi com rampa de colisão contínua (layer 1)
#   • Pavilhão japonês Azumaya com telhado kawara curvo e 4 rampas suaves
#   • Medalhão central da Feirinha assentado no piso, com pétalas de sakura
# - Acabamento gráfico superior: laca vermelha acetinada, lanternas chochin com
#   textura de costelas de bambu, telhas japonesas kawara, partículas de pétalas
#   de sakura caindo e carpas articuladas nadando no lago.

const Layout = preload("layout.gd")
const Signs = preload("signs.gd")
const Relief = preload("../city_relief.gd")
const BreakableProps = preload("../breakable_props.gd")

const SEEN := 280.0
const SEEN_FAR := 620.0
const SEEN_DETAIL := 180.0

# Paleta calibrada para sol 2.05 (rica, saturada e sem estourar branco)
const TORII_RED := Color("cc1e18")
const TORII_RED_D := Color("941210")
const TORII_CAP := Color("20232a")
const POLE_RED := Color("c41f1a")
const LANTERN_CREAM := Color("ffefc2")
const LANTERN_GLOW := Color("ffd478")
const CONC := Color("b4afa6")
const CONC_D := Color("7d7870")
const STEEL_D := Color("23272f")
const WOOD_RED := Color("78211a")
const WOOD := Color("96623b")
const WOOD_D := Color("59361f")
const ROOF_DARK := Color("2b3440")
const STONE_WARM := Color("b8aa99")
const STONE_SLATE := Color("767985")
const STONE_BRICK := Color("943a29")
const STONE_MOSS := Color("5f6c5a")
const SAKURA := [Color("9c2855"), Color("df5c8c"), Color("f5aec9")]
const SAKURA_DEEP := [Color("851f49"), Color("c94476"), Color("eb92b5")]
const MAPLE := [Color("235e1e"), Color("3f8f29"), Color("78be38")]
const BARK := Color("543525")
const GOLD := Color("e5b43c")
const WHITE := Color("f5f0e6")
const RAINBOW := [
	Color("e0312c"), Color("f28b24"), Color("f2cb29"),
	Color("35a849"), Color("2280d6"), Color("6c42b8"),
	Color("cf3e8a"), Color("e8563a"),
]

var points := PackedVector3Array()
var normals := PackedVector3Array()
var inks := PackedColorArray()
var luck := RandomNumberGenerator.new()

var lacquer_mat: StandardMaterial3D
var matte_mat: StandardMaterial3D
var warm_lantern_mat: StandardMaterial3D
var red_lantern_mat: StandardMaterial3D
var water_mat: ShaderMaterial
var kawara_mat: StandardMaterial3D
var steam_mat: StandardMaterial3D
var breakable: BreakableProps

var _ramp_body: StaticBody3D
var _sway_banners: Array[Dictionary] = []
var _steam_puffs: Array[Dictionary] = []
var _koi_fish: Array[Dictionary] = []
var _clock := 0.0

func _init(drawn := true, br: BreakableProps = null) -> void:
	breakable = br
	luck.seed = 1908

	# Colisões transitáveis (rampas da ponte do lago, pavilhão e medalhão) existem
	# tanto no cliente quanto no servidor headless!
	_ramp_body = StaticBody3D.new()
	_ramp_body.collision_layer = 1
	_ramp_body.collision_mask = 0
	add_child(_ramp_body)

	if not drawn:
		_register_headless_props()
		_build_koi_bridge_ramp_only()
		_build_azumaya_ramp_only()
		return

	lacquer_mat = StandardMaterial3D.new()
	lacquer_mat.vertex_color_use_as_albedo = true
	lacquer_mat.vertex_color_is_srgb = true
	lacquer_mat.roughness = 0.48
	lacquer_mat.metallic = 0.0
	lacquer_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	lacquer_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY

	matte_mat = StandardMaterial3D.new()
	matte_mat.vertex_color_use_as_albedo = true
	matte_mat.vertex_color_is_srgb = true
	matte_mat.roughness = 0.84
	matte_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY

	var warm_tex := Signs.get_lantern_ribbed(true)
	warm_lantern_mat = StandardMaterial3D.new()
	warm_lantern_mat.albedo_texture = warm_tex
	warm_lantern_mat.roughness = 0.42
	warm_lantern_mat.emission_enabled = true
	warm_lantern_mat.emission_texture = warm_tex
	warm_lantern_mat.emission_energy_multiplier = 1.15

	var red_tex := Signs.get_lantern_ribbed(false)
	red_lantern_mat = StandardMaterial3D.new()
	red_lantern_mat.albedo_texture = red_tex
	red_lantern_mat.roughness = 0.45
	red_lantern_mat.emission_enabled = true
	red_lantern_mat.emission_texture = red_tex
	red_lantern_mat.emission_energy_multiplier = 0.45

	var kawara_tex := Signs.get_kawara_roof()
	kawara_mat = StandardMaterial3D.new()
	kawara_mat.albedo_texture = kawara_tex
	kawara_mat.roughness = 0.48
	kawara_mat.metallic = 0.18
	kawara_mat.uv1_scale = Vector3(3.0, 2.0, 1.0)
	kawara_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	water_mat = ShaderMaterial.new()
	water_mat.shader = load("res://world/liberdade/koi_water.gdshader")

	steam_mat = StandardMaterial3D.new()
	steam_mat.albedo_color = Color(0.98, 0.98, 1.0, 0.24)
	steam_mat.roughness = 1.0
	steam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	steam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# 1. Marcos fixos não destrutíveis (Torii abertos, Lago + Ponte com rampas, Azumaya com rampas, Medalhão com rampa)
	build_toriis()
	commit(SEEN_FAR, true, lacquer_mat)

	build_plaza_inlay()
	commit(SEEN_FAR, false, matte_mat)

	build_koi_garden()
	commit(SEEN, true, lacquer_mat)

	build_azumaya()
	commit(SEEN, true, lacquer_mat)

	# 2. Elementos culturais e urbanos 100% destrutíveis (nós individuais registrados em BreakableProps)
	build_festival_lantern_posts()
	build_suzurantos()
	build_food_stalls()
	build_umbrella_stalls()
	build_plaza_flora()
	build_sidewalk_sakuras()
	build_shop_awnings()
	commit(SEEN_DETAIL, false, matte_mat)
	build_bollards_and_petals()

	# 3. Atmosfera viva: partículas leves de pétalas de sakura caindo na praça
	build_sakura_particles()

func _register_headless_props() -> void:
	if not breakable:
		return
	for s: Dictionary in Layout.suzurantos():
		breakable.register(foot(s.pos), 0.36, 5.2 * float(s.scale), 120.0, true, BreakableProps.Style.SUZURANTO, float(s.scale))
	for st: Dictionary in Layout.food_stalls():
		breakable.register(foot(st.pos), 2.1, 3.2, 140.0, true, BreakableProps.Style.STALL, 1.0)
	for u: Dictionary in Layout.umbrella_stalls():
		breakable.register(foot(u.pos), 1.35, 3.0, 80.0, false, BreakableProps.Style.BLOOM, 1.0)
	for p: Vector2 in _sakura_spots():
		breakable.register(foot(p), 0.45, 6.2, 210.0, true, BreakableProps.Style.SAKURA_TREE, 1.0)
	for p: Vector2 in _sidewalk_sakura_spots():
		breakable.register(foot(p), 0.42, 5.6, 190.0, true, BreakableProps.Style.SAKURA_TREE, 0.85)
	for p: Vector2 in _maple_spots():
		breakable.register(foot(p), 0.42, 6.0, 210.0, true, BreakableProps.Style.GREEN_TREE, 1.0)
	for tp: Vector2 in _toro_spots():
		breakable.register(foot(tp), 0.42, 2.2, 90.0, true, BreakableProps.Style.TORO, 1.0)
	for rp: Vector2 in _festival_post_spots():
		breakable.register(foot(rp), 0.30, 5.2, 100.0, true, BreakableProps.Style.SUZURANTO, 0.9)

func _process(delta: float) -> void:
	_clock += delta
	for b: Dictionary in _sway_banners:
		var node: MeshInstance3D = b.node
		if not is_instance_valid(node) or not node.visible:
			continue
		var base_yaw: float = b.yaw
		var phase: float = b.phase
		node.rotation.y = base_yaw + sin(_clock * 1.45 + phase) * 0.08
		node.rotation.z = sin(_clock * 1.9 + phase * 1.3) * 0.03
	for s: Dictionary in _steam_puffs:
		var node: MeshInstance3D = s.node
		if not is_instance_valid(node) or not node.is_visible_in_tree():
			continue
		var t := fposmod(_clock * 0.50 + float(s.phase), 1.0)
		var origin: Vector3 = s.origin
		node.position = origin + Vector3(sin(_clock * 2.1 + float(s.phase) * 6.0) * 0.14 * t, t * 1.35, cos(_clock * 1.7 + float(s.phase) * 4.0) * 0.10 * t)
		var sc := lerpf(0.24, 0.56, t) * (1.0 - maxf(0.0, t - 0.68) * 2.4)
		node.scale = Vector3.ONE * maxf(0.01, sc)
	for k: Dictionary in _koi_fish:
		var node: Node3D = k.node
		var ang := _clock * float(k.speed) + float(k.phase)
		var rx: float = k.rx
		var rz: float = k.rz
		var local := Vector3(cos(ang) * rx, float(k.y), sin(ang) * rz)
		var tang := Vector3(-sin(ang) * rx, 0.0, cos(ang) * rz)
		var basis: Basis = k.basis
		node.position = (k.center as Vector3) + basis * local
		node.rotation.y = atan2((basis * tang).x, (basis * tang).z)
		var tail: Node3D = k.tail
		tail.rotation.y = sin(_clock * 6.8 + float(k.phase) * 2.0) * 0.36

# --- Helpers de geometria & colisão ------------------------------------------

static func foot(p: Vector2) -> Vector3:
	return Vector3(p.x, Relief.terrain(p.x, p.y), p.y)

static func yaw_of(dir: Vector2) -> float:
	return atan2(dir.x, dir.y)

func _add_ramp_box(center: Vector3, size: Vector3, basis: Basis) -> void:
	var col := CollisionShape3D.new()
	var shp := BoxShape3D.new()
	shp.size = size
	col.shape = shp
	col.transform = Transform3D(basis, center)
	_ramp_body.add_child(col)

static func _slab_basis(from_p: Vector3, to_p: Vector3) -> Basis:
	var z_axis := (to_p - from_p).normalized()
	var x_axis := Vector3.UP.cross(z_axis)
	if x_axis.length_squared() < 1e-6:
		x_axis = Vector3.RIGHT
	else:
		x_axis = x_axis.normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	return Basis(x_axis, y_axis, z_axis)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	# Em Godot, faces frontais são horárias -> normal externa = (c - a) x (b - a)!
	var n := (c - a).cross(b - a).normalized()
	if n.length_squared() < 1e-8:
		return
	for p in [a, b, c, a, c, d]:
		points.append(p)
		normals.append(n)
		inks.append(color)

func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	if n.length_squared() < 1e-8:
		return
	for p in [a, b, c]:
		points.append(p)
		normals.append(n)
		inks.append(color)

func add_box(center: Vector3, size: Vector3, color: Color, turn := Basis.IDENTITY) -> void:
	var h := size * 0.5
	var c := [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z),
		Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z),
		Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z),
		Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
	]
	for i in 8:
		c[i] = center + turn * c[i]
	for q in [[3, 2, 6, 7], [1, 0, 4, 5], [2, 1, 5, 6], [0, 3, 7, 4], [7, 6, 5, 4], [0, 1, 2, 3]]:
		_quad(c[q[0]], c[q[1]], c[q[2]], c[q[3]], color)

func add_cyl(bottom: Vector3, r0: float, r1: float, h: float, segs: int, color: Color, turn := Basis.IDENTITY, cap_top := true, cap_bot := false) -> void:
	var ring0 := []
	var ring1 := []
	for i in segs:
		var ang := i * TAU / segs
		var ca := cos(ang)
		var sa := sin(ang)
		ring0.append(bottom + turn * Vector3(ca * r0, 0.0, sa * r0))
		ring1.append(bottom + turn * Vector3(ca * r1, h, sa * r1))
	for i in segs:
		var j := (i + 1) % segs
		_quad(ring0[i], ring0[j], ring1[j], ring1[i], color)
	if cap_top and r1 > 0.01:
		var top_c := bottom + turn * Vector3(0, h, 0)
		for i in segs:
			_tri(top_c, ring1[(i + 1) % segs], ring1[i], color)
	if cap_bot and r0 > 0.01:
		for i in segs:
			_tri(bottom, ring0[i], ring0[(i + 1) % segs], color)

func add_beam(a: Vector3, b: Vector3, r0: float, r1: float, segs: int, color: Color) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.001:
		return
	var y_axis := d / length
	var ref := Vector3.UP if absf(y_axis.y) < 0.95 else Vector3.RIGHT
	var x_axis := ref.cross(y_axis).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	add_cyl(a, r0, r1, length, segs, color, Basis(x_axis, y_axis, z_axis), true, false)

func add_crown(center: Vector3, r: float, palette: Array, flat := 0.78, segs := 9, rings := 5) -> void:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0 * flat
	m.radial_segments = segs
	m.rings = rings
	var arr := m.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for i in range(0, idxs.size(), 3):
		var avg_y := (verts[idxs[i]].y + verts[idxs[i + 1]].y + verts[idxs[i + 2]].y) / 3.0
		var col: Color = palette[0] if avg_y < -r * 0.16 else (palette[2] if avg_y > r * 0.22 else palette[1])
		for k in 3:
			var idx := idxs[i + k]
			points.append(center + verts[idx])
			normals.append(norms[idx])
			inks.append(col)

func _bake_centered() -> Dictionary:
	if points.is_empty():
		return {}
	var center := Vector3.ZERO
	for p in points:
		center += p
	center /= float(points.size())
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in points.size():
		st.set_color(inks[i])
		st.set_normal(normals[i])
		st.add_vertex(points[i] - center)
	var mesh := st.commit()
	points.clear()
	normals.clear()
	inks.clear()
	return {"mesh": mesh, "center": center}

func _commit_prop(mat: Material, seen: float, shadows: bool, parent: Node3D = self) -> MeshInstance3D:
	var data := _bake_centered()
	if data.is_empty():
		return null
	var node := MeshInstance3D.new()
	node.mesh = data.mesh
	node.position = data.center - (parent.position if parent != self else Vector3.ZERO)
	node.material_override = mat
	node.visibility_range_end = seen
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func commit(seen: float, shadows: bool, mat: Material) -> void:
	if points.is_empty():
		return
	var buckets := {}
	for i in range(0, points.size(), 3):
		var cx := (points[i].x + points[i + 1].x + points[i + 2].x) / 3.0
		var cz := (points[i].z + points[i + 1].z + points[i + 2].z) / 3.0
		var key := Vector2i(floori(cx / 80.0), floori(cz / 80.0))
		if not buckets.has(key):
			buckets[key] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
		var b: Array = buckets[key]
		for k in 3:
			b[0].append(points[i + k])
			b[1].append(normals[i + k])
			b[2].append(inks[i + k])
	for b: Array in buckets.values():
		var pts: PackedVector3Array = b[0]
		var nms: PackedVector3Array = b[1]
		var cls: PackedColorArray = b[2]
		var center := Vector3.ZERO
		for p in pts:
			center += p
		center /= float(pts.size())
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in pts.size():
			st.set_color(cls[i])
			st.set_normal(nms[i])
			st.add_vertex(pts[i] - center)
		var node := MeshInstance3D.new()
		node.mesh = st.commit()
		node.position = center
		node.material_override = mat
		node.visibility_range_end = seen
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	points.clear()
	normals.clear()
	inks.clear()

func _add_textured_quad(pos: Vector3, size: Vector2, yaw: float, tex: Texture2D, seen := SEEN, emissive := 0.22, two_sided := true, pitch := 0.0, parent: Node3D = self) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.50
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED if two_sided else BaseMaterial3D.CULL_BACK
	if emissive > 0.0:
		mat.emission_enabled = true
		mat.emission_texture = tex
		mat.emission_energy_multiplier = emissive
	var n := MeshInstance3D.new()
	n.mesh = q
	n.material_override = mat
	n.position = pos - (parent.position if parent != self else Vector3.ZERO)
	n.rotation = Vector3(pitch, yaw, 0.0)
	n.visibility_range_end = seen
	parent.add_child(n)
	return n

func _make_lantern_node(pos: Vector3, r: float, hh: float, warm := true, seen := SEEN, parent: Node3D = self) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = r
	m.height = hh * 2.15
	m.radial_segments = 12
	m.rings = 6
	var n := MeshInstance3D.new()
	n.mesh = m
	n.material_override = warm_lantern_mat if warm else red_lantern_mat
	n.position = pos - (parent.position if parent != self else Vector3.ZERO)
	n.visibility_range_end = seen
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n

# --- 1. Grandes Torii Vermelhos (marcos fixos, vãos abertos) ------------------

func build_toriis() -> void:
	var plaque_tex := Signs.get_torii_plaque()
	for t: Dictionary in Layout.toriis():
		_build_one_torii(t.pos, t.dir, float(t.half_span), float(t.beam_h), float(t.scale), plaque_tex, bool(t.street))

func _build_one_torii(pos_xz: Vector2, dir: Vector2, half_span: float, beam_h: float, sc: float, plaque_tex: Texture2D, _is_street: bool) -> void:
	var side := Vector2(-dir.y, dir.x).normalized()
	var y_mid := Relief.terrain(pos_xz.x, pos_xz.y)
	var p_left := pos_xz - side * half_span
	var p_right := pos_xz + side * half_span
	var y_base := maxf(y_mid, maxf(Relief.terrain(p_left.x, p_left.y), Relief.terrain(p_right.x, p_right.y)))
	var yaw := yaw_of(dir)
	var basis := Basis(Vector3.UP, yaw)
	var origin := Vector3(pos_xz.x, y_base, pos_xz.y)

	var tilt := 0.36 * sc
	var r_bot := 0.70 * sc
	var r_top := 0.51 * sc
	var top_h := beam_h + 1.9 * sc

	for s: float in [-1.0, 1.0]:
		var bot_xy := pos_xz + side * s * half_span
		var ground_y := Relief.terrain(bot_xy.x, bot_xy.y)
		var ped_bot := Vector3(bot_xy.x, ground_y - 0.85, bot_xy.y)
		var ped_h := (y_base - ground_y) + 1.9 * sc
		# Base chanfrada de concreto com chapa escura e parafusos aparentes
		add_cyl(ped_bot, 1.08 * sc, 0.84 * sc, ped_h, 12, CONC, Basis.IDENTITY, true, false)
		add_cyl(ped_bot + Vector3(0, ped_h - 0.14 * sc, 0), 0.89 * sc, 0.80 * sc, 0.22 * sc, 12, CONC_D)
		var plate_y := y_base + 1.05 * sc
		add_cyl(Vector3(bot_xy.x, plate_y, bot_xy.y), 0.80 * sc, 0.78 * sc, 0.10 * sc, 12, STEEL_D)
		add_cyl(Vector3(bot_xy.x, plate_y + 0.10 * sc, bot_xy.y), 0.76 * sc, 0.74 * sc, 0.24 * sc, 12, TORII_RED_D)
		for b_i in 8:
			var ba := b_i * TAU / 8.0
			var bolt_pos := Vector3(bot_xy.x + cos(ba) * 0.77 * sc, plate_y + 0.18 * sc, bot_xy.y + sin(ba) * 0.77 * sc)
			add_cyl(bolt_pos, 0.045 * sc, 0.045 * sc, 0.09 * sc, 6, CONC)

		var p0 := origin + basis * Vector3(s * half_span, 0.9 * sc, 0.0)
		var p1 := origin + basis * Vector3(s * (half_span - tilt), top_h, 0.0)
		add_beam(p0, p1, r_bot, r_top, 14, TORII_RED)
		add_cyl(p1 - Vector3(0, 0.16 * sc, 0), r_top * 1.22, r_top * 1.22, 0.30 * sc, 14, TORII_CAP)

	# Viga Nuki com cunhas pretas Kusabi e acabamentos dourados
	var nuki_w := half_span * 2.0 + 3.6 * sc
	add_box(origin + basis * Vector3(0.0, beam_h, 0.0), Vector3(nuki_w, 0.74 * sc, 0.64 * sc), TORII_RED, basis)
	for s: float in [-1.0, 1.0]:
		add_box(origin + basis * Vector3(s * (nuki_w * 0.5 - 0.12 * sc), beam_h, 0.0), Vector3(0.24 * sc, 0.88 * sc, 0.72 * sc), TORII_CAP, basis)
		add_box(origin + basis * Vector3(s * (nuki_w * 0.5 - 0.02 * sc), beam_h, 0.0), Vector3(0.06 * sc, 0.52 * sc, 0.44 * sc), GOLD, basis)
		add_box(origin + basis * Vector3(s * (half_span - tilt * 0.8), beam_h, 0.0), Vector3(1.20 * sc, 0.92 * sc, 0.68 * sc), TORII_CAP, basis)

	# Gakuzuka central
	var mid_h := top_h - beam_h + 0.16 * sc
	add_box(origin + basis * Vector3(0.0, beam_h + mid_h * 0.5, 0.0), Vector3(0.90 * sc, mid_h, 0.58 * sc), TORII_RED, basis)

	# Viga Kasagi / Shimaki curva com 16 segmentos suaves
	var wing := half_span + 3.05 * sc
	var segs := 16
	var curve_lift := 1.15 * sc
	for i in segs:
		var t0 := lerpf(-1.0, 1.0, float(i) / segs)
		var t1 := lerpf(-1.0, 1.0, float(i + 1) / segs)
		var x0 := t0 * wing
		var x1 := t1 * wing
		var lift0 := curve_lift * (t0 * t0 * t0 * t0 * 0.62 + t0 * t0 * 0.38)
		var lift1 := curve_lift * (t1 * t1 * t1 * t1 * 0.62 + t1 * t1 * 0.38)
		_add_arch_seg(origin, basis, x0, x1, top_h + lift0, top_h + lift1, 0.78 * sc, 0.64 * sc, TORII_RED)
		_add_arch_seg(origin, basis, x0, x1, top_h + lift0 + 0.78 * sc, top_h + lift1 + 0.78 * sc, 0.36 * sc, 0.86 * sc, TORII_CAP)

	# Placa dourada dupla face "LIBERDADE"
	var plaque_w := 4.1 * sc
	var plaque_h := 1.06 * sc
	var py := beam_h + mid_h * 0.52
	add_box(origin + basis * Vector3(0.0, py, 0.0), Vector3(plaque_w + 0.22 * sc, plaque_h + 0.22 * sc, 0.88 * sc), TORII_CAP, basis)
	add_box(origin + basis * Vector3(0.0, py, 0.0), Vector3(plaque_w + 0.08 * sc, plaque_h + 0.08 * sc, 0.90 * sc), GOLD, basis)
	_add_textured_quad(origin + basis * Vector3(0.0, py, 0.46 * sc), Vector2(plaque_w, plaque_h), yaw, plaque_tex, SEEN_FAR, 0.32, false)
	_add_textured_quad(origin + basis * Vector3(0.0, py, -0.46 * sc), Vector2(plaque_w, plaque_h), yaw + PI, plaque_tex, SEEN_FAR, 0.32, false)

func _add_arch_seg(origin: Vector3, basis: Basis, x0: float, x1: float, y0: float, y1: float, h: float, hz: float, col: Color) -> void:
	var a0 := origin + basis * Vector3(x0, y0, hz)
	var a1 := origin + basis * Vector3(x1, y1, hz)
	var a2 := origin + basis * Vector3(x1, y1 + h, hz)
	var a3 := origin + basis * Vector3(x0, y0 + h, hz)
	var b0 := origin + basis * Vector3(x0, y0, -hz)
	var b1 := origin + basis * Vector3(x1, y1, -hz)
	var b2 := origin + basis * Vector3(x1, y1 + h, -hz)
	var b3 := origin + basis * Vector3(x0, y0 + h, -hz)
	_quad(a0, a1, a2, a3, col)
	_quad(b1, b0, b3, b2, col)
	_quad(a3, a2, b2, b3, col)
	_quad(b0, b1, a1, a0, col.darkened(0.22))
	if x0 < 0.0:
		_quad(b0, a0, a3, b3, col.darkened(0.1))
	else:
		_quad(a1, b1, b2, a2, col.darkened(0.1))

# --- 2. Medalhão Central da Feirinha (piso assentado no terreno) --------------
# A praça é inclinada: um disco plano viraria um degrau no lado baixo, que o
# caminho dos pedestres atravessa. Por isso o desenho acompanha o chão, que já
# é a colisão.

const PLAZA_LIFT := 0.14

func build_plaza_inlay() -> void:
	var c := Layout.PLAZA_CENTER
	var segs := 32
	for i in segs:
		var a0 := i * TAU / segs
		var a1 := (i + 1) * TAU / segs
		_flat_ring_seg_y(c, 12.8, 15.2, a0, a1, 0.01, STONE_BRICK.darkened(0.08) if i % 2 == 0 else STONE_BRICK)
		_flat_ring_seg_y(c, 11.4, 12.8, a0, a1, 0.01, STONE_BRICK if i % 2 == 0 else STONE_BRICK.lightened(0.1))
		_flat_ring_seg_y(c, 9.5, 11.4, a0, a1, 0.005, STONE_WARM if i % 2 == 0 else STONE_SLATE.lightened(0.28))
		_flat_ring_seg_y(c, 8.8, 9.5, a0, a1, 0.012, TORII_RED_D)
		_flat_ring_seg_y(c, 4.8, 8.8, a0, a1, 0.0, STONE_WARM.lightened(0.05) if i % 2 == 0 else STONE_WARM.darkened(0.06))
		# Mosaico central de 8 pétalas de sakura com aro dourado
		var petal_col := Color("d66f94") if i % 4 == 0 else STONE_WARM.lightened(0.08)
		_flat_ring_seg_y(c, 2.2, 4.8, a0, a1, 0.008, petal_col)
		_flat_ring_seg_y(c, 1.8, 2.2, a0, a1, 0.014, GOLD)
		_flat_ring_seg_y(c, 0.0, 1.8, a0, a1, 0.018, STONE_BRICK)

	# Faixa de tijolinho no corredor de entrada oeste
	var ed := Vector2.from_angle(Layout.PLAZA_WAY_ANGLES[7])
	var es := Vector2(-ed.y, ed.x)
	for k in 12:
		var d0 := lerpf(13.0, 40.0, float(k) / 12.0)
		var d1 := lerpf(13.0, 40.0, float(k + 1) / 12.0)
		for side: float in [-1.0, 1.0]:
			var p0 := c + ed * d0 + es * side * 2.85
			var p1 := c + ed * d1 + es * side * 2.85
			var p2 := c + ed * d1 + es * side * 3.45
			var p3 := c + ed * d0 + es * side * 3.45
			_quad(foot(p0) + Vector3.UP * 0.14, foot(p1) + Vector3.UP * 0.14, foot(p2) + Vector3.UP * 0.14, foot(p3) + Vector3.UP * 0.14, STONE_BRICK)

# Um setor de anel assentado no terreno, em faixas curtas para acompanhar o relevo.
func _flat_ring_seg_y(c: Vector2, r0: float, r1: float, a0: float, a1: float, lift: float, col: Color) -> void:
	var steps := ceili((r1 - r0) / 1.5)
	for k in steps:
		var near := lerpf(r0, r1, float(k) / steps)
		var far := lerpf(r0, r1, float(k + 1) / steps)
		var p0 := _on_plaza(c + Vector2.from_angle(a0) * near, lift)
		var p1 := _on_plaza(c + Vector2.from_angle(a1) * near, lift)
		var p2 := _on_plaza(c + Vector2.from_angle(a1) * far, lift)
		var p3 := _on_plaza(c + Vector2.from_angle(a0) * far, lift)
		if near <= 0.01:
			_tri(p0, p3, p2, col)
		else:
			_quad(p0, p3, p2, p1, col)

static func _on_plaza(p: Vector2, lift: float) -> Vector3:
	return foot(p) + Vector3.UP * (PLAZA_LIFT + lift)

# --- Postes dos arcos festivos centrais (DESTRUTÍVEIS!) ----------------------

func _festival_post_spots() -> Array[Vector2]:
	var c := Layout.PLAZA_CENTER
	return [c + Vector2(-7.8, -7.8), c + Vector2(7.8, -7.8), c + Vector2(7.8, 7.8), c + Vector2(-7.8, 7.8)]

func build_festival_lantern_posts() -> void:
	var c := Layout.PLAZA_CENTER
	var spots := _festival_post_spots()
	var post_tops: Array[Vector3] = []
	for sp: Vector2 in spots:
		var base_y := Relief.terrain(sp.x, sp.y)
		var root := Node3D.new()
		root.position = Vector3(sp.x, base_y, sp.y)
		add_child(root)
		add_cyl(Vector3(sp.x, base_y - 0.1, sp.y), 0.24, 0.19, 0.72, 8, CONC_D)
		add_cyl(Vector3(sp.x, base_y + 0.62, sp.y), 0.15, 0.12, 4.9, 8, TORII_RED)
		add_cyl(Vector3(sp.x, base_y + 5.45, sp.y), 0.16, 0.10, 0.20, 8, GOLD)
		var p_node := _commit_prop(lacquer_mat, SEEN, true, root)
		post_tops.append(Vector3(sp.x, base_y + 5.38, sp.y))
		if breakable:
			var ent := breakable.register(Vector3(sp.x, base_y, sp.y), 0.34, 5.4, 100.0, true, BreakableProps.Style.SUZURANTO, 0.9)
			ent.nodes.append(root)
			if p_node:
				ent.nodes.append(p_node)

	# Cabos curvos de lanternas festivas chochin texturizadas acima do centro
	for i in 4:
		var a: Vector3 = post_tops[i]
		var b: Vector3 = post_tops[(i + 1) % 4]
		for s in 6:
			var t0 := float(s) / 6.0
			var t1 := float(s + 1) / 6.0
			var p0 := a.lerp(b, t0) - Vector3(0, sin(t0 * PI) * 0.55, 0)
			var p1 := a.lerp(b, t1) - Vector3(0, sin(t1 * PI) * 0.55, 0)
			add_beam(p0, p1, 0.032, 0.032, 6, STEEL_D)
		for k in 5:
			var t := lerpf(0.16, 0.84, float(k) / 4.0)
			var lp := a.lerp(b, t) - Vector3(0, sin(t * PI) * 0.55 + 0.34, 0)
			_make_lantern_node(lp, 0.24, 0.28, k % 2 != 0, SEEN)
	add_beam(post_tops[0], post_tops[2], 0.035, 0.035, 6, STEEL_D)
	add_beam(post_tops[1], post_tops[3], 0.035, 0.035, 6, STEEL_D)
	# Grande lanterna chochin central com costelas, tampas escuras e borla dourada
	var mid_top := (post_tops[0] + post_tops[2]) * 0.5 + Vector3(0, -0.58, 0)
	_make_lantern_node(mid_top + Vector3(0, -0.25, 0), 0.78, 0.72, false, SEEN)
	add_cyl(mid_top + Vector3(0, 0.44, 0), 0.56, 0.44, 0.20, 12, TORII_CAP)
	add_cyl(mid_top + Vector3(0, -1.04, 0), 0.44, 0.56, 0.18, 12, TORII_CAP)
	add_cyl(mid_top + Vector3(0, -1.42, 0), 0.10, 0.20, 0.38, 8, GOLD)
	commit(SEEN, false, lacquer_mat)

# --- 3. Lago de Carpas com shader, borda baixa e ponte Taiko-bashi acessível ---

func _pond_metrics() -> Dictionary:
	var pc := Layout.pond_center()
	var ang := Layout.pond_angle()
	var basis := Basis(Vector3.UP, ang)
	var rx := 9.2
	var rz := 5.6
	var rim_max_y := Relief.terrain(pc.x, pc.y)
	for i in 16:
		var a := i * TAU / 16.0
		var off := basis * Vector3(cos(a) * rx, 0, sin(a) * rz)
		rim_max_y = maxf(rim_max_y, Relief.terrain(pc.x + off.x, pc.y + off.z))
	return {"pc": pc, "ang": ang, "basis": basis, "rx": rx, "rz": rz, "base": Vector3(pc.x, rim_max_y + 0.04, pc.y)}

func _build_koi_bridge_ramp_only() -> void:
	var pm := _pond_metrics()
	var basis: Basis = pm.basis
	var base: Vector3 = pm.base
	var rz: float = pm.rz
	var rx: float = pm.rx

	# Fundo raso transitável do lago (sem parede bloqueando!)
	var bed_shape := CylinderShape3D.new()
	bed_shape.radius = rx + 0.6
	bed_shape.height = 0.5
	var bed_col := CollisionShape3D.new()
	bed_col.shape = bed_shape
	bed_col.position = base + Vector3(0, -0.08, 0)
	_ramp_body.add_child(bed_col)

	# Rampa curva contínua sobre a ponte arqueada Taiko-bashi + acessos suaves nas pontas
	var b_len := rz * 2.0 + 3.2
	var arch_h := 1.45
	var water_y := 0.24
	var b_segs := 14
	for i in b_segs:
		var t0 := lerpf(-1.0, 1.0, float(i) / b_segs)
		var t1 := lerpf(-1.0, 1.0, float(i + 1) / b_segs)
		var z0 := t0 * (b_len * 0.5)
		var z1 := t1 * (b_len * 0.5)
		var y0 := water_y + arch_h * (1.0 - t0 * t0)
		var y1 := water_y + arch_h * (1.0 - t1 * t1)
		var mid := Vector3(0.0, (y0 + y1) * 0.5 - 0.12, (z0 + z1) * 0.5)
		var pitch := atan2(y1 - y0, z1 - z0)
		var seg_l := Vector2(z1 - z0, y1 - y0).length() + 0.18
		_add_ramp_box(base + basis * mid, Vector3(3.6, 0.24, seg_l), basis * Basis(Vector3.RIGHT, -pitch))
	# Rampas longas suaves descendo das duas pontas da ponte até a grama real
	for side: float in [-1.0, 1.0]:
		var w_top := base + basis * Vector3(0, water_y, side * (b_len * 0.5))
		var w_bot_xz := base + basis * Vector3(0, 0, side * (b_len * 0.5 + 4.4))
		var w_bot := Vector3(w_bot_xz.x, Relief.terrain(w_bot_xz.x, w_bot_xz.z) - 0.02, w_bot_xz.z)
		var rb := _slab_basis(w_top, w_bot)
		var seg_l := w_top.distance_to(w_bot) + 0.35
		_add_ramp_box((w_top + w_bot) * 0.5 - rb.y * 0.12, Vector3(3.8, 0.24, seg_l), rb)

func build_koi_garden() -> void:
	_build_koi_bridge_ramp_only()
	var pm := _pond_metrics()
	var basis: Basis = pm.basis
	var base: Vector3 = pm.base
	var rx: float = pm.rx
	var rz: float = pm.rz
	var segs := 28
	var water_y := 0.24

	# Borda de pedra baixa e lisa (nível do chão -> visual elegante e 100% acessível!)
	for i in segs:
		var a0 := i * TAU / segs
		var a1 := (i + 1) * TAU / segs
		var p0 := base + basis * Vector3(cos(a0) * rx, 0.06, sin(a0) * rz)
		var p1 := base + basis * Vector3(cos(a1) * rx, 0.06, sin(a1) * rz)
		_tri(base + Vector3.UP * 0.06, p0, p1, Color("0f3745"))
		# Anel plano de pedras baixas em volta do lago (+0.08..0.16 m, zero muro!)
		var o0 := base + basis * Vector3(cos(a0) * (rx + 0.95), 0.10, sin(a0) * (rz + 0.95))
		var o1 := base + basis * Vector3(cos(a1) * (rx + 0.95), 0.10, sin(a1) * (rz + 0.95))
		var g0 := Relief.terrain(o0.x, o0.z) - 0.04
		var g1 := Relief.terrain(o1.x, o1.z) - 0.04
		var rcol := CONC if i % 2 == 0 else STONE_MOSS.lightened(0.18)
		_quad(p0 + Vector3.UP * 0.20, p1 + Vector3.UP * 0.20, o1 + Vector3.UP * 0.14, o0 + Vector3.UP * 0.14, rcol)
		_quad(o0 + Vector3.UP * 0.14, o1 + Vector3.UP * 0.14, Vector3(o1.x, g1, o1.z), Vector3(o0.x, g0, o0.z), STONE_MOSS)

	# Superfície d'água animada com koi_water.gdshader (UVs 0..1 limpas)
	var wst := SurfaceTool.new()
	wst.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var a0 := i * TAU / segs
		var a1 := (i + 1) * TAU / segs
		var uv0 := Vector2(0.5, 0.5)
		var uv1 := Vector2(0.5 + cos(a0) * 0.5, 0.5 + sin(a0) * 0.5)
		var uv2 := Vector2(0.5 + cos(a1) * 0.5, 0.5 + sin(a1) * 0.5)
		var v0 := Vector3(0, water_y, 0)
		var v1 := basis * Vector3(cos(a0) * (rx + 0.18), water_y, sin(a0) * (rz + 0.18))
		var v2 := basis * Vector3(cos(a1) * (rx + 0.18), water_y, sin(a1) * (rz + 0.18))
		wst.set_normal(Vector3.UP); wst.set_uv(uv0); wst.add_vertex(v0)
		wst.set_normal(Vector3.UP); wst.set_uv(uv1); wst.add_vertex(v1)
		wst.set_normal(Vector3.UP); wst.set_uv(uv2); wst.add_vertex(v2)
	var water_node := MeshInstance3D.new()
	water_node.mesh = wst.commit()
	water_node.position = base
	water_node.material_override = water_mat
	water_node.visibility_range_end = SEEN
	water_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water_node)

	# Folhas de lótus + flores de sakura flutuando na água
	for lp: Array in [[-5.0, 2.1, 0.72], [-3.9, 2.7, 0.50], [4.6, -2.0, 0.74], [5.5, -1.3, 0.52], [3.6, 2.6, 0.58], [-5.3, -2.0, 0.65]]:
		var lpos := base + basis * Vector3(lp[0], water_y + 0.03, lp[1])
		add_cyl(lpos, float(lp[2]), float(lp[2]), 0.035, 10, Color("3c8f38"))
		if lp[0] > 3.2 or lp[0] < -4.5:
			add_crown(lpos + Vector3(0, 0.09, 0), 0.17, SAKURA, 0.75, 6, 3)

	# Ponte vermelha arqueada Taiko-bashi (com rampas de acesso visuais em ambos os lados!)
	var b_len := rz * 2.0 + 3.2
	var b_w := 3.6
	var arch_h := 1.45
	var b_segs := 14
	for i in b_segs:
		var t0 := lerpf(-1.0, 1.0, float(i) / b_segs)
		var t1 := lerpf(-1.0, 1.0, float(i + 1) / b_segs)
		var z0 := t0 * (b_len * 0.5)
		var z1 := t1 * (b_len * 0.5)
		var y0 := water_y + arch_h * (1.0 - t0 * t0)
		var y1 := water_y + arch_h * (1.0 - t1 * t1)
		var mid := Vector3(0.0, (y0 + y1) * 0.5 - 0.10, (z0 + z1) * 0.5)
		var pitch := atan2(y1 - y0, z1 - z0)
		var seg_l := Vector2(z1 - z0, y1 - y0).length() + 0.12
		var seg_turn := basis * Basis(Vector3.RIGHT, -pitch)
		var plank_col := WOOD if i % 2 == 0 else WOOD.darkened(0.10)
		add_box(base + basis * mid, Vector3(b_w, 0.22, seg_l), plank_col, seg_turn)
		for sx: float in [-b_w * 0.5 + 0.12, b_w * 0.5 - 0.12]:
			add_box(base + basis * (mid + Vector3(sx, -0.02, 0.0)), Vector3(0.20, 0.32, seg_l), TORII_RED, seg_turn)
			add_box(base + basis * (mid + Vector3(sx, 0.94, 0.0)), Vector3(0.16, 0.13, seg_l), TORII_RED, seg_turn)
			add_box(base + basis * (mid + Vector3(sx, 0.48, 0.0)), Vector3(0.10, 0.08, seg_l), TORII_RED_D, seg_turn)
			# Balaústres verticais
			add_box(base + basis * (mid + Vector3(sx, 0.46, 0.0)), Vector3(0.07, 0.88, 0.07), TORII_RED_D, basis)
		if i % 3 == 0:
			for sx: float in [-b_w * 0.5 + 0.12, b_w * 0.5 - 0.12]:
				var post_b := base + basis * Vector3(sx, y0, z0)
				add_box(post_b + Vector3(0, 0.56, 0), Vector3(0.20, 1.14, 0.20), TORII_RED, basis)
				add_cyl(post_b + Vector3(0, 1.14, 0), 0.12, 0.08, 0.16, 8, GOLD)
				add_crown(post_b + Vector3(0, 1.32, 0), 0.10, [GOLD.darkened(0.15), GOLD, GOLD.lightened(0.2)], 1.0, 6, 3)

	# Rampas visuais longas e suaves nos dois lados da ponte (sem degrau!)
	for side: float in [-1.0, 1.0]:
		var w_top := base + basis * Vector3(0, water_y, side * (b_len * 0.5))
		var w_bot_xz := base + basis * Vector3(0, 0, side * (b_len * 0.5 + 4.4))
		var w_bot := Vector3(w_bot_xz.x, Relief.terrain(w_bot_xz.x, w_bot_xz.z) - 0.02, w_bot_xz.z)
		var rb := _slab_basis(w_top, w_bot)
		var seg_l := w_top.distance_to(w_bot) + 0.35
		var mid := (w_top + w_bot) * 0.5 - rb.y * 0.10
		add_box(mid, Vector3(b_w + 0.2, 0.22, seg_l), WOOD.darkened(0.08), rb)
		for sx: float in [-b_w * 0.5 - 0.02, b_w * 0.5 + 0.02]:
			add_box(mid + rb.x * sx + rb.y * 0.06, Vector3(0.20, 0.28, seg_l), TORII_RED_D, rb)

	# 5 carpas ornamentais articuladas nadando suavemente
	var koi_colors := [Color("ff621a"), Color("fff2e0"), Color("f5b62b"), Color("e83226"), Color("ff9e38")]
	for k in 5:
		var fish := Node3D.new()
		var fmat := StandardMaterial3D.new()
		fmat.albedo_color = koi_colors[k]
		fmat.roughness = 0.25
		fmat.emission_enabled = true
		fmat.emission = koi_colors[k]
		fmat.emission_energy_multiplier = 0.35
		var body_m := MeshInstance3D.new()
		var bm := SphereMesh.new()
		bm.radius = 0.17
		bm.height = 0.92
		bm.radial_segments = 8
		bm.rings = 4
		body_m.mesh = bm
		body_m.rotation.x = PI * 0.5
		body_m.scale = Vector3(1.0, 1.0, 0.65)
		body_m.material_override = fmat
		fish.add_child(body_m)
		# Barbatanas peitorais laterais
		for fs: float in [-1.0, 1.0]:
			var fin := MeshInstance3D.new()
			var fm := BoxMesh.new()
			fm.size = Vector3(0.32, 0.04, 0.18)
			fin.mesh = fm
			fin.position = Vector3(fs * 0.20, 0.0, 0.10)
			fin.rotation.y = fs * 0.35
			fin.material_override = fmat
			fish.add_child(fin)
		# Cauda articulada
		var tail := Node3D.new()
		tail.position = Vector3(0, 0, -0.40)
		var tm_node := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(0.05, 0.22, 0.36)
		tm_node.mesh = tm
		tm_node.position = Vector3(0, 0, -0.18)
		tm_node.material_override = fmat
		tail.add_child(tm_node)
		fish.add_child(tail)
		add_child(fish)
		_koi_fish.append({
			"node": fish,
			"tail": tail,
			"center": base,
			"basis": basis,
			"rx": 4.8 + float(k % 3) * 1.15,
			"rz": 2.3 + float(k % 2) * 0.95,
			"y": water_y + 0.03,
			"speed": 0.32 + float(k) * 0.07,
			"phase": float(k) * TAU / 5.0,
		})

	# Lanternas de pedra tōrō em volta do lago (DESTRUTÍVEIS!)
	for tp: Vector2 in _toro_spots():
		_build_one_toro(tp)

func _toro_spots() -> Array[Vector2]:
	var pm := _pond_metrics()
	var basis: Basis = pm.basis
	var base: Vector3 = pm.base
	var rx: float = pm.rx
	var rz: float = pm.rz
	var out: Array[Vector2] = []
	for tp: Array in [[-rx - 1.8, 2.4], [rx + 1.8, -2.4], [-3.2, rz + 2.4], [3.2, -rz - 2.4]]:
		var off := basis * Vector3(tp[0], 0.0, tp[1])
		out.append(Vector2(base.x + off.x, base.z + off.z))
	return out

func _build_one_toro(pos: Vector2) -> void:
	var root := Node3D.new()
	var base := foot(pos)
	root.position = base
	add_child(root)
	add_cyl(base, 0.48, 0.36, 0.30, 6, CONC_D)
	add_cyl(base + Vector3(0, 0.30, 0), 0.19, 0.16, 1.05, 6, CONC)
	add_box(base + Vector3(0, 1.38, 0), Vector3(0.56, 0.10, 0.56), CONC_D)
	add_cyl(base + Vector3(0, 1.78, 0), 0.72, 0.12, 0.40, 6, CONC_D)
	add_cyl(base + Vector3(0, 2.18, 0), 0.15, 0.05, 0.20, 6, CONC)
	var st_node := _commit_prop(matte_mat, SEEN, true, root)
	var glow := _make_lantern_node(base + Vector3(0, 1.59, 0), 0.20, 0.18, true, SEEN, root)
	if breakable:
		var ent := breakable.register(base, 0.45, 2.3, 90.0, true, BreakableProps.Style.TORO, 1.0)
		ent.nodes.append(root)
		if st_node:
			ent.nodes.append(st_node)
		ent.nodes.append(glow)

# --- 4. Pavilhão Japonês Azumaya (4 rampas suaves transitáveis) ---------------

func _build_azumaya_ramp_only() -> void:
	var pc := Layout.pavilion_center()
	var yaw := yaw_of((Layout.PLAZA_CENTER - pc).normalized())
	var basis := Basis(Vector3.UP, yaw)
	var max_y := Relief.terrain(pc.x, pc.y)
	for sx: float in [-3.6, 3.6]:
		for sz: float in [-3.6, 3.6]:
			var off := basis * Vector3(sx, 0, sz)
			max_y = maxf(max_y, Relief.terrain(pc.x + off.x, pc.y + off.z))
	var deck_y := max_y + 0.18
	var w := 7.2
	_add_ramp_box(Vector3(pc.x, deck_y - 0.18, pc.y), Vector3(w + 0.8, 0.36, w + 0.8), basis)
	# 4 rampas largas suaves nas quatro faces
	for i in 4:
		var dir_local: Vector3 = [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)][i]
		var r_dir := basis * dir_local
		var p_in := Vector3(pc.x, deck_y, pc.y) + r_dir * (w * 0.5 + 0.1)
		var p_out_xz := Vector3(pc.x, deck_y, pc.y) + r_dir * (w * 0.5 + 3.4)
		var p_out := Vector3(p_out_xz.x, Relief.terrain(p_out_xz.x, p_out_xz.z) - 0.02, p_out_xz.z)
		var rb := _slab_basis(p_in, p_out)
		var seg_l := p_in.distance_to(p_out) + 0.30
		_add_ramp_box((p_in + p_out) * 0.5 - rb.y * 0.12, Vector3(w * 0.92, 0.24, seg_l), rb)

func build_azumaya() -> void:
	_build_azumaya_ramp_only()
	var pc := Layout.pavilion_center()
	var yaw := yaw_of((Layout.PLAZA_CENTER - pc).normalized())
	var basis := Basis(Vector3.UP, yaw)
	var max_y := Relief.terrain(pc.x, pc.y)
	for sx: float in [-3.6, 3.6]:
		for sz: float in [-3.6, 3.6]:
			var off := basis * Vector3(sx, 0, sz)
			max_y = maxf(max_y, Relief.terrain(pc.x + off.x, pc.y + off.z))
	var deck_y := max_y + 0.18
	var base := Vector3(pc.x, deck_y, pc.y)
	var w := 7.2
	var h := 3.8

	# Piso elevado com borda de tijolo e 4 rampas visuais suaves
	add_box(base + Vector3(0, -0.22, 0), Vector3(w + 0.9, 0.44, w + 0.9), CONC_D, basis)
	add_box(base + Vector3(0, 0.01, 0), Vector3(w + 0.3, 0.06, w + 0.3), STONE_WARM, basis)
	for i in 4:
		var dir_local: Vector3 = [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)][i]
		var r_dir := basis * dir_local
		var p_in := base + r_dir * (w * 0.5 + 0.1)
		var p_out_xz := base + r_dir * (w * 0.5 + 3.4)
		var p_out := Vector3(p_out_xz.x, Relief.terrain(p_out_xz.x, p_out_xz.z) - 0.01, p_out_xz.z)
		var rb := _slab_basis(p_in, p_out)
		var seg_l := p_in.distance_to(p_out) + 0.25
		add_box((p_in + p_out) * 0.5 - rb.y * 0.08, Vector3(w * 0.92, 0.18, seg_l), STONE_WARM.darkened(0.06), rb)

	# 4 colunas vermelhas laqueadas com mãos-francesas e beiral dourado
	for sx: float in [-w * 0.44, w * 0.44]:
		for sz: float in [-w * 0.44, w * 0.44]:
			var cb := base + basis * Vector3(sx, 0.02, sz)
			add_cyl(cb, 0.28, 0.24, 0.24, 8, STEEL_D)
			add_cyl(cb + Vector3(0, 0.24, 0), 0.22, 0.19, h - 0.24, 10, TORII_RED)
			add_box(cb + basis * Vector3(-signf(sx) * 0.45, h - 0.35, 0), Vector3(0.9, 0.14, 0.14), TORII_RED_D, basis)
			add_box(cb + basis * Vector3(0, h - 0.35, -signf(sz) * 0.45), Vector3(0.14, 0.14, 0.9), TORII_RED_D, basis)

	# Telhado duplo curvo com textura de telhas japonesas kawara!
	_add_kawara_pagoda_roof(base + Vector3(0, h, 0), w + 3.2, 1.75, basis)
	_add_kawara_pagoda_roof(base + Vector3(0, h + 1.85, 0), w * 0.62, 1.35, basis)
	add_cyl(base + Vector3(0, h + 3.2, 0), 0.22, 0.06, 1.05, 8, GOLD)
	# Lanterna de papel quente pendurada bem no centro do pavilhão
	_make_lantern_node(base + Vector3(0, h - 0.72, 0), 0.42, 0.45, true, SEEN)

func _add_kawara_pagoda_roof(origin: Vector3, span: float, rise: float, basis: Basis) -> void:
	# Beiral vermelho e vigas escuras
	add_box(origin + Vector3(0, -0.06, 0), Vector3(span - 0.4, 0.20, span - 0.4), TORII_RED, basis)
	# 4 águas curvas com curva japonesa sori (levantando levemente nos cantos!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := span * 0.5
	var rings := 4
	for side_i in 4:
		var ang := side_i * PI * 0.5
		var side_b := basis * Basis(Vector3.UP, ang)
		for ri in rings:
			var t0 := float(ri) / rings
			var t1 := float(ri + 1) / rings
			var y0 := rise * pow(t0, 0.72)
			var y1 := rise * pow(t1, 0.72)
			var w0 := h * (1.0 - t0)
			var w1 := h * (1.0 - t1)
			var flare0 := 0.26 * (1.0 - t0) * (1.0 - t0)
			var flare1 := 0.26 * (1.0 - t1) * (1.0 - t1)
			var p0 := side_b * Vector3(-w0, y0 + flare0, w0)
			var p1 := side_b * Vector3(w0, y0 + flare0, w0)
			var p2 := side_b * Vector3(w1, y1 + flare1, w1)
			var p3 := side_b * Vector3(-w1, y1 + flare1, w1)
			var n := (p1 - p0).cross(p2 - p0).normalized()
			st.set_normal(n); st.set_uv(Vector2(0, t0)); st.add_vertex(p0)
			st.set_normal(n); st.set_uv(Vector2(1, t0)); st.add_vertex(p1)
			st.set_normal(n); st.set_uv(Vector2(1, t1)); st.add_vertex(p2)
			st.set_normal(n); st.set_uv(Vector2(0, t0)); st.add_vertex(p0)
			st.set_normal(n); st.set_uv(Vector2(1, t1)); st.add_vertex(p2)
			st.set_normal(n); st.set_uv(Vector2(0, t1)); st.add_vertex(p3)
	var rn := MeshInstance3D.new()
	rn.mesh = st.commit()
	rn.position = origin
	rn.material_override = kawara_mat
	rn.visibility_range_end = SEEN
	rn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(rn)

# --- 5. Postes Suzuranto (DESTRUTÍVEIS, 3 lanternas texturizadas + Nobori) ----

func build_suzurantos() -> void:
	var tex_sakura := Signs.get_nobori(0)
	var tex_bamboo := Signs.get_nobori(1)

	for s: Dictionary in Layout.suzurantos():
		var pos: Vector2 = s.pos
		var inward: Vector2 = s.inward.normalized()
		var sc: float = s.scale
		var yaw := yaw_of(inward)
		var basis := Basis(Vector3.UP, yaw)
		var base := foot(pos)

		var root := Node3D.new()
		root.position = base
		add_child(root)

		var b_off := base + Vector3.DOWN * 0.25
		# Base robusta com flange metálico + poste vermelho fino
		add_cyl(b_off, 0.25 * sc, 0.17 * sc, 0.92 * sc, 10, CONC_D)
		add_cyl(b_off + Vector3(0, 0.92 * sc, 0), 0.18 * sc, 0.15 * sc, 0.12 * sc, 10, STEEL_D)
		add_cyl(b_off + Vector3(0, 1.04 * sc, 0), 0.125 * sc, 0.105 * sc, 3.35 * sc, 10, POLE_RED)

		# Curva suave com 4 segmentos tubulares
		var curve := [
			b_off + Vector3(0, 4.35 * sc, 0),
			b_off + basis * Vector3(0, 4.86 * sc, 0.18 * sc),
			b_off + basis * Vector3(0, 5.26 * sc, 0.56 * sc),
			b_off + basis * Vector3(0, 5.52 * sc, 1.02 * sc),
			b_off + basis * Vector3(0, 5.58 * sc, 1.44 * sc),
		]
		for ci in curve.size() - 1:
			add_beam(curve[ci], curve[ci + 1], lerpf(0.105, 0.088, float(ci) / 4.0) * sc, lerpf(0.105, 0.085, float(ci + 1) / 4.0) * sc, 8, POLE_RED)

		# Travessa curva estilo mini-torii com tampas escuras
		var bar_c: Vector3 = curve[-1]
		var bar_half := 1.42 * sc
		for i in 6:
			var t0 := lerpf(-1.0, 1.0, float(i) / 6.0)
			var t1 := lerpf(-1.0, 1.0, float(i + 1) / 6.0)
			var y0 := 0.19 * sc * (t0 * t0)
			var y1 := 0.19 * sc * (t1 * t1)
			_add_arch_seg(bar_c, basis, t0 * bar_half, t1 * bar_half, y0 - 0.13 * sc, y1 - 0.13 * sc, 0.28 * sc, 0.11 * sc, POLE_RED)

		# 3 suportes e tampas vermelhas das lanternas
		for lx: float in [-0.92 * sc, 0.0, 0.92 * sc]:
			var l_top := bar_c + basis * Vector3(lx, -0.10 * sc, 0.0)
			add_cyl(l_top - Vector3(0, 0.12 * sc, 0), 0.03 * sc, 0.03 * sc, 0.16 * sc, 6, STEEL_D)
			add_cyl(l_top - Vector3(0, 0.20 * sc, 0), 0.17 * sc, 0.11 * sc, 0.09 * sc, 10, TORII_RED)
			add_cyl(l_top - Vector3(0, 0.65 * sc, 0), 0.11 * sc, 0.15 * sc, 0.08 * sc, 10, TORII_RED)

		# Suporte da bandeira Nobori
		var banner_kind: int = s.banner
		if banner_kind >= 0:
			var arm_p0 := b_off + Vector3(0, 4.18 * sc, 0)
			var arm_p1 := b_off + basis * Vector3(0, 4.18 * sc, -0.82 * sc)
			add_beam(arm_p0, arm_p1, 0.03 * sc, 0.025 * sc, 6, STEEL_D)

		var pole_mesh := _commit_prop(lacquer_mat, SEEN, true, root)

		# 3 globos chochin creme com textura de costelas de bambu
		var ent: BreakableProps.Entry = breakable.register(base, 0.36, 5.2 * sc, 120.0, true, BreakableProps.Style.SUZURANTO, sc) if breakable else null
		if ent:
			ent.nodes.append(root)
			if pole_mesh:
				ent.nodes.append(pole_mesh)
		for lx: float in [-0.92 * sc, 0.0, 0.92 * sc]:
			var l_top := bar_c + basis * Vector3(lx, -0.10 * sc, 0.0)
			var ln := _make_lantern_node(l_top - Vector3(0, 0.40 * sc, 0), 0.21 * sc, 0.22 * sc, true, SEEN, root)
			if ent:
				ent.nodes.append(ln)
		if banner_kind >= 0:
			var b_pos := b_off + basis * Vector3(0.0, 3.05 * sc, -0.44 * sc)
			var tex: Texture2D = tex_sakura if banner_kind == 0 else tex_bamboo
			var b_yaw := yaw + PI * 0.5
			var bn := _add_textured_quad(b_pos, Vector2(0.74 * sc, 2.12 * sc), b_yaw, tex, SEEN_DETAIL, 0.12, true, 0.0, root)
			_sway_banners.append({"node": bn, "yaw": b_yaw, "phase": float(s.index) * 0.87})
			if ent:
				ent.nodes.append(bn)

# --- 6. Feirinha da Liberdade (DESTRUTÍVEL!) ----------------------------------

func build_food_stalls() -> void:
	var awning_tex := Signs.get_striped_awning(Color("d62b22"), Color("f7f3eb"))
	for st: Dictionary in Layout.food_stalls():
		var pos: Vector2 = st.pos
		var yaw: float = st.yaw
		var basis := Basis(Vector3.UP, yaw)
		var base := foot(pos)
		var root := Node3D.new()
		root.position = base
		add_child(root)

		var w := 5.2
		var d := 3.1
		var h := 2.95
		# Base baixa, balcão de madeira laqueada e interior quente
		add_box(base + basis * Vector3(0.0, 0.06, 0.0), Vector3(w + 0.3, 0.12, d + 0.3), WOOD_D, basis)
		add_box(base + basis * Vector3(0.0, 0.54, d * 0.5 - 0.38), Vector3(w - 0.16, 0.94, 0.74), WOOD_RED, basis)
		add_box(base + basis * Vector3(0.0, 1.05, d * 0.5 - 0.36), Vector3(w + 0.04, 0.09, 0.88), Color("cc9f6d"), basis)
		# Parede traseira creme iluminada + prateleira
		add_box(base + basis * Vector3(0.0, 1.48, -d * 0.5 + 0.09), Vector3(w - 0.1, 2.75, 0.14), Color("f2dfc0"), basis)
		add_box(base + basis * Vector3(0.0, 0.65, -d * 0.5 + 0.18), Vector3(w - 0.2, 1.12, 0.14), WOOD_D, basis)
		add_box(base + basis * Vector3(0.0, 1.72, -d * 0.5 + 0.28), Vector3(w - 0.5, 0.07, 0.28), WOOD, basis)
		# 4 postes de suporte
		for sx: float in [-w * 0.48, w * 0.48]:
			for sz: float in [-d * 0.46, d * 0.46]:
				add_box(base + basis * Vector3(sx, h * 0.5, sz), Vector3(0.14, h, 0.14), WOOD_D, basis)
		# Telhado inclinado listrado
		var roof_c := base + basis * Vector3(0.0, h + 0.28, 0.12)
		var roof_turn := basis * Basis(Vector3.RIGHT, 0.24)
		add_box(roof_c, Vector3(w + 0.4, 0.12, d + 1.08), TORII_RED, roof_turn)
		# Chapa escura (teppan) com yakisoba, vegetais e gengibre
		var griddle_p := base + basis * Vector3(-0.35, 1.13, d * 0.5 - 0.36)
		add_box(griddle_p, Vector3(2.25, 0.10, 0.62), Color("1e2228"), basis)
		add_box(griddle_p + Vector3(0, 0.06, 0), Vector3(1.88, 0.08, 0.44), Color("cf8d2d"), basis)
		add_box(griddle_p + basis * Vector3(0.55, 0.09, 0.05), Vector3(0.45, 0.05, 0.24), Color("d9382e"), basis)
		add_box(griddle_p + basis * Vector3(-0.48, 0.09, -0.05), Vector3(0.42, 0.05, 0.22), Color("4f9938"), basis)
		# Condimentos, caixas takeout e banquinhos
		for cx: float in [1.35, 1.62, 1.90]:
			var bcol := Color("d62e24") if cx < 1.5 else (Color("f0c229") if cx < 1.75 else WHITE)
			add_cyl(base + basis * Vector3(cx, 1.10, d * 0.5 - 0.34), 0.06, 0.05, 0.24, 6, bcol)
		add_box(base + basis * Vector3(2.15, 1.24, d * 0.5 - 0.34), Vector3(0.28, 0.28, 0.22), WHITE, basis)
		for stool_x: float in [-1.5, 0.0, 1.5]:
			add_cyl(base + basis * Vector3(stool_x, 0.0, d * 0.5 + 0.55), 0.18, 0.18, 0.48, 7, WOOD_RED)
			add_cyl(base + basis * Vector3(stool_x, 0.48, d * 0.5 + 0.55), 0.22, 0.22, 0.06, 7, Color("cc9f6d"))

		var stall_mesh := _commit_prop(matte_mat, SEEN, true, root)
		var roof_q := _add_textured_quad(roof_c + roof_turn * Vector3(0.0, 0.075, 0.0), Vector2(w + 0.42, d + 1.10), yaw, awning_tex, SEEN, 0.0, true, -PI * 0.5 + 0.24, root)
		var menu: Dictionary = st.menu
		var sign_tex := Signs.get_stall_sign(str(menu.key), str(menu.pt), menu.color)
		var sign_q := _add_textured_quad(base + basis * Vector3(0.0, h - 0.34, d * 0.5 + 0.35), Vector2(w + 0.18, 0.88), yaw, sign_tex, SEEN, 0.30, true, 0.0, root)
		var l1 := _make_lantern_node(base + basis * Vector3(-2.15, h - 0.64, d * 0.5 + 0.12), 0.20, 0.26, false, SEEN, root)
		var l2 := _make_lantern_node(base + basis * Vector3(2.15, h - 0.64, d * 0.5 + 0.12), 0.20, 0.26, false, SEEN, root)
		var bulb := _make_lantern_node(base + basis * Vector3(0.0, h - 0.42, 0.0), 0.16, 0.16, true, SEEN, root)

		var ent: BreakableProps.Entry = breakable.register(base, 2.15, 3.2, 140.0, true, BreakableProps.Style.STALL, 1.0) if breakable else null
		if ent:
			for n: Node3D in [root, stall_mesh, roof_q, sign_q, l1, l2, bulb]:
				if n:
					ent.nodes.append(n)
		for p_i in 2:
			var puff := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.26
			sm.height = 0.42
			sm.radial_segments = 6
			sm.rings = 3
			puff.mesh = sm
			puff.material_override = steam_mat
			puff.visibility_range_end = SEEN_DETAIL
			puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var orig := griddle_p + Vector3((float(p_i) - 0.5) * 0.7, 0.22, 0.0)
			puff.position = orig - base
			root.add_child(puff)
			_steam_puffs.append({"node": puff, "origin": orig - base, "phase": float(st.index) * 0.37 + float(p_i) * 0.5})

func build_umbrella_stalls() -> void:
	for u: Dictionary in Layout.umbrella_stalls():
		var pos: Vector2 = u.pos
		var base := foot(pos)
		var dir: Vector2 = u.dir
		var yaw := yaw_of(-dir)
		var basis := Basis(Vector3.UP, yaw)
		var style: String = u.style
		var accent: Color = u.accent

		add_box(base + basis * Vector3(0.0, 0.44, 0.0), Vector3(2.8, 0.88, 1.35), accent.darkened(0.15), basis)
		add_box(base + basis * Vector3(0.0, 0.90, 0.0), Vector3(2.9, 0.08, 1.45), WHITE, basis)
		var u_top := base + Vector3(0.0, 3.05, 0.0)
		add_cyl(base, 0.055, 0.05, 3.05, 6, STEEL_D)
		var r := 2.38
		var segs := 8
		for i in segs:
			var a0 := i * TAU / segs
			var a1 := (i + 1) * TAU / segs
			var p0 := u_top + Vector3(cos(a0) * r, -0.78, sin(a0) * r)
			var p1 := u_top + Vector3(cos(a1) * r, -0.78, sin(a1) * r)
			var col: Color = RAINBOW[i % RAINBOW.size()] if style == "rainbow" else (accent if i % 2 == 0 else WHITE)
			_tri(u_top, p1, p0, col)
			_quad(p0, p1, p1 + Vector3(0, -0.22, 0), p0 + Vector3(0, -0.22, 0), col.darkened(0.12))
		var kind: int = u.kind
		if kind == 0:
			for dx: float in [-0.75, -0.25, 0.25, 0.75]:
				add_crown(base + basis * Vector3(dx, 1.12, 0.1), 0.18, [Color("a61919"), Color("d92924"), Color("ff6b5c")], 1.05, 6, 3)
				add_box(base + basis * Vector3(dx, 1.14, 0.26), Vector3(0.16, 0.12, 0.04), Color("f7e8c4"), basis)
		elif kind == 1:
			for dx: float in [-0.7, 0.0, 0.7]:
				add_crown(base + basis * Vector3(dx, 1.14, 0.05), 0.17, [Color("e6e0d4"), Color("fffaf0"), WHITE], 1.15, 6, 3)
				add_box(base + basis * Vector3(dx, 1.04, 0.20), Vector3(0.14, 0.08, 0.04), Color("d92e26"), basis)
		else:
			var rack_c := base + basis * Vector3(0.0, 1.15, -1.05)
			add_beam(rack_c + basis * Vector3(-1.1, -1.1, 0), rack_c + basis * Vector3(-1.1, 0.9, 0), 0.04, 0.04, 6, WOOD_D)
			add_beam(rack_c + basis * Vector3(1.1, -1.1, 0), rack_c + basis * Vector3(1.1, 0.9, 0), 0.04, 0.04, 6, WOOD_D)
			add_beam(rack_c + basis * Vector3(-1.2, 0.88, 0), rack_c + basis * Vector3(1.2, 0.88, 0), 0.04, 0.04, 6, WOOD_D)
			for k_i in 3:
				var kc: Color = [Color("d94575"), Color("2a5ca8"), Color("e8a62a")][k_i]
				add_box(rack_c + basis * Vector3((k_i - 1) * 0.68, 0.28, 0), Vector3(0.56, 1.1, 0.12), kc, basis)

		var u_node := _commit_prop(matte_mat, SEEN, true)
		if breakable and u_node:
			var ent := breakable.register(base, 1.35, 3.0, 80.0, false, BreakableProps.Style.BLOOM, 1.0, u_node.mesh)
			ent.nodes.append(u_node)

# --- 7. Cerejeiras (Sakura exuberantes), Bordos Verdes e Bancos (DESTRUTÍVEIS!) -

func _sakura_spots() -> Array[Vector2]:
	var c := Layout.PLAZA_CENTER
	var out: Array[Vector2] = []
	for i in 12:
		var ang := i * TAU / 12.0 + 0.18
		var r := 35.5 + (3.5 if i % 2 == 0 else -1.5)
		var p := c + Vector2.from_angle(ang) * r
		if p.distance_to(Layout.pond_center()) < 13.5 or p.distance_to(Layout.pavilion_center()) < 10.0:
			continue
		if Geometry2D.is_point_in_polygon(p, PackedVector2Array(Layout.PLAZA_POLY)):
			out.append(p)
	var pc := Layout.pond_center()
	out.append_array([
		pc + Vector2(-12.5, -5.0), pc + Vector2(12.5, 5.0), pc + Vector2(-9.5, 9.5),
		Layout.pavilion_center() + Vector2(-9.5, -2.5), Layout.pavilion_center() + Vector2(9.5, -1.5),
		Layout.pavilion_center() + Vector2(0.0, -9.5),
	])
	return out

func _sidewalk_sakura_spots() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for p: Vector2 in [Vector2(574.0, 385.0), Vector2(582.0, 448.0), Vector2(636.0, 510.0), Vector2(674.0, 510.0), Vector2(789.0, 588.0), Vector2(797.0, 650.0)]:
		if not Layout.near_torii(p, 1.5):
			out.append(p)
	return out

func _maple_spots() -> Array[Vector2]:
	var c := Layout.PLAZA_CENTER
	var pc := Layout.pond_center()
	var out: Array[Vector2] = []
	for i in 10:
		var ang := i * TAU / 10.0 - 0.12
		var p := c + Vector2.from_angle(ang) * (40.0 + (6.0 if i % 3 == 0 else 0.0))
		if p.distance_to(pc) < 13.0 or p.distance_to(Layout.pavilion_center()) < 9.5:
			continue
		if Geometry2D.is_point_in_polygon(p, PackedVector2Array(Layout.PLAZA_POLY)):
			out.append(p)
	return out

func build_plaza_flora() -> void:
	var s_spots := _sakura_spots()
	for i in s_spots.size():
		_build_sakura_tree_breakable(s_spots[i], 0.96 + luck.randf_range(-0.08, 0.22), i % 2 == 0)
	for p: Vector2 in _maple_spots():
		_build_maple_tree_breakable(p, 0.95 + luck.randf_range(-0.08, 0.20))

	# Bancos de madeira com pés vermelhos ao redor do anel central (DESTRUTÍVEIS!)
	var c := Layout.PLAZA_CENTER
	for i in 8:
		var ang: float = Layout.PLAZA_WAY_ANGLES[i]
		var dir := Vector2.from_angle(ang)
		var p := c + dir * 15.2 + Vector2(-dir.y, dir.x) * 3.4
		var b_pos := foot(p)
		var basis := Basis(Vector3.UP, yaw_of(-dir))
		add_box(b_pos + Vector3(0, 0.48, 0), Vector3(1.9, 0.10, 0.52), WOOD, basis)
		add_box(b_pos + basis * Vector3(0, 0.78, -0.22), Vector3(1.9, 0.34, 0.08), WOOD, basis)
		for sx: float in [-0.75, 0.75]:
			add_box(b_pos + basis * Vector3(sx, 0.24, 0), Vector3(0.12, 0.48, 0.48), TORII_RED_D, basis)
		var b_node := _commit_prop(matte_mat, SEEN, true)
		if breakable and b_node:
			var ent := breakable.register(b_pos, 0.75, 1.0, 55.0, false, BreakableProps.Style.BUSH, 1.0, b_node.mesh)
			ent.nodes.append(b_node)

func build_sidewalk_sakuras() -> void:
	var spots := _sidewalk_sakura_spots()
	for i in spots.size():
		_build_sakura_tree_breakable(spots[i], 0.86, i % 2 == 1)

func _build_sakura_tree_breakable(pos: Vector2, sc: float, deep: bool) -> void:
	var base := foot(pos)
	var pal := SAKURA_DEEP if deep else SAKURA
	# Tronco curvado escuro com galhos orgânicos em Y
	var mid := base + Vector3(luck.randf_range(-0.3, 0.3), 2.35 * sc, luck.randf_range(-0.3, 0.3))
	add_beam(base + Vector3.DOWN * 0.25, mid, 0.36 * sc, 0.22 * sc, 8, BARK)
	var b1 := mid + Vector3(1.35 * sc, 1.35 * sc, 0.30 * sc)
	var b2 := mid + Vector3(-1.25 * sc, 1.25 * sc, -0.45 * sc)
	var b3 := mid + Vector3(0.25 * sc, 1.50 * sc, 1.15 * sc)
	var b4 := mid + Vector3(-0.35 * sc, 1.30 * sc, -1.20 * sc)
	for br: Vector3 in [b1, b2, b3, b4]:
		add_beam(mid, br, 0.16 * sc, 0.08 * sc, 6, BARK)

	# Copa exuberante em 9 nuvens sobrepostas de flores de cerejeira
	var puffs := [
		[mid + Vector3(0.0, 2.35 * sc, 0.0), 1.95 * sc],
		[b1 + Vector3(0.3 * sc, 0.55 * sc, 0.1 * sc), 1.55 * sc],
		[b2 + Vector3(-0.3 * sc, 0.5 * sc, -0.1 * sc), 1.50 * sc],
		[b3 + Vector3(0.1 * sc, 0.55 * sc, 0.3 * sc), 1.45 * sc],
		[b4 + Vector3(-0.1 * sc, 0.5 * sc, -0.3 * sc), 1.42 * sc],
		[mid + Vector3(0.95 * sc, 2.05 * sc, -0.85 * sc), 1.30 * sc],
		[mid + Vector3(-0.90 * sc, 1.95 * sc, 0.90 * sc), 1.32 * sc],
		[mid + Vector3(0.20 * sc, 3.05 * sc, -0.15 * sc), 1.35 * sc],
		[mid + Vector3(-0.55 * sc, 2.70 * sc, 0.45 * sc), 1.18 * sc],
	]
	for pf: Array in puffs:
		add_crown(pf[0], pf[1], pal, 0.68, 9, 4)

	var t_node := _commit_prop(matte_mat, SEEN, true)
	if breakable and t_node:
		var ent := breakable.register(base, 0.46, 6.2 * sc, 210.0, true, BreakableProps.Style.SAKURA_TREE, sc)
		ent.nodes.append(t_node)

	# Pétalas rosadas decorativas no chão ao pé da cerejeira (ficam no chão)
	for k in 8:
		var pa := luck.randf() * TAU
		var pr := luck.randf_range(1.2, 3.8) * sc
		var pp := foot(pos + Vector2.from_angle(pa) * pr) + Vector3.UP * 0.05
		add_box(pp, Vector3(0.42, 0.02, 0.32), pal[1] if k % 2 == 0 else pal[2], Basis(Vector3.UP, luck.randf() * TAU))

func _build_maple_tree_breakable(pos: Vector2, sc: float) -> void:
	var base := foot(pos)
	var top := base + Vector3(0, 2.8 * sc, 0)
	add_beam(base + Vector3.DOWN * 0.25, top, 0.33 * sc, 0.20 * sc, 8, BARK)
	add_crown(top + Vector3(0.0, 1.85 * sc, 0.0), 2.1 * sc, MAPLE, 0.72, 9, 4)
	add_crown(top + Vector3(1.25 * sc, 1.30 * sc, 0.35 * sc), 1.48 * sc, MAPLE, 0.72, 8, 4)
	add_crown(top + Vector3(-1.15 * sc, 1.25 * sc, -0.40 * sc), 1.42 * sc, MAPLE, 0.72, 8, 4)
	add_crown(top + Vector3(0.2 * sc, 2.65 * sc, -0.1 * sc), 1.25 * sc, MAPLE, 0.70, 8, 4)
	var m_node := _commit_prop(matte_mat, SEEN, true)
	if breakable and m_node:
		var ent := breakable.register(base, 0.42, 6.0 * sc, 210.0, true, BreakableProps.Style.GREEN_TREE, sc)
		ent.nodes.append(m_node)

# --- 8. Toldos das Fachadas, Balizadores (DESTRUTÍVEIS!) e Pétalas ------------

func build_shop_awnings() -> void:
	var awning_sakura := Signs.get_striped_awning(Color("b82220"), Color("d13a34"), true)
	var awning_red := Signs.get_striped_awning(Color("c9241e"), Color("e85c3a"), false)
	var colors := [Color("c9241e"), Color("b0202b"), Color("d9761c"), Color("8f2230")]

	for seg: Array in Layout.GALVAO_BUENO:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var half_w: float = seg[2]
		var walk: float = seg[3]
		var length := a.distance_to(b)
		var fwd := (b - a) / length
		var right := Vector2(-fwd.y, fwd.x)
		var d := 10.0
		var idx := 0
		while d < length - 9.0:
			var center := a + fwd * d
			if not Layout.near_junction(center, 2.5):
				for side: float in [-1.0, 1.0]:
					var wall_xz := center + right * side * (half_w + walk - 0.10)
					var inward := -right * side
					var yaw := yaw_of(inward)
					var basis := Basis(Vector3.UP, yaw)
					var pos := foot(wall_xz) + Vector3.UP * 3.12 + basis * Vector3(0, 0, 0.72)
					var slope := basis * Basis(Vector3.RIGHT, 0.34)
					var col: Color = colors[(idx + int(side > 0)) % colors.size()]
					add_box(pos, Vector3(6.8, 0.10, 1.62), col, slope)
					if idx % 3 == 0:
						_add_textured_quad(pos + slope * Vector3(0, 0.06, 0), Vector2(6.8, 1.62), yaw, awning_sakura, SEEN_DETAIL, 0.0, true, -PI * 0.5 + 0.34)
					elif idx % 4 == 1:
						_add_textured_quad(pos + slope * Vector3(0, 0.06, 0), Vector2(6.8, 1.62), yaw, awning_red, SEEN_DETAIL, 0.0, true, -PI * 0.5 + 0.34)
					add_box(pos + basis * Vector3(0, -0.28, 0.76), Vector3(6.8, 0.28, 0.08), col.darkened(0.15), basis)
			d += 8.8
			idx += 1

	for seg_i in 2:
		var seg: Array = Layout.AV_LIBERDADE[seg_i]
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var half_w: float = seg[2]
		var walk: float = seg[3]
		var length := a.distance_to(b)
		var fwd := (b - a) / length
		var right := Vector2(-fwd.y, fwd.x)
		var d := 14.0
		var idx := 0
		while d < length - 12.0:
			var center := a + fwd * d
			if not Layout.near_junction(center, 1.5):
				var wall_xz := center + right * (half_w + walk - 0.12)
				var inward := -right
				var yaw := yaw_of(inward)
				var basis := Basis(Vector3.UP, yaw)
				var pos := foot(wall_xz) + Vector3.UP * 3.55 + basis * Vector3(0, 0, 1.05)
				var slope := basis * Basis(Vector3.RIGHT, 0.36)
				var col: Color = colors[idx % colors.size()]
				add_box(pos, Vector3(8.2, 0.10, 2.15), col, slope)
				if idx % 2 == 0:
					_add_textured_quad(pos + slope * Vector3(0, 0.06, 0), Vector2(8.2, 2.15), yaw, awning_sakura, SEEN_DETAIL, 0.0, true, -PI * 0.5 + 0.36)
				add_box(pos + basis * Vector3(0, -0.36, 1.02), Vector3(8.2, 0.34, 0.08), col.darkened(0.15), basis)
			d += 10.0
			idx += 1

func build_bollards_and_petals() -> void:
	for seg_i in 2:
		var seg: Array = Layout.AV_LIBERDADE[seg_i]
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var half_w: float = seg[2]
		var length := a.distance_to(b)
		var fwd := (b - a) / length
		var right := Vector2(-fwd.y, fwd.x)
		var d := 10.0
		while d < length - 10.0:
			var center := a + fwd * d
			if not Layout.near_junction(center, 1.0):
				for side: float in [-1.0, 1.0]:
					var bp := center + right * side * (half_w + 0.45)
					if not Layout.near_torii(bp, -1.5):
						var b_pos := foot(bp)
						add_cyl(b_pos, 0.095, 0.085, 0.85, 6, STEEL_D)
						add_cyl(b_pos + Vector3(0, 0.72, 0), 0.10, 0.10, 0.06, 6, GOLD)
						var b_node := _commit_prop(lacquer_mat, SEEN_DETAIL, false)
						if breakable and b_node:
							var ent := breakable.register(b_pos, 0.24, 0.9, 24.0, false, BreakableProps.Style.BUSH, 1.0, b_node.mesh)
							ent.nodes.append(b_node)
					var gp := center + right * side * (half_w - 0.55) + fwd * luck.randf_range(-2.0, 2.0)
					add_box(foot(gp) + Vector3.UP * 0.035, Vector3(0.45, 0.02, 0.35), SAKURA[luck.randi() % 3], Basis(Vector3.UP, luck.randf() * TAU))
			d += 9.5
	commit(SEEN_DETAIL, false, matte_mat)

# --- 9. Partículas leves de pétalas de sakura caindo na praça ----------------

func build_sakura_particles() -> void:
	var p := CPUParticles3D.new()
	var pm := QuadMesh.new()
	pm.size = Vector2(0.28, 0.22)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("f7b5ce")
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.material = mat
	p.mesh = pm
	p.amount = 42
	p.lifetime = 8.0
	p.preprocess = 3.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(44.0, 2.0, 44.0)
	p.position = foot(Layout.PLAZA_CENTER) + Vector3(0, 9.5, 0)
	p.direction = Vector3(0.45, -1.0, 0.25)
	p.spread = 28.0
	p.gravity = Vector3(0.15, -0.35, 0.08)
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.4
	p.angular_velocity_min = -45.0
	p.angular_velocity_max = 45.0
	p.visibility_range_end = 150.0
	add_child(p)
