extends "sheet.gd"
# Bottom-center speedometer and nitro bar modeled closely after the reference HUD:
# large bold upright outlined nitro countdown, massive speed readout, and "km/h" sitting
# tight above a chunky rounded straight 10-segment mint-teal nitro bar inside a
# smooth black housing, anchored on the left by the exact rounded hexagon shape
# and crisp nitro bottle icon from pedal.gd. In a layout without a nitro pedal the
# whole bar is that button: see under() in game.gd.
const Car = preload("../world/car.gd")
const Pedal = preload("pedal.gd")
const NITRO_SEGMENTS := 10
const WIDE := 416.0
const TOTAL_H := 126.0
const HEX_R := 46.0
const BAR_H := 40.0
# From the bottom of the bar to the bottom of the nitro badge.
const BAR_BASE := 8.0
const BAR_PAD := 5.5
const SEG_GAP := 4.0
const COUNT_SIZE := 34
const SPEED_SIZE := 52
const UNIT_SIZE := 24
const MINT := Color("6efad4")
const MINT_SHADE := Color(0.18, 0.78, 0.62, 0.36)
const EMPTY_SEG := Color(0.27, 0.29, 0.32, 0.92)
const SHADOW := Color(0.04, 0.06, 0.09, 0.34)
var car: Car
var bars := Control.new()
var foot := 20.0
var shown := -1
# Seconds of nitro left to burn or to wait for it; when it is ready, as long as it burns.
var count := 0
# From 0 to 1, as they are on the screen.
var pace := 0.0
var fuel := 1.0
var firing := false
var bold := FontVariation.new()
var _frame := StyleBoxFlat.new()
var _shadow := StyleBoxFlat.new()
var _seg := StyleBoxFlat.new()
var _gloss := StyleBoxFlat.new()

func setup(language: RefCounted,tour: Node3D) -> void:
	prepare(language)
	car = tour.car
	bold.base_font = ThemeDB.fallback_font
	bold.variation_embolden = 1.15
	bars.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bars)
	_frame.bg_color = Color(INK.r, INK.g, INK.b, 0.97)
	_frame.set_border_width_all(0)
	_frame.set_corner_radius_all(12)
	_frame.anti_aliasing = true
	_shadow.bg_color = SHADOW
	_shadow.set_border_width_all(0)
	_shadow.set_corner_radius_all(13)
	_shadow.anti_aliasing = true
	_seg.set_border_width_all(0)
	_seg.set_corner_radius_all(5)
	_seg.anti_aliasing = true
	_gloss.bg_color = Color(1.0, 1.0, 1.0, 0.22)
	_gloss.set_border_width_all(0)
	_gloss.set_corner_radius_all(3)
	_gloss.anti_aliasing = true
	resized.connect(arrange)

func _hex_center(b: Rect2) -> Vector2:
	return Vector2(b.position.x + HEX_R, b.end.y - HEX_R)

func _bar_rect(b: Rect2) -> Rect2:
	var hc := _hex_center(b)
	var x := hc.x + 8.0
	return Rect2(x, b.end.y - BAR_BASE - BAR_H, b.end.x - x, BAR_H)

func arrange() -> void:
	var b := box()
	var br := _bar_rect(b)
	bars.position = br.position.round()
	bars.size = br.size.round()
	queue_redraw()

func box() -> Rect2:
	return Rect2((size.x - WIDE) / 2.0, size.y - foot - TOTAL_H, WIDE, TOTAL_H)

# Where a finger asks for nitro: the badge and the bar beside it.
func nitro_area() -> Rect2:
	var b := box()
	return Rect2(b.position.x, b.end.y - HEX_R * 2.0, b.size.x, HEX_R * 2.0)

# Full with nitro at full speed: without it the bar ends in the yellow.
static func share(of: Car) -> float:
	return clampf(of.speed/(of.top_speed*Car.NITRO),0,1)

# Runs out while it burns and comes back while the car waits for it.
static func left(of: Car) -> float:
	return of.boost/of.nitro_duration if of.boost>0 else clampf(1-of.cooldown/of.recharge,0,1)

func _process(_dt: float) -> void:
	var now := roundi(car.speed*3.6)
	var fast := share(car)
	var full := left(car)
	var is_firing: bool = car.boost>0
	var secs := ceili(maxf(car.boost,car.cooldown))
	if secs == 0:
		secs = roundi(car.nitro_duration)
	var dirty := now!=shown or absf(fast-pace)>0.0005 or full!=fuel or is_firing!=firing or secs!=count
	if not dirty:
		return
	shown = now
	pace = fast
	fuel = full
	firing = is_firing
	count = secs
	queue_redraw()

