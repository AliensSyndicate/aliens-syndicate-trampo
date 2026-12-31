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
			if not item.name in ["dog","pup","cat","pigeon"]:
				arrays[Mesh.ARRAY_TEX_UV2] = trims(arrays[Mesh.ARRAY_VERTEX],arrays[Mesh.ARRAY_INDEX],bytes,not item.name in ["director","grandpa"])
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

# For the trims of the supporters' shirts (living.gdshader): how far up each point of
# the upper garment is from the end of its sleeve, and how far it is from the neck.
func trims(points: PackedVector3Array,index: PackedInt32Array,paint: PackedByteArray,collared: bool) -> PackedVector2Array:
	const TOP := 2
	# Upper arm, forearm and hand of each side.
	const SIDES := [[4,5,6],[7,8,9]]
	var tall := 0.0
	var shoulders := 0.0
	for i in points.size():
		tall = maxf(tall,points[i].y)
		if paint[i*4+3]==TOP:
			shoulders = maxf(shoulders,points[i].y)
	var out := PackedVector2Array()
	out.resize(points.size())
	out.fill(Vector2(1,1))
	# Which way each arm hangs, from its own points, and where the sleeve ends.
	for side: Array in SIDES:
		var upper := Vector3.ZERO
		var hand := Vector3.ZERO
		var uppers := 0
		var hands := 0
		for i in points.size():
			if paint[i*4]==side[0]:
				upper += points[i]
				uppers += 1
			elif paint[i*4]==side[2]:
				hand += points[i]
				hands += 1
		if uppers==0 or hands==0:
			continue
		var way := (hand/hands-upper/uppers).normalized()
		var end := -INF
		for i in points.size():
			if paint[i*4+3]==TOP and paint[i*4] in side:
				end = maxf(end,points[i].dot(way))
		for i in points.size():
			if paint[i*4+3]==TOP and paint[i*4] in side:
				out[i].x = end-points[i].dot(way)
	# The neck: the open edge at the top of the garment.
	var same := {}
	var one := PackedInt32Array()
	for i in points.size():
		# Corners in the same place are one: the seams of the picture do not open the cloth.
		var key := Vector3i((points[i]*2000.0).round())
		if not same.has(key):
			same[key] = i
		one.append(same[key])
	var edges := {}
	for t in range(0,index.size(),3):
		if paint[index[t]*4+3]!=TOP:
			continue
		for k in 3:
			var a := one[index[t+k]]
			var b := one[index[t+(k+1)%3]]
			var key := Vector2i(mini(a,b),maxi(a,b))
			edges[key] = edges.get(key,0)+1
	var necks := []
	for key: Vector2i in edges:
		var mid := (points[key.x]+points[key.y])/2
		if edges[key]==1 and key.x!=key.y and mid.y>shoulders-0.060*tall and absf(mid.x)<0.075*tall:
			necks.append([points[key.x],points[key.y]])
	for i in points.size():
		if collared and paint[i*4+3]==TOP and points[i].y>shoulders-0.065*tall:
			for pair: Array in necks:
				out[i].y = minf(out[i].y,points[i].distance_to(Geometry3D.get_closest_point_to_segment(points[i],pair[0],pair[1])))
	return out
