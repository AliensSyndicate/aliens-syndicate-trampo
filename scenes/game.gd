extends "screen.gd"
# The screen of the match: what stands in each corner, what the fingers do and the menu.
const Controls = preload("controls.gd")
const Edges = preload("edges.gd")
const Pedal = preload("pedal.gd")
const Dash = preload("dash.gd")
const Preferences = preload("../services/preferences.gd")
const Keyboard = preload("../services/keyboard.gd")
const Match = preload("../net/match.gd")
const PEDALS := ["left","right","brake","brake2","reverse"]
# Between two buttons of the same thumb, and how far past the middle of that gap
# both the brake and an arrow still answer: one thumb there starts a drift.
const APART := 4
const SHARED := 28.0
# Side of the pause button, and how much farther a finger may miss it.
const PAUSE := 64.0
const MISS := 12.0
# Between two things on the screen.
const GAP := 10.0
# Buttons lean: how far a corner is outside of its box, for each pixel of height.
const LEAN := 0.05

@onready var tour := $"../Tour"
var buttons := {}
# What each finger holds down: finger -> names of the buttons.
var fingers := {}
var look_fingers := {}
var map_touches := {}
var mouse_map_drag := false
# In a match on the network: how it is going, in few words.
var banner := Label.new()
var shouts := preload("shouts.gd").new()
var pad := Control.new()
# One for each thumb, and what the player chose to have in them.
var groups: Array[HBoxContainer] = []
var sides := []
# Everything but the inspection, which goes over the picture and under the rest.
var board := Control.new()
var minimap := preload("minimap.gd").new()
var whereabouts := preload("whereabouts.gd").new()
var ranking := preload("ranking.gd").new()
var dash := preload("dash.gd").new()
var jobs := preload("jobs.gd").new()
var menu := preload("menu.gd").new()
# Only in a match on the network, which is what has an end.
var clock: Control
var results: Control
# Builds of development have tools that the public one does not show.
var tools := OS.is_debug_build() and not "--production" in OS.get_cmdline_user_args()
# The road network over the picture, or as a plan.
var inspection: Control
# What each frame costs.
var diagnosis: Control

func _ready() -> void:
	Keyboard.ensure()
	if not Router.unlocked:
		Router.go.call_deferred(get_tree(),"loading")
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	if tools:
		inspection = preload("inspection.gd").new()
		add_child(inspection)
	add_child(board)
	board.mouse_filter = MOUSE_FILTER_IGNORE
	board.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	setup()
	panel.hide()
	if inspection:
		inspection.setup(lang,tour)
	board.add_child(shouts)
	shouts.setup(lang,tour)
	board.add_child(minimap)
	minimap.setup(tour)
	for part: Control in [whereabouts,dash,ranking]:
		board.add_child(part)
		part.setup(lang,tour)
	if tools and tour.metrics:
		diagnosis = preload("diagnosis.gd").new()
		board.add_child(diagnosis)
		diagnosis.setup(lang,tour)
		diagnosis.visible = Preferences.read("fps",false)
	board.add_child(jobs)
	jobs.setup(lang,tour,minimap)
	shouts.taken = busy
	add_pedals()
	add_buttons()
	if tour.table:
		clock = preload("clock.gd").new()
		board.add_child(clock)
		clock.setup(lang,tour.table)
		board.add_child(banner)
		banner.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
		banner.grow_horizontal = GROW_DIRECTION_BOTH
		banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		banner.offset_top = 150
		banner.add_theme_font_size_override("font_size",54)
		banner.add_theme_color_override("font_outline_color",Color.BLACK)
		banner.add_theme_constant_override("outline_size",12)
		banner.mouse_filter = MOUSE_FILTER_IGNORE
		results = preload("results.gd").new()
		board.add_child(results)
		results.setup(lang,tour.table)
		tour.table.lost.connect(func(_why): action("back"))
	board.add_child(menu)
	menu.setup(self,tools)
	arrange()
	layout()

func add_pedals() -> void:
	board.add_child(pad)
	pad.mouse_filter = MOUSE_FILTER_IGNORE
	for i in 2:
		groups.append(HBoxContainer.new())
		groups[i].add_theme_constant_override("separation",APART)
		groups[i].mouse_filter = MOUSE_FILTER_IGNORE
		pad.add_child(groups[i])
	for key: String in PEDALS:
		var b := Pedal.new()
		b.kind = key.trim_suffix("2")
		b.custom_minimum_size = Vector2(166,144)
		b.mouse_filter = MOUSE_FILTER_IGNORE
		b.focus_mode = FOCUS_NONE
		groups[0].add_child(b)
		buttons[key] = b

