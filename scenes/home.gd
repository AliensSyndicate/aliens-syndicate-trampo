extends "screen.gd"
var play: Button

func _ready() -> void:
	if not Router.unlocked:
		Router.go.call_deferred(get_tree(),"loading")
		return
	setup()
	brand()
	play = button("play",enter)
	if not Router.play_text.is_empty():
		play.text = Router.play_text

# Building the street holds the screen for a moment: say so before it starts.
func enter() -> void:
	play.mouse_filter = MOUSE_FILTER_IGNORE
	play.text = lang.msg("loading")
	await get_tree().process_frame
	await get_tree().process_frame
	Router.go(get_tree(),"game")
