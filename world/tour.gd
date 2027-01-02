extends Node3D
signal restarted
# Another player and this car ran into each other.
signal clashed(other: Node3D,at: Vector3,closing: float)
const Plan = preload("city_plan.gd")
const Network = preload("roads/network.gd")
const Soil = preload("soil.gd")
const Streets = preload("streets.gd")
const Walks = preload("crowd/walks.gd")
const Profile = preload("view/profile.gd")
const Preferences = preload("../services/preferences.gd")
const Traffic = preload("traffic.gd")
const Flora = preload("flora/flora.gd")
const VehicleMaterials = preload("materials/vehicle_materials.gd")
const Keyboard = preload("../services/keyboard.gd")
const Grid = preload("../net/grid.gd")
const Match = preload("../net/match.gd")
# The automatic drives start near these places.
const SIGHTS := [Vector2(-470,688),Vector2(-556,-141),Vector2(-251,-351),Vector2(205,300)]
var route_index := 0
var path := Curve3D.new()
var streets: Streets
# The streets of the city. Everybody who needs them asks here.
var network: Network = load(Network.HERE)
# The solid ground can only be measured once the first physics step has begun.
var landed := false
var distance := 0.0
const MIN_MAP_SIZE := 220.0
# The whole square, with a margin around it.
const MAX_MAP_SIZE := 1800.0
var aerial := false:
	set(value):
		aerial = value
		traffic.billboards(not value)
		if value:
			map_user_pan = false
			map_size = MAX_MAP_SIZE if paused else 720.0
			map_focus = Vector2.ZERO if paused else Vector2(car.position.x,car.position.z)
var map_focus := Vector2.ZERO
var map_size := MAX_MAP_SIZE
var map_user_pan := false
var car := preload("car.gd").new()
var paused := false
var manual := true
var controls := {}
# Hold time sets the turn angle continuously: tiny tap nudges, long hold whips into a powerslide.
const STEER_START := 0.08
const STEER_FULL := 0.50
const STEER_EXP := 1.6
const WHIP_START := 0.40
const WHIP_FULL := 0.70
var steer_dir := 0
var steer_hold := 0.0

static func steer_curve(held: float) -> float:
	var t := clampf(held/STEER_FULL,0.0,1.0)
	return lerpf(STEER_START,1.0,pow(t,STEER_EXP))

static func whip_curve(held: float) -> float:
	return clampf((held-WHIP_START)/(WHIP_FULL-WHIP_START),0.0,1.0)

func shape_steer(raw: int,brake: bool,dt: float) -> Vector2:
	if car.held or raw==0:
		steer_dir = 0
		steer_hold = 0.0
		return Vector2.ZERO
	if raw!=steer_dir:
		steer_dir = raw
		steer_hold = 0.0
	if car.is_on_floor() and brake and not car.reversing and car.speed>8.0:
		steer_hold = maxf(STEER_FULL,WHIP_FULL)
		return Vector2(float(raw),1.0)
	steer_hold = minf(steer_hold+dt,maxf(STEER_FULL,WHIP_FULL))
	return Vector2(float(raw)*steer_curve(steer_hold),whip_curve(steer_hold))
# The brake was touched since the last step, even if the finger is gone by now.
var braked := false
# A single brake pedal is held without reversing: stop and allow look-around.
var hold_brake := false
# Dedicated reverse pedal held in alternative/reversed layouts.
var force_reverse := false
# Free look-around while holding a single brake pedal in the default layout.
var look_active := false
var look_yaw := 0.0
var look_pitch := 0.0
var trigger := false
# The match on the network, or null when the player drives alone.
var net: Node = preload("../services/scene_router.gd").session
# Who the match is: the network, the local one or nobody.
var table: Node
# In such a match the menu stops this car, and nothing else.
var menu := false
var traffic: Traffic = preload("../net/guest.gd").new() if net else Traffic.new()
var crowd := preload("crowd/crowd.gd").new()
var work := preload("../work/shift.gd").new()
var stage := preload("../audio/stage.gd").new()
var sparks := preload("sparks.gd").new()
var breakable := preload("breakable_props.gd").new()
var feira := preload("feira/market.gd").new()
var skid := preload("skid.gd").new()
var quality := preload("view/quality.gd").new()
var pace := preload("view/pace.gd").new()
var metrics: Node
# Brings the city as the car goes. The track of the tests has none.
var stream: Node3D:
	get:
		return stream if is_instance_valid(stream) else null
