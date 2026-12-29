extends "sheet.gd"
# How fast the car goes and how much nitro there is, side by side in the middle of the
# bottom: the number, and beside it the two bars, drawn by a shader.
const Car = preload("../world/car.gd")
const NUMBER := 56
const UNIT := 17
# Room for three figures.
const FIGURES := 100.0
const GAP := 14.0
const BARS := Vector2(300,42)
var car: Car
var bars := ColorRect.new()
var paint := ShaderMaterial.new()
var foot := 20.0
var shown := -1
# From 0 to 1, as they are on the screen.
var pace := 0.0
var fuel := 1.0

func setup(language: RefCounted,tour: Node3D) -> void:
	prepare(language)
	car = tour.car
	paint.shader = preload("dash.gdshader")
	paint.set_shader_parameter("size",BARS)
	bars.material = paint
	bars.size = BARS
	bars.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bars)
	resized.connect(arrange)

func arrange() -> void:
	bars.position = Vector2(box().end.x-BARS.x,size.y-foot-BARS.y).round()
	queue_redraw()

func unit() -> float:
	return width(lang.msg("speed_unit"),UNIT)+6

func box() -> Rect2:
	var wide := FIGURES+unit()+GAP+BARS.x
	return Rect2((size.x-wide)/2,size.y-foot-NUMBER,wide,NUMBER)

# Full with nitro at full speed: without it the bar ends in the yellow.
static func share(of: Car) -> float:
	return clampf(of.speed/(of.top_speed*Car.NITRO),0,1)

# Runs out while it burns and comes back while the car waits for it.
static func left(of: Car) -> float:
	return of.boost/of.nitro_duration if of.boost>0 else clampf(1-of.cooldown/of.recharge,0,1)

func _process(_dt: float) -> void:
	var now := roundi(car.speed*3.6)
	if now!=shown:
		shown = now
		queue_redraw()
	var fast := share(car)
	if absf(fast-pace)>0.0005:
		pace = fast
		paint.set_shader_parameter("speed",pace)
	var full := left(car)
	if full!=fuel:
		fuel = full
		paint.set_shader_parameter("nitro",fuel)
		paint.set_shader_parameter("firing",float(car.boost>0))

func _draw() -> void:
	# Figures have no tails: their middle is at the middle of the bars.
	var at := Vector2(box().position.x,bars.position.y+BARS.y/2+font.get_ascent(NUMBER)*0.335).round()
	var number := str(shown)
	at.x += FIGURES-width(number,NUMBER)
	draw_string_outline(font,at,number,HORIZONTAL_ALIGNMENT_LEFT,-1,NUMBER,9,INK)
	draw_string(font,at,number,HORIZONTAL_ALIGNMENT_LEFT,-1,NUMBER,Color.WHITE)
	at.x = box().position.x+FIGURES+6
	draw_string_outline(font,at,lang.msg("speed_unit"),HORIZONTAL_ALIGNMENT_LEFT,-1,UNIT,6,INK)
	draw_string(font,at,lang.msg("speed_unit"),HORIZONTAL_ALIGNMENT_LEFT,-1,UNIT,Color.WHITE)
