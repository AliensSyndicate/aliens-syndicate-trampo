extends RefCounted
# Corta o desenho de um objeto em pedaços. Parado, o objeto continua sendo a malha
# inteira, então não há linha de corte; os pedaços só existem depois da batida e,
# juntos, no lugar, são exatamente o mesmo desenho.

# Malha já cortada -> pedaços, para quem se repete pela cidade.
static var _cache := {}
const CACHE := 160

# [{mesh, center, size}] da malha, cada pedaço centrado em `center`. `paint` é o
# material que o nó põe por cima, se puser.
static func cut(mesh: Mesh, paint: Material = null) -> Array:
	var key := [mesh.get_instance_id(), paint.get_instance_id() if paint else 0]
	if _cache.has(key):
		return _cache[key]
	var bits: Array = [_read(mesh)]
	var longest := _longest(bits[0])
	var wanted := 1 if longest < 0.6 else (3 if longest < 1.5 else (5 if longest < 4.0 else 8))
	var random := RandomNumberGenerator.new()
	random.seed = hash([mesh.get_surface_count(), longest])
	var closed := []
	for s in mesh.get_surface_count():
		closed.append(_closes(paint if paint else mesh.surface_get_material(s)))
	while bits.size() < wanted:
		var best := 0
		for i in bits.size():
			if _longest(bits[i]) > _longest(bits[best]):
				best = i
		var halves := _split(bits[best], closed, random)
		if halves.is_empty():
			break
		bits[best] = halves[0]
		bits.append(halves[1])
	var out := []
	for bit: Array in bits:
		var box := _bounds(bit)
		var center := box.get_center()
		var piece := ArrayMesh.new()
		for s in bit.size():
			var verts: Array = bit[s]
			if verts.is_empty():
				continue
			piece.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays(verts, center))
			piece.surface_set_material(piece.get_surface_count() - 1, mesh.surface_get_material(s))
		if piece.get_surface_count() > 0:
			out.append({mesh=piece, center=center, size=box.size})
	if _cache.size() >= CACHE:
		_cache.erase(_cache.keys()[0])
	_cache[key] = out
	return out

# Folhas recortadas por textura ou shader próprio não ganham tampa no corte.
static func _closes(material: Material) -> bool:
	var plain := material as BaseMaterial3D
	return material == null or (plain != null and plain.albedo_texture == null \
			and plain.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)

# Uma lista de vértices por superfície, de três em três:
# [posição, normal, cor, uv, uv2], com null no que a malha não tem.
static func _read(mesh: Mesh) -> Array:
	var out := []
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var points: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var verts := []
		for k in (index.size() if not index.is_empty() else points.size()):
			var i: int = index[k] if not index.is_empty() else k
			verts.append([points[i],
					arr[Mesh.ARRAY_NORMAL][i] if arr[Mesh.ARRAY_NORMAL] != null else null,
					arr[Mesh.ARRAY_COLOR][i] if arr[Mesh.ARRAY_COLOR] != null else null,
					arr[Mesh.ARRAY_TEX_UV][i] if arr[Mesh.ARRAY_TEX_UV] != null else null,
					arr[Mesh.ARRAY_TEX_UV2][i] if arr[Mesh.ARRAY_TEX_UV2] != null else null])
		out.append(verts)
	return out

static func _arrays(verts: Array, center: Vector3) -> Array:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	var points := PackedVector3Array()
	for v: Array in verts:
		points.append(v[0] - center)
	arr[Mesh.ARRAY_VERTEX] = points
	var kinds := [[1, Mesh.ARRAY_NORMAL, PackedVector3Array()], [2, Mesh.ARRAY_COLOR, PackedColorArray()],
			[3, Mesh.ARRAY_TEX_UV, PackedVector2Array()], [4, Mesh.ARRAY_TEX_UV2, PackedVector2Array()]]
	for kind: Array in kinds:
		var at: int = kind[0]
		if verts[0][at] == null:
			continue
		var list = kind[2]
		for v: Array in verts:
			list.append(v[at])
		arr[kind[1]] = list
	return arr

