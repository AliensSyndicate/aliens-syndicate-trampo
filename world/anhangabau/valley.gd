extends Node3D
# O Novo Vale do Anhangabaú no estilo visual vibrante do Fortnite:
# - Esplanada modular clara (travertino creme quente + faixas laterais azul-ardósia frio)
# - Rejuntes/frisos arquitetônicos nitidamente legíveis sob sol forte
# - Fonte seca interativa com jatos d'água animados por shader
# - 16 postes monumentais pretos angulares (14,5 m) com base cônica de concreto claro
# - Pista de skate e arquibancadas em granito rosa voltadas para a esplanada
# - Arco/pilares Art Deco encaixados sob o vão real do Viaduto do Chá
# - Canteiros tropicais com árvores verdes facetadas, ipês roxos, palmeiras e arbustos vermelhos
# O servidor só precisa dos colisores.
const Layout = preload("layout.gd")
const Relief = preload("../city_relief.gd")
const BreakableProps = preload("../breakable_props.gd")
const TRUNKS := 64
const SEEN := 320.0

# Paleta Fortnite calibrada para sol 2.05 (rica, saturada e sem estourar para branco puro).
const TRAV_A := Color("b9b1bd")
const TRAV_B := Color("a9a0ae")
const SEAM := Color("8a8292")
const SLATE_A := Color("8f8696")
const SLATE_B := Color("7f7788")
const BORDER := Color("5d566a")
const PLINTH := Color("aba194")
const PLINTH_D := Color("877e72")
const LAMP_DARK := Color("1f232a")
const LAMP_GLOW := Color("ffd980")
const ART_DECO := Color("c2ac8e")
const ART_DECO_D := Color("9c8669")
const ROSE_A := Color("c46e76")
const ROSE_B := Color("a8535c")
const ROSE_D := Color("854049")
const STEEL := Color("434a57")
const SOIL := Color("543b2a")
const BARK := Color("633c24")
const TRUNK := Color("8a654a")
const TRUNK_D := Color("6b4d38")
const PALM_LEAF := [Color("23631e"), Color("3e9127"), Color("6fb52d")]
const GREEN := [Color("236324"), Color("499e27"), Color("99d130")]
const PURPLE := [Color("7724a3"), Color("b83ee0"), Color("eb99ff")]
const RED_SHRUB := [Color("9e1938"), Color("d1324f"), Color("f75e76")]
const NOZZLE := Color("3d4554")
const WET_RING := Color("8fb4d6")

# Perfil real do tabuleiro do Viaduto do Chá medido na malha (x -> y do deck)
const VIADUCT_POINTS := [
	Vector2(-357.9, 8.89),
	Vector2(-346.2, 9.46),
	Vector2(-334.5, 9.44),
	Vector2(-322.8, 8.87),
	Vector2(-311.2, 8.01),
	Vector2(-299.5, 7.15),
	Vector2(-287.8, 6.29),
	Vector2(-276.1, 5.42),
	Vector2(-270.2, 5.00),
]

var points := PackedVector3Array()
var normals := PackedVector3Array()
var inks := PackedColorArray()
var luck := RandomNumberGenerator.new()
var paint: StandardMaterial3D
var breakable: BreakableProps
var posts: Array = []

func _init(drawn := true, breakable: BreakableProps = null) -> void:
	if not breakable:
		solids()
	else:
		# Mantém somente a arquibancada de concreto sólida (camada 1);
		# árvores e postes não usam parede estática TRUNKS=64.
		_skate_solid(1)
	self.breakable = breakable
	if not drawn and not breakable:
		return
	paint = make_mat()
	luck.seed = 2020
	esplanade()
	commit(SEEN, false)
	# Postes monumentais + glow quente separado
	lampposts()
	commit(SEEN, true)
	lamp_glows()
	# Arquibancadas + pista de skate em granito rosa (voltadas para a esplanada)
	skate_plaza()
	commit(SEEN, true)
	# Bancos em bloco minimalista
	seating_cubes()
	commit(SEEN, true)
	# Pilares e arco Art Deco estritamente ABAIXO do tabuleiro real do Viaduto do Chá
	viaduct_arch()
	commit(SEEN, true)
	# Canteiros tropicais, árvores verdes, ipês roxos, palmeiras e cordylines vermelhas
	planters_and_flora()
	commit(SEEN, true)
	# Palmeiras imperiais do lado do Theatro Municipal, de frente para o vale
	for p: Vector2 in Layout.theatre_palms():
		palm_tree(foot(p), 1.5)
	commit(SEEN, true)
	# Fonte seca interativa com jatos d'água animados
	fountains()

