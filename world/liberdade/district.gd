extends Node3D
# Região da Liberdade (São Paulo):
# - 3 grandes Torii vermelhos sobre vias (2 na Av. da Liberdade + 1 na Rua Galvão Bueno)
#   e 1 Torii de pedestres na entrada oeste da Praça da Liberdade
# - Postes Suzuranto vermelhos com travessa em torii e 3 lanternas creme iluminadas
#   ao longo da Av. da Liberdade, Rua Galvão Bueno e entrada da praça
# - Bandeiras Nobori verticais (sakura/ondas Seigaiha e bambu verde) nos postes
# - Feirinha da Liberdade na Praça da Liberdade: 8 barracas gastronômicas com toldos
#   listrados, placas japonesas/PT (Yakisoba, Takoyaki, Ramen, etc.), chapas com vapor
#   animado, e barracas de artesanato com guarda-sóis coloridos (daruma, maneki-neko, kimono)
# - Lago de carpas com ponte arqueada vermelha (Taiko-bashi), carpas animadas e
#   pavilhão japonês (Azumaya) emoldurados por cerejeiras (sakura) e lanternas de pedra tōrō
# - Toldos vermelhos/âmbar/sakura nas fachadas da Rua Galvão Bueno e Av. da Liberdade,
#   balizadores escuros e pétalas de sakura nas sarjetas.
# Zero colisão na pista para manter direção fluida e multiplayer sincronizado.

const Layout = preload("layout.gd")
const Signs = preload("signs.gd")
const Relief = preload("../city_relief.gd")
const BreakableProps = preload("../breakable_props.gd")

const SEEN := 280.0
const SEEN_FAR := 620.0
const SEEN_DETAIL := 180.0

# Paleta vibrante e coerente com as referências visuais da Liberdade
const TORII_RED := Color("d1211b")
const TORII_RED_D := Color("9c1512")
const TORII_CAP := Color("25272d")
const POLE_RED := Color("c7221d")
const LANTERN_CREAM := Color("ffefc2")
const LANTERN_GLOW := Color("ffd478")
const CONC := Color("b4afa6")
const CONC_D := Color("7d7870")
const STEEL_D := Color("23272f")
const WOOD_RED := Color("7a241d")
const WOOD := Color("8d5e3a")
const WOOD_D := Color("593822")
const ROOF_DARK := Color("2c343d")
const ROOF_EDGE := Color("49525e")
const STONE_WARM := Color("cfc3b5")
const STONE_BRICK := Color("9e4938")
const STONE_MOSS := Color("6e746a")
const SAKURA := [Color("b83c6b"), Color("e36b98"), Color("f2a5c3")]
const SAKURA_DEEP := [Color("9e2c59"), Color("cf5282"), Color("ea8eb2")]
const MAPLE := [Color("276321"), Color("42912b"), Color("78bf36")]
const BARK := Color("573828")
const GOLD := Color("e5b33d")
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

var paint: StandardMaterial3D
var glow_mat: StandardMaterial3D
var red_glow_mat: StandardMaterial3D
var water_mat: StandardMaterial3D
var steam_mat: StandardMaterial3D
var breakable: BreakableProps

var _sway_banners: Array[Dictionary] = []
var _steam_puffs: Array[Dictionary] = []
var _koi_fish: Array[Dictionary] = []
var _clock := 0.0

func _init(drawn := true, br: BreakableProps = null) -> void:
	breakable = br
	if not drawn:
		return
	luck.seed = 1908 # ano da chegada do Kasato Maru

	paint = StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.78
	paint.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON

	glow_mat = StandardMaterial3D.new()
	glow_mat.vertex_color_use_as_albedo = true
	glow_mat.vertex_color_is_srgb = true
	glow_mat.roughness = 0.35
	glow_mat.emission_enabled = true
	glow_mat.emission = Color("ffd980")
	glow_mat.emission_energy_multiplier = 1.05

	red_glow_mat = StandardMaterial3D.new()
	red_glow_mat.vertex_color_use_as_albedo = true
	red_glow_mat.vertex_color_is_srgb = true
	red_glow_mat.roughness = 0.42
	red_glow_mat.emission_enabled = true
	red_glow_mat.emission = Color("ff5c38")
	red_glow_mat.emission_energy_multiplier = 0.85

	water_mat = StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.11, 0.54, 0.68, 0.90)
	water_mat.roughness = 0.06
	water_mat.metallic = 0.28
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.emission_enabled = true
	water_mat.emission = Color(0.05, 0.22, 0.28)
	water_mat.emission_energy_multiplier = 0.35

	steam_mat = StandardMaterial3D.new()
	steam_mat.albedo_color = Color(0.98, 0.98, 1.0, 0.22)
	steam_mat.roughness = 1.0
	steam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	steam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# 1. Grandes Torii (alta distância de visão: marcos do bairro)
	build_toriis()
	commit(SEEN_FAR, true, paint)

	# 2. Piso ornamental da Feirinha da Liberdade + anel de tijolinho
	build_plaza_inlay()
	commit(SEEN_FAR, false, paint)

	# 3. Postes Suzuranto (estrutura vermelha + 3 lanternas creme com emissão)
	build_suzurantos()
	commit(SEEN, true, paint)

	# 4. Feirinha da Liberdade (8 barracas gastronômicas + 6 barracas com guarda-sol)
	build_food_stalls()
	build_umbrella_stalls()
	commit(SEEN, true, paint)

	# 5. Lago de carpas, ponte arqueada Taiko-bashi e pavilhão Azumaya
	build_koi_garden()
	build_azumaya()
	commit(SEEN, true, paint)

	# 6. Cerejeiras (Sakura), bordos verdes, lanternas de pedra tōrō e bancos
	build_plaza_flora()
	build_sidewalk_sakuras()
	commit(SEEN, true, paint)

	# 7. Toldos das fachadas, balizadores e pétalas de sakura nas sarjetas
	build_shop_awnings()
	build_bollards_and_petals()
	commit(SEEN_DETAIL, false, paint)

func _process(delta: float) -> void:
	_clock += delta
	# Bandeiras Nobori balançam suavemente ao vento
	for b: Dictionary in _sway_banners:
		var node: MeshInstance3D = b.node
		var base_yaw: float = b.yaw
		var phase: float = b.phase
		node.rotation.y = base_yaw + sin(_clock * 1.45 + phase) * 0.08
		node.rotation.z = sin(_clock * 1.9 + phase * 1.3) * 0.03
	# Vapor animado subindo das chapas de yakisoba / ramen / takoyaki
	for s: Dictionary in _steam_puffs:
		var node: MeshInstance3D = s.node
		var t := fposmod(_clock * 0.48 + float(s.phase), 1.0)
		var origin: Vector3 = s.origin
		node.position = origin + Vector3(sin(_clock * 2.1 + float(s.phase) * 6.0) * 0.14 * t, t * 1.45, cos(_clock * 1.7 + float(s.phase) * 4.0) * 0.10 * t)
		var sc := lerpf(0.24, 0.58, t) * (1.0 - maxf(0.0, t - 0.68) * 2.4)
		node.scale = Vector3.ONE * maxf(0.01, sc)
	# Carpas coloridas deslizando suavemente no lago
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

