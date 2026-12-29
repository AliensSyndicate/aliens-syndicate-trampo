extends "sheet.gd"
# Speed readout above, and below it the two leaning segmented bars (speed on top,
# nitro underneath with its numeric countdown joined on the right), all left-aligned
# and styled after the bottom-left status cluster of the reference HUD.
const Car = preload("../world/car.gd")
const NUMBER := 28
const UNIT := 16
const HEAD := 34.0
const HEAD_GAP := 6.0
const BARS := Vector2(300,42)
const COUNT := 24.0
const NITRO_COLS_TIMED := 20.0
var car: Car
var bars := ColorRect.new()
var paint := ShaderMaterial.new()
var foot := 20.0
var shown := -1
var seconds := 0
var firing := false
# From 0 to 1, as they are on the screen.
var pace := 0.0
var fuel := 1.0

func setup(language: RefCounted,tour: Node3D) -> void:
	prepare(language)
	car = tour.car
	paint.shader = preload("dash.gdshader")
	paint.set_shader_parameter("size",BARS)
	paint.set_shader_parameter("nitro_cols",COUNT)
	bars.material = paint
	bars.size = BARS
	bars.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bars)
	resized.connect(arrange)

func arrange() -> void:
	bars.position = Vector2(box().position.x,size.y-foot-BARS.y).round()
	queue_redraw()

func box() -> Rect2:
	var tall := HEAD+HEAD_GAP+BARS.y
	return Rect2((size.x-BARS.x)/2,size.y-foot-tall,BARS.x,tall)

# Full with nitro at full speed: without it the bar ends in the yellow.
static func share(of: Car) -> float:
	return clampf(of.speed/(of.top_speed*Car.NITRO),0,1)

# Runs out while it burns and comes back while the car waits for it.
static func left(of: Car) -> float:
	return of.boost/of.nitro_duration if of.boost>0 else clampf(1-of.cooldown/of.recharge,0,1)

func _process(_dt: float) -> void:
	var now := roundi(car.speed*3.6)
	var timer := maxf(car.boost,car.cooldown)
	var secs := 0 if timer<=0 else ceili(timer)
	var is_firing: bool = car.boost>0
	if now!=shown or secs!=seconds or is_firing!=firing:
		shown = now
		seconds = secs
		firing = is_firing
		paint.set_shader_parameter("nitro_cols",NITRO_COLS_TIMED if seconds>0 else COUNT)
		queue_redraw()
	var fast := share(car)
	if absf(fast-pace)>0.0005:
		pace = fast
		paint.set_shader_parameter("speed",pace)
	var full := left(car)
	if full!=fuel:
		fuel = full
		paint.set_shader_parameter("nitro",fuel)
		paint.set_shader_parameter("firing",float(is_firing))

func _draw() -> void:
	var top_left := box().position
	# Speed plate above both bars, left-aligned (like the reference label above the bars).
	var num_str: String = str(maxi(0,shown))
	var unit_str: String = lang.msg("speed_unit")
	var num_w := width(num_str,NUMBER)
	var unit_w := width(unit_str,UNIT)
	var tag_w := num_w+5.0+unit_w+20.0
	var tag_rect := Rect2(top_left+Vector2(6.0,0.0),Vector2(tag_w,HEAD))
	plate(tag_rect.grow(2.0),INK)
	plate(tag_rect,PAPER)
	var num_y := tag_rect.position.y+(tag_rect.size.y-font.get_height(NUMBER))*0.5+font.get_ascent(NUMBER)
	var num_at := Vector2(tag_rect.position.x+10.0,num_y).round()
	draw_string(font,num_at,num_str,HORIZONTAL_ALIGNMENT_LEFT,-1,NUMBER,INK)
	var unit_at := Vector2(num_at.x+num_w+5.0,num_y).round()
	draw_string(font,unit_at,unit_str,HORIZONTAL_ALIGNMENT_LEFT,-1,UNIT,Color("0ea882"))

	# Numeric nitro countdown joined right beside the end of the lower nitro bar.
	if seconds>0:
		var cell := (BARS.x-BARS.y*0.24)/COUNT
		var nitro_end_x := bars.position.x+NITRO_COLS_TIMED*cell+2.0
		var chip_w := maxf(32.0,BARS.x-(nitro_end_x-bars.position.x))
		var chip := Rect2(nitro_end_x,bars.position.y+27.0,chip_w,16.0)
		plate(chip.grow(1.5),PAPER if firing else INK)
		plate(chip,TEAL if firing else INK)
		var sec_str := str(seconds)
		var sec_y := chip.position.y+(chip.size.y-font.get_height(15))*0.5+font.get_ascent(15)-1.0
		draw_string(font,Vector2(chip.position.x,sec_y).round(),sec_str,HORIZONTAL_ALIGNMENT_CENTER,chip.size.x,15,INK if firing else PAPER)
