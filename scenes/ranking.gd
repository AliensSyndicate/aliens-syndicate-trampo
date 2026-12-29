extends "sheet.gd"
# Who is ahead, in the top right corner: place, face, name and money of everybody, best
# first, and nothing else. Until there are accounts, the face is the colour of the
# seat, the same that its arrow has on the small map, with the number of the player.
const WIDE := 236.0
const LINE := 23.0
const LETTERS := 18
const VACANT := 255
# Seconds between two looks, and that new money shines.
const LOOK := 0.2
const SHINE := 1.2
var net: Node
var work: Node
# Right end and top of the list.
var corner := Vector2.ZERO
var rows := []
var wait := 0.0
var shine := 0.0

func setup(language: RefCounted,tour: Node3D) -> void:
	prepare(language)
	net = tour.net
	work = tour.work
	rows = look()

func place(at: Vector2) -> void:
	corner = at
	queue_redraw()

func box() -> Rect2:
	return Rect2(corner-Vector2(WIDE,0),Vector2(WIDE,LINE*rows.size()))

# How many there can be in this match.
func most() -> int:
	return CREW.size() if net else 1

# Best first: [seat, money, whether it is this player, whether the phone is there].
func look() -> Array:
	if not net:
		return [[0,work.earned,true,true]]
	var seats: Array = net.desk.order
	if seats.is_empty():
		seats = range(net.roster.size()).filter(func(i): return net.roster[i][0]!=VACANT)
	return seats.map(func(i): return [i,net.desk.purses[i],i==net.seat,i<net.roster.size() and net.roster[i][1]&1==1])

func _process(dt: float) -> void:
	if shine>0:
		shine = maxf(0,shine-dt)
		queue_redraw()
	wait -= dt
	if wait>0:
		return
	wait = LOOK
	var now := look()
	if now==rows:
		return
	if mine(now)>mine(rows):
		shine = SHINE
	rows = now
	queue_redraw()

static func mine(list: Array) -> int:
	for row: Array in list:
		if row[2]:
			return row[1]
	return 0

func _draw() -> void:
	var from := box().position
	for i in rows.size():
		var row: Array = rows[i]
		var line := Rect2(from+Vector2(0,LINE*i),Vector2(WIDE,LINE-1))
		var me: bool = row[2]
		draw_rect(line,Color(GOLD,0.92) if me else Color(INK,0.62))
		if me and shine>0:
			draw_rect(line,Color(1,1,1,0.7*shine/SHINE))
		var color := INK if me else (Color.WHITE if row[3] else Color(PALE,0.6))
		var high := line.position.y+(LINE-1-font.get_height(LETTERS))/2
		text(Vector2(from.x+2,high),str(i+1),LETTERS,color,24,HORIZONTAL_ALIGNMENT_RIGHT)
		var face := line.position+Vector2(43,(LINE-1)/2)
		draw_circle(face,9.5,INK,true,-1,true)
		draw_circle(face,8,CREW[row[0]%CREW.size()],true,-1,true)
		text(face-Vector2(10,font.get_height(12)/2),str(row[0]+1),12,INK,20,HORIZONTAL_ALIGNMENT_CENTER)
		var money: String = lang.msg("money") % row[1]
		var wide := width(money,LETTERS)
		text(Vector2(from.x+58,high),lang.msg("result_you") if me else lang.msg("result_player") % (row[0]+1),LETTERS,color,WIDE-58-wide-14)
		text(Vector2(line.end.x-wide-8,high),money,LETTERS,color)
