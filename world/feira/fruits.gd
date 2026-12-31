extends RefCounted
## Single-source catalog of Fortnite-style fruit meshes.
## Each fruit type is created ONCE as a shared ArrayMesh and replicated across
## every stall via MultiMeshInstance3D at rest — and reused by individual
## RigidBody3D instances when knocked loose so every fruit flies independently!

const Textures = preload("textures.gd")

const TYPES := [
	"banana_bunch",
	"orange",
	"apple_red",
	"apple_green",
	"watermelon",
	"watermelon_slice",
	"pineapple",
	"mango",
	"papaya_half",
	"grape_purple",
	"grape_green",
	"strawberry",
	"peach",
]

# Physical radius (m), mass (kg), burst/juice splash color for each fruit type.
const SPECS := {
	"banana_bunch": {"radius": 0.22, "mass": 1.4, "color": Color("ffd828")},
	"orange": {"radius": 0.14, "mass": 0.6, "color": Color("ff8014")},
	"apple_red": {"radius": 0.13, "mass": 0.55, "color": Color("e8202c")},
	"apple_green": {"radius": 0.13, "mass": 0.55, "color": Color("68cf28")},
	"watermelon": {"radius": 0.26, "mass": 4.2, "color": Color("e82c42")},
	"watermelon_slice": {"radius": 0.22, "mass": 1.3, "color": Color("ff3048")},
	"pineapple": {"radius": 0.20, "mass": 2.1, "color": Color("ffb822")},
	"mango": {"radius": 0.15, "mass": 0.75, "color": Color("ff8e24")},
	"papaya_half": {"radius": 0.19, "mass": 1.1, "color": Color("ff6c1e")},
	"grape_purple": {"radius": 0.18, "mass": 0.7, "color": Color("7d24b8")},
	"grape_green": {"radius": 0.18, "mass": 0.7, "color": Color("82d432")},
	"strawberry": {"radius": 0.13, "mass": 0.45, "color": Color("ff2834")},
	"peach": {"radius": 0.13, "mass": 0.5, "color": Color("ff7a70")},
}

static var _meshes := {}
static var build_count := 0

static func clear_cache() -> void:
	_meshes.clear()
	build_count = 0

static func get_mesh(kind: String) -> ArrayMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var mesh: ArrayMesh
	match kind:
		"banana_bunch":
			mesh = _make_banana_bunch()
		"orange":
			mesh = _make_orange()
		"apple_red":
			mesh = _make_apple(Color("dc1e26"), Color("ff483a"))
		"apple_green":
			mesh = _make_apple(Color("4cb826"), Color("8de63a"))
		"watermelon":
			mesh = _make_watermelon()
		"watermelon_slice":
			mesh = _make_watermelon_slice()
		"pineapple":
			mesh = _make_pineapple()
		"mango":
			mesh = _make_mango()
		"papaya_half":
			mesh = _make_papaya_half()
		"grape_purple":
			mesh = _make_grape_bunch(Color("681ca3"), Color("9940d6"))
		"grape_green":
			mesh = _make_grape_bunch(Color("69b828"), Color("a6eb46"))
		"strawberry":
			mesh = _make_strawberry()
		"peach":
			mesh = _make_peach()
		_:
			mesh = _make_orange()
	_meshes[kind] = mesh
	build_count += 1
	return mesh

static func spec(kind: String) -> Dictionary:
	return SPECS.get(kind, SPECS["orange"])

# --- Geometry helpers --------------------------------------------------------

static func _add_prim(st: SurfaceTool, prim: PrimitiveMesh, xform: Transform3D, color: Color) -> void:
	var arrays := prim.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var nb := xform.basis.inverse().transposed()
	for i: int in idx:
		st.set_color(color)
		st.set_normal((nb * norms[i]).normalized())
		if i < uvs.size():
			st.set_uv(uvs[i])
		st.add_vertex(xform * verts[i])

static func _add_sphere(st: SurfaceTool, center: Vector3, radii: Vector3, color: Color, segs := 10, rings := 6, basis := Basis.IDENTITY) -> void:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	# Poucas faces: são centenas de frutas pequenas na feira.
	sm.radial_segments = maxi(5, roundi(segs * 0.7))
	sm.rings = maxi(3, roundi(rings * 0.6))
	_add_prim(st, sm, Transform3D(basis.scaled(radii), center), color)

static func _add_cyl(st: SurfaceTool, center: Vector3, r_bot: float, r_top: float, height: float, color: Color, segs := 7, basis := Basis.IDENTITY) -> void:
	var cm := CylinderMesh.new()
	cm.bottom_radius = r_bot
	cm.top_radius = r_top
	cm.height = height
	cm.radial_segments = segs
	cm.rings = 1
	_add_prim(st, cm, Transform3D(basis, center), color)

