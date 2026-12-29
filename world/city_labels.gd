extends Node2D
# Project the surveyed positions onto the same viewport as the driving HUD.
const INK := Color("111529")
const GOLD := Color("ffcc36")
const ACCENT := {
	"district": GOLD, "site": GOLD, "park": Color("75e9ae"),
	"metro": Color("67edff"), "axis": Color("ff9067")
}
const STREET_HEIGHT := Vector3.UP*3.0
const STREET_REACH := 125.0
const PRIORITY := {"site":0,"metro":0,"park":0,"axis":1,"district":2}
var markers: Array[Marker3D] = []
var nearby: Array[Marker3D] = []
var font := FontVariation.new()
var showing_overview := false
@onready var tour := get_parent()
@onready var car: CharacterBody3D = tour.car
@onready var cam: Camera3D = $"../Camera"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.75
	get_viewport().size_changed.connect(queue_redraw)

var last_cam_pos := Vector3.INF
var last_cam_size := -1.0
# Where the markers are: they never move.
var places := PackedVector3Array()
# Nothing was drawn the last time, and nothing has to be now.
var blank := false

# Once for each picture, however many steps of the match it takes.
func _process(_dt: float) -> void:
	var overview_now: bool = tour.aerial and tour.paused and cam.size >= tour.MAX_MAP_SIZE*0.7
	if overview_now and showing_overview and last_cam_pos == cam.position and is_equal_approx(last_cam_size,cam.size):
		return
	last_cam_pos = cam.position
	last_cam_size = cam.size
	if overview_now:
		blank = false
		queue_redraw()
		return
	if places.size()!=markers.size():
		places.clear()
		for marker in markers:
			places.append(marker.global_position)
	nearby.clear()
	var here := car.global_position
	for i in places.size():
		var at := places[i]
		var marker := markers[i]
		if not tour.aerial:
			if here.distance_squared_to(at)>STREET_REACH*STREET_REACH:
				continue
			at += STREET_HEIGHT
		if not cam.is_position_in_frustum(at):
			continue
		if not tour.aerial:
			var ray := PhysicsRayQueryParameters3D.create(cam.global_position,at,1)
			if not cam.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				continue
		nearby.append(marker)
	if not blank or not nearby.is_empty() or tour.aerial:
		queue_redraw()
	blank = nearby.is_empty() and not tour.aerial
	nearby.sort_custom(closer)

func closer(a: Marker3D,b: Marker3D) -> bool:
	var first: int = PRIORITY[a.get_meta("kind")]
	var second: int = PRIORITY[b.get_meta("kind")]
	if first!=second:
		return first<second
	var p := Vector3(cam.position.x,0,cam.position.z) if tour.aerial else car.global_position
	return p.distance_squared_to(a.global_position)<p.distance_squared_to(b.global_position)

func _draw() -> void:
	var size := get_viewport_rect().size
	showing_overview = tour.aerial and tour.paused and cam.size >= tour.MAX_MAP_SIZE*0.7
	if showing_overview:
		overview(size)
	else:
		local_names(size)
	if tour.aerial and cam.is_position_in_frustum(car.global_position):
		var center := cam.unproject_position(car.global_position)
		var nose := cam.unproject_position(car.global_position-car.global_basis.z)
		var front := (nose-center).normalized()
		var rear := center-front*8
		var side := front.orthogonal()*9
		draw_circle(center,17,Color.WHITE)
		draw_circle(center,14.5,INK)
		draw_colored_polygon([center+front*12,rear+side,center-front*4,rear-side],GOLD)

# Keep the dense centre free of text. Split the names west/east, then keep
# their north/south order while reserving a row for every district.
func overview(size: Vector2) -> void:
	var districts: Array[Marker3D] = []
	for marker in markers:
		if marker.get_meta("kind")=="district":
			districts.append(marker)
	districts.sort_custom(func(a,b): return a.global_position.x<b.global_position.x)
	var middle := districts.size()/2
	column(districts.slice(0,middle),size,-1)
	column(districts.slice(middle),size,1)

func column(points: Array[Marker3D],size: Vector2,side: int) -> void:
	points.sort_custom(func(a,b): return a.global_position.z<b.global_position.z)
	var edge := size.x/2+side*minf(size.y*0.42,size.x*0.24)
	var gap := 50.0
	var next := 124.0
	for i in points.size():
		var pin := cam.unproject_position(points[i].global_position)
		var y := clampf(pin.y,next,size.y-40-gap*(points.size()-i-1))
		next = y+gap
		var anchor := Vector2(edge,y)
		var nameplate := caption(points[i],20)
		nameplate.position = anchor-Vector2(nameplate.size.x if side<0 else 0,nameplate.size.y/2)
		draw_line(pin,anchor,INK,4,true)
		draw_line(pin,anchor,GOLD,1.8,true)
		dot(pin,GOLD)
		label_at(points[i],nameplate,20)

func local_names(size: Vector2) -> void:
	var area := Rect2(50,100,size.x-100,size.y-132)
	var occupied: Array[Rect2] = []
	if tour.aerial:
		occupied.append(Rect2(cam.unproject_position(car.global_position)-Vector2(22,22),Vector2(44,44)))
		if not tour.paused and tour.manual:
			occupied.append(Rect2(0,size.y-262,size.x*0.12+180,262))
			occupied.append(Rect2(size.x*0.88-370,size.y-164,size.x*0.12+370,164))
	else:
		area.end.y = size.y*0.58
	var shown := {}
	for marker in nearby:
		if shown.has(marker.get_meta("title")):
			continue
		var pin := cam.unproject_position(marker.global_position+(Vector3.ZERO if tour.aerial else STREET_HEIGHT))
		var plate := caption(marker,19)
		plate.position = (pin-Vector2(plate.size.x/2,plate.size.y+15)).round()
		var bounds := plate.expand(pin).grow(6)
		if not area.encloses(bounds) or occupied.any(func(rect): return rect.intersects(bounds)):
			continue
		occupied.append(bounds)
		shown[marker.get_meta("title")] = true
		draw_line(pin,pin+Vector2.UP*16,INK,3)
		dot(pin,ACCENT[marker.get_meta("kind")])
		label_at(marker,plate,19)
		if shown.size()>=(7 if tour.aerial else 2):
			break

func dot(pin: Vector2,color: Color) -> void:
	draw_circle(pin,6,INK)
	draw_circle(pin,3.7,color)

func caption(marker: Marker3D,pixels: int) -> Rect2:
	var text: String = marker.get_meta("title")
	var extent := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels)
	return Rect2(Vector2.ZERO,extent.ceil()+Vector2(26,8))

func label_at(marker: Marker3D,plate: Rect2,pixels: int) -> void:
	var a := plate.position+Vector2(3,0)
	var b := Vector2(plate.end.x,a.y)
	var drop := Vector2(-3,plate.size.y)
	draw_colored_polygon([a,b,b+drop,a+drop],INK)
	draw_colored_polygon([a,a+Vector2(5,0),a+drop+Vector2(5,0),a+drop],ACCENT[marker.get_meta("kind")])
	var baseline := plate.position+Vector2(16,4+font.get_ascent(pixels))
	draw_string(font,baseline.round(),marker.get_meta("title"),HORIZONTAL_ALIGNMENT_LEFT,-1,pixels)
