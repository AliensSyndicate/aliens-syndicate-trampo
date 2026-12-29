extends "sheet.gd"
# Bottom-center speedometer and nitro bar modeled after the reference HUD:
# bold italic outlined "NITRO", large speed number, and "km/h" sitting above
# a slanted 10-segment mint-teal nitro bar inside a thick black housing, anchored
# on the left by the same rounded hexagon shape and nitro bottle icon from pedal.gd.
const Car = preload("../world/car.gd")
const Pedal = preload("pedal.gd")
const NITRO_SEGMENTS := 10
const WIDE := 356.0
const TOTAL_H := 88.0
const HEX_R := 26.0
const BAR_H := 28.0
const BAR_PAD := 3.5
const SEG_GAP := 3.5
const SLANT := 6.0
const LABEL_SIZE := 16
const SPEED_SIZE := 50
const UNIT_SIZE := 22
const MINT := Color(0.45, 0.96, 0.82)
const EMPTY_SEG := Color(0.32, 0.34, 0.36, 0.82)
const SHADOW := Color(0.06, 0.07, 0.10, 0.30)
var car: Car
var bars := Control.new()
var foot := 20.0
var shown := -1
# From 0 to 1, as they are on the screen.
var pace := 0.0
var fuel := 1.0
var firing := false
var italic := FontVariation.new()
var _frame := StyleBoxFlat.new()

func setup(language: RefCounted,tour: Node3D) -> void:
	prepare(language)
	car = tour.car
	italic.base_font = ThemeDB.fallback_font
	italic.variation_embolden = 0.95
	italic.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(0.22, 1.0), Vector2.ZERO)
	bars.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bars)
	_frame.bg_color = Color(INK.r, INK.g, INK.b, 0.94)
	_frame.set_border_width_all(0)
	_frame.set_corner_radius_all(6)
	_frame.anti_aliasing = true
	resized.connect(arrange)

func _hex_center(b: Rect2) -> Vector2:
	return Vector2(b.position.x + HEX_R, b.end.y - HEX_R)

func _bar_rect(b: Rect2) -> Rect2:
	var hc := _hex_center(b)
	var x := hc.x + 6.0
	return Rect2(x, hc.y - BAR_H * 0.5, b.end.x - x, BAR_H)

func arrange() -> void:
	var b := box()
	var br := _bar_rect(b)
	bars.position = br.position.round()
	bars.size = br.size.round()
	queue_redraw()

func box() -> Rect2:
	return Rect2((size.x - WIDE) / 2.0, size.y - foot - TOTAL_H, WIDE, TOTAL_H)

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

static func _slanted_poly(x0: float, x1: float, y0: float, y1: float, slant: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(x0 + slant, y0),
		Vector2(x1 + slant, y0),
		Vector2(x1, y1),
		Vector2(x0, y1),
	])

func _draw_rounded_slanted_frame(rect: Rect2, slant: float, color: Color) -> void:
	var poly := _slanted_poly(rect.position.x, rect.end.x, rect.position.y, rect.end.y, slant)
	draw_colored_polygon(poly, color)
	var line := poly.duplicate()
	line.append(poly[0])
	draw_polyline(line, color, 8.0, true)
	for p: Vector2 in poly:
		draw_circle(p, 4.0, color, true, -1, true)