static func make_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.86
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	return m

# Elevação do piso pavimentado acima de Relief.terrain() (raio máx medido: +0.31 m)
const FLOOR_Y := 0.36

static func foot(p: Vector2) -> Vector3:
	return Vector3(p.x, Relief.terrain(p.x, p.y), p.y)

static func deck(p: Vector2) -> Vector3:
	return Vector3(p.x, Relief.terrain(p.x, p.y) + FLOOR_Y, p.y)

static func viaduct_deck_y(x: float) -> float:
	if x <= VIADUCT_POINTS[0].x:
		return VIADUCT_POINTS[0].y
	for i in VIADUCT_POINTS.size() - 1:
		var a: Vector2 = VIADUCT_POINTS[i]
		var b: Vector2 = VIADUCT_POINTS[i + 1]
		if x <= b.x:
			return lerpf(a.y, b.y, inverse_lerp(a.x, b.x, x))
	return VIADUCT_POINTS[-1].y

# O que foi desenhado desde `from` é um objeto só, que se desfaz na batida.
func own(from: int, base: Vector3, radius: float, height: float, mass: float, material: Material = null) -> BreakableProps.Entry:
	if not breakable or points.size() <= from:
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	var local := PackedVector3Array()
	for i in range(from, points.size()):
		local.append(points[i] - base)
	arr[Mesh.ARRAY_VERTEX] = local
	arr[Mesh.ARRAY_NORMAL] = normals.slice(from)
	arr[Mesh.ARRAY_COLOR] = inks.slice(from)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = base
	node.material_override = material if material else paint
	node.visibility_range_end = SEEN
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(node)
	points.resize(from)
	normals.resize(from)
	inks.resize(from)
	var entry := breakable.register(base, radius, height, mass, true, BreakableProps.Style.LAMP)
	entry.nodes.append(node)
	return entry

func _skate_solid(layer: int) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	add_child(body)
	var yaw := Layout.yaw()
	var mid_z := (Layout.SKATE_Z0 + Layout.SKATE_Z1) * 0.5
	var center := deck(Layout.to_world(-23.2, mid_z))
	var box_s := BoxShape3D.new()
	box_s.size = Vector3(5.2, 1.6, Layout.SKATE_Z1 - Layout.SKATE_Z0)
	var col := CollisionShape3D.new()
	col.shape = box_s
	col.transform = Transform3D(Basis(Vector3.UP, yaw), center + Vector3.UP * 0.8)
	body.add_child(col)

func solids() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = TRUNKS
	body.collision_mask = 0
	add_child(body)
	var add_cyl := func(p: Vector2, r: float, h: float) -> void:
		var shape := CylinderShape3D.new()
		shape.radius = r
		shape.height = h
		var c := CollisionShape3D.new()
		c.shape = shape
		c.position = foot(p) + Vector3.UP * (h * 0.5)
		body.add_child(c)
	for item: Array in Layout.lampposts():
		add_cyl.call(item[0], 0.52, 4.0)
	for p: Vector2 in Layout.trees_green() + Layout.ipes_purple():
		add_cyl.call(p, 0.42, 4.0)
	for p: Vector2 in Layout.palms() + Layout.theatre_palms():
		add_cyl.call(p, 0.34, 5.0)
	_skate_solid(TRUNKS)

# --- primitivas ---------------------------------------------------------------