func _draw() -> void:
	var b := box()
	var hc := _hex_center(b)
	var br := _bar_rect(b)
	var ready := firing or fuel >= 0.999
	var fill_col: Color = MINT.lerp(Color.WHITE, 0.22) if firing else (MINT if ready else Color(MINT.r, MINT.g, MINT.b, 0.95))

	var frame_rect := Rect2(0.0, 0.0, br.size.x, BAR_H)
	var hex_right := hc.x + HEX_R * sqrt(3.0) * 0.5
	var inner_left := (hex_right + 8.0) - br.position.x
	var inner_right := frame_rect.end.x - BAR_PAD - 2.0
	var inner_h := BAR_H - BAR_PAD * 2.0
	var total_w := inner_right - inner_left
	var seg_w := (total_w - SEG_GAP * float(NITRO_SEGMENTS - 1)) / float(NITRO_SEGMENTS)

	# Drop shadow under the rounded housing (single clean flat layer, zero seams).
	draw_set_transform(br.position + Vector2(2.0, 3.5))
	draw_style_box(_shadow, frame_rect)

	# Thick rounded jet-black outer housing + 10 rounded upright segments.
	draw_set_transform(br.position)
	draw_style_box(_frame, frame_rect)

	for i in NITRO_SEGMENTS:
		var sx := inner_left + float(i) * (seg_w + SEG_GAP)
		var cell := Rect2(sx, BAR_PAD, seg_w, inner_h)
		_seg.bg_color = EMPTY_SEG
		draw_style_box(_seg, cell)
		var fill_amt := clampf(fuel * float(NITRO_SEGMENTS) - float(i), 0.0, 1.0)
		if fill_amt > 0.01:
			var fw := maxf(4.0, cell.size.x * fill_amt)
			var frect := Rect2(cell.position, Vector2(fw, cell.size.y))
			_seg.bg_color = fill_col
			draw_style_box(_seg, frect)
			# Subtle top gloss and bottom depth strip for a polished game-UI feel.
			if fw > 7.0:
				var gh := maxf(4.0, inner_h * 0.28)
				draw_style_box(_gloss, Rect2(frect.position.x + 2.0, frect.position.y + 2.0, fw - 4.0, gh))
				_gloss.bg_color = MINT_SHADE
				draw_style_box(_gloss, Rect2(frect.position.x + 2.0, frect.end.y - 5.0, fw - 4.0, 3.5))
				_gloss.bg_color = Color(1.0, 1.0, 1.0, 0.22)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Soft drop shadow + chunky rounded hexagon badge overlapping the bar's left end.
	var hex_shd := Pedal.hex_points(hc + Vector2(2.0, 3.5), HEX_R + 2.0)
	draw_colored_polygon(hex_shd, SHADOW)
	var face: Color = MINT.lerp(Color.WHITE, 0.20) if firing else (MINT if ready else Color(MINT.r, MINT.g, MINT.b, 0.94))
	var hex_poly := Pedal.hex_points(hc, HEX_R)
	draw_colored_polygon(hex_poly, face)
	var hex_outline := hex_poly.duplicate()
	hex_outline.append(hex_poly[0])
	draw_polyline(hex_outline, INK, 4.8, true)

	# The nitro bottle of pedal.gd, the same while it burns.
	Pedal.draw_nitro_bottle(self, hc + Vector2(0.0, 2.0), -0.36, 1.18, false, ready)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Top row, upright and on one baseline: the nitro countdown, the speed and "km/h".
	var base_y := br.position.y - 6.0
	var count_str := "%ds" % count
	var count_at := Vector2(br.position.x + inner_left - 2.0, base_y).round()
	draw_string_outline(bold, count_at, count_str, HORIZONTAL_ALIGNMENT_LEFT, -1, COUNT_SIZE, 9, INK)
	draw_string(bold, count_at, count_str, HORIZONTAL_ALIGNMENT_LEFT, -1, COUNT_SIZE, MINT if firing else Color.WHITE)

	var speed_str := str(maxi(0, shown))
	var unit_str: String = lang.msg("speed_unit")
	var speed_w := bold.get_string_size(speed_str, HORIZONTAL_ALIGNMENT_LEFT, -1, SPEED_SIZE).x
	var unit_w := bold.get_string_size(unit_str, HORIZONTAL_ALIGNMENT_LEFT, -1, UNIT_SIZE).x
	var right_end := br.end.x - 4.0
	var unit_at := Vector2(right_end - unit_w, base_y).round()
	var speed_at := Vector2(unit_at.x - speed_w - 8.0, base_y).round()

	draw_string_outline(bold, speed_at, speed_str, HORIZONTAL_ALIGNMENT_LEFT, -1, SPEED_SIZE, 10, INK)
	draw_string(bold, speed_at, speed_str, HORIZONTAL_ALIGNMENT_LEFT, -1, SPEED_SIZE, Color.WHITE)
	draw_string_outline(bold, unit_at, unit_str, HORIZONTAL_ALIGNMENT_LEFT, -1, UNIT_SIZE, 8, INK)
	draw_string(bold, unit_at, unit_str, HORIZONTAL_ALIGNMENT_LEFT, -1, UNIT_SIZE, Color.WHITE)
