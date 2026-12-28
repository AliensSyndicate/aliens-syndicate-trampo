extends SceneTree
# Turns the packed cast into one resource:
#   tools/godot --headless -s art/gente/src/importer.gd -- <pack dir>
const OUT := "res://world/crowd/"

func _initialize() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	var head: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir+"/cast.json"))
	var blob := FileAccess.get_file_as_bytes(dir+"/cast.bin")
	var cut := func(part: Array,unit: int) -> PackedByteArray: return blob.slice(int(part[0]),int(part[0]+part[1]*unit))
	var types := []
	for item: Dictionary in head.types:
		var meshes := []
		for level: Dictionary in item.meshes:
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = cut.call(level.p,4).to_vector3_array()
			arrays[Mesh.ARRAY_NORMAL] = cut.call(level.n,4).to_vector3_array()
			arrays[Mesh.ARRAY_TEX_UV] = cut.call(level.uv,4).to_vector2_array()
			arrays[Mesh.ARRAY_INDEX] = cut.call(level.t,4).to_int32_array()
			var bytes: PackedByteArray = cut.call(level.c,1)
			var paint := PackedColorArray()
			for i in range(0,bytes.size(),4):
				paint.append(Color8(bytes[i],bytes[i+1],bytes[i+2],bytes[i+3]))
			arrays[Mesh.ARRAY_COLOR] = paint
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			meshes.append(mesh)
		types.append({name=item.name,meshes=meshes,look=int(item.look),looks=int(item.looks),height=item.height,clips=item.clips})
	var pack := Resource.new()
	pack.set_meta("types",types)
	var bones := Image.create_from_data(int(head.bones.width),int(head.bones.height),false,Image.FORMAT_RGBAH,cut.call(head.bones.data,2))
	pack.set_meta("bones",ImageTexture.create_from_image(bones))
	var looks := Image.create_from_data(int(head.looks.width),int(head.looks.height),false,Image.FORMAT_RGBA8,cut.call(head.looks.data,1))
	pack.set_meta("looks",ImageTexture.create_from_image(looks))
	print("saved ",ResourceSaver.save(pack,OUT+"cast.res",ResourceSaver.FLAG_COMPRESS))
	quit()
