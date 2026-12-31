class_name BreakableProps
extends Node3D
## Makes MultiMesh-instanced world props (Flora thick/tall trees, bushes, blooms;
## Scenery green/purple trees and palms) destructible using the exact same rule as
## TRAMPO's sidewalk props: on impact the drawing itself is swapped for its pieces
## (see slicer.gd), which are thrown around. The oldest debris gives way to the new.
## Zero RigidBody3D nodes exist at rest — only lightweight spatial grid lookups.

const Mesher = preload("mesher.gd")
const Slicer = preload("slicer.gd")
const Ranges = preload("view/ranges.gd")
const Tiers = preload("tiers.gd")

const CELL := 12.0
const MAX_PIECES := 30
# Pedaços de um só objeto.
const MOST := 14
const MAX_LIFE := 12.0
const ZERO_XFORM := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)

enum Style { GREEN_TREE, PURPLE_TREE, PALM, BUSH, BLOOM, LAMP, SAKURA_TREE, SUZURANTO, STALL, TORO, CART }

class Entry:
	var pos: Vector3
	var radius: float
	var height: float
	var mass: float
	var big: bool
	var style: int
	var scale := 1.0
	var broken := false
	var targets: Array = [] # [[MultiMesh, index, original_transform], ...]
	var nodes: Array[Node3D] = []
	var fly_mesh: Mesh
	# Objetos montados: [{mesh, at, size}] de cada elemento, no lugar e giro de frame.
	var parts: Array = []
	var frame := Transform3D.IDENTITY

class Piece:
	var body: RigidBody3D
	var age := 0.0

class DebrisMemo:
	var node: MeshInstance3D
	var expires_at := 0.0

const MAX_DEBRIS_MEMOS := 120

var cells := {} # Vector2i -> Array[Entry]
var entries: Array[Entry] = []
var pieces: Array[Piece] = []
var debris_memos: Array[DebrisMemo] = []
var clock := 0.0
var impacts := 0
var _meshes := {} # Style -> Array[Dictionary]

func register(pos: Vector3, radius: float, height: float, mass: float, big: bool, style: int, scale := 1.0, fly_mesh: Mesh = null) -> Entry:
	var e := Entry.new()
	e.pos = pos
	e.radius = maxf(0.25, radius)
	e.height = maxf(0.6, height)
	e.mass = mass
	e.big = big
	e.style = style
	e.scale = scale
	e.fly_mesh = fly_mesh
	entries.append(e)
	var key := Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))
	var bucket: Array = cells.get_or_add(key, [])
	bucket.append(e)
	return e

func attach(e: Entry, mm: MultiMesh, idx: int, xform: Transform3D, node: MultiMeshInstance3D) -> void:
	if not e or not mm:
		return
	e.targets.append([mm, idx, xform, node])

func _hide_entry(e: Entry, hide: bool) -> void:
	for t: Array in e.targets:
		var mm: MultiMesh = t[0]
		if not is_instance_valid(mm):
			continue
		var idx: int = t[1]
		mm.set_instance_transform(idx, ZERO_XFORM if hide else (t[2] as Transform3D))
	for n: Node3D in e.nodes:
		if is_instance_valid(n):
			n.visible = not hide

