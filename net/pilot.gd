extends RefCounted
# Real-physics autonomous driver for bots: used identically on the dedicated server
# (net/server.gd) and in local solo play (net/local_match.gd).
# - Sweeps collision layer 1 so cars never pass through walls or buildings.
# - Separates and exchanges momentum with other players, bots, and traffic NPCs.
# - Follows real A* street routes to each job's pickup and dropoff kerbs, stops to
#   load/unload, earns real pay+bonus, and fails jobs honestly if late.
const Soil = preload("../world/soil.gd")
const Streets = preload("../world/streets.gd")
const Body = preload("../world/traffic_body.gd")
const Market = preload("../work/market.gd")
const Job = preload("../work/job.gd")
const Grid = preload("grid.gd")
const Routes = preload("../work/routes.gd")
const Clash = preload("clash.gd")

enum Mission { CRUISE, TO_PICKUP, LOADING, TO_DROPOFF, UNLOADING }

const WALL_NORMAL_Y := 0.55
const FLOOR_NORMAL_Y := 0.45
const BUMPER_HEIGHT := 0.85
const WALL_MARGIN := 0.14
const LOOK_DIST := 36.0
const STOP_GAP := 1.4
const PASS_WIDTH := 3.15
const ARRIVE_DIST := 9.5
const ARRIVE_SPEED := 1.2

class Driver:
	var route: Routes.Route
	var along := 0.0
	var speed := 0.0
	var cruise := 16.0
	var skill := 1.0
	# Lateral bump velocity (m/s) and smooth steering offsets.
	var streets: Streets
	var pass_car: Node3D
	var pass_right := Vector3.ZERO
	var pass_offset := 0.0
	var drift := Vector3.ZERO
	var blocked := 0.0
	var around := 0.0
	var avoid_side := 0.0
	var avoid_speed := INF
	# Reaction countdown before picking the next job (1.5-4.0 s, human-like).
	var job_wait := 2.0
	var stop_timer := 0.0
	var mission := Mission.CRUISE
	var job: Job
	var route_points := PackedVector2Array()
	var route_level := NAN
	var route_idx := 0
	var goal_pos := Vector2.ZERO
	var repath_timer := 0.0
	# Braking / front wheel lock for network pose and visual dress.
	var braking := false
	var lock := 0.0
	# Stuck detection & reverse recovery.
	var stuck_time := 0.0
	var reverse_time := 0.0
	var reverse_steer := 0.0
	var last_check_pos := Vector3.ZERO
	var last_check_timer := 0.0
	# Straight launch corridor off the starting grid so bots accelerate forward cleanly.
	var launch_left := 0.0
	var launch_origin := Vector3.ZERO
	var launch_dir := Vector3.ZERO
	# Contact cooldown per seat for Clash impulses.
	var bump_rest := {}
	# Counters for diagnostics & automated tests.
	var wall_hits := 0
	var car_hits := 0

static func start(d: Driver,car: Node3D,streets: Streets,random: RandomNumberGenerator) -> void:
	d.streets = streets
	d.route = null
	d.along = 0.0
	d.pass_car = null
	d.pass_offset = 0.0
	d.drift = Vector3.ZERO
	d.speed = 0.0
	d.skill = random.randf_range(0.76,1.06)
	var base_top: float = car.data.top_speed if "data" in car and car.data else 23.0
	d.cruise = clampf(base_top*random.randf_range(0.80,0.98),15.5,24.5)
	# Human-like reaction delay before picking the very first offer.
	d.job_wait = random.randf_range(0.8,2.3)
	d.mission = Mission.CRUISE
	d.job = null
	d.route_points = PackedVector2Array()
	d.route_idx = 0
	d.stop_timer = 0.0
	d.blocked = 0.0
	d.around = 0.0
	d.avoid_side = 0.0
	d.avoid_speed = INF
	d.stuck_time = 0.0
	d.reverse_time = 0.0
	d.launch_left = 0.0
	d.launch_origin = car.position
	d.launch_dir = -car.basis.z
	d.last_check_pos = car.position
	d.last_check_timer = 0.5
	d.bump_rest.clear()

