extends Button
# Touch driving buttons styled as soft, rounded, semi-transparent hexagons with
# crisp jet-black ink borders, subtle corner angle-of-attack tilt, reference active
# states, and strictly black-and-white rounded vector icons.

const INK := Color("101319")
const PAPER := Color("f8fafc")
const TEAL := Color("1ce8b5")
const CORAL := Color("ef3e36")
const SHADOW := Color(0.06, 0.07, 0.10, 0.22)

var kind := ""
var active := false
var reversing := false
var firing := false
var charge := 1.0
var seconds := 0
# Subtle corner angle of attack (radians) and inward visual nudge toward sibling.
var tilt := 0.0
var shift_x := 0.0

var _font := FontVariation.new()

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	focus_mode = FOCUS_NONE
	flat = true
	text = ""
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, empty)
	_font.base_font = ThemeDB.fallback_font
	_font.variation_embolden = 0.85

func sync(is_active: bool, is_reversing := false, is_firing := false, full := 1.0, timer := 0) -> void:
	var dirty := is_active != active or is_reversing != reversing or is_firing != firing
	dirty = dirty or absf(full - charge) > 0.002 or timer != seconds
	if not dirty:
		return
	active = is_active
	reversing = is_reversing
	firing = is_firing
	charge = full
	seconds = timer
	queue_redraw()

func set_pose(angle: float, nudge_x: float) -> void:
	if absf(angle - tilt) < 0.0005 and absf(nudge_x - shift_x) < 0.1:
		return
	tilt = angle
	shift_x = nudge_x
	queue_redraw()

func _hex_points(center: Vector2, r: float, cut := 0.26) -> PackedVector2Array:
	var corners := PackedVector2Array()
	for i in 6:
		var a := -PI * 0.5 + i * (TAU / 6.0)
		corners.append(center + Vector2(cos(a), sin(a)) * r)
	var pts := PackedVector2Array()
	var steps := 2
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

func _draw_hex_outline(center: Vector2, r: float, color: Color, width: float) -> void:
	var pts := _hex_points(center, r)
	pts.append(pts[0])
	draw_polyline(pts, color, width, true)

func _draw_hex_progress(center: Vector2, r: float, pct: float, color: Color, width: float) -> void:
	var full := _hex_points(center, r)
	var total := clampf(pct, 0.0, 1.0) * float(full.size())
	var count := int(floor(total))
	if count < 1:
		return
	var poly := PackedVector2Array()
	for i in mini(count + 1, full.size()):
		poly.append(full[i])
	if count < full.size():
		var frac := total - float(count)
		if frac > 0.01:
			poly.append(full[count].lerp(full[(count + 1) % full.size()], frac))
	if poly.size() >= 2:
		draw_polyline(poly, color, width, true)