# The pause, and over the map the way back to the street and the next kind of drawing.
func add_buttons() -> void:
	for key in ["pause","street"]+(["layer"] if tools else []):
		var b := button(key,action.bind({"street":"view","layer":"roads"}.get(key,key)))
		b.custom_minimum_size = Vector2(PAUSE,PAUSE) if key=="pause" else Vector2(190,PAUSE)
		b.add_theme_font_size_override("font_size",23)
		b.focus_mode = FOCUS_NONE
		var is_pause: bool = key=="pause"
		for state in ["normal","hover","pressed","focus"]:
			var style := StyleBoxFlat.new()
			style.bg_color = (Color("ffd426") if state=="normal" else Color("ffe570")) if is_pause else (Color("f8fafc") if state=="normal" else Color("1ce8b5"))
			style.border_color = Color("101319")
			style.set_border_width_all(3)
			style.skew = Vector2(0.1,0)
			if state=="focus":
				style.draw_center = false
			b.add_theme_stylebox_override(state,style)
			b.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",Color("101319"))
		b.reparent(board)
		buttons[key] = b
	var b: Button = buttons.pause
	b.text = ""
	# Buttons only follow the first finger, and that one is usually steering: see _input.
	b.mouse_filter = MOUSE_FILTER_IGNORE
	# Restyle pause as a bold solar-yellow rounded hexagon (like the reference top-right hexes).
	var empty := StyleBoxEmpty.new()
	for state in ["normal","hover","pressed","focus","disabled"]:
		b.add_theme_stylebox_override(state,empty)
	b.draw.connect(func():
		var ink := Color("101319")
		var paper := Color("f8fafc")
		var yellow := Color("ffd426")
		var middle := b.size*0.5
		var r := minf(b.size.x,b.size.y)*0.5-2.0
		b.draw_colored_polygon(_hex_points(middle+Vector2(1.5,2.5),r+0.5),Color(0.06,0.07,0.10,0.28))
		b.draw_colored_polygon(_hex_points(middle,r),yellow)
		var outer := _hex_points(middle,r)
		outer.append(outer[0])
		b.draw_polyline(outer,ink,2.6,true)
		var inner := _hex_points(middle,r-5.5)
		inner.append(inner[0])
		b.draw_polyline(inner,Color(paper,0.88),2.0,true)
		if tour.paused or tour.menu:
			b.draw_colored_polygon(PackedVector2Array([middle+Vector2(-7,-11),middle+Vector2(12,0),middle+Vector2(-7,11)]),ink)
		else:
			# Crisp gear/settings cog icon inside the yellow hexagon.
			for i in 8:
				var a := i*TAU/8.0
				var dir := Vector2.from_angle(a)
				b.draw_line(middle+dir*6.5,middle+dir*12.5,ink,5.0,true)
				b.draw_circle(middle+dir*12.5,2.3,ink,true,-1,true)
			b.draw_circle(middle,9.2,ink,true,-1,true)
			b.draw_circle(middle,4.2,yellow,true,-1,true))

# Puts the buttons where the player chose to have them.
func arrange() -> void:
	sides = Controls.LAYOUTS[Controls.chosen()]
	# Those that this layout does not have wait out of sight.
	for key: String in PEDALS:
		buttons[key].visible = sides.any(func(side): return key in side)
		if not buttons[key].visible:
			buttons[key].reparent(pad,false)
	for i in 2:
		var angle := -0.065 if i==0 else 0.065
		for k in sides[i].size():
			var key: String = sides[i][k]
			var b: Control = buttons[key]
			b.reparent(groups[i],false)
			groups[i].move_child(b,-1)
			b.set_pose(angle,0.0 if sides[i].size()<2 else (18.0 if k==0 else -18.0))
	fingers.clear()
	look_fingers.clear()
	tour.controls.clear()
	tour.hold_brake = false
	tour.force_reverse = false
	tour.reset_look()

