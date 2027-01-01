extends Node3D
# Avenida Paulista: Estação Brigadeiro em vidro com letreiro e escadas rolantes,
# canteiros baixos verdes ao longo da ciclofaixa vermelha central, Parque Trianon
# em frente ao MASP, postes duplos, semáforos em pórtico, balizadores do MASP,
# abrigos de ônibus, bancas listradas, jacarandás roxos, torres de TV no horizonte
# e ciclistas animados na ciclofaixa.
# Mantém zero colisão na pista para preservar direção fluida e testes de nível.
const Relief = preload("../city_relief.gd")
const BreakableProps = preload("../breakable_props.gd")

const HALF_ROAD := 12.0
const SEEN := 280.0
const SEEN_FAR := 650.0

# Traçado real da Avenida Paulista (espelha paulista_z() em city_roads.gdshader)
const AXIS := [
	Vector2(-855.0, 744.10),
	Vector2(-737.4, 747.50),
	Vector2(-657.0, 754.39),
	Vector2(-576.1, 758.20),
	Vector2(-500.4, 760.80),
	Vector2(-395.3, 764.42),
	Vector2(-311.6, 767.30),
	Vector2(-230.5, 770.09),
	Vector2(-57.9, 772.73),
	Vector2(50.8, 772.97),
	Vector2(175.1, 773.24),
	Vector2(296.7, 773.51),
	Vector2(449.8, 773.85),
	Vector2(584.1, 768.80),
	Vector2(636.5, 766.39),
	Vector2(726.1, 762.27),
	Vector2(855.0, 759.90),
]

# Cruzamentos reais da Avenida Paulista: [x_centro, meia_largura_livre]
const JUNCTIONS := [
	[-737.4, 12.0], # Rua da Consolação
	[-657.0, 8.5],  # Rua Bela Cintra
	[-576.1, 9.0],  # Rua Haddock Lobo
	[-500.4, 10.5], # Rua Augusta
	[-395.3, 8.5],  # Rua Frei Caneca
	[-311.6, 8.5],  # Al. Ministro Rocha Azevedo
	[-230.5, 8.5],  # Rua Peixoto Gomide
	[-57.9, 8.5],   # Rua Itapeva
	[50.8, 8.5],    # Rua Pamplona
	[175.1, 8.5],   # Alameda Campinas
	[296.7, 8.5],   # Al. Joaquim Eugênio de Lima
	[449.8, 11.5],  # Av. Brigadeiro Luís Antônio
	[584.1, 8.5],   # Rua Maria Figueiredo
	[636.5, 8.5],   # Rua Teixeira da Silva
	[726.1, 8.5],   # Rua Leôncio de Carvalho
]

static func center_z(x: float) -> float:
	if x <= AXIS[0].x:
		return AXIS[0].y
	for i in AXIS.size() - 1:
		var a: Vector2 = AXIS[i]
		var b: Vector2 = AXIS[i + 1]
		if x <= b.x:
			return lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))
	return AXIS[-1].y

static func slope_z(x: float) -> float:
	for i in AXIS.size() - 1:
		var a: Vector2 = AXIS[i]
		var b: Vector2 = AXIS[i + 1]
		if x <= b.x:
			return (b.y - a.y) / (b.x - a.x)
	return 0.0

# Paleta vibrante inspirada nas referências da Avenida Paulista
const STEEL := Color("2b3038")
const STEEL_L := Color("4f5866")
const CONC := Color("c7c0b3")
const CONC_D := Color("8d877c")
const WARM_GLOW := Color("ffd98a")
const SIG_GREEN := Color("2fe066")
const SIG_RED := Color("eb3b32")
const SIG_AMBER := Color("f5b62b")
const TRUNK := Color("6e4a33")
const GREEN := [Color("2b6b23"), Color("49962a"), Color("86bd34")]
const SHRUB := [Color("2d6d24"), Color("4d992c"), Color("78b535")]
const PURPLE := [Color("722ca3"), Color("a448d6"), Color("d78af5")]
const PALM_LEAF := [Color("24631e"), Color("3f8f27"), Color("6fb52d")]
const RED_ANT := Color("d92e26")
const WHITE := Color("f2efe8")
const TACTILE_BLUE := Color("225eb5")
const TACTILE_YELLOW := Color("e6b822")
const FENCE := Color("1f3b2e")

var points := PackedVector3Array()
var normals := PackedVector3Array()
var inks := PackedColorArray()
var luck := RandomNumberGenerator.new()
var paint: StandardMaterial3D
var cyclists: Array[Dictionary] = []
var breakable: BreakableProps