# Steps that the people have not taken yet, and where the car was before the first.
var owed := 0
var was := Transform3D.IDENTITY
var heading := 0.0
# How hard the picture still trembles after a blow, from 0 to 1.
var shake := 0.0
# Microseconds spent, read and cleared by metrics.gd.
var costs := {drive=0,net=0,view=0}
# Chase camera presets chosen in Settings: classic high view vs low close arcade view.
const CAMERA_MODES := {
	"default":{back=9.0,y=4.7,aim_ahead=6.0,aim_y=0.0,fov=58.0,fov_nitro=65.0},
	"close":{back=6.2,y=2.75,aim_ahead=10.0,aim_y=0.35,fov=66.0,fov_nitro=74.0},
}
var camera_mode: String = "default"
# Whether the player wants to feel it in the hand, until when nothing else is felt, and
# the last one: milliseconds and strength.
var vibrates: bool = true
var quiet := 0
var hummed := Vector2.ZERO
var aerial_sky: Environment

func _ready() -> void:
	vibrates = Preferences.read("vibration",true)
	refresh_camera_mode()
	var labels := preload("city_labels.gd").new()
	add_child(labels)
	aerial_sky = $"../World".environment.duplicate()
	aerial_sky.fog_enabled = false
	aerial_sky.background_mode = Environment.BG_COLOR
	aerial_sky.background_color = Color("273448")
	car.take(preload("vehicle.gd").chosen())
	if net:
		net.tour = self
		traffic.net = net
		car.home = net.place()
	else:
		car.home = Grid.place(0)
	table = net
	if not net and preload("../services/scene_router.gd").simulate:
		table = preload("../net/local_match.gd").new()
		table.tour = self
	car.collision_layer = 4
	car.collision_mask = 17|Flora.TRUNKS
	add_child(car)
	add_child(traffic)
	if table and not net:
		add_child(table)
	add_child(crowd)
	add_child(work)
	traffic.struck.connect(crowd.crash)
	add_child(sparks)
	add_child(skid)
	traffic.felt.connect(blow)
	car.bumped.connect(func(at: Vector3,force: float):
		tremble(force/22)
		knock(HEAVY,force)
		sparks.burst(at,-car.velocity.normalized()*force*0.4+Vector3.UP*2,sparks.DUST))
	car.landed.connect(touch_down)
	stream = $"../Centro".stream
	add_child(quality)
	add_child(pace)
	if OS.is_debug_build() and DisplayServer.get_name()!="headless":
		metrics = preload("metrics.gd").new()
		metrics.tour = self
		metrics.traffic = traffic
		metrics.crowd = crowd
		metrics.stage = stage
		metrics.work = work
		add_child(metrics)
	Soil.survey(get_world_3d(),func(x: float,z: float) -> float: return Plan.point(x,z).y)
	settle_in(Streets.open(network))
	if net:
		net.cast()
	var start_behind := Vector3.BACK.rotated(Vector3.UP,car.rotation.y)
	$Camera.position = car.position + start_behind*9.0 + Vector3.UP*4.7
	$Camera.look_at(car.position - start_behind*6.0)
	if table and table.phase==Match.Phase.GRID:
		camera_step(0.0)
	add_child(stage)
	# After the ground was surveyed: a trunk is not ground.
	add_child(breakable)
	add_child(feira)
	feira.register_poles(breakable)
	add_child(Flora.new(true, breakable))
	var weather := preload("weather.gd").new()
	add_child(weather)
	# Trees and palms break into flying pieces on impact instead of acting as solid walls.
	var screen := DisplayServer.get_name()!="headless"
	add_child(preload("scenery.gd").new(self if screen else null,weather if screen else null,breakable))
	add_child(preload("carrinhos/carts.gd").new(breakable,screen))

