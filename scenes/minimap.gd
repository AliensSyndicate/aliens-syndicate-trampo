extends Control
# Round map of the streets around the car, in the top left corner. Only streets,
# from the same table the city is built with, so it always is the map of the
# game. It turns with the view and the arrow stays where it is. It also shows where
# north is, the other players and where there is something to fetch or to deliver, on
# the rim while that is farther away. Never the traffic or who walks.
const SIDE := 196.0
# Metres from the centre to the rim, and how far below the centre the car stands
# (as a fraction of the radius) to show more of what comes.
const REACH := 150.0
const LOW := 0.22
# Side of the square with every street, one pixel per metre.
const SPAN := 2048
# On so small a map narrow streets need a little help to be seen.
const NARROWEST := 9.0
const BOLD := 1.3
const ROAD := Color(0.97,0.98,1.0,0.90)
const BACK := Color(0.08,0.10,0.14,0.60)
const INK := Color("101319")
const RIM := Color("f8fafc")
const RIM_SHADOW := Color(0.06,0.07,0.10,0.28)
const RIM_ACCENT := Color("1ce8b5")
const TILT := 0.065
const Sheet = preload("sheet.gd")
const State = preload("../work/job.gd").State
const Market = preload("../work/market.gd")
const Jobs = preload("jobs.gd")
# How far from the middle something still is inside, and where the N goes.
const INSIDE := 0.43
const NORTH := 0.46
# Size of the arrows of the cars, against the one of direction.
const ARROW := 0.56
var tour: Node3D
# One street each: from, to and width, in metres.
var strips: Array = []
var here := Vector2.ZERO
var ahead := Vector2(0,-1)
var arrow := Control.new()
# Where to fetch, a circle, and where to deliver, a diamond.
var goal := Control.new()
var drop := Control.new()
var north := Control.new()
var border := Control.new()
# What waits at the offers, and the others by seat.
var waiting: Array[Control] = []
var others := {}
var paint := ShaderMaterial.new()

func setup(scene: Node3D) -> void:
	tour = scene
	size = Vector2(SIDE,SIDE)
	mouse_filter = MOUSE_FILTER_IGNORE
	var map: Dictionary = tour.network.tables()
	for e: Array in map.EDGES:
		var a: Array = map.NODES[e[0]]
		var b: Array = map.NODES[e[1]]
		strips.append([Vector2(a[0],a[1]),Vector2(b[0],b[1]),maxf(e[3],NARROWEST)*BOLD])
	# Drawn once, all of one colour, so that crossings do not show through.
	var sheet := SubViewport.new()
	sheet.size = Vector2i(SPAN,SPAN)
	sheet.disable_3d = true
	sheet.render_target_update_mode = SubViewport.UPDATE_ONCE
	var pen := Node2D.new()
	pen.position = Vector2(SPAN,SPAN)/2
	pen.draw.connect(sketch.bind(pen))
	sheet.add_child(pen)
	add_child(sheet)
	paint.shader = preload("minimap.gdshader")
	for part: Array in [["streets",sheet.get_texture()],["span",float(SPAN)],["reach",REACH],["low",LOW],["tilt",TILT],["road",ROAD],["back",BACK]]:
		paint.set_shader_parameter(part[0],part[1])
	material = paint
	# Rounded semi-transparent hexagon frame matching the driving buttons.
	mark(border,func():
		var mid := Vector2(SIDE,SIDE)*0.5
		var outer_r := SIDE*0.5-3.0
		var shd := hex_points(mid+Vector2(1.5,2.5),outer_r+1.0)
		shd.append(shd[0])
		border.draw_polyline(shd,RIM_SHADOW,4.5,true)
		var outer := hex_points(mid,outer_r)
		outer.append(outer[0])
		border.draw_polyline(outer,Color(RIM,0.88),4.5,true)
		border.draw_polyline(outer,Color(INK,0.88),2.4,true)
		var inner := hex_points(mid,outer_r-6.0)
		inner.append(inner[0])
		border.draw_polyline(inner,Color(RIM_ACCENT,0.42),1.5,true))
	border.size = Vector2(SIDE,SIDE)
	border.pivot_offset = border.size*0.5
	border.rotation = TILT
	border.visible = true
	mark(north,func():
		var font: Font = ThemeDB.fallback_font
		north.draw_circle(Vector2.ZERO,12,INK,true,-1,true)
		north.draw_circle(Vector2.ZERO,10,RIM,false,2.0,true)
		north.draw_string(font,Vector2(-10,6),"N",HORIZONTAL_ALIGNMENT_CENTER,20,16,RIM))
	north.visible = true
	for seat in Sheet.CREW.size() if tour.table else 0:
		others[seat] = Control.new()
		mark(others[seat],car_arrow.bind(others[seat],Sheet.CREW[seat]))
	for i in Market.MOST:
		var ring := Control.new()
		waiting.append(ring)
		mark(ring,func():
			ring.draw_circle(Vector2.ZERO,7,INK,true,-1,true)
			ring.draw_circle(Vector2.ZERO,4,Color.WHITE,false,2.5,true))
	mark(drop,func():
		for r: float in [12.5,8.5]:
			drop.draw_colored_polygon(PackedVector2Array([Vector2(0,-r),Vector2(r,0),Vector2(0,r),Vector2(-r,0)]),INK if r>10 else Color.WHITE))
	mark(goal,func():
		goal.draw_circle(Vector2.ZERO,10.5,INK,true,-1,true)
		goal.draw_circle(Vector2.ZERO,7.5,Color.WHITE,true,-1,true))
	mark(arrow,car_arrow.bind(arrow,Color("ffd426")))
	arrow.visible = true
	arrow.position = spot(here)
	follow()