func _init(drawn := true, br: BreakableProps = null) -> void:
	breakable = br
	# Sem tela só se monta o que pode ser derrubado.
	if not drawn and not br:
		return
	luck.seed = 1891
	paint = StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.80
	paint.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON

	build_median_planters()
	commit(SEEN, false)

	build_lamps_and_signals()
	commit(SEEN, false)

	build_masp_bollards()
	build_bus_shelters()
	build_kiosks()
	commit(SEEN, false)

	build_sidewalk_trees()
	build_trianon_park()
	commit(SEEN, false)

	build_brigadeiro_station()
	build_skyline_antennas()
	commit(SEEN_FAR, false)

	build_cyclists()

func _process(delta: float) -> void:
	for c in cyclists:
		var node: Node3D = c.node
		var dir: float = c.dir
		var speed: float = c.speed
		var x: float = c.x + dir * speed * delta
		if x > 835.0:
			x = -835.0
		elif x < -835.0:
			x = 835.0
		c.x = x
		var z := center_z(x) + (0.68 if dir > 0.0 else -0.68)
		var y := Relief.terrain(x, z) + 0.04
		var sz := slope_z(x)
		node.position = Vector3(x, y, z)
		node.rotation.y = atan2(dir, dir * sz)
		# Leve balanço de pedalada
		node.rotation.z = sin(Time.get_ticks_msec() * 0.008 + c.phase) * 0.04

static func foot(x: float, z: float) -> Vector3:
	return Vector3(x, Relief.terrain(x, z), z)

func in_junction(x: float, pad := 0.0) -> bool:
	for j in JUNCTIONS:
		if absf(x - j[0]) < j[1] + pad:
			return true
	return false

# --- helpers de geometria -----------------------------------------------------

func add_box(center: Vector3, size: Vector3, color: Color, turn := Basis.IDENTITY) -> void:
	var h := size * 0.5
	var corners := [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z),
		Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z),
		Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z),
		Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
	]
	for i in 8:
		corners[i] = center + turn * corners[i]
	var quads := [
		[3, 2, 6, 7], [1, 0, 4, 5],
		[2, 1, 5, 6], [0, 3, 7, 4],
		[7, 6, 5, 4],
	]
	for q in quads:
		_quad(corners[q[0]], corners[q[1]], corners[q[2]], corners[q[3]], color)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	for p in [a, b, c, a, c, d]:
		points.append(p)
		normals.append(n)
		inks.append(color)

func add_cyl(bottom: Vector3, r0: float, r1: float, h: float, segs: int, color: Color) -> void:
	var ring0 := []
	var ring1 := []
	for i in segs:
		var ang := i * TAU / segs
		var ca := cos(ang)
		var sa := sin(ang)
		ring0.append(bottom + Vector3(ca * r0, 0, sa * r0))
		ring1.append(bottom + Vector3(ca * r1, h, sa * r1))
	for i in segs:
		var j := (i + 1) % segs
		_quad(ring0[i], ring0[j], ring1[j], ring1[i], color)
	if r1 > 0.01:
		for i in range(1, segs - 1):
			var n := Vector3.UP
			for p in [ring1[0], ring1[i], ring1[i + 1]]:
				points.append(p)
				normals.append(n)
				inks.append(color)

func add_crown(center: Vector3, r: float, palette: Array, flat := 0.8) -> void:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0 * flat
	m.radial_segments = 7
	m.rings = 3
	var arr := m.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for i in range(0, idxs.size(), 3):
		var p0 := center + verts[idxs[i]]
		var p1 := center + verts[idxs[i + 1]]
		var p2 := center + verts[idxs[i + 2]]
		var avg_y := (verts[idxs[i]].y + verts[idxs[i + 1]].y + verts[idxs[i + 2]].y) / 3.0
		var col: Color = palette[0] if avg_y < -r * 0.15 else (palette[2] if avg_y > r * 0.25 else palette[1])
		for k in 3:
			var idx := idxs[i + k]
			points.append(center + verts[idx])
			normals.append(norms[idx])
			inks.append(col)

# O que foi desenhado desde `from` é um objeto só: fica inteiro até a batida, e
# então se desfaz em pedaços (world/breakable_props.gd).
func own(from: int, base: Vector3, radius: float, height: float, mass: float, seen := SEEN, shadows := true) -> void:
	if not breakable or points.size() <= from:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(from, points.size()):
		st.set_color(inks[i])
		st.set_normal(normals[i])
		st.add_vertex(points[i] - base)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.position = base
	node.material_override = paint
	node.visibility_range_end = seen
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	points.resize(from)
	normals.resize(from)
	inks.resize(from)
	breakable.register(base, radius, height, mass, true, BreakableProps.Style.LAMP).nodes.append(node)

