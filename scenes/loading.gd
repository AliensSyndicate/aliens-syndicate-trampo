extends "screen.gd"
var message: Label
var bar := ProgressBar.new()
var retry: Button
var shop: Button
var url := ""

func _ready() -> void:
	if OS.has_feature("dedicated_server") or "--server" in OS.get_cmdline_user_args():
		get_tree().change_scene_to_file.call_deferred("res://net/server.tscn")
		return
	Router.unlocked = false
	setup()
	brand()
	message = label("db",24)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(bar)
	retry = button("retry", start)
	shop = button("store", func(): OS.shell_open(url))
	start()

func start() -> void:
	retry.hide()
	shop.hide()
	bar.value = 0
	message.text = lang.msg("db")
	await get_tree().process_frame
	var boot := preload("../services/bootstrap.gd").new()
	boot.status.connect(func(key: String, value: float):
		message.text = lang.msg(key)
		bar.value = value*100)
	var source := preload("../services/storage.gd").new()
	source.host = self
	var error := await boot.run(source, Env.prefix())
	if error != "":
		message.text = lang.msg(error)
		url = boot.store
		shop.visible = url != ""
		retry.show()
		return
	Router.play_text = boot.play_text
	Router.unlocked = true
	Router.go(get_tree(),"home")