# --- Helpers de geometria -----------------------------------------------------

static func foot(p: Vector2) -> Vector3:
	return Vector3(p.x, Relief.terrain(p.x, p.y), p.y)

static func yaw_of(dir: Vector2) -> float:
	return atan2(dir.x, dir.y)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.length_squared() < 1e-8:
		return
	for p in [a, b, c, a, c, d]:
		points.append(p)
		normals.append(n)
		inks.append(color)

func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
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

func add_crown(center: Vector3, r: float, palette: Array, flat := 0.78, segs := 8) -> void:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0 * flat
	m.radial_segments = segs
	m.rings = 4
	var arr := m.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for i in range(0, idxs.size(), 3):
		var avg_y := (verts[idxs[i]].y + verts[idxs[i + 1]].y + verts[idxs[i + 2]].y) / 3.0
		var col: Color = palette[0] if avg_y < -r * 0.14 else (palette[2] if avg_y > r * 0.24 else palette[1])
		for k in 3:
			var idx := idxs[i + k]
			points.append(center + verts[idx])
			normals.append(norms[idx])
			inks.append(col)

func commit(seen: float, shadows: bool, mat: Material) -> void:
	if points.is_empty():
		return
	# Divide em blocos espaciais de ~80 m centrados no centroide para que
	# visibility_range_end meça a distância real até a câmera!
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
		var mesh := st.commit()
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.position = center
		node.material_override = mat
		node.visibility_range_end = seen
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	points.clear()
	normals.clear()
	inks.clear()

func _add_textured_quad(pos: Vector3, size: Vector2, yaw: float, tex: Texture2D, seen := SEEN, emissive := 0.22, two_sided := true, pitch := 0.0) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.55
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED if two_sided else BaseMaterial3D.CULL_BACK
	if emissive > 0.0:
		mat.emission_enabled = true
		mat.emission_texture = tex
		mat.emission_energy_multiplier = emissive
	var n := MeshInstance3D.new()
	n.mesh = q
	n.material_override = mat
	n.position = pos
	n.rotation = Vector3(pitch, yaw, 0.0)
	n.visibility_range_end = seen
	add_child(n)
	return n

# --- 1. Grandes Torii Vermelhos -----------------------------------------------

func build_toriis() -> void:
	var plaque_tex := Signs.get_torii_plaque()
	for t: Dictionary in Layout.toriis():
		_build_one_torii(t.pos, t.dir, float(t.half_span), float(t.beam_h), float(t.scale), plaque_tex)

func _build_one_torii(pos_xz: Vector2, dir: Vector2, half_span: float, beam_h: float, sc: float, plaque_tex: Texture2D) -> void:
	var side := Vector2(-dir.y, dir.x).normalized()
	var y_mid := Relief.terrain(pos_xz.x, pos_xz.y)
	# Nivelar pelo ponto mais alto dos dois pilares para garantir folga vertical generosa
	var p_left := pos_xz - side * half_span
	var p_right := pos_xz + side * half_span
	var y_left := Relief.terrain(p_left.x, p_left.y)
	var y_right := Relief.terrain(p_right.x, p_right.y)
	var y_base := maxf(y_mid, maxf(y_left, y_right))
	var yaw := yaw_of(dir)
	var basis := Basis(Vector3.UP, yaw)
	var origin := Vector3(pos_xz.x, y_base, pos_xz.y)

	var tilt := 0.34 * sc # inclinação clássica para dentro no topo
	var r_bot := 0.68 * sc
	var r_top := 0.50 * sc
	var top_h := beam_h + 1.85 * sc

	for s: float in [-1.0, 1.0]:
		var bot_xy := pos_xz + side * s * half_span
		var ground_y := Relief.terrain(bot_xy.x, bot_xy.y)
		# Base chanfrada de concreto afundada 0.8 m para acompanhar qualquer declive
		var ped_bot := Vector3(bot_xy.x, ground_y - 0.8, bot_xy.y)
		var ped_h := (y_base - ground_y) + 1.85 * sc
		add_cyl(ped_bot, 1.05 * sc, 0.82 * sc, ped_h, 12, CONC, Basis.IDENTITY, true, false)
		add_cyl(ped_bot + Vector3(0, ped_h - 0.14 * sc, 0), 0.86 * sc, 0.78 * sc, 0.22 * sc, 12, CONC_D, Basis.IDENTITY, true, false)
		# Colar metálico vermelho aparafusado (como na referência #2!)
		var collar_y := y_base + 1.08 * sc
		add_cyl(Vector3(bot_xy.x, collar_y, bot_xy.y), 0.76 * sc, 0.74 * sc, 0.26 * sc, 12, TORII_RED_D)
		for b_i in 8:
			var ba := b_i * TAU / 8.0
			var bolt_pos := Vector3(bot_xy.x + cos(ba) * 0.76 * sc, collar_y + 0.13 * sc, bot_xy.y + sin(ba) * 0.76 * sc)
			add_cyl(bolt_pos, 0.045 * sc, 0.045 * sc, 0.08 * sc, 6, CONC)

		# Pilar cilíndrico levemente inclinado para dentro
		var p0 := origin + basis * Vector3(s * half_span, 0.9 * sc, 0.0)
		var p1 := origin + basis * Vector3(s * (half_span - tilt), top_h, 0.0)
		add_beam(p0, p1, r_bot, r_top, 12, TORII_RED)

		# Daiwa (anel preto no topo do pilar)
		add_cyl(p1 - Vector3(0, 0.14 * sc, 0), r_top * 1.18, r_top * 1.18, 0.28 * sc, 12, TORII_CAP)

	# Viga inferior Nuki (transpassa os pilares com cunhas pretas Kusabi)
	var nuki_w := half_span * 2.0 + 3.4 * sc
	add_box(origin + basis * Vector3(0.0, beam_h, 0.0), Vector3(nuki_w, 0.72 * sc, 0.62 * sc), TORII_RED, basis)
	for s: float in [-1.0, 1.0]:
		add_box(origin + basis * Vector3(s * (nuki_w * 0.5 - 0.12 * sc), beam_h, 0.0), Vector3(0.24 * sc, 0.86 * sc, 0.68 * sc), TORII_CAP, basis)
		# Cunha negra no encontro com cada pilar
		add_box(origin + basis * Vector3(s * (half_span - tilt * 0.8), beam_h, 0.0), Vector3(1.18 * sc, 0.90 * sc, 0.66 * sc), TORII_CAP, basis)

	# Pilar central curto Gakuzuka (entre Nuki e Kasagi)
	var mid_h := top_h - beam_h + 0.15 * sc
	add_box(origin + basis * Vector3(0.0, beam_h + mid_h * 0.5, 0.0), Vector3(0.86 * sc, mid_h, 0.56 * sc), TORII_RED, basis)

	# Viga superior Kasagi / Shimaki com curvatura sutil para cima nas pontas!
	var wing := half_span + 2.85 * sc
	var segs := 12
	var curve_lift := 1.05 * sc
	for i in segs:
		var t0 := lerpf(-1.0, 1.0, float(i) / segs)
		var t1 := lerpf(-1.0, 1.0, float(i + 1) / segs)
		var x0 := t0 * wing
		var x1 := t1 * wing
		var lift0 := curve_lift * (t0 * t0 * t0 * t0 * 0.65 + t0 * t0 * 0.35)
		var lift1 := curve_lift * (t1 * t1 * t1 * t1 * 0.65 + t1 * t1 * 0.35)
		var h_red := 0.78 * sc
		var h_cap := 0.34 * sc
		var z_red := 0.62 * sc
		var z_cap := 0.82 * sc

		# Shimaki (faixa vermelha curva)
		_add_arch_seg(origin, basis, x0, x1, top_h + lift0, top_h + lift1, h_red, z_red, TORII_RED)
		# Friso escuro intermediário + capa Kasagi preta curva no topo
		_add_arch_seg(origin, basis, x0, x1, top_h + lift0 + h_red, top_h + lift1 + h_red, h_cap, z_cap, TORII_CAP)

	# Placa dourada "LIBERDADE" em ambos os lados do Gakuzuka
	var plaque_w := 3.9 * sc
	var plaque_h := 1.02 * sc
	var py := beam_h + mid_h * 0.52
	add_box(origin + basis * Vector3(0.0, py, 0.0), Vector3(plaque_w + 0.16 * sc, plaque_h + 0.16 * sc, 0.84 * sc), TORII_CAP, basis)
	var p_front := origin + basis * Vector3(0.0, py, 0.44 * sc)
	var p_back := origin + basis * Vector3(0.0, py, -0.44 * sc)
	_add_textured_quad(p_front, Vector2(plaque_w, plaque_h), yaw, plaque_tex, SEEN_FAR, 0.28, false)
	_add_textured_quad(p_back, Vector2(plaque_w, plaque_h), yaw + PI, plaque_tex, SEEN_FAR, 0.28, false)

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

