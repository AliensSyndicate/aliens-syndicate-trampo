extends Control
# Builds of development only, turned on in the menu: what a frame costs, under the map.
# A tap on the number of frames opens the rest, and a tap on the profile changes to the next one on the spot.
const Profile = preload("../world/view/profile.gd")
var lang: RefCounted
var tour: Node3D
var rate := Button.new()
var profile := Button.new()
var list := Label.new()
var wait := 0.0

func setup(words: RefCounted,scene: Node3D) -> void:
	lang = words
	tour = scene
	mouse_filter = MOUSE_FILTER_IGNORE
	for b: Button in [rate,profile]:
		b.focus_mode = FOCUS_NONE
		b.add_theme_font_size_override("font_size",18)
		add_child(b)
	rate.size = Vector2(104,44)
	profile.position.x = 110
	profile.size = Vector2(190,44)
	profile.visible = false
	list.position = Vector2(0,50)
	list.add_theme_font_size_override("font_size",15)
	list.add_theme_constant_override("line_spacing",0)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.05,0.06,0.09,0.72)
	back.set_content_margin_all(8)
	list.add_theme_stylebox_override("normal",back)
	list.visible = false
	add_child(list)
	rate.pressed.connect(func():
		list.visible = not list.visible
		profile.visible = list.visible
		wait = 0)
	profile.pressed.connect(func():
		Profile.next()
		tour.quality.apply()
		wait = 0)

func holds(at: Vector2) -> bool:
	return is_visible_in_tree() and [rate,profile].any(func(b): return b.visible and b.get_global_rect().has_point(at))

func _process(dt: float) -> void:
	wait -= dt
	if wait>0 or not visible or not tour or not tour.metrics:
		return
	wait = 0.5
	rate.text = "%.0f FPS" % tour.metrics.latest.fps
	if not list.visible:
		return
	var now: Dictionary = tour.metrics.report()
	profile.text = lang.msg("graphics") % lang.msg("graphics_"+Profile.current)
	for key in ["frame","cpu","gpu"]:
		now[key] = "%.1f" % now[key]
	list.text = lang.msg("diagnosis").format(now)
	list.reset_size()