func commit(seen: float, shadows: bool) -> void:
	if points.is_empty():
		return
	# Split geometry into ~100 m X-chunks centered at each chunk's centroid so visibility_range_end
	# measures actual distance to the camera rather than distance from world origin (0,0,0)!
	var buckets := {}
	for i in range(0, points.size(), 3):
		var cx := (points[i].x + points[i + 1].x + points[i + 2].x) / 3.0
		var key := floori(cx / 100.0)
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
		node.material_override = paint
		node.visibility_range_end = seen
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	points.clear()
	normals.clear()
	inks.clear()

# --- canteiro central verde ao lado da ciclofaixa vermelha --------------------

func build_median_planters() -> void:
	for i in JUNCTIONS.size() - 1:
		var x0: float = JUNCTIONS[i][0] + JUNCTIONS[i][1] + 2.5
		var x1: float = JUNCTIONS[i + 1][0] - JUNCTIONS[i + 1][1] - 2.5
		var span := x1 - x0
		if span < 8.0:
			continue
		for side: float in [-1.0, 1.0]:
			var segs := maxi(1, ceili(span / 12.0))
			for s in segs:
				var sx0 := lerpf(x0, x1, float(s) / segs)
				var sx1 := lerpf(x0, x1, float(s + 1) / segs)
				var sz0 := center_z(sx0) + side * 1.62
				var sz1 := center_z(sx1) + side * 1.62
				var y0 := Relief.terrain(sx0, sz0)
				var y1 := Relief.terrain(sx1, sz1)
				var p0 := Vector3((sx0 + sx1) * 0.5, (y0 + y1) * 0.5 + 0.04, (sz0 + sz1) * 0.5)
				var dx := sx1 - sx0
				var dy := y1 - y0
				var dz := sz1 - sz0
				var seg_len := sqrt(dx * dx + dy * dy + dz * dz) + 0.08
				var yaw := -atan2(dz, dx)
				var tilt := atan2(dy, sqrt(dx * dx + dz * dz))
				add_box(p0, Vector3(seg_len, 0.24, 0.44), CONC, Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, tilt))
			# Arbustos baixos estilizados ancorados no terreno real (nunca flutuam em ladeiras)
			var bx := x0 + 1.8
			while bx < x1 - 1.6:
				var z := center_z(bx) + side * 1.62
				var by := Relief.terrain(bx, z)
				var h := luck.randf_range(0.42, 0.62)
				var w := luck.randf_range(1.9, 2.9)
				var col: Color = SHRUB[luck.randi() % SHRUB.size()]
				var col_top: Color = SHRUB[2]
				var turn := Basis(Vector3.UP, -atan2(slope_z(bx), 1.0))
				var from := points.size()
				add_box(Vector3(bx, by + 0.08 + h * 0.36, z), Vector3(w, h, 0.46), col, turn)
				add_box(Vector3(bx, by + 0.10 + h * 0.72, z), Vector3(w * 0.72, h * 0.32, 0.38), col_top, turn)
				own(from, Vector3(bx, by, z), w * 0.4, h, 20.0, SEEN, false)
				bx += luck.randf_range(2.2, 3.3)

# --- postes modernos duplos e pórticos de semáforo ----------------------------

