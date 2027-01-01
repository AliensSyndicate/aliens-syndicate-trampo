extends Node3D
# Mirante do MASP (Belvedere do Trianon / vista para o Vale da Nove de Julho e o Centro):
# Terraço panorâmico em concreto brutalista apoiado na escarpa imediatamente ao norte
# do vão livre do MASP (x: -187.5..-115.5, z: 687.0..704.5), acima do Túnel Nove de Julho.
# Piso nivelado com o MASP (transitável de carro vindo do vão livre) e parapeito/guarda-corpo
# sólido na borda norte para segurança.
const Relief = preload("../city_relief.gd")

const X_MIN := -187.0
const X_MAX := -116.0
const Z_SOUTH := 705.0   # encosta direto no vão livre norte do MASP
const Z_NORTH := 687.0   # beirada em balanço sobre a escarpa da Rua Martins Fontes
const DECK_THICK := 1.4

const CONC := Color("b9b2a4")
const CONC_L := Color("cfc8ba")
const CONC_D := Color("8b8375")
const RED := Color("d92920")
const RED_D := Color("a81d17")
const STEEL := Color("232930")
const PAVE_A := Color("c4bcb0")
const PAVE_B := Color("a8a095")
const GLOW := Color("ffd98a")
const SEEN := 360.0

var _pts := PackedVector3Array()
var _nrms := PackedVector3Array()
var _cols := PackedColorArray()
var _mat: StandardMaterial3D

func _init(drawn := true) -> void:
	name = "MiranteMASP"
	var top_y := _plateau_y()
	_build_collisions(top_y)
	if not drawn:
		return
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	_mat.roughness = 0.82
	_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON

	_build_deck_and_structure(top_y)
	_build_railings(top_y)
	_build_benches_and_lamps(top_y)
	_build_side_stairs(top_y)
	_commit()
	_build_glass_panels(top_y)

static func _plateau_y() -> float:
	# Altura do vão livre do MASP / platô plano da Avenida Paulista (cota mais alta).
	var h := Relief.terrain(-151.5, 725.5)
	h = maxf(h, Relief.terrain(-151.5, 742.0))
	h = maxf(h, Relief.terrain(-151.5, 755.0))
	return h

func _box(center: Vector3, size: Vector3, col: Color) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var c0 := center + Vector3(-hx, -hy, -hz)
	var c1 := center + Vector3( hx, -hy, -hz)
	var c2 := center + Vector3( hx,  hy, -hz)
	var c3 := center + Vector3(-hx,  hy, -hz)
	var c4 := center + Vector3(-hx, -hy,  hz)
	var c5 := center + Vector3( hx, -hy,  hz)
	var c6 := center + Vector3( hx,  hy,  hz)
	var c7 := center + Vector3(-hx,  hy,  hz)
	_quad(c4, c5, c6, c7, Vector3.BACK, col)
	_quad(c1, c0, c3, c2, Vector3.FORWARD, col)
	_quad(c5, c1, c2, c6, Vector3.RIGHT, col)
	_quad(c0, c4, c7, c3, Vector3.LEFT, col)
	_quad(c7, c6, c2, c3, Vector3.UP, col)
	_quad(c0, c1, c5, c4, Vector3.DOWN, col)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	# Godot front face winding: clockwise when looking at normal.
	var order := [0, 1, 2] if (c - a).cross(b - a).dot(n) >= 0.0 else [0, 2, 1]
	var tri1 := [a, b, c]
	var tri2 := [a, c, d]
	for t: Array in [tri1, tri2]:
		for i: int in order:
			_pts.append(t[i])
			_nrms.append(n)
			_cols.append(col)