func _part_defs(style: int) -> Array:
	if _meshes.has(style):
		return _meshes[style]
	var defs: Array = []
	match style:
		Style.GREEN_TREE, Style.PURPLE_TREE, Style.PALM:
			var bark := Color("6e4a35") if style != Style.PALM else Color("8c6844")
			var leaf_lo := Color("36845e") if style == Style.GREEN_TREE else (Color("7f3da3") if style == Style.PURPLE_TREE else Color("3f8f34"))
			var leaf_hi := Color("76ae59") if style == Style.GREEN_TREE else (Color("b97fe0") if style == Style.PURPLE_TREE else Color("63b23f"))
			var low := Mesher.new()
			low.box(Vector3.ZERO, Vector3(0.45, 2.2, 0.45), bark)
			defs.append({mesh=low.commit(), center=Vector3(0, 1.1, 0), size=Vector3(0.45, 2.2, 0.45)})
			var mid := Mesher.new()
			mid.box(Vector3.ZERO, Vector3(0.36, 2.0, 0.36), bark)
			defs.append({mesh=mid.commit(), center=Vector3(0, 3.2, 0), size=Vector3(0.36, 2.0, 0.36)})
			var crown := Mesher.new()
			crown.box(Vector3(0, -0.4, 0), Vector3(3.0, 2.0, 3.0), leaf_lo)
			crown.box(Vector3(0, 0.9, 0), Vector3(2.0, 1.4, 2.0), leaf_hi)
			defs.append({mesh=crown.commit(), center=Vector3(0, 5.1, 0), size=Vector3(2.6, 2.4, 2.6)})
		Style.LAMP:
			var iron := Color("1f4a3a")
			var bulb := Color("ffd88a")
			var base := Mesher.new()
			base.box(Vector3.ZERO, Vector3(0.32, 1.4, 0.32), iron)
			defs.append({mesh=base.commit(), center=Vector3(0, 0.7, 0), size=Vector3(0.32, 1.4, 0.32)})
			var pole := Mesher.new()
			pole.box(Vector3.ZERO, Vector3(0.18, 2.2, 0.18), iron)
			defs.append({mesh=pole.commit(), center=Vector3(0, 2.5, 0), size=Vector3(0.18, 2.2, 0.18)})
			var head := Mesher.new()
			head.box(Vector3.ZERO, Vector3(1.5, 0.5, 0.4), iron)
			head.box(Vector3(0, -0.1, 0), Vector3(1.3, 0.35, 0.32), bulb)
			defs.append({mesh=head.commit(), center=Vector3(0, 4.1, 0), size=Vector3(1.5, 0.5, 0.4)})
		Style.SAKURA_TREE:
			var bark := Color("573828")
			var pink_lo := Color("b83c6b")
			var pink_hi := Color("f2a5c3")
			var low := Mesher.new()
			low.box(Vector3.ZERO, Vector3(0.45, 2.2, 0.45), bark)
			defs.append({mesh=low.commit(), center=Vector3(0, 1.1, 0), size=Vector3(0.45, 2.2, 0.45)})
			var mid := Mesher.new()
			mid.box(Vector3.ZERO, Vector3(0.36, 1.9, 0.36), bark)
			defs.append({mesh=mid.commit(), center=Vector3(0, 3.0, 0), size=Vector3(0.36, 1.9, 0.36)})
			var crown := Mesher.new()
			crown.box(Vector3(0, -0.3, 0), Vector3(3.2, 1.8, 3.2), pink_lo)
			crown.box(Vector3(0, 0.85, 0), Vector3(2.2, 1.3, 2.2), pink_hi)
			defs.append({mesh=crown.commit(), center=Vector3(0, 4.9, 0), size=Vector3(2.8, 2.2, 2.8)})
		Style.SUZURANTO:
			var red := Color("c7221d")
			var cream := Color("ffefc2")
			var plinth := Color("7d7870")
			var base := Mesher.new()
			base.box(Vector3.ZERO, Vector3(0.36, 1.2, 0.36), plinth)
			defs.append({mesh=base.commit(), center=Vector3(0, 0.6, 0), size=Vector3(0.36, 1.2, 0.36)})
			var pole := Mesher.new()
			pole.box(Vector3.ZERO, Vector3(0.22, 3.0, 0.22), red)
			defs.append({mesh=pole.commit(), center=Vector3(0, 2.8, 0), size=Vector3(0.22, 3.0, 0.22)})
			var top := Mesher.new()
			top.box(Vector3(0, 0.25, 0), Vector3(2.2, 0.28, 0.22), red)
			top.box(Vector3(-0.75, -0.15, 0), Vector3(0.36, 0.42, 0.36), cream)
			top.box(Vector3(0.0, -0.15, 0), Vector3(0.36, 0.42, 0.36), cream)
			top.box(Vector3(0.75, -0.15, 0), Vector3(0.36, 0.42, 0.36), cream)
			defs.append({mesh=top.commit(), center=Vector3(0, 5.0, 0), size=Vector3(2.2, 0.85, 0.45)})
		Style.STALL:
			var wood_r := Color("7a241d")
			var stripe_r := Color("d62b22")
			var stripe_w := Color("f7f3eb")
			var sign_b := Color("1c3b72")
			var counter := Mesher.new()
			counter.box(Vector3.ZERO, Vector3(2.4, 0.9, 1.0), wood_r)
			defs.append({mesh=counter.commit(), center=Vector3(0, 0.55, 0), size=Vector3(2.4, 0.9, 1.0)})
			var fascia := Mesher.new()
			fascia.box(Vector3.ZERO, Vector3(2.6, 0.65, 0.22), sign_b)
			defs.append({mesh=fascia.commit(), center=Vector3(0, 2.2, 0.4), size=Vector3(2.6, 0.65, 0.22)})
			var roof := Mesher.new()
			roof.box(Vector3(-0.6, 0, 0), Vector3(1.2, 0.18, 1.8), stripe_r)
			roof.box(Vector3(0.6, 0, 0), Vector3(1.2, 0.18, 1.8), stripe_w)
			defs.append({mesh=roof.commit(), center=Vector3(0, 3.0, 0), size=Vector3(2.4, 0.22, 1.8)})
		Style.TORO:
			var stone := Color("b4afa6")
			var stone_d := Color("7d7870")
			var glow := Color("ffd478")
			var col_s := Mesher.new()
			col_s.box(Vector3.ZERO, Vector3(0.42, 1.0, 0.42), stone)
			defs.append({mesh=col_s.commit(), center=Vector3(0, 0.55, 0), size=Vector3(0.42, 1.0, 0.42)})
			var lantern := Mesher.new()
			lantern.box(Vector3.ZERO, Vector3(0.44, 0.42, 0.44), glow)
			defs.append({mesh=lantern.commit(), center=Vector3(0, 1.45, 0), size=Vector3(0.44, 0.42, 0.44)})
			var cap := Mesher.new()
			cap.box(Vector3.ZERO, Vector3(0.95, 0.30, 0.95), stone_d)
			defs.append({mesh=cap.commit(), center=Vector3(0, 1.9, 0), size=Vector3(0.95, 0.30, 0.95)})
		_:
			var bush := Mesher.new()
			bush.box(Vector3.ZERO, Vector3(0.9, 0.75, 0.9), Color("3c8e4d") if style == Style.BUSH else Color("c96295"))
			defs.append({mesh=bush.commit(), center=Vector3(0, 0.4, 0), size=Vector3(0.9, 0.75, 0.9)})
	_meshes[style] = defs
	return defs

