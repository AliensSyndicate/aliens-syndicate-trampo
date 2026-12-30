extends Control
# The room of a match, between "Play" and the street: a picture over all the screen, the
# players coming in one by one in the middle and, once it is full, the match. The wait has
# no clock. Today the others are made up: see net/local_match.gd, which takes their names
# from here. The pictures are whatever is in the folder, one after the other: to change
# them, change the files.
const Router = preload("../services/scene_router.gd")
const Names = preload("../net/names.gd")
const Match = preload("../net/match.gd")
const Sheet = preload("sheet.gd")
const Pedal = preload("pedal.gd")
const Preferences = preload("../services/preferences.gd")
const PICTURES := "res://scenes/wallpapers/"
const NIGHT := Color("111529")
const CARD := Color(0.07,0.08,0.16,0.84)
const SEAT := Vector2(360,62)
const GAP := 14.0
# Seconds to make the room, at most between two players, and to read that it is full.
const MAKING := 0.8
const APART := 0.55
const FULL := 0.9
var lang: RefCounted
var screen: Control
var safe := Rect2()
var font := FontVariation.new()
var random := RandomNumberGenerator.new()
var names: Array = []
# How many are in, this player included: none while the room is being made.
var there := 0
var wait := MAKING
var leaving := false
var picture: Texture2D

func setup(over: Control) -> void:
	screen = over
	lang = over.lang
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.75
	random.randomize()
	names = Names.draw(Match.SEATS-1,random)
	var files := Array(ResourceLoader.list_directory(PICTURES))
	if files:
		# The next one each time a room is made.
		var turn := int(Preferences.read("wallpaper",0))
		picture = load(PICTURES+files[turn%files.size()])
		Preferences.write("wallpaper",(turn+1)%files.size())

func full() -> bool:
	return there>=Match.SEATS

func _process(dt: float) -> void:
	if leaving:
		return
	wait -= dt
	if wait>0:
		return
	if full():
		enter()
		return
	there += 1
	wait = FULL if full() else random.randf_range(APART*0.4,APART)
	queue_redraw()

# Building the street holds the screen for a moment: say so before it starts.
func enter() -> void:
	leaving = true
	screen.leave.hide()
	queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	Router.simulate = true
	Router.room = names
	Router.go(get_tree(),"game")

# While the room fills up the way out says what it does, and is in the thumb's reach.
func layout() -> void:
	if screen.leave:
		screen.leave.text = lang.msg("give_up")
		screen.leave.custom_minimum_size = Vector2(260,80)
		screen.leave.size = screen.leave.custom_minimum_size
		screen.leave.position = safe.end-screen.leave.size-Vector2(32,24)
	queue_redraw()

func words() -> String:
	if leaving:
		return lang.msg("net_loading")
	return lang.msg("room_full" if full() else "room_creating")

func line(at: Vector2,said: String,pixels: int,color: Color,wide: float,align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	draw_string(font,(at+Vector2(0,font.get_ascent(pixels))).round(),said,align,wide,pixels,color)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),NIGHT)
	if picture:
		# Over all the screen, cut where the shapes differ.
		var fit := picture.get_size()*maxf(size.x/picture.get_width(),size.y/picture.get_height())
		draw_texture_rect(picture,Rect2((size-fit)/2,fit),false)
	# Darker towards the bottom, where the words are.
	draw_polygon(PackedVector2Array([Vector2(0,size.y*0.6),Vector2(size.x,size.y*0.6),size,Vector2(0,size.y)]),
		PackedColorArray([Color(NIGHT,0),Color(NIGHT,0),Color(NIGHT,0.85),Color(NIGHT,0.85)]))
	var rows := ceili(Match.SEATS/2.0)
	var from := safe.get_center()-Vector2(SEAT.x+GAP/2,(rows*(SEAT.y+GAP)-GAP)/2)
	var plate := StyleBoxFlat.new()
	plate.set_corner_radius_all(16)
	plate.bg_color = CARD
	# Only those who are in: each has its place from the start, so none moves.
	for k in there:
		var at := from+Vector2(int(k/rows)*(SEAT.x+GAP),(k%rows)*(SEAT.y+GAP))
		draw_style_box(plate,Rect2(at,SEAT))
		# The same color that the player will have on the map and in the ranking.
		var centre := at+Vector2(34,SEAT.y/2)
		draw_colored_polygon(Pedal.hex_points(centre,23),Sheet.CREW[k])
		line(centre+Vector2(-23,-13),str(k+1),19,NIGHT,46)
		var said: String = lang.msg("result_you") if k==0 else names[k-1]
		line(at+Vector2(70,16),said,23,Color.WHITE,SEAT.x-84,HORIZONTAL_ALIGNMENT_LEFT)
	var foot := Vector2(safe.position.x+32,safe.end.y-64)
	draw_string_outline(font,(foot+Vector2(0,font.get_ascent(30))).round(),words(),HORIZONTAL_ALIGNMENT_LEFT,-1,30,6,NIGHT)
	line(foot,words(),30,Color.WHITE,-1,HORIZONTAL_ALIGNMENT_LEFT)