func _draw() -> void:
	var b := box()
	var hc := _hex_center(b)
	var br := _bar_rect(b)

	# Soft drop shadow under bar and hexagon for daylight separation.
	var shd_poly := _slanted_poly(br.position.x - 2.5, br.end.x + 5.5, br.position.y - 1.5, br.end.y + 6.5, SLANT)
	draw_colored_polygon(shd_poly, SHADOW)
	var hex_shd := Pedal.hex_points(hc + Vector2(1.5, 2.5), HEX_R + 1.0)
	draw_colored_polygon(hex_shd, SHADOW)

	# Thick rounded jet-black housing for the 10-segment slanted nitro bar.
	_draw_rounded_slanted_frame(br, SLANT, Color(INK, 0.96))

	var inner_y0 := br.position.y + BAR_PAD
	var inner_y1 := br.end.y - BAR_PAD
	# Leave clean space past the overlapping hexagon badge on the left.
	var inner_left := hc.x + HEX_R * 0.88 + 4.0
	var inner_right := br.end.x - BAR_PAD - SLANT
	var total_w := inner_right - inner_left
	var seg_w := (total_w - SEG_GAP * float(NITRO_SEGMENTS - 1)) / float(NITRO_SEGMENTS)
	var ready := firing or fuel >= 0.999
	var fill_col: Color = MINT.lerp(PAPER, 0.22) if firing else (MINT if ready else Color(MINT.r, MINT.g, MINT.b, 0.92))

	for i in NITRO_SEGMENTS:
		var sx := inner_left + float(i) * (seg_w + SEG_GAP)
		var empty_poly := _slanted_poly(sx, sx + seg_w, inner_y0, inner_y1, SLANT)
		draw_colored_polygon(empty_poly, EMPTY_SEG)
		var fill_amt := clampf(fuel * float(NITRO_SEGMENTS) - float(i), 0.0, 1.0)
		if fill_amt > 0.01:
			var fill_poly := _slanted_poly(sx, sx + seg_w * fill_amt, inner_y0, inner_y1, SLANT)
			draw_colored_polygon(fill_poly, fill_col)
			# Crisp anti-aliased edge for full/partial segments.
			var edge := fill_poly.duplicate()
			edge.append(fill_poly[0])
			draw_polyline(edge, fill_col, 0.9, true)

	# Left rounded hexagon badge (exact pedal.gd geometry) overlapping the bar cap.
	var face: Color = MINT.lerp(PAPER, 0.20) if firing else (MINT if ready else Color(MINT.r, MINT.g, MINT.b, 0.90))
	var hex_poly := Pedal.hex_points(hc, HEX_R)
	draw_colored_polygon(hex_poly, face)
	var hex_outline := hex_poly.duplicate()
	hex_outline.append(hex_poly[0])
	draw_polyline(hex_outline, INK, 3.8, true)

	# Exact nitro bottle vector icon from pedal.gd, scaled to fit cleanly inside the hexagon.
	var icon_offset := Vector2(0.5, -2.5) if firing else Vector2(0.0, 0.5)
	Pedal.draw_nitro_bottle(self, hc + icon_offset, -0.36, 0.58, firing, ready)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Top row: bold italic outlined "NITRO", big speed number, and "km/h".
	var base_y := br.position.y - 8.0
	var nitro_str: String = lang.msg("nitro").to_upper()
	var nitro_at := Vector2(inner_left + 1.0, base_y - 1.0).round()
	draw_string_outline(italic, nitro_at, nitro_str, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, 6, INK)
	draw_string(italic, nitro_at, nitro_str, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, Color.WHITE)

	var speed_str := str(maxi(0, shown))
	var unit_str: String = lang.msg("speed_unit")
	var speed_w := italic.get_string_size(speed_str, HORIZONTAL_ALIGNMENT_LEFT, -1, SPEED_SIZE).x
	var unit_w := italic.get_string_size(unit_str, HORIZONTAL_ALIGNMENT_LEFT, -1, UNIT_SIZE).x
	var right_end := br.end.x - 2.0
	var unit_at := Vector2(right_end - unit_w, base_y - 1.0).round()
	var speed_at := Vector2(unit_at.x - speed_w - 8.0, base_y).round()

	draw_string_outline(italic, speed_at, speed_str, HORIZONTAL_ALIGNMENT_LEFT, -1, SPEED_SIZE, 9, INK)
	draw_string(italic, speed_at, speed_str, HORIZONTAL_ALIGNMENT_LEFT, -1, SPEED_SIZE, Color.WHITE)
	draw_string_outline(italic, unit_at, unit_str, HORIZONTAL_ALIGNMENT_LEFT, -1, UNIT_SIZE, 7, INK)
	draw_string(italic, unit_at, unit_str, HORIZONTAL_ALIGNMENT_LEFT, -1, UNIT_SIZE, Color.WHITE)