# Holds a clean straight launch down the avenue from the starting grid for `dist` metres.
static func launch(d: Driver,car: Node3D,dist: float) -> void:
	d.launch_left = maxf(0.0,dist)
	d.launch_origin = car.position
	d.launch_dir = Vector3(-car.basis.z.x,0.0,-car.basis.z.z).normalized()
	if d.launch_dir.length_squared()<0.5:
		d.launch_dir = Vector3(1.0,0.0,0.0)

# Thrown aside by a blow, in metres per second.
static func shove(d: Driver,push: Vector3) -> void:
	d.drift += Vector3(push.x,0,push.z)
	d.drift = d.drift.limit_length(22.0)
	d.speed *= 0.65

# --- Mission routing & real pickup/dropoff execution ------------------------

static func _plan_route(d: Driver,car: Node3D,market: Market,target_stop: Job.Stop) -> bool:
	if not market.routes or not target_stop or not target_stop.way:
		return false
	var nose := Vector2(-car.basis.z.x,-car.basis.z.z)
	var here := Vector2(car.position.x,car.position.z)
	var from := market.routes.locate(here,nose,car.position.y)
	var trip := market.routes.find(from,nose,[target_stop.way,target_stop.along],true,here)
	if not trip or trip.line.is_empty():
		return false
	trip.append_lane(target_stop.road,NAN)
	trip.speed_limits()
	d.route = trip
	d.route_points = trip.line
	d.route_idx = 0
	d.along = 0.0
	d.goal_pos = target_stop.road
	d.repath_timer = 2.0
	return true

static func _forget_route(d: Driver) -> void:
	d.route = null
	d.route_points = PackedVector2Array()
	d.route_idx = 0
	d.route_level = NAN
	d.along = 0.0
	d.repath_timer = 0.0
	d.pass_car = null
	d.around = 0.0
	d.pass_offset = 0.0

static func _clear_mission(d: Driver,random: RandomNumberGenerator) -> void:
	d.job = null
	d.mission = Mission.CRUISE
	_forget_route(d)
	d.stop_timer = 0.0
	d.job_wait = random.randf_range(1.5,4.0)

# The market validates speed, level, clear line of sight and distance at both stops.
static func work(d: Driver,dt: float,random: RandomNumberGenerator,market: Market,seat: int,car: Node3D = null) -> bool:
	var w: Market.Worker = market.workers.get(seat)
	if not w:
		return false
	if not car:
		car = w.car
	if d.job and w.holding!=d.job:
		_clear_mission(d,random)
	if d.mission==Mission.CRUISE:
		# Decide while still heading straight so the first junction is in the plan.
		d.job_wait -= dt
		if d.job_wait>0.0:
			return false
		d.job = market.claim_best(seat)
		if not d.job:
			d.job_wait = random.randf_range(1.0,2.2)
			return false
		d.mission = Mission.TO_PICKUP
		d.goal_pos = d.job.from.road
		_plan_route(d,car,market,d.job.from)
		return false
	var stop := d.job.target()
	if d.mission in [Mission.LOADING,Mission.UNLOADING]:
		d.stop_timer -= dt
		if d.stop_timer>0.0:
			return false
		if d.mission==Mission.UNLOADING and market.deliver_holding(seat):
			_clear_mission(d,random)
			return true
		if d.mission==Mission.LOADING:
			market.collect_holding(seat)
		# If bumped away while stopped, approach the same stop again.
		d.mission = Mission.TO_DROPOFF if d.job.aboard() else Mission.TO_PICKUP
		_forget_route(d)
		d.goal_pos = d.job.target().road
		_plan_route(d,car,market,d.job.target())
		return false
	if absf(d.speed)<ARRIVE_SPEED and w.at().distance_to(stop.road)<ARRIVE_DIST and market.is_at(w,stop):
		d.mission = Mission.UNLOADING if d.job.aboard() else Mission.LOADING
		d.stop_timer = random.randf_range(1.3,2.3)
		d.reverse_time = 0.0
		return false
	d.repath_timer -= dt
	if d.repath_timer<=0.0:
		d.repath_timer = 2.0
		if not d.route or w.at().distance_to(d.route_points[d.route_idx])>12.0:
			_plan_route(d,car,market,stop)
	return false

