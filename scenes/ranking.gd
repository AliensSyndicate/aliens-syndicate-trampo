extends "sheet.gd"
# Who is ahead, in the top right corner: styled after the rounded, semi-transparent
# white strips in the reference HUD, tilted at the top-right corner angle of attack.
# Each row wraps tightly around its name and value with a fixed gap, follows real
# standings (never pinned to the top), and animates smoothly on overtakes.
const WIDE := 236.0
const LINE := 21.0
const LETTERS := 15
const VALUE_GAP := 12.0
const PAD_X := 9.0
const VACANT := 255
const TILT := -0.065
# Seconds between two looks, that new money shines, and speed of rank swaps.
const LOOK := 0.2
const SHINE := 1.2
const SWAP_SPEED := 11.0
const SELF_TEXT := Color("077a5d")
const SELF_BG := Color(0.84, 0.98, 0.93, 0.84)
const OTHER_BG := Color(0.973, 0.980, 0.988, 0.78)
const DIM_BG := Color(0.973, 0.980, 0.988, 0.42)
const ROW_EDGE := Color(0.063, 0.075, 0.098, 0.16)
const SELF_EDGE := Color(0.11, 0.91, 0.71, 0.72)
var net: Node
var work: Node
# Right end and top of the list.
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
	net = tour.net
	work = tour.work
	_pill.set_corner_radius_all(5)
	_pill.set_border_width_all(1)
	_pill.anti_aliasing = true
	rows = look()
	_sync_slots(rows,true)

func place(at: Vector2) -> void:
	corner = at
	queue_redraw()

func box() -> Rect2:
	return Rect2(corner-Vector2(WIDE,0),Vector2(WIDE,LINE*rows.size()))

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

static func mine(list: Array) -> int:
	for row: Array in list:
		if row[2]:
			return row[1]
	return 0

func _draw() -> void:
	draw_set_transform(corner,TILT,Vector2.ONE)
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
		var money: String = lang.msg("money") % row[1]
		var val_w := width(money,LETTERS)
		var label: String = lang.msg("result_you") if me else lang.msg("result_player") % (seat+1)
		var fitted := fit(label,LETTERS,WIDE-val_w-VALUE_GAP-PAD_X*2.0)
		var name_w := width(fitted,LETTERS)
		var slide_x := -8.0*sin(boost*PI) if moving_up.get(seat,false) and boost>0 else 0.0
		var content_w := name_w+VALUE_GAP+val_w
		var strip_w := content_w+PAD_X*2.0
		var strip_y := LINE*pos_y+1.0
		var strip := Rect2(-strip_w+slide_x,strip_y,strip_w,LINE-3.0)
		var pulse := 0.0
		if me and shine>0:
			pulse = maxf(pulse,0.75*shine/SHINE)
		if boost>0:
			pulse = maxf(pulse,0.65*boost)
		var bg: Color = SELF_BG if me else (OTHER_BG if here else DIM_BG)
		var edge: Color = SELF_EDGE if me else ROW_EDGE
		if pulse>0:
			bg = bg.lerp(Color(TEAL.r,TEAL.g,TEAL.b,0.92),pulse*0.65)
		_pill.bg_color = bg
		_pill.border_color = edge
		draw_style_box(_pill,strip)
		var text_col: Color = SELF_TEXT if me else (INK if here else Color(INK,0.48))
		var y := strip.position.y+(strip.size.y-font.get_height(LETTERS))/2.0+font.get_ascent(LETTERS)
		var val_pos := Vector2(strip.end.x-PAD_X-val_w,y).round()
		var name_pos := Vector2(strip.position.x+PAD_X,y).round()
		draw_string(font,name_pos,fitted,HORIZONTAL_ALIGNMENT_LEFT,-1,LETTERS,text_col)
		draw_string(font,val_pos,money,HORIZONTAL_ALIGNMENT_LEFT,-1,LETTERS,text_col)
	draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE)
