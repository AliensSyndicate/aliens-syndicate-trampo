extends RefCounted
## Eight detailed Fortnite-style destructible fruit stall blueprints modeled
## after the reference sheet:
##   1. banana_stall     - Green/white striped wooden A-frame stall + hanging & piled bananas
##   2. orange_tent      - Blue metal-frame pop-up tent + pyramid of oranges
##   3. apple_stall      - Red/white striped rounded awning wooden crate stall + 3 apple trays
##   4. watermelon_stall - Yellow tarp X-leg wooden trestle + watermelons & red slices
##   5. tropical_cart    - Turquoise push-cart, spoked wheels, red/cream umbrella + tropical fruits
##   6. berries_stall    - White/orange canopy, green/white striped skirt + 4 berry/grape crates
##   7. market_kiosk     - Teal corrugated roof wooden multi-shelf kiosk + mixed fruits
##   8. mixed_canopy     - Yellow/white striped canopy, blue skirt, 4 wicker baskets + mixed fruits
##
## Each blueprint returns:
##   - "radius": float collision reach
##   - "size": Vector3 overall bounding size
##   - "parts": Array[Dictionary] -> {mesh, offset, rot, size, mass, kind, color}
##   - "fruits": Array[Dictionary] -> {type, pos, rot, scale}
## Blueprints face local +Z (front/customers at +Z, vendor behind at -Z).

const Layout = preload("layout.gd")
const Textures = preload("textures.gd")

static var _cache := {}

static func clear_cache() -> void:
	_cache.clear()

static func get_blueprint(kind: String) -> Dictionary:
	if _cache.has(kind):
		return _cache[kind]
	var bp: Dictionary
	match kind:
		Layout.KIND_BANANA:
			bp = _build_banana_stall()
		Layout.KIND_ORANGE:
			bp = _build_orange_tent()
		Layout.KIND_APPLE:
			bp = _build_apple_stall()
		Layout.KIND_WATERMELON:
			bp = _build_watermelon_stall()
		Layout.KIND_TROPICAL:
			bp = _build_tropical_cart()
		Layout.KIND_BERRIES:
			bp = _build_berries_stall()
		Layout.KIND_KIOSK:
			bp = _build_market_kiosk()
		Layout.KIND_MIXED:
			bp = _build_mixed_canopy()
		_:
			bp = _build_banana_stall()
	_cache[kind] = bp
	return bp

# --- Mesh part helpers -------------------------------------------------------

static func _part(mesh: Mesh, offset: Vector3, size: Vector3, mass: float, kind: String, rot := Basis.IDENTITY) -> Dictionary:
	return {
		"mesh": mesh,
		"offset": offset,
		"rot": rot,
		"size": size,
		"mass": mass,
		"kind": kind,
	}

static func _box_mesh(size: Vector3, mat_key: String, uv_scale := Vector2.ONE) -> ArrayMesh:
	var bm := BoxMesh.new()
	bm.size = size
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := bm.get_mesh_arrays()
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	for i: int in a[Mesh.ARRAY_INDEX]:
		st.set_normal(norms[i])
		st.set_uv(uvs[i] * uv_scale)
		st.add_vertex(verts[i])
	var mesh := st.commit()
	mesh.surface_set_material(0, Textures.mat(mat_key))
	return mesh

static func _add_box_to(st: SurfaceTool, size: Vector3, pos: Vector3, rot := Basis.IDENTITY, uv_scale := Vector2.ONE) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	var a := bm.get_mesh_arrays()
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var xf := Transform3D(rot, pos)
	var nb := rot.inverse().transposed()
	for i: int in a[Mesh.ARRAY_INDEX]:
		st.set_normal((nb * norms[i]).normalized())
		st.set_uv(uvs[i] * uv_scale)
		st.add_vertex(xf * verts[i])

static func _add_cyl_to(st: SurfaceTool, r_bot: float, r_top: float, h: float, pos: Vector3, rot := Basis.IDENTITY, segs := 8) -> void:
	var cm := CylinderMesh.new()
	cm.bottom_radius = r_bot
	cm.top_radius = r_top
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	var a := cm.get_mesh_arrays()
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var xf := Transform3D(rot, pos)
	var nb := rot.inverse().transposed()
	for i: int in a[Mesh.ARRAY_INDEX]:
		st.set_normal((nb * norms[i]).normalized())
		st.set_uv(uvs[i])
		st.add_vertex(xf * verts[i])

static func _finish(st: SurfaceTool, mat_key: String) -> ArrayMesh:
	var mesh := st.commit()
	mesh.surface_set_material(0, Textures.mat(mat_key))
	return mesh

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua := Vector2(0,0), ub := Vector2(1,0), uc := Vector2(1,1), ud := Vector2(0,1)) -> void:
	var n := (b - a).cross(c - a).normalized()
	for tri in [[a, ua, b, ub, c, uc], [a, ua, c, uc, d, ud]]:
		for k in 3:
			st.set_normal(n)
			st.set_uv(tri[k * 2 + 1])
			st.add_vertex(tri[k * 2])