static func _bounds(bit: Array) -> AABB:
	var box := AABB()
	var first := true
	for verts: Array in bit:
		for v: Array in verts:
			if first:
				box = AABB(v[0], Vector3.ZERO)
				first = false
			else:
				box = box.expand(v[0])
	return box

static func _longest(bit: Array) -> float:
	var size := _bounds(bit).size
	return maxf(size.x, maxf(size.y, size.z))

static func _mix(a: Array, b: Array, t: float) -> Array:
	var out := []
	for i in 5:
		out.append(null if a[i] == null else a[i].lerp(b[i], t))
	return out

# Dois pedaços, cortados por um plano um pouco torto no meio do lado mais comprido.
static func _split(bit: Array, closed: Array, random: RandomNumberGenerator) -> Array:
	var box := _bounds(bit)
	var axis := box.size.max_axis_index()
	var normal := Vector3.ZERO
	normal[axis] = 1.0
	for i in 3:
		if i != axis:
			normal[i] = random.randf_range(-0.35, 0.35)
	normal = normal.normalized()
	var through := box.get_center()
	through[axis] += box.size[axis] * random.randf_range(-0.12, 0.12)
	var plane := Plane(normal, through)
	var low := []
	var high := []
	var empty_low := true
	var empty_high := true
	for s in bit.size():
		var under := []
		var over := []
		var edges := []
		var verts: Array = bit[s]
		for i in range(0, verts.size() - 2, 3):
			var a := []
			var b := []
			var seam := []
			for k in 3:
				var p: Array = verts[i + k]
				var q: Array = verts[i + (k + 1) % 3]
				var dp := plane.distance_to(p[0])
				var dq := plane.distance_to(q[0])
				if dp <= 0.0:
					a.append(p)
				else:
					b.append(p)
				if (dp <= 0.0) != (dq <= 0.0):
					var mid := _mix(p, q, dp / (dp - dq))
					a.append(mid)
					b.append(mid)
					seam.append(mid)
			for k in range(1, a.size() - 1):
				under.append_array([a[0], a[k], a[k + 1]])
			for k in range(1, b.size() - 1):
				over.append_array([b[0], b[k], b[k + 1]])
			if seam.size() == 2:
				edges.append(seam)
		if closed[s]:
			_cap(edges, normal, under, over)
		empty_low = empty_low and under.is_empty()
		empty_high = empty_high and over.is_empty()
		low.append(under)
		high.append(over)
	return [] if empty_low or empty_high else [low, high]

# Fecha cada contorno aberto pelo corte, para o pedaço não aparecer oco.
static func _cap(edges: Array, normal: Vector3, under: Array, over: Array) -> void:
	var group := {}
	var find := func(p: Vector3i) -> Vector3i:
		while group.get_or_add(p, p) != p:
			p = group[p]
		return p
	for e: Array in edges:
		group[find.call(Vector3i((e[0][0] * 200.0).round()))] = find.call(Vector3i((e[1][0] * 200.0).round()))
	var loops := {}
	for e: Array in edges:
		loops.get_or_add(find.call(Vector3i((e[0][0] * 200.0).round())), []).append(e)
	for loop: Array in loops.values():
		if loop.size() < 3:
			continue
		var middle := Vector3.ZERO
		for e: Array in loop:
			middle += (e[0][0] + e[1][0]) / (2.0 * loop.size())
		for e: Array in loop:
			for side: Array in [[under, normal], [over, -normal]]:
				var hub: Array = e[0].duplicate()
				hub[0] = middle
				var tri := [hub, e[0].duplicate(), e[1].duplicate()]
				for v: Array in tri:
					if v[1] != null:
						v[1] = side[1]
				# Frente é o lado em que os vértices giram no sentido do relógio.
				if (tri[1][0] - tri[0][0]).cross(tri[2][0] - tri[0][0]).dot(side[1]) > 0.0:
					tri = [tri[0], tri[2], tri[1]]
				(side[0] as Array).append_array(tri)
