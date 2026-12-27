extends "screen.gd"

func _ready() -> void:
	if not Router.unlocked:
		Router.go.call_deferred(get_tree(),"loading")
		return
	setup()
	panel.alignment = BoxContainer.ALIGNMENT_BEGIN
	panel.add_theme_constant_override("separation",24)
	panel.add_spacer(false).size_flags_vertical = SIZE_SHRINK_BEGIN
	label("test",30)
	button("back",func(): Router.go(get_tree(),"home"))
