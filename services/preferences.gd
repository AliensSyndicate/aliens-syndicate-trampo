extends RefCounted
# What the player chose in this device. None of it is sent anywhere.
# Tests point this somewhere else, so that they never touch what the player chose.
static var place := "user://preferences.cfg"

static func read(key: String,otherwise: Variant) -> Variant:
	var file := ConfigFile.new()
	file.load(place)
	return file.get_value("player",key,otherwise)

static func write(key: String,value: Variant) -> void:
	var file := ConfigFile.new()
	file.load(place)
	file.set_value("player",key,value)
	file.save(place)