static func _pyramid_roof(width: float, depth: float, height: float, mat_key: String, valance_h := 0.24) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	var hd := depth * 0.5
	var apex := Vector3(0.0, height, 0.0)
	var c0 := Vector3(-hw, 0.0, hd)
	var c1 := Vector3(hw, 0.0, hd)
	var c2 := Vector3(hw, 0.0, -hd)
	var c3 := Vector3(-hw, 0.0, -hd)
	_quad(st, c0, c1, apex, apex, Vector2(0, 1), Vector2(1, 1), Vector2(0.5, 0), Vector2(0.5, 0))
	_quad(st, c1, c2, apex, apex, Vector2(0, 1), Vector2(1, 1), Vector2(0.5, 0), Vector2(0.5, 0))
	_quad(st, c2, c3, apex, apex, Vector2(0, 1), Vector2(1, 1), Vector2(0.5, 0), Vector2(0.5, 0))
	_quad(st, c3, c0, apex, apex, Vector2(0, 1), Vector2(1, 1), Vector2(0.5, 0), Vector2(0.5, 0))
	# Valance skirt flaps around the 4 eaves
	var d := Vector3(0, -valance_h, 0)
	_quad(st, c0 + d, c1 + d, c1, c0, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0.8), Vector2(0, 0.8))
	_quad(st, c1 + d, c2 + d, c2, c1, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0.8), Vector2(0, 0.8))
	_quad(st, c2 + d, c3 + d, c3, c2, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0.8), Vector2(0, 0.8))
	_quad(st, c3 + d, c0 + d, c0, c3, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0.8), Vector2(0, 0.8))
	return _finish(st, mat_key)

static func _gabled_awning(width: float, depth: float, peak_h: float, drop_h: float, mat_key: String, valance_h := 0.22) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	var hd := depth * 0.5
	var r0 := Vector3(-hw, peak_h, 0.0)
	var r1 := Vector3(hw, peak_h, 0.0)
	var f0 := Vector3(-hw, -drop_h, hd)
	var f1 := Vector3(hw, -drop_h, hd)
	var b0 := Vector3(-hw, -drop_h * 0.72, -hd)
	var b1 := Vector3(hw, -drop_h * 0.72, -hd)
	_quad(st, f0, f1, r1, r0, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
	_quad(st, b1, b0, r0, r1, Vector2(1, 1), Vector2(0, 1), Vector2(0, 0), Vector2(1, 0))
	# Side triangles
	_quad(st, b0, f0, r0, r0, Vector2(0, 1), Vector2(1, 1), Vector2(0.5, 0), Vector2(0.5, 0))
	_quad(st, f1, b1, r1, r1, Vector2(0, 1), Vector2(1, 1), Vector2(0.5, 0), Vector2(0.5, 0))
	# Front/back valances
	var dv := Vector3(0, -valance_h, 0)
	_quad(st, f0 + dv, f1 + dv, f1, f0, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0.78), Vector2(0, 0.78))
	_quad(st, b1 + dv, b0 + dv, b0, b1, Vector2(1, 1), Vector2(0, 1), Vector2(0, 0.78), Vector2(1, 0.78))
	return _finish(st, mat_key)

static func _curved_awning(width: float, depth: float, arch_h: float, mat_key: String, segs := 6) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	var hd := depth * 0.5
	for s in segs:
		var t0 := float(s) / float(segs)
		var t1 := float(s + 1) / float(segs)
		var z0 := lerpf(-hd, hd, t0)
		var z1 := lerpf(-hd, hd, t1)
		var y0 := sin(t0 * PI) * arch_h - t0 * 0.20
		var y1 := sin(t1 * PI) * arch_h - t1 * 0.20
		_quad(st, Vector3(-hw, y1, z1), Vector3(hw, y1, z1), Vector3(hw, y0, z0), Vector3(-hw, y0, z0),
			Vector2(0, t1), Vector2(1, t1), Vector2(1, t0), Vector2(0, t0))
	# Valance drop on front & back
	var fy := -0.20
	var by := 0.0
	_quad(st, Vector3(-hw, fy - 0.22, hd), Vector3(hw, fy - 0.22, hd), Vector3(hw, fy, hd), Vector3(-hw, fy, hd),
		Vector2(0, 1), Vector2(1, 1), Vector2(1, 0.75), Vector2(0, 0.75))
	_quad(st, Vector3(hw, by - 0.18, -hd), Vector3(-hw, by - 0.18, -hd), Vector3(-hw, by, -hd), Vector3(hw, by, -hd),
		Vector2(1, 1), Vector2(0, 1), Vector2(0, 0.75), Vector2(1, 0.75))
	return _finish(st, mat_key)

