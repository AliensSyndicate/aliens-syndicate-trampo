extends Control
# Round map of the streets around the car, in the top left corner. Only streets,
# from the same table the city is built with, so it always is the map of the
# game. It turns with the view and the arrow stays where it is. The place to go
# to is the only thing marked on it, on the rim while it is farther away.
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
const ROAD := Color(0.9,0.9,0.88,0.78)
const BACK := Color(0.2,0.22,0.26,0.34)
var tour: Node3D
# One street each: from, to and width, in metres.
var strips: Array = []
var here := Vector2.ZERO
var ahead := Vector2(0,-1)
var arrow := Control.new()
var goal := Control.new()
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
	for part: Array in [["streets",sheet.get_texture()],["span",float(SPAN)],["reach",REACH],["low",LOW],["road",ROAD],["back",BACK]]:
		paint.set_shader_parameter(part[0],part[1])
	material = paint
	add_child(goal)
	goal.mouse_filter = MOUSE_FILTER_IGNORE
	goal.visible = false
	goal.draw.connect(func():
		goal.draw_circle(Vector2.ZERO,10.5,Color("20252e"),true,-1,true)
		goal.draw_circle(Vector2.ZERO,7.5,Color.WHITE,true,-1,true))
	add_child(arrow)
	arrow.mouse_filter = MOUSE_FILTER_IGNORE
	arrow.position = spot(here)
	arrow.draw.connect(func():
		var shape := PackedVector2Array([Vector2(0,-15),Vector2(11,12),Vector2(0,6),Vector2(-11,12)])
		arrow.draw_colored_polygon(shape,Color.WHITE)
		shape.append(shape[0])
		arrow.draw_polyline(shape,Color("20252e"),3,true))
	follow()

func sketch(pen: Node2D) -> void:
	pen.draw_rect(Rect2(-SPAN/2.0,-SPAN/2.0,SPAN,SPAN),Color.BLACK)
	for s: Array in strips:
		pen.draw_line(s[0],s[1],Color.WHITE,s[2],true)
		for end: Vector2 in [s[0],s[1]]:
			pen.draw_circle(end,s[2]/2,Color.WHITE,true,-1,true)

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
	var job: RefCounted = tour.work.job
	goal.visible = job!=null and job.active()
	if goal.visible:
		var middle := Vector2(SIDE,SIDE)/2
		goal.position = middle+(spot(job.target().place)-middle).limit_length(SIDE*0.43)
		goal.modulate = tour.work.TINT[job.app]

# Where a place of the city shows up, in pixels of this control. The shader does
# the same the other way round.
func spot(place: Vector2) -> Vector2:
	var d := (place-here)/REACH
	return Vector2(1+d.dot(Vector2(-ahead.y,ahead.x)),1+LOW-d.dot(ahead))*SIDE/2