# --- 2. Piso ornamental da Feirinha da Liberdade ------------------------------

func build_plaza_inlay() -> void:
	var c := Layout.PLAZA_CENTER
	var segs := 32
	# Anel externo de tijolinho vermelho-terracota marcando a Feirinha (elevado acima do shader base)
	for i in segs:
		var a0 := i * TAU / segs
		var a1 := (i + 1) * TAU / segs
		_flat_ring_seg(c, 15.0, 16.5, a0, a1, 0.14, STONE_BRICK if i % 2 == 0 else STONE_BRICK.lightened(0.1))
		_flat_ring_seg(c, 12.6, 15.0, a0, a1, 0.135, STONE_WARM if i % 2 == 0 else STONE_WARM.darkened(0.06))
		_flat_ring_seg(c, 11.8, 12.6, a0, a1, 0.145, TORII_RED_D)
		_flat_ring_seg(c, 6.4, 11.8, a0, a1, 0.13, STONE_WARM.lightened(0.04) if i % 2 == 0 else STONE_WARM.darkened(0.04))
		# Medalhão central estilizado (sol nascente / pétalas de sakura geométricas)
		var petal_col := Color("de88a4") if i % 4 == 0 else STONE_WARM.lightened(0.06)
		_flat_ring_seg(c, 2.6, 6.4, a0, a1, 0.14, petal_col)
		_flat_ring_seg(c, 0.0, 2.6, a0, a1, 0.15, STONE_BRICK)

	# Faixa de tijolinho no corredor de entrada oeste (do Torii da Praça até o centro)
	var ed := Vector2.from_angle(Layout.PLAZA_WAY_ANGLES[7])
	var es := Vector2(-ed.y, ed.x)
	for k in 14:
		var d0 := lerpf(16.6, 48.0, float(k) / 14.0)
		var d1 := lerpf(16.6, 48.0, float(k + 1) / 14.0)
		for side: float in [-1.0, 1.0]:
			var p0 := c + ed * d0 + es * side * 2.85
			var p1 := c + ed * d1 + es * side * 2.85
			var p2 := c + ed * d1 + es * side * 3.45
			var p3 := c + ed * d0 + es * side * 3.45
			_quad(foot(p0) + Vector3.UP * 0.14, foot(p1) + Vector3.UP * 0.14, foot(p2) + Vector3.UP * 0.14, foot(p3) + Vector3.UP * 0.14, STONE_BRICK)

	# Arcos de lanternas festivas cruzando o centro da Feirinha (alto para passagem livre!)
	var red_posts := [Vector2(-7.5, -7.5), Vector2(7.5, -7.5), Vector2(7.5, 7.5), Vector2(-7.5, 7.5)]
	var post_tops: Array[Vector3] = []
	for rp: Vector2 in red_posts:
		var pb := foot(c + rp)
		add_cyl(pb, 0.24, 0.19, 0.65, 8, CONC_D)
		add_cyl(pb + Vector3(0, 0.65, 0), 0.15, 0.12, 4.9, 8, TORII_RED)
		post_tops.append(pb + Vector3(0, 5.45, 0))
	for i in 4:
		var a: Vector3 = post_tops[i]
		var b: Vector3 = post_tops[(i + 1) % 4]
		add_beam(a, b, 0.04, 0.04, 6, STEEL_D)
		for k in 5:
			var t := lerpf(0.15, 0.85, float(k) / 4.0)
			var lp := a.lerp(b, t) + Vector3(0, -0.26 - 0.35 * (1.0 - absf(t * 2.0 - 1.0)), 0)
			add_crown(lp, 0.22, [TORII_RED_D, TORII_RED, Color("ff7854")] if k % 2 == 0 else [LANTERN_GLOW, LANTERN_CREAM, WHITE], 1.15, 6)
	# Cruzamento diagonal com lanterna central festiva
	add_beam(post_tops[0], post_tops[2], 0.04, 0.04, 6, STEEL_D)
	add_beam(post_tops[1], post_tops[3], 0.04, 0.04, 6, STEEL_D)
	var mid_top := (post_tops[0] + post_tops[2]) * 0.5 + Vector3(0, -0.55, 0)
	add_cyl(mid_top + Vector3(0, -0.75, 0), 0.72, 0.72, 1.15, 10, TORII_RED)
	add_cyl(mid_top + Vector3(0, 0.38, 0), 0.78, 0.68, 0.18, 10, TORII_CAP)
	add_cyl(mid_top + Vector3(0, -0.92, 0), 0.68, 0.78, 0.18, 10, TORII_CAP)

func _flat_ring_seg(c: Vector2, r0: float, r1: float, a0: float, a1: float, lift: float, col: Color) -> void:
	var p0 := c + Vector2.from_angle(a0) * r0
	var p1 := c + Vector2.from_angle(a1) * r0
	var p2 := c + Vector2.from_angle(a1) * r1
	var p3 := c + Vector2.from_angle(a0) * r1
	if r0 <= 0.01:
		_tri(foot(c) + Vector3.UP * lift, foot(p3) + Vector3.UP * lift, foot(p2) + Vector3.UP * lift, col)
	else:
		_quad(foot(p0) + Vector3.UP * lift, foot(p3) + Vector3.UP * lift, foot(p2) + Vector3.UP * lift, foot(p1) + Vector3.UP * lift, col)