static func _tray_mesh(w: float, d: float, h: float, mat_key := "crate") -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall := 0.05
	_add_box_to(st, Vector3(w, 0.05, d), Vector3(0, 0.025, 0))
	_add_box_to(st, Vector3(w, h, wall), Vector3(0, h * 0.5, d * 0.5 - wall * 0.5))
	_add_box_to(st, Vector3(w, h, wall), Vector3(0, h * 0.5, -d * 0.5 + wall * 0.5))
	_add_box_to(st, Vector3(wall, h, d - wall * 2.0), Vector3(-w * 0.5 + wall * 0.5, h * 0.5, 0))
	_add_box_to(st, Vector3(wall, h, d - wall * 2.0), Vector3(w * 0.5 - wall * 0.5, h * 0.5, 0))
	return _finish(st, mat_key)

static func _basket_mesh(r_bot: float, r_top: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 12
	for s in segs:
		var a0 := TAU * float(s) / float(segs)
		var a1 := TAU * float(s + 1) / float(segs)
		var b0 := Vector3(cos(a0) * r_bot, 0.0, sin(a0) * r_bot)
		var b1 := Vector3(cos(a1) * r_bot, 0.0, sin(a1) * r_bot)
		var t0 := Vector3(cos(a0) * r_top, h, sin(a0) * r_top)
		var t1 := Vector3(cos(a1) * r_top, h, sin(a1) * r_top)
		_quad(st, b1, b0, t0, t1, Vector2(float(s) / segs, 1), Vector2(float(s + 1) / segs, 1), Vector2(float(s + 1) / segs, 0), Vector2(float(s) / segs, 0))
		# Inner rim thickness
		var ti0 := Vector3(cos(a0) * (r_top - 0.04), h - 0.02, sin(a0) * (r_top - 0.04))
		var ti1 := Vector3(cos(a1) * (r_top - 0.04), h - 0.02, sin(a1) * (r_top - 0.04))
		_quad(st, t1, t0, ti0, ti1)
	_add_cyl_to(st, r_bot * 0.96, r_bot * 0.96, 0.04, Vector3(0, 0.02, 0), Basis.IDENTITY, segs)
	return _finish(st, "wicker")

static func _wheel_mesh(radius: float, thickness := 0.10) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 14
	var inner_r := radius * 0.80
	for s in segs:
		var a0 := TAU * float(s) / float(segs)
		var a1 := TAU * float(s + 1) / float(segs)
		var mid := (a0 + a1) * 0.5
		var seg_len := 2.0 * radius * sin(PI / float(segs)) + 0.02
		var p := Vector3(0.0, cos(mid) * (radius + inner_r) * 0.5, sin(mid) * (radius + inner_r) * 0.5)
		var rot := Basis(Vector3.RIGHT, mid)
		_add_box_to(st, Vector3(thickness, radius - inner_r, seg_len), p, rot)
	# Hub & 6 spokes
	_add_cyl_to(st, radius * 0.18, radius * 0.18, thickness + 0.05, Vector3.ZERO, Basis(Vector3.BACK, PI * 0.5), 8)
	for k in 6:
		var a := PI * float(k) / 6.0
		_add_box_to(st, Vector3(thickness * 0.65, radius * 1.65, 0.055), Vector3.ZERO, Basis(Vector3.RIGHT, a))
	return _finish(st, "wood_dark")

static func _umbrella_mesh(radius: float, panels := 8) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_red := SurfaceTool.new()
	var st_cream := SurfaceTool.new()
	st_red.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_cream.begin(Mesh.PRIMITIVE_TRIANGLES)
	var apex := Vector3(0.0, 0.62, 0.0)
	for k in panels:
		var a0 := TAU * float(k) / float(panels)
		var a1 := TAU * float(k + 1) / float(panels)
		var am := (a0 + a1) * 0.5
		var st := st_red if k % 2 == 0 else st_cream
		var p0 := Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var p1 := Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		var pm := Vector3(cos(am) * radius * 0.62, 0.34, sin(am) * radius * 0.62)
		_quad(st, p0, p1, pm, pm)
		_quad(st, p0, pm, apex, apex)
		_quad(st, pm, p1, apex, apex)
		# Scalloped valance flap
		var d := Vector3(0, -0.22, 0)
		var dm := Vector3(cos(am) * radius * 1.01, -0.28, sin(am) * radius * 1.01)
		_quad(st, p0 + d, dm, p1, p0)
		_quad(st, dm, p1 + d, p1, p1)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st_red.commit_to_arrays())
	mesh.surface_set_material(0, Textures.mat("fabric_red"))
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st_cream.commit_to_arrays())
	mesh.surface_set_material(1, Textures.mat("fabric_cream"))
	return mesh

