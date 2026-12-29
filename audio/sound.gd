extends Node
# The one place that plays sound. Everybody else says what happened and where.
# It keeps the emitters, decides who is heard when there are too many, avoids
# repeats and moves every volume gradually.
const Catalog = preload("catalog.gd")
const EMITTERS := 26
const FLAT := 10
# Volume of a line before it starts, in dB.
const HIDDEN := -80.0
const SPEED_OF_SOUND := 343.0

# One sound being heard. Handed out so that the caller may move or stop it.
class Voice:
	var player: Node
	var sound := ""
	var rank := 0
	var gain := 0.0
	var born := 0
	var follow: Node3D
	# How much stands between it and the listener, now and where it is heading.
	var muffle := 0.0
	var muffled := 0.0
	var spatial := true
	# Moves or may be hidden by a wall, so it is looked after while it plays.
	var minded := false
	func busy() -> bool:
		return player.playing

# A sound that lasts: an engine, the rain, a skid. It has a level from 0 to 1
# and drifts towards it, starting and stopping by itself.
class Line:
	var player: Node
	var sound := ""
	var gain := 0.0
	var level := 0.0
	var goal := 0.0
	var pitch := 1.0
	var tone := 1.0
	# Seconds to get there, rising and falling.
	var rise := 0.08
	var fall := 0.18
	var follow: Node3D
	var lift := Vector3.UP
	var muffle := 0.0
	var muffled := 0.0
	var spatial := false
	# Metres to the listener one step ago and how fast they change, for the Doppler.
	var away := -1.0
	var rush := 0.0
	# A dead line is freed once silent.
	var over := false
	# Only lines that sound are looked after; the others wait outside this list.
	var awake := false
	var roster: Array[Line]
	# What the player was last told, to spare it from hearing the same again.
	var told_volume := HIDDEN
	var told_pitch := 0.0
	var told_veil := -1.0
	func set_level(value: float,rate := 1.0) -> void:
		goal = clampf(value,0,1)
		tone = rate
		if goal>0 and not awake:
			awake = true
			roster.append(self)
	func jump(value: float,rate := 1.0) -> void:
		set_level(value,rate)
		level = goal
		pitch = tone

static var hub: Node
# Sound for things in the street stops with a pause; menus go on.
var world := Node3D.new()
var menus := Node.new()
var takes := {}
var streams := {}
var ready_all := false
var emitters: Array[Voice] = []
var flat: Array[Voice] = []
var lines: Array[Line] = []
var sounding: Array[Line] = []
var minded: Array[Voice] = []
var last_take := {}
var last_time := {}
var ears: Node3D
var clock := 0.0
# Seconds of the match that the voices have not followed yet.
var due := 0.0
var volumes := {}
var base := {}
var probe := PhysicsRayQueryParameters3D.new()
var turn := 0
var loader := Thread.new()
var random := RandomNumberGenerator.new()
# For tests and measurements.
var journal: Array = []
var journaling := false
var played := 0
var refused := 0
var stolen := 0
var cost := 0

# Born at the first request, on the root, so it survives scene changes.
static func wake(tree: SceneTree) -> Node:
	if not is_instance_valid(hub):
		hub = new()
		hub.name = "Sound"
		tree.root.add_child.call_deferred(hub)
	return hub

func _init() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	world.process_mode = PROCESS_MODE_PAUSABLE
	add_child(world)
	add_child(menus)
	for i in EMITTERS:
		emitters.append(voice(true))
	for i in FLAT:
		flat.append(voice(false))
	probe.collision_mask = 1
	for channel: String in Catalog.CHANNELS:
		var at := AudioServer.get_bus_index(channel)
		base[channel] = AudioServer.get_bus_volume_db(at) if at>=0 else 0.0
		volumes[channel] = 1.0
	takes = Catalog.files()
	loader.start(fetch.bind(takes))

func _exit_tree() -> void:
	if loader.is_started():
		loader.wait_to_finish()

# The bank loads aside, while the first screens are up.
func fetch(all: Dictionary) -> void:
	var got := {}
	for sound: String in all:
		got[sound] = all[sound].map(func(path): return load(path))
	settle.call_deferred(got)