# From the rim of the whole screen: see edges.gd.
func layout() -> void:
	super.layout()
	if not is_instance_valid(menu) or not menu.hud:
		return
	var holes := Edges.cutouts(size)
	var grip := Edges.grip(size)
	var rim := Edges.RIM
	pad.size = size
	var bottom_gap := maxf(rim * 2.0, grip.y)
	for i in 2:
		var extent := groups[i].get_combined_minimum_size()
		var side_of := grip.x+extent.y*LEAN
		var box := Rect2(Vector2(side_of if i==0 else size.x-side_of-extent.x,size.y-bottom_gap-extent.y),extent)
		groups[i].size = extent
		groups[i].position = Edges.clear(box,holes,size).position
	# Left column: minimap -> street name -> notification stack.
	var side: float = minimap.SIDE
	minimap.position = Edges.clear_round(Rect2(rim,rim,side,side),holes,size).position
	var under := Edges.clear(Rect2(rim,minimap.position.y+side+4,side,30),holes,size)
	whereabouts.place(Vector2(minimap.position.x+side/2,under.position.y),under.position.x)
	var stack_h: float = jobs.TALL + jobs.STACK_PEEK * 2.0
	var cards := Edges.clear(Rect2(rim,under.end.y+14.0,jobs.WIDE,stack_h),holes,size)
	jobs.place(cards)
	if diagnosis:
		diagnosis.position = Vector2(cards.position.x,cards.end.y+GAP)
	# Right column (aligned straight like notifications): clock -> ranking -> pause/settings hexagon.
	var right_margin := rim + 20.0
	var list_top := rim
	if clock:
		var clock_box := Edges.clear(Rect2(size.x-right_margin-clock.WIDE,rim,clock.WIDE,clock.TALL),holes,size)
		clock.place(clock_box.end.x,clock_box.position.y)
		list_top = clock_box.end.y+8.0
	var list := Rect2(size.x-right_margin-ranking.WIDE,list_top,ranking.WIDE,ranking.height_of(10))
	list = Edges.clear(list,holes,size)
	ranking.place(Vector2(list.end.x,list.position.y))
	var pause_box := Edges.clear(Rect2(list.end.x-PAUSE,list.position.y+ranking.height_of(ranking.most())+12.0,PAUSE,PAUSE),holes,size)
	buttons.pause.position = pause_box.position
	buttons.pause.size = Vector2(PAUSE,PAUSE)
	dash.foot = rim * 2.0
	dash.arrange()
	var at := Edges.clear(Rect2(rim+PAUSE*LEAN,rim,190,PAUSE),holes,size).position
	for key in ["street","layer"]:
		if buttons.has(key):
			buttons[key].position = at
			buttons[key].size = Vector2(190,PAUSE)
			at.x += 204
	lay_sheet()
	menu.place(safe)

# What speech balloons must not cover: [area, whether to go to its left or below it].
func busy() -> Array:
	var areas := jobs.busy()+[[ranking.box().grow(8),true],[Rect2(minimap.position,minimap.size+Vector2(0,34)).grow(6),false],
		[buttons.pause.get_global_rect().grow(6),false]]
	if clock:
		areas.append([clock.box().grow(8),false])
	return areas

func open(what: GDScript) -> void:
	super.open(what)
	menu.hide()

func close() -> void:
	super.close()
	# What may have changed there.
	tour.vibrates = Preferences.read("vibration",true)
	tour.refresh_camera_mode()
	tour.quality.apply()
	arrange()

func action(key: String) -> void:
	# On the network only the server starts again, and nobody lets go of the wheel.
	if tour.table and key in ["route","restart"]:
		return
	if key in ["route","view","restart"]:
		shouts.clear()
	match key:
		"back":
			get_tree().paused = false
			Router.leave()
			Router.go(get_tree(),"home")
			return
		"settings":
			open(preload("settings.gd"))
			return
		"route":
			tour.next()
		"restart":
			tour.manual = true
			tour.restart()
		"view":
			tour.aerial = not tour.aerial
		"roads":
			inspection.next()
			return
		"areas","sectors","limits":
			inspection.toggle(key)
			return
		"fps":
			if diagnosis:
				diagnosis.visible = not diagnosis.visible
				Preferences.write("fps",diagnosis.visible)
			return
		"pause":
			if sheet:
				close()
			# The others go on playing: only this car stops.
			if tour.table:
				tour.menu = not tour.menu
			else:
				tour.paused = not tour.paused
			Sound.wake(get_tree()).play("interface/pausa" if tour.paused or tour.menu else "interface/retoma")
	# O mapa completo deve aparecer mesmo ao alternar a vista com a física pausada.
	tour.camera_step(0.0)
	get_tree().paused = tour.paused
	fingers.clear()
	look_fingers.clear()
	map_touches.clear()
	mouse_map_drag = false
	tour.controls.clear()
	tour.hold_brake = false
	tour.force_reverse = false
	tour.reset_look()
	tour.trigger = false
	buttons.pause.queue_redraw()

