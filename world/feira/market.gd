class_name FeiraMarket
extends Node3D
## Complete Fortnite-style destructible fruit market ("Feira Livre" in Praça da
## República with all 8 stalls side-by-side + 8 isolated single stalls across
## São Paulo landmarks).
##
## - Each fruit type is created ONCE in Fruits and replicated via MultiMesh at rest.
## - Each stall consists of independent structural parts (roof, posts, counter,
##   trays/baskets, wheels, handles, skirt).
## - On car impact:
##     * Every structural part detaches and flies as a tumbling RigidBody3D.
##     * Every single fruit detaches from its MultiMesh and launches as its own
##       independent RigidBody3D in a distinct radial/upward direction!
##     * Colorful fruit-juice burst particles, screen shake, jolt, and fleeing
##       vendors/shoppers bring full Fortnite chaos.
##     * Loose fruits can be kicked/scattered again on subsequent car impacts!

const BreakableProps = preload("../breakable_props.gd")
const Layout = preload("layout.gd")
const Textures = preload("textures.gd")
const Fruits = preload("fruits.gd")
const Stalls = preload("stalls.gd")
const People = preload("people.gd")
const Relief = preload("../city_relief.gd")

const CELL := 10.0
# Metros até onde as frutas são desenhadas: de longe ninguém as distingue.
const FRUIT_SEEN := 100.0
const MAX_PART_BODIES := 64
const MAX_FRUIT_BODIES := 130
const MAX_MEMOS := 140
const DEBRIS_LIFE := 22.0
const ZERO_XFORM := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)

class FruitSlot:
	var type: String
	var mm: MultiMesh
	var index: int
	var local_xf: Transform3D # relative to MultiMesh node origin
	var world_xf: Transform3D
	var scale := 1.0
	var detached := false

class StallEntry:
	var id: String
	var kind: String
	var zone: String
	var pos: Vector3
	var yaw: float
	var radius: float
	var broken := false
	var part_nodes: Array[MeshInstance3D] = []
	var part_defs: Array = [] # blueprint parts
	var fruits: Array[FruitSlot] = []

class DynBody:
	var body: RigidBody3D
	var age := 0.0
	var is_fruit := false
	var fruit_type := ""
	var radius := 0.16

class Memo:
	var node: MeshInstance3D
	var expires := 0.0

var stalls: Array[StallEntry] = []
var cells := {} # Vector2i -> Array[StallEntry]
var fruit_batches := {} # [type, group of stalls] -> {mm: MultiMesh, node: MultiMeshInstance3D, slots: Array[FruitSlot]}
var dyn_bodies: Array[DynBody] = []
var memos: Array[Memo] = []
var people := People.new()
var clock := 0.0
var broken_count := 0
var launched_fruits := 0
var _fruit_phys_mat: PhysicsMaterial
var _part_phys_mat: PhysicsMaterial
var _rng := RandomNumberGenerator.new()

var poles: Array[MeshInstance3D] = []
static var wholes := {} # kind -> ArrayMesh

func _init() -> void:
	name = "FeiraLivre"
	_rng.seed = 42077
	_fruit_phys_mat = PhysicsMaterial.new()
	_fruit_phys_mat.bounce = 0.48
	_fruit_phys_mat.friction = 0.55
	_part_phys_mat = PhysicsMaterial.new()
	_part_phys_mat.bounce = 0.24
	_part_phys_mat.friction = 0.68
	_build_market_pad()
	_build_all_stalls()
	_build_fruit_multimeshes()
	_build_bunting()
	add_child(people)

