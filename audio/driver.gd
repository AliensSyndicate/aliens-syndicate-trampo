extends RefCounted
# Everything heard from the player's own car. It only watches the car: nothing
# here changes how it drives.
const Sound = preload("sound.gd")
const Motor = preload("motor.gd")
const Ground = preload("ground.gd")
const SURFACES := ["asfalto","concreto","terra","grama","calcada","paralelepipedo"]
var hub: Node
var car: CharacterBody3D
var motor: Motor
var kind := "hatch"
var lines := {}
var before := Vector3.ZERO
var place := Vector3.ZERO
var was_boost := 0.0
var was_cooldown := 0.0
var was_pedal := false
var was_reversing := false
var flying := 0.0
var fall := 0.0
var surface := "asfalto"
var beat := 0
var warm := 0.0
var still := 0.0
var scrape := 0.0
var bumped := 0.0
var spray := 0.0
var travelled := 0.0
var next_puddle := 20.0
var second_axle := -1.0
var lift_off := 0.0
# From 0 dry to 1 flooded, set by the weather.
var wet := 0.0
# Set by the stage: the car is far below the camera in the aerial view.
var presence := 1.0
# Last blow against scenery, for whoever wants to react to it.
var crashed := 0.0

func _init(sound: Node,body: CharacterBody3D) -> void:
	hub = sound
	car = body
	kind = car.data.id
	motor = Motor.new(kind,hub)
	for name in SURFACES:
		add(name,"pneu/rolagem_"+name,0.12,0.2)
	add("wet_road","pneu/rolagem_molhado",0.2,0.3)
	add("soft_brake","pneu/freada_suave",0.06,0.12)
	add("hard_brake","pneu/freada_forte",0.05,0.1)
	add("skid","pneu/derrapagem",0.05,0.12)
	add("drift","pneu/drift",0.05,0.16)
	add("skid_wet","pneu/derrapagem_molhada",0.05,0.14)
	add("skid_loose","pneu/derrapagem_solta",0.06,0.16)
	add("grip","pneu/perda_aderencia",0.06,0.12)
	add("burn","nitro/queima",0.05,0.25)
	add("spool","nitro/turbina",0.15,0.35)
	add("wind","ar/vento_velocidade",0.3,0.4)
	add("flight","ar/vento_salto",0.12,0.12)
	add("scrape","batida/raspagem",0.03,0.09)
	add("reverse","motor/re",0.1,0.12)
	add("beep","motor/bipe_re",0.02,0.03)
	add("rattle","motor/vibracao",0.2,0.3)
	add("spray","clima/agua_lancada",0.08,0.35)
	lines.beep.gain -= 10
	lines.reverse.gain -= 4
	reset()

func add(key: String,sound: String,rise: float,fade: float) -> void:
	var l: Sound.Line = hub.line(sound)
	l.rise = rise
	l.fall = fade
	lines[key] = l

func reset() -> void:
	before = car.velocity
	place = car.position
	was_boost = car.boost
	was_cooldown = car.cooldown
	flying = 0
	fall = 0
	warm = 0
	still = 1
	second_axle = -1
	bumped = 0
	spray = 0
	motor.gear = 0
	motor.turns = motor.data.idle

func ignite() -> void:
	hub.play("motor/%s_partida" % kind)

func switch_off() -> void:
	silence()
	hub.play("motor/%s_desliga" % kind)

func silence() -> void:
	for key: String in lines:
		lines[key].set_level(0)
	motor.line.set_level(0)

# Leaves nothing behind when the scene goes away.
func leave() -> void:
	for key: String in lines:
		hub.drop(lines[key])
	hub.drop(motor.line)

# 0 a tap, 1 a honk, 2 a long complaint. No control asks for it yet.
func honk(long := 1) -> void:
	hub.play("buzina/%s_%s" % [kind,["curta","media","longa"][long]])

func here(sound: String,gain := 0.0,pitch := 1.0) -> void:
	hub.play(sound,gain+linear_to_db(maxf(presence,0.01)),pitch)

func step(dt: float) -> void:
	# After a restart or a rescue nothing hit anything.
	if car.position.distance_to(place)>3+car.speed*dt*2:
		reset()
	var speed: float = car.speed
	var grounded: bool = car.is_on_floor() or car.stuck
	var throttle := 0.0 if car.pedal and not car.reversing else (0.55 if speed>car.top_speed*(1.3 if car.boost>0 else 1.0)*0.97 else 1.0)
	warm += dt
	crashed = 0
	engine(dt,speed,throttle,grounded)
	air(dt,grounded)
	walls(dt)
	beat += 1
	if beat%2==0:
		tires(dt*2,speed,grounded)
	nitro(speed)
	before = car.velocity
	place = car.position
	was_pedal = car.pedal
	was_reversing = car.reversing