# What a tool is called now, and whether it is on.
func name_of(key: String) -> String:
	match key:
		"route": return lang.msg("route") if tour.manual else lang.msg("route")+" %d/4" % (tour.route_index+1)
		"restart": return lang.msg("restart" if tour.manual else "manual")
		"roads": return "%s: %s" % [lang.msg("roads"),lang.msg(inspection.NAMES[inspection.mode])]
	return lang.msg(key)

func showing(key: String) -> bool:
	return diagnosis!=null and diagnosis.visible if key=="fps" else inspection.layers[key]

func over_button(pos: Vector2) -> bool:
	if diagnosis and diagnosis.holds(pos):
		return true
	return ["pause","street","layer"].any(func(key): return buttons.has(key) and buttons[key].is_visible_in_tree() and buttons[key].get_global_rect().has_point(pos))

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or Keyboard.matches(event, "drive_pause"):
			back()
			return
		if Keyboard.matches(event, "drive_fps"):
			action("fps")
			return
		if sheet or menu.visible:
			return
		if Keyboard.matches(event, "drive_map"):
			action("view")
			return
		if not tour.paused and not tour.menu:
			if Keyboard.matches(event, "drive_nitro"):
				tour.trigger = true
				return
			if Keyboard.matches(event, "drive_restart"):
				action("restart")
				return
			if Keyboard.matches(event, "drive_accept"):
				tour.work.accept()
				return
			if (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER) and not Keyboard.is_system_mod(event) and jobs.offering():
				tour.work.accept()
				return
			if Keyboard.matches(event, "drive_brake"):
				tour.braked = true
	if sheet or menu.visible:
		return
	var tapped: bool = event is InputEventScreenTouch and event.pressed and not event.canceled
	tapped = tapped or event is InputEventMouseButton and event.device!=InputEvent.DEVICE_ID_EMULATION and event.button_index==MOUSE_BUTTON_LEFT and event.pressed
	if tapped and buttons.pause.is_visible_in_tree() and buttons.pause.get_global_rect().grow(MISS).has_point(event.position):
		action("pause")
		return
	if tapped and jobs.tap(event.position):
		return
	if tour.aerial:
		_map_input(event)
		if tour.paused or not pad.is_visible_in_tree():
			return
		# Enquanto navega o mapa em visão aérea, só envia para os pedais se tocar num botão.
		if event is InputEventScreenTouch and not _on_pedals(event.position):
			return
		if event is InputEventScreenDrag and not fingers.has(event.index):
			return
	if not pad.is_visible_in_tree() or tour.paused:
		return
	if not tour.aerial and tour.hold_brake:
		if event is InputEventScreenTouch:
			if event.pressed and not event.canceled:
				if not over_button(event.position) and not _on_pedals(event.position):
					look_fingers[event.index] = event.position
					return
			elif look_fingers.has(event.index):
				look_fingers.erase(event.index)
				return
		elif event is InputEventScreenDrag and look_fingers.has(event.index):
			var prev_pos: Vector2 = look_fingers[event.index]
			look_fingers[event.index] = event.position
			tour.orbit_camera(event.position - prev_pos)
			return
	if event is InputEventScreenTouch:
		touch(event.index,event.position,event.pressed and not event.canceled)
	elif event is InputEventScreenDrag:
		touch(event.index,event.position,true)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT:
		touch(-1,event.position,event.pressed)

func _on_pedals(pos: Vector2) -> bool:
	return not under(pos).is_empty()

