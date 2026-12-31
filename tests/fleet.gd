class_name TestFleet
extends SceneTree
## Validates the standardized vehicle fleet: shared Master Material, normalized
## LODs, diversity of models/colors/Brazilian liveries, deterministic multiplayer
## picks, LRU cache bound, weather/lighting uniforms, and FleetScaler hysteresis.
const FleetCatalog = preload("../world/fleet_catalog.gd")
const VehicleMaterials = preload("../world/materials/vehicle_materials.gd")
const FleetScaler = preload("../world/view/fleet_scaler.gd")
const Body = preload("../world/traffic_body.gd")
const Traffic = preload("../world/traffic.gd")

var failures := 0

func check(ok: bool, title: String, detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ", title, " ", detail)
	if not ok:
		failures += 1

func _initialize() -> void:
	var master := VehicleMaterials.master()
	check(master is ShaderMaterial and master.shader != null, "master shader compiles")

	# 1. Verify all 20 baked meshes exist, share the single master material, sit on ground, and fit standardized targets
	var imported := 0
	var packs := {}
	var bad_lods := 0
	var oversized := 0
	var bad_ground := 0
	for entry: Dictionary in FleetCatalog.ENTRIES:
		if entry.pack == "procedural":
			continue
		var m := FleetCatalog.load_mesh_sync(entry.id)
		if m:
			imported += 1
			packs[entry.pack] = packs.get(entry.pack, 0) + 1
			if m.surface_get_material(0) != master:
				failures += 1
				print("FAIL material mismatch on ", entry.id)
			var bb := m.get_aabb()
			var sz := bb.size
			if absf(bb.position.y) > 0.05:
				bad_ground += 1
				print("  off-ground: ", entry.id, " min_y=", bb.position.y)
			var lim: Vector3 = Body.SIZES[entry.kind]
			if sz.z > lim.z * 1.15 or sz.x > lim.x * 1.15 or sz.y > lim.y * 1.25:
				oversized += 1
				print("  oversized: ", entry.id, " mesh=", sz, " collider=", lim)
			var surf := m.surface_get_arrays(0)
			if surf[Mesh.ARRAY_VERTEX].is_empty():
				bad_lods += 1
	check(imported == 20, "all 20 imported vehicle meshes load", imported)
	check(packs.size() == 3, "all 3 packs represented", packs)
	check(bad_lods == 0, "all meshes have geometry")
	check(bad_ground == 0, "all meshes sit flush on ground Y=0", bad_ground)
	check(oversized == 0, "all meshes fit standardized collision envelopes", oversized)
	check(FleetCatalog.available_count() == 27, "catalog has 27 total base models", FleetCatalog.available_count())

	# 1b. Verify all 4 player vehicles use standardized meshes from the exact same fleet pack
	const Vehicle = preload("../world/vehicle.gd")
	var player_ok := true
	for vname: String in Vehicle.NAMES:
		var v := Vehicle.open(vname)
		var pm := FleetCatalog.load_mesh_sync(v.model_id)
		if not pm:
			player_ok = false
			print("  missing player model: ", vname, " -> ", v.model_id)
		else:
			var diff: Vector3 = (pm.get_aabb().size - v.size).abs()
			if diff.x > 0.05 or diff.y > 0.05 or diff.z > 0.05:
				player_ok = false
				print("  player mismatch: ", vname, " mesh=", pm.get_aabb().size, " tres=", v.size)
	check(player_ok, "all 4 player vehicles match fleet pack meshes & sizes")

	# 2. LRU cache bound
	check(FleetCatalog._cache.size() <= FleetCatalog.MAX_CACHED_MESHES, "LRU cache bounded", [FleetCatalog._cache.size(), FleetCatalog.MAX_CACHED_MESHES])

	# 3. Fleet diversity over a 200-slot sample
	var models := {}
	var colors := {}
	var liveries := {}
	var sirens := 0
	for i in 200:
		var look := Traffic.looks(i)
		var p := FleetCatalog.pick(i, look[0])
		models[p.id] = true
		colors[p.body.to_html(false)] = true
		liveries[p.livery] = true
		if p.siren:
			sirens += 1
	check(models.size() >= 18, "high model diversity across traffic", models.size())
	check(colors.size() >= 15, "high color diversity across traffic", colors.size())
	check(liveries.size() >= 6, "Brazilian liveries represented", liveries.keys())
	check(sirens > 0, "emergency vehicles enable sirens", sirens)

	# 4. Deterministic multiplayer pick
	var p1 := FleetCatalog.pick(17, Body.Kind.CAR)
	var p2 := FleetCatalog.pick(17, Body.Kind.CAR)
	check(p1.id == p2.id and p1.body == p2.body and p1.livery == p2.livery, "deterministic pick for multiplayer parity")

	# 5. Global environment uniforms (lighting / rain / wetness)
	VehicleMaterials.apply_environment(0.8, 0.9, 0.7)
	check(is_equal_approx(master.get_shader_parameter("env_night"), 0.8), "env_night updated")
	check(is_equal_approx(master.get_shader_parameter("env_wet"), 0.9), "env_wet updated")
	check(is_equal_approx(master.get_shader_parameter("env_rain"), 0.7), "env_rain updated")
	VehicleMaterials.apply_environment(0.0, 0.0, 0.0)

	# 6. FleetScaler hysteresis and multiplayer lock
	var sc := FleetScaler.new()
	# Single slow window must NOT drop tier
	var dropped := false
	for i in 90:
		if sc.sample(0.030):
			dropped = true
	check(not dropped and sc.tier == 0, "hysteresis ignores single slow window")
	# Second sustained slow window DOES drop tier 0 -> 1
	for i in 90:
		sc.sample(0.030)
	check(sc.tier == 1, "sustained load drops to tier 1", sc.tier)
	check(sc.density_factor(true) == 1.0 and sc.density_factor(false) == 1.0, "tier 1 reduces LOD/detail before NPC count")
	# Push to tier 2 & 3
	for i in 400:
		sc.sample(0.030)
	check(sc.tier == 3, "sustained overload reaches tier 3", sc.tier)
	check(sc.density_factor(true) == 1.0, "multiplayer density stays locked at 1.0")
	check(sc.density_factor(false) < 0.7, "solo density reduces at tier 3", sc.density_factor(false))
	# Sustained fast frames recover smoothly (3 tiers * 5 windows * 2.0 s = 30 s)
	for i in 3200:
		sc.sample(0.010)
	check(sc.tier == 0, "sustained headroom recovers to tier 0", sc.tier)

	# 7. Healthy 30 FPS cap must NOT drop tier (wall clock 33.3 ms is expected!)
	sc.reset()
	for i in 600:
		sc.sample(1.0 / 30.0, -1.0, 30)
	check(sc.tier == 0, "steady 30 FPS cap without work_ms stays at tier 0", sc.tier)
	# Real measured work time >85% of 30 FPS budget (33.3 ms * 0.85 = 28.3 ms) DOES drop
	for i in 150:
		sc.sample(1.0 / 30.0, 30.0, 30)
	check(sc.tier == 1, "heavy work_ms at 30 FPS drops to tier 1", sc.tier)
	# Real measured work time <58% of 30 FPS budget (33.3 ms * 0.58 = 19.3 ms) DOES recover
	for i in 350:
		sc.sample(1.0 / 30.0, 15.0, 30)
	check(sc.tier == 0, "healthy work_ms at 30 FPS recovers to tier 0", sc.tier)

	FleetCatalog.clear_cache()
	quit(int(failures > 0))