# Hands the streets of a map to everybody who lives in them.
func settle_in(map: Streets) -> void:
	streets = map
	Walks.streets = map
	traffic.settle_in(map)
	if table and not net and table.roster.is_empty():
		table.deal()
	else:
		restart()

func restart() -> void:
	if net or table and table.phase!=table.Phase.WAITING or table and not table.roster.is_empty():
		car.home = table.place()
	traffic.grid_hold = holding_grid()
	car.reset()
	gather()
	traffic.visible = manual
	crowd.visible = manual
	work.reset()
	work.visible = manual
	heading = car.rotation.y
	paused = false
	trigger = false
	distance = 0
	controls.clear()
	hold_brake = false
	force_reverse = false
	look_active = false
	look_yaw = 0.0
	look_pitch = 0.0
	steer_dir = 0
	steer_hold = 0.0
	shake = 0
	sparks.clear()
	skid.clear()
	restarted.emit()

# Everybody and everything starts again around the car, wherever it has been put.
func gather() -> void:
	if stream:
		stream.arrive(PackedVector3Array([car.position]))
	traffic.look_from(car.position)
	crowd.focus = traffic.focus
	owed = 0
	traffic.reset()
	breakable.reset()
	feira.reset()
	crowd.reset()

func next() -> void:
	if manual:
		manual = false
		route_index = 0
	else:
		route_index = (route_index+1)%4
	path = streets.drive(SIGHTS[route_index])
	restart()

func at(offset: float) -> Vector3:
	var p := path.sample_baked(fposmod(distance+offset,path.get_baked_length()))
	# The line was drawn before the ground under most of it was there. In a tunnel, or on
	# a viaduct, the line knows better.
	var here := Soil.ground(Vector2(p.x,p.z))
	return p if absf(p.y-here.y)>1 and streets.on_ramp(p) else here

# The cars of the match are on the grid, or have just left it.
func holding_grid() -> bool:
	if not table:
		return false
	match table.phase:
		Match.Phase.RUNNING: return (table.now-table.began)/1000.0<Grid.RELEASE
		Match.Phase.OVER: return false
	return true

func _physics_process(delta: float) -> void:
	traffic.grid_hold = holding_grid()
	if not landed:
		landed = true
		restart()
		if net:
			net.landed()
	if not paused:
		if stream:
			stream.step(PackedVector3Array([car.position]),PackedVector3Array([car.velocity if manual else -car.basis.z*16]))
		if manual:
			var raw_steer := int(controls.has("right") or Keyboard.right())-int(controls.has("left") or Keyboard.left())
			var brake := controls.has("brake") or Keyboard.brake()
			var before: Transform3D = car.transform
			car.held = work.holding or table!=null and (menu or table.stopped())
			var steering := shape_steer(raw_steer,brake,delta)
			var began := Time.get_ticks_usec()
			car.drive(delta,steering.x,brake,trigger,steering.y,hold_brake,force_reverse)
			costs.drive += Time.get_ticks_usec()-began
			if net:
				began = Time.get_ticks_usec()
				net.step(delta)
				crowd.others = net.cars()
				costs.net += Time.get_ticks_usec()-began
			elif table:
				table.step(delta)
				crowd.others = table.cars()
				if stream and table.tick%stream.EVERY==0:
					stream.keep_collisions(crowd.others)
				traffic.neighbours = crowd.others
			if owed==0:
				was = before
			traffic.step(delta,car,$Camera)
			breakable.step(delta,car,self)
			feira.step(delta,car,self)
			owed += 1
			# Called by hand, as tests do, there is no picture to wait for.
			if not is_physics_processing():
				people(delta)
			# Nobody is offered a job before the start or paid after the end.
			if not table or net or not table.stopped():
				work.step(delta)
			trigger = false
			braked = false
			smoke()
		else:
			distance += delta*16
			car.position = at(0)
			car.look_at(at(2))
			car.speed = 16
	var from := Time.get_ticks_usec()
	camera_step(delta)
	costs.view += Time.get_ticks_usec()-from

