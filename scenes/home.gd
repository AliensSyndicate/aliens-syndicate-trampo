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
	if Env.MATCHES.is_empty():
		small.append(button("online",open.bind(preload("lobby.gd"))))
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

# There is one game: a match. Its room fills up first.
func enter() -> void:
	# With a server it is on the network.
	open(preload("room.gd") if Env.MATCHES.is_empty() else preload("lobby.gd"))