static func _fruit(type: String, pos: Vector3, rot := Basis.IDENTITY, sc := 1.0) -> Dictionary:
	return {"type": type, "pos": pos, "rot": rot, "scale": sc}

static func _metal_frame_posts(parts: Array, hw: float, hd: float, h: float, mat_key := "metal") -> void:
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_add_cyl_to(st, 0.055, 0.055, h, Vector3.ZERO, Basis.IDENTITY, 8)
			_add_box_to(st, Vector3(0.20, 0.06, 0.20), Vector3(0, -h * 0.5 + 0.03, 0))
			parts.append(_part(_finish(st, mat_key), Vector3(sx * hw, h * 0.5, sz * hd), Vector3(0.18, h, 0.18), 6.0, "post"))

# --- 1. Banana Stall (Green/white striped wooden A-frame) --------------------

static func _build_banana_stall() -> Dictionary:
	var parts: Array = []
	var fruits: Array = []
	# Striped green & white gabled awning roof
	parts.append(_part(_gabled_awning(3.2, 2.0, 0.62, 0.18, "awning_green", 0.24), Vector3(0, 2.48, 0), Vector3(3.2, 0.85, 2.0), 16.0, "roof"))
	# Crossbeam for hanging bananas
	parts.append(_part(_box_mesh(Vector3(2.85, 0.12, 0.12), "wood_dark"), Vector3(0, 2.04, 0.25), Vector3(2.85, 0.12, 0.12), 5.0, "beam"))
	# Left and right rustic A-frame wood legs
	for sx: float in [-1.0, 1.0]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_box_to(st, Vector3(0.14, 2.45, 0.14), Vector3(0, 0, 0.62), Basis(Vector3.RIGHT, 0.12))
		_add_box_to(st, Vector3(0.14, 2.45, 0.14), Vector3(0, 0, -0.62), Basis(Vector3.RIGHT, -0.12))
		_add_box_to(st, Vector3(0.12, 0.12, 1.45), Vector3(0, -0.25, 0))
		_add_box_to(st, Vector3(0.12, 0.12, 1.58), Vector3(0, -0.95, 0))
		parts.append(_part(_finish(st, "wood"), Vector3(sx * 1.28, 1.18, 0), Vector3(0.28, 2.36, 1.5), 11.0, "post"))
	# Slanted wooden counter box
	parts.append(_part(_box_mesh(Vector3(2.65, 0.52, 1.38), "wood_dark"), Vector3(0, 0.72, 0.02), Vector3(2.65, 0.52, 1.38), 22.0, "counter"))
	parts.append(_part(_tray_mesh(2.72, 1.48, 0.22, "wood"), Vector3(0, 1.02, 0.06), Vector3(2.72, 0.25, 1.48), 10.0, "crate", Basis(Vector3.RIGHT, 0.16)))

	# 3 hanging banana bunches from the crossbeam!
	for hx: float in [-0.78, 0.0, 0.78]:
		fruits.append(_fruit("banana_bunch", Vector3(hx, 1.82, 0.30), Basis(Vector3.UP, hx * 0.6), 1.38))
	# Dense rows of golden banana bunches piled richly across the slanted counter!
	for rz in 3:
		var z := -0.35 + float(rz) * 0.42
		var y := 1.36 - float(rz) * 0.055
		for cx in 5:
			var x := -0.98 + float(cx) * 0.49 + (0.10 if rz == 1 else 0.0)
			fruits.append(_fruit("banana_bunch", Vector3(x, y, z), Basis(Vector3.UP, float(cx + rz) * 0.75) * Basis(Vector3.RIGHT, 0.85), 1.24))
	return {"radius": 1.65, "size": Vector3(3.2, 3.1, 2.0), "parts": parts, "fruits": fruits}

# --- 2. Orange Tent (Blue metal-frame pop-up tent) --------------------------