func commit(seen := SEEN, shadows := true) -> void:
	if points.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = points
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = inks
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = paint
	node.visibility_range_end = seen
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	points = PackedVector3Array()
	normals = PackedVector3Array()
	inks = PackedColorArray()

func tri(a: Vector3, b: Vector3, c: Vector3, ink: Color, out: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	if n.dot(out) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	n = n.normalized()
	for v: Vector3 in [a, b, c]:
		points.append(v)
		normals.append(n)
		inks.append(ink)

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ink: Color, out: Vector3) -> void:
	tri(a, b, c, ink, out)
	tri(a, c, d, ink, out)

func box(at: Vector3, size: Vector3, ink: Color, yaw := 0.0, pitch := 0.0) -> void:
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var h := size * 0.5
	for axis in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = s
			var u := Vector3.ZERO
			var v := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			v[(axis + 2) % 3] = 1.0
			var p := func(i: float, j: float) -> Vector3: return at + b * ((n + u * i + v * j) * h)
			quad(p.call(-1.0, -1.0), p.call(1.0, -1.0), p.call(1.0, 1.0), p.call(-1.0, 1.0), ink, b * n)

func tube(a: Vector3, b: Vector3, r0: float, r1: float, ink: Color, sides := 8, lid := true) -> void:
	var way := (b - a).normalized()
	var x := way.cross(Vector3.RIGHT if absf(way.x) < 0.9 else Vector3.BACK).normalized()
	var y := way.cross(x)
	for i in sides:
		var u := x * cos(i * TAU / sides) + y * sin(i * TAU / sides)
		var v := x * cos((i + 1) * TAU / sides) + y * sin((i + 1) * TAU / sides)
		quad(a + u * r0, a + v * r0, b + v * r1, b + u * r1, ink, u + v)
		if lid and r1 > 0.01:
			tri(b, b + u * r1, b + v * r1, ink, way)

