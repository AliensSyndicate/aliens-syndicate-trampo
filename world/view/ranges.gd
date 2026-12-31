extends Resource
# Up to how many metres from the camera each kind of thing keeps each level of detail:
# where level 0 ends, where level 1 ends and so on. After the last number comes the
# simplest level. To change them, edit ranges.tres in the inspector. The graphics
# profile multiplies all of them (see lod in profile.gd).
# Where vehicles, people, animals and obstacles stop being drawn is not here: that is
# a rule of the match, the same for everybody (Traffic.GONE, Cast.RANGE, Traffic.REACH).
const HERE := "res://world/view/ranges.tres"
# Distant version of a square of the city, with the storeys of each wall in one face.
@export var building := PackedFloat32Array([800])
@export var vehicle := PackedFloat32Array([35,80,150])
@export var person := PackedFloat32Array([18,46])
@export var animal := PackedFloat32Array([12,32])
# The model, then a card.
@export var tree := PackedFloat32Array([130])
@export var post := PackedFloat32Array([96])
@export var small := PackedFloat32Array([96])
# Pieces of what was broken: nothing after this.
@export var fragment := PackedFloat32Array([120])
static var shared: Resource

static func open() -> Resource:
	if not shared:
		shared = load(HERE)
	return shared

# The engine picks the level of a mesh by the size on the screen of the detail that
# it loses. This is the size that makes it change at so many metres, with the view of
# the player's camera on a screen 2280 pixels wide. On a smaller one it is sooner.
const WIDE := 2280.0
const VIEW := 2.34

static func edge(metres: float) -> float:
	return metres*VIEW/WIDE
