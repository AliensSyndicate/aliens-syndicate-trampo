extends Control
# The four vehicles side by side, before the match. What each one carries comes first
# and large; how it drives is shown against the best of the four.
const Vehicle = preload("../world/vehicle.gd")
const GOLD := Color("ffcc36")
const NIGHT := Color("111529")
const CARD := Color("232846")
const SKILLS := ["speed","pull","turn","brake"]
var lang: RefCounted
var cards := {}
var safe := Rect2()

class Card:
	extends Button
	var data: Vehicle
	var on := false
	var words := {}
	var marks := PackedFloat32Array()

	func _draw() -> void:
		var font := get_theme_default_font()
		draw_rect(Rect2(Vector2.ZERO,size),CARD)
		draw_rect(Rect2(Vector2.ZERO,size),GOLD if on else Color("3a4068"),false,5 if on else 2)
		draw_string(font,Vector2(16,40),words.name,HORIZONTAL_ALIGNMENT_LEFT,size.x-32,28,GOLD if on else Color.WHITE)
		side(Vector2(size.x/2,size.y*0.37),minf((size.x-36)/5.4,size.y*0.09))
		var y := size.y*0.52
		var half := size.x/2
		for i in 2:
			var x := half*i
			draw_string(font,Vector2(x,y),str(data.seats if i==0 else data.room),HORIZONTAL_ALIGNMENT_CENTER,half,46,Color.WHITE)
			draw_string(font,Vector2(x+4,y+24),words.seats if i==0 else words.room,HORIZONTAL_ALIGNMENT_CENTER,half-8,17,Color("c5cbe6"))
		var step := (size.y-y-44)/marks.size()
		for i in marks.size():
			var top := y+48+step*i
			draw_string(font,Vector2(16,top+10),words[SKILLS[i]],HORIZONTAL_ALIGNMENT_LEFT,size.x-32,16,Color("c5cbe6"))
			draw_rect(Rect2(16,top+16,size.x-32,8),Color("3a4068"))
			draw_rect(Rect2(16,top+16,(size.x-32)*marks[i],8),GOLD)

	# Seen from the side, with the very numbers it is built from.
	func side(at: Vector2,scale_to: float) -> void:
		var box := func(from: float,to: float,low: float,high: float,paint: Color):
			draw_rect(Rect2(at+Vector2(from,-high)*scale_to,Vector2(to-from,high-low)*scale_to),paint)
		var tail := data.size.z/2
		var high := data.size.y
		box.call(-tail,tail,0.3,1.03,data.paint)
		box.call(data.cabin.x,data.cabin.y,1.03,high,data.paint)
		box.call(data.cabin.x+0.12,data.closed-0.12,1.06,high-0.12,Color("17263b"))
		for z: float in [-data.axle,data.axle]:
			draw_circle(at+Vector2(z,-data.wheel)*scale_to,data.wheel*scale_to,Color("0c0f1c"))
			draw_circle(at+Vector2(z,-data.wheel)*scale_to,data.wheel*0.45*scale_to,Color("8a93b8"))

func setup(screen: Control) -> void:
	lang = screen.lang
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var all := Vehicle.NAMES.map(func(n): return Vehicle.open(n))
	# The one that turns in least room, for its speed, is the most agile.
	var skills := [func(v): return v.top_speed,func(v): return v.acceleration,func(v): return v.turn_slow+v.turn_fast,func(v): return v.braking]
	for v: Vehicle in all:
		var card := Card.new()
		card.data = v
		card.flat = true
		card.focus_mode = FOCUS_NONE
		card.words = {name=lang.msg("vehicle_"+v.id),seats=lang.msg("garage_seats"),room=lang.msg("garage_room")}
		for i in SKILLS.size():
			card.words[SKILLS[i]] = lang.msg("garage_"+SKILLS[i])
			var values := all.map(skills[i])
			# From the worst, which still has a good part of the bar, to the best.
			card.marks.append(remap(skills[i].call(v),values.min(),values.max(),0.45,1.0))
		card.pressed.connect(take.bind(v.id))
		add_child(card)
		cards[v.id] = card
	mark()
	resized.connect(layout)

func take(id: String) -> void:
	Vehicle.choose(id)
	mark()

func mark() -> void:
	var id: String = Vehicle.chosen().id
	for name: String in cards:
		cards[name].on = name==id
		cards[name].queue_redraw()

# `area`: what is free for the cards.
func layout() -> void:
	if safe.size==Vector2.ZERO:
		return
	var gap := 14.0
	var wide := minf((safe.size.x-gap*3)/4,300)
	var from := safe.position.x+(safe.size.x-wide*4-gap*3)/2
	for i in Vehicle.NAMES.size():
		var card: Card = cards[Vehicle.NAMES[i]]
		card.position = Vector2(from+i*(wide+gap),safe.position.y+96)
		card.size = Vector2(wide,safe.size.y-96-18)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),NIGHT)