# A slow phone takes several steps for each picture. The car and the traffic need all of
# them. People, by far the most expensive, take them together, right before the picture:
# otherwise a phone that falls behind has even more to do, and never catches up.
func _process(_dt: float) -> void:
	if stage and stage.sky:
		VehicleMaterials.apply_environment(0.0, stage.sky.wet, stage.sky.rain)
	if owed>0 and not paused:
		people(1.0/Engine.physics_ticks_per_second)

func people(step: float) -> void:
	if net:
		traffic.catch_up()
		var began := Time.get_ticks_usec()
		net.dress(step*owed)
		costs.net += Time.get_ticks_usec()-began
	elif table:
		table.dress(step*owed)
	crowd.step(step*owed,car,was,traffic,owed)
	owed = 0

# --- what the server of a match says -----------------------------------------

# The car was not where this phone said it was.
func put_back(pose: RefCounted) -> void:
	car.position = pose.at
	car.rotation = Vector3(0,pose.yaw,0)
	car.velocity = pose.speed
	car.speed = 0
	# What was left of the nitro is lost, and it takes as long as ever to come back.
	if car.boost>0:
		car.cooldown = car.boost+car.recharge
		car.boost = 0
	car.carry = -INF
	car.calm()
	car.reset_physics_interpolation()

# What other players do to the car never makes it faster than the server believes.
func push(change: Vector3) -> void:
	var most: float = maxf(car.top_speed*car.NITRO,Vector2(car.velocity.x,car.velocity.z).length())
	car.velocity += change
	var flat := Vector2(car.velocity.x,car.velocity.z).limit_length(most)
	car.velocity.x = flat.x
	car.velocity.z = flat.y

# Another player ran into the car, or the other way round. How fast they met, and how
# much of that this car takes: see net/clash.gd.
func clash(change: Vector3,at: Vector3,closing: float,other: Node3D) -> void:
	car.reel(change,at)
	tremble(change.length()/12+closing/120)
	knock(other.mass,closing)
	if closing>4:
		var way := change.normalized()
		sparks.burst(at,way*closing*0.6+Vector3.UP*2,car.data.paint)
		sparks.burst(at,-way*closing*0.6+Vector3.UP*2,other.data.paint)
	clashed.emit(other,at,closing)

# --- what a blow looks like ---------------------------------------------------

func tremble(force: float) -> void:
	force = clampf(force,0,1)
	shake = maxf(shake,force)

# Kilos: a cone, and what a building or a truck counts as.
const LIGHT := 6.0
const HEAVY := 5400.0

# How a blow feels in the hand, in milliseconds and strength: the bigger the thing, the
# longer and the stronger. The speed only changes it a little, so that a bin that is hit
# hard never feels like a bus.
static func grip(mass: float,speed: float) -> Vector2:
	var size := clampf(log(mass/LIGHT)/log(HEAVY/LIGHT),0,1)
	return Vector2(lerpf(25,130,size),lerpf(0.2,1,size)*lerpf(0.75,1,clampf(speed/20,0,1)))

func knock(mass: float,speed: float) -> void:
	if speed>2:
		var how := grip(mass,speed)
		hum(how.x,how.y)

# Not again and again, unless something harder comes.
func hum(time: float,strength: float) -> void:
	var now := Time.get_ticks_msec()
	if not vibrates or now<quiet and strength<hummed.y*1.2:
		return
	quiet = now+250
	hummed = Vector2(time,strength)
	Input.vibrate_handheld(roundi(time),strength)