static func hex_points(center: Vector2,r: float,cut := 0.26) -> PackedVector2Array:
	var corners := PackedVector2Array()
	for i in 6:
		var a := -PI*0.5+i*(TAU/6.0)
		corners.append(center+Vector2(cos(a),sin(a))*r)
	var pts := PackedVector2Array()
	var steps := 2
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

# Drawn once: from then on it only moves.
func mark(sign_of: Control,look: Callable) -> void:
	add_child(sign_of)
	sign_of.mouse_filter = MOUSE_FILTER_IGNORE
	sign_of.visible = false
	sign_of.draw.connect(look)

# This player and the others: the arrow of direction of the game as it is seen, short
# and wide, but flat.
func car_arrow(on: Control,tint: Color) -> void:
	var seen := Transform2D(Vector2(ARROW,0),Vector2(0,ARROW*0.72),Vector2.ZERO)
	var shape := seen*Jobs.dart()
	on.draw_colored_polygon(shape,tint)
	var lip := seen*Jobs.dart(0.74)
	lip.append(lip[0])
	on.draw_polyline(lip,tint.lightened(0.45),1.8,true)
	shape.append(shape[0])
	on.draw_polyline(shape,tint.darkened(0.55),2.0,true)

func sketch(pen: Node2D) -> void:
	pen.draw_rect(Rect2(-SPAN/2.0,-SPAN/2.0,SPAN,SPAN),Color.BLACK)
	# Where streets meet: node -> [direction out of it, half width] of each.
	var joints := {}
	for s: Array in strips:
		pen.draw_line(s[0],s[1],Color.WHITE,s[2],true)
		var u: Vector2 = (s[1]-s[0]).normalized()
		joints.get_or_add(s[0],[]).append([u,s[2]/2])
		joints.get_or_add(s[1],[]).append([-u,s[2]/2])
	for at: Vector2 in joints:
		for corner in corners(at,joints[at]):
			pen.draw_colored_polygon(corner,Color.WHITE)

