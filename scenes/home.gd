extends "screen.gd"
const Vehicle = preload("../world/vehicle.gd")
var play: Button
var garage: Button

func _ready() -> void:
	if not Router.unlocked:
		Router.go.call_deferred(get_tree(),"loading")
		return
	setup()
	brand()
	play = button("play",enter)
	if not Router.play_text.is_empty():
		play.text = Router.play_text
	var small := []
	garage = button("garage",open.bind(preload("garage.gd")))
	small.append_array([garage,button("settings",open.bind(preload("settings.gd")))])
	for b: Button in small:
		b.custom_minimum_size.y = 64
		b.add_theme_font_size_override("font_size",24)
	name_vehicle()

func name_vehicle() -> void:
	garage.text = lang.msg("garage") % lang.msg("vehicle_"+Vehicle.chosen().id)

func close() -> void:
	super.close()
	name_vehicle()

func layout() -> void:
	super.layout()
	lay_sheet()

# Building the street holds the screen for a moment: say so before it starts.
func enter() -> void:
	# There is one game: a match. With a server it is on the network.
	if not Env.MATCHES.is_empty():
		open(preload("lobby.gd"))
		return
	Router.simulate = true
	play.mouse_filter = MOUSE_FILTER_IGNORE
	play.text = lang.msg("loading")
	await get_tree().process_frame
	await get_tree().process_frame
	Router.go(get_tree(),"game")
