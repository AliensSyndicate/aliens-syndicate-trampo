extends Control
# The pause. In a match on the network only this car stops: the others go on, and so
# does the clock. Builds of development also have their tools here.
const INK := Color("111529")
const GOLD := Color("ffcc36")
const PALE := Color("b9c0d6")
const PANEL := Color("2b3157")
const TOOLS := ["view","route","roads","areas","sectors","limits","fps","restart"]
var hud: Control
var column := VBoxContainer.new()
var grid := GridContainer.new()
var heading := Label.new()
var note := Label.new()
var caption := Label.new()

func setup(screen: Control,tools: bool) -> void:
	hud = screen
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(column)
	column.add_theme_constant_override("separation",14)
	column.add_child(heading)
	heading.add_theme_font_size_override("font_size",44)
	heading.add_theme_color_override("font_color",GOLD)
	for key in ["resume","settings","leave"]:
		var b: Button = hud.button(key,hud.action.bind({"resume":"pause","leave":"back"}.get(key,key)))
		b.custom_minimum_size = Vector2(340,76)
		b.add_theme_font_size_override("font_size",28)
		b.focus_mode = FOCUS_NONE
		b.reparent(column)
		hud.buttons[key] = b
	column.add_child(note)
	note.add_theme_font_size_override("font_size",19)
	note.add_theme_color_override("font_color",PALE)
	note.visible = hud.tour.table!=null
	if tools:
		add_child(caption)
		caption.add_theme_font_size_override("font_size",19)
		caption.add_theme_color_override("font_color",PALE)
		add_child(grid)
		grid.columns = 2
		grid.add_theme_constant_override("h_separation",12)
		grid.add_theme_constant_override("v_separation",12)
		for key: String in TOOLS:
			# These would change the match, or show what is not part of it.
			if not (hud.tour.table and key in ["route","restart"]):
				grid.add_child(tool(key))
	hide()

# Smaller and darker than what everybody has, and gold while it is on.
func tool(key: String) -> Button:
	var b := Button.new()
	b.toggle_mode = key in ["areas","sectors","limits","fps"]
	b.focus_mode = FOCUS_NONE
	b.custom_minimum_size = Vector2(212,60)
	b.add_theme_font_size_override("font_size",20)
	for state in ["normal","hover","pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = GOLD if state=="pressed" else PANEL
		style.skew = Vector2(0.1,0)
		b.add_theme_stylebox_override(state,style)
	b.add_theme_color_override("font_pressed_color",INK)
	b.pressed.connect(func():
		hud.Sound.wake(get_tree()).play(hud.tone(key))
		hud.action(key))
	hud.buttons[key] = b
	return b

func place(free: Rect2) -> void:
	column.size = column.get_combined_minimum_size()
	grid.size = grid.get_combined_minimum_size()
	var gap := 90.0
	var wide := column.size.x+(gap+grid.size.x if grid.get_child_count()>0 else 0.0)
	column.position = Vector2(free.get_center().x-wide/2,free.get_center().y-column.size.y/2).round()
	grid.position = Vector2(column.position.x+column.size.x+gap,free.get_center().y-grid.size.y/2+14).round()
	caption.position = grid.position-Vector2(0,36)

func _process(_dt: float) -> void:
	var tour: Node3D = hud.tour
	# The map covers it: whoever looks at it comes back to here.
	var open: bool = (tour.paused or tour.menu) and not tour.aerial and hud.sheet==null
	if open and not visible:
		refresh()
	visible = open
	if visible:
		refresh()

func refresh() -> void:
	var words: RefCounted = hud.lang
	heading.text = words.msg("paused")
	note.text = words.msg("net_goes_on")
	for key in ["resume","settings","leave"]:
		hud.buttons[key].text = words.msg(key)
	if grid.get_child_count()==0:
		return
	caption.text = words.msg("tools")
	for key: String in TOOLS:
		var b: Button = hud.buttons.get(key)
		if b:
			b.text = hud.name_of(key)
			if b.toggle_mode:
				b.set_pressed_no_signal(hud.showing(key))

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color(INK,0.74))