static func _add_leaf(st: SurfaceTool, base: Vector3, dir: Vector3, length: float, width: float, color: Color) -> void:
	var fwd := dir.normalized()
	var side := fwd.cross(Vector3.UP).normalized()
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT
	var up := side.cross(fwd).normalized()
	var p0 := base
	var p1 := base + fwd * (length * 0.48) + side * (width * 0.5) + up * (length * 0.14)
	var p2 := base + fwd * length + up * (length * 0.04)
	var p3 := base + fwd * (length * 0.48) - side * (width * 0.5) + up * (length * 0.14)
	for pair: Array in [[p0, Vector2(0.0, 0.5)], [p1, Vector2(0.5, 0.0)], [p2, Vector2(1.0, 0.5)], [p0, Vector2(0.0, 0.5)], [p2, Vector2(1.0, 0.5)], [p3, Vector2(0.5, 1.0)]]:
		st.set_color(color)
		st.set_normal(up)
		st.set_uv(pair[1])
		st.add_vertex(pair[0])

static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, ua := Vector2(0,0), ub := Vector2(1,0), uc := Vector2(1,1), ud := Vector2(0,1)) -> void:
	var n := (b - a).cross(c - a).normalized()
	for tri in [[a, ua, b, ub, c, uc], [a, ua, c, uc, d, ud]]:
		for k in 3:
			st.set_color(color)
			st.set_normal(n)
			st.set_uv(tri[k * 2 + 1])
			st.add_vertex(tri[k * 2])

static func _add_curved_banana(st: SurfaceTool, root_pos: Vector3, yaw: float, tilt: float) -> void:
	var yellow_a := Color("ffd420")
	var yellow_b := Color("ffe548")
	var tip_c := Color("4f3618")
	var segs := 4
	var sides := 5
	var rot := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)
	var rings_pts: Array = []
	for s in segs + 1:
		var t := float(s) / float(segs)
		var r := sin(t * PI) * 0.042 + 0.013
		if s == 0:
			r = 0.018
		elif s == segs:
			r = 0.011
		var cx := 0.0
		var cy := -t * 0.25
		var cz := sin(t * PI) * 0.075
		var ring: PackedVector3Array = []
		for k in sides:
			var a := TAU * float(k) / float(sides)
			var local := Vector3(cx + cos(a) * r * 0.92, cy, cz + sin(a) * r)
			ring.append(root_pos + rot * local)
		rings_pts.append(ring)
	for s in segs:
		var col := tip_c if (s == segs - 1) else (yellow_b if s % 2 == 0 else yellow_a)
		var r0: PackedVector3Array = rings_pts[s]
		var r1: PackedVector3Array = rings_pts[s + 1]
		for k in sides:
			var kn := (k + 1) % sides
			var a := r0[k]
			var b := r0[kn]
			var c := r1[kn]
			var d := r1[k]
			var n := (b - a).cross(d - a).normalized()
			for v: Vector3 in [a, b, c, a, c, d]:
				st.set_color(col)
				st.set_normal(n)
				st.add_vertex(v)

# --- Fruit builders (each called once!) --------------------------------------

static func _make_banana_bunch() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Stem crown
	_add_cyl(st, Vector3(0.0, 0.16, 0.0), 0.032, 0.022, 0.09, Color("6c8a28"), 6)
	# Fan of 5 chunky curved golden bananas
	var angles := [-0.62, -0.30, 0.0, 0.30, 0.62]
	var tilts := [0.22, 0.12, 0.06, 0.12, 0.22]
	for i in angles.size():
		var ox := (float(i) - 2.0) * 0.035
		_add_curved_banana(st, Vector3(ox, 0.12, 0.01 * absf(float(i) - 2.0)), angles[i] * 0.45, tilts[i])
	# Back pair for fullness from all camera angles
	_add_curved_banana(st, Vector3(-0.04, 0.11, -0.04), -0.35, -0.25)
	_add_curved_banana(st, Vector3(0.04, 0.11, -0.04), 0.35, -0.25)
	var mesh := st.commit()
	mesh.surface_set_material(0, Textures.mat("fruit_vertex"))
	return mesh