func build_lamps_and_signals() -> void:
	var x := -838.0
	while x < 838.0:
		if not in_junction(x, 4.0):
			var cz := center_z(x)
			# Postes na calçada norte e sul
			for side: float in [-1.0, 1.0]:
				var z := cz + side * 12.9
				var p := foot(x, z)
				var from := points.size()
				add_cyl(p, 0.14, 0.10, 7.6, 6, STEEL)
				add_box(p + Vector3(0, 7.6, -side * 1.15), Vector3(0.18, 0.16, 2.4), STEEL)
				add_box(p + Vector3(0, 7.52, -side * 2.1), Vector3(0.45, 0.14, 0.9), STEEL_L)
				add_box(p + Vector3(0, 7.42, -side * 2.1), Vector3(0.32, 0.06, 0.65), WARM_GLOW)
				own(from, p, 0.3, 7.6, 180.0, SEEN, false)
			# Poste baixo duplo no canteiro central (como imagens 2 e 3)
			if int(roundi(x)) % 56 == 0:
				var mp := foot(x, cz - 1.62)
				var from := points.size()
				add_cyl(mp, 0.11, 0.08, 6.2, 6, STEEL_L)
				add_box(mp + Vector3(0, 6.2, 0), Vector3(0.18, 0.14, 2.0), STEEL_L)
				for ds: float in [-0.88, 0.88]:
					add_box(mp + Vector3(0, 6.1, ds), Vector3(0.42, 0.12, 0.52), WARM_GLOW)
				own(from, mp, 0.3, 6.2, 150.0, SEEN, false)
		x += 28.0

	# Pórticos de semáforo nos principais cruzamentos reais
	for info in [[-737.4, 15.0], [-500.4, 13.5], [-230.5, 11.5], [50.8, 11.5], [449.8, 14.5], [636.5, 11.5]]:
		var sx: float = info[0] - info[1]
		var sz := center_z(sx) - 12.7
		var p := foot(sx, sz)
		var from := points.size()
		add_cyl(p, 0.18, 0.14, 6.1, 6, STEEL)
		add_box(p + Vector3(0, 5.9, 3.6), Vector3(0.16, 0.16, 7.2), STEEL)
		# Cabeça do semáforo
		add_box(p + Vector3(0.08, 5.5, 6.2), Vector3(0.58, 1.42, 0.42), Color("191d22"))
		add_box(p + Vector3(0.38, 5.92, 6.2), Vector3(0.08, 0.28, 0.28), SIG_RED)
		add_box(p + Vector3(0.38, 5.50, 6.2), Vector3(0.08, 0.28, 0.28), SIG_AMBER)
		add_box(p + Vector3(0.38, 5.08, 6.2), Vector3(0.08, 0.28, 0.28), SIG_GREEN)
		own(from, p, 0.35, 6.1, 260.0, SEEN, false)

# --- balizadores do MASP, abrigos de ônibus e bancas listradas -----------------

func build_masp_bollards() -> void:
	# MASP real: (-151.5, 725.5, 72×44) -> vão livre x = -186..-117
	var x := -186.0
	while x <= -117.0:
		var p := foot(x, center_z(x) - 13.0)
		add_box(p + Vector3(0, 0.45, 0), Vector3(0.68, 0.9, 0.68), CONC)
		add_box(p + Vector3(0, 0.92, 0), Vector3(0.74, 0.08, 0.74), Color("e0dacd"))
		x += 5.0

func build_bus_shelters() -> void:
	for info in [[-615.0, -13.8, 1.0], [-270.0, -13.8, 1.0], [115.0, -13.8, 1.0], [-448.0, 13.7, -1.0], [235.0, 13.7, -1.0], [678.0, 13.7, -1.0]]:
		var sx: float = info[0]
		var sz := center_z(sx) + float(info[1])
		var side: float = info[2]
		var p := foot(sx, sz)
		var from := points.size()
		add_box(p + Vector3(0, 2.75, 0), Vector3(6.2, 0.16, 1.9), STEEL)
		for dx: float in [-2.8, 0.0, 2.8]:
			add_box(p + Vector3(dx, 1.35, -side * 0.75), Vector3(0.14, 2.7, 0.14), STEEL)
		add_box(p + Vector3(0, 1.35, -side * 0.78), Vector3(5.6, 2.3, 0.06), Color("8cb8d9"))
		add_box(p + Vector3(0, 0.52, -side * 0.25), Vector3(3.6, 0.14, 0.48), Color("96633d"))
		own(from, p, 2.2, 2.8, 250.0)

func build_kiosks() -> void:
	for info in [[-610.0, 16.2], [-460.0, -16.8], [235.0, -16.8], [492.0, 16.2]]:
		var kx: float = info[0]
		var p := foot(kx, center_z(kx) + float(info[1]))
		var from := points.size()
		add_box(p + Vector3(0, 1.15, 0), Vector3(3.4, 2.3, 2.4), WHITE)
		# Toldo listrado vermelho e branco
		for i in 7:
			var col := RED_ANT if i % 2 == 0 else WHITE
			add_box(p + Vector3(-1.5 + i * 0.5, 2.48, 0), Vector3(0.5, 0.42, 2.8), col)
		add_box(p + Vector3(0, 1.1, 1.24), Vector3(2.8, 1.2, 0.12), Color("395870"))
		own(from, p, 1.6, 2.6, 220.0)

# --- árvores e jacarandás nas calçadas amplas ---------------------------------

