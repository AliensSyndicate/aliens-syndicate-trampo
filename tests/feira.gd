class_name TestFeira
extends SceneTree
## Verifies the Fortnite-style destructible fruit market ("Feira Livre"):
##   - Each of the 13 fruit meshes is built ONCE and reused across all replicas.
##   - Praça da República hosts rows of all 8 stall types, carts, vendors & a crowd.
##   - 8 isolated single stalls (one of each type) sit at distinct São Paulo spots.
##   - Hitting a stall breaks it into multiple structural RigidBody3D pieces AND
##     launches every fruit as its own RigidBody3D in divergent directions.
##   - Vendors and shoppers scatter when a stall is struck.
##   - reset() restores every stall, fruit replica, and actor cleanly.

const FeiraMarket = preload("../world/feira/market.gd")
const Layout = preload("../world/feira/layout.gd")
const Fruits = preload("../world/feira/fruits.gd")

var failures := 0

func check(ok: bool, title: String, detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ", title, " ", detail)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	Fruits.clear_cache()
	var market := FeiraMarket.new()
	root.add_child(market)
	market.people.setup_headless()
	await physics_frame

	# 1. Single-source fruit catalog
	var total_fruits := market.total_fruit_instances()
	check(Fruits.build_count == Fruits.TYPES.size(), "each fruit mesh built exactly once", [Fruits.build_count, Fruits.TYPES.size()])
	check(total_fruits >= 400, "hundreds of fruit replicas instanced from shared meshes", total_fruits)
	var batched := {}
	for key: Array in market.fruit_batches:
		batched[key[0]] = true
	check(batched.size() == Fruits.TYPES.size(), "all 13 fruit types replicated via MultiMesh batches", batched.size())

	# 2. All 8 market stalls + 8 isolated stalls
	var feira_kinds := {}
	var iso_kinds := {}
	var iso_positions: Array[Vector2] = []
	var banana_stall: FeiraMarket.StallEntry = null
	for s: FeiraMarket.StallEntry in market.stalls:
		if s.zone == "feira":
			feira_kinds[s.kind] = true
			if s.kind == Layout.KIND_BANANA:
				banana_stall = s
		else:
			iso_kinds[s.kind] = true
			iso_positions.append(Vector2(s.pos.x, s.pos.z))
	check(market.stalls.size() == 32, "32 total stalls (24 feira + 8 isolated)", market.stalls.size())
	check(feira_kinds.size() == 8, "all 8 stall types present in Praça da República feira", feira_kinds.keys())
	check(iso_kinds.size() == 8, "all 8 stall types placed as isolated single stalls", iso_kinds.keys())

	# Confirm isolated stalls are spread apart across the map
	var min_iso_dist := INF
	for i in iso_positions.size():
		for j in range(i + 1, iso_positions.size()):
			min_iso_dist = minf(min_iso_dist, iso_positions[i].distance_to(iso_positions[j]))
	check(min_iso_dist > 50.0, "isolated stalls distributed across distinct city spots", min_iso_dist)

	# 3. Vendors & shoppers populated and moving
	var vendors := 0
	var walkers := 0
	for a in market.people.actors:
		if a.role == "vendor":
			vendors += 1
		elif a.role == "walker":
			walkers += 1
	check(vendors == 52, "a vendor behind each stall and each cart of the feira", vendors)
	check(walkers >= 60, "shoppers walking along the feira aisle", walkers)
	var sample_walker = null
	for a in market.people.actors:
		if a.role == "walker" and a.pause_timer <= 0.0:
			sample_walker = a
			break
	var before_w: Vector3 = sample_walker.pos
	market.people.step(0.5)
	check(sample_walker.pos.distance_to(before_w) > 0.2, "walkers actively move along the market promenade", sample_walker.pos.distance_to(before_w))

	# Walkers go around one another instead of through.
	var pairs := 0
	var samples := 0
	for i in 60 * 30:
		market.people.step(1.0 / 60.0)
		if i % 30:
			continue
		var all: Array = market.people.actors.filter(func(a): return a.role == "walker")
		samples += all.size()
		for j in all.size():
			for k in range(j + 1, all.size()):
				pairs += int(Vector2(all[j].pos.x - all[k].pos.x, all[j].pos.z - all[k].pos.z).length() < 0.35)
	check(pairs < samples * 0.01, "walkers do not walk through one another", [pairs, samples])

	# 4. Impact breaks stall into structural debris + independent diverging fruits
	check(banana_stall != null, "found banana stall for impact test")
	var expected_fruits := banana_stall.fruits.size()
	var expected_parts := banana_stall.part_defs.size()
	market.hit_stall(banana_stall, Vector3(0, 0, -18), banana_stall.pos + Vector3(0, 0, 2.5))
	await physics_frame

	var part_bodies := 0
	var fruit_bodies: Array[RigidBody3D] = []
	for d in market.dyn_bodies:
		if d.is_fruit:
			fruit_bodies.append(d.body)
		else:
			part_bodies += 1
	check(banana_stall.broken, "stall marked broken on hit")
	check(part_bodies == expected_parts, "all structural parts detached as RigidBody3D", [part_bodies, expected_parts])
	check(fruit_bodies.size() == expected_fruits, "every single fruit detached as its own RigidBody3D", [fruit_bodies.size(), expected_fruits])

	# Verify fruits fly in DIFFERENT directions (angle spread check!)
	var dirs: Array[Vector2] = []
	var reused_ok := true
	var banana_mesh := Fruits.get_mesh("banana_bunch")
	for fb: RigidBody3D in fruit_bodies:
		var flat := Vector2(fb.linear_velocity.x, fb.linear_velocity.z)
		if flat.length() > 0.5:
			dirs.append(flat.normalized())
		for c: Node in fb.get_children():
			if c is MeshInstance3D and c.mesh != banana_mesh:
				reused_ok = false
	var distinct_quadrants := {}
	for v: Vector2 in dirs:
		var q := Vector2i(1 if v.x >= 0 else -1, 1 if v.y >= 0 else -1)
		distinct_quadrants[q] = true
	check(reused_ok, "flying fruit RigidBody3D nodes reuse the exact single shared mesh")
	check(distinct_quadrants.size() >= 3, "fruits scatter across multiple distinct directions", distinct_quadrants.size())

	# Confirm nearby vendor/shoppers got startled
	var scared_count := 0
	for a in market.people.actors:
		if a.scared > 0.0:
			scared_count += 1
	check(scared_count >= 2, "nearby vendors and shoppers flee on stall impact", scared_count)

	# 5. Reset restores everything cleanly
	market.reset()
	await physics_frame
	var restored_fruits := 0
	for slot in banana_stall.fruits:
		if not slot.detached:
			restored_fruits += 1
	check(not banana_stall.broken and market.dyn_bodies.is_empty() and restored_fruits == expected_fruits, "reset restores stalls, fruits, and clears debris", [restored_fruits, expected_fruits])

	print("Total feira fruits=%d, stalls=%d, unique_meshes=%d, actors=%d" % [total_fruits, market.stalls.size(), Fruits.build_count, market.people.actors.size()])
	quit(int(failures > 0))
