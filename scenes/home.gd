extends "screen.gd"
const Profile = preload("../world/view/profile.gd")
var play: Button
var graphics: Button

func _ready() -> void:
	if not Router.unlocked:
		Router.go.call_deferred(get_tree(),"loading")
		return
	setup()
	brand()
	play = button("play",enter)
	if not Router.play_text.is_empty():
		play.text = Router.play_text
	graphics = button("graphics",func():
		Profile.next()
		name_profile())
	graphics.custom_minimum_size.y = 64
	graphics.add_theme_font_size_override("font_size",24)
	name_profile()

func name_profile() -> void:
	Profile.open()
	graphics.text = lang.msg("graphics") % lang.msg("graphics_"+Profile.current)

# Building the street holds the screen for a moment: say so before it starts.
func enter() -> void:
	play.mouse_filter = MOUSE_FILTER_IGNORE
	play.text = lang.msg("loading")
	await get_tree().process_frame
	await get_tree().process_frame
	Router.go(get_tree(),"game")