func build_sidewalk_trees() -> void:
	var x := -835.0
	while x < 835.0:
		if not in_junction(x, 6.0):
			var cz := center_z(x)
			# Calçada norte: evita Méqui 1000 (-367..-321), MASP (-190..-113), FIESP (-40..9), Gazeta (330..385), Metrô Brigadeiro (518..552)
			var skip_n := (x > -367.0 and x < -321.0) or (x > -190.0 and x < -113.0) or (x > -40.0 and x < 9.0) or (x > 330.0 and x < 385.0) or (x > 518.0 and x < 552.0)
			if not skip_n and luck.randf() > 0.25:
				_street_tree(x, cz - 14.2, luck.randf() < 0.24)
			# Calçada sul: evita Conjunto Nacional / Metrô Consolação (-565..-508) e Metrô Trianon-MASP (-6..12)
			var skip_s := (x > -565.0 and x < -508.0) or (x > -6.0 and x < 12.0)
			if not skip_s and luck.randf() > 0.20:
				_street_tree(x, cz + 14.6, luck.randf() < 0.22)
		x += 22.0

func _street_tree(x: float, z: float, jacaranda: bool) -> void:
	var p := foot(x, z)
	var h := luck.randf_range(5.4, 7.6)
	var r := luck.randf_range(2.3, 3.2)
	add_box(p + Vector3(0, 0.08, 0), Vector3(1.6, 0.16, 1.6), CONC_D)
	var from := points.size()
	add_cyl(p, 0.24, 0.16, h * 0.62, 6, TRUNK)
	var pal := PURPLE if jacaranda else GREEN
	add_crown(p + Vector3(0, h, 0), r, pal, 0.74)
	add_crown(p + Vector3(r * 0.48, h - 0.55, luck.randf_range(-0.5, 0.5)), r * 0.70, pal, 0.76)
	add_crown(p + Vector3(-r * 0.42, h - 0.35, luck.randf_range(-0.5, 0.5)), r * 0.64, pal, 0.78)
	own(from, p, 0.4, h, 220.0)

# --- Parque Trianon (lado sul, exatamente em frente ao MASP) ------------------

func build_trianon_park() -> void:
	# Parque Trianon real: (-185.7, 818.0, 60×30) -> x: -215.7..-155.7, z: 803..833 (sul da Paulista, em frente ao MASP)
	var cx := -185.7
	var z_front := 803.2
	var y0 := Relief.terrain(cx, z_front)
	# Gramado contínuo e passeio do Parque Trianon (ancorado sem fresta)
	add_box(Vector3(cx, y0 - 0.35, 818.0), Vector3(60.0, 0.9, 30.0), Color("3c7834"))
	add_box(Vector3(cx, y0 + 0.12, 814.0), Vector3(6.5, 0.24, 22.0), Color("c7bba6"))
	for seg in [[cx - 30.0, cx - 4.5], [cx + 4.5, cx + 30.0]]:
		var mx: float = (seg[0] + seg[1]) * 0.5
		var w: float = seg[1] - seg[0]
		add_box(Vector3(mx, y0 + 0.35, z_front), Vector3(w, 0.7, 0.45), CONC)
		add_box(Vector3(mx, y0 + 1.9, z_front), Vector3(w, 0.1, 0.1), FENCE)
		add_box(Vector3(mx, y0 + 0.85, z_front), Vector3(w, 0.1, 0.1), FENCE)
		var bx: float = seg[0]
		while bx <= seg[1]:
			add_box(Vector3(bx, y0 + 1.38, z_front), Vector3(0.08, 1.25, 0.08), FENCE)
			bx += 0.9
	# Pilares do portão central
	for px: float in [cx - 4.5, cx + 4.5]:
		add_box(Vector3(px, y0 + 1.8, z_front), Vector3(0.95, 3.6, 0.95), CONC)
		add_box(Vector3(px, y0 + 3.7, z_front), Vector3(1.2, 0.28, 1.2), Color("e6ded0"))
	# Mata tropical densa do Parque Trianon (árvores altas + palmeiras)
	var tx := cx - 26.0
	while tx <= cx + 26.0:
		for tz: float in [808.5, 816.0, 824.5]:
			var ox := tx + luck.randf_range(-2.2, 2.2)
			var oz := tz + luck.randf_range(-2.0, 2.0)
			var p := foot(ox, oz)
			var h := luck.randf_range(9.5, 16.5)
			var r := luck.randf_range(3.8, 5.6)
			var from := points.size()
			add_cyl(p, 0.38, 0.24, h * 0.65, 6, TRUNK)
			add_crown(p + Vector3(0, h, 0), r, GREEN, 0.8)
			own(from, p, 0.55, h, 260.0)
			if luck.randf() < 0.25:
				_palm(ox + 2.0, oz - 1.5, luck.randf_range(9.0, 14.0))
		tx += 9.5