func clump(at: Vector3, radius: float, ink: Color, flat := 0.72) -> void:
	var t := (1.0 + sqrt(5.0)) * 0.5
	var c: Array[Vector3] = []
	for v: Vector3 in [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	]:
		c.append(v.normalized())
	var faces := [
		[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
		[1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1],
	]
	var sd := luck.randf() * 9.0
	var out := func(v: Vector3) -> Vector3:
		var bump := 1.0 + 0.14 * sin(v.x * 5.0 + sd) * sin(v.z * 4.0 - sd) + 0.08 * sin(v.y * 6.0 + sd)
		return at + v * Vector3(radius, radius * flat, radius) * bump
	for f: Array in faces:
		var p0: Vector3 = out.call(c[f[0]])
		var p1: Vector3 = out.call(c[f[1]])
		var p2: Vector3 = out.call(c[f[2]])
		var mid: Vector3 = c[f[0]] + c[f[1]] + c[f[2]]
		var col := ink.lightened(clampf(mid.y / 2.8, 0.0, 1.0) * 0.16).darkened(clampf(-mid.y / 2.8, 0.0, 1.0) * 0.22)
		tri(p0, p1, p2, col, mid)

# --- esplanada modular Fortnite -----------------------------------------------

func esplanade() -> void:
	var rows := 32
	var cols := 20
	var dz := (Layout.Z_NORTH - Layout.Z_SOUTH) / float(rows)
	var dx_step := (Layout.HALF_W * 2.0) / float(cols)
	for r in rows:
		var z0 := Layout.Z_SOUTH + dz * r
		var z1 := z0 + dz
		for c in cols:
			var d0 := -Layout.HALF_W + dx_step * c
			var d1 := d0 + dx_step
			var dm := (d0 + d1) * 0.5
			var a := deck(Layout.to_world(d0, z0))
			var b := deck(Layout.to_world(d1, z0))
			var e := deck(Layout.to_world(d1, z1))
			var f := deck(Layout.to_world(d0, z1))
			var ink: Color
			if absf(dm) < Layout.PROMENADE_W:
				ink = TRAV_A if (r + c) % 2 == 0 else TRAV_B
			elif absf(absf(dm) - Layout.PROMENADE_W) < 1.55:
				ink = BORDER
			else:
				ink = SLATE_A if (r + c) % 2 == 0 else SLATE_B
			quad(a, b, e, f, ink, Vector3.UP)
	# Frisos/rejuntes arquitetônicos finos sobre o tapete central para leitura nítida sob sol forte
	var seam_lift := Vector3.UP * 0.008
	for r in range(1, rows):
		var z := Layout.Z_SOUTH + dz * r
		for c in cols:
			var d0 := -Layout.HALF_W + dx_step * c
			var d1 := d0 + dx_step
			var is_trav := absf((d0 + d1) * 0.5) < Layout.PROMENADE_W
			var col := SEAM if is_trav else BORDER
			var p0 := deck(Layout.to_world(d0, z + 0.07)) + seam_lift
			var p1 := deck(Layout.to_world(d1, z + 0.07)) + seam_lift
			var p2 := deck(Layout.to_world(d1, z - 0.07)) + seam_lift
			var p3 := deck(Layout.to_world(d0, z - 0.07)) + seam_lift
			quad(p0, p1, p2, p3, col, Vector3.UP)
	for c in range(1, cols):
		var d := -Layout.HALF_W + dx_step * c
		var col := SEAM if absf(d) < Layout.PROMENADE_W else BORDER
		for r in rows:
			var z0 := Layout.Z_SOUTH + dz * r
			var z1 := z0 + dz
			var p0 := deck(Layout.to_world(d - 0.07, z0)) + seam_lift
			var p1 := deck(Layout.to_world(d + 0.07, z0)) + seam_lift
			var p2 := deck(Layout.to_world(d + 0.07, z1)) + seam_lift
			var p3 := deck(Layout.to_world(d - 0.07, z1)) + seam_lift
			quad(p0, p1, p2, p3, col, Vector3.UP)
	# Bordas laterais e extremas chanfradas descendo até o chão real
	for s: float in [-1.0, 1.0]:
		var d := s * Layout.HALF_W
		for r in rows:
			var z0 := Layout.Z_SOUTH + dz * r
			var z1 := z0 + dz
			var p0 := deck(Layout.to_world(d, z0))
			var p1 := deck(Layout.to_world(d, z1))
			quad(p0, p1, p1 - Vector3.UP * 0.55, p0 - Vector3.UP * 0.55, BORDER, Vector3(s, 0.0, 0.0))
	for z_end: float in [Layout.Z_SOUTH, Layout.Z_NORTH]:
		var dir := 1.0 if z_end == Layout.Z_SOUTH else -1.0
		for c in cols:
			var d0 := -Layout.HALF_W + dx_step * c
			var d1 := d0 + dx_step
			var p0 := deck(Layout.to_world(d0, z_end))
			var p1 := deck(Layout.to_world(d1, z_end))
			quad(p0, p1, p1 - Vector3.UP * 0.55, p0 - Vector3.UP * 0.55, BORDER, Vector3(0.0, 0.0, dir))
	# Bocais metálicos + halo molhado azul escuro sob cada jato da fonte seca
	for p: Vector2 in Layout.fountain_jets():
		var f := deck(p) + Vector3.UP * 0.015
		tube(f, f + Vector3.UP * 0.04, 0.15, 0.13, NOZZLE, 8, true)
		tube(f - Vector3.UP * 0.004, f + Vector3.UP * 0.004, 0.56, 0.56, WET_RING, 10, true)

# --- postes monumentais (14,5 m, base de concreto + braço angular preto) -------

func lampposts() -> void:
	var yaw := Layout.yaw()
	var inward_dir := Basis(Vector3.UP, yaw)
	posts.clear()
	for item: Array in Layout.lampposts():
		var at := deck(item[0])
		var side: float = item[1]
		var from := points.size()
		# Pedestal cônico chanfrado de concreto claro (2,6 m de altura)
		tube(at, at + Vector3.UP * 0.22, 0.72, 0.68, PLINTH_D, 8)
		tube(at + Vector3.UP * 0.22, at + Vector3.UP * 2.55, 0.62, 0.36, PLINTH, 8)
		tube(at + Vector3.UP * 2.55, at + Vector3.UP * 2.75, 0.38, 0.26, PLINTH_D, 8)
		# Haste vertical angular preta até 14,5 m
		box(at + Vector3.UP * 8.55, Vector3(0.32, 11.7, 0.42), LAMP_DARK, yaw)
		# Braço horizontal angulado para dentro da esplanada
		var arm_len := 3.6
		var arm_off := inward_dir * Vector3(-side * arm_len * 0.5, 14.35, 0.0)
		box(at + arm_off, Vector3(arm_len, 0.28, 0.46), LAMP_DARK, yaw, 0.0)
		# Chanfro no joelho do braço
		var knee_off := inward_dir * Vector3(-side * 0.35, 14.0, 0.0)
		box(at + knee_off, Vector3(0.65, 0.65, 0.44), LAMP_DARK, yaw)
		posts.append(own(from, at, 0.6, 14.5, 400.0))

func lamp_glows() -> void:
	var yaw := Layout.yaw()
	var b := Basis(Vector3.UP, yaw)
	var glow := make_mat()
	glow.emission_enabled = true
	glow.emission = Color("ffc85c")
	glow.emission_energy_multiplier = 1.65
	var items := Layout.lampposts()
	for i in items.size():
		var at := deck(items[i][0])
		var side: float = items[i][1]
		var bar_off := b * Vector3(-side * 2.1, 14.18, 0.0)
		box(at + bar_off, Vector3(2.8, 0.08, 0.30), LAMP_GLOW, yaw)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = points
		arr[Mesh.ARRAY_NORMAL] = normals
		arr[Mesh.ARRAY_COLOR] = inks
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = glow
		node.visibility_range_end = SEEN
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		if i < posts.size() and posts[i]:
			posts[i].nodes.append(node)
		points = PackedVector3Array()
		normals = PackedVector3Array()
		inks = PackedColorArray()

# --- arquibancada e pista de skate em granito rosa ----------------------------

func skate_plaza() -> void:
	var yaw := Layout.yaw()
	var b := Basis(Vector3.UP, yaw)
	var mid_z := (Layout.SKATE_Z0 + Layout.SKATE_Z1) * 0.5
	var length := Layout.SKATE_Z1 - Layout.SKATE_Z0
	var base := deck(Layout.to_world(-22.8, mid_z))
	# Com yaw() = +10,8° (local +X = leste), a face traseira alta fica em dx=-25,8
	# e os 4 degraus de granito rosa descem para a esplanada (+X)!
	for step in 4:
		var w := 6.0 - step * 1.25
		var h := 0.38
		var off := b * Vector3(-step * 0.625, step * h + h * 0.5, 0.0)
		box(base + off, Vector3(w, h, length), ROSE_A if step % 2 == 0 else ROSE_B, yaw)
	# Rampa bank curva encaixada exatamente na borda leste do degrau 0 (dx=-19.8) descendo até dx=-17.0
	var ramp_base := deck(Layout.to_world(-17.0, mid_z))
	var hz := length * 0.36
	for k in 8:
		var t0 := float(k) / 8.0
		var t1 := float(k + 1) / 8.0
		var x0 := -t0 * 2.8
		var x1 := -t1 * 2.8
		var y0 := t0 * t0 * 0.76
		var y1 := t1 * t1 * 0.76
		var p0 := ramp_base + b * Vector3(x0, y0, -hz)
		var p1 := ramp_base + b * Vector3(x0, y0, hz)
		var p2 := ramp_base + b * Vector3(x1, y1, hz)
		var p3 := ramp_base + b * Vector3(x1, y1, -hz)
		quad(p0, p1, p2, p3, ROSE_A if k % 2 == 0 else ROSE_D, b * Vector3(0.45, 0.90, 0.0))
		# Laterais fechadas da rampa bank
		var g0 := ramp_base + b * Vector3(x0, 0.0, hz)
		var g3 := ramp_base + b * Vector3(x1, 0.0, hz)
		quad(g0, p1, p2, g3, ROSE_B, b * Vector3(0, 0, 1))
		var h0 := ramp_base + b * Vector3(x0, 0.0, -hz)
		var h3 := ramp_base + b * Vector3(x1, 0.0, -hz)
		quad(p0, h0, h3, p3, ROSE_B, b * Vector3(0, 0, -1))
	# Corrimão metálico de skate (grind rail) paralelo aos degraus, afastado dos postes
	for z_off: float in [-10.0, 10.0]:
		var rp := deck(Layout.to_world(-16.4, mid_z + z_off))
		tube(rp + b * Vector3(0, 0.0, -3.5), rp + b * Vector3(0, 0.44, -3.5), 0.045, 0.045, STEEL, 6)
		tube(rp + b * Vector3(0, 0.0, 3.5), rp + b * Vector3(0, 0.44, 3.5), 0.045, 0.045, STEEL, 6)
		tube(rp + b * Vector3(0, 0.46, -3.8), rp + b * Vector3(0, 0.46, 3.8), 0.05, 0.05, STEEL, 8)

# --- bancos minimalistas em blocos de concreto claro --------------------------

func seating_cubes() -> void:
	var yaw := Layout.yaw()
	for p: Vector2 in Layout.cubes():
		var at := deck(p)
		box(at + Vector3.UP * 0.28, Vector3(1.15, 0.56, 2.35), PLINTH, yaw)
		box(at + Vector3.UP * 0.57, Vector3(1.18, 0.05, 2.38), TRAV_A, yaw)

# --- pilares e arco Art Deco ESTRITAMENTE ABAIXO do Viaduto do Chá -----------

func viaduct_arch() -> void:
	# Alinha ao eixo real do Viaduto do Chá e limita toda altura a deck_y(x) - 0.72 m,
	# para que NENHUM bloco apareça acima ou na frente do guarda-corpo verde do viaduto.
	var z_arch := -11.8
	var segs := 18
	var d_min := -22.0
	var d_max := 14.0
	# Dois pilares Art Deco escalonados sob a borda norte do viaduto
	for d_pier: float in [d_min, d_max]:
		var wp := Layout.to_world(d_pier, z_arch)
		var g_y := Relief.terrain(wp.x, wp.y)
		var ceil_y := viaduct_deck_y(wp.x) - 0.72
		var h := ceil_y - g_y
		if h < 1.0:
			continue
		var yaw := Layout.yaw()
		var base := Vector3(wp.x, g_y, wp.y)
		box(base + Vector3.UP * (h * 0.5), Vector3(2.8, h, 2.2), ART_DECO, yaw)
		box(base + Vector3.UP * (h * 0.44), Vector3(3.4, h * 0.88, 1.5), ART_DECO_D, yaw)
		box(base + Vector3.UP * minf(0.8, h * 0.35), Vector3(3.8, minf(1.6, h * 0.7), 2.5), ART_DECO_D, yaw)
	# Arco suave acompanhando a inclinação real do tabuleiro do Viaduto do Chá
	var thick := 0.52
	var half_z := 0.65
	var yaw := Layout.yaw()
	var b := Basis(Vector3.UP, yaw)
	for i in segs:
		var t0 := float(i) / segs
		var t1 := float(i + 1) / segs
		var d0 := lerpf(d_min + 1.2, d_max - 1.2, t0)
		var d1 := lerpf(d_min + 1.2, d_max - 1.2, t1)
		var wp0 := Layout.to_world(d0, z_arch)
		var wp1 := Layout.to_world(d1, z_arch)
		var top0 := viaduct_deck_y(wp0.x) - 0.75
		var top1 := viaduct_deck_y(wp1.x) - 0.75
		var arch0 := lerpf(Relief.terrain(wp0.x, wp0.y) + 1.4, top0 - thick, 0.35 + 0.65 * sin(t0 * PI))
		var arch1 := lerpf(Relief.terrain(wp1.x, wp1.y) + 1.4, top1 - thick, 0.35 + 0.65 * sin(t1 * PI))
		arch0 = minf(arch0, top0 - thick)
		arch1 = minf(arch1, top1 - thick)
		var f0 := Vector3(wp0.x, arch0, wp0.y) + b * Vector3(0, 0, -half_z)
		var f1 := Vector3(wp1.x, arch1, wp1.y) + b * Vector3(0, 0, -half_z)
		var f2 := Vector3(wp1.x, top1, wp1.y) + b * Vector3(0, 0, -half_z)
		var f3 := Vector3(wp0.x, top0, wp0.y) + b * Vector3(0, 0, -half_z)
		var b0 := Vector3(wp0.x, arch0, wp0.y) + b * Vector3(0, 0, half_z)
		var b1 := Vector3(wp1.x, arch1, wp1.y) + b * Vector3(0, 0, half_z)
		var b2 := Vector3(wp1.x, top1, wp1.y) + b * Vector3(0, 0, half_z)
		var b3 := Vector3(wp0.x, top0, wp0.y) + b * Vector3(0, 0, half_z)
		quad(f0, f1, f2, f3, ART_DECO, b * Vector3(0, 0, -1))
		quad(b1, b0, b3, b2, ART_DECO, b * Vector3(0, 0, 1))
		quad(f3, f2, b2, b3, ART_DECO_D, Vector3.UP)
		quad(b0, b1, f1, f0, ART_DECO_D, Vector3.DOWN)

# --- canteiros tropicais e vegetação Fortnite ---------------------------------

func planters_and_flora() -> void:
	for p: Vector2 in Layout.trees_green():
		var at := deck(p)
		planter_box(at, 4.2, 4.2)
		stylized_tree(at + Vector3.UP * 0.34, GREEN, 1.15)
		red_shrub(at + Vector3(1.2, 0.34, 1.1))
		red_shrub(at + Vector3(-1.1, 0.34, -1.2))
	for p: Vector2 in Layout.ipes_purple():
		var at := deck(p)
		planter_box(at, 4.2, 4.2)
		stylized_tree(at + Vector3.UP * 0.34, PURPLE, 1.08)
		for i in 22:
			var ang := luck.randf() * TAU
			var d := luck.randf_range(1.2, 3.6)
			box(at + Vector3(cos(ang) * d, 0.04, sin(ang) * d), Vector3(0.24, 0.04, 0.18), PURPLE[1 + luck.randi() % 2], ang)
	for p: Vector2 in Layout.palms():
		var at := deck(p)
		planter_box(at, 3.0, 3.0)
		palm_tree(at + Vector3.UP * 0.30)

func planter_box(at: Vector3, w: float, d: float) -> void:
	var yaw := Layout.yaw()
	box(at + Vector3.UP * 0.22, Vector3(w, 0.44, d), PLINTH, yaw)
	box(at + Vector3.UP * 0.30, Vector3(w - 0.45, 0.32, d - 0.45), SOIL, yaw)

func stylized_tree(at: Vector3, palette: Array, sc: float) -> void:
	var from := points.size()
	var fork := at + Vector3(luck.randf_range(-0.3, 0.3), 2.8 * sc, luck.randf_range(-0.3, 0.3))
	tube(at - Vector3.UP * 0.15, at + Vector3.UP * 0.65 * sc, 0.62 * sc, 0.40 * sc, BARK, 8, false)
	tube(at + Vector3.UP * 0.60 * sc, fork, 0.40 * sc, 0.30 * sc, BARK, 8)
	var base_a := luck.randf() * TAU
	var heads := [fork + Vector3(0, 3.6, 0) * sc]
	for k in 4:
		var a := base_a + k * TAU * 0.25
		heads.append(fork + Vector3(cos(a) * 2.5, 2.0 + luck.randf_range(-0.3, 0.4), sin(a) * 2.5) * sc)
	for h: Vector3 in heads:
		tube(fork, h, 0.22 * sc, 0.08 * sc, BARK, 6)
		clump(h, 1.85 * sc, palette[1], 0.68)
		for i in 4:
			var ang := luck.randf() * TAU
			var rad := luck.randf_range(0.8, 1.45) * sc
			clump(h + Vector3(cos(ang) * rad, luck.randf_range(-0.2, 0.65) * sc, sin(ang) * rad),
				luck.randf_range(0.75, 1.15) * sc, palette[2 if i % 2 == 0 else 0], 0.72)
	own(from, at, 0.62 * sc, 8.0 * sc, 220.0)

func palm_tree(at: Vector3, tall := 1.0) -> void:
	var mark := points.size()
	var h := luck.randf_range(8.5, 10.2) * tall
	var lean := Vector3(luck.randf_range(-0.7, 0.7), 0.0, luck.randf_range(-0.7, 0.7))
	var rings := 10
	for k in rings:
		var t0 := float(k) / rings
		var t1 := float(k + 1) / rings
		var p0 := at + Vector3.UP * (h * t0) + lean * (t0 * t0)
		var p1 := at + Vector3.UP * (h * t1) + lean * (t1 * t1)
		var r := lerpf(0.36, 0.20, t0)
		tube(p0, p1, r, r * 0.94, TRUNK if k % 2 == 0 else TRUNK_D, 7, false)
	var top := at + Vector3.UP * h + lean
	var turn := luck.randf() * TAU
	for f in 11:
		var a := turn + f * TAU / 11.0
		var out := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-out.z, 0.0, out.x)
		var from := top
		var lift: float = [0.95, 0.45, 0.12][f % 3]
		var flen := luck.randf_range(3.6, 4.4)
		for i in 6:
			var t := float(i + 1) / 6.0
			var to: Vector3 = top + out * (flen * t) + Vector3.UP * (lift * flen * 0.55 * t - 0.58 * flen * t * t)
			var w := 0.85 * sin(PI * clampf(t * 0.9, 0.08, 1.0)) + 0.08
			var mid := from.lerp(to, 0.5)
			var ink: Color = PALM_LEAF[(f + i) % 3]
			for s: float in [-1.0, 1.0]:
				var tip := mid + side * s * w - Vector3.UP * w * 0.3
				for o: float in [1.0, -1.0]:
					tri(from, to, tip, ink, Vector3.UP * o)
			from = to
	own(mark, at, 0.4, h, 220.0)