# Of something that was hit. The heavier it is, the more the car feels it.
func blow(at: Vector3,push: Vector3,npc: Node) -> void:
	var lost: Vector3 = push*npc.resistance(car.mass)
	tremble(lost.length()/12+push.length()/120)
	knock(npc.mass,push.length())
	car.jolt(-lost)
	if traffic.Body.drives(npc.kind):
		sparks.burst(at,push,npc.fleet_entry.get("body", npc.key[1]))
	else:
		sparks.burst(at,push*0.5,sparks.DUST)

func touch_down(force: float) -> void:
	tremble(force/40)
	if force>12:
		hum(20+force*1.25,0.25+minf(force,40)/90)
	if force>3.5:
		for i in 4:
			for k in 1+int(force/5):
				sparks.puff(car.to_global(car.wheels[i].position*Vector3(1,0,1)),car.velocity*0.35+car.basis.x*(1.5 if i%2 else -1.5),sparks.DUST,0.2)

# Stopped short from `fast` metres per second: rubber on the ground, smoke, the screech
# and the nose that dives while the tail kicks up.
func slam(fast: float,way: Vector3) -> void:
	var hard := clampf(fast/16.0,0.45,1.0)
	car.dive(hard)
	var up: Vector3 = car.get_floor_normal() if car.is_on_floor() else Vector3.UP
	way = way.slide(up).normalized()
	if way.is_zero_approx():
		way = -car.basis.z
	var rear := []
	for i in 4:
		var w := car.to_global(car.wheels[i].position*Vector3(1,0,1))
		skid.add(w,way,up,clampf(fast*(0.42 if i>=2 else 0.24),1.2,9.0),0.24)
		var out: Vector3 = car.basis.x*(1.2 if i%2 else -1.2)
		for k in 4 if i>=2 else 2:
			sparks.puff(w+Vector3.UP*(0.2+0.08*k),way*fast*0.08+out*(0.3+0.2*k)+Vector3.UP*0.9,sparks.SMOKE,0.2+0.12*hard)
		if i>=2:
			rear.append(w)
	for w: Vector3 in rear:
		sparks.burst(w+Vector3.UP*0.1,way*fast*0.5+Vector3.UP*2,sparks.HOT)
	if stage and stage.driver:
		stage.driver.here("pneu/freada_forte",3.0*hard)
		stage.driver.here("pneu/suspensao",-2,0.9)
	if vibrates:
		Input.vibrate_handheld(int(90+90*hard))

# Of the back tires & exhaust: drift smoke + amber sparks, nitro burst, wet spray, discrete exhaust.
func smoke() -> void:
	if not car.is_on_floor():
		return
	var frame := Engine.get_physics_frames()
	var tail := car.to_global(Vector3(-0.35,0.28,2.15))
	if car.boost>0.0 and frame%2==0:
		sparks.puff(tail,car.basis.z*5.5+car.velocity*0.2,sparks.NITRO if frame%4==0 else sparks.HOT,0.22)
	elif absf(car.speed)>0.8 and frame%14==0:
		sparks.puff(tail,car.basis.z*1.6+Vector3.UP*0.35,sparks.EXHAUST,0.11)
	if car.slide>0.35:
		var hard := car.slide>0.85
		if frame%(2 if hard else 3)==0:
			for i: int in [2,3]:
				var w := car.to_global(car.wheels[i].position*Vector3(1,0,1))
				sparks.puff(w,car.velocity*0.22+Vector3.UP*0.5,sparks.SMOKE,0.34 if hard else 0.25)
				if hard and frame%4==0:
					sparks.add(w+Vector3.UP*0.08,car.basis.z*randf_range(1.5,4.0)+Vector3(randf_range(-1.8,1.8),randf_range(0.8,2.6),randf_range(-1.2,1.2)),randf_range(0.08,0.16),randf_range(0.18,0.32),sparks.HOT,false)
	elif stage and stage.sky and stage.sky.wet>0.18 and absf(car.speed)>9.0 and frame%3==0:
		for i: int in [2,3]:
			sparks.puff(car.to_global(car.wheels[i].position*Vector3(1,0,1)),car.velocity*0.32+Vector3.UP*0.8,sparks.SPRAY,0.21)

