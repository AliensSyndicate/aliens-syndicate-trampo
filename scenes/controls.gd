extends RefCounted
# Where the buttons of the car go, from left to right: one group for each thumb.
# The game and the picture in the settings both read this table. brake2 is the brake
# again, for the other thumb. Nitro has no button here: it is the bar in the middle.
const Preferences = preload("../services/preferences.gd")
const FIRST := "default"
const LAYOUTS := {
	"default":[["left","brake"],["brake2","right"]],
	"alternative":[["brake","reverse"],["left","right"]],
	"reversed":[["left","right"],["reverse","brake"]],
}

static func chosen() -> String:
	var id := str(Preferences.read("controls",FIRST))
	return id if LAYOUTS.has(id) else FIRST

static func choose(id: String) -> void:
	Preferences.write("controls",id)