# --- Raycast helpers (collision layer 1: buildings, walls, ground) ----------

static func _ray_wall(space: PhysicsDirectSpaceState3D,from: Vector3,to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from,to,1)
	var hit := space.intersect_ray(q)
	if hit and absf(hit.normal.y)<WALL_NORMAL_Y:
		return hit
	return {}

static func _ray_ground(space: PhysicsDirectSpaceState3D,at: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.8,at+Vector3.DOWN*3.5,1)
	var hit := space.intersect_ray(q)
	if hit and hit.normal.y>FLOOR_NORMAL_Y:
		return hit
	return {}

static func _side_clear(d: Driver,space: PhysicsDirectSpaceState3D,car: Node3D,side: float,vehicles: Array,others: Array) -> bool:
	var half_w: float = car.size.x*0.5
	var right := car.basis.x
	var fwd := -car.basis.z
	var origin := car.position+Vector3.UP*BUMPER_HEIGHT
	var target := origin+right*side*PASS_WIDTH
	if d.launch_left>0:
		var lane := Grid.aside(target)
		if lane<3.0 or lane>10.7:
			return false
	elif d.streets:
		for reach: float in [0.0,6.0,12.0]:
			var p := target+fwd*reach
			if d.streets.kerb(Vector2(p.x,p.z))> -half_w:
				return false
	if not _ray_wall(space,origin,target).is_empty():
		return false
	if not _ray_wall(space,target,target+fwd*16.0).is_empty():
		return false
	for list: Array in [vehicles,others]:
		for o in list:
			if not o or o==car:
				continue
			if "visible" in o and not o.visible:
				continue
			if absf(o.position.y-car.position.y)>1.8:
				continue
			var local := car.to_local(o.position)
			var o_size: Vector3 = o.size if "size" in o else Vector3(1.9,1.5,4.2)
			var lat_center := side*PASS_WIDTH
			if local.z<7.0 and local.z> -18.0 and absf(local.x-lat_center)<(half_w+o_size.x*0.5+0.25):
				return false
	return true

# --- Navigation lookahead ---------------------------------------------------

# Only project on the local part of the route. A street can cross itself,
# and a later leg may be directly below a bridge the car is still on.
static func _sample_target(d: Driver,car: Node3D) -> Array:
	var here := Vector2(car.position.x,car.position.z)
	var look := clampf(4.0+absf(d.speed)*0.31,4.0,11.0)
	d.route_level = NAN
	if d.launch_left>0.0:
		var prog := (car.position-d.launch_origin).dot(d.launch_dir)
		if prog<d.launch_left:
			var aim := d.launch_origin+d.launch_dir*(prog+look)
			return [aim,d.cruise,INF]
		d.launch_left = 0.0
		if d.route:
			# The offer could have been taken after the car had already moved.
			var driven := (here-d.route_points[0]).length()
			d.route_idx = maxi(0,d.route.marks.bsearch(driven)-1)
	if not d.route:
		# Never steer across a block to a distant waypoint while waiting for a job.
		return [car.position-car.basis.z*look,0.0,INF]
	var pts := d.route_points
	var marks := d.route.marks
	var last := pts.size()-1
	var best := INF
	for i in range(maxi(0,d.route_idx-2),mini(last,d.route_idx+9)):
		var closest := Geometry2D.get_closest_point_to_segment(here,pts[i],pts[i+1])
		var gap := here.distance_squared_to(closest)
		if gap<best:
			best = gap
			d.route_idx = i
			d.along = marks[i]+pts[i].distance_to(closest)
	var k := d.route_idx
	d.route_level = d.route.levels[k]
	var cap := d.route.caps[k]
	var ahead := minf(d.route.length,d.along+look)
	while k<last and marks[k+1]<ahead:
		k += 1
	var goal := pts[k]
	if k<last:
		goal = goal.lerp(pts[k+1],clampf((ahead-marks[k])/(marks[k+1]-marks[k]),0,1))
	var remaining := maxf(d.route.length-d.along,here.distance_to(d.goal_pos))
	return [Vector3(goal.x,car.position.y,goal.y),cap,remaining]

