class_name TestMemory
extends SceneTree
## Verifies short-term memory persistence when leaving an area and turning back:
## - Vehicles (driving, parked, wrecked)
## - Broken sidewalk props (visual debris kept while spot is down / within MEMORY)
## - BreakableProps debris (static visual debris kept after physics piece TTL)
## - Crowd roamers, pets, stray dogs and street scenes (cats, flocks, talks, stalls, carts, benches)
const Tiers = preload("../world/tiers.gd")
const Body = preload("../world/traffic_body.gd")
const Kind = Body.Kind
const Agent = preload("../world/crowd/agent.gd")
const Mode = Agent.Mode
const BreakableProps = preload("../world/breakable_props.gd")

const DT := 1.0 / 60.0
var failures := 0

func check(ok: bool, title: String, detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ", title, " ", detail)
	if not ok:
		failures += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	preload("../services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	preload("arena.gd").install(current_scene)
	var tour := current_scene.get_node("Tour")
	var traffic: Node = tour.traffic
	var crowd: Node = tour.crowd
	var car: Node3D = tour.car
	var cam: Camera3D = tour.get_node("Camera")
	await physics_frame
	await physics_frame
	tour.set_physics_process(false)

	# Hide camera away so we test persistence/recall without sight blocking.
	cam.position = Vector3(0, 900, 0)
	cam.look_at(Vector3(0, 2000, 1))

	# --- 1. Vehicles (driving, parked, wrecked) ---
	var driving: Body = null
	var parked: Body = null
	var wreck: Body = null
	for npc: Body in traffic.vehicles:
		if not npc.way or npc.loose:
			continue
		if npc.parked and not parked:
			parked = npc
		elif not npc.parked and not driving:
			driving = npc
		elif not npc.parked and not wreck:
			wreck = npc
	check(driving != null and wreck != null, "found driving and wreckable vehicles")
	var drive_way = driving.way
	var drive_dist := driving.distance
	var drive_id := driving.id
	var wreck_pos := wreck.position
	var wreck_id := wreck.id
	wreck.strike(Vector3.FORWARD * 18, wreck.position + Vector3.BACK * 2)
	traffic.list_wrecks()
	traffic.put_away(driving)
	traffic.put_away(wreck)
	check(traffic.car_memory.has(drive_id) and traffic.car_memory.has(wreck_id), "put_away remembers driving and wrecked cars")
	if parked:
		var parked_way = parked.way
		var parked_dist := parked.distance
		var parked_id := parked.id
		traffic.put_away(parked)
		check(traffic.car_memory.has(parked_id), "put_away remembers parked car")
		# Force room in quota and recall right around parked spot.
		var p_at: Vector3 = parked_way.ground(parked_dist, parked_way.bay)
		traffic.look_from(p_at + Vector3(30, 0, 0))
		traffic.explore(0)
		traffic.company[0] = maxi(0, traffic.quota[0] - 5)
		var recalled_parked := false
		for i in 20:
			if traffic.recall_cars(0) and parked.parked and parked.way == parked_way:
				recalled_parked = true
				break
		check(recalled_parked and absf(parked.distance - parked_dist) < 0.5, "parked car recalled at same spot", [parked.way == parked_way, parked.distance - parked_dist])

	# Recall driving car.
	var d_at: Vector3 = drive_way.ground(drive_dist)
	traffic.look_from(d_at + Vector3(30, 0, 0))
	traffic.explore(0)
	traffic.company[0] = maxi(0, traffic.quota[0] - 5)
	var recalled_drive := false
	for i in 20:
		if traffic.recall_cars(0) and driving.way == drive_way:
			recalled_drive = true
			break
	check(recalled_drive and absf(driving.distance - drive_dist) < 0.5, "driving car recalled on same street", [driving.way == drive_way, driving.distance - drive_dist])

	# Recall wrecked car.
	traffic.look_from(wreck_pos + Vector3(30, 0, 0))
	traffic.explore(0)
	var recalled_wreck := false
	for i in 20:
		if traffic.recall_cars(0) and wreck.loose:
			recalled_wreck = true
			break
	check(recalled_wreck and wreck.loose and wreck.collision_layer == 16 and wreck.position.distance_to(wreck_pos) < 0.5, "wrecked car recalled intact as wreck", wreck.position.distance_to(wreck_pos))

	# Expiry clears car memory.
	traffic.put_away(driving)
	traffic.clock += Tiers.MEMORY + 1.0
	traffic.prune_memory()
	check(not traffic.car_memory.has(drive_id), "car memory expires after Tiers.MEMORY")

	# --- 2. Broken sidewalk props debris memory ---
	traffic.clock = 0.0
	var fragile: Body = null
	for p: Body in traffic.props:
		if p.spot and p.kind in [Kind.POLE, Kind.BENCH, Kind.BARRICADE, Kind.BIN, Kind.CONE]:
			fragile = p
			break
	check(fragile != null, "found sidewalk prop to break")
	var spot = fragile.spot
	fragile.strike(Vector3.FORWARD * 20, fragile.position + Vector3.BACK * 2)
	traffic.put_away(fragile)
	check(traffic.debris_memory.has(spot.id) and not traffic.debris_memory[spot.id].meshes.is_empty(), "non-tree broken prop keeps visual debris in memory", spot.id)
	check(spot.owner == null and not traffic.ruins.standing(spot.id), "spot remains empty and marked down while debris is remembered")
	traffic.ruins.mark(spot.id, spot.at, false)
	traffic.prune_memory()
	check(not traffic.debris_memory.has(spot.id), "debris memory cleans up when spot mends")

	# --- 3. BreakableProps visual debris memory ---
	var br := BreakableProps.new()
	root.add_child(br)
	var ent := br.register(Vector3(10, 0, 10), 0.5, 6.0, 220.0, true, BreakableProps.Style.GREEN_TREE)
	br.hit_entry(ent, Vector3(0, 0, -20), ent.pos + Vector3(0, 0, 2))
	check(ent.broken and br.pieces.size() == 3, "breakable tree spawns 3 physics pieces")
	br.step(BreakableProps.MAX_LIFE + 0.5, car)
	check(br.pieces.is_empty() and br.debris_memos.size() == 3, "expired physics pieces become static debris memos", [br.pieces.size(), br.debris_memos.size()])
	car.position = Vector3(500, 0, 500)
	br.step(Tiers.MEMORY + 1.0, car)
	check(br.debris_memos.is_empty(), "breakable debris memos expire after Tiers.MEMORY")
	br.queue_free()

	# --- 4. Crowd roamers, pets & scenes memory ---
	tour.restart()
	await physics_frame
	cam.position = Vector3(0, 900, 0)
	cam.look_at(Vector3(0, 2000, 1))
	crowd.town = traffic
	crowd.focus = Vector2.ZERO
	var sample_roamer: Agent = null
	for a: Agent in crowd.roamers:
		if a.mode == Mode.WALK and a.place.distance_to(crowd.focus) < 80:
			sample_roamer = a
			break
	var sample_scene = null
	for sc in crowd.scenes:
		if sc.spot and sc.spot.at.distance_to(crowd.focus) < 80:
			sample_scene = sc
			break
	check(sample_roamer != null and sample_scene != null, "found active roamer and scene near start")
	var saved_r_pos := sample_roamer.place
	var saved_r_id := sample_roamer.id
	var saved_s_spot = sample_scene.spot
	var saved_s_id: int = saved_s_spot.id

	# Leave the area far past GONE and recycle.
	crowd.watch(car, traffic)
	crowd.focus = saved_r_pos + Vector2(crowd.GONE + 80.0, 0)
	traffic.focus = crowd.focus
	for i in 60:
		crowd.look += 1
		crowd.renew()
	crowd.arrange()
	check(crowd.roamer_memory.has(saved_r_id), "left-behind roamer stored in crowd memory")
	check(crowd.scene_memory.has(saved_s_id), "left-behind scene stored in crowd memory")

	# Return near the saved spot before expiry.
	crowd.focus = saved_r_pos + Vector2(25.0, 0)
	traffic.focus = crowd.focus
	crowd.movers.clear()
	for i in 80:
		if sample_roamer.mode != Mode.AWAY and sample_roamer.place.distance_to(saved_r_pos) < 1.0:
			break
		crowd.recall_roamers()
	check(sample_roamer.mode != Mode.AWAY and sample_roamer.place.distance_to(saved_r_pos) < 1.0, "same roamer recalled at saved position", sample_roamer.place.distance_to(saved_r_pos))

	# Verify roamer with pet is also remembered and recalled together.
	var pet_owner: Agent = null
	for owner: Agent in crowd.pets:
		if owner.mode == Mode.WALK:
			pet_owner = owner
			break
	if pet_owner:
		var pet: Agent = crowd.pets[pet_owner]
		var saved_o_pos := pet_owner.place
		var saved_p_pos := pet.place
		crowd.watch(car, traffic)
		crowd.focus = saved_o_pos + Vector2(crowd.GONE + 80.0, 0)
		traffic.focus = crowd.focus
		for i in 60:
			crowd.look += 1
			crowd.renew()
		check(crowd.roamer_memory.has(pet_owner.id) and crowd.roamer_memory[pet_owner.id].has_pet, "roamer with pet remembered together")
		crowd.focus = saved_o_pos + Vector2(25.0, 0)
		traffic.focus = crowd.focus
		crowd.movers.clear()
		for i in 80:
			if pet_owner.mode != Mode.AWAY and pet_owner.place.distance_to(saved_o_pos) < 1.0:
				break
			crowd.recall_roamers()
		check(pet_owner.place.distance_to(saved_o_pos) < 1.0 and pet.place.distance_to(saved_p_pos) < 1.0, "owner and pet recalled together", [pet_owner.place.distance_to(saved_o_pos), pet.place.distance_to(saved_p_pos)])

	crowd.focus = saved_s_spot.at + Vector2(25.0, 0)
	traffic.focus = crowd.focus
	crowd.arrange()
	check(saved_s_spot.host == sample_scene, "same scene recalled at saved spot")

	# Reset clears all memory.
	tour.restart()
	check(traffic.car_memory.is_empty() and traffic.debris_memory.is_empty() and crowd.roamer_memory.is_empty() and crowd.scene_memory.is_empty(), "restart clears all memory maps")

	quit(int(failures > 0))