# --- 3. Postes Suzuranto (3 lanternas creme) + Nobori -------------------------

func build_suzurantos() -> void:
	var glow_pts := PackedVector3Array()
	var glow_nrms := PackedVector3Array()
	var glow_cols := PackedColorArray()

	var tex_sakura := Signs.get_nobori(0)
	var tex_bamboo := Signs.get_nobori(1)

	for s: Dictionary in Layout.suzurantos():
		var pos: Vector2 = s.pos
		var inward: Vector2 = s.inward.normalized()
		var sc: float = s.scale
		var yaw := yaw_of(inward)
		var basis := Basis(Vector3.UP, yaw)
		var base := foot(pos) + Vector3.DOWN * 0.25

		# Base robusta cinza/vermelha
		add_cyl(base, 0.24 * sc, 0.16 * sc, 0.95 * sc, 8, CONC_D)
		add_cyl(base + Vector3(0, 0.95 * sc, 0), 0.13 * sc, 0.105 * sc, 3.65 * sc, 8, POLE_RED)

		# Curva elegante em arco para o interior da calçada/rua
		var neck_a := base + Vector3(0, 4.55 * sc, 0)
		var neck_b := base + basis * Vector3(0, 5.28 * sc, 0.52 * sc)
		var neck_c := base + basis * Vector3(0, 5.58 * sc, 1.38 * sc)
		add_beam(neck_a, neck_b, 0.105 * sc, 0.095 * sc, 8, POLE_RED)
		add_beam(neck_b, neck_c, 0.095 * sc, 0.085 * sc, 8, POLE_RED)

		# Travessa curva estilo mini-torii no topo (larga para separar bem as 3 lanternas!)
		var bar_c := neck_c
		var bar_segs := 5
		var bar_half := 1.38 * sc
		for i in bar_segs:
			var t0 := lerpf(-1.0, 1.0, float(i) / bar_segs)
			var t1 := lerpf(-1.0, 1.0, float(i + 1) / bar_segs)
			var y0 := 0.18 * sc * (t0 * t0)
			var y1 := 0.18 * sc * (t1 * t1)
			_add_arch_seg(bar_c, basis, t0 * bar_half, t1 * bar_half, y0 - 0.13 * sc, y1 - 0.13 * sc, 0.28 * sc, 0.10 * sc, POLE_RED)

		# 3 lanternas creme em formato de sino (suzuranto) penduradas com folga visível!
		for lx: float in [-0.90 * sc, 0.0, 0.90 * sc]:
			var l_top := bar_c + basis * Vector3(lx, -0.10 * sc, 0.0)
			add_cyl(l_top - Vector3(0, 0.12 * sc, 0), 0.03 * sc, 0.03 * sc, 0.16 * sc, 6, STEEL_D)
			# Tampa superior vermelha
			add_cyl(l_top - Vector3(0, 0.19 * sc, 0), 0.17 * sc, 0.11 * sc, 0.09 * sc, 8, TORII_RED)
			# Tampa inferior vermelha
			add_cyl(l_top - Vector3(0, 0.64 * sc, 0), 0.11 * sc, 0.15 * sc, 0.08 * sc, 8, TORII_RED)
			# Globo emissivo creme-âmbar separado para brilhar de dia e à noite
			var g_center := l_top - Vector3(0, 0.39 * sc, 0)
			_append_lantern_globe(glow_pts, glow_nrms, glow_cols, g_center, 0.20 * sc, 0.21 * sc, LANTERN_CREAM)

		# Bandeira vertical Nobori (sakura/ondas ou bambu) presa no poste
		var banner_kind: int = s.banner
		if banner_kind >= 0:
			var b_pos := base + basis * Vector3(0.0, 3.05 * sc, -0.44 * sc)
			var arm_p0 := base + Vector3(0, 4.18 * sc, 0)
			var arm_p1 := base + basis * Vector3(0, 4.18 * sc, -0.82 * sc)
			add_beam(arm_p0, arm_p1, 0.03 * sc, 0.025 * sc, 6, STEEL_D)
			var tex: Texture2D = tex_sakura if banner_kind == 0 else tex_bamboo
			var b_yaw := yaw + PI * 0.5
			var node := _add_textured_quad(b_pos, Vector2(0.72 * sc, 2.10 * sc), b_yaw, tex, SEEN_DETAIL, 0.10, true)
			_sway_banners.append({"node": node, "yaw": b_yaw, "phase": float(s.index) * 0.87})

	# Envia os globos emissivos em blocos de 80 m
	var buckets := {}
	for i in range(0, glow_pts.size(), 3):
		var cx := (glow_pts[i].x + glow_pts[i + 1].x + glow_pts[i + 2].x) / 3.0
		var cz := (glow_pts[i].z + glow_pts[i + 1].z + glow_pts[i + 2].z) / 3.0
		var key := Vector2i(floori(cx / 80.0), floori(cz / 80.0))
		if not buckets.has(key):
			buckets[key] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
		var b: Array = buckets[key]
		for k in 3:
			b[0].append(glow_pts[i + k])
			b[1].append(glow_nrms[i + k])
			b[2].append(glow_cols[i + k])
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
		node.material_override = glow_mat
		node.visibility_range_end = SEEN
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)

func _append_lantern_globe(pts: PackedVector3Array, nms: PackedVector3Array, cls: PackedColorArray, center: Vector3, r: float, hh: float, col: Color) -> void:
	var m := SphereMesh.new()
	m.radius = r
	m.height = hh * 2.15
	m.radial_segments = 8
	m.rings = 4
	var arr := m.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for idx: int in idxs:
		pts.append(center + verts[idx])
		nms.append(norms[idx])
		cls.append(col)

# --- 4. Feirinha da Liberdade: Barracas Gastronômicas e Guarda-sóis -----------

