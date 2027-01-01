extends Control
# The way into a match on the network, and the wait for the other players.
const Client = preload("../net/client.gd")
const Router = preload("../services/scene_router.gd")
const Env = preload("../services/environment.gd")
const Preferences = preload("../services/preferences.gd")
const Vehicle = preload("../world/vehicle.gd")
const GOLD := Color("ffcc36")
var lang: RefCounted
var screen: Control
var safe := Rect2()
var box := VBoxContainer.new()
var field := LineEdit.new()
var enter: Button
var status := Label.new()
var dots := Seats.new()
var net: Node

# Ten marks: who is already there.
class Seats:
	extends Control
	var filled := 0
	var needed := 10

	func _draw() -> void:
		for i in needed:
			var at := Rect2(i*46,0,36,36)
			if i<filled:
				draw_rect(at,GOLD)
			else:
				draw_rect(at,Color("3a4068"),false,3)

func setup(over: Control) -> void:
	screen = over
	lang = over.lang
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(box)
	box.add_theme_constant_override("separation",20)
	var fixed := not Env.MATCHES.is_empty()
	if not fixed:
		var title := Label.new()
		title.text = lang.msg("net_address")
		title.add_theme_font_size_override("font_size",26)
		box.add_child(title)
		field.text = Preferences.read("server","127.0.0.1")
		field.custom_minimum_size = Vector2(460,64)
		field.add_theme_font_size_override("font_size",28)
		field.size_flags_horizontal = SIZE_SHRINK_BEGIN
		box.add_child(field)
	enter = over.button("net_connect",dial)
	enter.custom_minimum_size = Vector2(300,64)
	enter.add_theme_font_size_override("font_size",24)
	enter.reparent(box)
	status.add_theme_font_size_override("font_size",28)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x = 640
	box.add_child(status)
	dots.custom_minimum_size = Vector2(460,40)
	dots.hide()
	box.add_child(dots)
	if fixed:
		dial()

func dial() -> void:
	if net:
		return
	var where := Env.MATCHES
	if where.is_empty():
		where = field.text.strip_edges()
		if where.is_empty():
			return
		Preferences.write("server",where)
	net = Client.new()
	get_tree().root.add_child(net)
	net.news.connect(update)
	net.lost.connect(refused)
	net.solo.connect(go_solo)
	enter.disabled = true
	status.text = lang.msg("net_joining")
	net.join(where)

func update() -> void:
	var there: int = net.roster.filter(func(r): return r[1]&1).size()
	dots.show()
	dots.filled = there
	dots.needed = net.needed
	dots.queue_redraw()
	status.text = lang.msg("net_waiting") % [there,net.needed]
	if net.phase!=Client.Phase.WAITING:
		status.text = lang.msg("net_loading")
		net.news.disconnect(update)
		net.lost.disconnect(refused)
		net.solo.disconnect(go_solo)
		Router.session = net
		net = null
		await get_tree().process_frame
		await get_tree().process_frame
		Router.go(get_tree(),"game")

# Waiting room timed out with only 1 real human: run locally on the phone with the
# exact same 9 bot usernames (zero dedicated server cost).
func go_solo(bot_names: Array) -> void:
	status.text = lang.msg("net_loading")
	net.news.disconnect(update)
	net.lost.disconnect(refused)
	net.solo.disconnect(go_solo)
	net.queue_free()
	net = null
	Router.simulate = true
	Router.room = bot_names
	await get_tree().process_frame
	await get_tree().process_frame
	Router.go(get_tree(),"game")

func refused(why: String) -> void:
	status.text = lang.msg(why)
	dots.hide()
	enter.disabled = false
	net.queue_free()
	net = null

# Going back leaves the line.
func _exit_tree() -> void:
	if net:
		net.quit()
		net = null

func layout() -> void:
	box.position = safe.position+Vector2(safe.size.x*0.08,130)
	if screen.leave:
		screen.leave.text = lang.msg("give_up")

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("111529"))