func _build_market_pad() -> void:
	var r := Layout.PAD_RECT
	# The square slopes: the pavement follows the ground, metre by metre.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corner := func(x: float, z: float) -> void:
		st.set_uv(Vector2((x - r.position.x) / 34.0, (z - r.position.y) / 23.0))
		st.add_vertex(Vector3(x, Relief.terrain(x, z) + 0.05, z))
	for i in int(r.size.x):
		for j in int(r.size.y):
			var x := r.position.x + float(i)
			var z := r.position.y + float(j)
			for p: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				corner.call(x + p.x, z + p.y)
	st.generate_normals()
	var pad := MeshInstance3D.new()
	pad.mesh = st.commit()
	pad.material_override = Textures.mat("plaza_pad")
	pad.visibility_range_end = 260.0
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pad)

	# Festive timber border curb framing the feira livre
	var border := SurfaceTool.new()
	border.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := BoxMesh.new()
	var ends := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for side in 4:
		var from: Vector2 = ends[side]
		var to: Vector2 = ends[(side + 1) % 4]
		var pieces := ceili(from.distance_to(to) / 4.0)
		for k in pieces:
			var a := from.lerp(to, float(k) / float(pieces))
			var b := from.lerp(to, float(k + 1) / float(pieces))
			var a3 := Vector3(a.x, Relief.terrain(a.x, a.y) + 0.08, a.y)
			var b3 := Vector3(b.x, Relief.terrain(b.x, b.y) + 0.08, b.y)
			box.size = Vector3(0.36, 0.24, a3.distance_to(b3) + 0.1)
			border.append_from(box, 0, Transform3D(Basis.looking_at(b3 - a3), (a3 + b3) * 0.5))
	var curb := MeshInstance3D.new()
	curb.mesh = border.commit()
	curb.mesh.surface_set_material(0, Textures.mat("wood_dark"))
	curb.visibility_range_end = 220.0
	add_child(curb)

# A banca parada é uma malha só, com uma superfície por material: as peças soltas
# só existem depois da batida.
static func _whole(kind: String, parts: Array) -> ArrayMesh:
	if wholes.has(kind):
		return wholes[kind]
	var by_material := {}
	for p: Dictionary in parts:
		var mesh: Mesh = p.mesh
		for s in mesh.get_surface_count():
			var st: SurfaceTool = by_material.get_or_add(mesh.surface_get_material(s), SurfaceTool.new())
			st.append_from(mesh, s, Transform3D(p.rot, p.offset))
	var out := ArrayMesh.new()
	for material: Material in by_material:
		(by_material[material] as SurfaceTool).commit(out)
		out.surface_set_material(out.get_surface_count() - 1, material)
	wholes[kind] = out
	return out

# Os mastros das bandeirinhas caem como qualquer poste.
func register_poles(breakable: BreakableProps) -> void:
	for pole: MeshInstance3D in poles:
		var foot := pole.position - Vector3.UP * 2.575
		breakable.register(foot, 0.2, 5.15, 60.0, true, BreakableProps.Style.LAMP).nodes.append(pole)

func _build_bunting() -> void:
	# Festive overhead triangle pennants across the Praça da República feira aisle (high enough to drive under!)
	var north_z := 30.0
	var south_z := 60.0
	var xs := [-660.0, -643.0, -627.0, -610.0]
	var flag_cols := [Color("ff3b30"), Color("ffcc00"), Color("26b355"), Color("1882ff"), Color("ff7b18")]

	var cm := CylinderMesh.new()
	cm.bottom_radius = 0.09
	cm.top_radius = 0.07
	cm.height = 5.15
	cm.radial_segments = 6
	cm.rings = 1
	var shaft := ArrayMesh.new()
	shaft.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, cm.get_mesh_arrays())
	shaft.surface_set_material(0, Textures.mat("wood_dark"))
	for x: float in xs:
		for z: float in [north_z, south_z]:
			var pole := MeshInstance3D.new()
			pole.mesh = shaft
			pole.position = Vector3(x, Relief.terrain(x, z) + 2.575, z)
			pole.visibility_range_end = 200.0
			add_child(pole)
			poles.append(pole)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cord_st := SurfaceTool.new()
	cord_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := func(x: float, z: float) -> Vector3:
		return Vector3(x, Relief.terrain(x, z) + 5.02, z)
	var ropes := []
	for x: float in xs:
		ropes.append([top.call(x, north_z), top.call(x, south_z)])
	for i in xs.size() - 1:
		for z: float in [north_z, south_z]:
			ropes.append([top.call(xs[i], z), top.call(xs[i + 1], z)])
	var col_i := 0
	var center := Vector3(Layout.MARKET_CENTER.x, Layout.market_y(), Layout.MARKET_CENTER.y)
	for rope: Array in ropes:
		var a_p: Vector3 = (rope[0] as Vector3) - center
		var b_p: Vector3 = (rope[1] as Vector3) - center
		var flags := 16
		var side_dir := (b_p - a_p).normalized()
		for k in flags:
			var t0 := float(k) / float(flags)
			var t1 := (float(k) + 0.78) / float(flags)
			var tm := (t0 + t1) * 0.5
			var sag0 := sin(t0 * PI) * 0.45
			var sag1 := sin(t1 * PI) * 0.45
			var sagm := sin(tm * PI) * 0.45
			var p0 := a_p.lerp(b_p, t0) - Vector3(0, sag0, 0)
			var p1 := a_p.lerp(b_p, t1) - Vector3(0, sag1, 0)
			var tip := a_p.lerp(b_p, tm) - Vector3(0, sagm + 0.34, 0)
			var c: Color = flag_cols[col_i % flag_cols.size()]
			col_i += 1
			var n := side_dir.cross(Vector3.DOWN).normalized()
			for v: Vector3 in [p0, p1, tip]:
				st.set_color(c)
				st.set_normal(n)
				st.add_vertex(v)
			# Thin cord strip connecting the pennant tops
			var pn := a_p.lerp(b_p, float(k + 1) / float(flags)) - Vector3(0, sin(float(k + 1) / float(flags) * PI) * 0.45, 0)
			for v: Vector3 in [p0 + Vector3(0, 0.025, 0), pn + Vector3(0, 0.025, 0), pn - Vector3(0, 0.025, 0), p0 + Vector3(0, 0.025, 0), pn - Vector3(0, 0.025, 0), p0 - Vector3(0, 0.025, 0)]:
				cord_st.set_normal(n)
				cord_st.add_vertex(v)
	var bunting := MeshInstance3D.new()
	bunting.mesh = st.commit()
	bunting.mesh.surface_set_material(0, Textures.mat("bunting"))
	bunting.position = center
	bunting.visibility_range_end = 190.0
	bunting.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bunting)
	var cord := MeshInstance3D.new()
	cord.mesh = cord_st.commit()
	cord.mesh.surface_set_material(0, Textures.mat("rope"))
	cord.position = center
	cord.visibility_range_end = 190.0
	cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cord)

