extends "sheet.gd"
# Speed and nitro bars modeled strictly after the reference bottom-left cluster:
# a white rounded hexagon holding ONLY the speed number on the left, whose height
# exactly matches [km/h text + upper speed bar + lower shorter nitro bar] beside it.
const Car = preload("../world/car.gd")
const SPEED_SEGMENTS := 10
const NITRO_SEGMENTS := 5
const BADGE_W := 66.0
const BADGE_GAP := 10.0
const BARS_W := 280.0
const UNIT_SIZE := 15
const UNIT_H := 18.0
const UNIT_GAP := 4.0
const SPEED_H := 22.0
const BAR_GAP := 4.0
const NITRO_H := 14.0
const NITRO_W := 172.0
const TOTAL_H := UNIT_H + UNIT_GAP + SPEED_H + BAR_GAP + NITRO_H # 62.0 px
const BARS := Vector2(BARS_W, SPEED_H + BAR_GAP + NITRO_H)
const SHADOW := Color(0.06, 0.07, 0.10, 0.28)
var car: Car
var bars := Control.new()
var foot := 20.0
var shown := -1
# From 0 to 1, as they are on the screen.
var pace := 0.0
var fuel := 1.0
var firing := false
var _frame := StyleBoxFlat.new()
var _seg := StyleBoxFlat.new()

func setup(language: RefCounted,tour: Node3D) -> void:
	prepare(language)
	car = tour.car
	bars.size = BARS
	bars.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bars)
	_frame.bg_color = Color(INK.r,INK.g,INK.b,0.90)
	_frame.border_color = INK
	_frame.set_border_width_all(2)
	_frame.set_corner_radius_all(3)
	_frame.anti_aliasing = true
	_seg.set_corner_radius_all(2)
	_seg.anti_aliasing = true
	resized.connect(arrange)

func arrange() -> void:
	var b := box()
	bars.position = Vector2(b.position.x + BADGE_W + BADGE_GAP, b.end.y - BARS.y).round()
	queue_redraw()

func box() -> Rect2:
	var wide := BADGE_W + BADGE_GAP + BARS_W
	return Rect2((size.x - wide) / 2.0, size.y - foot - TOTAL_H, wide, TOTAL_H)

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
	var dirty := now!=shown or absf(fast-pace)>0.0005 or full!=fuel or is_firing!=firing
	if not dirty:
		return
	shown = now
	pace = fast
	fuel = full
	firing = is_firing
	queue_redraw()

func _hex_points(center: Vector2, r: float, cut := 0.24) -> PackedVector2Array:
	var corners := PackedVector2Array()
	for i in 6:
		var a := -PI * 0.5 + i * (TAU / 6.0)
		corners.append(center + Vector2(cos(a), sin(a)) * r)
	var pts := PackedVector2Array()
	var steps := 5
	for i in 6:
		var prev := corners[(i + 5) % 6]
		var curr := corners[i]
		var next := corners[(i + 1) % 6]
		var p0 := curr.lerp(prev, cut)
		var p2 := curr.lerp(next, cut)
		for s in steps + 1:
			var t := float(s) / float(steps)
			var inv := 1.0 - t
			pts.append(p0 * (inv * inv) + curr * (2.0 * inv * t) + p2 * (t * t))
	return pts

func _draw_segmented_bar(rect: Rect2, count: int, value: float, color_fn: Callable) -> void:
	draw_style_box(_frame, rect)
	var pad := 3.0
	var inner_w := rect.size.x - pad * 2.0
	var inner_h := rect.size.y - pad * 2.0
	var gap := 3.0
	var seg_w := (inner_w - gap * float(count - 1)) / float(count)
	for i in count:
		var sx := rect.position.x + pad + float(i) * (seg_w + gap)
		var cell := Rect2(sx, rect.position.y + pad, seg_w, inner_h)
		var fill_amt := clampf(value * float(count) - float(i), 0.0, 1.0)
		_seg.bg_color = Color(0.18, 0.22, 0.28, 0.68)
		draw_style_box(_seg, cell)
		if fill_amt > 0.01:
			_seg.bg_color = color_fn.call(i)
			draw_style_box(_seg, Rect2(cell.position, Vector2(cell.size.x * fill_amt, cell.size.y)))

func _draw() -> void:
	var b := box()
	# Left white hexagon badge holding ONLY the speed number, exact height = TOTAL_H.
	var hex_r := TOTAL_H * 0.5
	var mid := Vector2(b.position.x + BADGE_W * 0.5, b.position.y + TOTAL_H * 0.5)
	draw_colored_polygon(_hex_points(mid + Vector2(1.5, 2.5), hex_r + 0.5), SHADOW)
	draw_colored_polygon(_hex_points(mid, hex_r), Color(PAPER.r, PAPER.g, PAPER.b, 0.90))
	var outline := _hex_points(mid, hex_r)
	outline.append(outline[0])
	draw_polyline(outline, INK, 2.6, true)
	var num_str: String = str(maxi(0, shown))
	var fsize := 28 if num_str.length() < 3 else 23
	var num_y := mid.y - font.get_height(fsize) * 0.5 + font.get_ascent(fsize) + 1.0
	draw_string(font, Vector2(mid.x - BADGE_W * 0.5, num_y).round(), num_str, HORIZONTAL_ALIGNMENT_CENTER, BADGE_W, fsize, INK)

	# ONLY the unit text (km/h) directly above both bars, left-aligned.
	var unit_str: String = lang.msg("speed_unit")
	var unit_at := Vector2(bars.position.x + 2.0, b.position.y + font.get_ascent(UNIT_SIZE) + 1.0).round()
	draw_string_outline(font, unit_at, unit_str, HORIZONTAL_ALIGNMENT_LEFT, -1, UNIT_SIZE, 4, Color(INK, 0.88))
	draw_string(font, unit_at, unit_str, HORIZONTAL_ALIGNMENT_LEFT, -1, UNIT_SIZE, PAPER)

	# Upper chunky speed bar (full width): white -> solar yellow -> coral red.
	var speed_rect := Rect2(bars.position, Vector2(BARS_W, SPEED_H))
	_draw_segmented_bar(speed_rect, SPEED_SEGMENTS, pace, func(i: int) -> Color:
		var part := (float(i) + 0.5) / float(SPEED_SEGMENTS)
		if part < 0.60:
			return PAPER
		return GOLD if part < 0.80 else RED)

	# Lower shorter electric-teal nitro bar hugging directly underneath.
	var nitro_rect := Rect2(bars.position + Vector2(0.0, SPEED_H + BAR_GAP), Vector2(NITRO_W, NITRO_H))
	_draw_segmented_bar(nitro_rect, NITRO_SEGMENTS, fuel, func(_i: int) -> Color:
		if firing:
			return TEAL.lerp(PAPER, 0.25)
		return TEAL if fuel >= 0.999 else Color(TEAL.r, TEAL.g, TEAL.b, 0.72))