# --- Predictive car-following & verified lane overtaking --------------------

static func look_ahead(d: Driver,car: Node3D,vehicles: Array,dt: float,others: Array = []) -> void:
	var forward := -car.basis.z
	var front: Node3D
	var nearest := INF
	var pace := 0.0
	for list: Array in [vehicles,others]:
		for other: Node3D in list:
			if not other or other==car or not other.visible:
				continue
			var gap := other.position-car.position
			if gap.length_squared()>LOOK_DIST*LOOK_DIST or absf(gap.y)>1.8:
				continue
			var ahead := forward.dot(gap)
			if ahead<=0.5:
				continue
			var width := Body.Blow.half(other.basis,other.size,car.basis.x)
			if absf(gap.dot(car.basis.x))>car.size.x*0.5+width+0.25:
				continue
			var free: float = ahead-car.size.z*0.5-Body.Blow.half(other.basis,other.size,forward)
			if free>=nearest:
				continue
			nearest = free
			front = other
			var velocity: Vector3 = (other.linear_velocity if other.loose else other.motion) if other is Body else other.velocity
			pace = maxf(0.0,velocity.dot(forward))
	d.avoid_speed = INF
	if d.around>0 and is_instance_valid(d.pass_car):
		if (car.position-d.pass_car.position).dot(forward)>(car.size.z+d.pass_car.size.z)*0.5+3.0:
			d.around = 0.0
	if not front:
		d.blocked = 0.0
		return
	# Leave room for the next reaction tick and for both vehicles to brake.
	var spare := maxf(0.0,nearest-STOP_GAP-0.14*maxf(d.speed,0))
	d.avoid_speed = minf(sqrt(pace*pace+19.0*spare),pace+spare*1.4)
	if nearest<STOP_GAP:
		d.avoid_speed = minf(d.avoid_speed,pace*0.75)
	var slower := pace<d.cruise-1.8 and (pace<2 or d.speed>pace+0.6)
	d.blocked = d.blocked+dt if slower and nearest<23.0 else 0.0
	if d.blocked<0.19 or d.around>0 or not car.is_inside_tree() or d.reverse_time>0:
		return
	if d.route and d.launch_left<=0 and (d.route.caps[d.route_idx]<13.0 or d.route.length-d.along<18):
		return
	# Keep the offset until the rear bumper clears the slower car.
	var space := car.get_world_3d().direct_space_state
	for side: float in [-1.0,1.0]:
		if _side_clear(d,space,car,side,vehicles,others):
			d.avoid_side = side
			d.pass_car = front
			d.pass_right = car.basis.x
			d.around = 3.6
			d.blocked = 0.0
			break

# --- Main physics step (wall sweep/slide + gravity + steering) --------------