func _palm(x: float, z: float, h: float) -> void:
	var p := foot(x, z)
	var from := points.size()
	add_cyl(p, 0.22, 0.14, h, 6, Color("8a6a4f"))
	var top := p + Vector3(0, h, 0)
	for i in 7:
		var ang := i * TAU / 7.0
		var dir := Vector3(cos(ang), 0.15, sin(ang))
		var tip := top + dir * 3.4 + Vector3.DOWN * 0.7
		var mid := top.lerp(tip, 0.5)
		var turn := Basis(Vector3.UP, -ang)
		add_box(mid, Vector3(3.4, 0.12, 0.62), PALM_LEAF[i % PALM_LEAF.size()], turn * Basis(Vector3.BACK, -0.25))
	own(from, p, 0.36, h, 200.0)

# --- Estação Brigadeiro (pavilhão de vidro + placa + escadas rolantes) --------

func build_brigadeiro_station() -> void:
	# Estação Brigadeiro real: marco em (534.6, 737.7) -> pavilhão na calçada norte da Paulista
	var cx := 534.6
	var cz := center_z(cx) - 16.8
	var base := foot(cx, cz)
	var w := 18.0
	var d := 3.8
	var h := 3.1

	# Piso táteis azul e amarelo na boca da estação (como imagens 6 e 7)
	add_box(base + Vector3(-w * 0.5 - 1.8, 0.03, 0), Vector3(3.6, 0.06, d * 0.85), TACTILE_BLUE)
	add_box(base + Vector3(-w * 0.5 - 0.5, 0.035, 0), Vector3(0.55, 0.06, d * 0.85), TACTILE_YELLOW)
	add_box(base + Vector3(-w * 0.5 - 3.6, 0.035, 1.4), Vector3(0.55, 0.06, 4.2), TACTILE_BLUE)

	# Mureta de concreto da base
	add_box(base + Vector3(0, 0.35, -d * 0.5 + 0.12), Vector3(w, 0.7, 0.24), CONC)
	add_box(base + Vector3(0, 0.35, d * 0.5 - 0.12), Vector3(w, 0.7, 0.24), CONC)
	add_box(base + Vector3(w * 0.5 - 0.12, 0.35, 0), Vector3(0.24, 0.7, d), CONC)

	# Estrutura metálica escura e teto claro
	add_box(base + Vector3(0, h + 0.18, 0), Vector3(w + 0.4, 0.36, d + 0.4), Color("b8bec6"))
	for mx: float in [-w * 0.5, -w * 0.25, 0.0, w * 0.25, w * 0.5]:
		add_box(base + Vector3(mx, h * 0.5, d * 0.5 - 0.08), Vector3(0.16, h, 0.16), STEEL)
		add_box(base + Vector3(mx, h * 0.5, -d * 0.5 + 0.08), Vector3(0.16, h, 0.16), STEEL)
	# Boca aberta no lado oeste (-X)
	add_box(base + Vector3(-w * 0.5, h * 0.5, -d * 0.5 + 0.08), Vector3(0.26, h, 0.26), STEEL)
	add_box(base + Vector3(-w * 0.5, h * 0.5, d * 0.5 - 0.08), Vector3(0.26, h, 0.26), STEEL)

	# Interior: escadas rolantes metálicas descendo + faixa de luz quente no teto
	add_box(base + Vector3(1.5, h - 0.12, 0), Vector3(w - 3.6, 0.1, 0.8), WARM_GLOW)
	for side_z: float in [-0.72, 0.72]:
		var turn := Basis(Vector3.BACK, -0.32)
		add_box(base + Vector3(0.4, 0.9, side_z), Vector3(9.5, 0.26, 0.88), Color("6e7680"), turn)
		add_box(base + Vector3(0.4, 1.48, side_z + 0.38), Vector3(9.5, 0.08, 0.08), Color("1e2228"), turn)
		add_box(base + Vector3(0.4, 1.48, side_z - 0.38), Vector3(9.5, 0.08, 0.08), Color("1e2228"), turn)

	# Guarda-corpo preto tubular na face voltada para a avenida
	var gx := -w * 0.5 + 0.4
	while gx <= w * 0.5:
		add_box(base + Vector3(gx, 0.55, d * 0.5 + 1.05), Vector3(0.08, 1.1, 0.08), Color("1f242b"))
		gx += 2.2
	add_box(base + Vector3(0, 1.05, d * 0.5 + 1.05), Vector3(w, 0.09, 0.09), Color("1f242b"))
	add_box(base + Vector3(0, 0.62, d * 0.5 + 1.05), Vector3(w, 0.07, 0.07), Color("1f242b"))

	# Jacarandás roxos vibrantes ao lado da Estação Brigadeiro (sem invadir a boca oeste)
	_street_tree(cx + 13.5, cz, true)
	_street_tree(cx - 14.5, cz - 0.2, true)

	# Vidro azulado translúcido separado
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.42, 0.72, 0.86, 0.32)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.roughness = 0.08
	glass_mat.metallic = 0.25
	var gnode := MeshInstance3D.new()
	var gbox := BoxMesh.new()
	gbox.size = Vector3(w - 0.2, h - 0.9, d - 0.2)
	gnode.mesh = gbox
	gnode.material_override = glass_mat
	gnode.position = base + Vector3(0.1, 1.75, 0)
	gnode.visibility_range_end = SEEN
	add_child(gnode)

	# Placa nítida do Metrô "Brigadeiro" com proporção real (evita esticar na lateral longa)
	var side_tex := _make_brigadeiro_texture(1024, 96, 1.0)
	var side_mat := StandardMaterial3D.new()
	side_mat.albedo_texture = side_tex
	side_mat.roughness = 0.35
	side_mat.emission_enabled = true
	side_mat.emission_texture = side_tex
	side_mat.emission_energy_multiplier = 0.28

	var front_tex := _make_brigadeiro_texture(512, 96, 1.0)
	var front_mat := StandardMaterial3D.new()
	front_mat.albedo_texture = front_tex
	front_mat.roughness = 0.35
	front_mat.emission_enabled = true
	front_mat.emission_texture = front_tex
	front_mat.emission_energy_multiplier = 0.28

	# Faixa frontal voltada para a Paulista (+Z)
	_add_sign_quad(base + Vector3(0, h - 0.36, d * 0.5 + 0.09), Vector2(w + 0.1, 0.74), 0.0, side_mat)
	# Faixa traseira (-Z)
	_add_sign_quad(base + Vector3(0, h - 0.36, -d * 0.5 - 0.09), Vector2(w + 0.1, 0.74), PI, side_mat)
	# Placa da boca de entrada (-X)
	_add_sign_quad(base + Vector3(-w * 0.5 - 0.09, h - 0.36, 0), Vector2(d + 0.1, 0.74), -PI * 0.5, front_mat)

