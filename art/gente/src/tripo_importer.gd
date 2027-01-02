extends SceneTree
# Puts the animals made by tripo_animals.py in the cast, in place of any it had:
#   tools/godot --headless -s art/gente/src/tripo_importer.gd -- <dir>
#   tools/godot --headless --import
const OUT := "res://world/crowd/"
const OLD := ["dog","pup","cat","pigeon"]
# The beasts have the layers after the people, one each, four pages of 512 per layer.
const LAYER := 24
const SIZE := 1024
const ACROSS := 6
const ROWS := 2048

func _initialize() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	var head: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir+"/animals.json"))
	var blob := FileAccess.get_file_as_bytes(dir+"/animals.bin")
	var cut := func(part: Array,unit: int) -> PackedByteArray: return blob.slice(int(part[0]),int(part[0]+part[1]*unit))
	var pack: Resource = ResourceLoader.load(OUT+"cast.res","",ResourceLoader.CACHE_MODE_IGNORE)
	var types: Array = pack.get_meta("types")
	var at := -1
	for i in types.size():
		if types[i].name=="dog":
			at = i
			break
	assert(at==LAYER and types.slice(0,at).all(func(t): return not t.name in OLD))
	# The people's frames and looks stay as they are; what comes after them is replaced.
	var first := 1<<30
	for clip: Array in types[at].clips.values():
		first = mini(first,int(clip[0]))
	var look: int = types[at].look
	types = types.slice(0,at)
	var bones: Image = (pack.get_meta("bones") as ImageTexture).get_image()
	var step: int = head.step
	var old := bones.get_data()
	var fresh: PackedByteArray = cut.call(head.frames,2)
	var line := step*8
	var count := first+fresh.size()/line
	var columns := ceili(count/float(ROWS))
	var data := PackedByteArray()
	data.resize(columns*step*ROWS*8)
	for f in count:
		var from := old if f<first else fresh
		var src := ((f/ROWS)*step+(f%ROWS)*bones.get_width())*8 if f<first else (f-first)*line
		var dst := ((f/ROWS)*step+(f%ROWS)*columns*step)*8
		for b in line:
			data[dst+b] = from[src+b]
	var looks: Image = (pack.get_meta("looks") as ImageTexture).get_image()
	var table := looks.get_data().slice(0,look*24*4)
	var pages := Image.load_from_file(ProjectSettings.globalize_path(OUT+"pages.png"))
	pages.convert(Image.FORMAT_RGBA8)
	var size: int = head.page
	var k := 0
	for item: Dictionary in head.types:
		var layer := LAYER+k/4
		var quad := Vector2i(k%2,(k%4)/2)
		var page := Image.create_from_data(size,size,false,Image.FORMAT_RGBA8,cut.call(item.page,1))
		pages.blit_rect(page,Rect2i(0,0,size,size),Vector2i(layer%ACROSS,layer/ACROSS)*SIZE+quad*size)
		var meshes := []
		for level: Dictionary in item.meshes:
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = cut.call(level.p,4).to_vector3_array()
			arrays[Mesh.ARRAY_NORMAL] = cut.call(level.n,4).to_vector3_array()
			var uv: PackedVector2Array = cut.call(level.uv,4).to_vector2_array()
			for i in uv.size():
				uv[i] = uv[i]*0.5+Vector2(quad)*0.5
			arrays[Mesh.ARRAY_TEX_UV] = uv
			arrays[Mesh.ARRAY_INDEX] = cut.call(level.t,4).to_int32_array()
			var bytes: PackedByteArray = cut.call(level.c,1)
			var paint := PackedColorArray()
			for i in range(0,bytes.size(),4):
				paint.append(Color8(bytes[i],bytes[i+1],bytes[i+2],bytes[i+3]))
			arrays[Mesh.ARRAY_COLOR] = paint
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			meshes.append(mesh)
		var clips := {}
		for clip: String in item.clips:
			var c: Array = item.clips[clip]
			# All of them real numbers, as the crowd divides one by another.
			clips[clip] = [float(first+c[0]),float(c[1]),float(c[2]),float(c[3]),float(c[4])]
		types.append({name=item.name,meshes=meshes,look=look+k,looks=1,height=item.height,clips=clips})
		var row := PackedByteArray()
		row.resize(24*4)
		row.fill(255)
		row[3] = layer
		table.append_array(row)
		k += 1
	pack.set_meta("types",types)
	pack.set_meta("bones",ImageTexture.create_from_image(Image.create_from_data(columns*step,ROWS,false,Image.FORMAT_RGBAH,data)))
	pack.set_meta("looks",ImageTexture.create_from_image(Image.create_from_data(24,table.size()/96,false,Image.FORMAT_RGBA8,table)))
	print("cast ",ResourceSaver.save(pack,OUT+"cast.res",ResourceSaver.FLAG_COMPRESS)," pages ",pages.save_png(OUT+"pages.png")," types ",types.size()," frames ",count)
	quit()