func _draw() -> void:
	var mid := size * 0.5 + Vector2(shift_x, 0.0)
	var outer_r := minf(size.x, size.y) * 0.5 - 3.0

	draw_set_transform(mid, tilt, Vector2.ONE)

	# Soft subtle offset shadow for daylight separation.
	draw_colored_polygon(_hex_points(Vector2(1.5, 2.5), outer_r + 0.5), SHADOW)

	# Semi-transparent rounded hexagon face + crisp jet-black border.
	var face := Color(PAPER.r, PAPER.g, PAPER.b, 0.78)
	if kind == "nitro":
		if firing:
			face = Color(TEAL.r, TEAL.g, TEAL.b, 0.86)
		elif charge < 0.999:
			face = Color(0.86, 0.90, 0.94, 0.62)
	elif active:
		face = Color(CORAL.r, CORAL.g, CORAL.b, 0.86) if kind == "brake" else (Color(1.0, 0.83, 0.15, 0.88) if kind == "reverse" else Color(TEAL.r, TEAL.g, TEAL.b, 0.86))
	draw_colored_polygon(_hex_points(Vector2.ZERO, outer_r), face)
	_draw_hex_outline(Vector2.ZERO, outer_r, Color(INK, 0.88), 2.6)

	# Subtle rounded inner progress / trim ring.
	var inner_r := outer_r - 7.5
	if kind == "nitro":
		_draw_hex_outline(Vector2.ZERO, inner_r, Color(INK, 0.14), 3.0)
		var ring_col := Color(PAPER, 0.92) if firing else Color(TEAL, 0.90 if charge >= 0.999 else 0.75)
		_draw_hex_progress(Vector2.ZERO, inner_r, charge, ring_col, 3.2)
	else:
		var trim := Color(PAPER, 0.45) if (active and kind == "brake") else Color(INK, 0.14 if active else 0.16)
		_draw_hex_outline(Vector2.ZERO, inner_r, trim, 1.8)

	# Rounded strictly black-and-white vector icons.
	match kind:
		"left":
			_draw_arrow(Vector2.ZERO, -1.0)
		"right":
			_draw_arrow(Vector2.ZERO, 1.0)
		"brake":
			_draw_brake(Vector2.ZERO)
		"reverse":
			_draw_reverse(Vector2.ZERO)
		"nitro":
			draw_nitro_bottle(self, mid, tilt - 0.36, 0.98, firing, charge >= 0.999)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static var _nitro_cyl: StyleBoxFlat

static func _round_seg_on(item: CanvasItem, a: Vector2, b: Vector2, color: Color, width: float) -> void:
	# Single line draw instead of 1 line + 2 circles (cuts 3x draw calls across HUD).
	item.draw_line(a, b, color, width, true)

func _round_seg(a: Vector2, b: Vector2, color: Color, width: float) -> void:
	_round_seg_on(self, a, b, color, width)

func _draw_arrow(mid: Vector2, dir_x: float) -> void:
	var col := INK
	var tip := mid + Vector2(18.0 * dir_x, 0.0)
	var tail := mid + Vector2(-17.0 * dir_x, 0.0)
	var top := mid + Vector2(2.0 * dir_x, -15.0)
	var bot := mid + Vector2(2.0 * dir_x, 15.0)
	_round_seg(tail, tip, col, 8.0)
	_round_seg(top, tip, col, 8.0)
	_round_seg(bot, tip, col, 8.0)

func _draw_reverse(mid: Vector2) -> void:
	var col := INK
	var asc := _font.get_ascent(34)
	draw_string(_font, mid + Vector2(-24.0, asc * 0.36 - 5.0), "R", HORIZONTAL_ALIGNMENT_CENTER, 48.0, 34, col)
	_round_seg(mid + Vector2(-10.0, 17.0), mid + Vector2(10.0, 17.0), col, 5.0)
	_round_seg(mid + Vector2(-10.0, 17.0), mid + Vector2(-3.0, 12.0), col, 4.5)
	_round_seg(mid + Vector2(-10.0, 17.0), mid + Vector2(-3.0, 22.0), col, 4.5)

func _draw_brake(mid: Vector2) -> void:
	var fg := PAPER if active else INK
	var bg := INK if active else PAPER
	var c := mid + Vector2(-2.0, 0.0)

	draw_arc(c, 17.5, 0.0, TAU, 40, fg, 4.4, true)
	draw_circle(c, 7.6, fg, true, -1, true)
	draw_circle(c, 3.6, bg if not active else Color(CORAL, 0.9), true, -1, true)

	for i in 5:
		var a := i * TAU / 5.0 + 0.35
		draw_circle(c + Vector2.from_angle(a) * 12.2, 1.9, fg, true, -1, true)

	var r_cal := 22.0
	var a0 := -1.20
	var a1 := 0.40
	var p0 := c + Vector2.from_angle(a0) * r_cal
	var p1 := c + Vector2.from_angle(a1) * r_cal
	draw_arc(c, r_cal, a0, a1, 24, fg, 9.6, true)
	draw_circle(p0, 4.8, fg, true, -1, true)
	draw_circle(p1, 4.8, fg, true, -1, true)
	draw_arc(c, r_cal, a0, a1, 24, bg, 4.4, true)
	draw_circle(p0, 2.2, bg, true, -1, true)
	draw_circle(p1, 2.2, bg, true, -1, true)

	if reversing:
		var badge := mid + Vector2(18.0, 14.0)
		draw_circle(badge, 9.5, fg, true, -1, true)
		draw_circle(badge, 9.5, bg, false, 1.8, true)
		var pos := badge + Vector2(-9.5, _font.get_ascent(12) * 0.36)
		draw_string(_font, pos, "R", HORIZONTAL_ALIGNMENT_CENTER, 19.0, 12, bg)