static func _make_orange() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_sphere(st, Vector3.ZERO, Vector3(0.135, 0.128, 0.135), Color("ff7f12"), 10, 7)
	_add_cyl(st, Vector3(0.0, 0.125, 0.0), 0.014, 0.010, 0.045, Color("4a6e22"), 5)
	_add_leaf(st, Vector3(0.0, 0.132, 0.0), Vector3(0.8, 0.35, 0.4), 0.11, 0.06, Color("38a832"))
	var mesh := st.commit()
	mesh.surface_set_material(0, Textures.mat("fruit_vertex"))
	return mesh

static func _make_apple(body_col: Color, hi_col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Plump apple with top/bottom silhouette via two overlapping ovals
	_add_sphere(st, Vector3(0.0, 0.01, 0.0), Vector3(0.122, 0.112, 0.122), body_col, 10, 7)
	_add_sphere(st, Vector3(0.03, 0.045, 0.03), Vector3(0.088, 0.072, 0.088), hi_col, 8, 5)
	# Stem & leaf
	_add_cyl(st, Vector3(0.0, 0.125, 0.0), 0.012, 0.008, 0.065, Color("5c3b1e"), 5, Basis(Vector3.BACK, 0.18))
	_add_leaf(st, Vector3(0.0, 0.138, 0.0), Vector3(0.9, 0.3, 0.25), 0.10, 0.055, Color("36a834"))
	var mesh := st.commit()
	mesh.surface_set_material(0, Textures.mat("fruit_vertex"))
	return mesh

static func _make_watermelon() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 14
	sm.rings = 8
	var b := Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3(0.24, 0.285, 0.23))
	_add_prim(st, sm, Transform3D(b, Vector3.ZERO), Color.WHITE)
	var mesh := st.commit()
	mesh.surface_set_material(0, Textures.mat("watermelon_rind"))
	return mesh

static func _make_watermelon_slice() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 8
	var r_out := 0.28
	var r_mid := 0.24
	var r_in := 0.22
	var half_t := 0.055
	var rind_c := Color("1f7529")
	var white_c := Color("f2f0e0")
	var flesh_c := Color("f0243c")
	var seed_c := Color("1a1717")
	for i in segs:
		var a0 := -PI * 0.5 + (float(i) / float(segs)) * PI * 0.85 - PI * 0.425 + PI * 0.5
		var a1 := -PI * 0.5 + (float(i + 1) / float(segs)) * PI * 0.85 - PI * 0.425 + PI * 0.5
		# Bottom crescent arc points (Y downward from apex at y=0.14)
		var p_in0 := Vector3(cos(a0) * r_in, 0.14 - sin(a0) * r_in, 0.0)
		var p_in1 := Vector3(cos(a1) * r_in, 0.14 - sin(a1) * r_in, 0.0)
		var p_m0 := Vector3(cos(a0) * r_mid, 0.14 - sin(a0) * r_mid, 0.0)
		var p_m1 := Vector3(cos(a1) * r_mid, 0.14 - sin(a1) * r_mid, 0.0)
		var p_o0 := Vector3(cos(a0) * r_out, 0.14 - sin(a0) * r_out, 0.0)
		var p_o1 := Vector3(cos(a1) * r_out, 0.14 - sin(a1) * r_out, 0.0)
		var apex := Vector3(0.0, 0.14, 0.0)
		for side: float in [-1.0, 1.0]:
			var z := side * half_t
			var n := Vector3(0, 0, side)
			# Red flesh triangle
			var verts_f := [apex + Vector3(0, 0, z), p_in1 + Vector3(0, 0, z), p_in0 + Vector3(0, 0, z)] if side > 0 else [apex + Vector3(0, 0, z), p_in0 + Vector3(0, 0, z), p_in1 + Vector3(0, 0, z)]
			for v: Vector3 in verts_f:
				st.set_color(flesh_c)
				st.set_normal(n)
				st.set_uv(Vector2(0.5, 0.5))
				st.add_vertex(v)
			# White pith strip
			if side > 0:
				_add_quad(st, p_in0 + Vector3(0,0,z), p_in1 + Vector3(0,0,z), p_m1 + Vector3(0,0,z), p_m0 + Vector3(0,0,z), white_c)
				_add_quad(st, p_m0 + Vector3(0,0,z), p_m1 + Vector3(0,0,z), p_o1 + Vector3(0,0,z), p_o0 + Vector3(0,0,z), rind_c)
			else:
				_add_quad(st, p_in1 + Vector3(0,0,z), p_in0 + Vector3(0,0,z), p_m0 + Vector3(0,0,z), p_m1 + Vector3(0,0,z), white_c)
				_add_quad(st, p_m1 + Vector3(0,0,z), p_m0 + Vector3(0,0,z), p_o0 + Vector3(0,0,z), p_o1 + Vector3(0,0,z), rind_c)
		# Outer curved rind band
		_add_quad(st, p_o0 + Vector3(0,0,-half_t), p_o1 + Vector3(0,0,-half_t), p_o1 + Vector3(0,0,half_t), p_o0 + Vector3(0,0,half_t), rind_c)
	# Flat dark seeds on both faces
	for seed_p: Vector2 in [Vector2(-0.10, -0.01), Vector2(0.0, -0.03), Vector2(0.10, -0.01), Vector2(-0.05, 0.05), Vector2(0.05, 0.05)]:
		for side: float in [-1.0, 1.0]:
			_add_sphere(st, Vector3(seed_p.x, seed_p.y, side * (half_t + 0.004)), Vector3(0.012, 0.018, 0.008), seed_c, 5, 4)
	var mesh := st.commit()
	mesh.surface_set_material(0, Textures.mat("fruit_vertex"))
	return mesh

