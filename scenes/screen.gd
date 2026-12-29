extends Control
const Router = preload("../services/scene_router.gd")
const Env = preload("../services/environment.gd")
const Sound = preload("../audio/sound.gd")
const GOLD := Color("ffcc36")
var lang := preload("../services/localization_service.gd").new()
var panel := VBoxContainer.new()
# Part of the screen free of cutouts.
var safe := Rect2()
# What is open over this screen, as the settings, and the button that closes it.
var sheet: Control
var leave: Button

func setup() -> void:
	Sound.wake(get_tree())
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_theme_constant_override("separation", 16)
	resized.connect(layout)
	layout()

func layout() -> void:
	safe = Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		var area := DisplayServer.get_display_safe_area()
		var scale_factor := size / Vector2(DisplayServer.window_get_size())
		safe = Rect2(Vector2(area.position)*scale_factor, Vector2(area.size)*scale_factor)
	panel.position = safe.position + Vector2(safe.size.x*0.07,0)
	panel.size = Vector2(minf(500,safe.size.x*0.46),safe.size.y)
	queue_redraw()

func open(what: GDScript) -> void:
	sheet = what.new()
	add_child(sheet)
	sheet.setup(self)
	leave = button("back",close)
	leave.custom_minimum_size = Vector2(170,64)
	leave.add_theme_font_size_override("font_size",24)
	leave.reparent(sheet)
	layout()

func close() -> void:
	sheet.queue_free()
	sheet = null

# Where what is open goes, and its button.
func lay_sheet() -> void:
	if sheet:
		sheet.safe = safe.grow_individual(-24,0,-24,0)
		leave.position = safe.position+Vector2(24,18)
		sheet.layout()

# The button of Android that goes back: it closes what is open, then this screen.
func back() -> void:
	if sheet:
		close()
	else:
		get_tree().quit()

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_GO_BACK_REQUEST:
		back()

func label(key: String, pixels: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = lang.msg(key)
	l.add_theme_font_size_override("font_size",pixels)
	l.add_theme_color_override("font_color",color)
	panel.add_child(l)
	return l

func button(key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = lang.msg(key)
	b.custom_minimum_size = Vector2(300,88)
	b.size_flags_horizontal = SIZE_SHRINK_BEGIN
	b.add_theme_font_size_override("font_size",32)
	for state in ["normal","hover","pressed","focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = GOLD if state == "normal" else Color("ffe690")
		style.skew = Vector2(0.1,0)
		if state == "focus":
			style.draw_center = false
		b.add_theme_stylebox_override(state,style)
		b.add_theme_color_override("font_color" if state == "normal" else "font_"+state+"_color",Color("111529"))
	b.pressed.connect(func(): Sound.wake(get_tree()).play(tone(key)))
	b.pressed.connect(action)
	panel.add_child(b)
	return b

# Which sound a button makes.
func tone(key: String) -> String:
	return {"play":"interface/confirma","back":"interface/volta","route":"interface/alterna","view":"interface/alterna","pause":""}.get(key,"interface/toque")

func brand() -> void:
	if Env.development():
		label("demo",19,GOLD)
	var title := label("brand",102)
	var font := FontVariation.new()
	font.base_font = title.get_theme_default_font()
	font.variation_embolden = 1.4
	font.variation_transform = Transform2D(Vector2.RIGHT,Vector2(-0.16,1),Vector2.ZERO)
	title.add_theme_font_override("font",font)

func _draw() -> void:
	if name == "HUD":
		return
	var w := size.x
	var h := size.y
	draw_rect(Rect2(0,0,w,h),Color("111529"))
	var sun := Vector2(w*0.78,h*0.43)
	draw_circle(sun,h*0.29,Color("ff724b"))
	for i in range(6):
		draw_rect(Rect2(sun.x-h*0.31,sun.y+i*24,h*0.62,3+i*2),Color("111529"))
	for layer in range(2):
		for i in range(23):
			var x := w*(0.48+i*0.025)
			var top := h*(0.64-absf(sin(i*13.73+layer))*0.31+layer*0.12)
			draw_rect(Rect2(x,top,w*0.026,h-top),Color("39385b") if layer==0 else Color("1d2039"))
			for j in range(4):
				if (i+j)%3 == 0:
					draw_rect(Rect2(x+5,top+10+j*14,9,4),GOLD)
	var van := Vector2(sun.x,h*0.68)
	draw_colored_polygon([van,Vector2(w,h*0.83),size,Vector2(w*0.36,h)],Color("0a1020"))
	for x in [0.42,0.95]:
		draw_colored_polygon([van,Vector2(w*x,h),Vector2(w*(x+0.03),h)],GOLD)
	for i in range(1,5):
		var t := i*i/16.0
		draw_line(van+Vector2(-50,230)*t,van+Vector2(-50,230)*t*0.68,Color.WHITE,14*t)