func build_food_stalls() -> void:
	var awning_tex := Signs.get_striped_awning(Color("d62b22"), Color("f7f3eb"))
	var red_lantern_pts := PackedVector3Array()
	var red_lantern_nrms := PackedVector3Array()
	var red_lantern_cls := PackedColorArray()

	for st: Dictionary in Layout.food_stalls():
		var pos: Vector2 = st.pos
		var yaw: float = st.yaw
		var basis := Basis(Vector3.UP, yaw)
		var base := foot(pos)
		var w := 5.2
		var d := 3.1
		var h := 2.95

		# Tablado baixo escuro + balcão frontal em madeira vermelha
		add_box(base + basis * Vector3(0.0, 0.08, 0.0), Vector3(w + 0.3, 0.16, d + 0.3), WOOD_D, basis)
		add_box(base + basis * Vector3(0.0, 0.56, d * 0.5 - 0.38), Vector3(w - 0.16, 0.96, 0.72), WOOD_RED, basis)
		add_box(base + basis * Vector3(0.0, 1.07, d * 0.5 - 0.36), Vector3(w, 0.08, 0.86), Color("c49b6c"), basis)
		# Parede traseira creme/madeira
		add_box(base + basis * Vector3(0.0, 1.45, -d * 0.5 + 0.09), Vector3(w - 0.1, 2.7, 0.14), Color("e6d6bc"), basis)
		add_box(base + basis * Vector3(0.0, 0.65, -d * 0.5 + 0.18), Vector3(w - 0.2, 1.1, 0.14), WOOD_D, basis)

		# 4 postes de suporte metálicos/madeira
		for sx: float in [-w * 0.48, w * 0.48]:
			for sz: float in [-d * 0.46, d * 0.46]:
				add_box(base + basis * Vector3(sx, h * 0.5, sz), Vector3(0.14, h, 0.14), WOOD_D, basis)

		# Telhado inclinado listrado vermelho e branco (como referência #4!)
		var roof_c := base + basis * Vector3(0.0, h + 0.28, 0.12)
		var roof_turn := basis * Basis(Vector3.RIGHT, 0.24)
		add_box(roof_c, Vector3(w + 0.4, 0.12, d + 1.05), TORII_RED, roof_turn)
		_add_textured_quad(roof_c + roof_turn * Vector3(0.0, 0.075, 0.0), Vector2(w + 0.42, d + 1.08), yaw, awning_tex, SEEN, 0.0, true, -PI * 0.5 + 0.24)

		# Faixa azul nítida com ideogramas japoneses + nome em português
		var menu: Dictionary = st.menu
		var sign_tex := Signs.get_stall_sign(str(menu.key), str(menu.pt), menu.color)
		var sign_pos := base + basis * Vector3(0.0, h - 0.34, d * 0.5 + 0.34)
		_add_textured_quad(sign_pos, Vector2(w + 0.16, 0.86), yaw, sign_tex, SEEN, 0.26, true)

		# Chapa escura (teppan) com yakisoba dourado e detalhes no balcão!
		var griddle_p := base + basis * Vector3(-0.3, 1.14, d * 0.5 - 0.36)
		add_box(griddle_p, Vector3(2.2, 0.10, 0.62), Color("1e2228"), basis)
		add_box(griddle_p + Vector3(0, 0.06, 0), Vector3(1.85, 0.07, 0.44), Color("cf8d2d"), basis) # macarrão
		add_box(griddle_p + basis * Vector3(0.55, 0.08, 0.05), Vector3(0.45, 0.05, 0.24), Color("d9382e"), basis) # gengibre/cenoura
		add_box(griddle_p + basis * Vector3(-0.48, 0.08, -0.05), Vector3(0.42, 0.05, 0.22), Color("4f9938"), basis) # vegetais

		# Condimentos, tigelas e banquinhos na frente
		for cx: float in [1.45, 1.72, 2.0]:
			var bcol := Color("d62e24") if cx < 1.6 else (Color("f0c229") if cx < 1.85 else Color("f2efe6"))
			add_cyl(base + basis * Vector3(cx, 1.11, d * 0.5 - 0.34), 0.06, 0.05, 0.22, 6, bcol)
		for stool_x: float in [-1.5, 0.0, 1.5]:
			add_cyl(base + basis * Vector3(stool_x, 0.0, d * 0.5 + 0.55), 0.18, 0.18, 0.48, 7, WOOD_RED)
			add_cyl(base + basis * Vector3(stool_x, 0.48, d * 0.5 + 0.55), 0.22, 0.22, 0.06, 7, Color("c49b6c"))

		# Lanternas chochin vermelhas penduradas sob o beiral
		for lx: float in [-2.1, 2.1]:
			var lp := base + basis * Vector3(lx, h - 0.62, d * 0.5 + 0.12)
			_append_lantern_globe(red_lantern_pts, red_lantern_nrms, red_lantern_cls, lp, 0.18, 0.25, Color("f04630"))

		# Vapor animado subindo da chapa quente (2 puffs suaves por barraca)
		for p_i in 2:
			var puff := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.28
			sm.height = 0.44
			sm.radial_segments = 6
			sm.rings = 3
			puff.mesh = sm
			puff.material_override = steam_mat
			puff.visibility_range_end = SEEN_DETAIL
			puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var orig := griddle_p + Vector3((float(p_i) - 0.5) * 0.7, 0.22, 0.0)
			puff.position = orig
			add_child(puff)
			_steam_puffs.append({"node": puff, "origin": orig, "phase": float(st.index) * 0.37 + float(p_i) * 0.5})

	# Lanternas chochin vermelhas das barracas em uma malha única emissiva
	if not red_lantern_pts.is_empty():
		var st_m := SurfaceTool.new()
		st_m.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_pos := Vector3.ZERO
		for p in red_lantern_pts:
			c_pos += p
		c_pos /= float(red_lantern_pts.size())
		for i in red_lantern_pts.size():
			st_m.set_color(red_lantern_cls[i])
			st_m.set_normal(red_lantern_nrms[i])
			st_m.add_vertex(red_lantern_pts[i] - c_pos)
		var n_l := MeshInstance3D.new()
		n_l.mesh = st_m.commit()
		n_l.position = c_pos
		n_l.material_override = red_glow_mat
		n_l.visibility_range_end = SEEN
		n_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n_l)