func step(dt: float, car: CharacterBody3D, tour: Node3D = null) -> void:
	clock += dt
	if car and not cells.is_empty():
		_check_car(car, tour)
	var focus := Vector2(car.position.x, car.position.z) if car else Vector2.ZERO
	if not debris_memos.is_empty():
		var keep_memos: Array[DebrisMemo] = []
		for m: DebrisMemo in debris_memos:
			if not is_instance_valid(m.node):
				continue
			var pos2 := Vector2(m.node.position.x, m.node.position.z)
			var too_close := car != null and pos2.distance_squared_to(focus) < 45.0 * 45.0
			if clock >= m.expires_at and (not too_close or clock >= m.expires_at + 15.0):
				m.node.queue_free()
				continue
			keep_memos.append(m)
		debris_memos = keep_memos
	if pieces.is_empty():
		return
	var keep: Array[Piece] = []
	for p: Piece in pieces:
		p.age += dt
		if not is_instance_valid(p.body):
			continue
		var far := Vector2(p.body.position.x, p.body.position.z).distance_squared_to(focus) > Tiers.DEBRIS * Tiers.DEBRIS
		if p.age >= MAX_LIFE or (far and p.age > 3.0) or p.body.position.y < -120.0:
			if p.body.position.y >= -120.0:
				_remember_piece(p.body)
			p.body.queue_free()
			continue
		keep.append(p)
	pieces = keep

func _remember_piece(body: RigidBody3D) -> void:
	if not is_inside_tree():
		return
	var vis: MeshInstance3D = null
	for c: Node in body.get_children():
		if c is MeshInstance3D:
			vis = c
			break
	if not vis or not vis.mesh:
		return
	while debris_memos.size() >= MAX_DEBRIS_MEMOS:
		var old: DebrisMemo = debris_memos.pop_front()
		if is_instance_valid(old.node):
			old.node.queue_free()
	var copy := MeshInstance3D.new()
	copy.mesh = vis.mesh
	copy.material_override = vis.material_override
	copy.visibility_range_end = vis.visibility_range_end
	add_child(copy)
	copy.global_transform = vis.global_transform
	var memo := DebrisMemo.new()
	memo.node = copy
	memo.expires_at = clock + Tiers.MEMORY
	debris_memos.append(memo)