func _build_all_stalls() -> void:
	for s: Dictionary in Layout.all_stalls():
		var bp := Stalls.get_blueprint(str(s.kind))
		var e := StallEntry.new()
		e.id = str(s.id)
		e.kind = str(s.kind)
		e.zone = str(s.zone)
		e.pos = s.pos
		if e.zone == "feira":
			e.pos.y += 0.05
		e.yaw = float(s.yaw)
		e.radius = float(bp.radius)
		e.part_defs = bp.parts

		var stall_basis := Basis(Vector3.UP, e.yaw)
		var mi := MeshInstance3D.new()
		mi.mesh = _whole(e.kind, e.part_defs)
		mi.transform = Transform3D(stall_basis, e.pos)
		mi.visibility_range_end = 220.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
		e.part_nodes.append(mi)

		# Record fruit replica slots (actual MultiMeshes created in _build_fruit_multimeshes)
		for f: Dictionary in bp.fruits:
			var slot := FruitSlot.new()
			slot.type = str(f.type)
			slot.scale = float(f.scale)
			var fpos: Vector3 = f.pos
			var frot: Basis = f.rot
			slot.world_xf = Transform3D((stall_basis * frot).scaled(Vector3.ONE * slot.scale), e.pos + stall_basis * fpos)
			e.fruits.append(slot)
			# One batch for the whole feira and one for each lone stall, so that each can be culled.
			var group := "feira" if e.zone == "feira" else e.id
			var batch: Dictionary = fruit_batches.get_or_add([slot.type, group], {"slots": []})
			(batch.slots as Array).append(slot)

		stalls.append(e)
		var ck := Vector2i(floori(e.pos.x / CELL), floori(e.pos.z / CELL))
		cells.get_or_add(ck, []).append(e)

func _build_fruit_multimeshes() -> void:
	# ONE shared ArrayMesh per fruit type, replicated cleanly via MultiMeshInstance3D!
	for key: Array in fruit_batches:
		var ftype: String = key[0]
		var batch: Dictionary = fruit_batches[key]
		var slots: Array = batch.slots
		if slots.is_empty():
			continue
		var shared_mesh := Fruits.get_mesh(ftype)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = shared_mesh
		mm.instance_count = slots.size()
		mm.visible_instance_count = slots.size()
		var has_box := false
		var lo := Vector3.ZERO
		var hi := Vector3.ZERO
		for i in slots.size():
			var slot: FruitSlot = slots[i]
			slot.mm = mm
			slot.index = i
			slot.local_xf = slot.world_xf
			mm.set_instance_transform(i, slot.local_xf)
			var p := slot.world_xf.origin
			if not has_box:
				lo = p - Vector3.ONE * 1.0
				hi = p + Vector3.ONE * 1.0
				has_box = true
			else:
				lo = lo.min(p - Vector3.ONE * 1.0)
				hi = hi.max(p + Vector3.ONE * 1.0)
		mm.custom_aabb = AABB(lo, hi - lo) if has_box else AABB()
		var node := MultiMeshInstance3D.new()
		node.name = "Fruits_%s_%s" % [ftype, key[1]]
		node.multimesh = mm
		node.extra_cull_margin = 16.0
		node.visibility_range_end = FRUIT_SEEN
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		batch["mm"] = mm
		batch["node"] = node

