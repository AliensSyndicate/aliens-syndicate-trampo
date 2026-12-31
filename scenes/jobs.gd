extends "sheet.gd"
# Bolt-inspired Live Activity notification cards placed on the left side below the
# minimap / street name / pause button. Each card uses the same semi-transparent
# white surface as the joystick buttons, displays the company SVG logo with rounded
# corners on the left spanning the first two lines, along
# whose progress bar rides the arrow that marks the other players on the minimap.
const Shift = preload("../work/shift.gd")
const Pedal = preload("pedal.gd")
const State = Shift.State
const Market = preload("../work/market.gd")
const NAMES := {"69":"69","ifome":"iFome","mercado":"Mercado"}
const LOGOS := {
	"69": preload("res://art/empresas/69.svg"),
	"ifome": preload("res://art/empresas/iFome.svg"),
	"mercado": preload("res://art/empresas/mercado-aberto.svg"),
}
const WIDE := 344.0
const TALL := 188.0
const STACK_PEEK := 30.0
const BTN_H := 50.0
const GAP := 6.0
const LINE := 92.0
const SLATE := Color("334155")
const TRACK := Color(0.06, 0.08, 0.12, 0.14)
# Joystick button surface tone (same as pedal.gd).
const CARD_ALPHA := 0.78
const DISTANT := 700.0
const CHEER := 2.8
const SORRY := 1.8
# The sign over the middle of a stop: how far it is seen, and the least it shrinks to.
const SEEN := 90.0
const SMALL := 0.7
var tour: Node3D
var work: Shift
var minimap: Control
# Left-anchored notification region below minimap / street name / pause.
var area := Rect2()
var turn := 0.0
var last: Shift.Job
var cheer := 0.0
var flash := 0.0
var sorry := 0.0
var regret := ""
var regret_app := "69"
var slots: Array[Shift.Job] = []
var _card_bg := StyleBoxFlat.new()
var _card_border := StyleBoxFlat.new()
var _card_shd := StyleBoxFlat.new()
var _chip_bg := StyleBoxFlat.new()
var _dist_bg := StyleBoxFlat.new()
var _btn_bg := StyleBoxFlat.new()

func setup(language: RefCounted,scene: Node3D,map: Control) -> void:
	prepare(language)
	tour = scene
	work = scene.work
	minimap = map
	_card_bg.bg_color = Color(PAPER.r,PAPER.g,PAPER.b,CARD_ALPHA)
	_card_bg.border_color = Color(INK,0.24)
	_card_bg.set_border_width_all(1)
	_card_bg.set_corner_radius_all(16)
	_card_bg.anti_aliasing = true
	_card_border.draw_center = false
	_card_border.set_border_width_all(1)
	_card_border.set_corner_radius_all(16)
	_card_border.anti_aliasing = true
	_card_shd.bg_color = Color(INK,0.18)
	_card_shd.set_corner_radius_all(16)
	_card_shd.anti_aliasing = false
	_chip_bg.bg_color = Color(PAPER.r,PAPER.g,PAPER.b,0.88)
	_chip_bg.border_color = Color(INK,0.22)
	_chip_bg.set_border_width_all(1)
	_chip_bg.set_corner_radius_all(5)
	_chip_bg.anti_aliasing = false
	_dist_bg.set_border_width_all(0)
	_dist_bg.set_corner_radius_all(10)
	_dist_bg.anti_aliasing = false
	_btn_bg.set_corner_radius_all(10)
	_btn_bg.anti_aliasing = true
	work.paid.connect(func(job):
		last = job
		cheer = CHEER)
	slots.resize(Market.MOST)
	work.offered.connect(func(_job): flash = 1)
	work.taken.connect(func(job):
		if work.asked==job.id:
			lament(job.app,"offer_taken",SORRY))
	work.failed.connect(func(job,fetched): lament(job.app,"job_expired" if fetched else "job_missed",CHEER))
	tour.restarted.connect(func():
		cheer = 0
		sorry = 0)

func lament(app: String,key: String,seconds: float) -> void:
	regret_app = app
	regret = lang.msg(key)
	sorry = seconds

func place(free: Rect2) -> void:
	area = free
	queue_redraw()