func red_shrub(at: Vector3) -> void:
	var from := points.size()
	for i in 12:
		var a := i * TAU / 12.0 + luck.randf_range(-0.15, 0.15)
		var lean := luck.randf_range(0.35, 0.85)
		var tip := at + Vector3(cos(a) * lean, luck.randf_range(0.75, 1.25), sin(a) * lean)
		var side := Vector3(-sin(a), 0.0, cos(a)) * 0.14
		var mid := at.lerp(tip, 0.55) + Vector3.UP * 0.18
		var ink: Color = RED_SHRUB[i % 3]
		for o: float in [1.0, -1.0]:
			tri(at, mid - side, mid + side, ink, Vector3.UP * o)
			tri(mid - side, tip, mid + side, ink.lightened(0.12), Vector3.UP * o)
	own(from, at, 0.5, 1.2, 10.0)

# --- fonte seca interativa com jatos d'água animados --------------------------

func fountains() -> void:
	var jets := Layout.fountain_jets()
	if jets.is_empty():
		return
	var cyl := CylinderMesh.new()
	cyl.bottom_radius = 0.055
	cyl.top_radius = 0.095
	cyl.height = 2.15
	cyl.radial_segments = 8
	cyl.rings = 4
	# Base em y=0 para que o shader escale verticalmente direto a partir do bocal
	var arr := cyl.get_mesh_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	for i in vs.size():
		vs[i].y += 1.075
		uvs[i].y = clampf(vs[i].y / 2.15, 0.0, 1.0)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/anhangabau/fountain.gdshader")
	mesh.surface_set_material(0, mat)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = jets.size()
	for i in jets.size():
		var f := deck(jets[i]) + Vector3.UP * 0.04
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, f))
		mm.set_instance_custom_data(i, Color(luck.randf(), 0, 0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.visibility_range_end = SEEN
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