func _check_car(car: CharacterBody3D, tour: Node3D) -> void:
	var spd := car.velocity.length()
	if spd < 0.5:
		return
	var cx := floori(car.position.x / CELL)
	var cz := floori(car.position.z / CELL)
	var car_r := maxf(car.size.x, car.size.z) * 0.45
	for ox in range(-1, 2):
		for oz in range(-1, 2):
			var bucket: Variant = cells.get(Vector2i(cx + ox, cz + oz))
			if not bucket:
				continue
			for e: Entry in bucket:
				if e.broken:
					continue
				var dx := car.position.x - e.pos.x
				var dz := car.position.z - e.pos.z
				var reach := e.radius + car_r
				if dx * dx + dz * dz > reach * reach:
					continue
				if absf(car.position.y - e.pos.y) > 3.5:
					continue
				hit_entry(e, car.velocity, car.position, car, tour)

func hit_entry(e: Entry, incoming: Vector3, origin: Vector3, car: CharacterBody3D = null, tour: Node3D = null) -> void:
	if e.broken:
		return
	e.broken = true
	impacts += 1
	var sources := [] if not is_inside_tree() else _sources(e)
	_hide_entry(e, true)
	var closing := incoming
	if car:
		var loss := clampf(e.mass / 10000.0, 0.005, 0.48) / sqrt(maxf(car.mass, 100.0) / 1000.0)
		car.velocity *= 1.0 - loss
		if tour and tour.has_method("tremble"):
			tour.tremble(clampf(loss * 4.0 + closing.length() / 120.0, 0.0, 1.0))
		if tour and tour.has_method("knock"):
			tour.knock(e.mass, closing.length())
		if tour and tour.sparks:
			tour.sparks.burst(e.pos + Vector3.UP * 1.0, closing * 0.5, tour.sparks.DUST)
		car.jolt(-closing * loss)
	if not is_inside_tree():
		return
	if not e.parts.is_empty():
		_scatter(e, incoming)
	elif not sources.is_empty():
		_shatter(e, sources, incoming)
	elif e.big and pieces.size() + 3 <= MAX_PIECES:
		_break_apart(e, incoming)
	else:
		_launch_whole(e, incoming, origin)

# O que está desenhado do objeto: [{mesh, paint, at}], `at` no mundo.
func _sources(e: Entry) -> Array:
	var out := []
	if not e.parts.is_empty():
		return out
	for t: Array in e.targets:
		var node: MultiMeshInstance3D = t[3]
		# Só o desenho de perto; o cartão de longe é o mesmo objeto.
		if is_instance_valid(node) and node.visibility_range_begin <= 0.0:
			out.append({mesh=(t[0] as MultiMesh).mesh, paint=node.material_override,
					at=node.global_transform * (t[2] as Transform3D)})
	var walk: Array = e.nodes.duplicate()
	var seen := {}
	while not walk.is_empty():
		var n: Node = walk.pop_back()
		if not is_instance_valid(n) or seen.has(n) or n.has_meta("no_debris"):
			continue
		seen[n] = true
		walk.append_array(n.get_children())
		var drawn := n as MeshInstance3D
		if drawn and drawn.mesh:
			out.append({mesh=drawn.mesh, paint=drawn.material_override, at=drawn.global_transform})
	return out

