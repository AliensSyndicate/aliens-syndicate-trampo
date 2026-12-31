class_name BreakableProps
extends Node3D
## Makes MultiMesh-instanced world props (Flora thick/tall trees, bushes, blooms;
## Scenery green/purple trees and palms) destructible using the exact same rule as
## TRAMPO's sidewalk props:
##   - Small objects (bush, bloom) fly whole on impact.
##   - Large objects (trees, palms) break into 3 flying pieces (or topple whole
##     when the active debris budget is full).
## Zero RigidBody3D nodes exist at rest — only lightweight spatial grid lookups.

const Mesher = preload("mesher.gd")
const Ranges = preload("view/ranges.gd")
const Tiers = preload("tiers.gd")

const CELL := 12.0
const MAX_PIECES := 45
const MAX_LIFE := 20.0
const ZERO_XFORM := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)

enum Style { GREEN_TREE, PURPLE_TREE, PALM, BUSH, BLOOM, LAMP }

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

func attach(e: Entry, mm: MultiMesh, idx: int, xform: Transform3D) -> void:
	if not e or not mm:
		return
	e.targets.append([mm, idx, xform])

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
	if e.big and pieces.size() + 3 <= MAX_PIECES:
		_break_apart(e, incoming)
	else:
		_launch_whole(e, incoming, origin)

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
