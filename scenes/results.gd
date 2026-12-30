extends "sheet.gd"
# How the match ended: who won and what everybody made. It shows until the next one.
const Wire = preload("../net/wire.gd")
const Vehicle = preload("../world/vehicle.gd")
const WIDE := 640.0
const LINE := 40.0
const HEAD := 104.0
var net: Node

func setup(language: RefCounted,client: Node) -> void:
	prepare(language)
	net = client
	hide()

func _process(_dt: float) -> void:
	var over: bool = net.phase==net.Phase.OVER and not net.desk.order.is_empty()
	if over!=visible:
		visible = over
	if over:
		queue_redraw()

# Best first: [place, seat, money, jobs].
func rows() -> Array:
	var list := []
	for seat: int in net.desk.order:
		list.append([list.size()+1,seat,net.desk.purses[seat],net.desk.done[seat]])
	return list

func title() -> String:
	var place: int = net.desk.order.find(net.seat)+1
	if place==1:
		return lang.msg("result_won")
	return lang.msg("result_place") % place if place>0 else lang.msg("net_over")

func _draw() -> void:
	var list := rows()
	var tall := HEAD+LINE*list.size()+14
	var box := Rect2(((size-Vector2(WIDE,tall))/2).round(),Vector2(WIDE,tall))
	draw_rect(Rect2(Vector2.ZERO,size),Color(INK,0.55))
	draw_rect(box,Color(INK,0.96))
	draw_rect(Rect2(box.position,Vector2(WIDE,6)),GOLD)
	text(box.position+Vector2(0,14),title(),42,GOLD,WIDE,HORIZONTAL_ALIGNMENT_CENTER)
	text(box.position+Vector2(0,68),lang.msg("result_rule"),18,PALE,WIDE,HORIZONTAL_ALIGNMENT_CENTER)
	for row: Array in list:
		var at := box.position+Vector2(24,HEAD+LINE*(row[0]-1))
		var mine: bool = row[1]==net.seat
		if mine:
			draw_rect(Rect2(box.position.x+10,at.y,WIDE-20,LINE-3),GOLD)
		var color := INK if mine else Color.WHITE
		text(at+Vector2(0,3),"%d" % row[0],24,color,34,HORIZONTAL_ALIGNMENT_RIGHT)
		var kind: int = net.roster[row[1]][0]
		var who: String = lang.msg("result_you") if mine else net.who(row[1])
		if who=="":
			who = lang.msg("result_player") % (row[1]+1)
		if kind<Vehicle.NAMES.size():
			who += " · "+lang.msg("vehicle_"+Vehicle.NAMES[kind])
		text(at+Vector2(54,3),who,24,color,300)
		text(at+Vector2(340,6),lang.msg("result_jobs") % row[3],19,color if mine else PALE,120,HORIZONTAL_ALIGNMENT_RIGHT)
		text(at+Vector2(460,3),lang.msg("money") % row[2],24,color if mine else GOLD,WIDE-508,HORIZONTAL_ALIGNMENT_RIGHT)