static func _build_orange_tent() -> Dictionary:
	var parts: Array = []
	var fruits: Array = []
	parts.append(_part(_pyramid_roof(2.95, 2.65, 0.92, "fabric_blue", 0.26), Vector3(0, 2.38, 0), Vector3(2.95, 1.15, 2.65), 14.0, "roof"))
	_metal_frame_posts(parts, 1.26, 1.12, 2.38, "metal")
	# Blue fabric skirt around the bottom bin
	parts.append(_part(_box_mesh(Vector3(2.48, 0.96, 2.18), "fabric_blue"), Vector3(0, 0.56, 0), Vector3(2.48, 0.96, 2.18), 18.0, "skirt"))
	parts.append(_part(_box_mesh(Vector3(2.58, 0.14, 2.28), "metal_dark"), Vector3(0, 1.06, 0), Vector3(2.58, 0.14, 2.28), 12.0, "counter"))

	# Big juicy pyramid mound of oranges!
	var layers := [[0, 6, 4, 1.22], [1, 5, 3, 1.42], [2, 3, 2, 1.62]]
	for l: Array in layers:
		var nx: int = l[1]
		var nz: int = l[2]
		var y: float = l[3]
		for ix in nx:
			for iz in nz:
				var fx := (float(ix) - float(nx - 1) * 0.5) * 0.31
				var fz := (float(iz) - float(nz - 1) * 0.5) * 0.31
				fruits.append(_fruit("orange", Vector3(fx, y, fz), Basis(Vector3.UP, float(ix * 3 + iz) * 1.1), 1.18))
	fruits.append(_fruit("orange", Vector3(0.0, 1.80, 0.0), Basis.IDENTITY, 1.22))
	return {"radius": 1.60, "size": Vector3(2.95, 3.3, 2.65), "parts": parts, "fruits": fruits}

# --- 3. Apple Stall (Red/white striped rounded awning, wooden planks) --------

static func _build_apple_stall() -> Dictionary:
	var parts: Array = []
	var fruits: Array = []
	parts.append(_part(_curved_awning(3.1, 2.0, 0.56, "awning_red", 6), Vector3(0, 2.48, 0.08), Vector3(3.1, 0.80, 2.0), 15.0, "roof"))
	# 4 warm wooden posts
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			parts.append(_part(_box_mesh(Vector3(0.16, 2.44, 0.16), "wood_warm"), Vector3(sx * 1.32, 1.22, sz * 0.72), Vector3(0.16, 2.44, 0.16), 7.0, "post"))
	# Plank counter base
	parts.append(_part(_box_mesh(Vector3(2.82, 1.08, 1.56), "wood_warm", Vector2(1.4, 1.2)), Vector3(0, 0.54, 0), Vector3(2.82, 1.08, 1.56), 28.0, "counter"))
	# 3 slanted wooden apple trays
	for t in 3:
		var tx := (float(t) - 1.0) * 0.90
		parts.append(_part(_tray_mesh(0.84, 1.36, 0.16, "crate"), Vector3(tx, 1.20, 0.06), Vector3(0.84, 0.20, 1.36), 6.0, "crate", Basis(Vector3.RIGHT, 0.26)))
		for rz in 4:
			for cx in 3:
				var ax := tx + (float(cx) - 1.0) * 0.24
				var az := -0.34 + float(rz) * 0.26
				var ay := 1.41 - float(rz) * 0.07 + (0.04 if (cx == 1 and rz in [1, 2]) else 0.0)
				fruits.append(_fruit("apple_red", Vector3(ax, ay, az), Basis(Vector3.UP, float(cx + rz + t) * 1.3), 1.08))
	return {"radius": 1.62, "size": Vector3(3.1, 3.05, 2.0), "parts": parts, "fruits": fruits}

# --- 4. Watermelon Stall (Yellow tarp, X-leg rustic trestle + red slices) ----

static func _build_watermelon_stall() -> Dictionary:
	var parts: Array = []
	var fruits: Array = []
	parts.append(_part(_gabled_awning(3.15, 2.05, 0.54, 0.18, "fabric_yellow", 0.20), Vector3(0, 2.46, 0), Vector3(3.15, 0.78, 2.05), 14.0, "roof"))
	# Rear support posts
	for sx: float in [-1.0, 1.0]:
		parts.append(_part(_box_mesh(Vector3(0.16, 2.38, 0.16), "wood"), Vector3(sx * 1.30, 1.22, -0.70), Vector3(0.16, 2.38, 0.16), 8.0, "post"))
	# X-leg rustic wooden trestle sides
	for sx: float in [-1.0, 1.0]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_box_to(st, Vector3(0.14, 1.26, 0.14), Vector3.ZERO, Basis(Vector3.RIGHT, 0.62))
		_add_box_to(st, Vector3(0.14, 1.26, 0.14), Vector3.ZERO, Basis(Vector3.RIGHT, -0.62))
		_add_box_to(st, Vector3(0.12, 0.12, 1.35), Vector3(0, -0.18, 0))
		parts.append(_part(_finish(st, "wood"), Vector3(sx * 1.18, 0.54, 0.04), Vector3(0.28, 1.08, 1.38), 10.0, "post"))
	# Deep wooden bin table
	parts.append(_part(_tray_mesh(2.86, 1.62, 0.26, "wood"), Vector3(0, 1.02, 0.04), Vector3(2.86, 0.26, 1.62), 20.0, "counter"))

	# Stacked plump striped watermelons!
	var bot_row := [[-0.90, -0.25], [-0.30, -0.28], [0.30, -0.26], [0.90, -0.24], [-0.82, 0.30], [0.0, 0.28], [0.82, 0.30]]
	for p: Array in bot_row:
		fruits.append(_fruit("watermelon", Vector3(p[0], 1.28, p[1]), Basis(Vector3.UP, float(p[0]) * 1.4), 1.08))
	var top_row := [[-0.58, -0.12], [0.02, -0.14], [0.62, -0.10], [-0.28, 0.18]]
	for p: Array in top_row:
		fruits.append(_fruit("watermelon", Vector3(p[0], 1.68, p[1]), Basis(Vector3.UP, float(p[0]) * 2.1) * Basis(Vector3.BACK, 0.18), 1.02))
	# Two iconic juicy red watermelon slices right in front!
	fruits.append(_fruit("watermelon_slice", Vector3(-0.46, 1.34, 0.62), Basis(Vector3.UP, 0.18) * Basis(Vector3.RIGHT, -0.25), 1.25))
	fruits.append(_fruit("watermelon_slice", Vector3(0.46, 1.34, 0.62), Basis(Vector3.UP, -0.22) * Basis(Vector3.RIGHT, -0.25), 1.25))
	return {"radius": 1.62, "size": Vector3(3.15, 3.0, 2.05), "parts": parts, "fruits": fruits}

