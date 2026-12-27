extends RefCounted
static var unlocked := false
static var play_text := ""

static func go(tree: SceneTree, scene: String) -> void:
	if not unlocked:
		scene = "loading"
	tree.change_scene_to_file("res://scenes/%s.tscn" % scene)
