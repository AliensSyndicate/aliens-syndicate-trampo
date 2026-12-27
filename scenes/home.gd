extends "screen.gd"

func _ready() -> void:
	if not Router.unlocked:
		Router.go.call_deferred(get_tree(),"loading")
		return
	setup()
	brand()
	var play := button("play",func(): Router.go(get_tree(),"game"))
	if not Router.play_text.is_empty():
		play.text = Router.play_text