static func hex_points(center: Vector2, r: float, cut := 0.26) -> PackedVector2Array:
	var corners := PackedVector2Array()
	for i in 6:
		var a := -PI * 0.5 + i * (TAU / 6.0)
		corners.append(center + Vector2(cos(a), sin(a)) * r)
	var pts := PackedVector2Array()
	var steps := 2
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

static func draw_nitro_bottle(item: CanvasItem, pivot: Vector2, angle: float, scale_xy: float, is_firing: bool, is_ready: bool) -> void:
	var body_col := PAPER if is_ready else Color(PAPER.r, PAPER.g, PAPER.b, 0.85)
	var line_col := INK

	item.draw_set_transform(pivot, angle, Vector2(scale_xy, scale_xy))

	if is_firing:
		item.draw_circle(Vector2(0.0, 22.0), 6.2, INK, true, -1, true)
		item.draw_colored_polygon(PackedVector2Array([Vector2(-5.5, 21.0), Vector2(0.0, 32.0), Vector2(5.5, 21.0)]), INK)
		item.draw_circle(Vector2(0.0, 31.2), 1.6, INK, true, -1, true)
		item.draw_circle(Vector2(0.0, 21.8), 3.6, PAPER, true, -1, true)
		item.draw_colored_polygon(PackedVector2Array([Vector2(-3.1, 21.2), Vector2(0.0, 28.0), Vector2(3.1, 21.2)]), PAPER)

	var body_rect := Rect2(-11.0, -9.5, 22.0, 27.5)
	if not _nitro_cyl:
		_nitro_cyl = StyleBoxFlat.new()
		_nitro_cyl.border_color = line_col
		_nitro_cyl.set_border_width_all(3)
		_nitro_cyl.corner_radius_top_left = 11
		_nitro_cyl.corner_radius_top_right = 11
		_nitro_cyl.corner_radius_bottom_left = 7
		_nitro_cyl.corner_radius_bottom_right = 7
		_nitro_cyl.anti_aliasing = true
	_nitro_cyl.bg_color = body_col
	item.draw_style_box(_nitro_cyl, body_rect)

	_round_seg_on(item, Vector2(-5.2, -1.5), Vector2(-5.2, 4.0), Color(line_col, 0.25), 2.4)
	_round_seg_on(item, Vector2(-7.8, 8.8), Vector2(7.8, 4.6), line_col, 7.2)
	_round_seg_on(item, Vector2(-6.8, 8.6), Vector2(6.8, 4.9), body_col, 2.0)
	_round_seg_on(item, Vector2(-3.0, -13.0), Vector2(3.0, -13.0), line_col, 6.2)
	_round_seg_on(item, Vector2(-6.0, -18.5), Vector2(6.0, -18.5), line_col, 4.4)
	item.draw_circle(Vector2(0.0, -21.8), 2.6, line_col, true, -1, true)
	_round_seg_on(item, Vector2(4.5, -17.0), Vector2(10.2, -17.0), line_col, 2.6)
	item.draw_circle(Vector2(10.2, -17.0), 4.0, PAPER, true, -1, true)
	item.draw_circle(Vector2(10.2, -17.0), 4.0, line_col, false, 2.0, true)