func build_umbrella_stalls() -> void:
	for u: Dictionary in Layout.umbrella_stalls():
		var pos: Vector2 = u.pos
		var base := foot(pos)
		var dir: Vector2 = u.dir
		var yaw := yaw_of(-dir)
		var basis := Basis(Vector3.UP, yaw)
		var style: String = u.style
		var accent: Color = u.accent

		# Mesa expositora com toalha colorida
		add_box(base + basis * Vector3(0.0, 0.44, 0.0), Vector3(2.8, 0.88, 1.35), accent.darkened(0.15), basis)
		add_box(base + basis * Vector3(0.0, 0.90, 0.0), Vector3(2.9, 0.08, 1.45), WHITE, basis)

		# Mastro e grande guarda-sol octogonal colorido (arco-íris ou vibrante!)
		var u_top := base + Vector3(0.0, 3.05, 0.0)
		add_cyl(base, 0.055, 0.05, 3.05, 6, STEEL_D)
		var r := 2.35
		var segs := 8
		for i in segs:
			var a0 := i * TAU / segs
			var a1 := (i + 1) * TAU / segs
			var p0 := u_top + Vector3(cos(a0) * r, -0.78, sin(a0) * r)
			var p1 := u_top + Vector3(cos(a1) * r, -0.78, sin(a1) * r)
			var col: Color = RAINBOW[i % RAINBOW.size()] if style == "rainbow" else (accent if i % 2 == 0 else WHITE)
			_tri(u_top, p1, p0, col)
			# Babadinho lateral do guarda-sol
			_quad(p0, p1, p1 + Vector3(0, -0.22, 0), p0 + Vector3(0, -0.22, 0), col.darkened(0.12))

		# Artesanato sobre a mesa: darumas, maneki-neko ou suporte de kimonos
		var kind: int = u.kind
		if kind == 0:
			for dx: float in [-0.75, -0.25, 0.25, 0.75]:
				add_crown(base + basis * Vector3(dx, 1.12, 0.1), 0.18, [Color("a61919"), Color("d92924"), Color("ff6b5c")], 1.05, 6)
				add_box(base + basis * Vector3(dx, 1.14, 0.26), Vector3(0.16, 0.12, 0.04), Color("f7e8c4"), basis)
		elif kind == 1:
			for dx: float in [-0.7, 0.0, 0.7]:
				add_crown(base + basis * Vector3(dx, 1.14, 0.05), 0.17, [Color("e6e0d4"), Color("fffaf0"), Color("ffffff")], 1.15, 6)
				add_box(base + basis * Vector3(dx, 1.04, 0.20), Vector3(0.14, 0.08, 0.04), Color("d92e26"), basis)
		else:
			# Arara lateral de kimonos floridos!
			var rack_c := base + basis * Vector3(0.0, 1.15, -1.05)
			add_beam(rack_c + basis * Vector3(-1.1, -1.1, 0), rack_c + basis * Vector3(-1.1, 0.9, 0), 0.04, 0.04, 6, WOOD_D)
			add_beam(rack_c + basis * Vector3(1.1, -1.1, 0), rack_c + basis * Vector3(1.1, 0.9, 0), 0.04, 0.04, 6, WOOD_D)
			add_beam(rack_c + basis * Vector3(-1.2, 0.88, 0), rack_c + basis * Vector3(1.2, 0.88, 0), 0.04, 0.04, 6, WOOD_D)
			for k_i in 3:
				var kc: Color = [Color("d94575"), Color("2a5ca8"), Color("e8a62a")][k_i]
				add_box(rack_c + basis * Vector3((k_i - 1) * 0.68, 0.28, 0), Vector3(0.56, 1.1, 0.12), kc, basis)

# --- 5. Lago de Carpas, Ponte Vermelha (Taiko-bashi) e Pavilhão Azumaya -------

func build_koi_garden() -> void:
	var pc := Layout.pond_center()
	var ang := Layout.pond_angle()
	var basis := Basis(Vector3.UP, ang)
	var rx := 9.2
	var rz := 5.6
	# Calcula a altura máxima da borda no terreno inclinado para a água NUNCA sumir na grama!
	var rim_max_y := Relief.terrain(pc.x, pc.y)
	var segs := 20
	for i in segs:
		var a := i * TAU / segs
		var wp := Vector2(pc.x, pc.y) + Vector2((basis * Vector3(cos(a) * rx, 0, sin(a) * rz)).x, (basis * Vector3(cos(a) * rx, 0, sin(a) * rz)).z)
		rim_max_y = maxf(rim_max_y, Relief.terrain(wp.x, wp.y))
	var base := Vector3(pc.x, rim_max_y + 0.16, pc.y)

	# Talude de pedra natural e fundo escuro sob a água
	for i in segs:
		var a0 := i * TAU / segs
		var a1 := (i + 1) * TAU / segs
		var p0 := base + basis * Vector3(cos(a0) * rx, 0.06, sin(a0) * rz)
		var p1 := base + basis * Vector3(cos(a1) * rx, 0.06, sin(a1) * rz)
		_tri(base + Vector3.UP * 0.06, p1, p0, Color("143d4a"))
		# Borda de pedras naturais apoiadas até o solo real
		var rm := 0.95 + 0.32 * sin(float(i) * 2.7)
		var sp_off := basis * Vector3(cos(a0) * (rx + 0.35), 0.0, sin(a0) * (rz + 0.35))
		var stone_world := base + sp_off
		var g_y := Relief.terrain(stone_world.x, stone_world.z)
		add_cyl(Vector3(stone_world.x, g_y - 0.3, stone_world.z), rm * 1.15, rm * 0.95, (base.y - g_y) + 0.62, 6, STONE_MOSS)
		add_crown(stone_world + Vector3(0, 0.28, 0), rm * 0.92, [STONE_MOSS, CONC_D, CONC], 0.56, 6)

	# Superfície d'água azul-turquesa vibrante acima do talude
	var water_y := 0.34
	var wst := SurfaceTool.new()
	wst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wc := Vector3(0, water_y, 0)
	for i in segs:
		var a0 := i * TAU / segs
		var a1 := (i + 1) * TAU / segs
		var v0 := basis * Vector3(cos(a0) * (rx + 0.2), water_y, sin(a0) * (rz + 0.2))
		var v1 := basis * Vector3(cos(a1) * (rx + 0.2), water_y, sin(a1) * (rz + 0.2))
		for v in [wc, v1, v0]:
			wst.set_normal(Vector3.UP)
			wst.add_vertex(v)
	var water_node := MeshInstance3D.new()
	water_node.mesh = wst.commit()
	water_node.position = base
	water_node.material_override = water_mat
	water_node.visibility_range_end = SEEN
	water_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water_node)

	# Vitórias-régias / folhas de lótus flutuando na água
	for lp: Array in [[-4.8, 2.2, 0.65], [-3.8, 2.8, 0.45], [4.4, -2.1, 0.7], [5.4, -1.4, 0.48], [3.5, 2.6, 0.55], [-5.2, -2.0, 0.6]]:
		var lpos := base + basis * Vector3(lp[0], water_y + 0.03, lp[1])
		add_cyl(lpos, float(lp[2]), float(lp[2]), 0.04, 8, Color("3c8f38"))
		if lp[0] > 3.0 and lp[1] < 0.0:
			add_crown(lpos + Vector3(0, 0.10, 0), 0.16, SAKURA, 0.8, 5)

	# Ponte vermelha arqueada japonesa (Taiko-bashi) atravessando o lago
	var b_len := rz * 2.0 + 2.8
	var b_w := 3.0
	var b_segs := 12
	var arch_h := 1.85
	for i in b_segs:
		var t0 := lerpf(-1.0, 1.0, float(i) / b_segs)
		var t1 := lerpf(-1.0, 1.0, float(i + 1) / b_segs)
		var z0 := t0 * (b_len * 0.5)
		var z1 := t1 * (b_len * 0.5)
		var y0 := water_y + 0.18 + arch_h * (1.0 - t0 * t0)
		var y1 := water_y + 0.18 + arch_h * (1.0 - t1 * t1)
		var mid := Vector3(0.0, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
		var pitch := atan2(y1 - y0, z1 - z0)
		var seg_l := Vector2(z1 - z0, y1 - y0).length() + 0.08
		var seg_turn := basis * Basis(Vector3.RIGHT, -pitch)
		add_box(base + basis * mid, Vector3(b_w, 0.24, seg_l), WOOD, seg_turn)
		for sx: float in [-b_w * 0.5 + 0.10, b_w * 0.5 - 0.10]:
			add_box(base + basis * (mid + Vector3(sx, -0.02, 0.0)), Vector3(0.18, 0.30, seg_l), TORII_RED, seg_turn)
			add_box(base + basis * (mid + Vector3(sx, 0.96, 0.0)), Vector3(0.15, 0.14, seg_l), TORII_RED, seg_turn)
			add_box(base + basis * (mid + Vector3(sx, 0.50, 0.0)), Vector3(0.10, 0.09, seg_l), TORII_RED_D, seg_turn)
		if i % 3 == 0:
			for sx: float in [-b_w * 0.5 + 0.10, b_w * 0.5 - 0.10]:
				var post_b := base + basis * Vector3(sx, y0, z0)
				add_box(post_b + Vector3(0, 0.58, 0), Vector3(0.18, 1.18, 0.18), TORII_RED, basis)
				add_crown(post_b + Vector3(0, 1.24, 0), 0.12, [GOLD.darkened(0.15), GOLD, GOLD.lightened(0.2)], 1.0, 6)

	# 4 carpas ornamentais animadas nadando suavemente em elipse sob a ponte
	var koi_colors := [Color("ff6a1a"), Color("fff2e0"), Color("f5b62b"), Color("e83828")]
	for k in 4:
		var fish := Node3D.new()
		var body_m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.24, 0.14, 0.80)
		body_m.mesh = bm
		var fmat := StandardMaterial3D.new()
		fmat.albedo_color = koi_colors[k]
		fmat.emission_enabled = true
		fmat.emission = koi_colors[k]
		fmat.emission_energy_multiplier = 0.42
		body_m.material_override = fmat
		fish.add_child(body_m)
		var tail_m := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(0.08, 0.16, 0.34)
		tail_m.mesh = tm
		tail_m.position = Vector3(0, 0, -0.52)
		tail_m.material_override = fmat
		fish.add_child(tail_m)
		add_child(fish)
		_koi_fish.append({
			"node": fish,
			"center": base,
			"basis": basis,
			"rx": 4.8 + float(k % 2) * 1.6,
			"rz": 2.4 + float(k % 2) * 1.0,
			"y": water_y + 0.04,
			"speed": 0.35 + float(k) * 0.08,
			"phase": float(k) * TAU / 4.0,
		})

	# Lanternas de pedra tōrō apoiadas no terreno real em volta do lago
	for tp: Array in [[-rx - 1.4, 2.2], [rx + 1.4, -2.2], [-2.5, rz + 1.6], [2.5, -rz - 1.6]]:
		var off := basis * Vector3(tp[0], 0.0, tp[1])
		_add_stone_toro(foot(Vector2(base.x + off.x, base.z + off.z)))

