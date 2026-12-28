extends Control
# The work on the screen: the offer to take with one tap, what to do now, the
# arrow along the streets and the money of the match. It only looks at
# work/shift.gd; the one thing it asks for is to accept an offer.
const Shift = preload("../work/shift.gd")
const State = Shift.State
const INK := Color("111529")
const GOLD := Color("ffcc36")
const NAMES := {"meia":"Meia Nove","ifome":"iFome"}
const WIDE := 344.0
const TALL := 214.0
const LINE := 104.0
const TOP := 146.0
# Seconds that the pay stays on the screen.
const CHEER := 2.8
var lang: RefCounted
var tour: Node3D
var work: Shift
var minimap: Control
var font := FontVariation.new()
# Free part of the screen, without cutouts.
var area := Rect2()
# Direction of the arrow, 0 is straight ahead.
var turn := 0.0
var last: Shift.Job
var cheer := 0.0
var money := 0.0
var flash := 0.0

func setup(language: RefCounted,scene: Node3D,map: Control) -> void:
	lang = language
	tour = scene
	work = scene.work
	minimap = map
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.75
	work.paid.connect(func(job):
		last = job
		cheer = CHEER)
	work.offered.connect(func(_job): flash = 1)
	tour.restarted.connect(func():
		cheer = 0
		money = 0)

func place(free: Rect2) -> void:
	area = free
	queue_redraw()

# What speech balloons must not cover, and where they go instead.
func busy() -> Array:
	var taken := []
	if offering():
		taken.append([card().grow(10),true])
	elif work.job and work.job.active():
		taken.append([Rect2(card().position,Vector2(WIDE,LINE)).grow(10),true])
	if guiding():
		taken.append([Rect2(size.x/2-80,90,160,146),false])
	return taken

func offering() -> bool:
	return work.job!=null and work.job.state==State.OFFERED and tour.manual and not tour.paused

func card() -> Rect2:
	return Rect2(area.end.x-WIDE,TOP,WIDE,TALL)

# True when the finger was for the offer. Buttons only follow the first finger,
# and that one is usually steering.
func tap(at: Vector2) -> bool:
	return offering() and card().grow(10).has_point(at) and work.accept()

func _process(dt: float) -> void:
	visible = tour.manual
	if not visible:
		return
	cheer = maxf(0,cheer-dt)
	flash = maxf(0,flash-dt*2.5)
	money = move_toward(money,work.earned,dt*maxf(12,absf(work.earned-money)*4))
	if guiding():
		var to: Vector2 = work.heading()-minimap.here
		if to.length()>0.5:
			turn = lerp_angle(turn,minimap.ahead.angle_to(to),1-exp(-9*dt))
	queue_redraw()

func guiding() -> bool:
	return work.job!=null and work.job.state in [State.COLLECT,State.DELIVER]

# --- drawing ----------------------------------------------------------------

