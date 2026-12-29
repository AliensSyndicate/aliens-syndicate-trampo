extends "screen.gd"

@onready var tour := $"../Tour"
var buttons := {}
var fingers := {}
var map_touches := {}
var mouse_map_drag := false
var speed: Label
var shouts := preload("shouts.gd").new()
var pad := HBoxContainer.new()
var minimap := preload("minimap.gd").new()
var jobs := preload("jobs.gd").new()
# Debug builds only: the road network over the picture, or as a plan.
var inspection: Control
# The same: what each frame costs.
var diagnosis: Control
# Keeps the buttons of the top clear of the map.
var corner := Control.new()
const RIM := 14.0

func _ready() -> void:
	if not Router.unlocked:
		Router.go.call_deferred(get_tree(),"loading")
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(minimap)
	minimap.setup(tour)
	add_child(shouts)
	if OS.is_debug_build():
		inspection = preload("inspection.gd").new()
		add_child(inspection)
	setup()
	if inspection:
		inspection.setup(lang,tour)
	if tour.metrics:
		diagnosis = preload("diagnosis.gd").new()
		add_child(diagnosis)
		diagnosis.setup(lang,tour)
	shouts.setup(lang,tour)
	add_child(jobs)
	jobs.setup(lang,tour,minimap)
	shouts.taken = jobs.busy
	panel.alignment = BoxContainer.ALIGNMENT_BEGIN
	var row := HBoxContainer.new()
	panel.add_child(Control.new())
	panel.add_child(row)
	row.add_theme_constant_override("separation",12)
	row.add_child(corner)
	for key in ["back","route","view","restart","pause"]+(["roads"] if inspection else []):
		var b := button(key,action.bind(key))
		b.custom_minimum_size = Vector2(146,64)
		b.add_theme_font_size_override("font_size",23)
		b.reparent(row)
		buttons[key] = b
	row.add_spacer(false)
	speed = label("speed",30)
	speed.text = lang.msg("speed") % 0
	speed.add_theme_color_override("font_outline_color",Color.BLACK)
	speed.add_theme_constant_override("outline_size",7)
	speed.reparent(row)
	panel.add_spacer(false)
	panel.add_child(pad)
	pad.add_theme_constant_override("separation",18)
	var pedals := VBoxContainer.new()
	pedals.add_theme_constant_override("separation",16)
	pad.add_child(pedals)
	pad.add_spacer(false)
	for key in ["nitro","brake","left","right"]:
		var b := button(key,func(): pass)
		b.custom_minimum_size = Vector2(166,120)
		b.add_theme_font_size_override("font_size",46 if key in ["left","right"] else 28)
		b.reparent(pedals if key in ["nitro","brake"] else pad)
		b.size_flags_vertical = Control.SIZE_SHRINK_END
		if key == "nitro":
			b.custom_minimum_size = Vector2(166,82)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.focus_mode = Control.FOCUS_NONE
		buttons[key] = b
	panel.add_child(Control.new())
	layout()

func layout() -> void:
	super.layout()
	panel.size.x = size.x-2*panel.position.x
	minimap.position = safe.position+Vector2(RIM,RIM)
	if diagnosis:
		diagnosis.position = minimap.position+Vector2(0,minimap.SIDE+8)
	jobs.place(Rect2(safe.position,Vector2(panel.position.x+panel.size.x-safe.position.x,safe.size.y)))
	corner.custom_minimum_size.x = maxf(0,minimap.position.x+minimap.SIDE-panel.position.x)

func action(key: String) -> void:
	if key in ["route","view","restart"]:
		shouts.clear()
	match key:
		"back":
			get_tree().paused = false
			Router.go(get_tree(),"home")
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
		"pause":
			tour.paused = not tour.paused
			Sound.wake(get_tree()).play("interface/pausa" if tour.paused else "interface/retoma")
	# O mapa completo deve aparecer mesmo ao alternar a vista com a física pausada.
	tour.camera_step(0.0)
	get_tree().paused = tour.paused
	fingers.clear()
	map_touches.clear()
	mouse_map_drag = false
	tour.controls.clear()
	tour.trigger = false

func _on_top_bar(pos: Vector2) -> bool:
	if diagnosis and diagnosis.holds(pos):
		return true
	for key in ["back","route","view","restart","pause","roads"]:
		var b: Button = buttons.get(key)
		if b and b.visible and b.get_global_rect().has_point(pos):
			return true
	return false

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE: tour.trigger = true
			KEY_P: action("pause")
			KEY_R: action("restart")
			KEY_E: tour.work.accept()
	var tapped: bool = event is InputEventScreenTouch and event.pressed and not event.canceled
	tapped = tapped or event is InputEventMouseButton and event.device!=InputEvent.DEVICE_ID_EMULATION and event.button_index==MOUSE_BUTTON_LEFT and event.pressed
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
	if event is InputEventScreenTouch:
		touch(event.index,event.position,event.pressed and not event.canceled)
	elif event is InputEventScreenDrag:
		touch(event.index,event.position,true)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT:
		touch(-1,event.position,event.pressed)

func _on_pedals(pos: Vector2) -> bool:
	for key in ["left","right","brake","nitro"]:
		var b: Button = buttons[key]
		if b.visible and b.get_global_rect().has_point(pos):
			return true
	return false

func _map_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			if _on_top_bar(event.position):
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
			if event.pressed and not _on_top_bar(event.position) and (tour.paused or not _on_pedals(event.position)):
				mouse_map_drag = true
			elif not event.pressed:
				mouse_map_drag = false
	elif event is InputEventMouseMotion and mouse_map_drag and event.device != InputEvent.DEVICE_ID_EMULATION:
		tour.pan_map(event.relative)

func touch(id: int,pos: Vector2,down: bool) -> void:
	var previous: String = fingers.get(id,"")
	fingers.erase(id)
	if down:
		for key in ["left","right","brake","nitro"]:
			var b: Button = buttons[key]
			if b.visible and b.get_global_rect().has_point(pos):
				fingers[id] = key
				if key == "nitro" and previous != key:
					tour.trigger = true
	tour.controls.clear()
	for key in fingers.values():
		tour.controls[key] = true

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		if not tour.paused:
			action("pause")

func _process(_dt: float) -> void:
	if not speed:
		return
	speed.text = lang.msg("speed") % roundi(tour.car.speed*3.6)
	buttons.brake.text = lang.msg("reverse" if tour.car.reversing else "brake")
	buttons.route.text = lang.msg("route") if tour.manual else lang.msg("route")+" %d/4" % (tour.route_index+1)
	if inspection:
		buttons.roads.visible = tour.aerial or inspection.mode>0
		buttons.roads.text = lang.msg("roads")
	buttons.view.text = lang.msg("street" if tour.aerial else "view")
	buttons.pause.text = lang.msg("resume" if tour.paused else "pause")
	buttons.restart.text = lang.msg("restart" if tour.manual else "manual")
	pad.visible = tour.manual and not tour.paused
	var timer: float = maxf(tour.car.boost,tour.car.cooldown)
	buttons.nitro.text = lang.msg("nitro") if timer<=0 else lang.msg("seconds") % ceili(timer)
	for key in ["left","right","brake","nitro"]:
		buttons[key].modulate = Color("67edff") if tour.controls.has(key) or (key=="nitro" and tour.car.boost>0) else Color.WHITE