func engine(dt: float,speed: float,throttle: float,grounded: bool) -> void:
	var slip := 0.0
	if not grounded:
		slip = 0.85*throttle
	elif car.drift:
		slip = 0.25
	elif car.boost>0:
		slip = 0.22
	motor.step(dt,speed,maxf(throttle,0.35 if car.drift else 0.0),slip)
	motor.sing(presence*(0.86 if warm>0.9 else 0.25+0.6*warm))
	if motor.shift=="up":
		here("motor/marcha",0)
		if motor.share()>0.6:
			here("motor/estouro",-4,1.1)
	elif motor.shift=="down" and grounded and speed>2:
		here("motor/marcha",-2,0.92)
	# Lifting off at high turns pops the exhaust: engine braking.
	if car.pedal and not was_pedal and motor.share()>0.45:
		here("motor/estouro",0,0.95)
	lines.reverse.set_level(presence*0.8 if car.reversing and speed>0.3 else 0.0,0.45+speed/9)
	lines.beep.set_level(presence if car.reversing else 0.0)
	var shake := clampf(1-absf(motor.share()-0.02)*9,0,1)*0.5+(clampf(speed/20,0,1)*(1.0 if surface in ["paralelepipedo","terra"] else 0.15) if grounded else 0.0)
	lines.rattle.set_level(presence*shake)

func air(dt: float,grounded: bool) -> void:
	var speed: float = car.speed
	if not grounded:
		if flying==0 and car.velocity.y>1.5 and speed>6:
			here("pneu/rampa",clampf(car.velocity.y-6,-6,3))
		flying += dt
		fall = maxf(fall,-car.velocity.y)
	else:
		if flying>0.12:
			# The speed downwards just before touching decides which landing it is.
			var hit := maxf(fall,-before.y)
			if hit>7.5:
				here("pneu/pouso_forte",clampf(hit-13,-5,3),clampf(1.1-hit*0.012,0.85,1.05))
				here("pneu/suspensao",0,0.9)
				crashed = maxf(crashed,hit*0.6)
			elif hit>2.2:
				here("pneu/pouso_leve",clampf(hit*1.5-9,-8,2))
				if hit>4:
					here("pneu/suspensao",-3)
			if speed>12 and hit>4:
				spray = maxf(spray,0.15)
		flying = 0
		fall = 0
	lines.flight.set_level(presence*clampf((flying-0.08)*3,0,1)*clampf(speed/22,0.2,1),0.8+speed/60)
	lines.wind.set_level(presence*clampf((speed-13)/20,0,1),0.75+speed/70)

# Contacts with scenery, told apart by the speed lost along the wall's normal.
func walls(dt: float) -> void:
	bumped = maxf(0,bumped-dt)
	scrape = 0
	for i in car.get_slide_collision_count():
		var hit := car.get_slide_collision(i)
		for j in hit.get_collision_count():
			var normal := hit.get_normal(j)
			var body := hit.get_collider(j)
			if normal.y>0.6 or not body or body is RigidBody3D:
				continue
			var closing := maxf(0,-before.dot(normal))
			var along := (car.velocity-normal*car.velocity.dot(normal)).length()
			if closing>1.4 and bumped<=0:
				bumped = 0.16
				strike(closing,hit.get_position(j),wall_kind(body,hit.get_position(j)))
			elif along>2.5:
				scrape = maxf(scrape,clampf(along/20,0.15,1))
	lines.scrape.set_level(presence*scrape,0.8+car.speed/60)

# The scenery may say what it is with set_meta("som","arvore"|"barreira"|...).
func wall_kind(body: Object,at: Vector3) -> String:
	if body.has_meta("som"):
		return body.get_meta("som")
	return "barreira" if Ground.on_edge(Vector2(at.x,at.z)) else "parede"

func strike(closing: float,at: Vector3,target: String) -> void:
	var step := 0 if closing<5 else (1 if closing<13 else 2)
	var local := car.to_local(at)
	here("batida/%s_%d" % [target,step],clampf(closing*0.35-5,-5,2),clampf(1.08-closing*0.006,0.88,1.08))
	if step>0:
		here("batida/"+side(local,car.size),-3 if step==1 else 0)
	crashed = maxf(crashed,closing)

static func side(local: Vector3,size: Vector3) -> String:
	if absf(local.x)/size.x>absf(local.z)/size.z:
		return "lateral"
	return "frontal" if local.z<0 else "traseira"

