extends Control
# What the player may change about the game. Everything stays in this device.
# It opens over any screen made from screen.gd.
const Controls = preload("controls.gd")
const Preferences = preload("../services/preferences.gd")
const Profile = preload("../world/view/profile.gd")
const GOLD := Color("ffcc36")
const NIGHT := Color("111529")
const CARD := Color("232846")
# Google Play asks for the policy inside the game too, not only on the store page.
const POLICY := "https://aliens-syndicate-docs.web.app/apps/trampo/policy"
var lang: RefCounted
var cards := {}
var graphics: Button
var vibration: Button
var camera: Button
var privacy: Button
var title := Label.new()
var safe := Rect2()

# A layout, drawn as it will be on the screen.
class Card:
	extends Button
	var sides: Array
	var on := false
	var caption := ""
	var words := {}

	func _draw() -> void:
		var font := get_theme_default_font()
		draw_rect(Rect2(Vector2.ZERO,size),CARD)
		draw_rect(Rect2(Vector2.ZERO,size),GOLD if on else Color("3a4068"),false,5 if on else 2)
		draw_string(font,Vector2(18,40),caption,HORIZONTAL_ALIGNMENT_LEFT,size.x-36,26,GOLD if on else Color.WHITE)
		var phone := Rect2(18,60,size.x-36,size.y-78)
		draw_rect(phone,Color("0c0f1c"))
		var far := phone.position+phone.size*Vector2(0.5,0.18)
		draw_colored_polygon([far-Vector2(8,0),far+Vector2(8,0),phone.position+phone.size*Vector2(0.68,1),phone.position+phone.size*Vector2(0.32,1)],Color("2b3152"))
		var key := Vector2(phone.size.x*0.145,phone.size.y*0.3)
		for i in 2:
			for k in sides[i].size():
				var x: float = 12+k*(key.x+6) if i==0 else phone.size.x-6-(sides[i].size()-k)*(key.x+6)
				var at := phone.position+Vector2(x,phone.size.y-key.y-12)
				draw_rect(Rect2(at,key),GOLD)
				var name_of: String = sides[i][k].trim_suffix("2")
				var pixels := 24 if name_of in ["left","right"] else (12 if words[name_of].length()>5 else 15)
				draw_string(font,at+Vector2(0,key.y/2+pixels*0.36),words[name_of],HORIZONTAL_ALIGNMENT_CENTER,key.x,pixels,NIGHT)
		var bar := Rect2(phone.position+Vector2((phone.size.x-key.x)/2,phone.size.y-key.y*0.6-12),Vector2(key.x,key.y*0.6))
		draw_rect(bar,GOLD)
		draw_string(font,bar.position+Vector2(0,bar.size.y/2+16*0.36),words.nitro,HORIZONTAL_ALIGNMENT_CENTER,key.x,16,NIGHT)

func setup(screen: Control) -> void:
	lang = screen.lang
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(title)
	title.text = lang.msg("controls")
	title.add_theme_font_size_override("font_size",26)
	for id: String in Controls.LAYOUTS:
		var card := Card.new()
		card.sides = Controls.LAYOUTS[id]
		card.caption = lang.msg("controls_"+id)
		for key in ["left","right","brake","reverse","nitro"]:
			card.words[key] = lang.msg(key)
		card.flat = true
		card.focus_mode = FOCUS_NONE
		card.pressed.connect(take.bind(id))
		add_child(card)
		cards[id] = card
	graphics = screen.button("graphics",func():
		Profile.next()
		mark())
	vibration = screen.button("vibration",func():
		Preferences.write("vibration",not Preferences.read("vibration",true))
		if Preferences.read("vibration",true):
			Input.vibrate_handheld(60)
		mark())
	camera = screen.button("camera",func():
		var cur := str(Preferences.read("camera","default"))
		Preferences.write("camera","close" if cur=="default" else "default")
		mark())
	privacy = screen.button("privacy",func(): OS.shell_open(POLICY))
	for b: Button in [graphics,vibration,camera,privacy]:
		b.custom_minimum_size = Vector2(260,64)
		b.add_theme_font_size_override("font_size",22)
		b.reparent(self)
	mark()

func take(id: String) -> void:
	Controls.choose(id)
	mark()

func mark() -> void:
	var id := Controls.chosen()
	for name_of: String in cards:
		cards[name_of].on = name_of==id
		cards[name_of].queue_redraw()
	Profile.open()
	graphics.text = lang.msg("graphics") % lang.msg("graphics_"+Profile.current)
	vibration.text = lang.msg("vibration") % lang.msg("on" if Preferences.read("vibration",true) else "off")
	var cam := str(Preferences.read("camera","default"))
	camera.text = lang.msg("camera") % lang.msg("camera_"+(cam if cam in ["default","close"] else "default"))

func layout() -> void:
	if safe.size==Vector2.ZERO:
		return
	var gap := 20.0
	var many := cards.size()
	var wide := minf((safe.size.x-gap*(many-1))/many,560)
	var from := safe.position.x+(safe.size.x-wide*many-gap*(many-1))/2
	var tall := minf(safe.size.y-96-44-64-48,360)
	title.position = Vector2(from,safe.position.y+100)
	for i in cards.size():
		var card: Card = cards.values()[i]
		card.position = Vector2(from+i*(wide+gap),safe.position.y+144)
		card.size = Vector2(wide,tall)
	var row := minf((wide*many+gap*(many-1)-16-gap*3)/4,320)
	for i in 4:
		var b: Button = [graphics,vibration,camera,privacy][i]
		b.position = Vector2(from+8+i*(row+gap),safe.position.y+144+tall+24)
		b.size = Vector2(row,64)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),NIGHT)