func _build_deck_and_structure(top_y: float) -> void:
	var w := X_MAX - X_MIN
	var d := Z_SOUTH - Z_NORTH
	var cx := (X_MIN + X_MAX) * 0.5
	var cz := (Z_NORTH + Z_SOUTH) * 0.5

	# Laje principal em balanço (concreto brutalista com moldura perimetral)
	_box(Vector3(cx, top_y - DECK_THICK * 0.5, cz), Vector3(w, DECK_THICK, d), CONC)
	# Piso estilizado em mosaico de grandes placas (alternadas para leitura nítida)
	var cols := 10
	var rows := 3
	var tw := (w - 1.2) / cols
	var td := (d - 1.2) / rows
	for i in cols:
		for j in rows:
			var px := X_MIN + 0.6 + (i + 0.5) * tw
			var pz := Z_NORTH + 0.6 + (j + 0.5) * td
			var c := PAVE_A if (i + j) % 2 == 0 else PAVE_B
			_box(Vector3(px, top_y + 0.04, pz), Vector3(tw - 0.14, 0.08, td - 0.14), c)

	# Viga vermelha de identidade visual do MASP ao longo da borda norte em balanço
	_box(Vector3(cx, top_y - 0.65, Z_NORTH + 0.35), Vector3(w + 0.6, 1.35, 1.15), RED)
	_box(Vector3(cx, top_y - 1.38, Z_NORTH + 0.35), Vector3(w + 0.7, 0.22, 1.25), RED_D)

	# 4 grandes pilares estruturais ancorados na encosta até o chão abaixo (nunca flutuam)
	for px: float in [X_MIN + 3.2, -163.5, -139.5, X_MAX - 3.2]:
		var pz := Z_NORTH + 3.2
		var foot_y := minf(Relief.terrain(px, pz), top_y - 8.0) - 2.5
		var ph := (top_y - DECK_THICK) - foot_y
		var py := foot_y + ph * 0.5
		_box(Vector3(px, py, pz), Vector3(2.8, ph, 2.6), CONC_D)
		# Friso vermelho discreto nos pilares externos
		if px < -175.0 or px > -128.0:
			_box(Vector3(px, py, pz - 1.35), Vector3(2.0, ph, 0.25), RED)

	# Muro de arrimo recuado sob o mirante fechando visualmente a escarpa
	var wall_base := minf(Relief.terrain(cx, Z_NORTH + 8.0), top_y - 10.0) - 2.5
	var wh := (top_y - DECK_THICK) - wall_base
	_box(Vector3(cx, wall_base + wh * 0.5, Z_SOUTH - 4.0), Vector3(w - 2.0, wh, 5.5), CONC_D)

func _build_railings(top_y: float) -> void:
	var w := X_MAX - X_MIN
	var cx := (X_MIN + X_MAX) * 0.5
	var rail_z := Z_NORTH + 0.45

	# Mureta baixa de concreto na borda norte (vista aberta acima de 0.42 m)
	_box(Vector3(cx, top_y + 0.22, rail_z), Vector3(w, 0.44, 0.52), CONC_L)
	# Corrimão metálico superior e intermediário
	_box(Vector3(cx, top_y + 1.24, rail_z), Vector3(w, 0.09, 0.14), STEEL)
	_box(Vector3(cx, top_y + 0.84, rail_z), Vector3(w, 0.06, 0.10), STEEL)
	# Postes verticais ao longo do parapeito norte
	var x := X_MIN + 0.5
	while x <= X_MAX - 0.4:
		_box(Vector3(x, top_y + 0.84, rail_z), Vector3(0.10, 0.84, 0.12), STEEL)
		x += 3.5

	# Muretas e corrimãos laterais (leste e oeste)
	for sx: float in [X_MIN + 0.35, X_MAX - 0.35]:
		var d := Z_SOUTH - Z_NORTH
		var cz := (Z_NORTH + Z_SOUTH) * 0.5
		_box(Vector3(sx, top_y + 0.22, cz), Vector3(0.52, 0.44, d), CONC_L)
		_box(Vector3(sx, top_y + 1.24, cz), Vector3(0.14, 0.09, d), STEEL)
		var z := Z_NORTH + 2.0
		while z <= Z_SOUTH - 1.5:
			_box(Vector3(sx, top_y + 0.84, z), Vector3(0.12, 0.84, 0.10), STEEL)
			z += 3.5

	# Totem vermelho discreto "Mirante" no canto oeste do terraço
	_box(Vector3(X_MIN + 2.2, top_y + 1.45, Z_NORTH + 2.0), Vector3(2.2, 2.9, 0.42), RED)
	_box(Vector3(X_MIN + 2.2, top_y + 2.15, Z_NORTH + 2.24), Vector3(1.65, 0.52, 0.08), Color("f7f2e8"))