# --- 5. Tropical Cart (Turquoise cart, spoked wheels, red/cream umbrella) ----

static func _build_tropical_cart() -> Dictionary:
	var parts: Array = []
	var fruits: Array = []
	# Scalloped red & cream umbrella
	parts.append(_part(_umbrella_mesh(1.62, 8), Vector3(0, 2.18, 0), Vector3(3.1, 0.90, 3.1), 9.0, "roof"))
	# Umbrella pole
	var st_pole := SurfaceTool.new()
	st_pole.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl_to(st_pole, 0.055, 0.05, 1.45, Vector3.ZERO, Basis.IDENTITY, 8)
	parts.append(_part(_finish(st_pole, "wood"), Vector3(0, 1.56, 0), Vector3(0.12, 1.45, 0.12), 4.0, "post"))
	# Turquoise wooden push-cart bed
	parts.append(_part(_box_mesh(Vector3(2.42, 0.56, 1.36), "wood_teal"), Vector3(0, 0.72, 0), Vector3(2.42, 0.56, 1.36), 24.0, "counter"))
	parts.append(_part(_tray_mesh(2.50, 1.46, 0.18, "wood_teal"), Vector3(0, 0.98, 0), Vector3(2.50, 0.18, 1.46), 8.0, "crate"))
	# Two big spoked wooden wheels (left & right roll away independently!)
	for sx: float in [-1.0, 1.0]:
		parts.append(_part(_wheel_mesh(0.46, 0.11), Vector3(sx * 0.68, 0.46, 0.74), Vector3(0.12, 0.92, 0.92), 8.0, "wheel", Basis(Vector3.UP, PI * 0.5)))
	# Rear wooden stand legs & push handles
	for sz: float in [-0.46, 0.46]:
		parts.append(_part(_box_mesh(Vector3(0.12, 0.52, 0.12), "wood_teal"), Vector3(0.95, 0.26, sz), Vector3(0.12, 0.52, 0.12), 3.0, "post"))
		parts.append(_part(_box_mesh(Vector3(0.58, 0.09, 0.09), "wood"), Vector3(1.42, 0.92, sz), Vector3(0.58, 0.09, 0.09), 2.5, "handle", Basis(Vector3.BACK, 0.22)))

	# Tropical fruit abundance!
	# 4 spiky pineapples on the left
	for p: Array in [[-0.88, -0.25], [-0.52, -0.22], [-0.82, 0.18], [-0.45, 0.22]]:
		fruits.append(_fruit("pineapple", Vector3(p[0], 1.24, p[1]), Basis(Vector3.UP, float(p[0]) * 2.0), 1.12))
	# 4 banana bunches in the center-back
	for p: Array in [[-0.10, -0.28], [0.28, -0.22], [0.08, 0.02], [0.46, -0.04]]:
		fruits.append(_fruit("banana_bunch", Vector3(p[0], 1.24, p[1]), Basis(Vector3.UP, float(p[0]) * 2.5) * Basis(Vector3.RIGHT, 0.55), 1.12))
	# 4 halved bright orange papayas right in front!
	for p: Array in [[0.22, 0.36], [0.58, 0.34], [0.88, 0.20], [0.76, -0.18]]:
		fruits.append(_fruit("papaya_half", Vector3(p[0], 1.14, p[1]), Basis(Vector3.UP, 0.4 + float(p[0])) * Basis(Vector3.RIGHT, 0.48), 1.08))
	# Plump tropical mangoes filling the front-left & middle
	for p: Array in [[-0.78, 0.42], [-0.48, 0.44], [-0.18, 0.40], [-0.18, 0.16], [0.16, 0.20], [0.92, -0.25], [0.58, -0.32]]:
		fruits.append(_fruit("mango", Vector3(p[0], 1.16, p[1]), Basis(Vector3.UP, float(p[0]) * 3.1 + float(p[1]) * 2.0), 1.16))
	return {"radius": 1.65, "size": Vector3(3.1, 2.85, 3.1), "parts": parts, "fruits": fruits}

