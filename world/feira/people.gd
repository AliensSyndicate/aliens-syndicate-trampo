extends Node3D
## GPU-animated vendors and shoppers for the Praça da República "Feira Livre"
## and the isolated street stalls across São Paulo.
## Reuses the existing Cast.library() (cast.res + living.gdshader + pages.png)
## so characters share the exact same art style and animation shaders.

const Cast = preload("../crowd/cast.gd")
const Layout = preload("layout.gd")
const Relief = preload("../city_relief.gd")
const LivingShader = preload("../crowd/living.gdshader")
const ShadeShader = preload("../crowd/shade.gdshader")

const SEEN_RANGE := 130.0
# Metros da câmera até onde cada nível de detalhe é usado.
const DETAIL := [18.0, 45.0, SEEN_RANGE]
const WALKERS := 72
# Faixas por onde se passeia: os dois corredores e o meio, atrás das bancas.
const LANES := [36.0, 37.4, 44.3, 45.7, 52.3, 53.6]
const VENDOR_OFFSET := -1.32 # Behind the stall counter (local -Z)

class Actor:
	var type_idx := 0
	var role := "vendor" # "vendor" | "walker"
	var stall_id := ""
	var char_name := "clerk"
	var clips: Dictionary = {}
	var look := 0
	var height := 1.7
	var tag := 0.0
	var pos := Vector3.ZERO
	var home := Vector3.ZERO
	var yaw := 0.0
	var home_yaw := 0.0
	var clip := "idle"
	var home_clip := "talk"
	var first := 0
	var frames := 1
	var rate := 24.0
	var looped := true
	var stride := 0.0
	var frame := 0.0
	var began := 0.0
	var old_frame := 0
	# Walker patrol state
	var waypoint_a := Vector2.ZERO
	var waypoint_b := Vector2.ZERO
	var target := Vector2.ZERO
	var speed := 1.25
	var pause_timer := 0.0
	# Whether walking back after a fright, and which way to turn while stopped.
	var returning := false
	var face := 0.0
	# Startle state when a car hits a nearby stall
	var scared := 0.0
	var flee_dir := Vector2.ZERO

var actors: Array[Actor] = []
var clock := 0.0
var _types: Array = []
var _name_to_idx := {}
var _groups := {} # type_idx -> Array[Actor]
var _pools := {}  # type_idx -> [MultiMesh of each level of detail]
var _shade_pool: MultiMesh
var _shade_node: MultiMeshInstance3D
var _ready_gpu := false
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.seed = 20261231
	if _types.is_empty():
		_init_cast()
	_populate()
	if DisplayServer.get_name() != "headless":
		_build_pools()

func setup_headless() -> void:
	_rng.seed = 20261231
	if _types.is_empty():
		_init_cast()
	if actors.is_empty():
		_populate()

func _init_cast() -> void:
	_types = Cast.library()
	_name_to_idx.clear()
	for i in _types.size():
		_name_to_idx[_types[i].name] = i

func _pick_char(wanted: String) -> String:
	if _name_to_idx.has(wanted):
		return wanted
	for fallback: String in ["clerk", "uncle", "cook", "student", "tourist", "director"]:
		if _name_to_idx.has(fallback):
			return fallback
	return _types[0].name if not _types.is_empty() else ""

func _make_actor(char_name: String, role: String, pos: Vector3, yaw: float, home_clip: String) -> Actor:
	var resolved := _pick_char(char_name)
	var tidx: int = _name_to_idx[resolved]
	var data: Dictionary = _types[tidx]
	var a := Actor.new()
	a.type_idx = tidx
	a.char_name = resolved
	a.role = role
	a.clips = data.clips
	a.height = float(data.height)
	a.look = Cast.dressed(resolved, int(data.look), int(data.look) + _rng.randi() % maxi(1, int(data.looks)), hash(pos))
	a.tag = float(a.look) + a.height * 0.1
	a.pos = pos
	a.home = pos
	a.yaw = yaw
	a.home_yaw = yaw
	a.home_clip = home_clip if a.clips.has(home_clip) else "idle"
	_set_clip(a, a.home_clip)
	a.frame = _rng.randf() * float(maxi(1, a.frames))
	actors.append(a)
	_groups.get_or_add(tidx, []).append(a)
	return a