func build_azumaya() -> void:
	var pc := Layout.pavilion_center()
	var base := foot(pc)
	var yaw := yaw_of((Layout.PLAZA_CENTER - pc).normalized())
	var basis := Basis(Vector3.UP, yaw)
	var w := 6.8
	var h := 3.6

	# Piso de pedra elevado
	add_box(base + Vector3(0, 0.22, 0), Vector3(w + 1.2, 0.44, w + 1.2), CONC, basis)
	add_box(base + Vector3(0, 0.48, 0), Vector3(w + 0.4, 0.12, w + 0.4), STONE_WARM, basis)
	# 4 colunas vermelhas + corrimão baixo
	for sx: float in [-w * 0.44, w * 0.44]:
		for sz: float in [-w * 0.44, w * 0.44]:
			add_cyl(base + basis * Vector3(sx, 0.52, sz), 0.22, 0.19, h, 8, TORII_RED)
	add_box(base + basis * Vector3(0, 0.9, -w * 0.44), Vector3(w * 0.85, 0.18, 0.58), WOOD, basis)
	add_box(base + basis * Vector3(0, 0.9, w * 0.44), Vector3(w * 0.85, 0.18, 0.58), WOOD, basis)

	# Telhado piramidal duplo estilo japonês tradicional
	_add_pagoda_roof(base + Vector3(0, h + 0.50, 0), w + 2.8, 1.55, basis, ROOF_DARK, TORII_RED)
	_add_pagoda_roof(base + Vector3(0, h + 2.15, 0), w * 0.62, 1.25, basis, ROOF_DARK, TORII_RED)
	add_cyl(base + Vector3(0, h + 3.4, 0), 0.20, 0.05, 0.95, 8, GOLD)

func _add_pagoda_roof(origin: Vector3, span: float, rise: float, basis: Basis, roof_col: Color, eave_col: Color) -> void:
	var h := span * 0.5
	var c0 := origin + basis * Vector3(-h, 0, -h)
	var c1 := origin + basis * Vector3(h, 0, -h)
	var c2 := origin + basis * Vector3(h, 0, h)
	var c3 := origin + basis * Vector3(-h, 0, h)
	var apex := origin + Vector3(0, rise, 0)
	add_box(origin + Vector3(0, -0.10, 0), Vector3(span + 0.15, 0.22, span + 0.15), eave_col, basis)
	_tri(c0, c1, apex, roof_col)
	_tri(c1, c2, apex, roof_col.lightened(0.06))
	_tri(c2, c3, apex, roof_col)
	_tri(c3, c0, apex, roof_col.darkened(0.05))

func _add_stone_toro(base: Vector3) -> void:
	add_cyl(base, 0.45, 0.34, 0.30, 6, CONC_D)
	add_cyl(base + Vector3(0, 0.30, 0), 0.18, 0.15, 1.05, 6, CONC)
	add_box(base + Vector3(0, 1.50, 0), Vector3(0.42, 0.38, 0.42), LANTERN_GLOW)
	add_cyl(base + Vector3(0, 1.72, 0), 0.68, 0.12, 0.38, 6, CONC_D)
	add_cyl(base + Vector3(0, 2.10, 0), 0.14, 0.04, 0.18, 6, CONC)

# --- 6. Cerejeiras (Sakura), Bordos Verdes e Bancos --------------------------