static func drive(d: Driver,car: Node3D,dt: float,_streets: Streets) -> void:
	if dt<=0.0:
		return
	var in_world := car.is_inside_tree() and car.get_world_3d()!=null
	var space: PhysicsDirectSpaceState3D = car.get_world_3d().direct_space_state if in_world else null
	var half_l: float = car.size.z*0.5+WALL_MARGIN
	var info := _sample_target(d,car)
	var target: Vector3 = info[0]
	var road_cap: float = info[1]
	var dist_to_goal: float = info[2]

	d.around = maxf(0.0,d.around-dt)
	if d.around<=0.0:
		d.avoid_side = 0.0
		d.pass_car = null

	# Compute desired forward speed.
	var goal_speed := minf(d.cruise,road_cap)
	if d.mission in [Mission.TO_PICKUP,Mission.TO_DROPOFF] and is_finite(dist_to_goal):
		if dist_to_goal<34.0:
			var decel: float = maxf(6.5,car.data.braking*0.7)
			var stop_cap := sqrt(maxf(0.0,2.0*decel*maxf(0.0,dist_to_goal-2.5)))
			goal_speed = minf(goal_speed,stop_cap)
	goal_speed = minf(goal_speed,d.avoid_speed)
	if d.mission in [Mission.LOADING,Mission.UNLOADING]:
		goal_speed = 0.0

	# Proactive wall feelers (prevent ramming buildings before contact).
	var wall_bias := 0.0
	if space and d.reverse_time<=0.0:
		var feel_dist := clampf(4.5+absf(d.speed)*0.45,5.0,13.5)
		var origin := car.position+Vector3.UP*BUMPER_HEIGHT
		var fwd := -car.basis.z
		var right := car.basis.x
		var left_dir := (fwd-right*0.48).normalized()
		var right_dir := (fwd+right*0.48).normalized()
		var hit_c := _ray_wall(space,origin,origin+fwd*feel_dist)
		var hit_l := _ray_wall(space,origin,origin+left_dir*(feel_dist*0.85))
		var hit_r := _ray_wall(space,origin,origin+right_dir*(feel_dist*0.85))
		if not hit_c.is_empty():
			var d_c := origin.distance_to(hit_c.position)
			if d_c<half_l+2.2:
				goal_speed = minf(goal_speed,0.0)
			else:
				goal_speed = minf(goal_speed,maxf(3.0,(d_c-half_l)*1.6))
			var side_sign := -1.0 if hit_c.normal.dot(right)<0.0 else 1.0
			wall_bias += side_sign*0.7
		if not hit_l.is_empty():
			wall_bias += (1.0-origin.distance_to(hit_l.position)/(feel_dist*0.85))*0.85
		if not hit_r.is_empty():
			wall_bias -= (1.0-origin.distance_to(hit_r.position)/(feel_dist*0.85))*0.85

	# Stuck detection & reverse-and-turn recovery (also breaks traffic deadlocks).
	var want_move := (d.launch_left>0 or d.route!=null) and d.mission not in [Mission.LOADING,Mission.UNLOADING]
	if d.reverse_time>0.0:
		d.reverse_time = maxf(0.0,d.reverse_time-dt)
		goal_speed = -4.8
	elif want_move:
		d.last_check_timer -= dt
		if d.last_check_timer<=0.0:
			var moved := Vector2(car.position.x-d.last_check_pos.x,car.position.z-d.last_check_pos.z).length()
			d.last_check_pos = car.position
			d.last_check_timer = 0.6
			if moved<0.5:
				d.stuck_time += 0.6
				if d.stuck_time>=1.8:
					d.reverse_time = 0.95
					d.reverse_steer = -1.0 if wall_bias>=0.0 else 1.0
					d.stuck_time = 0.0
					d.repath_timer = 0.0
					d.around = 0.0
			else:
				d.stuck_time = 0.0
	else:
		d.stuck_time = 0.0

	if road_cap<12.0 or dist_to_goal<16.0:
		d.around = 0.0
	var offset := d.avoid_side*PASS_WIDTH if d.around>0 else 0.0
	d.pass_offset = move_toward(d.pass_offset,offset,dt*4.0)
	var steer_target := target+d.pass_right*d.pass_offset

	# Steering yaw update with realistic bounded turn rate.
	var to_target := Vector2(steer_target.x-car.position.x,steer_target.z-car.position.z)
	var desired_yaw := atan2(-to_target.x,-to_target.y) if to_target.length_squared()>0.25 else car.rotation.y
	var yaw_err := angle_difference(car.rotation.y,desired_yaw)-wall_bias*0.55
	var new_yaw := car.rotation.y
	if d.reverse_time>0.0:
		d.lock = clampf(d.reverse_steer*0.65,-0.8,0.8)
		new_yaw += d.reverse_steer*1.1*dt
	else:
		var turn_cap := lerpf(car.data.turn_slow,car.data.turn_fast,clampf(absf(d.speed)/car.data.top_speed,0.0,1.0))
		var speed_factor := clampf(absf(d.speed)/3.5,0.2,1.0)
		var turn_step := clampf(yaw_err*3.4,-turn_cap,turn_cap)*speed_factor
		d.lock = clampf(yaw_err*0.55,-0.85,0.85)
		new_yaw = car.rotation.y+turn_step*dt

	# Acceleration & braking matching real vehicle specs.
	var accel_rate: float = (car.data.acceleration if "data" in car and car.data else 8.0)*0.82*d.skill
	var brake_rate: float = (car.data.braking if "data" in car and car.data else 16.0)*0.92
	d.braking = goal_speed<d.speed-0.5
	d.speed = move_toward(d.speed,goal_speed,(brake_rate if d.braking else accel_rate)*dt)
	# Decay impact drift with tire scrub.
	d.drift *= exp(-4.2*dt)
	if d.drift.length_squared()<0.01:
		d.drift = Vector3.ZERO

	# Sweep the full footprint, including during reverse, slides and side impacts.
	var frame := Basis(Vector3.UP,new_yaw)
	if space and absf(new_yaw-car.rotation.y)>0.0001:
		var check := _hull(car,frame,Vector3.ZERO)
		if not space.intersect_shape(check,1).is_empty():
			new_yaw = car.rotation.y
			frame = car.basis
	var motion := (-frame.z*d.speed+d.drift)*dt
	var safe := _sweep(car,frame,motion,space)
	if safe<1.0:
		d.speed *= 0.25
		d.drift = Vector3.ZERO
		d.wall_hits += 1
	var next_pos := car.position+motion*safe

	# Sample directly under the car, not under a target a bend ahead.
	var ground := _ray_ground(space,next_pos) if space else {}
	var high := d.route_level
	if not ground.is_empty():
		high = ground.position.y
	elif is_nan(high):
		high = Soil.height(Vector2(next_pos.x,next_pos.z))
	if absf(high-car.position.y)>0.75:
		next_pos = car.position
		d.speed *= 0.25
	else:
		next_pos.y = high

	var actual := next_pos-car.position
	car.velocity = (actual/dt).limit_length(45.0)
	car.position = next_pos
	car.rotation = Vector3(0.0,wrapf(new_yaw,-PI,PI),0.0)