func step(dt: float, car: CharacterBody3D, tour: Node3D = null) -> void:
	clock += dt
	people.step(dt, car)
	if car:
		_check_car_stalls(car, tour)
		_check_car_loose_fruits(car)
	_step_bodies(dt, car)
	_step_memos(dt, car)

func _check_car_stalls(car: CharacterBody3D, tour: Node3D) -> void:
	var spd := car.velocity.length()
	if spd < 0.4:
		return
	var cx := floori(car.position.x / CELL)
	var cz := floori(car.position.z / CELL)
	var car_r := maxf(car.size.x, car.size.z) * 0.48
	for ox in range(-1, 2):
		for oz in range(-1, 2):
			var bucket: Variant = cells.get(Vector2i(cx + ox, cz + oz))
			if not bucket:
				continue
			for e: StallEntry in bucket:
				if e.broken:
					continue
				var dx := car.position.x - e.pos.x
				var dz := car.position.z - e.pos.z
				var reach := e.radius + car_r
				if dx * dx + dz * dz > reach * reach:
					continue
				if absf(car.position.y - e.pos.y) > 3.5:
					continue
				hit_stall(e, car.velocity, car.position, car, tour)

func _check_car_loose_fruits(car: CharacterBody3D) -> void:
	if dyn_bodies.is_empty():
		return
	var spd := car.velocity.length()
	if spd < 0.8:
		return
	var car_r := maxf(car.size.x, car.size.z) * 0.52
	for d: DynBody in dyn_bodies:
		if not d.is_fruit or not is_instance_valid(d.body):
			continue
		var diff := d.body.global_position - car.position
		if absf(diff.y) > 2.2:
			continue
		var flat := Vector2(diff.x, diff.z)
		var reach := car_r + d.radius + 0.35
		if flat.length_squared() < reach * reach and d.age > 0.25:
			var push := (flat.normalized() if flat.length_squared() > 0.01 else Vector2(car.velocity.x, car.velocity.z).normalized())
			var kick := clampf(spd * 0.85, 4.0, 18.0)
			d.body.linear_velocity = Vector3(push.x * kick, _rng.randf_range(3.2, 7.5), push.y * kick) + car.velocity * 0.3
			d.body.angular_velocity = Vector3(_rng.randf_range(-10, 10), _rng.randf_range(-10, 10), _rng.randf_range(-10, 10))
			d.age = 0.0

