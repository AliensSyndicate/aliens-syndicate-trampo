extends "sheet.gd"
# The work on the screen: the offers, each to take with one tap, what to do now, the
# arrow along the streets and what each job paid. It only looks at work/shift.gd; the
# one thing it asks for is to accept an offer.
const Shift = preload("../work/shift.gd")
const State = Shift.State
const Market = preload("../work/market.gd")
const NAMES := {"69":"69","ifome":"iFome","mercado":"Mercado Aberto"}
const WIDE := 344.0
const TALL := 96.0
const GAP := 6.0
const LINE := 104.0
# Metres in a straight line that take about all the time there is to get there.
const DISTANT := 700.0
# Seconds that the pay stays on the screen.
const CHEER := 2.8
# And that somebody else was faster.
const SORRY := 1.8
var tour: Node3D
var work: Shift
var minimap: Control
# Free part of the screen, from under the ranking on: the cards hang from its corner.
var area := Rect2()
# Direction of the arrow, 0 is straight ahead.
var turn := 0.0
var last: Shift.Job
var cheer := 0.0
var flash := 0.0
var sorry := 0.0
var regret := ""
# Each offer keeps its place while it is there, so that no finger lands on another one.
var slots: Array[Shift.Job] = []

func setup(language: RefCounted,scene: Node3D,map: Control) -> void:
	prepare(language)
	tour = scene
	work = scene.work
	minimap = map
	work.paid.connect(func(job):
		last = job
		cheer = CHEER)
	slots.resize(Market.MOST)
	work.offered.connect(func(_job): flash = 1)
	work.taken.connect(func(job):
		if work.asked==job.id:
			lament("offer_taken",SORRY))
	work.failed.connect(func(_job,fetched): lament("job_expired" if fetched else "job_missed",CHEER))
	tour.restarted.connect(func():
		cheer = 0
		sorry = 0)

func lament(key: String,seconds: float) -> void:
	regret = lang.msg(key)
	sorry = seconds

func place(free: Rect2) -> void:
	area = free
	queue_redraw()

# What speech balloons must not cover, and where they go instead.
func busy() -> Array:
	var taken := []
	if offering():
		for i in slots.size():
			if slots[i]:
				taken.append([card(i).grow(GAP/2),true])
	elif work.job and work.job.active():
		taken.append([Rect2(card().position,Vector2(WIDE,LINE)).grow(10),true])
	if guiding():
		taken.append([Rect2(size.x/2-80,90,160,146),false])
	return taken

func offering() -> bool:
	return not work.offers.is_empty() and tour.manual and not tour.paused and not tour.menu

func card(i := 0) -> Rect2:
	return Rect2(area.end.x-WIDE,area.position.y+(TALL+GAP)*i,WIDE,TALL)

# True when the finger was for an offer. Buttons only follow the first finger,
# and that one is usually steering.
func tap(at: Vector2) -> bool:
	if not offering():
		return false
	arrange()
	for i in slots.size():
		if slots[i] and card(i).grow(GAP/2).has_point(at):
			work.accept(slots[i].id)
			return true
	return false

func arrange() -> void:
	for i in slots.size():
		if not slots[i] in work.offers:
			slots[i] = null
	for job in work.offers:
		var free := slots.find(null)
		if free>=0 and not job in slots:
			slots[free] = job

func _process(dt: float) -> void:
	visible = tour.manual
	if not visible:
		return
	cheer = maxf(0,cheer-dt)
	flash = maxf(0,flash-dt*2.5)
	sorry = maxf(0,sorry-dt)
	arrange()
	if guiding():
		var to: Vector2 = work.heading()-minimap.here
		if to.length()>0.5:
			turn = lerp_angle(turn,minimap.ahead.angle_to(to),1-exp(-9*dt))
	queue_redraw()

func guiding() -> bool:
	return work.job!=null and work.job.state in [State.COLLECT,State.DELIVER]

# --- drawing ----------------------------------------------------------------

func _draw() -> void:
	if not work:
		return
	if offering():
		for i in slots.size():
			if slots[i]:
				draw_offer(slots[i],card(i))
	elif work.job and work.job.active():
		draw_task()
	if tour.aerial:
		draw_place()
	elif guiding():
		draw_arrow()
	if cheer>0:
		draw_cheer()
	if sorry>0:
		draw_sorry()

