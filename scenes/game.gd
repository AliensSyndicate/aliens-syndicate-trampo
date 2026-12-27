extends "screen.gd"

@onready var tour := $"../Tour"
var buttons := {}
var fingers := {}
var speed: Label
var pad := HBoxContainer.new()

func _ready() -> void:
	if not Router.unlocked:
		Router.go.call_deferred(get_tree(),"loading")
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	setup()
	panel.alignment = BoxContainer.ALIGNMENT_BEGIN
	var row := HBoxContainer.new()
	panel.add_child(Control.new())
	panel.add_child(row)
	row.add_theme_constant_override("separation",12)
	for key in ["back","route","view","restart","pause"]:
		var b := button(key,action.bind(key))
		b.custom_minimum_size = Vector2(155,64)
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

func action(key: String) -> void:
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
		"pause":
			tour.paused = not tour.paused
	get_tree().paused = tour.paused
	fingers.clear()
	tour.controls.clear()
	tour.trigger = false

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE: tour.trigger = true
			KEY_P: action("pause")
			KEY_R: action("restart")
	if not pad.is_visible_in_tree() or tour.paused:
		return
	if event is InputEventScreenTouch:
		touch(event.index,event.position,event.pressed and not event.canceled)
	elif event is InputEventScreenDrag:
		touch(event.index,event.position,true)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT:
		touch(-1,event.position,event.pressed)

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
	buttons.view.text = lang.msg("street" if tour.aerial else "view")
	buttons.pause.text = lang.msg("resume" if tour.paused else "pause")
	buttons.restart.text = lang.msg("restart" if tour.manual else "manual")
	pad.visible = tour.manual and not tour.paused
	var timer: float = maxf(tour.car.boost,tour.car.cooldown)
	buttons.nitro.text = lang.msg("nitro") if timer<=0 else lang.msg("seconds") % ceili(timer)
	for key in ["left","right","brake","nitro"]:
		buttons[key].modulate = Color("67edff") if tour.controls.has(key) or (key=="nitro" and tour.car.boost>0) else Color.WHITE