func _set_clip(a: Actor, name: String) -> void:
	var key: String = name if a.clips.has(name) else ("idle" if a.clips.has("idle") else str(a.clips.keys()[0]))
	if a.clip == key and a.looped:
		return
	a.old_frame = _pose_row(a)
	var d: Array = a.clips[key]
	a.clip = key
	a.first = int(d[0])
	a.frames = maxi(1, int(d[1]))
	a.rate = float(d[2])
	a.looped = float(d[3]) > 0.0
	a.stride = float(d[4])
	a.frame = 0.0
	a.began = clock

func _pose_row(a: Actor) -> int:
	if a.stride > 0.0:
		return a.first + int(fposmod(a.frame, float(a.frames)))
	var at := a.frame + (clock - a.began) * a.rate
	if a.looped:
		return a.first + int(fmod(maxf(0.0, at), float(a.frames)))
	return a.first + mini(int(maxf(0.0, at)), a.frames - 1)

func _populate() -> void:
	# 1. One vendor standing behind EVERY stall and every cart of the feira
	for s: Dictionary in Layout.all_stalls():
		var yaw: float = s.yaw
		var basis := Basis(Vector3.UP, yaw)
		var vpos: Vector3 = _on_ground((s.pos as Vector3) + basis * Vector3(0.0, 0.0, VENDOR_OFFSET))
		var clip := "talk" if _rng.randf() > 0.3 else "idle"
		var a := _make_actor(str(s.vendor), "vendor", vpos, yaw, clip)
		a.stall_id = str(s.id)
	var cart_vendors := ["cook", "uncle", "clerk", "student"]
	var carts := Layout.market_carts()
	for i in carts.size():
		var c: Array = carts[i]
		var yaw: float = c[2]
		var vpos := _on_ground((c[1] as Vector3) + Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, -1.25))
		_make_actor(cart_vendors[i % cart_vendors.size()], "vendor", vpos, yaw, "talk" if i % 3 else "idle")

	# 2. Lively shoppers walking and browsing the Praça da República feira livre!
	var cast_pool := ["student", "tourist", "clerk", "director", "runner", "musician", "courier", "grandma", "grandpa", "boy", "girl", "cook", "uncle", "fan", "fanwoman"]
	for i in WALKERS:
		var lane_z: float = LANES[i % LANES.size()] + _rng.randf_range(-0.35, 0.35)
		var ax := -659.0 + _rng.randf_range(0.0, 6.0)
		var bx := -611.0 - _rng.randf_range(0.0, 6.0)
		var sx := lerpf(ax, bx, _rng.randf())
		var wp_a := Vector2(ax, lane_z)
		var wp_b := Vector2(bx, lane_z + _rng.randf_range(-0.5, 0.5))
		var start_p := _on_ground(Vector3(sx, 0.0, lane_z))
		var target := wp_b if i % 2 == 0 else wp_a
		var yaw := atan2(target.x - sx, target.y - lane_z)
		var a := _make_actor(cast_pool[i % cast_pool.size()], "walker", start_p, yaw, "walk")
		a.waypoint_a = wp_a
		a.waypoint_b = wp_b
		a.target = target
		a.speed = _rng.randf_range(0.95, 1.55)
		a.pause_timer = _rng.randf_range(0.0, 2.0) if i % 6 == 0 else 0.0

	# Shoppers standing right in front of the stalls and carts browsing/talking
	var fronts := []
	for s: Dictionary in Layout.market_stalls():
		fronts.append([s.pos, s.yaw, str(s.id), 1.95])
	for c: Array in carts:
		fronts.append([c[1], c[2], "", 1.6])
	for f: Array in fronts:
		var yaw: float = f[1]
		var basis := Basis(Vector3.UP, yaw)
		var spos := _on_ground((f[0] as Vector3) + basis * Vector3(_rng.randf_range(-0.85, 0.85), 0.0, float(f[3])))
		var face_yaw := yaw + PI + _rng.randf_range(-0.35, 0.35)
		var ch: String = cast_pool[_rng.randi() % cast_pool.size()]
		var clip: String = ["wait", "talk", "idle"][_rng.randi() % 3]
		var a := _make_actor(ch, "browser", spos, face_yaw, clip)
		a.stall_id = f[2]

	# 3. A few curious shoppers at isolated landmark stalls
	var iso_list := Layout.isolated_stalls()
	for i in [0, 1, 2, 4, 6]:
		var s: Dictionary = iso_list[i]
		var yaw: float = s.yaw
		var basis := Basis(Vector3.UP, yaw)
		var spos: Vector3 = (s.pos as Vector3) + basis * Vector3(_rng.randf_range(-0.7, 0.7), 0.0, 2.05)
		spos.y = Relief.terrain(spos.x, spos.z)
		var a := _make_actor(cast_pool[(i + 5) % cast_pool.size()], "browser", spos, yaw + PI, "wait")
		a.stall_id = str(s.id)

