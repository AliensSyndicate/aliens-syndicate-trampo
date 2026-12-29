extends RefCounted
# Where the four buttons of the car go, from left to right: one group for each thumb.
# The game and the picture in the settings both read this table.
const Preferences = preload("../services/preferences.gd")
const FIRST := "default"
const LAYOUTS := {
	"default":[["left","brake"],["nitro","right"]],
	"alternative":[["brake","nitro"],["left","right"]],
}

static func chosen() -> String:
	var id := str(Preferences.read("controls",FIRST))
	return id if LAYOUTS.has(id) else FIRST

static func choose(id: String) -> void:
	Preferences.write("controls",id)
