extends RefCounted
# How a made-up player drives and earns: the same on a phone that plays alone
# (local_match.gd) and on a server that completes a room (server.gd). It moves anything
# with position, rotation, velocity and the figures of a vehicle in `data`.
const Soil = preload("../world/soil.gd")
const Streets = preload("../world/streets.gd")
const Body = preload("../world/traffic_body.gd")
const Market = preload("../work/market.gd")

class Driver:
	var path: Curve3D
	var along := 0.0
	var speed := 0.0
	var cruise := 14.0
	# What a blow or a way around has taken it off its line, and how fast that goes on.
	var aside := Vector3.ZERO
	var drift := Vector3.ZERO
	var blocked := 0.0
	var around := 0.0
	var halt := 0.0
	# Seconds until the job in hand is done and the next one taken.
	var pays := 0.0
	var braking := false
	# Front wheels, from -1 to 1.
	var lock := 0.0

static func start(d: Driver,car: Node3D,streets: Streets,random: RandomNumberGenerator) -> void:
	var goal := Vector2.from_angle(random.randf()*TAU)*random.randf_range(150,550)
	d.path = streets.drive(goal,random.randi_range(10,22))
	d.along = d.path.get_closest_offset(car.position)
	d.aside = car.position-d.path.sample_baked(d.along)
	d.aside.y = 0
	d.cruise = random.randf_range(13.2,22.8)
	d.pays = random.randf_range(3,20)

# Now and then a job of theirs ends: they stop for a moment, are paid for it and take
# the next one of the list. Says whether that changed any money.
static func work(d: Driver,dt: float,random: RandomNumberGenerator,market: Market,seat: int) -> bool:
	d.pays -= dt
	if d.pays>0:
		return false
	# The first one of the match is a short one.
	var first: bool = market.workers[seat].holding==null and market.workers[seat].done==0
	d.pays = random.randf_range(20,60) if first else random.randf_range(40,75)
	var paid := market.settle(seat)
	if paid:
		d.halt = 2.5
	market.claim(seat)
	return paid

# Thrown aside by a blow, in metres per second.
static func shove(d: Driver,push: Vector3) -> void:
	d.drift += Vector3(push.x,0,push.z)
	d.speed *= 0.5

static func drive(d: Driver,car: Node3D,dt: float,streets: Streets) -> void:
	var total := d.path.get_baked_length()
	var ahead := d.path.sample_baked(fposmod(d.along+6+d.speed*0.6,total))
	var here := d.path.sample_baked(d.along)
	var far := d.path.sample_baked(fposmod(d.along+22,total))
	var bend := absf(Vector2(ahead.x-here.x,ahead.z-here.z).angle_to(Vector2(far.x-ahead.x,far.z-ahead.z)))
	var goal := d.cruise*clampf(1.0-bend*0.55,0.4,1.0)
	if d.blocked>0 and d.around<=0:
		goal = minf(goal,3.0)
	d.around = maxf(0,d.around-dt)
	d.halt = maxf(0,d.halt-dt)
	if d.halt>0:
		goal = 0
	d.braking = goal<d.speed-0.5
	d.speed = move_toward(d.speed,goal,(car.data.braking if goal<d.speed else car.data.acceleration)*0.6*dt)
	d.along = fposmod(d.along+d.speed*dt,total)
	var at := d.path.sample_baked(d.along)
	var forward := d.path.sample_baked(fposmod(d.along+1.5,total))-at
	# Back to its line, little by little; going around keeps it beside the line.
	var side := Vector3(forward.z,0,-forward.x).normalized()*2.6 if d.around>0 else Vector3.ZERO
	d.drift *= exp(-3*dt)
	d.aside += d.drift*dt
	d.aside = d.aside.move_toward(side,(2.0+d.speed*0.4)*dt).limit_length(18)
	var p := at+d.aside
	var ground := Soil.ground(Vector2(p.x,p.z))
	p.y = at.y if absf(at.y-ground.y)>1 and streets.on_ramp(at) else ground.y
	var moved := p-car.position
	car.velocity = moved/dt if moved.length_squared()<4 else forward.normalized()*d.speed
	car.position = p
	var yaw := atan2(-forward.x,-forward.z) if forward.length_squared()>0.01 else car.rotation.y
	d.lock = clampf(angle_difference(car.rotation.y,yaw)/maxf(dt,0.001)*0.25,-0.5,0.5)
	car.rotation = Vector3(0,lerp_angle(car.rotation.y,yaw,minf(1,10*dt)),0)

# A vehicle right in front: it waits a moment, then goes around.
static func look_ahead(d: Driver,car: Node3D,vehicles: Array,dt: float) -> void:
	var there := false
	for npc: Body in vehicles:
		if not npc.visible or npc.position.distance_squared_to(car.position)>144:
			continue
		var at := car.to_local(npc.position)
		if at.z<-1 and absf(at.x)<2.0:
			there = true
			break
	d.blocked = d.blocked+dt if there else 0.0
	if d.blocked>1.2:
		d.around = 2.5
		d.blocked = 0