func pan_map(delta_px: Vector2) -> void:
	if not aerial:
		return
	var view_h := maxf(1.0,get_viewport().get_visible_rect().size.y)
	var meters_per_px := map_size/view_h
	map_focus -= delta_px*meters_per_px
	map_focus.x = clampf(map_focus.x,-Plan.HALF,Plan.HALF)
	map_focus.y = clampf(map_focus.y,-Plan.HALF,Plan.HALF)
	map_user_pan = true
	camera_step(0.0)

func zoom_map(factor: float,anchor_px := Vector2(-1,-1)) -> void:
	if not aerial or factor <= 0.001:
		return
	var view_size := get_viewport().get_visible_rect().size
	var view_h := maxf(1.0,view_size.y)
	var old_size := map_size
	var new_size := clampf(old_size/factor,MIN_MAP_SIZE,MAX_MAP_SIZE)
	if anchor_px.x >= 0.0 and anchor_px.y >= 0.0:
		var offset_px := anchor_px-view_size*0.5
		var world_anchor := map_focus+offset_px*(old_size/view_h)
		map_focus = world_anchor-offset_px*(new_size/view_h)
		map_focus.x = clampf(map_focus.x,-Plan.HALF,Plan.HALF)
		map_focus.y = clampf(map_focus.y,-Plan.HALF,Plan.HALF)
	map_size = new_size
	map_user_pan = true
	camera_step(0.0)

func refresh_camera_mode() -> void:
	var picked := str(Preferences.read("camera","default"))
	camera_mode = picked if CAMERA_MODES.has(picked) else "default"

func orbit_camera(delta_px: Vector2) -> void:
	look_active = true
	look_yaw -= delta_px.x*0.0065
	look_pitch = clampf(look_pitch+delta_px.y*0.0045,-0.22,0.55)

func reset_look() -> void:
	look_active = false

