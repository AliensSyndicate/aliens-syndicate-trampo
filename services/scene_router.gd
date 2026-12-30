extends RefCounted
static var unlocked := false
static var play_text := ""
# The match on the network that is being played, or null: see net/client.gd.
static var session: Node
# The match is played on this phone, with made-up players: see net/local_match.gd.
static var simulate := false
# The names of the others in the room just filled, for that match: see scenes/room.gd.
static var room: Array = []

static func leave() -> void:
	simulate = false
	room = []
	if is_instance_valid(session):
		session.quit()
	session = null

static func go(tree: SceneTree, scene: String) -> void:
	if not unlocked:
		scene = "loading"
	tree.change_scene_to_file("res://scenes/%s.tscn" % scene)