func icons(at: Vector2,job: Shift.Job,color: Color) -> float:
	var x := at.x
	for i in job.people:
		draw_circle(Vector2(x+9,at.y+6),5.5,color,true,-1,true)
		draw_colored_polygon(PackedVector2Array([Vector2(x,at.y+25),Vector2(x+3,at.y+14),Vector2(x+15,at.y+14),Vector2(x+18,at.y+25)]),color)
		x += 24
	if job.boxes>4:
		draw_box(Vector2(x,at.y),color)
		text(Vector2(x+26,at.y-1),"×%d" % job.boxes,23,color)
		return x+34+width("×%d" % job.boxes,23)
	for i in job.boxes:
		draw_box(Vector2(x,at.y),color)
		x += 27
	return x

func draw_box(at: Vector2,color: Color) -> void:
	draw_rect(Rect2(at.x,at.y+7,20,18),color)
	draw_rect(Rect2(at.x+5,at.y+1,10,6),color,false,2.5)

func draw_offer(job: Shift.Job,box: Rect2) -> void:
	var tint: Color = Shift.TINT[job.app]
	var chosen: bool = work.asked==job.id
	plate(box.grow(3+(flash*5 if job==work.offers.back() else 0.0)),GOLD if chosen else PAPER)
	plate(box,INK)
	draw_rect(Rect2(box.position+Vector2(4,0),Vector2(6,TALL)),GOLD if chosen else tint)
	var at := box.position+Vector2(20,2)
	var x := icons(at,job,tint)
	var pay: String = lang.msg("money") % job.pay
	text(Vector2(x+4,at.y),NAMES[job.app],19,tint,at.x+WIDE-48-width(pay,30)-x)
	text(at+Vector2(0,-4),pay,30,GOLD,WIDE-36,HORIZONTAL_ALIGNMENT_RIGHT)
	var far: String = lang.msg("metres") % (roundi(job.length/10)*10)
	# How far it is to get there, in a minute: red when that is hardly possible.
	var away: float = Vector2(tour.car.position.x,tour.car.position.z).distance_to(job.from.place)
	var there: String = lang.msg("offer_away") % (roundi(away/10)*10)
	text(at+Vector2(0,25),lang.msg("offer_from") % job.from.title,18,PAPER,WIDE-46-width(there,18))
	text(at+Vector2(0,25),there,18,RED if away>DISTANT else PALE,WIDE-36,HORIZONTAL_ALIGNMENT_RIGHT)
	text(at+Vector2(0,43),lang.msg("offer_to") % job.to.title,18,PAPER,WIDE-46-width(far,18))
	text(at+Vector2(0,43),far,18,PALE,WIDE-36,HORIZONTAL_ALIGNMENT_RIGHT)
	# The time to decide runs out behind the words.
	var bar := Rect2(box.position+Vector2(14,TALL-26),Vector2(WIDE-24,22))
	draw_rect(bar,Color(GOLD,0.28))
	draw_rect(Rect2(bar.position,Vector2(bar.size.x*clampf(job.patience/Market.PATIENCE,0,1),bar.size.y)),GOLD)
	text(bar.position+Vector2(0,-2),"…" if chosen else lang.msg("offer_accept"),18,INK,bar.size.x,HORIZONTAL_ALIGNMENT_CENTER)

func draw_sorry() -> void:
	var fade := clampf(sorry*4,0,1)
	var words := regret
	var wide := width(words,24)
	var box := Rect2(Vector2(size.x/2-wide/2-16,262),Vector2(wide+32,38))
	plate(box,Color(INK,0.88*fade))
	text(box.position+Vector2(16,2),words,24,Color(1,1,1,fade))