func _on_ground(at: Vector3) -> Vector3:
	var lift := 0.05 if Layout.PAD_RECT.has_point(Vector2(at.x, at.z)) else 0.0
	return Vector3(at.x, Relief.terrain(at.x, at.z) + lift, at.z)

func _build_pools() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = LivingShader
	var pack := Cast.pack
	mat.set_shader_parameter("bones", pack.get_meta("bones"))
	mat.set_shader_parameter("looks", pack.get_meta("looks"))
	mat.set_shader_parameter("pages", load("res://world/crowd/pages.png"))

	for tidx: int in _groups:
		var list: Array = _groups[tidx]
		var levels := []
		for level in DETAIL.size():
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = _types[tidx].meshes[level]
			mm.instance_count = list.size()
			mm.visible_instance_count = 0
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			node.material_override = mat
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
			levels.append(mm)
		_pools[tidx] = levels

	var shade_mat := ShaderMaterial.new()
	shade_mat.shader = ShadeShader
	shade_mat.set_shader_parameter("sun", Vector2(0.37, -0.6))
	shade_mat.set_shader_parameter("range", SEEN_RANGE)
	var quad := PlaneMesh.new()
	quad.size = Vector2(2.0, 2.0)
	_shade_pool = MultiMesh.new()
	_shade_pool.transform_format = MultiMesh.TRANSFORM_3D
	_shade_pool.use_custom_data = true
	_shade_pool.mesh = quad
	_shade_pool.instance_count = actors.size()
	_shade_pool.visible_instance_count = actors.size()
	_shade_node = MultiMeshInstance3D.new()
	_shade_node.multimesh = _shade_pool
	_shade_node.material_override = shade_mat
	_shade_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shade_node)
	_ready_gpu = true
	_flush_visuals()

func scare_near(origin: Vector3, radius: float, impact_vel: Vector3) -> void:
	var dir_imp := Vector2(impact_vel.x, impact_vel.z).normalized()
	for a: Actor in actors:
		var d2 := Vector2(a.pos.x - origin.x, a.pos.z - origin.z).length_squared()
		if d2 <= radius * radius:
			var away := Vector2(a.pos.x - origin.x, a.pos.z - origin.z).normalized()
			if away.length_squared() < 0.01:
				away = dir_imp.orthogonal() if dir_imp.length_squared() > 0.01 else Vector2.RIGHT
			a.flee_dir = (away + dir_imp * 0.35).normalized()
			a.scared = _rng.randf_range(3.2, 5.5)
			_set_clip(a, "run" if a.clips.has("run") else "dodge")