func build_plaza_flora() -> void:
	var c := Layout.PLAZA_CENTER
	# Anel festivo de cerejeiras em flor (Sakura) ao redor da Praça da Liberdade
	var sakura_spots: Array[Vector2] = []
	for i in 12:
		var ang := i * TAU / 12.0 + 0.18
		var r := 41.5 + (4.5 if i % 2 == 0 else -1.5)
		var p := c + Vector2.from_angle(ang) * r
		if p.distance_to(Layout.pond_center()) < 14.0:
			continue
		if p.distance_to(Layout.pavilion_center()) < 9.5:
			continue
		if Geometry2D.is_point_in_polygon(p, PackedVector2Array(Layout.PLAZA_POLY)):
			sakura_spots.append(p)
	# Cerejeiras emoldurando o lago e o pavilhão
	var pc := Layout.pond_center()
	sakura_spots.append_array([
		pc + Vector2(-11.5, -4.0), pc + Vector2(11.5, 4.5), pc + Vector2(-8.0, 8.5),
		Layout.pavilion_center() + Vector2(-8.5, -2.5), Layout.pavilion_center() + Vector2(8.5, -1.5),
		Layout.pavilion_center() + Vector2(0.0, -9.5),
	])
	for i in sakura_spots.size():
		_add_sakura_tree(sakura_spots[i], 0.95 + luck.randf_range(-0.1, 0.25), i % 2 == 0)

	# Bordos japoneses verdes exuberantes preenchendo os cantos maiores da praça
	for i in 10:
		var ang := i * TAU / 10.0 - 0.12
		var p := c + Vector2.from_angle(ang) * (50.0 + (8.0 if i % 3 == 0 else 0.0))
		if p.distance_to(pc) < 13.0 or p.distance_to(Layout.pavilion_center()) < 8.5:
			continue
		if Geometry2D.is_point_in_polygon(p, PackedVector2Array(Layout.PLAZA_POLY)):
			_add_maple_tree(p, 0.95 + luck.randf_range(-0.1, 0.22))

	# Bancos de madeira com pés vermelhos ao redor do anel central da feira
	for i in 8:
		var ang: float = Layout.PLAZA_WAY_ANGLES[i]
		var dir := Vector2.from_angle(ang)
		var p := c + dir * 18.2 + Vector2(-dir.y, dir.x) * 3.8
		var b_pos := foot(p)
		var yaw := yaw_of(-dir)
		var basis := Basis(Vector3.UP, yaw)
		add_box(b_pos + Vector3(0, 0.48, 0), Vector3(1.9, 0.10, 0.52), WOOD, basis)
		add_box(b_pos + basis * Vector3(0, 0.78, -0.22), Vector3(1.9, 0.34, 0.08), WOOD, basis)
		for sx: float in [-0.75, 0.75]:
			add_box(b_pos + basis * Vector3(sx, 0.24, 0), Vector3(0.12, 0.48, 0.48), TORII_RED_D, basis)

func build_sidewalk_sakuras() -> void:
	# Cerejeiras pontuais nas calçadas largas da Av. da Liberdade (lado da praça!)
	var spots: Array[Vector2] = [
		Vector2(42.0, 128.0),
		Vector2(54.0, 162.0),
		Vector2(69.0, 224.0),
		Vector2(86.0, 250.0),
		Vector2(107.0, 286.0),
	]
	for i in spots.size():
		if not Layout.near_torii(spots[i], 1.5):
			_add_sakura_tree(spots[i], 0.85, i % 2 == 1)

func _add_sakura_tree(pos: Vector2, sc: float, deep: bool) -> void:
	var base := foot(pos)
	var pal := SAKURA_DEEP if deep else SAKURA
	# Tronco curvado escuro
	var mid := base + Vector3(luck.randf_range(-0.35, 0.35), 2.3 * sc, luck.randf_range(-0.35, 0.35))
	add_beam(base + Vector3.DOWN * 0.25, mid, 0.34 * sc, 0.22 * sc, 7, BARK)
	add_beam(mid, mid + Vector3(1.2 * sc, 1.3 * sc, 0.25 * sc), 0.16 * sc, 0.09 * sc, 6, BARK)
	add_beam(mid, mid + Vector3(-1.1 * sc, 1.2 * sc, -0.4 * sc), 0.15 * sc, 0.09 * sc, 6, BARK)
	add_beam(mid, mid + Vector3(0.2 * sc, 1.45 * sc, 1.0 * sc), 0.14 * sc, 0.08 * sc, 6, BARK)
	# Copa cheia em camadas de flor de cerejeira
	add_crown(mid + Vector3(0.0, 2.1 * sc, 0.0), 2.25 * sc, pal, 0.68, 7)
	add_crown(mid + Vector3(1.5 * sc, 1.65 * sc, 0.35 * sc), 1.65 * sc, pal, 0.66, 7)
	add_crown(mid + Vector3(-1.45 * sc, 1.55 * sc, -0.45 * sc), 1.60 * sc, pal, 0.66, 7)
	add_crown(mid + Vector3(0.25 * sc, 1.7 * sc, 1.35 * sc), 1.50 * sc, pal, 0.65, 7)
	add_crown(mid + Vector3(-0.3 * sc, 2.75 * sc, 0.1 * sc), 1.45 * sc, pal, 0.68, 7)

	# Pétalas rosadas caídas ao pé da cerejeira!
	for k in 9:
		var pa := luck.randf() * TAU
		var pr := luck.randf_range(1.2, 3.6) * sc
		var pp := foot(pos + Vector2.from_angle(pa) * pr) + Vector3.UP * 0.06
		add_box(pp, Vector3(0.42, 0.03, 0.34), pal[1] if k % 2 == 0 else pal[2], Basis(Vector3.UP, luck.randf() * TAU))

func _add_maple_tree(pos: Vector2, sc: float) -> void:
	var base := foot(pos)
	var top := base + Vector3(0, 2.8 * sc, 0)
	add_beam(base + Vector3.DOWN * 0.25, top, 0.32 * sc, 0.20 * sc, 7, BARK)
	add_crown(top + Vector3(0.0, 1.8 * sc, 0.0), 2.1 * sc, MAPLE, 0.72, 7)
	add_crown(top + Vector3(1.2 * sc, 1.3 * sc, 0.3 * sc), 1.45 * sc, MAPLE, 0.72, 7)
	add_crown(top + Vector3(-1.1 * sc, 1.25 * sc, -0.4 * sc), 1.40 * sc, MAPLE, 0.72, 7)

# --- 7. Toldos das Fachadas, Balizadores e Pétalas na Sarjeta -----------------

func build_shop_awnings() -> void:
	var awning_sakura := Signs.get_striped_awning(Color("b82220"), Color("d13a34"), true)
	var awning_red := Signs.get_striped_awning(Color("c9241e"), Color("e85c3a"), false)
	var colors := [Color("c9241e"), Color("b0202b"), Color("d9761c"), Color("8f2230")]

	# Toldos vermelhos/âmbar/sakura abraçando os prédios da Rua Galvão Bueno (ambos os lados!)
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
					# Faixa lateral frontal limpa
					add_box(pos + basis * Vector3(0, -0.28, 0.76), Vector3(6.8, 0.28, 0.08), col.darkened(0.15), basis)
			d += 8.8
			idx += 1

	# Toldos vermelhos nas lojas do lado OESTE da Avenida da Liberdade (frente para a Praça!)
	for seg_i in 2:
		var seg: Array = Layout.AV_LIBERDADE[seg_i]
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var half_w: float = seg[2]
		var walk: float = seg[3]
		var length := a.distance_to(b)
		var fwd := (b - a) / length
		var right := Vector2(-fwd.y, fwd.x) # lado oeste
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
	# Balizadores escuros elegantes e pétalas rosadas de sakura ao longo das sarjetas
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
						add_cyl(foot(bp), 0.095, 0.085, 0.85, 6, STEEL_D)
					# Pétalas rosadas de sakura na sarjeta (como referência #1!)
					var gp := center + right * side * (half_w - 0.55) + fwd * luck.randf_range(-2.0, 2.0)
					add_box(foot(gp) + Vector3.UP * 0.035, Vector3(0.45, 0.02, 0.35), SAKURA[luck.randi() % 3], Basis(Vector3.UP, luck.randf() * TAU))
			d += 9.5