func draw_task() -> void:
	var job := work.job
	var tint: Color = Shift.TINT[job.app]
	var box := Rect2(card().position,Vector2(WIDE,LINE))
	plate(box.grow(2),PAPER)
	plate(box,INK)
	draw_rect(Rect2(box.position+Vector2(4,0),Vector2(6,LINE)),GOLD)
	var at := box.position+Vector2(22,8)
	var x := icons(at,job,tint)
	var pay: String = lang.msg("money") % job.pay
	text(Vector2(x+6,at.y-1),NAMES[job.app],19,tint,at.x+WIDE-54-width(pay,25)-x)
	text(at+Vector2(0,-3),pay,25,GOLD,WIDE-42,HORIZONTAL_ALIGNMENT_RIGHT)
	var words: String
	match job.state:
		State.COLLECT: words = lang.msg("job_fetch_"+job.app)
		State.DELIVER: words = lang.msg("job_take")
		_: words = lang.msg("job_wait")
	var clock := time_of(job)
	var late := job.left<0
	text(at+Vector2(0,30),words,17,PALE,WIDE-54-width(clock,20))
	text(at+Vector2(0,27),clock,20,RED if job.left<10 else PAPER,WIDE-42,HORIZONTAL_ALIGNMENT_RIGHT)
	text(at+Vector2(0,50),job.target().title,22,PAPER,WIDE-42)
	# What is left of the time and, once it is late, until nobody waits any more.
	var bar := Rect2(box.position+Vector2(14,LINE-9),Vector2(WIDE-26,6))
	var whole: float = job.limit if job.aboard() else Shift.Job.FETCH
	var part := clampf(1+job.left/(whole*Shift.Job.LATE) if late else job.left/whole,0,1)
	draw_rect(bar,Color(1,1,1,0.18))
	draw_rect(Rect2(bar.position,Vector2(bar.size.x*part,6)),RED if job.left<10 else TEAL)
	if job.aboard() and not late:
		# Up to here there is a tip.
		draw_rect(Rect2(bar.position+Vector2(bar.size.x*(1-Shift.Job.EARLY)-1,-3),Vector2(3,12)),PAPER)

func time_of(job: Shift.Job) -> String:
	if job.left>=0:
		var seconds := ceili(job.left)
		return "%d:%02d" % [seconds/60,seconds%60]
	return lang.msg("job_late") % absi(job.extra()) if job.aboard() else "0:00"

func draw_arrow() -> void:
	var tint: Color = GOLD
	var middle := Vector2(size.x/2,142)
	var shape := PackedVector2Array()
	for p: Vector2 in [Vector2(0,-1),Vector2(0.86,0.12),Vector2(0.36,0.12),Vector2(0.36,0.86),Vector2(-0.36,0.86),Vector2(-0.36,0.12),Vector2(-0.86,0.12)]:
		# Lying on the road, a little away from the eye.
		shape.append(middle+(p*44).rotated(turn)*Vector2(1,0.72))
	var under := PackedVector2Array()
	for p in shape:
		under.append(p+Vector2(0,7))
	draw_colored_polygon(under,INK)
	draw_colored_polygon(shape,tint)
	shape.append(shape[0])
	draw_polyline(shape,INK,3.5,true)
	var words: String = lang.msg("job_stop") if work.close else lang.msg("metres") % (roundi(work.remaining()/10)*10)
	var wide := width(words,26)
	var box := Rect2(middle+Vector2(-wide/2-14,50),Vector2(wide+28,36))
	plate(box.grow(2),PAPER if not work.close else INK)
	plate(box,GOLD if work.close else INK)
	text(box.position+Vector2(14,0),words,26,INK if work.close else PAPER)

# From above there is no arrow: the place itself is marked.
func draw_place() -> void:
	if not work.job or not work.job.active():
		return
	var cam := get_viewport().get_camera_3d()
	var stop := work.job.target()
	var at := cam.unproject_position(Vector3(stop.place.x,stop.high,stop.place.y))
	at = at.clamp(Vector2(area.position.x+24,110),area.end-Vector2(24,24))
	draw_circle(at,15,INK,true,-1,true)
	draw_circle(at,11,Shift.TINT[work.job.app],true,-1,true)

func draw_cheer() -> void:
	var fade := clampf(minf(cheer*3,(CHEER-cheer)*8),0,1)
	var middle := Vector2(size.x/2,214-18*(1-fade))
	var words: String = "+"+lang.msg("money") % (last.pay+last.bonus)
	var wide := width(words,58)
	var box := Rect2(middle-Vector2(wide/2+28,0),Vector2(wide+56,76))
	plate(box.grow(4),Color(GOLD,fade))
	plate(box,Color(INK,fade))
	text(box.position+Vector2(28,-3),words,58,Color(GOLD,fade))
	if last.bonus!=0:
		words = lang.msg("job_quick" if last.bonus>0 else "job_was_late") % absi(last.bonus)
		wide = width(words,24)
		box = Rect2(middle+Vector2(-wide/2-14,86),Vector2(wide+28,34))
		plate(box,Color(INK,0.88*fade))
		text(box.position+Vector2(14,0),words,24,Color(1,1,1,fade))