func settle(got: Dictionary) -> void:
	streams.merge(got)
	ready_all = true
	if loader.is_started():
		loader.wait_to_finish()

func voice(spatial: bool) -> Voice:
	var v := Voice.new()
	v.spatial = spatial
	v.player = emitter() if spatial else AudioStreamPlayer.new()
	(world if spatial else menus).add_child(v.player)
	return v

func emitter() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.panning_strength = 0.85
	p.area_mask = 0
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	return p

func has(sound: String) -> bool:
	return takes.has(sound)

# Never the same take twice in a row.
func pick(sound: String) -> AudioStream:
	if not streams.has(sound):
		if not takes.has(sound):
			push_warning("no such sound: "+sound)
			return null
		streams[sound] = takes[sound].map(func(path): return load(path))
	var all: Array = streams[sound]
	var i := random.randi()%all.size()
	if all.size()>1 and i==last_take.get(sound,-1):
		i = (i+1+random.randi()%(all.size()-1))%all.size()
	last_take[sound] = i
	return all[i]

# The dice of the sounds are their own: the game's luck never depends on them.
func one_of(list: Array) -> Variant:
	return list[random.randi()%list.size()]

func note(sound: String,at: Variant,gain: float) -> void:
	played += 1
	if journaling:
		journal.append([clock,sound,at,gain])

# --- single sounds ----------------------------------------------------------

func rested(sound: String,rule: Dictionary) -> bool:
	return clock-last_time.get(sound,-9.0)>=rule.rest

# Heard the same everywhere: menus and match events.
func play(sound: String,gain := 0.0,pitch := 1.0) -> Voice:
	var rule := Catalog.rule(sound)
	if sound=="" or not is_inside_tree() or not rested(sound,rule):
		return null
	var stream := pick(sound)
	if not stream:
		return null
	var best: Voice = null
	for v in flat:
		if not v.busy():
			best = v
			break
		if not best or v.born<best.born:
			best = v
	start(best,sound,stream,rule,gain,pitch)
	# What belongs to the street pauses with it, even without a place.
	best.player.process_mode = PROCESS_MODE_ALWAYS if rule.bus in [&"Interface",&"Events"] else PROCESS_MODE_PAUSABLE
	best.player.play()
	note(sound,null,gain)
	return best

# Heard from a place. Returns null when it would not be worth a voice.
func at(sound: String,place: Vector3,gain := 0.0,pitch := 1.0,follow: Node3D = null) -> Voice:
	var rule := Catalog.rule(sound)
	if not is_inside_tree() or not rested(sound,rule):
		return null
	var ear := listener()
	var distance := ear.distance_to(place)
	if distance>rule.reach:
		return null
	var same := 0
	var free: Voice = null
	var worst: Voice = null
	var low := INF
	var twin: Voice = null
	for v in emitters:
		if not v.busy():
			free = v
			continue
		var worth := weight(v.rank,v.gain,v.player.unit_size,ear.distance_to(v.player.position))
		if worth<low:
			low = worth
			worst = v
		if v.sound==sound:
			same += 1
			if not twin or v.born<twin.born:
				twin = v
	var mine := weight(rule.rank,rule.gain+gain,rule.near,distance)
	var chosen := free
	if same>=rule.most:
		# Enough of these already: the oldest gives way if it is almost over.
		if twin.player.get_playback_position()<twin.player.stream.get_length()*0.6:
			refused += 1
			return null
		chosen = twin
		stolen += 1
	elif not free:
		if low>=mine:
			refused += 1
			return null
		chosen = worst
		stolen += 1
	var stream := pick(sound)
	if not stream:
		return null
	var p: AudioStreamPlayer3D = chosen.player
	chosen.player.stop()
	start(chosen,sound,stream,rule,gain,pitch)
	chosen.follow = follow
	p.unit_size = rule.near
	p.max_distance = rule.reach
	p.position = place
	p.max_db = clampf(p.volume_db,-24,6)
	chosen.muffled = blocked(ear,place) if distance>7 else 0.0
	chosen.muffle = chosen.muffled
	veil(p,chosen.muffle)
	p.volume_db -= 7*chosen.muffle
	# Turning it on again forgets where this emitter was before.
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	if follow:
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	p.play()
	if not chosen.minded and (follow or rule.rank>=40):
		chosen.minded = true
		minded.append(chosen)
	note(sound,place,gain)
	return chosen