func _add_sign_quad(pos: Vector3, size: Vector2, yaw: float, mat: Material) -> void:
	var q := QuadMesh.new()
	q.size = size
	var n := MeshInstance3D.new()
	n.mesh = q
	n.material_override = mat
	n.position = pos
	n.rotation.y = yaw
	n.visibility_range_end = SEEN
	add_child(n)

func _make_brigadeiro_texture(W: int, H: int, _aspect: float) -> ImageTexture:
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color("1c2026"))
	var lx := 28 if W <= 512 else 220
	var ly := 20
	var ls := 56
	img.fill_rect(Rect2i(lx, ly, ls, ls), Color("f4f6f8"))
	img.fill_rect(Rect2i(lx + 6, ly + 6, ls - 12, ls - 12), Color("1c2026"))
	for y in range(ly + 12, ly + ls - 12):
		var dy := absf(y - (ly + ls * 0.5))
		var half := int(maxf(0, (ls * 0.5 - 12) - dy))
		img.fill_rect(Rect2i(lx + ls / 2 - half, y, max(1, half * 2), 1), Color("f4f6f8"))
	img.fill_rect(Rect2i(lx + ls / 2 - 4, ly + 18, 8, ls - 36), Color("1c2026"))
	var rx := W - 86 if W <= 512 else W - 270
	img.fill_rect(Rect2i(rx, 28, 52, 40), Color("00995d"))
	var tx := 112 if W <= 512 else 310
	_stamp_text(img, "BRIGADEIRO", tx, 24, 6 if W <= 512 else 7, Color("f7f8fa"))
	return ImageTexture.create_from_image(img)