# --- Solid car-to-car & traffic collision resolution ------------------------

static func overlap(a: Transform3D,box_a: Vector3,b: Transform3D,box_b: Vector3) -> Vector3:
	var gap := a.origin-b.origin
	var best := Vector3.ZERO
	var least := INF
	for frame: Basis in [a.basis,b.basis]:
		for i: int in [0,2]:
			var to := Vector3(frame[i].x,0.0,frame[i].z).normalized()
			if to.length_squared()<0.001:
				continue
			if gap.dot(to)<0.0:
				to = -to
			var half_a := (absf(a.basis.x.dot(to))*box_a.x+absf(a.basis.z.dot(to))*box_a.z)*0.5
			var half_b := (absf(b.basis.x.dot(to))*box_b.x+absf(b.basis.z.dot(to))*box_b.z)*0.5
			var common := half_a+half_b-gap.dot(to)
			if common<=0.0:
				return Vector3.ZERO
			if common<least:
				least = common
				best = to*common
	return best

# The bumper lies above kerbs and follows the yaw of the entire body.
# Shared only for synchronous queries on the physics thread.
static var hulls := {}

static func _hull(car: Node3D,frame: Basis,motion: Vector3) -> PhysicsShapeQueryParameters3D:
	var q: PhysicsShapeQueryParameters3D = hulls.get(car.size)
	if not q:
		q = PhysicsShapeQueryParameters3D.new()
		q.shape = BoxShape3D.new()
		q.shape.size = Vector3(car.size.x+0.04,0.48,car.size.z+0.04)
		q.collision_mask = 1
		hulls[car.size] = q
	q.transform = Transform3D(frame,car.position+Vector3.UP*BUMPER_HEIGHT)
	q.motion = motion
	return q