func _build_benches_and_lamps(top_y: float) -> void:
	# Bancos minimalistas de concreto voltados para a vista do Centro/Anhangabaú
	for bx: float in [-176.0, -162.0, -141.0, -127.0]:
		var bz := Z_NORTH + 4.4
		_box(Vector3(bx, top_y + 0.26, bz), Vector3(4.6, 0.52, 1.05), CONC_L)
		_box(Vector3(bx - 1.9, top_y + 0.14, bz), Vector3(0.42, 0.28, 0.90), CONC_D)
		_box(Vector3(bx + 1.9, top_y + 0.14, bz), Vector3(0.42, 0.28, 0.90), CONC_D)

	# Postes baixos de luz quente no parapeito
	for lx: float in [-180.0, -165.0, -151.5, -138.0, -123.0]:
		_box(Vector3(lx, top_y + 1.65, Z_NORTH + 0.45), Vector3(0.14, 0.82, 0.14), STEEL)
		_box(Vector3(lx, top_y + 2.08, Z_NORTH + 0.45), Vector3(0.32, 0.16, 0.32), GLOW)

func _build_side_stairs(top_y: float) -> void:
	# Duas pequenas escadarias laterais externas (referência ao acesso do Mirante 9 de Julho)
	for side: float in [-1.0, 1.0]:
		var sx := (X_MIN - 1.7) if side < 0.0 else (X_MAX + 1.7)
		var ground_y := Relief.terrain(sx, Z_NORTH + 1.5)
		var drop := maxf(2.0, top_y - ground_y)
		var steps := maxi(4, ceili(drop / 0.65))
		for k in steps:
			var f := float(k + 1) / float(steps)
			var sy := top_y - drop * f
			var sz := Z_NORTH + 2.0 + f * 9.5
			var h := maxf(0.55, drop / steps + 0.2)
			_box(Vector3(sx, sy + h * 0.5, sz), Vector3(2.8, h, 1.35), CONC if k % 2 == 0 else CONC_D)

func _build_glass_panels(top_y: float) -> void:
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.55, 0.78, 0.90, 0.28)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.roughness = 0.08
	glass_mat.metallic = 0.2
	var mesh := BoxMesh.new()
	mesh.size = Vector3(X_MAX - X_MIN - 0.8, 0.76, 0.08)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = glass_mat
	node.position = Vector3((X_MIN + X_MAX) * 0.5, top_y + 0.82, Z_NORTH + 0.45)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = SEEN
	add_child(node)

func _commit() -> void:
	if _pts.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _pts
	arrays[Mesh.ARRAY_NORMAL] = _nrms
	arrays[Mesh.ARRAY_COLOR] = _cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _mat
	node.visibility_range_end = SEEN
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(node)

func _build_collisions(top_y: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	var w := X_MAX - X_MIN
	var d := Z_SOUTH - Z_NORTH
	var cx := (X_MIN + X_MAX) * 0.5
	var cz := (Z_NORTH + Z_SOUTH) * 0.5

	# Laje do mirante transitável
	_add_col_box(body, Vector3(cx, top_y - DECK_THICK * 0.5, cz), Vector3(w, DECK_THICK, d))
	# Guarda-corpos sólidos (impedem cair na encosta da Martins Fontes / 9 de Julho)
	_add_col_box(body, Vector3(cx, top_y + 0.65, Z_NORTH + 0.45), Vector3(w, 1.3, 0.55))
	for sx: float in [X_MIN + 0.35, X_MAX - 0.35]:
		_add_col_box(body, Vector3(sx, top_y + 0.65, cz), Vector3(0.55, 1.3, d))

func _add_col_box(body: StaticBody3D, pos: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	body.add_child(cs)
