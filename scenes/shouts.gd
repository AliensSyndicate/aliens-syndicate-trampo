extends Control
# Balloons with what people shout at the driver. Few at a time, short, never
# the same line twice in a row, and nothing is ever earned from them. Whoever is
# left behind keeps the balloon at the edge of the screen, on their side.
const Agent = preload("../world/crowd/agent.gd")
const LIMIT := 2
const PAUSE := 1.1
const LIFE := 2.6
const EARSHOT := 28.0
var lang: RefCounted
var tour: Node3D
var bags := {}
var last := {}
var rest := 0.0
# Seconds until whoever rides may complain again, and whether that one is speaking.
var rush_rest := 0.0
var late_rest := 0.0
# Shouted during the physics step, shown in the next frame.
var waiting: Array = []
var balloons: Array[Label] = []
# The rest of the screen: answers [area, whether to go to its left or below it].
var taken := Callable()

func setup(language: RefCounted,scene: Node3D) -> void:
	lang = language
	tour = scene
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_PAUSABLE
	for i in LIMIT:
		var label := Label.new()
		label.add_theme_font_size_override("font_size",25)
		label.add_theme_color_override("font_color",Color("111529"))
		var style := StyleBoxFlat.new()
		style.bg_color = Color("fffdf4")
		style.border_color = Color("111529")
		style.set_border_width_all(3)
		style.set_corner_radius_all(16)
		style.corner_radius_bottom_left = 2
		style.content_margin_left = 16
		style.content_margin_right = 16
		style.content_margin_top = 5
		style.content_margin_bottom = 7
		label.add_theme_stylebox_override("normal",style)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.modulate.a = 0
		label.set_meta("left",0.0)
		add_child(label)
		balloons.append(label)
	tour.crowd.shouted.connect(shout)
	tour.restarted.connect(clear)
	tour.car.bumped.connect(func(_at: Vector3,force: float):
		if force>6:
			ride("ride_rush"))
	tour.work.paid.connect(func(job):
		if job.rides() and job.bonus!=0:
			say(job,"ride_happy" if job.bonus>0 else "ride_unhappy"))

# Whoever is being taken somewhere comments on what is happening, and on nothing else.
func ride(group: String) -> void:
	var job = tour.work.job
	if job and job.rides() and job.state==job.State.DELIVER and rush_rest<=0:
		rush_rest = 14.0
		say(job,group)

func say(job: RefCounted,group: String) -> void:
	if tour.manual and not tour.aerial and not tour.paused and not job.party.is_empty():
		waiting = [job.party[0],group]

func listen_to_rider(dt: float) -> void:
	rush_rest = maxf(0,rush_rest-dt)
	late_rest = maxf(0,late_rest-dt)
	if tour.car.speed>23:
		ride("ride_rush")
	var job = tour.work.job
	# Only somebody who is in fact running late complains of it.
	if job and job.rides() and job.state==job.State.DELIVER and job.left<job.limit*0.2 and late_rest<=0:
		late_rest = 25.0
		say(job,"ride_late")

# Every line of a group comes up once before any of them repeats.
func line_index(group: String) -> int:
	var bag: Array = bags.get(group,[])
	if bag.is_empty():
		bag = range(lang.lines("shouts_"+group).size())
		bag.shuffle()
		if bag.size()>1 and bag[-1]==last.get(group,-1):
			bag.push_front(bag.pop_back())
		bags[group] = bag
	last[group] = bag.pop_back()
	return last[group]

func shout(agent: Agent,group: String) -> void:
	if not tour.manual or tour.aerial or tour.paused:
		return
	# A customer's one-time call can wait for a passer-by to finish.
	if group in tour.stage.fauna.JOBS:
		waiting = [agent,group]
	elif waiting.is_empty() and rest<=0 and not tour.stage.fauna.speaking():
		waiting = [agent,group]

func clear() -> void:
	tour.stage.fauna.silence()
	rest = 0
	waiting = []
	for label in balloons:
		label.set_meta("left",0.0)
		label.modulate.a = 0

func begin() -> void:
	var agent: Agent = waiting[0]
	var car: Vector3 = tour.car.position
	var rider: bool = str(waiting[1]).begins_with("ride_")
	if rider or Vector2(car.x,car.z).distance_to(agent.place)<EARSHOT:
		for label in balloons:
			if label.get_meta("left")<=0:
				var group: String = waiting[1]
				var index := line_index(group)
				label.text = lang.lines("shouts_"+group)[index]
				var duration: float = tour.stage.fauna.speak(agent,group,index,car+Vector3.UP*1.4 if rider else Vector3.INF)
				label.set_meta("rider",rider)
				rest = maxf(PAUSE,duration+0.12)
				label.set_meta("agent",agent)
				label.set_meta("left",maxf(LIFE,duration+0.22))
				label.set_meta("new",true)
				break
	waiting = []

func follow(label: Label,dt: float) -> void:
	var agent: Agent = label.get_meta("agent")
	var cam := get_viewport().get_camera_3d()
	var spot := agent.drawn()
	var top := Vector3(spot.x,tour.crowd.walks.height(spot)+agent.lift+agent.height+0.12,spot.y)
	if label.get_meta("rider",false):
		top = tour.car.position+Vector3.UP*(tour.car.size.y+0.5)
	var local := cam.global_transform.affine_inverse()*top
	var extent := label.get_minimum_size()
	var at := Vector2(size.x if local.x>0 else 0.0,size.y*0.44)
	if local.z<-1.5:
		at = cam.unproject_position(top)-Vector2(14,extent.y)
	at = at.clamp(Vector2(24,92),size-extent-Vector2(24,size.y*0.34))
	if taken.is_valid():
		for area: Array in taken.call():
			if area[0].intersects(Rect2(at,extent)):
				if area[1]:
					at.x = area[0].position.x-extent.x
				else:
					at.y = area[0].end.y
	# Two at the same place: one above the other.
	var other := balloons[1-balloons.find(label)]
	if other.get_meta("left")>label.get_meta("left") and Rect2(other.position,other.size).grow(6).intersects(Rect2(at,extent)):
		at.y = other.position.y-extent.y-10
	label.position = at if label.get_meta("new") else label.position.lerp(at,1-exp(-14*dt))
	label.set_meta("new",false)

func _process(dt: float) -> void:
	rest = maxf(0,rest-dt)
	listen_to_rider(dt)
	if not waiting.is_empty() and rest<=0 and not tour.stage.fauna.speaking():
		begin()
	for label in balloons:
		var left: float = label.get_meta("left")
		if left>0:
			follow(label,dt)
			left -= dt
			label.set_meta("left",left)
			label.modulate.a = clampf(minf(left*4,(LIFE-left)*10),0,1)