func busy() -> Array:
	var taken := []
	if offering():
		for i in slots.size():
			if slots[i]:
				taken.append([card(i).grow(GAP/2),false])
	elif work.job and work.job.active():
		taken.append([task_card().grow(10),false])
	if guiding():
		taken.append([Rect2(size.x/2-80,90,160,146),false])
	var sign_box := sign_place()
	if sign_box.has_area():
		taken.append([sign_box,false])
	return taken

func offering() -> bool:
	return not work.offers.is_empty() and tour.manual and not tour.paused and not tour.menu

# Left-aligned stack: slot 0 in front at the bottom, slots 1..2 peeking above.
func card(i := 0) -> Rect2:
	var inset := float(i)*8.0
	var w := WIDE-inset*2.0
	return Rect2(area.position.x+inset,area.end.y-TALL-STACK_PEEK*float(i),w,TALL)

func task_card() -> Rect2:
	return Rect2(area.position.x,area.position.y,WIDE,LINE)

# Front-to-back hit testing so tapping the front card or any peeking header works.
func tap(at: Vector2) -> bool:
	if not offering():
		return false
	arrange()
	for i in slots.size():
		if slots[i] and card(i).grow(2.0).has_point(at):
			work.accept(slots[i].id)
			return true
	return false

func arrange() -> void:
	# Those of the list in its order, the next one in front.
	if work.offers.any(func(job): return job.total>0):
		var next := work.offers.duplicate()
		next.sort_custom(func(a,b): return a.number<b.number)
		for i in slots.size():
			slots[i] = next[i] if i<next.size() else null
		return
	for i in slots.size():
		if not slots[i] in work.offers:
			slots[i] = null
	for job in work.offers:
		var free := slots.find(null)
		if free>=0 and not job in slots:
			slots[free] = job

# Throttle HUD redraws when only animated guide/bars tick (state changes redraw immediately).
var _redraw_wait := 0.0
var _last_hud_key := ""

func _process(dt: float) -> void:
	visible = tour.manual
	if not visible:
		return
	var anim := cheer > 0.0 or flash > 0.0 or sorry > 0.0
	cheer = maxf(0,cheer-dt)
	flash = maxf(0,flash-dt*2.5)
	sorry = maxf(0,sorry-dt)
	arrange()
	var active_guide := guiding()
	if active_guide:
		# Always point straight to the destination (not the next route turn).
		var to: Vector2 = work.job.target().place-minimap.here
		if to.length()>0.5:
			turn = lerp_angle(turn,minimap.ahead.angle_to(to),1-exp(-9*dt))
	var key := "%d|%d|%d|%d" % [
		work.job.state if work.job else -1,
		1 if slots[0] else 0,
		1 if slots[1] else 0,
		1 if slots[2] else 0,
	]
	if key != _last_hud_key:
		_last_hud_key = key
		_redraw_wait = 0.0
		queue_redraw()
		return
	if anim or active_guide:
		_redraw_wait -= dt
		if _redraw_wait <= 0.0:
			_redraw_wait = 0.066
			queue_redraw()

func guiding() -> bool:
	return work.job!=null and work.job.state in [State.COLLECT,State.DELIVER]

# --- drawing ----------------------------------------------------------------

func _draw() -> void:
	if not work:
		return
	# Under everything else: it belongs to the street.
	draw_stop_sign()
	if offering():
		for k in range(slots.size()-1,-1,-1):
			if slots[k]:
				draw_offer(slots[k],card(k),k)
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

func _store_color(app: String) -> Color:
	match app:
		"69": return Color("e6b800")
		"ifome": return Color("e2010f")
		_: return Color("001375")

# Textured rounded rectangle drawn directly with exact UVs (no border, crisp corners).
func _draw_rounded_logo(rect: Rect2,app: String,corner_r: float,alpha := 1.0) -> void:
	var tex: Texture2D = LOGOS[app]
	var r := minf(corner_r,minf(rect.size.x,rect.size.y)*0.5)
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var steps := 2
	var centers := [
		Vector2(rect.end.x-r,rect.position.y+r),
		Vector2(rect.end.x-r,rect.end.y-r),
		Vector2(rect.position.x+r,rect.end.y-r),
		Vector2(rect.position.x+r,rect.position.y+r),
	]
	var starts := [-PI*0.5,0.0,PI*0.5,PI]
	for c_idx in 4:
		var c: Vector2 = centers[c_idx]
		var a0: float = starts[c_idx]
		for s in steps+1:
			var a := a0+float(s)/float(steps)*(PI*0.5)
			var p := c+Vector2(cos(a),sin(a))*r
			pts.append(p)
			uvs.append((p-rect.position)/rect.size)
	var tint := Color(1.0,1.0,1.0,alpha)
	draw_polygon(pts,PackedColorArray([tint]),uvs,tex)