func camera_step(dt: float) -> void:
	var cam: Camera3D = $Camera
	if stream:
		var wide := map_size*get_viewport().get_visible_rect().size.aspect()
		stream.look_down(aerial,Rect2(map_focus-Vector2(wide,map_size)/2,Vector2(wide,map_size)))
	if aerial:
		cam.environment = aerial_sky
		cam.far = 2200.0
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = map_size
		if not paused and not map_user_pan:
			map_focus = Vector2(car.position.x,car.position.z)
		cam.position = Vector3(map_focus.x,1200.0,map_focus.y)
		cam.rotation = Vector3(-PI/2,0,0)
		cam.fov = 58
		return
	cam.environment = null
	cam.far = Profile.open().reach
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	if not manual:
		cam.position = at(-10)+Vector3.UP*4.4
		cam.look_at(at(6))
		cam.fov = 58
		return
	var cam_cfg: Dictionary = CAMERA_MODES.get(camera_mode,CAMERA_MODES.default)
	if table != null and table.phase == Match.Phase.GRID and table.left() > Match.COUNTDOWN:
		heading = car.rotation.y
		var elapsed: float = Match.COUNT - float(table.left())
		var behind_g := Vector3.BACK.rotated(Vector3.UP,car.rotation.y)
		var focus_g := car.position+Vector3.UP*1.3
		var chase_pos := focus_g+behind_g*float(cam_cfg.back)+Vector3.UP*(float(cam_cfg.y)-1.3)
		var chase_aim: Vector3 = car.position-behind_g*float(cam_cfg.aim_ahead)+Vector3.UP*float(cam_cfg.aim_y)
		var chase_dir := (chase_aim-chase_pos).normalized()
		var front_mid := Grid.lane_point(Grid.front_dist())
		var back_mid := Grid.lane_point(Grid.back_dist())
		var grid_mid := front_mid.lerp(back_mid,0.5)
		var fwd_g := Grid.forward()
		var right_g := Grid.right()
		var sweep_start := front_mid+fwd_g*26.0-right_g*2.0+Vector3.UP*8.5
		var sweep_end := back_mid-fwd_g*14.0+Vector3.UP*7.2
		var sweep_end_look := back_mid+Vector3.UP*1.3
		if elapsed < Match.INTRO_SWEEP:
			var u := clampf(elapsed/Match.INTRO_SWEEP,0.0,1.0)
			var e := u*u*(3.0-2.0*u)
			# Leve arco lateral para o drone passar acima/ao lado sem dar tranco vertical.
			var lateral := -right_g*(sin(u*PI)*3.0)
			cam.position = sweep_start.lerp(sweep_end,e)+lateral+Vector3.UP*(sin(u*PI)*0.8)
			cam.look_at((grid_mid+Vector3.UP*1.2).lerp(sweep_end_look,e),Vector3.UP)
			cam.fov = 56.0
		else:
			var u := clampf((elapsed-Match.INTRO_SWEEP)/Match.INTRO_SPIN,0.0,1.0)
			var e := u*u*(3.0-2.0*u)
			var pos := sweep_end.lerp(chase_pos,e)+Vector3.UP*(sin(u*PI)*1.2)
			var start_dir := (sweep_end_look-sweep_end).normalized()
			var dir := start_dir.lerp(chase_dir,e).normalized()
			cam.position = pos
			cam.look_at(pos+dir*16.0,Vector3.UP)
			cam.fov = lerpf(56.0,float(cam_cfg.fov),e)
		return
	heading = lerp_angle(heading,car.rotation.y,1-exp(-9*dt))
	if not look_active:
		var back := 1.0-exp(-8.0*dt)
		look_yaw = lerp_angle(look_yaw,0.0,back)
		look_pitch = lerpf(look_pitch,0.0,back)
		if absf(look_yaw)<0.001:
			look_yaw = 0.0
		if absf(look_pitch)<0.001:
			look_pitch = 0.0
	var orbiting := look_active or look_yaw!=0.0 or look_pitch!=0.0
	var orbit := heading+look_yaw
	var base_back: float = cam_cfg.back
	var base_y_off: float = cam_cfg.y-1.3
	var behind := Vector3.BACK.rotated(Vector3.UP,heading)
	var focus := car.position+Vector3.UP*1.3
	var base_aim: Vector3 = car.position-behind*cam_cfg.aim_ahead+Vector3.UP*cam_cfg.aim_y
	var desired := focus+behind*base_back+Vector3.UP*base_y_off
	if orbiting:
		var pitch := clampf(atan2(base_y_off,base_back)+look_pitch,0.05,0.85)
		var dist := Vector2(base_back,base_y_off).length()
		desired = focus+Vector3(sin(orbit)*cos(pitch),sin(pitch),cos(orbit)*cos(pitch))*dist
	var query := PhysicsRayQueryParameters3D.create(focus,desired,1,[car.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	cam.position = desired if hit.is_empty() else hit.position+hit.normal*0.3
	if orbiting:
		var blend := clampf(maxf(absf(look_yaw)/0.15,absf(look_pitch)/0.08),0.0,1.0)
		cam.look_at((car.position+Vector3.UP*1.2).lerp(base_aim,1.0-blend))
	else:
		cam.look_at(base_aim)
	cam.fov = lerpf(cam.fov,cam_cfg.fov_nitro if car.boost>0 else cam_cfg.fov,1-exp(-4*dt))
	if shake>0.01:
		var beat := Engine.get_physics_frames()/60.0
		cam.position += (cam.basis.x*sin(beat*71)+cam.basis.y*sin(beat*97)*0.8)*shake*0.2
		shake *= exp(-8*dt)