func _stamp_text(img: Image, txt: String, x0: int, y0: int, scale: int, col: Color) -> void:
	const G := {
		"B": ["1110", "1001", "1110", "1001", "1110"],
		"R": ["1110", "1001", "1110", "1010", "1001"],
		"I": ["111", "010", "010", "010", "111"],
		"G": ["0111", "1000", "1011", "1001", "0111"],
		"A": ["0110", "1001", "1111", "1001", "1001"],
		"D": ["1110", "1001", "1001", "1001", "1110"],
		"E": ["1111", "1000", "1110", "1000", "1111"],
		"O": ["0110", "1001", "1001", "1001", "0110"],
	}
	var cx := x0
	for i in txt.length():
		var ch := txt.substr(i, 1)
		var rows: Array = G.get(ch, [])
		if rows.is_empty():
			cx += scale * 3
			continue
		for ry in rows.size():
			var row: String = rows[ry]
			for rx in row.length():
				if row.substr(rx, 1) == "1":
					img.fill_rect(Rect2i(cx + rx * scale, y0 + ry * scale, scale, scale), col)
		cx += (rows[0].length() + 1) * scale

# --- torres de TV vermelhas e brancas no horizonte da Paulista ----------------

func build_skyline_antennas() -> void:
	# Silhuetas icônicas de antenas de TV além da Gazeta (atrás dos edifícios do lado sul da Paulista)
	for info in [[-545.0, 42.0, 44.0, 28.0], [-330.0, 46.0, 48.0, 26.0], [-140.0, 44.0, 42.0, 25.0], [357.7, -33.0, 46.0, 28.0]]:
		var ax: float = info[0]
		var az := center_z(ax) + float(info[1])
		var p := foot(ax, az) + Vector3(0, info[2], 0)
		var h: float = info[3]
		var segs := 6
		for s in segs:
			var y0 := p.y + s * (h / segs)
			var y1 := p.y + (s + 1) * (h / segs)
			var r0 := lerpf(2.8, 0.35, float(s) / segs)
			var r1 := lerpf(2.8, 0.35, float(s + 1) / segs)
			var col := RED_ANT if s % 2 == 0 else WHITE
			for k in 4:
				var a0 := k * PI * 0.5 + PI * 0.25
				var a1 := (k + 1) * PI * 0.5 + PI * 0.25
				var p0 := Vector3(p.x + cos(a0) * r0, y0, p.z + sin(a0) * r0)
				var p1 := Vector3(p.x + cos(a0) * r1, y1, p.z + sin(a0) * r1)
				var q0 := Vector3(p.x + cos(a1) * r0, y0, p.z + sin(a1) * r0)
				var q1 := Vector3(p.x + cos(a1) * r1, y1, p.z + sin(a1) * r1)
				_quad(p0, q0, q1, p1, col)
		add_cyl(p + Vector3(0, h, 0), 0.16, 0.08, 6.0, 5, RED_ANT)

# --- ciclistas animados na ciclofaixa vermelha --------------------------------

func build_cyclists() -> void:
	var jackets := [Color("f5c52b"), Color("2a9d8f"), Color("e76f51"), Color("4361ee"), Color("d62828")]
	var configs := [
		[-380.0, 1.0, 5.4],
		[-120.0, -1.0, 5.8],
		[95.0, 1.0, 5.2],
		[340.0, -1.0, 5.6],
		[-520.0, 1.0, 5.5],
	]
	for i in configs.size():
		var cfg: Array = configs[i]
		var root := Node3D.new()
		# Quadro e rodas da bike
		_part(root, Vector3(0, 0.34, 0.56), Vector3(0.08, 0.66, 0.66), Color("1d2228"))
		_part(root, Vector3(0, 0.34, -0.56), Vector3(0.08, 0.66, 0.66), Color("1d2228"))
		_part(root, Vector3(0, 0.62, 0.0), Vector3(0.10, 0.16, 1.08), Color("4f7fa8"))
		_part(root, Vector3(0, 0.92, 0.44), Vector3(0.56, 0.07, 0.07), Color("262b33"))
		# Ciclista estilizado (tronco, mochila, capacete, pernas)
		_part(root, Vector3(0, 1.18, -0.02), Vector3(0.36, 0.54, 0.24), jackets[i % jackets.size()])
		_part(root, Vector3(0, 1.24, -0.22), Vector3(0.28, 0.38, 0.16), Color("7a3eb8"))
		_part(root, Vector3(0, 1.62, 0.06), Vector3(0.28, 0.28, 0.30), Color("f2efe8"))
		_part(root, Vector3(0, 0.72, -0.06), Vector3(0.30, 0.46, 0.20), Color("2d3340"))
		add_child(root)
		cyclists.append({"node": root, "x": cfg[0], "dir": cfg[1], "speed": cfg[2], "phase": float(i) * 1.4})

func _part(parent: Node3D, pos: Vector3, size: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.65
	mi.material_override = mat
	mi.position = pos
	mi.visibility_range_end = SEEN
	parent.add_child(mi)