func _draw_bolt_track(left_x: float,right_x: float,y: float,part: float,color: Color,app: String) -> void:
	var end_r := 7.0
	var marker_size := 20.0
	var marker_half := marker_size*0.5
	var track_end := right_x-end_r*2.0-8.0
	var clamped := clampf(part,0.0,1.0)
	var span := maxf(10.0,(track_end-marker_half)-left_x)
	var pos_x := left_x+span*clamped
	# Track background & active colored segment (skip tiny 2px end-cap circles).
	draw_line(Vector2(left_x,y),Vector2(right_x-end_r-6.0,y),TRACK,4.0,true)
	if pos_x>left_x+2.0:
		draw_line(Vector2(left_x,y),Vector2(pos_x,y),color,4.0,true)
	# Destination donut ring.
	draw_circle(Vector2(right_x-end_r,y),end_r,color,true,-1,true)
	draw_circle(Vector2(right_x-end_r,y),2.8,PAPER,true,-1,true)
	# The arrow of the other players on the minimap, riding along the bar.
	var shape := Transform2D(PI/2,Vector2(pos_x,y))*(Transform2D.IDENTITY.scaled(Vector2(0.72,1))*dart(marker_size/60.0))
	var tint := _arrow_color(app)
	draw_colored_polygon(shape,tint)
	shape.append(shape[0])
	draw_polyline(shape,tint.darkened(0.55),1.6,true)

func draw_offer(job: Shift.Job,box: Rect2,depth: int) -> void:
	var chosen: bool = work.asked==job.id
	var app_col := _store_color(job.app)
	var alpha := 1.0 if depth==0 else (0.94 if depth==1 else 0.88)
	var bg_alpha := CARD_ALPHA if depth==0 else (0.72 if depth==1 else 0.64)
	_card_shd.bg_color = Color(INK,0.18*alpha)
	draw_style_box(_card_shd,Rect2(box.position+Vector2(1.5,3.0),box.size))
	_card_bg.bg_color = Color(PAPER.r,PAPER.g,PAPER.b,bg_alpha)
	_card_bg.border_color = Color(TEAL,0.90) if chosen else Color(INK,0.22*alpha)
	_card_bg.set_border_width_all(2 if chosen else 1)
	draw_style_box(_card_bg,box)

	var px := box.position.x+14.0
	var right_x := box.end.x-14.0
	var inner_w := right_x-px
	var pay: String = lang.msg("money") % job.pay

	# Peeking queued offers: small rounded logo on the left + pay beside it.
	if depth>0:
		_draw_rounded_logo(Rect2(px,box.position.y+5.0,20.0,20.0),job.app,5.0,alpha)
		text(Vector2(px+28.0,box.position.y+3.0),pay,19,Color(INK,alpha))
		draw_number(job,right_x,box.position.y+6.0,Color(SLATE,alpha))
		return

	# Front card: rounded company logo on the left spanning the first two lines.
	var logo_s := 52.0
	_draw_rounded_logo(Rect2(px,box.position.y+14.0,logo_s,logo_s),job.app,10.0,alpha)
	var tx := px+logo_s+12.0
	var tw := right_x-tx
	# Line 1: bold pay value.
	text(Vector2(tx,box.position.y+10.0),pay,25,INK,tw)
	draw_number(job,right_x,box.position.y+16.0,SLATE)
	# Line 2: distance chip and where from. Line 3: where to, in a line of its own.
	var away: float = Vector2(tour.car.position.x,tour.car.position.z).distance_to(job.from.place)
	var chip_txt: String = lang.msg("metres") % (roundi(job.length/10)*10)
	var chip_w := width(chip_txt,15)+14.0
	var chip := Rect2(tx,box.position.y+46.0,chip_w,24.0)
	draw_style_box(_chip_bg,chip)
	text(Vector2(chip.position.x,chip.position.y+2.0),chip_txt,15,INK,chip.size.x,HORIZONTAL_ALIGNMENT_CENTER)
	var route_col := RED if away>DISTANT else SLATE
	text(Vector2(chip.end.x+8.0,chip.position.y+2.0),job.from.title,15,route_col,tw-chip_w-8.0)
	text(Vector2(tx,box.position.y+74.0),"→ %s" % job.to.title,15,route_col,tw)

	# Progress bar with rounded company logo marker (no white border).
	# An offer of the list does not run out.
	var part := 0.0 if job.total else clampf(job.patience/Market.PATIENCE,0.0,1.0)
	_draw_bolt_track(px,right_x,box.position.y+108.0,part,app_col,job.app)

	# Tall rounded Accept button in the company's color, respecting card padding (14px).
	var btn := Rect2(px,box.end.y-14.0-BTN_H,inner_w,BTN_H)
	var btn_col: Color = INK if chosen else _arrow_color(job.app)
	var btn_fg: Color = PAPER if (chosen or btn_col.get_luminance()<0.48) else INK
	_btn_bg.bg_color = btn_col
	draw_style_box(_btn_bg,btn)
	var btn_label: String = "…" if chosen else lang.msg("offer_btn_accept")
	var btn_y := btn.position.y+(btn.size.y-font.get_height(21))*0.5
	text(Vector2(btn.position.x,btn_y),btn_label,21,btn_fg,btn.size.x,HORIZONTAL_ALIGNMENT_CENTER)