func hit_stall(e: StallEntry, incoming: Vector3, origin: Vector3, car: CharacterBody3D = null, tour: Node3D = null) -> void:
	if e.broken:
		return
	e.broken = true
	broken_count += 1

	# Hide static stall structure & trigger fleeing vendors/shoppers
	for mi: MeshInstance3D in e.part_nodes:
		if is_instance_valid(mi):
			mi.visible = false
	people.scare_near(e.pos, 9.5, incoming)

	var closing := incoming.length()
	var dir := Vector3(incoming.x, 0.0, incoming.z).normalized()
	if dir == Vector3.ZERO:
		dir = Vector3.FORWARD
	var lateral := dir.cross(Vector3.UP)

	# Arcade car feedback (same feel as BreakableProps!)
	if car:
		var loss := clampf(95.0 / 10000.0, 0.01, 0.14) / sqrt(maxf(car.mass, 100.0) / 1000.0)
		car.velocity *= 1.0 - loss
		car.jolt(-incoming * loss)
		if tour and tour.has_method("tremble"):
			tour.tremble(clampf(0.28 + closing / 75.0, 0.25, 0.92))
		if tour and tour.has_method("knock"):
			tour.knock(120.0, closing)

	# Juice splash & dust burst particles
	if tour and tour.sparks:
		tour.sparks.burst(e.pos + Vector3.UP * 1.2, incoming * 0.55, tour.sparks.DUST)
		for i in mini(4, e.fruits.size()):
			var fc: Color = Fruits.spec(e.fruits[i * maxi(1, e.fruits.size() / 4)].type).color
			tour.sparks.burst(e.pos + Vector3.UP * 1.35, Vector3(dir.x * 10.0, 5.0, dir.z * 10.0), fc)

	if not is_inside_tree():
		return

	# 1. Shatter ALL structural parts into tumbling RigidBody3D pieces!
	var stall_basis := Basis(Vector3.UP, e.yaw)
	for i in e.part_defs.size():
		if _active_count(false) >= MAX_PART_BODIES:
			_evict_oldest(false)
		var p: Dictionary = e.part_defs[i]
		var body := RigidBody3D.new()
		body.mass = maxf(2.0, float(p.mass))
		body.collision_layer = 8
		body.collision_mask = 33
		body.angular_damp = 0.45
		body.physics_material_override = _part_phys_mat
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		add_child(body)
		var world_off: Vector3 = stall_basis * (p.offset as Vector3)
		body.global_position = e.pos + world_off
		body.global_basis = stall_basis * (p.rot as Basis)
		var col := CollisionShape3D.new()
		var shp := BoxShape3D.new()
		shp.size = (p.size as Vector3) * 0.85
		col.shape = shp
		body.add_child(col)
		var vis := MeshInstance3D.new()
		vis.mesh = p.mesh
		vis.visibility_range_end = 150.0
		body.add_child(vis)

		var spd := clampf(closing, 6.0, 22.0)
		var kind_s: String = p.kind
		var up_boost := 7.5 if kind_s == "roof" else (5.5 if kind_s in ["crate", "basket", "beam"] else 3.2)
		var side_sign := -1.0 if i % 2 == 0 else 1.0
		var radial := Vector3(world_off.x, 0.0, world_off.z).normalized()
		if radial.length_squared() < 0.01:
			radial = lateral * side_sign
		body.linear_velocity = (
			dir * spd * _rng.randf_range(0.35, 0.85)
			+ radial * _rng.randf_range(2.2, 6.2)
			+ Vector3.UP * (up_boost + _rng.randf_range(0.0, 3.0))
		)
		body.angular_velocity = Vector3(
			_rng.randf_range(-5.5, 5.5),
			_rng.randf_range(-6.0, 6.0),
			_rng.randf_range(-5.5, 5.5)
		)
		var rec := DynBody.new()
		rec.body = body
		rec.is_fruit = false
		dyn_bodies.append(rec)

	# 2. Detach EVERY fruit from its MultiMesh and fling each one in a DIFFERENT direction!
	var n_fruits := e.fruits.size()
	for i in n_fruits:
		var slot: FruitSlot = e.fruits[i]
		if slot.detached:
			continue
		slot.detached = true
		if is_instance_valid(slot.mm):
			slot.mm.set_instance_transform(slot.index, ZERO_XFORM)
		if _active_count(true) >= MAX_FRUIT_BODIES:
			_evict_oldest(true)
		_spawn_flying_fruit(slot, e.pos, dir, closing, i, n_fruits, origin)

func _spawn_flying_fruit(slot: FruitSlot, stall_pos: Vector3, dir: Vector3, closing: float, idx: int, total: int, _origin: Vector3) -> void:
	var sp: Dictionary = Fruits.spec(slot.type)
	var rad: float = float(sp.radius) * slot.scale
	var body := RigidBody3D.new()
	body.mass = maxf(0.35, float(sp.mass))
	body.collision_layer = 8
	body.collision_mask = 33
	body.linear_damp = 0.12
	body.angular_damp = 0.20
	body.physics_material_override = _fruit_phys_mat
	body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	add_child(body)
	body.global_position = slot.world_xf.origin
	body.global_basis = slot.world_xf.basis.orthonormalized()

	var col := CollisionShape3D.new()
	var shp := SphereShape3D.new()
	shp.radius = maxf(0.08, rad * 0.85)
	col.shape = shp
	body.add_child(col)

	var vis := MeshInstance3D.new()
	# REUSES the exact single-source shared ArrayMesh from Fruits!
	vis.mesh = Fruits.get_mesh(slot.type)
	vis.scale = Vector3.ONE * slot.scale
	vis.visibility_range_end = 135.0
	body.add_child(vis)

	# Distinct golden-angle radial scatter so EVERY fruit flies in its own direction!
	var angle := float(idx) * 2.3999632 + _rng.randf_range(-0.35, 0.35) # golden angle
	var radial_2d := Vector2(cos(angle), sin(angle))
	var out_vec := (slot.world_xf.origin - stall_pos)
	out_vec.y = 0.0
	if out_vec.length_squared() > 0.02:
		radial_2d = (radial_2d * 0.65 + Vector2(out_vec.x, out_vec.z).normalized() * 0.35).normalized()
	var base_spd := clampf(closing * 0.55, 5.5, 16.0)
	var ring_boost := 0.7 + 0.85 * (float(idx % maxi(1, total)) / float(maxi(1, total)))
	var scatter := Vector3(radial_2d.x, 0.0, radial_2d.y) * (_rng.randf_range(4.2, 11.5) * ring_boost)
	var lift := Vector3.UP * _rng.randf_range(3.8, 10.2)
	body.linear_velocity = dir * (base_spd * _rng.randf_range(0.15, 0.85)) + scatter + lift
	body.angular_velocity = Vector3(
		_rng.randf_range(-12.0, 12.0),
		_rng.randf_range(-12.0, 12.0),
		_rng.randf_range(-12.0, 12.0)
	)
	var rec := DynBody.new()
	rec.body = body
	rec.is_fruit = true
	rec.fruit_type = slot.type
	rec.radius = rad
	dyn_bodies.append(rec)
	launched_fruits += 1