# Troca o desenho inteiro pelos seus pedaços, no mesmo lugar, e joga tudo para o lado.
func _shatter(e: Entry, sources: Array, impact: Vector3) -> void:
	var bits := []
	for source: Dictionary in sources:
		for bit: Dictionary in Slicer.cut(source.mesh, source.paint):
			bits.append([bit, source])
	if bits.size() > MOST:
		bits.sort_custom(func(a: Array, b: Array) -> bool:
			return (a[0].size as Vector3).length_squared() > (b[0].size as Vector3).length_squared())
		bits.resize(MOST)
	while not pieces.is_empty() and pieces.size() + bits.size() > MAX_PIECES:
		var old: Piece = pieces.pop_front()
		if is_instance_valid(old.body):
			_remember_piece(old.body)
			old.body.queue_free()
	var direction := Vector3(impact.x, 0, impact.z).normalized()
	if direction == Vector3.ZERO:
		direction = Vector3.FORWARD
	var lateral := direction.cross(Vector3.UP)
	var speed := clampf(impact.length(), 4.0, 20.0)
	var random := RandomNumberGenerator.new()
	random.seed = impacts
	var vis_end: float = Ranges.open().fragment[0]
	for pair: Array in bits:
		var bit: Dictionary = pair[0]
		var at: Transform3D = pair[1].at
		var stretch := at.basis.get_scale()
		var body := RigidBody3D.new()
		body.mass = maxf(1.0, e.mass / bits.size())
		body.collision_layer = 8
		body.collision_mask = 33
		body.continuous_cd = true
		body.angular_damp = 0.6
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		add_child(body)
		body.global_transform = Transform3D(at.basis.orthonormalized(), at * (bit.center as Vector3))
		var col := CollisionShape3D.new()
		var shp := BoxShape3D.new()
		shp.size = ((bit.size as Vector3) * stretch * 0.8).abs().max(Vector3.ONE * 0.12)
		col.shape = shp
		body.add_child(col)
		var vis := MeshInstance3D.new()
		vis.mesh = bit.mesh
		vis.material_override = pair[1].paint
		vis.scale = stretch
		vis.visibility_range_end = vis_end
		body.add_child(vis)
		var apart := body.global_position - e.pos
		var high := maxf(0.0, apart.y)
		apart.y = 0.0
		body.linear_velocity = direction * speed * random.randf_range(0.35, 0.85) + apart * random.randf_range(1.0, 2.5) \
				+ lateral * random.randf_range(-6.0, 6.0) + Vector3.UP * (random.randf_range(2.0, 5.0) + minf(high, 6.0) * 0.9)
		body.angular_velocity = Vector3(random.randf_range(-7, 7), random.randf_range(-7, 7), random.randf_range(-7, 7))
		var rec := Piece.new()
		rec.body = body
		pieces.append(rec)

# Cada elemento sai por conta própria; os destroços mais velhos cedem o lugar.
func _scatter(e: Entry, impact: Vector3) -> void:
	while not pieces.is_empty() and pieces.size() + e.parts.size() > MAX_PIECES:
		var old: Piece = pieces.pop_front()
		if is_instance_valid(old.body):
			_remember_piece(old.body)
			old.body.queue_free()
	var direction := Vector3(impact.x, 0, impact.z).normalized()
	if direction == Vector3.ZERO:
		direction = Vector3.FORWARD
	var lateral := direction.cross(Vector3.UP)
	var speed := minf(impact.length(), 20.0)
	var random := RandomNumberGenerator.new()
	random.seed = impacts
	var vis_end: float = Ranges.open().fragment[0]
	for d: Dictionary in e.parts:
		var at: Vector3 = d.at
		var body := RigidBody3D.new()
		body.mass = maxf(1.0, e.mass / e.parts.size())
		body.collision_layer = 8
		body.collision_mask = 33
		body.continuous_cd = true
		body.angular_damp = 0.6
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		add_child(body)
		body.transform = Transform3D(e.frame.basis, e.frame * at)
		var col := CollisionShape3D.new()
		var shp := BoxShape3D.new()
		shp.size = ((d.size as Vector3) * 0.85).max(Vector3.ONE * 0.16)
		col.shape = shp
		body.add_child(col)
		var vis := MeshInstance3D.new()
		vis.mesh = d.mesh
		vis.visibility_range_end = vis_end
		body.add_child(vis)
		# Para fora do meio do carrinho, e mais alto o que já estava no alto.
		var apart := Vector3((e.frame.basis * at).x, 0, (e.frame.basis * at).z)
		body.linear_velocity = direction * speed * random.randf_range(0.3, 0.75) + apart * random.randf_range(1.5, 3.0) \
				+ lateral * random.randf_range(-3.0, 3.0) + Vector3.UP * (random.randf_range(1.5, 4.0) + at.y * 1.3)
		body.angular_velocity = Vector3(random.randf_range(-8, 8), random.randf_range(-8, 8), random.randf_range(-8, 8))
		var rec := Piece.new()
		rec.body = body
		pieces.append(rec)