# --- 6. Berries & Grapes Stall (White/orange canopy, green/white skirt) ------

static func _build_berries_stall() -> Dictionary:
	var parts: Array = []
	var fruits: Array = []
	parts.append(_part(_gabled_awning(3.10, 2.00, 0.50, 0.16, "awning_orange", 0.24), Vector3(0, 2.42, 0), Vector3(3.10, 0.72, 2.00), 13.0, "roof"))
	_metal_frame_posts(parts, 1.32, 0.76, 2.40, "metal")
	# Green & white horizontal striped fabric skirt
	parts.append(_part(_box_mesh(Vector3(2.68, 0.92, 1.50), "skirt_green_stripe"), Vector3(0, 0.48, 0), Vector3(2.68, 0.92, 1.50), 18.0, "skirt"))
	# 4 slanted wooden crates: purple grapes, green grapes, strawberries, peaches!
	var crate_types := ["grape_purple", "grape_green", "strawberry", "peach"]
	for c in 4:
		var cx := (float(c) - 1.5) * 0.68
		parts.append(_part(_tray_mesh(0.64, 1.24, 0.16, "crate"), Vector3(cx, 1.10, 0.06), Vector3(0.64, 0.18, 1.24), 5.0, "crate", Basis(Vector3.RIGHT, 0.30)))
		var ftype: String = crate_types[c]
		for rz in 4:
			for ix in 2:
				var fx := cx + (float(ix) - 0.5) * 0.24
				var fz := -0.34 + float(rz) * 0.26
				var fy := 1.32 - float(rz) * 0.075
				fruits.append(_fruit(ftype, Vector3(fx, fy, fz), Basis(Vector3.UP, float(ix + rz + c) * 1.4), 1.05))
	return {"radius": 1.60, "size": Vector3(3.1, 2.95, 2.0), "parts": parts, "fruits": fruits}

# --- 7. Market Kiosk (Teal corrugated roof, wooden multi-shelf kiosk) --------

static func _build_market_kiosk() -> Dictionary:
	var parts: Array = []
	var fruits: Array = []
	# Teal corrugated metal roof (raised cleanly above rear/side walls so zero clip!)
	parts.append(_part(_box_mesh(Vector3(3.18, 0.14, 2.24), "roof_teal", Vector2(1.0, 1.0)), Vector3(0, 2.52, 0.08), Vector3(3.18, 0.16, 2.24), 18.0, "roof", Basis(Vector3.RIGHT, 0.22)))
	# Rear & side timber walls
	parts.append(_part(_box_mesh(Vector3(2.80, 2.28, 0.18), "wood_dark"), Vector3(0, 1.14, -0.78), Vector3(2.80, 2.28, 0.18), 22.0, "counter"))
	for sx: float in [-1.0, 1.0]:
		parts.append(_part(_box_mesh(Vector3(0.18, 2.16, 1.56), "wood"), Vector3(sx * 1.32, 1.08, -0.02), Vector3(0.18, 2.16, 1.56), 14.0, "post"))
	# Lower wooden counter box & shelf
	parts.append(_part(_box_mesh(Vector3(2.58, 0.50, 1.38), "wood_dark"), Vector3(0, 0.25, 0.05), Vector3(2.58, 0.50, 1.38), 20.0, "counter"))
	# Upper slanted display shelf
	parts.append(_part(_tray_mesh(2.56, 0.96, 0.14, "wood"), Vector3(0, 1.30, -0.08), Vector3(2.56, 0.18, 0.96), 9.0, "crate", Basis(Vector3.RIGHT, 0.30)))
	# Lower display shelf
	parts.append(_part(_tray_mesh(2.56, 0.92, 0.12, "wood"), Vector3(0, 0.58, 0.28), Vector3(2.56, 0.16, 0.92), 8.0, "crate"))

	# Top shelf: oranges (left), green apples (center), red apples (right)
	for sec in 3:
		var sx_base := (float(sec) - 1.0) * 0.82
		var ftype: String = ["orange", "apple_green", "apple_red"][sec]
		for rz in 3:
			for cx in 3:
				var fx := sx_base + (float(cx) - 1.0) * 0.22
				var fz := -0.32 + float(rz) * 0.24
				var fy := 1.52 - float(rz) * 0.075
				fruits.append(_fruit(ftype, Vector3(fx, fy, fz), Basis(Vector3.UP, float(cx + rz + sec) * 1.2), 1.04))
	# Lower bay: 3 striped watermelons (left) + 4 spiky pineapples (right)
	for wp: Array in [[-0.90, 0.22], [-0.38, 0.34], [-0.66, -0.10]]:
		fruits.append(_fruit("watermelon", Vector3(wp[0], 0.82, wp[1]), Basis(Vector3.UP, float(wp[0]) * 1.7), 1.02))
	for pp: Array in [[0.24, 0.28], [0.58, 0.28], [0.92, 0.28], [0.58, -0.08]]:
		fruits.append(_fruit("pineapple", Vector3(pp[0], 0.84, pp[1]), Basis(Vector3.UP, float(pp[0]) * 2.2), 1.08))
	return {"radius": 1.65, "size": Vector3(3.18, 2.9, 2.18), "parts": parts, "fruits": fruits}

