extends RefCounted
var messages: Dictionary

static func language(locale: String) -> String:
	return {"pt":"pt-BR","es":"es"}.get(locale.to_lower().replace("-","_").get_slice("_",0),"en")

# Asking Android for its language takes a while, and the screen asks for a dozen
# texts in every frame: an answer is good for a second.
static var tongue := ""
static var asked := 0
static func current() -> String:
	var now := Time.get_ticks_msec()
	if tongue=="" or now-asked>1000:
		asked = now
		tongue = language(OS.get_locale())
	return tongue

func _init() -> void:
	messages = JSON.parse_string(FileAccess.get_file_as_string("res://localization/messages.json"))

func lines(key: String) -> Array:
	return messages[current()].get(key,messages.en.get(key,[key]))

func msg(key: String) -> String:
	return messages[current()].get(key, messages.en.get(key,key))
