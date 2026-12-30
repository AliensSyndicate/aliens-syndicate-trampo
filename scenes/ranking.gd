extends "sheet.gd"
# Match leaderboard in the top right corner: bold outlined "Classificação" title,
# then uniform-width borderless frosted rows with a pointy-top rounded hexagon for
# the rank number, a circular seat avatar nestled inside the left pill cap, the
# player name, and the right-aligned R$ purse. The local player's hexagon and pill
# are highlighted in bright mint-teal; overtakes animate smoothly.
const WIDE := 224.0
const HEAD := 25.0
const LINE := 24.5
const PILL_H := 21.5
const HEX_R := 11.8
const HEX_GAP := 2.0
const NAME_GAP := 7.0
const PAD_R := 9.0
const TITLE_SIZE := 17
const RANK_SIZE := 13
const LETTERS := 13
const VACANT := 255
# Seconds between two looks, that new money shines, and speed of rank swaps.
const LOOK := 0.2
const SHINE := 1.2
const SWAP_SPEED := 11.0
const SELF_BG := Color(0.45, 0.96, 0.82, 0.90)
const OTHER_BG := Color(0.95, 0.965, 0.985, 0.86)
const DIM_BG := Color(0.95, 0.965, 0.985, 0.42)
var net: Node
var work: Node
# Right end and top of the list (including the title header).
var corner := Vector2.ZERO
var rows := []
var wait := 0.0
var shine := 0.0
var slot_y := {}
var flash := {}
var moving_up := {}
var _pill := StyleBoxFlat.new()

func setup(language: RefCounted,tour: Node3D) -> void:
	prepare(language)
	net = tour.table
	work = tour.work
	_pill.set_corner_radius_all(int(ceilf(PILL_H*0.5)))
	_pill.set_border_width_all(0)
	_pill.anti_aliasing = true
	rows = look()
	_sync_slots(rows,true)

func place(at: Vector2) -> void:
	corner = at
	queue_redraw()

func height_of(count: int) -> float:
	return HEAD+LINE*count

func box() -> Rect2:
	return Rect2(corner-Vector2(WIDE,0),Vector2(WIDE,height_of(rows.size())))

func most() -> int:
	return CREW.size() if net else 1

# Best first by actual purse (respecting server order on ties).
func look() -> Array:
	if not net:
		return [[0,work.earned,true,true]]
	var seats: Array = net.desk.order.duplicate()
	if seats.is_empty():
		seats = range(net.roster.size()).filter(func(i): return net.roster[i][0]!=VACANT)
	var indexed := []
	for k in seats.size():
		var seat: int = seats[k]
		indexed.append([seat,net.desk.purses[seat],k])
	indexed.sort_custom(func(a: Array,b: Array) -> bool:
		if a[1]!=b[1]:
			return a[1]>b[1]
		return a[2]<b[2])
	return indexed.map(func(item: Array) -> Array:
		var i: int = item[0]
		return [i,item[1],i==net.seat,i<net.roster.size() and net.roster[i][1]&1==1])

func _sync_slots(list: Array,snap := false) -> void:
	var keep := {}
	for i in list.size():
		var seat: int = list[i][0]
		keep[seat] = true
		if snap or not slot_y.has(seat):
			slot_y[seat] = float(i)
			moving_up[seat] = false
		else:
			var prev: float = slot_y[seat]
			if float(i)<prev-0.5:
				moving_up[seat] = true
				flash[seat] = 1.0
			elif float(i)>prev+0.5:
				moving_up[seat] = false
	for seat in slot_y.keys():
		if not keep.has(seat):
			slot_y.erase(seat)
			flash.erase(seat)
			moving_up.erase(seat)

func _process(dt: float) -> void:
	var dirty := false
	if shine>0:
		shine = maxf(0,shine-dt)
		dirty = true
	var blend := 1.0-exp(-SWAP_SPEED*dt)
	for i in rows.size():
		var seat: int = rows[i][0]
		var target := float(i)
		var cur: float = slot_y.get(seat,target)
		if absf(cur-target)>0.004:
			slot_y[seat] = lerpf(cur,target,blend)
			dirty = true
		else:
			if cur!=target:
				slot_y[seat] = target
				dirty = true
			moving_up[seat] = false
		var f: float = flash.get(seat,0.0)
		if f>0.0:
			flash[seat] = maxf(0.0,f-dt*1.8)
			dirty = true
	wait -= dt
	if wait<=0:
		wait = LOOK
		var now := look()
		if now!=rows:
			var match_reset: bool = rows.size()<=1 and now.size()>1
			if mine(now)>mine(rows):
				shine = SHINE
			rows = now
			_sync_slots(rows,match_reset)
			dirty = true
	if dirty:
		queue_redraw()

func name_of(seat: int) -> String:
	var name: String = net.who(seat) if net and net.has_method("who") else ""
	return name if name else lang.msg("result_player") % (seat+1)

static func mine(list: Array) -> int:
	for row: Array in list:
		if row[2]:
			return row[1]
	return 0

static func _group_int(amount: int) -> String:
	var neg := amount<0
	var digits := str(absi(amount))
	var out := ""
	var n := digits.length()
	for i in n:
		if i>0 and (n-i)%3==0:
			out += "."
		out += digits[i]
	return ("-"+out) if neg else out