func _break_apart(e: Entry, impact: Vector3) -> void:
	var direction := Vector3(impact.x, 0, impact.z).normalized()
	if direction == Vector3.ZERO:
		direction = Vector3.FORWARD
	var lateral := direction.cross(Vector3.UP)
	var speed := minf(impact.length(), 14.0)
	var defs := _part_defs(e.style)
	var vis_end: float = Ranges.open().fragment[0]
	for i in defs.size():
		var d: Dictionary = defs[i]
		var body := RigidBody3D.new()
		body.mass = maxf(4.0, e.mass / defs.size())
		body.collision_layer = 8
		body.collision_mask = 33
		body.continuous_cd = true
		body.angular_damp = 0.6
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		add_child(body)
		body.position = e.pos + (d.center as Vector3) * clampf(e.scale, 0.7, 1.3)
		var col := CollisionShape3D.new()
		var shp := BoxShape3D.new()
		shp.size = (d.size as Vector3) * clampf(e.scale, 0.7, 1.2)
		col.shape = shp
		body.add_child(col)
		var vis := MeshInstance3D.new()
		vis.mesh = d.mesh
		vis.scale = Vector3.ONE * clampf(e.scale, 0.7, 1.3)
		vis.visibility_range_end = vis_end
		body.add_child(vis)
		var level := clampf(float(i) / maxf(1.0, float(defs.size() - 1)), 0.0, 1.0)
		var forward := lerpf(0.75, 0.1, level)
		var rise := 10.0 if i > 0 else lerpf(minf(speed * 0.2, 3.0), 1.0, level)
		var spread: float = [-1.0, 1.0, -0.6][i % 3] * (2.5 + speed * 0.2) * (0.2 if i > 0 else 1.0)
		body.linear_velocity = direction * speed * forward + Vector3.UP * rise + lateral * spread
		body.angular_velocity = lateral * lerpf(3.0, 0.9, level) + Vector3.UP * spread * 0.4
		var rec := Piece.new()
		rec.body = body
		pieces.append(rec)

func _launch_whole(e: Entry, impact: Vector3, origin: Vector3) -> void:
	if pieces.size() >= MAX_PIECES:
		return
	var direction := Vector3(impact.x, 0, impact.z).normalized()
	if direction == Vector3.ZERO:
		direction = Vector3.FORWARD
	var lateral := direction.cross(Vector3.UP)
	var closing := impact.length()
	var strength := clampf(1350.0 / (e.mass + 400.0), 0.22, 1.6)
	var side := clampf((e.pos - origin).dot(lateral), -1.0, 1.0)
	if absf(side) < 0.18 and closing > 8.0:
		side = 0.38 if e.pos.x >= 0.0 else -0.38
	var impulse := minf(26.0, closing * strength)
	var lift := clampf((closing - 5.0) * 0.45 * strength, 2.0, 10.0)
	var body := RigidBody3D.new()
	body.mass = maxf(4.0, e.mass)
	body.collision_layer = 8
	body.collision_mask = 33
	body.angular_damp = 0.5
	body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	add_child(body)
	body.position = e.pos + Vector3.UP * (e.height * 0.35)
	var col := CollisionShape3D.new()
	var shp := BoxShape3D.new()
	shp.size = Vector3(maxf(0.4, e.radius * 1.6), maxf(0.5, e.height * 0.7), maxf(0.4, e.radius * 1.6))
	col.shape = shp
	body.add_child(col)
	var vis := MeshInstance3D.new()
	if e.fly_mesh:
		vis.mesh = e.fly_mesh
		vis.position = Vector3.DOWN * (e.height * 0.35)
		vis.scale = Vector3.ONE * e.scale
	else:
		var def: Dictionary = _part_defs(e.style)[0]
		vis.mesh = def.mesh
	vis.visibility_range_end = Ranges.open().fragment[0]
	body.add_child(vis)
	body.linear_velocity = direction * impulse + lateral * side * impulse * 0.45 + Vector3.UP * lift
	body.angular_velocity = lateral * lift * 0.6 + Vector3.UP * side * impulse * 0.45 + direction * side * lift
	var rec := Piece.new()
	rec.body = body
	pieces.append(rec)

func reset() -> void:
	for p: Piece in pieces:
		if is_instance_valid(p.body):
			p.body.queue_free()
	pieces.clear()
	for m: DebrisMemo in debris_memos:
		if is_instance_valid(m.node):
			m.node.queue_free()
	debris_memos.clear()
	clock = 0.0
	impacts = 0
	for e: Entry in entries:
		if e.broken:
			e.broken = false
			_hide_entry(e, false)

func clear_all() -> void:
	reset()
	cells.clear()
	entries.clear()