func text(at: Vector2,words: String,pixels: int,color := Color.WHITE,wide := -1.0,align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	if wide>0:
		words = fit(words,pixels,wide)
	draw_string(font,(at+Vector2(0,font.get_ascent(pixels))).round(),words,align,wide,pixels,color)

func fit(words: String,pixels: int,wide: float) -> String:
	if width(words,pixels)<=wide:
		return words
	while words.length()>1 and width(words+"…",pixels)>wide:
		words = words.left(-1)
	return words.strip_edges()+"…"

func width(words: String,pixels: int) -> float:
	return font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x

func plate(box: Rect2,color: Color) -> void:
	var lean := box.size.y*0.06
	draw_colored_polygon(PackedVector2Array([box.position+Vector2(lean,0),Vector2(box.end.x+lean,box.position.y),box.end-Vector2(lean,0),Vector2(box.position.x-lean,box.end.y)]),color)

func _draw() -> void:
	if not work:
		return
	var total := width(lang.msg("money") % roundi(money),30)
	var purse := Rect2(area.end.x-total-32,96,total+32,42)
	plate(purse,Color(INK,0.88))
	text(purse.position+Vector2(16,0),lang.msg("money") % roundi(money),30,GOLD)
	if offering():
		draw_offer()
	elif work.job and work.job.active():
		draw_task()
	if tour.aerial:
		draw_place()
	elif guiding():
		draw_arrow()
	if cheer>0:
		draw_cheer()

func icons(at: Vector2,job: Shift.Job,color: Color) -> float:
	var x := at.x
	for i in job.people:
		draw_circle(Vector2(x+9,at.y+6),5.5,color,true,-1,true)
		draw_colored_polygon(PackedVector2Array([Vector2(x,at.y+25),Vector2(x+3,at.y+14),Vector2(x+15,at.y+14),Vector2(x+18,at.y+25)]),color)
		x += 24
	for i in job.boxes:
		draw_rect(Rect2(x,at.y+7,20,18),color)
		draw_rect(Rect2(x+5,at.y+1,10,6),color,false,2.5)
		x += 27
	return x

func draw_offer() -> void:
	var job := work.job
	var tint: Color = Shift.TINT[job.app]
	var box := card()
	plate(box.grow(3+flash*7),tint)
	plate(box,INK)
	var at := box.position+Vector2(20,10)
	text(at,NAMES[job.app],26,tint)
	text(at+Vector2(0,-5),lang.msg("money") % job.pay,38,GOLD,WIDE-40,HORIZONTAL_ALIGNMENT_RIGHT)
	var x := icons(at+Vector2(0,40),job,Color.WHITE)
	text(Vector2(x+6,at.y+39),lang.msg("metres") % (roundi(job.length/10)*10),21,Color("b9c0d6"))
	text(at+Vector2(0,69),lang.msg("offer_from") % job.from.title,20,Color.WHITE,WIDE-40)
	text(at+Vector2(0,94),lang.msg("offer_to") % job.to.title,20,Color.WHITE,WIDE-40)
	# The time to decide runs out behind the words.
	var bar := Rect2(box.position+Vector2(12,TALL-62),Vector2(WIDE-24,50))
	draw_rect(bar,Color(GOLD,0.35))
	draw_rect(Rect2(bar.position,Vector2(bar.size.x*clampf(work.patience/Shift.PATIENCE,0,1),bar.size.y)),GOLD)
	text(bar.position+Vector2(0,8),lang.msg("offer_accept"),25,INK,bar.size.x,HORIZONTAL_ALIGNMENT_CENTER)

func draw_task() -> void:
	var job := work.job
	var tint: Color = Shift.TINT[job.app]
	var box := Rect2(card().position,Vector2(WIDE,LINE))
	plate(box,Color(INK,0.88))
	draw_rect(Rect2(box.position+Vector2(4,0),Vector2(6,LINE)),tint)
	var at := box.position+Vector2(22,8)
	var x := icons(at,job,tint)
	text(Vector2(x+6,at.y-2),NAMES[job.app],23,tint)
	text(at+Vector2(0,-3),lang.msg("money") % job.pay,25,GOLD,WIDE-42,HORIZONTAL_ALIGNMENT_RIGHT)
	var words: String
	match job.state:
		State.COLLECT: words = lang.msg("job_fetch_"+job.app)
		State.DELIVER: words = lang.msg("job_take")
		_: words = lang.msg("job_wait")
	text(at+Vector2(0,30),words,17,Color("b9c0d6"),WIDE-42)
	text(at+Vector2(0,50),job.target().title,22,Color.WHITE,WIDE-42)
	if job.state==State.DELIVER:
		# What being quick is still worth.
		var bar := Rect2(box.position+Vector2(12,LINE-8),Vector2(WIDE-24,5))
		draw_rect(bar,Color(1,1,1,0.2))
		draw_rect(Rect2(bar.position,Vector2(bar.size.x*job.left/job.limit,5)),GOLD if job.left>10 else Color("ff5b45"))

func draw_arrow() -> void:
	var tint: Color = Shift.TINT[work.job.app]
	var middle := Vector2(size.x/2,142)
	var shape := PackedVector2Array()
	for p: Vector2 in [Vector2(0,-1),Vector2(0.86,0.12),Vector2(0.36,0.12),Vector2(0.36,0.86),Vector2(-0.36,0.86),Vector2(-0.36,0.12),Vector2(-0.86,0.12)]:
		# Lying on the road, a little away from the eye.
		shape.append(middle+(p*44).rotated(turn)*Vector2(1,0.72))
	var under := PackedVector2Array()
	for p in shape:
		under.append(p+Vector2(0,8))
	draw_colored_polygon(under,tint.darkened(0.55))
	draw_colored_polygon(shape,tint)
	shape.append(shape[0])
	draw_polyline(shape,INK,3,true)
	var words: String = lang.msg("job_stop") if work.close else lang.msg("metres") % (roundi(work.remaining()/10)*10)
	var wide := width(words,26)
	var box := Rect2(middle+Vector2(-wide/2-14,50),Vector2(wide+28,36))
	plate(box,GOLD if work.close else Color(INK,0.88))
	text(box.position+Vector2(14,0),words,26,INK if work.close else Color.WHITE)

# From above there is no arrow: the place itself is marked.
func draw_place() -> void:
	if not work.job or not work.job.active():
		return
	var cam := get_viewport().get_camera_3d()
	var stop := work.job.target()
	var at := cam.unproject_position(Vector3(stop.place.x,stop.high,stop.place.y))
	at = at.clamp(area.position+Vector2(24,110),area.end-Vector2(24,24))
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
	if last.bonus>0:
		words = lang.msg("job_quick") % last.bonus
		wide = width(words,24)
		box = Rect2(middle+Vector2(-wide/2-14,86),Vector2(wide+28,34))
		plate(box,Color(INK,0.88*fade))
		text(box.position+Vector2(14,0),words,24,Color(1,1,1,fade))