func _map_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			if over_button(event.position):
				return
			if not tour.paused and pad.is_visible_in_tree() and _on_pedals(event.position):
				return
			map_touches[event.index] = event.position
		else:
			map_touches.erase(event.index)
	elif event is InputEventScreenDrag:
		if not map_touches.has(event.index):
			return
		var prev_pos: Vector2 = map_touches[event.index]
		if map_touches.size() == 1:
			map_touches[event.index] = event.position
			tour.pan_map(event.position - prev_pos)
		elif map_touches.size() >= 2:
			var ids := map_touches.keys()
			var other_id: Variant = ids[0] if ids[1] == event.index else ids[1]
			var other_pos: Vector2 = map_touches[other_id]
			var prev_mid := (prev_pos + other_pos) * 0.5
			var prev_dist := prev_pos.distance_to(other_pos)
			var new_pos: Vector2 = event.position
			map_touches[event.index] = new_pos
			var new_mid: Vector2 = (new_pos + other_pos) * 0.5
			var new_dist: float = new_pos.distance_to(other_pos)
			tour.pan_map(new_mid - prev_mid)
			if prev_dist > 12.0 and new_dist > 12.0:
				tour.zoom_map(new_dist / prev_dist, new_mid)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			tour.zoom_map(1.18, event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			tour.zoom_map(1.0 / 1.18, event.position)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and not over_button(event.position) and (tour.paused or not _on_pedals(event.position)):
				mouse_map_drag = true
			elif not event.pressed:
				mouse_map_drag = false
	elif event is InputEventMouseMotion and mouse_map_drag and event.device != InputEvent.DEVICE_ID_EMULATION:
		tour.pan_map(event.relative)

func touch(id: int,pos: Vector2,down: bool) -> void:
	var previous: Array = fingers.get(id,[])
	fingers.erase(id)
	var held := under(pos) if down else []
	if held:
		fingers[id] = held
		if "nitro" in held and not "nitro" in previous:
			tour.trigger = true
	var has_brake := false
	var has_brake2 := false
	var has_reverse := false
	tour.controls.clear()
	for keys: Array in fingers.values():
		for key: String in keys:
			if key=="brake":
				has_brake = true
			elif key=="brake2":
				has_brake2 = true
			elif key=="reverse":
				has_reverse = true
			tour.controls[key.trim_suffix("2")] = true
	tour.force_reverse = has_reverse
	tour.hold_brake = (has_brake != has_brake2) if Controls.chosen()=="default" else (has_brake and not has_reverse)
	if not tour.hold_brake:
		look_fingers.clear()
		tour.reset_look()
	if "brake" in held or "brake2" in held:
		tour.braked = true

# The buttons that a finger here presses: one, or the brake and the arrow beside it.
# Also the bar in the middle, which is the button of nitro.
func under(pos: Vector2) -> Array:
	var held := []
	for side: Array in sides:
		var both := ("brake" in side or "brake2" in side) and ("left" in side or "right" in side)
		for i in side.size():
			var area: Rect2 = buttons[side[i]].get_global_rect().grow(APART/2.0)
			if both:
				area = area.grow_side(SIDE_RIGHT if i==0 else SIDE_LEFT,SHARED)
			if area.has_point(pos):
				held.append(side[i])
	if dash.nitro_area().has_point(pos):
		held.append("nitro")
	return held

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and menu.hud:
		if not tour.paused and not tour.menu:
			action("pause")

# The button of Android that goes back: out of the settings, or into the menu and out of it.
func back() -> void:
	if sheet:
		close()
	elif menu.hud:
		action("pause")

func state_of(net: Node) -> String:
	if not net.online():
		return lang.msg("net_back")
	match net.phase:
		net.Phase.WAITING: return lang.msg("net_waiting") % [net.roster.filter(func(r): return r[1]&1).size(),net.needed]
		net.Phase.LOADING: return lang.msg("net_loading")
		net.Phase.GRID:
			var rem: float = net.left()
			return str(ceili(rem)) if rem <= Match.COUNTDOWN else ""
		net.Phase.OVER: return lang.msg("net_over")
	if net.now-net.began<1200:
		return lang.msg("net_go")
	return ""

func _process(_dt: float) -> void:
	if not menu.hud:
		return
	var stopped: bool = tour.paused or tour.menu
	var clean: bool = not menu.visible and sheet==null and not (results and results.visible)
	buttons.pause.visible = clean
	buttons.street.visible = clean and tour.aerial
	buttons.street.text = lang.msg("street")
	if inspection:
		buttons.layer.visible = clean and tour.aerial
		buttons.layer.text = name_of("roads")
	pad.visible = tour.manual and not stopped
	dash.visible = not (tour.aerial and stopped)
	if tour.table:
		banner.text = "" if results.visible or menu.visible or sheet else state_of(tour.table)
	var kb_on_drive: bool = tour.manual and not stopped and clean
	var kb_left: bool = kb_on_drive and Keyboard.left()
	var kb_right: bool = kb_on_drive and Keyboard.right()
	var kb_brake: bool = kb_on_drive and Keyboard.brake()
	for key: String in PEDALS:
		var kind: String = buttons[key].kind
		var kb_active: bool = (kind == "left" and kb_left) or (kind == "right" and kb_right) or (key == "brake" and kb_brake)
		buttons[key].sync(
			kb_active or fingers.values().any(func(keys): return key in keys),
			tour.car.reversing if kind=="brake" else false
		)

static func _hex_points(center: Vector2, r: float, cut := 0.26) -> PackedVector2Array:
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
