extends "sheet.gd"
# The name of the street or square where the car is, under the small map. It only
# changes when the car really is somewhere else, not at every corner it goes past.
const Plan = preload("../world/city_plan.gd")
const LETTERS := 20
const CELL := 48.0
# Seconds between two looks, that a new name has to last, and of each half of the fade.
const LOOK := 0.2
const SURE := 0.55
const FADE := 0.16
# Farther than this from every street the last name stays.
const FAR := 30.0
var tour: Node3D
# Pieces of street by square: [from, to, half of the width, name, level].
var pieces := {}
# Middle and top of the words, and the room there is for them.
var spot := Vector2.ZERO
var from := 20.0
var wait := 0.0
var shown := ""
var coming := ""
var lasted := 0.0

const TILT := 0.065
var _strip := StyleBoxFlat.new()

func setup(language: RefCounted,scene: Node3D) -> void:
	prepare(language)
	tour = scene
	_strip.bg_color = Color(PAPER.r,PAPER.g,PAPER.b,0.78)
	_strip.border_color = Color(INK,0.16)
	_strip.set_border_width_all(1)
	_strip.set_corner_radius_all(5)
	_strip.anti_aliasing = true
	for e: Dictionary in tour.network.edges:
		var path: PackedVector3Array = e.path
		var a := path[0]
		for i in range(1,path.size()):
			if a.distance_to(path[i])<CELL/4 and i<path.size()-1:
				continue
			pieces.get_or_add(cell((a+path[i])/2),[]).append([a,path[i],e.width/2.0,Plan.said(e.name),e.level])
			a = path[i]
	tour.restarted.connect(func(): shown = "")

static func cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x/CELL),floori(p.z/CELL))

func place(middle: Vector2,rim: float) -> void:
	spot = middle
	from = rim
	queue_redraw()

func name_at(p: Vector3,nose: Vector2) -> String:
	var best := FAR
	var title := ""
	var level := 0
	var home := cell(p)
	for x in range(-1,2):
		for y in range(-1,2):
			for s: Array in pieces.get(home+Vector2i(x,y),[]):
				var on := Geometry3D.get_closest_point_to_segment(p,s[0],s[1])
				var way := Vector2(s[1].x-s[0].x,s[1].z-s[0].z).normalized()
				# Above and below there may be other streets, and at a corner it is the one
				# that the car follows.
				var price: float = Vector2(on.x-p.x,on.z-p.z).length()-s[2]+absf(on.y-p.y)*4+(1-absf(way.dot(nose)))*8
				if price<best:
					best = price
					title = s[3]
					level = s[4]
	# A square is where it is on the ground, not in the tunnel under it.
	if level==0:
		for place_of: Array in Plan.PLACES:
			if place_of[1]=="park" and absf(p.x-place_of[2])<place_of[4]/2.0 and absf(p.z-place_of[3])<place_of[5]/2.0:
				return place_of[0]
	return title

func _process(dt: float) -> void:
	visible = not tour.aerial
	wait -= dt
	if wait<=0:
		wait = LOOK
		var nose: Vector3 = -tour.car.global_basis.z
		var now := name_at(tour.car.position,Vector2(nose.x,nose.z).normalized())
		if now!="" and now!=coming:
			coming = now
			lasted = 0
	lasted += dt
	if coming==shown:
		modulate.a = move_toward(modulate.a,1,dt/FADE)
	elif shown=="":
		show_name(coming)
	elif lasted>SURE:
		modulate.a = move_toward(modulate.a,0,dt/FADE)
		if modulate.a==0:
			show_name(coming)

func show_name(title: String) -> void:
	shown = title
	modulate.a = 0
	queue_redraw()

func box() -> Rect2:
	var wide := width(shown,LETTERS)
	return Rect2(maxf(from,spot.x-wide/2),spot.y,wide,font.get_height(LETTERS))

func _draw() -> void:
	var r := box()
	var strip := Rect2(r.position-Vector2(8,1),r.size+Vector2(16,2))
	var pivot := Vector2(strip.position.x,strip.get_center().y)
	draw_set_transform(pivot,TILT,Vector2.ONE)
	draw_style_box(_strip,Rect2(strip.position-pivot,strip.size))
	var at := (r.position-pivot+Vector2(0,font.get_ascent(LETTERS))).round()
	draw_string(font,at,shown,HORIZONTAL_ALIGNMENT_LEFT,-1,LETTERS,INK)
	draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE)
