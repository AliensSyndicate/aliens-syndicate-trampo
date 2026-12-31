extends RefCounted
# One person or animal. Positions are Vector2(x,z) on the ground plus a lift.
enum Kind { PERSON, SEAT, DOG, CAT, BIRD }
# The last three belong to the car: walking up to a door, getting in, getting out.
enum Mode { WALK, STAND, GO, WAIT, CROSS, DODGE, SHOCK, PLAINT, RUN, FLY, LAND, PAUSE, AWAY, ROAM, ACT, COME, IN, OUT }
var id := 0
var type := 0
var look := 0
# Outfit plus body height, as the shaders want it.
var tag := 0.0
var name: String
var kind := Kind.PERSON
var clips: Dictionary
var height := 1.7
var radius := 0.3
# How they move: metres per second, seconds of warning they need, boldness.
var pace := 1.2
var haste := 3.0
var warning := 1.2
var mode := Mode.STAND
var place := Vector2.ZERO
var lift := 0.0
var yaw := 0.0
var speed := 0.0
# Route around the block.
var loop := 0
var along := 0.0
var way := 1
var lane := 0.0
var want_lane := 0.0
# Away from the sidewalks: the square or shared roadway it is in or -1, the points it
# goes through and which is next, a little to its own side of them. Whether it leaves at
# the last one, and whether it is crossing a lane of vehicles now.
var ground := -1
var path: PackedInt64Array
var leg := 0
var sway := Vector2.ZERO
var leaving := false
var wary := false
var home := Vector2.ZERO
var home_yaw := 0.0
var home_clip := "idle"
# Has a place of its own, in a scene, instead of strolling around the block.
var fixed := false
# Where the street is, for birds to circle over.
var perch := Vector2.ZERO
# Movement in progress.
var from := Vector2.ZERO
var goal := Vector2.ZERO
# The way found around what stands in between, where it leads and when to think again.
var route := PackedVector2Array()
var route_to := Vector2.INF
var replan := 0
var seeking := false
var after := Mode.WALK
var clock := 0.0
var span := 1.0
# The crossing being used and the place taken while waiting there, or -1.
var crossing: RefCounted
var corner := -1
# Last tick in which it was on a crossing.
var crossed := -999
var patience := 0.0
# Ticks until which it is simulated in full, owes a complaint; when it last chose where
# to run to.
var awake := 0
var listed := false
# Last tick in which it was simulated.
var done := 0
var grudge := 0
var planned := -99
var last := Vector2.ZERO
var road := false
# Counts its own simulated steps, to spread the occasional checks.
var beat := 0
# Where it was when it was last put in the grid of the crowd, and its cell there.
var filed := Vector2.INF
var nook := Vector2i.MAX
# The ground under it, worked out again only for another place.
var stood := Vector2.INF
var level := Vector3.ZERO
# Where it was before a long step, for the drawing to glide between the two.
var prior := Vector2.ZERO
var prior_lift := 0.0
var prior_yaw := 0.0
var prior_frame := 0.0
var stamp := -1.0
var gap := 0.0
var seen := false
var owner: RefCounted
var wander := 0.0
# The door of the car being used, across and along from its middle, and whether
# somebody who only came to hand something over is standing there.
var door := Vector2.ZERO
var there := false
# Expects the car: gets out of its way without taking offence.
var eager := false
# Smaller than one only while getting in or out.
var size := 1.0
# Put aside from where the routine has them, to keep clear of others (see space.gd),
# and what they have stopped to look at.
var nudge := Vector2.ZERO
var look_at := Vector2.INF
# Animation. How they walk today: plainly, looking at a phone or carrying a bag.
var gait := "walk"
var clip := "idle"
var first := 0
var frames := 1
var rate := 24.0
var looped := true
var stride := 0.0
var frame := 0.0
var rhythm := 1.0
var began := 0.0
var picks := 0
# On a bench: where one sits (the seat), and at which point of sitting down and getting up.
var seat := Vector2.INF
var phase := 0
var pew := -1
var old_frame := 0

# Shared clock of the crowd, in seconds.
static var now := 0.0

# With a negative tempo a movement that happens once goes backwards.
func play(title: String,tempo := 1.0) -> void:
	if title=="walk":
		title = gait
	if clip==title and looped:
		rhythm = tempo
		return
	old_frame = pose()
	start(title)
	rhythm = tempo

func start(title: String) -> void:
	clip = title
	var data: Array = clips[variant(title)]
	first = int(data[0])
	frames = int(data[1])
	rate = data[2]
	looped = data[3]>0
	stride = data[4]
	frame = 0.0
	rhythm = 1.0
	began = now

# A movement may have other ways of being done, stored as "name~0", "name~1"...
# They take turns, the same way for everybody who plays the match.
func variant(title: String) -> String:
	var count := 0
	while clips.has(title+"~%d"%count):
		count += 1
	if count==0:
		return title
	picks += 1
	var turn := (id+picks)%(count+1)
	return title if turn==0 else title+"~%d"%(turn-1)

# Row of the current pose in the table of movements. Walking follows the
# distance covered, so feet never skate; the rest follows the clock.
func pose(lag := 1.0) -> int:
	if stride>0:
		return first+int(fposmod(frame if lag>=1 or began>=stamp else lerpf(prior_frame,frame,lag),frames))
	var at := frame+(now-began)*rate*rhythm
	if rhythm<0:
		return first+maxi(frames-1+int(at),0)
	return first+(int(fmod(at,frames)) if looped else mini(int(at),frames-1))

func leap_ahead(time: float) -> void:
	# From where it is seen, even if the step before has not been drawn to its end.
	prior = drawn()
	prior_lift = lift
	prior_yaw = yaw
	prior_frame = frame
	stamp = now
	gap = time

# Where it appears on the screen.
func drawn() -> Vector2:
	return prior.lerp(place,(now-stamp)/gap) if now-stamp<gap else place

func face(direction: Vector2,limit: float) -> void:
	if direction.length_squared()>0.0001:
		yaw = rotate_toward(yaw,atan2(direction.x,direction.y),limit)

# A fresh start somewhere else.
func settle(at: Vector2,facing: float,first_mode: Mode) -> void:
	mode = first_mode
	seat = Vector2.INF
	phase = 0
	place = at
	yaw = facing
	home = at
	home_yaw = facing
	lift = 0; speed = 0; patience = 0; clock = 0; wander = 0
	size = 1; there = false; eager = false
	nudge = Vector2.ZERO; look_at = Vector2.INF
	ground = -1
	gait = "walk"
	crossing = null
	corner = -1
	crossed = -999
	planned = -99
	awake = 0
	done = 0
	grudge = 0
	last = at
	start("walk" if mode==Mode.WALK else home_clip)
	began = now-1
	road = false
	beat = id
	stamp = -1
	gap = 0