static func _make_pineapple() -> ArrayMesh:
	var st_body := SurfaceTool.new()
	st_body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 12
	sm.rings = 7
	_add_prim(st_body, sm, Transform3D(Basis.IDENTITY.scaled(Vector3(0.155, 0.215, 0.155)), Vector3.ZERO), Color.WHITE)
	var mesh := st_body.commit()
	mesh.surface_set_material(0, Textures.mat("pineapple_body"))

	var st_crown := SurfaceTool.new()
	st_crown.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tier in 2:
		var count := 6 if tier == 0 else 5
		var base_y := 0.175 + float(tier) * 0.035
		var tilt := 0.72 if tier == 0 else 0.34
		var len_f := 0.22 if tier == 0 else 0.25
		var col := Color("2e8f2a") if tier == 0 else Color("52c238")
		for k in count:
			var a := TAU * (float(k) + float(tier) * 0.5) / float(count)
			var dir := Vector3(cos(a) * sin(tilt), cos(tilt), sin(a) * sin(tilt))
			_add_leaf(st_crown, Vector3(cos(a) * 0.03, base_y, sin(a) * 0.03), dir, len_f, 0.068, col)
	var arr := st_crown.commit_to_arrays()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(1, Textures.mat("fruit_vertex"))
	return mesh

static func _make_mango() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Plump tropical mango with colorful gradient lobes
	_add_sphere(st, Vector3(0.0, 0.0, 0.0), Vector3(0.115, 0.105, 0.165), Color("ffaa1c"), 10, 7)
	_add_sphere(st, Vector3(0.02, 0.025, 0.03), Vector3(0.095, 0.088, 0.125), Color("f23c28"), 8, 6)
	_add_sphere(st, Vector3(-0.025, -0.015, -0.065), Vector3(0.085, 0.082, 0.098), Color("6cb828"), 8, 5)
	_add_cyl(st, Vector3(0.0, 0.02, -0.155), 0.010, 0.007, 0.035, Color("4d3618"), 5, Basis(Vector3.RIGHT, PI * 0.5))
	var mesh := st.commit()
	mesh.surface_set_material(0, Textures.mat("fruit_vertex"))
	return mesh

static func _make_papaya_half() -> ArrayMesh:
	# Outer green-yellow boat shell
	var st_out := SurfaceTool.new()
	st_out.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 10
	var rings := 6
	var col_rind := Color("7ab024")
	for r in rings:
		var v0 := float(r) / float(rings) * PI
		var v1 := float(r + 1) / float(rings) * PI
		for s in segs:
			var u0 := float(s) / float(segs) * PI
			var u1 := float(s + 1) / float(segs) * PI
			var p00 := _papaya_pt(u0, v0)
			var p10 := _papaya_pt(u1, v0)
			var p11 := _papaya_pt(u1, v1)
			var p01 := _papaya_pt(u0, v1)
			_add_quad(st_out, p00, p01, p11, p10, col_rind)
	var mesh := st_out.commit()
	mesh.surface_set_material(0, Textures.mat("fruit_vertex"))

	# Flat bright orange cut face with black seed cavity texture
	var st_face := SurfaceTool.new()
	st_face.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fsegs := 14
	for s in fsegs:
		var a0 := TAU * float(s) / float(fsegs)
		var a1 := TAU * float(s + 1) / float(fsegs)
		var p0 := Vector3(cos(a0) * 0.135, 0.02, sin(a0) * 0.215)
		var p1 := Vector3(cos(a1) * 0.135, 0.02, sin(a1) * 0.215)
		var uv0 := Vector2(0.5 + cos(a0) * 0.48, 0.5 + sin(a0) * 0.48)
		var uv1 := Vector2(0.5 + cos(a1) * 0.48, 0.5 + sin(a1) * 0.48)
		st_face.set_color(Color.WHITE)
		st_face.set_normal(Vector3.UP)
		st_face.set_uv(Vector2(0.5, 0.5))
		st_face.add_vertex(Vector3(0.0, 0.02, 0.0))
		st_face.set_color(Color.WHITE)
		st_face.set_normal(Vector3.UP)
		st_face.set_uv(uv0)
		st_face.add_vertex(p0)
		st_face.set_color(Color.WHITE)
		st_face.set_normal(Vector3.UP)
		st_face.set_uv(uv1)
		st_face.add_vertex(p1)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st_face.commit_to_arrays())
	mesh.surface_set_material(1, Textures.mat("papaya_face"))
	return mesh

