extends Node3D
# Joins the match to its sounds. A child of the tour, so it runs right after each
# physics step and reads what has just happened. Remove this node and the game
# plays exactly the same, in silence.
const Sound = preload("sound.gd")
const Driver = preload("driver.gd")
const Fleet = preload("fleet.gd")
const Town = preload("town.gd")
const Fauna = preload("fauna.gd")
const Weather = preload("sky.gd")
const Space = preload("space.gd")
var hub: Node
var tour: Node3D
var cam: Camera3D
var ears := AudioListener3D.new()
var driver: Driver
var fleet: Fleet
var town: Town
var fauna: Fauna
var sky: Weather
var space: Space
var was_manual := true
var beat := 0
# Seconds of the match that have not been heard yet.
var owed := 0.0
# Sounds of the work still to come: [seconds from now, sound].
var due: Array = []
# Microseconds spent, read and cleared by metrics.gd.
var cost := 0

func _ready() -> void:
	tour = get_parent()
	cam = tour.get_node("Camera")
	hub = Sound.wake(get_tree())
	add_child(ears)
	ears.doppler_tracking = AudioListener3D.DOPPLER_TRACKING_PHYSICS_STEP
	ears.make_current()
	hub.ears = ears
	driver = Driver.new(hub,tour.car)
	fleet = Fleet.new(hub,tour.traffic,tour.car)
	town = Town.new(hub)
	fauna = Fauna.new(hub,tour.crowd,tour.traffic,tour.car)
	sky = Weather.new(hub)
	space = Space.new()
	fleet.noise.connect(fauna.startled)
	tour.clashed.connect(fleet.clashed)
	sky.thunder.connect(func(force): fauna.startled(tour.car.position,force))
	tour.restarted.connect(reset)
	# Only the first of several: with ten players there is always another one.
	tour.work.offered.connect(func(_job):
		if tour.work.offers.size()==1:
			hub.play("evento/oferta"))
	tour.work.accepted.connect(func(_job): hub.play("evento/aceita"))
	tour.work.loaded.connect(func(_job): hub.play("evento/embarque"))
	tour.work.hurried.connect(func(_job): hub.play("evento/tempo"))
	tour.work.failed.connect(func(_job,_fetched):
		hub.play("evento/tempo")
		due.append([0.22,"evento/vaia"]))
	tour.work.paid.connect(func(job):
		hub.play("evento/entrega")
		due.append([0.3,"evento/comemoracao"])
		due.append([0.55,"evento/dinheiro"])
		if job.bonus>0:
			due.append([0.95,"evento/bonus"]))
	place_ears()
	driver.ignite()

func _exit_tree() -> void:
	driver.switch_off()
	for part in [driver,fleet,town,fauna,sky]:
		part.leave()
	space.reset()
	hub.hush()
	hub.ears = null

func reset() -> void:
	hub.hush()
	due.clear()
	driver.reset()
	fleet.reset()
	town.reset()
	fauna.reset()
	if was_manual!=tour.manual:
		was_manual = tour.manual
	if tour.manual:
		driver.ignite()

# Between the camera and the car: close enough to feel the street, far enough
# for left and right to match the picture.
func place_ears() -> void:
	var focus: Vector3 = tour.car.position+Vector3.UP*1.4
	var at := focus+(cam.position-focus)*0.4
	if tour.aerial:
		at = focus+Vector3.UP*28
	ears.global_transform = Transform3D(cam.global_basis,at)

# With several steps for each picture, all of them at once: nobody hears the difference.
func _physics_process(dt: float) -> void:
	if tour.paused:
		return
	owed += dt
	if not is_physics_processing():
		listen(owed)

func _process(_dt: float) -> void:
	if owed>0 and not tour.paused:
		listen(owed)

func listen(dt: float) -> void:
	owed = 0
	var began := Time.get_ticks_usec()
	place_ears()
	var high := float(tour.aerial)
	var far := lerpf(1,0.25,high)
	driver.presence = far
	fleet.presence = lerpf(1,0.6,high)
	fauna.presence = 1-high
	town.high = high
	sky.high = high
	space.step(dt,get_world_3d().direct_space_state,tour.car.global_transform)
	town.covered = space.covered
	sky.covered = space.covered
	town.step(dt,tour.car.position)
	beat += 1
	# The sky takes its time: once every four steps is plenty.
	if beat%4==0:
		sky.step(dt*4,town.shares,tour.car.position,tour.car.speed,tour.manual and not tour.aerial)
	driver.wet = sky.wet*(1-space.covered)
	fauna.wind = sky.wind
	fauna.rain = sky.rain
	if tour.manual:
		driver.step(dt)
		if driver.crashed>5:
			fauna.startled(tour.car.position,clampf(driver.crashed/20,0.2,1))
	else:
		cruise(dt)
	fleet.step(dt)
	fauna.step(dt)
	for late: Array in due.duplicate():
		late[0] -= dt
		if late[0]<=0:
			hub.play(late[1])
			due.erase(late)
	cost += Time.get_ticks_usec()-began

# The guided tour moves the car along a curve: only the engine and the wheels.
func cruise(dt: float) -> void:
	driver.silence()
	driver.motor.step(dt,tour.car.speed,0.5)
	driver.motor.sing(0.8*driver.presence)
	driver.lines.asfalto.set_level(0.6*driver.presence)
