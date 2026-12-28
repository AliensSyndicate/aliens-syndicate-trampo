extends RefCounted
var messages: Dictionary

static func language(locale: String) -> String:
	return {"pt":"pt-BR","es":"es"}.get(locale.to_lower().replace("-","_").get_slice("_",0),"en")

func _init() -> void:
	messages = JSON.parse_string(FileAccess.get_file_as_string("res://localization/messages.json"))

func lines(key: String) -> Array:
	return messages[language(OS.get_locale())].get(key,messages.en.get(key,[key]))

func msg(key: String) -> String:
	return messages[language(OS.get_locale())].get(key, messages.en.get(key,key))