static func _hex_points(center: Vector2,r: float,cut := 0.24) -> PackedVector2Array:
	var corners := PackedVector2Array()
	for i in 6:
		var a := -PI*0.5+i*(TAU/6.0)
		corners.append(center+Vector2(cos(a),sin(a))*r)
	var pts := PackedVector2Array()
	var steps := 4
	for i in 6:
		var prev := corners[(i+5)%6]
		var curr := corners[i]
		var next := corners[(i+1)%6]
		var p0 := curr.lerp(prev,cut)
		var p2 := curr.lerp(next,cut)
		for s in steps+1:
			var t := float(s)/float(steps)
			var inv := 1.0-t
			pts.append(p0*(inv*inv)+curr*(2.0*inv*t)+p2*(t*t))
	return pts

func _draw() -> void:
	draw_set_transform(corner,0.0,Vector2.ONE)
	var title: String = lang.msg("ranking_title")
	var title_y := font.get_ascent(TITLE_SIZE)-1.0
	var title_at := Vector2(-WIDE+1.0,title_y).round()
	draw_string_outline(font,title_at,title,HORIZONTAL_ALIGNMENT_LEFT,-1,TITLE_SIZE,4,INK)
	draw_string(font,title_at,title,HORIZONTAL_ALIGNMENT_LEFT,-1,TITLE_SIZE,Color.WHITE)

	var hex_w := HEX_R*sqrt(3.0)
	var pill_x := -WIDE+hex_w+HEX_GAP
	var pill_w := WIDE-(hex_w+HEX_GAP)
	var money_fmt: String = lang.msg("money")

	var order := range(rows.size())
	order.sort_custom(func(a: int,b: int) -> bool:
		var up_a: bool = moving_up.get(rows[a][0],false)
		var up_b: bool = moving_up.get(rows[b][0],false)
		if up_a!=up_b:
			return not up_a
		return a<b)

	for idx: int in order:
		var row: Array = rows[idx]
		var seat: int = row[0]
		var me: bool = row[2]
		var here: bool = row[3]
		var pos_y: float = slot_y.get(seat,float(idx))
		var boost: float = flash.get(seat,0.0)
		var slide_x := -6.0*sin(boost*PI) if moving_up.get(seat,false) and boost>0 else 0.0
		var mid_y := HEAD+LINE*pos_y+LINE*0.5
		var pulse := 0.0
		if me and shine>0:
			pulse = maxf(pulse,0.75*shine/SHINE)
		if boost>0:
			pulse = maxf(pulse,0.65*boost)
		var bg: Color = SELF_BG if me else (OTHER_BG if here else DIM_BG)
		if pulse>0:
			bg = bg.lerp(Color(TEAL.r,TEAL.g,TEAL.b,0.95),pulse*0.55)
		var text_col: Color = INK if (me or here) else Color(INK,0.48)

		# Left pointy-top rounded hexagon holding the rank number (no border).
		var hex_center := Vector2(-WIDE+hex_w*0.5+slide_x,mid_y)
		var hex_poly := _hex_points(hex_center,HEX_R)
		draw_colored_polygon(hex_poly,bg)
		hex_poly.append(hex_poly[0])
		draw_polyline(hex_poly,bg,1.0,true)
		var rank_str := str(idx+1)
		var rank_y := mid_y-font.get_height(RANK_SIZE)*0.5+font.get_ascent(RANK_SIZE)
		draw_string(font,Vector2(hex_center.x-hex_w*0.5,rank_y).round(),rank_str,HORIZONTAL_ALIGNMENT_CENTER,hex_w,RANK_SIZE,text_col)

		# Uniform-width borderless capsule strip right beside the hexagon.
		var strip := Rect2(pill_x+slide_x,mid_y-PILL_H*0.5,pill_w,PILL_H)
		_pill.bg_color = bg
		draw_style_box(_pill,strip)

		# Circular seat avatar nestled inside the left semicircular end of the pill.
		var avatar_c := Vector2(strip.position.x+PILL_H*0.5,mid_y)
		var avatar_r := PILL_H*0.5-1.0
		var seat_col: Color = CREW[seat%CREW.size()]
		if not here:
			seat_col.a = 0.48
		draw_circle(avatar_c,avatar_r,seat_col,true,-1,true)
		var seat_num := str(seat+1)
		var seat_fs := 9 if seat_num.length()>1 else 10
		var seat_y := mid_y-font.get_height(seat_fs)*0.5+font.get_ascent(seat_fs)
		draw_string(font,Vector2(avatar_c.x-avatar_r,seat_y).round(),seat_num,HORIZONTAL_ALIGNMENT_CENTER,avatar_r*2.0,seat_fs,text_col)

		# Name left-aligned after the avatar; R$ amount right-aligned inside the pill.
		var money: String = money_fmt.replace("%d",_group_int(row[1]))
		var val_w := width(money,LETTERS)
		var name_x := strip.position.x+PILL_H+NAME_GAP
		var label: String = lang.msg("result_you") if me else name_of(seat)
		var fitted := fit(label,LETTERS,strip.end.x-PAD_R-val_w-8.0-name_x)
		var y := mid_y-font.get_height(LETTERS)*0.5+font.get_ascent(LETTERS)
		draw_string(font,Vector2(name_x,y).round(),fitted,HORIZONTAL_ALIGNMENT_LEFT,-1,LETTERS,text_col)
		draw_string(font,Vector2(strip.end.x-PAD_R-val_w,y).round(),money,HORIZONTAL_ALIGNMENT_LEFT,-1,LETTERS,text_col)
	draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE)