# What is missing on the outside of a bend, up to where both kerbs would cross, and never
# beyond: a round end there would stick out of a T.
static func corners(at: Vector2,arms: Array) -> Array:
	var found := []
	if arms.size()<2:
		return found
	arms.sort_custom(func(a,b): return a[0].angle()<b[0].angle())
	for i in arms.size():
		var a: Array = arms[i]
		var b: Array = arms[(i+1)%arms.size()]
		var gap := fposmod(b[0].angle()-a[0].angle(),TAU)
		if gap<=PI+0.02:
			continue
		var p: Vector2 = at+a[0].orthogonal()*-a[1]
		var q: Vector2 = at+b[0].orthogonal()*b[1]
		var cross = Geometry2D.line_intersects_line(p,a[0],q,b[0])
		var shape := PackedVector2Array([at,p,q])
		if cross!=null and cross.distance_to(at)<maxf(a[1],b[1])*2.5:
			shape = PackedVector2Array([at,p,cross,q])
		if not Geometry2D.triangulate_polygon(shape).is_empty():
			found.append(shape)
	return found

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color.WHITE)

func _process(_dt: float) -> void:
	visible = not tour.aerial
	if visible:
		follow()

# Up is where the camera looks, which follows the car; the arrow shows how much
# the car itself is turned from there, as in a drift.
func follow() -> void:
	var back: Vector3 = tour.get_node("Camera").global_basis.z
	var look := Vector2(-back.x,-back.z)
	if look.length()>0.01:
		ahead = look.normalized()
	here = Vector2(tour.car.position.x,tour.car.position.z)
	paint.set_shader_parameter("here",here)
	paint.set_shader_parameter("ahead",ahead)
	var nose: Vector3 = -tour.car.global_basis.z
	arrow.rotation = ahead.angle_to(Vector2(nose.x,nose.z))
	north.position = Vector2(SIDE,SIDE)/2+Vector2(-ahead.y,ahead.x).dot(Vector2(0,-1))*Vector2(SIDE*NORTH,0)-ahead.dot(Vector2(0,-1))*Vector2(0,SIDE*NORTH)
	var job: RefCounted = tour.work.job
	var busy: bool = job!=null and job.active()
	goal.visible = busy and not job.aboard()
	if goal.visible:
		put(goal,job.from.place)
		goal.modulate = tour.work.TINT[job.app]
	drop.visible = busy
	if busy:
		put(drop,job.to.place)
		# Smaller until there is something to deliver.
		drop.scale = Vector2.ONE*(0.65 if goal.visible else 1.0)
		drop.modulate = tour.work.TINT[job.app]
	var offers: Array = tour.work.offers
	for i in waiting.size():
		waiting[i].visible = not busy and i<offers.size()
		if waiting[i].visible:
			put(waiting[i],offers[i].from.place)
			waiting[i].modulate = tour.work.TINT[offers[i].app]
	if tour.table:
		meet()

# The other players: where they are and where they point, or on the rim, smaller, which
# way they are.
func meet() -> void:
	var rivals: Dictionary = tour.table.rivals
	for seat: int in others:
		var sign_of: Control = others[seat]
		var rival: RefCounted = rivals.get(seat)
		sign_of.visible = rival!=null and rival.car.visible
		if not sign_of.visible:
			continue
		var at := Vector2(rival.car.position.x,rival.car.position.z)
		if put(sign_of,at):
			var nose: Vector3 = -rival.car.global_basis.z
			sign_of.rotation = ahead.angle_to(Vector2(nose.x,nose.z))
			sign_of.scale = Vector2.ONE*0.85
			sign_of.modulate.a = 1
		else:
			sign_of.rotation = Vector2(0,-1).angle_to(sign_of.position-Vector2(SIDE,SIDE)/2)
			sign_of.scale = Vector2.ONE*0.68
			sign_of.modulate.a = 0.75

# True when the place is inside. Otherwise the mark waits on the rim.
func put(sign_of: Control,place: Vector2) -> bool:
	var middle := Vector2(SIDE,SIDE)/2
	var way := spot(place)-middle
	sign_of.position = middle+way.limit_length(SIDE*INSIDE)
	return way.length()<=SIDE*INSIDE

# Where a place of the city shows up, in pixels of this control. The shader does
# the same the other way round.
func spot(place: Vector2) -> Vector2:
	var d := (place-here)/REACH
	return Vector2(1+d.dot(Vector2(-ahead.y,ahead.x)),1+LOW-d.dot(ahead))*SIDE/2