# Where a walker has to move aside to: others close by or ahead, and a car coming.
func _avoid(a: Actor, cur: Vector2, dir: Vector2, near: Dictionary, car_at: Vector2, car_vel: Vector2) -> Vector2:
	var push := Vector2.ZERO
	var right := Vector2(-dir.y, dir.x)
	var cell := Vector2i((cur / 1.4).floor())
	for x in range(-1, 2):
		for y in range(-1, 2):
			for b: Actor in near.get(cell + Vector2i(x, y), []):
				if b == a:
					continue
				var to := Vector2(b.pos.x, b.pos.z) - cur
				var gap := to.length()
				if gap < 0.6:
					push -= (to / gap if gap > 0.01 else right) * (0.6 - gap) * 3.0
				var side := to.dot(right)
				if gap < 1.4 and to.dot(dir) > 0.0 and absf(side) < 0.6:
					push += right * (1.0 if side <= 0.05 else -1.0) * (0.6 - absf(side)) * 2.0
	var speed := car_vel.length()
	if speed > 1.0:
		var d := cur - car_at
		var course := car_vel / speed
		var ahead := d.dot(course)
		var side := d.dot(Vector2(-course.y, course.x))
		if ahead > -2.0 and ahead < 4.0 + speed * 0.8 and absf(side) < 2.4:
			push += Vector2(-course.y, course.x) * (1.0 if side >= 0.0 else -1.0) * 4.0
	return push.limit_length(4.0)

func step(dt: float, car: CharacterBody3D = null) -> void:
	clock += dt
	# Desviar só importa para quem está perto: longe da feira, ninguém vê.
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var watched := not cam or Vector2(cam.global_position.x, cam.global_position.z).distance_to(Layout.MARKET_CENTER) < 90.0
	var near := {}
	if watched:
		for a: Actor in actors:
			near.get_or_add(Vector2i((Vector2(a.pos.x, a.pos.z) / 1.4).floor()), []).append(a)
	var car_at := Vector2(car.position.x, car.position.z) if car else Vector2.INF
	var car_vel := Vector2(car.velocity.x, car.velocity.z) if car else Vector2.ZERO
	for a: Actor in actors:
		if a.scared > 0.0:
			a.scared -= dt
			var flee_speed := 4.4
			a.pos.x += a.flee_dir.x * flee_speed * dt
			a.pos.z += a.flee_dir.y * flee_speed * dt
			a.pos = _on_ground(a.pos)
			a.yaw = lerp_angle(a.yaw, atan2(a.flee_dir.x, a.flee_dir.y), clampf(dt * 8.0, 0.0, 1.0))
			if a.stride > 0.0:
				a.frame += (flee_speed * dt / a.stride) * float(a.frames)
			if a.scared <= 0.0:
				# Walks back to the post instead of popping up there.
				a.returning = a.role != "walker"
				a.pause_timer = 0.0
				_set_clip(a, "walk")
			continue

		if a.returning:
			var back := Vector2(a.home.x - a.pos.x, a.home.z - a.pos.z)
			if back.length() < 0.2:
				a.returning = false
				a.pos = a.home
				a.yaw = a.home_yaw
				_set_clip(a, a.home_clip)
				continue
			var way := back.normalized()
			var went := minf(back.length(), 1.2 * dt)
			a.pos = _on_ground(a.pos + Vector3(way.x, 0.0, way.y) * went)
			a.yaw = lerp_angle(a.yaw, atan2(way.x, way.y), clampf(dt * 6.0, 0.0, 1.0))
			if a.stride > 0.0:
				a.frame += (went / a.stride) * float(a.frames)
			continue

		if a.role != "walker":
			continue
		if a.pause_timer > 0.0:
			a.pause_timer -= dt
			a.yaw = lerp_angle(a.yaw, a.face, clampf(dt * 4.0, 0.0, 1.0))
			# A car on the way ends the chat.
			if car_vel.length() > 1.0 and car_at.distance_to(Vector2(a.pos.x, a.pos.z)) < 3.0 + car_vel.length() * 0.8:
				a.pause_timer = 0.0
			if a.pause_timer <= 0.0:
				_set_clip(a, "walk")
			continue
		var cur := Vector2(a.pos.x, a.pos.z)
		var to := a.target - cur
		var dist := to.length()
		if dist < 0.35:
			a.target = a.waypoint_a if a.target.distance_squared_to(a.waypoint_b) < 0.5 else a.waypoint_b
			if _rng.randf() < 0.35:
				_browse(a)
			continue
		var dir := to / dist
		# Halfway along, some stop to look at a stall.
		if _rng.randf() < dt * 0.03:
			_browse(a)
			continue
		var step_d := minf(dist, a.speed * dt)
		var push := _avoid(a, cur, dir, near, car_at, car_vel) if watched else Vector2.ZERO
		var move := dir * step_d + push * dt
		cur += move
		# Never far from the lane: the stalls are on both sides.
		var home_lane := lerpf(a.waypoint_a.y, a.waypoint_b.y, clampf(inverse_lerp(a.waypoint_a.x, a.waypoint_b.x, cur.x), 0.0, 1.0))
		cur.y = clampf(cur.y, home_lane - 0.8, home_lane + 0.8)
		dir = move.normalized() if move.length_squared() > 0.000001 else dir
		a.pos = _on_ground(Vector3(cur.x, 0.0, cur.y))
		a.yaw = lerp_angle(a.yaw, atan2(dir.x, dir.y), clampf(dt * 6.0, 0.0, 1.0))
		if a.stride > 0.0:
			a.frame += (step_d / a.stride) * float(a.frames)

	if _ready_gpu:
		_flush_visuals()