func draw_sorry() -> void:
	var fade := clampf(sorry*4,0,1)
	draw_sign(Vector2(size.x/2,338),1.0,regret_app,lang.msg("zone_lost"),regret,23,"",Color.WHITE,fade)

func draw_task() -> void:
	var job := work.job
	var app_col: Color = RED if job.left<10 else _store_color(job.app)
	var box := task_card()
	_card_shd.bg_color = Color(INK,0.18)
	draw_style_box(_card_shd,Rect2(box.position+Vector2(1.5,3.0),box.size))
	_card_bg.bg_color = Color(PAPER.r,PAPER.g,PAPER.b,CARD_ALPHA)
	_card_bg.border_color = Color(RED,0.75) if job.left<10 else Color(INK,0.24)
	_card_bg.set_border_width_all(2 if job.left<10 else 1)
	draw_style_box(_card_bg,box)

	var px := box.position.x+14.0
	var right_x := box.end.x-14.0
	var logo_s := 42.0
	_draw_rounded_logo(Rect2(px,box.position.y+10.0,logo_s,logo_s),job.app,10.0,1.0)
	var tx := px+logo_s+12.0
	var tw := right_x-tx
	var words: String
	match job.state:
		State.COLLECT: words = lang.msg("job_fetch_"+job.app)
		State.DELIVER: words = lang.msg("job_take")
		_: words = lang.msg("job_wait")
	var clock := time_of(job)
	# Line 1: bold countdown.
	text(Vector2(tx,box.position.y+8.0),clock,19,RED if job.left<10 else INK,tw)
	draw_number(job,right_x,box.position.y+11.0,SLATE)
	# Line 2: pay chip + destination name.
	var pay: String = lang.msg("money") % job.pay
	var chip_w := width(pay,12)+12.0
	var chip := Rect2(tx,box.position.y+34.0,chip_w,19.0)
	draw_style_box(_chip_bg,chip)
	text(Vector2(chip.position.x,chip.position.y+1.5),pay,12,INK,chip.size.x,HORIZONTAL_ALIGNMENT_CENTER)
	text(Vector2(chip.end.x+7.0,chip.position.y+1.0),"%s %s" % [words,job.target().title],12,SLATE,tw-chip_w-7.0)

	# Progress track with rounded company logo marker (no white border).
	var late := job.left<0
	var whole: float = job.limit if job.aboard() else job.fetch
	var remaining_part := clampf(1+job.left/(whole*Shift.Job.LATE) if late else job.left/whole,0,1)
	var progress := clampf(1.0-remaining_part,0.0,1.0)
	_draw_bolt_track(px,right_x,box.end.y-17.0,progress,app_col,job.app)

# Which one of the list it is, against the right edge of its card.
func draw_number(job: Shift.Job,right_x: float,y: float,color: Color) -> void:
	if not job.total:
		return
	var words: String = lang.msg("job_number") % [job.number,job.total]
	var wide := width(words,14)
	text(Vector2(right_x-wide,y),words,14,color)

func time_of(job: Shift.Job) -> String:
	if job.left>=0:
		var seconds := ceili(job.left)
		return "%d:%02d" % [seconds/60,seconds%60]
	return lang.msg("job_late") % absi(job.extra()) if job.aboard() else "0:00"

