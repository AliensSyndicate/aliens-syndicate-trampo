extends SceneTree
# Turns the movements of the riders into one resource (see rider.py):
#   tools/godot --headless -s art/gente/src/rider_importer.gd -- <dir>
const Cast = preload("res://world/crowd/cast.gd")

func _initialize() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	var head: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir+"/rider.json"))
	var types := Cast.library()
	var riders := []
	for item: Dictionary in head.riders:
		for i in types.size():
			if String(types[i].name)!=item.name:
				continue
			var corners: int = (types[i].meshes[0] as ArrayMesh).surface_get_array_len(0)
			if corners!=int(item.corners):
				push_error("%s: the model changed (%d corners, not %d)"%[item.name,corners,int(item.corners)])
				quit(1)
				return
			riders.append({type=i,clips=item.clips})
	var pack := Resource.new()
	var data := FileAccess.get_file_as_bytes(dir+"/rider.bin")
	var bones := Image.create_from_data(int(head.width),int(head.height),false,Image.FORMAT_RGBAH,data)
	pack.set_meta("riders",riders)
	pack.set_meta("bones",ImageTexture.create_from_image(bones))
	print("riders ",riders.size()," saved ",ResourceSaver.save(pack,"res://world/crowd/rider.res",ResourceSaver.FLAG_COMPRESS))
	quit()