# --- 8. Mixed Canopy (Yellow/white striped canopy, blue skirt, wicker baskets)

static func _build_mixed_canopy() -> Dictionary:
	var parts: Array = []
	var fruits: Array = []
	parts.append(_part(_pyramid_roof(3.05, 2.55, 0.90, "awning_yellow", 0.24), Vector3(0, 2.38, 0), Vector3(3.05, 1.12, 2.55), 14.0, "roof"))
	_metal_frame_posts(parts, 1.30, 1.05, 2.38, "yellow_pole")
	# Royal blue fabric skirt & table top
	parts.append(_part(_box_mesh(Vector3(2.54, 0.94, 1.98), "fabric_royal"), Vector3(0, 0.48, 0), Vector3(2.54, 0.94, 1.98), 18.0, "skirt"))
	parts.append(_part(_box_mesh(Vector3(2.64, 0.10, 2.08), "wood"), Vector3(0, 0.98, 0), Vector3(2.64, 0.10, 2.08), 12.0, "counter"))

	# 4 woven wicker baskets holding colorful mixed fruits!
	var bx_list := [-0.92, -0.32, 0.32, 0.92]
	var bz_list := [0.16, -0.08, 0.18, -0.06]
	for b in 4:
		var bx: float = bx_list[b]
		var bz: float = bz_list[b]
		parts.append(_part(_basket_mesh(0.28, 0.36, 0.32), Vector3(bx, 1.02, bz), Vector3(0.72, 0.32, 0.72), 4.0, "basket"))
	# Basket 0: Golden bananas
	fruits.append(_fruit("banana_bunch", Vector3(-0.92, 1.36, 0.16), Basis(Vector3.UP, 0.4) * Basis(Vector3.RIGHT, 0.45), 1.18))
	fruits.append(_fruit("banana_bunch", Vector3(-0.80, 1.38, 0.04), Basis(Vector3.UP, -0.6) * Basis(Vector3.RIGHT, 0.50), 1.12))
	# Basket 1: Purple grapes + oranges
	for gp: Array in [[-0.44, -0.14], [-0.20, -0.12], [-0.32, 0.06], [-0.32, -0.24]]:
		fruits.append(_fruit("grape_purple", Vector3(gp[0], 1.34, gp[1]), Basis(Vector3.UP, float(gp[0]) * 3.0), 1.10))
	# Basket 2: Green apples/limes
	for ap: Array in [[0.20, 0.12], [0.44, 0.12], [0.32, 0.30], [0.32, 0.0], [0.32, 0.20]]:
		fruits.append(_fruit("apple_green", Vector3(ap[0], 1.34 + (0.09 if ap[1] == 0.20 else 0.0), ap[1]), Basis.IDENTITY, 1.08))
	# Basket 3: Red apples
	for rp: Array in [[0.80, -0.12], [1.04, -0.12], [0.92, 0.08], [0.92, -0.22], [0.92, -0.06]]:
		fruits.append(_fruit("apple_red", Vector3(rp[0], 1.34 + (0.09 if rp[1] == -0.06 else 0.0), rp[1]), Basis.IDENTITY, 1.08))
	# Two bright halved papayas sitting right in front between the baskets!
	fruits.append(_fruit("papaya_half", Vector3(-0.46, 1.24, 0.56), Basis(Vector3.UP, 0.35) * Basis(Vector3.RIGHT, 0.58), 1.22))
	fruits.append(_fruit("papaya_half", Vector3(0.08, 1.24, 0.58), Basis(Vector3.UP, -0.45) * Basis(Vector3.RIGHT, 0.58), 1.22))
	# Extra bananas peeking right at the corner
	fruits.append(_fruit("banana_bunch", Vector3(-0.18, 1.32, -0.42), Basis(Vector3.UP, 1.2) * Basis(Vector3.RIGHT, 0.5), 1.08))
	return {"radius": 1.60, "size": Vector3(3.05, 3.28, 2.55), "parts": parts, "fruits": fruits}