# Stops for a moment, turning to the nearest row of stalls.
func _browse(a: Actor) -> void:
	var row := 0.0
	var best := INF
	for r: Array in Layout.ROWS:
		if absf(float(r[0]) - a.pos.z) < best:
			best = absf(float(r[0]) - a.pos.z)
			row = float(r[0])
	a.face = 0.0 if row > a.pos.z else PI
	a.pause_timer = _rng.randf_range(1.6, 4.5)
	var doing := ["wait", "talk", "phone", "idle"].filter(func(c): return a.clips.has(c))
	_set_clip(a, doing[_rng.randi() % doing.size()] if doing else "idle")

func _flush_visuals() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if not cam:
		return
	var eye := cam.global_position
	var shade_idx := 0
	for tidx: int in _groups:
		var levels: Array = _pools[tidx]
		var used := [0, 0, 0]
		var lo := [Vector3.INF, Vector3.INF, Vector3.INF]
		var hi := [-Vector3.INF, -Vector3.INF, -Vector3.INF]
		for a: Actor in _groups[tidx]:
			var d := eye.distance_to(a.pos)
			if d > SEEN_RANGE:
				continue
			var level := 0 if d < DETAIL[0] else (1 if d < DETAIL[1] else 2)
			var mm: MultiMesh = levels[level]
			var i: int = used[level]
			used[level] = i + 1
			var xf := Transform3D(Basis(Vector3.UP, a.yaw), a.pos)
			mm.set_instance_transform(i, xf)
			var blend := clampf(1.0 - (clock - a.began) * 6.5, 0.0, 0.999)
			mm.set_instance_custom_data(i, Color(float(_pose_row(a)), float(a.old_frame), blend, a.tag))
			_shade_pool.set_instance_transform(shade_idx, xf)
			_shade_pool.set_instance_custom_data(shade_idx, Color(0, 0, 0, a.tag))
			shade_idx += 1
			lo[level] = (lo[level] as Vector3).min(a.pos - Vector3(1.5, 0.5, 1.5))
			hi[level] = (hi[level] as Vector3).max(a.pos + Vector3(1.5, 2.5, 1.5))
		for level in levels.size():
			var mm: MultiMesh = levels[level]
			mm.visible_instance_count = used[level]
			if used[level] > 0:
				mm.custom_aabb = AABB(lo[level], (hi[level] as Vector3) - (lo[level] as Vector3))
	_shade_pool.visible_instance_count = shade_idx

func reset() -> void:
	for a: Actor in actors:
		a.pos = a.home
		a.yaw = a.home_yaw
		a.scared = 0.0
		a.returning = false
		a.pause_timer = 0.0
		_set_clip(a, a.home_clip)
	if _ready_gpu:
		_flush_visuals()