static func _sweep(car: Node3D,frame: Basis,motion: Vector3,space: PhysicsDirectSpaceState3D) -> float:
	if not space or motion.length_squared()<0.0000001:
		return 1.0
	var result := space.cast_motion(_hull(car,frame,motion))
	return result[0] if not result.is_empty() else 0.0

static func _safe_push(car: Node3D,shift: Vector3) -> Vector3:
	var space := car.get_world_3d().direct_space_state if car.is_inside_tree() else null
	var applied := shift*_sweep(car,car.basis,shift,space)
	car.position += applied
	return applied

# Resolves overlap and momentum between two bot cars (50/50 split, wall-safe).
static func resolve_bot_pair(a: Node3D,da: Driver,b: Node3D,db: Driver,now_ms: float) -> void:
	var gap := a.position-b.position
	if gap.length_squared()>=64.0 or absf(gap.y)>=1.8:
		return
	var out := overlap(a.transform,a.size,b.transform,b.size)
	if out==Vector3.ZERO:
		return
	var half := out*0.5
	var pushed_a := _safe_push(a,half)
	var leftover := out-pushed_a
	var pushed_b := _safe_push(b,-leftover)
	# If b hit a wall too, give remaining separation back to a.
	var remaining := leftover+pushed_b
	if remaining.length_squared()>0.0004:
		_safe_push(a,remaining)
	var way := out.normalized()
	var id_a := a.get_instance_id()
	var id_b := b.get_instance_id()
	if now_ms>float(da.bump_rest.get(id_b,-100000.0)):
		var closing_vec: Vector3 = b.velocity-a.velocity
		var closing := maxf(0.0,closing_vec.dot(way))
		if closing>Clash.TOUCH:
			da.bump_rest[id_b] = now_ms+Clash.APART*1000.0
			db.bump_rest[id_a] = now_ms+Clash.APART*1000.0
			da.car_hits += 1
			db.car_hits += 1
			var share := Clash.brought(way,b.velocity,a.velocity)
			var give_a := way*Clash.change(closing,a.mass,b.mass,1.0-share)
			var give_b := -way*Clash.change(closing,b.mass,a.mass,share)
			shove(da,give_a)
			shove(db,give_b)
		else:
			da.speed *= 0.88
			db.speed *= 0.88

# Prevents a bot from driving through active NPC traffic vehicles.
static func resolve_traffic(d: Driver,car: Node3D,vehicles: Array) -> void:
	for npc: Body in vehicles:
		if not npc or not npc.visible:
			continue
		if npc.position.distance_squared_to(car.position)>=100.0 or absf(npc.position.y-car.position.y)>=1.8:
			continue
		var out := overlap(car.transform,car.size,npc.transform,npc.size)
		if out==Vector3.ZERO:
			continue
		_safe_push(car,out)
		var way := out.normalized()
		var n_vel: Vector3 = npc.linear_velocity if npc.loose else npc.motion
		var closing := maxf(0.0,(n_vel-car.velocity).dot(way))
		if closing>0.8:
			if npc.loose:
				npc.shove(car.velocity,car.position+Vector3.UP*BUMPER_HEIGHT,Body.Blow.between(car.transform,car.size,npc.transform,npc.size),car.mass)
			else:
				var blow := Body.Blow.between(car.transform,car.size,npc.transform,npc.size,car.velocity-npc.motion)
				if blow:
					npc.strike(car.velocity,car.position+Vector3.UP*BUMPER_HEIGHT,blow,car.mass)
			shove(d,way*minf(closing*npc.resistance(car.mass),10.0))
			d.speed *= 0.65
			d.car_hits += 1
		else:
			d.speed *= 0.82