func _active_count(is_fruit: bool) -> int:
	var c := 0
	for d: DynBody in dyn_bodies:
		if d.is_fruit == is_fruit and is_instance_valid(d.body):
			c += 1
	return c

func _evict_oldest(is_fruit: bool) -> void:
	for i in dyn_bodies.size():
		var d: DynBody = dyn_bodies[i]
		if d.is_fruit == is_fruit:
			if is_instance_valid(d.body):
				_freeze_to_memo(d.body)
				d.body.queue_free()
			dyn_bodies.remove_at(i)
			return

func _step_bodies(dt: float, car: CharacterBody3D) -> void:
	if dyn_bodies.is_empty():
		return
	var focus := Vector2(car.position.x, car.position.z) if car else Vector2.ZERO
	var keep: Array[DynBody] = []
	for d: DynBody in dyn_bodies:
		d.age += dt
		if not is_instance_valid(d.body):
			continue
		var far := car != null and Vector2(d.body.position.x, d.body.position.z).distance_squared_to(focus) > 130.0 * 130.0
		if d.age >= DEBRIS_LIFE or (far and d.age > 4.0) or d.body.position.y < -90.0:
			if d.body.position.y >= -90.0:
				_freeze_to_memo(d.body)
			d.body.queue_free()
			continue
		keep.append(d)
	dyn_bodies = keep

func _freeze_to_memo(body: RigidBody3D) -> void:
	if not is_inside_tree():
		return
	var vis: MeshInstance3D = null
	for c: Node in body.get_children():
		if c is MeshInstance3D:
			vis = c
			break
	if not vis or not vis.mesh:
		return
	while memos.size() >= MAX_MEMOS:
		var old: Memo = memos.pop_front()
		if is_instance_valid(old.node):
			old.node.queue_free()
	var copy := MeshInstance3D.new()
	copy.mesh = vis.mesh
	copy.visibility_range_end = 110.0
	add_child(copy)
	copy.global_transform = vis.global_transform
	var m := Memo.new()
	m.node = copy
	m.expires = clock + 40.0
	memos.append(m)

func _step_memos(_dt: float, car: CharacterBody3D) -> void:
	if memos.is_empty():
		return
	var focus := Vector2(car.position.x, car.position.z) if car else Vector2.ZERO
	var keep: Array[Memo] = []
	for m: Memo in memos:
		if not is_instance_valid(m.node):
			continue
		var close := car != null and Vector2(m.node.position.x, m.node.position.z).distance_squared_to(focus) < 40.0 * 40.0
		if clock >= m.expires and not close:
			m.node.queue_free()
			continue
		keep.append(m)
	memos = keep

func reset() -> void:
	for d: DynBody in dyn_bodies:
		if is_instance_valid(d.body):
			d.body.queue_free()
	dyn_bodies.clear()
	for m: Memo in memos:
		if is_instance_valid(m.node):
			m.node.queue_free()
	memos.clear()
	broken_count = 0
	launched_fruits = 0
	clock = 0.0
	for e: StallEntry in stalls:
		e.broken = false
		for mi: MeshInstance3D in e.part_nodes:
			if is_instance_valid(mi):
				mi.visible = true
		for slot: FruitSlot in e.fruits:
			slot.detached = false
			if is_instance_valid(slot.mm):
				slot.mm.set_instance_transform(slot.index, slot.local_xf)
	people.reset()

func total_fruit_instances() -> int:
	var n := 0
	for e: StallEntry in stalls:
		n += e.fruits.size()
	return n