# The outline of the arrow of direction, seen from straight above. The minimap marks the
# other players with the same one.
static func dart(scale_f := 1.0) -> PackedVector2Array:
	# Sleek rounded GPS navigation dart matching the 3D reference silhouette.
	var corners := [
		Vector2(0.0,-38.0),
		Vector2(30.0,28.0),
		Vector2(0.0,10.0),
		Vector2(-30.0,28.0),
	]
	var cuts := [0.16,0.18,0.22,0.18]
	var steps := 2
	var pts := PackedVector2Array()
	for i in 4:
		var prev: Vector2 = corners[(i+3)%4]
		var curr: Vector2 = corners[i]
		var next: Vector2 = corners[(i+1)%4]
		var cut: float = cuts[i]
		var p0 := curr.lerp(prev,cut)
		var p2 := curr.lerp(next,cut)
		for s in steps+1:
			var t := float(s)/float(steps)
			var inv := 1.0-t
			pts.append((p0*(inv*inv)+curr*(2.0*inv*t)+p2*(t*t))*scale_f)
	return pts

# The same, turned to the stop and leaning back over the street.
func _arrow_points(middle: Vector2,scale_f := 1.0,offset := Vector2.ZERO) -> PackedVector2Array:
	var pts := dart(scale_f)
	for i in pts.size():
		pts[i] = middle+offset+pts[i].rotated(turn)*Vector2(1.0,0.72)
	return pts

func _arrow_color(app: String) -> Color:
	match app:
		"69": return Color("ffdf00")
		"ifome": return Color("e8141f")
		_: return Color("1a36b8")

func draw_arrow() -> void:
	# Translucent light rounded pill with bold dark text right above the 3D arrow.
	var words: String = lang.msg("job_stop") if work.close else lang.msg("metres") % (roundi(work.remaining()/10)*10)
	var fsize := 21
	var wide := width(words,fsize)
	var box := Rect2(Vector2(size.x/2.0-wide/2.0-12.0,32.0),Vector2(wide+24.0,32.0))
	_dist_bg.bg_color = GOLD if work.close else Color(PAPER.r,PAPER.g,PAPER.b,0.80)
	draw_style_box(_dist_bg,box)
	var txt_y := box.position.y+(box.size.y-font.get_height(fsize))*0.5+font.get_ascent(fsize)
	draw_string(font,Vector2(box.position.x,txt_y).round(),words,HORIZONTAL_ALIGNMENT_CENTER,box.size.x,fsize,INK)
	var middle := Vector2(size.x/2.0,104.0)
	var base: Color = Shift.TINT[work.job.app]
	var depth := Vector2(0.0,10.0)
	var top := _arrow_points(middle,1.0,Vector2.ZERO)
	var bot := _arrow_points(middle,1.0,depth)
	var n := top.size()
	# Soft drop shadow under the floating 3D arrow.
	draw_colored_polygon(_arrow_points(middle,1.02,Vector2(0.0,14.0)),Color(0.0,0.0,0.0,0.28))
	# Extruded 3D side wall linking bottom and top contours.
	var side_dark := base.darkened(0.42)
	var side_mid := base.darkened(0.24)
	for i in n:
		var j := (i+1)%n
		# Seen edge on, a side has no area: nothing to draw, and no polygon to make of it.
		if absf((top[j]-top[i]).cross(depth))<1.0:
			continue
		var edge_dir := (top[j]-top[i]).normalized()
		var facing := clampf(edge_dir.x*0.5+0.5,0.0,1.0)
		var wall := side_dark.lerp(side_mid,facing)
		draw_colored_polygon(PackedVector2Array([top[i],top[j],bot[j],bot[i]]),wall)
	# Bright top face.
	draw_colored_polygon(top,base)
	# Crisp 3D inner lip / bevel highlight matching the reference render.
	var inner := _arrow_points(middle,0.82,Vector2(0.0,-0.5))
	var inner_loop := inner.duplicate()
	inner_loop.append(inner[0])
	draw_polyline(inner_loop,base.lightened(0.38),2.2,true)
	var top_loop := top.duplicate()
	top_loop.append(top[0])
	draw_polyline(top_loop,base.darkened(0.50),1.4,true)