func tires(dt: float,speed: float,grounded: bool) -> void:
	if beat%4==0 and grounded:
		var ground: Object = null
		for i in car.get_slide_collision_count():
			if car.get_slide_collision(i).get_normal().y>0.6:
				ground = car.get_slide_collision(i).get_collider()
		var now := Ground.kind(car.position,ground)
		if now!=surface:
			# Two axles climb the kerb, one after the other.
			if (now=="calcada")!=(surface=="calcada") and speed>2.5:
				here("pneu/meio_fio",clampf(speed*0.5-8,-7,2))
				second_axle = car.data.axle*2/maxf(speed,3)
			surface = now
	if second_axle>0:
		second_axle -= dt
		if second_axle<=0:
			here("pneu/meio_fio",clampf(speed*0.5-9,-8,1),0.93)
	var touch := presence if grounded else 0.0
	var roll := touch*clampf(pow(speed/24,0.8),0,1.15)
	var soft: bool = surface in Ground.SOFT
	var film := 0.0 if soft else clampf(wet*1.4,0,1)
	for name: String in SURFACES:
		lines[name].set_level(roll*(1-film*0.6) if name==surface else 0.0,0.72+speed/60)
	lines.wet_road.set_level(roll*film,0.8+speed/70)

	# Sideways slip in m/s: what makes rubber complain.
	var slide := absf(car.velocity.dot(car.basis.x)) if speed>1.5 else 0.0
	var brake: float = clampf(speed/16,0,1) if car.pedal and not car.reversing and speed>1 else 0.0
	var dry := touch*(1-film)*(0.0 if soft else 1.0)
	var drift := clampf(0.45+slide/9,0,1) if car.drift else 0.0
	lines.drift.set_level(dry*drift,0.86+speed/110)
	lines.skid.set_level(dry*clampf((slide-2.2)/5,0,1)*(0.0 if car.drift else 1.0),0.9+speed/140)
	lines.hard_brake.set_level(dry*(brake if speed>9 and not car.drift else 0.0),0.86+speed/130)
	lines.soft_brake.set_level(touch*(clampf(speed/6,0.2,0.8) if brake>0 and speed<=9 and not car.drift else 0.0),0.8+speed/40)
	lines.grip.set_level(dry*clampf((slide-0.9)/1.6,0,0.7)*float(slide<2.6 and not car.drift))
	var rough := maxf(drift,maxf(brake if speed>6 else 0.0,clampf((slide-1.2)/5,0,1)))
	lines.skid_wet.set_level(touch*film*rough,0.9+speed/120)
	lines.skid_loose.set_level(touch*rough if soft else 0.0,0.85+speed/90)

	# Away from a stop with the wheels spinning.
	if speed<0.4:
		# Backing up is no waiting, however little the car has moved yet.
		still = 0.0 if car.reversing else still+dt
	elif still>0.25 and grounded and not car.reversing and not was_reversing and speed>1.2:
		still = 0
		here("pneu/arrancada" if not soft and film<0.5 else ("pneu/poca" if film>=0.5 else "pneu/suspensao"))
	elif speed>3 or car.reversing:
		still = 0
	puddles(dt,speed,grounded)

func puddles(dt: float,speed: float,grounded: bool) -> void:
	spray = maxf(0,spray-dt)
	if wet<=0.3:
		# Dry: the first puddle waits for the rain, and then it is not far.
		travelled = 0
		next_puddle = 25
	else:
		travelled += speed*dt
	if travelled>next_puddle:
		travelled = 0
		next_puddle = hub.random.randf_range(14,60)/clampf(wet*1.5,0.3,1.5)
		if grounded and speed>4:
			splash()
	lines.spray.set_level(presence*(clampf(spray*2.5,0,1)+wet*0.35)*clampf(speed/18,0,1) if wet>0.25 and grounded else 0.0,0.85+speed/80)

# Also for the day the map has puddles of its own.
func splash() -> void:
	here("pneu/poca",clampf(car.speed*0.35-6,-6,2),hub.random.randf_range(0.92,1.08))
	spray = 0.7

func nitro(speed: float) -> void:
	if car.boost>0 and was_boost<=0:
		here("nitro/ativa")
		here("nitro/pressao",-4)
		if speed<8:
			here("pneu/arrancada",2)
	elif car.boost<=0 and was_boost>0:
		here("nitro/fim")
	if car.cooldown<=0 and was_cooldown>0:
		hub.play("evento/nitro_pronto")
	var on := float(car.boost>0)
	lines.burn.set_level(presence*on*0.8,0.85+speed/110)
	lines.spool.set_level(presence*on*0.65,0.65+speed/38)
	was_boost = car.boost
	was_cooldown = car.cooldown