func start(v: Voice,sound: String,stream: AudioStream,rule: Dictionary,gain: float,pitch: float) -> void:
	last_time[sound] = clock
	v.sound = sound
	v.rank = rule.rank
	v.gain = rule.gain+gain
	v.born = Time.get_ticks_msec()
	v.follow = null
	v.player.stream = stream
	v.player.bus = rule.bus
	v.player.volume_db = v.gain+random.randf_range(-rule.swing,rule.swing)*0.5
	v.player.pitch_scale = maxf(0.05,pitch*(1+random.randf_range(-rule.tone,rule.tone)))

# Importance first, then how loud it arrives.
static func weight(rank: float,gain: float,near: float,distance: float) -> float:
	return rank+gain-20*log(maxf(1,distance/near))/log(10)

# --- lasting sounds ---------------------------------------------------------

# With a node to follow it is heard from there; without one, all around.
func line(sound: String,follow: Node3D = null,stream: AudioStream = null) -> Line:
	var rule := Catalog.rule(sound)
	var l := Line.new()
	l.sound = sound
	l.gain = rule.gain
	l.spatial = follow!=null
	l.follow = follow
	if follow:
		var p := emitter()
		p.unit_size = rule.near
		p.max_distance = rule.reach
		p.max_db = clampf(rule.gain,-24,6)
		l.player = p
	else:
		l.player = AudioStreamPlayer.new()
	l.player.stream = stream if stream else pick(sound)
	l.player.bus = rule.bus
	l.player.volume_db = HIDDEN
	world.add_child(l.player)
	l.roster = sounding
	lines.append(l)
	return l

func drop(l: Line) -> void:
	if not l or l.over:
		return
	l.over = true
	l.fall = minf(l.fall,0.35)
	l.follow = null
	l.goal = 0
	if not l.awake:
		bury(l)

func bury(l: Line) -> void:
	l.player.queue_free()
	lines.erase(l)

# --- every step -------------------------------------------------------------

func listener() -> Vector3:
	if is_instance_valid(ears) and ears.is_inside_tree():
		return ears.global_position
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam else Vector3.ZERO

func _process(dt: float) -> void:
	var began := Time.get_ticks_usec()
	clock += dt
	# A slow phone takes several steps of the match at the same instant, and only the
	# last one can be heard: the voices follow once, for all the time that has passed.
	if due>0:
		blend(due)
		due = 0
	cost += Time.get_ticks_usec()-began

func blend(dt: float) -> void:
	var ear := listener()
	for i in range(sounding.size()-1,-1,-1):
		var l := sounding[i]
		if l.follow and not is_instance_valid(l.follow):
			drop(l)
		if l.goal==0 and l.level<0.002:
			l.player.stop()
			l.level = 0
			l.away = -1
			l.awake = false
			sounding.remove_at(i)
			if l.over:
				bury(l)
			continue
		l.level += (l.goal-l.level)*dt/(dt+(l.rise if l.goal>l.level else l.fall))
		l.pitch += (l.tone-l.pitch)*dt/(dt+0.05)
		var p = l.player
		var begins: bool = not p.playing
		if begins:
			l.pitch = l.tone
		var pitch := l.pitch
		if l.spatial:
			if l.follow:
				p.position = l.follow.global_position+l.lift
			l.muffle += (l.muffled-l.muffle)*dt/(dt+0.15)
			if absf(l.muffle-l.told_veil)>0.02:
				l.told_veil = l.muffle
				veil(p,l.muffle)
			pitch *= shift(l,ear,dt)
		var volume := l.gain+linear_to_db(maxf(l.level,0.0001))-7*l.muffle
		if begins or absf(volume-l.told_volume)>0.1:
			l.told_volume = volume
			p.volume_db = volume
		if begins or absf(pitch-l.told_pitch)>0.0015*pitch:
			l.told_pitch = pitch
			p.pitch_scale = maxf(0.05,pitch)
		if begins:
			if l.spatial:
				p.max_db = clampf(l.gain,-24,6)
			# Loops start anywhere, so two alike never run in step.
			p.play(random.randf()*maxf(0,p.stream.get_length()-0.1))
	for i in range(minded.size()-1,-1,-1):
		var v := minded[i]
		if not v.busy():
			v.minded = false
			minded.remove_at(i)
			continue
		if v.follow:
			if is_instance_valid(v.follow):
				v.player.position = v.follow.global_position
			else:
				v.follow = null
		if v.muffle!=v.muffled:
			var before := v.muffle
			v.muffle = move_toward(v.muffle,v.muffled,dt*5)
			veil(v.player,v.muffle)
			v.player.volume_db -= 7*(v.muffle-before)