# What the sign says: the small tag and the words under it.
func sign_words() -> Array:
	var job := work.job
	var start := job.state in [State.COLLECT,State.LOADING]
	var line := "job_wait" if job.state in [State.LOADING,State.UNLOADING] else ("zone_get_" if start else "zone_drop_")+job.app
	return [lang.msg("zone_start" if start else "zone_end"),lang.msg(line)]

# Where the sign is on the screen, or nothing while the stop is far or out of sight.
func sign_place() -> Rect2:
	if not work or not work.mark.visible or not work.job or not work.job.active() or tour.aerial:
		return Rect2()
	var cam := get_viewport().get_camera_3d()
	var stop := work.job.target()
	var at := Vector3(stop.place.x,stop.high+2.6,stop.place.y)
	var away := Vector2(tour.car.position.x,tour.car.position.z).distance_to(stop.place)
	if away>SEEN or cam.is_position_behind(at):
		return Rect2()
	var foot := cam.unproject_position(at)
	if foot.x<0 or foot.x>size.x:
		return Rect2()
	# Clear of the arrow at the top and of the speed at the bottom.
	foot.y = clampf(foot.y,290.0,size.y-220.0)
	var scale_f := lerpf(1.0,SMALL,clampf((away-15.0)/(SEEN-15.0),0.0,1.0))
	var words := sign_words()
	var wide := maxf(width(words[1],23),width(words[0],15))+32.0
	return Rect2(foot-Vector2(wide/2,128)*scale_f,Vector2(wide,128)*scale_f)

func draw_stop_sign() -> void:
	var box := sign_place()
	if not box.has_area():
		return
	var words := sign_words()
	draw_sign(Vector2(box.get_center().x,box.end.y),box.size.y/128.0,work.job.app,words[0],words[1],23)

# A rounded hexagon like those of the buttons, in the color of the company, the tag under
# it and the words on black, with a second line when there is one. The foot is the
# middle of the bottom of the tag and words, when there is only one line.
func draw_sign(foot: Vector2,scale_f: float,app: String,tag: String,words: String,pixels: int,
		extra := "",extra_color := Color.WHITE,fade := 1.0) -> void:
	var tint := Color(Shift.TINT[app],fade)
	var ink := Color(INK,fade)
	var on_tint := ink if tint.get_luminance()>0.48 else Color(1,1,1,fade)
	var tall := pixels+13.0+(24.0 if extra else 0.0)
	var wide := maxf(maxf(width(words,pixels),width(tag,15)),width(extra,16))+32.0
	draw_set_transform(foot.round(),0.0,Vector2.ONE*scale_f)
	var middle := Vector2(0,-98)
	var outer := Pedal.hex_points(middle,31.0)
	draw_colored_polygon(outer,tint)
	outer.append(outer[0])
	draw_polyline(outer,ink,4.0,true)
	var inner := Pedal.hex_points(middle,18.0)
	# Its lower half is solid: from the point at the right, round the bottom, to the left.
	var low := PackedVector2Array()
	for p in inner:
		if p.y>=middle.y:
			low.append(p)
	draw_colored_polygon(low,ink)
	inner.append(inner[0])
	draw_polyline(inner,ink,3.5,true)
	var tag_w := width(tag,15)+28.0
	draw_rect(Rect2(-tag_w/2,-64,tag_w,28),tint)
	text(Vector2(-tag_w/2,-61),tag,15,on_tint,tag_w,HORIZONTAL_ALIGNMENT_CENTER)
	draw_rect(Rect2(-wide/2,-36,wide,tall),Color(Color("0b0d11"),fade))
	text(Vector2(-wide/2,-34),words,pixels,Color(1,1,1,fade),wide,HORIZONTAL_ALIGNMENT_CENTER)
	if extra:
		text(Vector2(-wide/2,-36+pixels+10.0),extra,16,Color(extra_color,fade),wide,HORIZONTAL_ALIGNMENT_CENTER)
	draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE)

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
	var words: String = "+"+lang.msg("money") % (last.pay+last.bonus)
	var bonus_txt := ""
	if last.bonus!=0:
		bonus_txt = lang.msg("job_quick" if last.bonus>0 else "job_was_late") % absi(last.bonus)
	draw_sign(Vector2(size.x/2,330-14*(1-fade)),1.0,last.app,lang.msg("zone_done"),words,34,
		bonus_txt,TEAL if last.bonus>=0 else Color("ff8a80"),fade)