static func _papaya_pt(u: float, v: float) -> Vector3:
	# Lower half-ellipsoid boat (y <= 0.02)
	var x := cos(u) * sin(v) * 0.14
	var y := -sin(u) * sin(v) * 0.115 + 0.02
	var z := cos(v) * 0.22
	return Vector3(x, y, z)

static func _make_grape_bunch(dark_c: Color, light_c: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offsets := [
		Vector3(0.0, 0.06, 0.0),
		Vector3(-0.075, 0.05, 0.045),
		Vector3(0.075, 0.05, 0.045),
		Vector3(-0.07, 0.05, -0.05),
		Vector3(0.07, 0.05, -0.05),
		Vector3(0.0, 0.0, 0.07),
		Vector3(-0.065, -0.02, -0.015),
		Vector3(0.065, -0.02, -0.015),
		Vector3(0.0, -0.085, 0.015),
	]
	for i in offsets.size():
		_add_sphere(st, offsets[i], Vector3.ONE * 0.062, light_c if i % 2 == 0 else dark_c, 7, 5)
	_add_cyl(st, Vector3(0.0, 0.125, 0.0), 0.012, 0.008, 0.08, Color("5a4424"), 5)
	_add_leaf(st, Vector3(0.0, 0.135, 0.0), Vector3(0.85, 0.25, 0.35), 0.095, 0.065, Color("389c30"))
	var mesh := st.commit()
	mesh.surface_set_material(0, Textures.mat("fruit_vertex"))
	return mesh

static func _make_strawberry() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 9
	var rings := 6
	for r in rings:
		var v0 := float(r) / float(rings)
		var v1 := float(r + 1) / float(rings)
		var r0 := sin(v0 * PI * 0.92) * (1.0 - v0 * 0.48) * 0.145
		var r1 := sin(v1 * PI * 0.92) * (1.0 - v1 * 0.48) * 0.145
		var y0 := 0.11 - v0 * 0.23
		var y1 := 0.11 - v1 * 0.23
		for s in segs:
			var a0 := TAU * float(s) / float(segs)
			var a1 := TAU * float(s + 1) / float(segs)
			var p00 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
			var p10 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
			var p11 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
			var p01 := Vector3(cos(a0) * r1, y1, sin(a0) * r1)
			var u0 := float(s) / float(segs)
			var u1 := float(s + 1) / float(segs)
			_add_quad(st, p00, p01, p11, p10, Color.WHITE, Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v1), Vector2(u1, v0))
	var mesh := st.commit()
	mesh.surface_set_material(0, Textures.mat("strawberry_body"))

	var st_cap := SurfaceTool.new()
	st_cap.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 5:
		var a := TAU * float(k) / 5.0
		_add_leaf(st_cap, Vector3(0.0, 0.11, 0.0), Vector3(cos(a), 0.12, sin(a)), 0.10, 0.055, Color("2da830"))
	_add_cyl(st_cap, Vector3(0.0, 0.13, 0.0), 0.011, 0.008, 0.045, Color("3c6e22"), 5)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st_cap.commit_to_arrays())
	mesh.surface_set_material(1, Textures.mat("fruit_vertex"))
	return mesh

static func _make_peach() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_sphere(st, Vector3.ZERO, Vector3(0.118, 0.112, 0.115), Color("ff9e52"), 10, 7)
	_add_sphere(st, Vector3(0.03, 0.025, 0.032), Vector3(0.088, 0.085, 0.088), Color("f75a68"), 8, 5)
	_add_leaf(st, Vector3(0.0, 0.115, 0.0), Vector3(0.8, 0.35, 0.3), 0.085, 0.048, Color("3ca638"))
	var mesh := st.commit()
	mesh.surface_set_material(0, Textures.mat("fruit_vertex"))
	return mesh