# Doppler of a lasting sound: what matters is how fast it gets nearer, whoever is
# moving. The player's own version is lost each time its pitch is written, and an
# engine writes it all the time. Jumps, as in a change of camera, do not count.
func shift(l: Line,ear: Vector3,dt: float) -> float:
	if not l.spatial:
		return 1.0
	var away := ear.distance_to(l.player.position)
	var rate := (away-l.away)/dt if l.away>=0 else 0.0
	l.away = away
	if absf(rate)<90:
		l.rush = lerpf(l.rush,rate,1-exp(-dt/0.05))
	return SPEED_OF_SOUND/(SPEED_OF_SOUND+clampf(l.rush,-60,60))

# --- walls in between -------------------------------------------------------

func _physics_process(dt: float) -> void:
	if get_tree().paused:
		return
	var began := Time.get_ticks_usec()
	due += dt
	if not is_instance_valid(ears):
		cost += Time.get_ticks_usec()-began
		return
	# One look per step, taking turns among whatever is playing in the street.
	var count := minded.size()+sounding.size()
	for i in mini(count,8):
		turn = (turn+1)%count
		var it: RefCounted = minded[turn] if turn<minded.size() else sounding[turn-minded.size()]
		if it.spatial:
			it.muffled = blocked(listener(),it.player.position)
			break
	cost += Time.get_ticks_usec()-began

func blocked(from: Vector3,to: Vector3) -> float:
	var space := world.get_world_3d().direct_space_state if world.is_inside_tree() else null
	if not space or from.distance_squared_to(to)<4:
		return 0.0
	probe.from = from
	probe.to = to+Vector3.UP*0.8
	return 0.0 if space.intersect_ray(probe).is_empty() else 1.0

# Behind a building only the low end arrives.
static func veil(p: AudioStreamPlayer3D,amount: float) -> void:
	p.attenuation_filter_cutoff_hz = lerpf(5000,950,amount)
	p.attenuation_filter_db = lerpf(-14,-26,amount)

# --- channels ---------------------------------------------------------------

# 0 to 1 for each channel, on top of the mix of the game. A settings screen only
# needs these three.
func set_volume(channel: String,value: float) -> void:
	var bus := AudioServer.get_bus_index(channel)
	if bus<0 or not volumes.has(channel):
		return
	volumes[channel] = clampf(value,0,1)
	AudioServer.set_bus_mute(bus,volumes[channel]<=0)
	AudioServer.set_bus_volume_db(bus,base[channel]+linear_to_db(maxf(volumes[channel],0.0001)))

func volume(channel: String) -> float:
	return volumes.get(channel,1.0)

func apply(saved: Dictionary) -> void:
	for channel: String in saved:
		set_volume(channel,saved[channel])

# Silence in the street, for restarts: what was happening no longer is.
func hush() -> void:
	for v in emitters:
		v.player.stop()
		v.follow = null
	last_time.clear()

func active() -> int:
	var count := 0
	for v in emitters+flat:
		count += int(v.busy())
	for l in lines:
		count += int(l.player.playing)
	return count
