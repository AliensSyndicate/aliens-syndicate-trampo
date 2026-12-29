extends SceneTree
# Makes the distant version of the city out of the sectors that tools/roads.gd saved,
# which it only reads. Run it after every change of the map or of the materials of the
# streets, last of all. When the colours change in city_roads.gdshader, worn() has to
# follow; --force is for a texture that was changed under the same name.
# Usage: tools/godot --headless -s tools/view.gd [-- --force]
const Sector = preload("../world/roads/sector.gd")
const Relief = preload("../world/roads/relief.gd")
const Network = preload("../world/roads/network.gd")
const Plan = preload("../world/city_plan.gd")
const Distance = preload("../world/view/distance.gd")
const Ranges = preload("../world/view/ranges.gd")
const Paving = preload("../world/roads/paving.gd")
const Materials = preload("../world/materials/city_surface_materials.gd")
# Side of the ground texture, and how many times larger it is painted.
const SIDE := 2048
const FINE := 2
const ROADS := [Paving.ASPHALT,Paving.AVENUE,Paving.PAULISTA,Paving.TUNNEL]
# Squares of the distant ground, in metres.
const STEP := 20.0
# Whatever stands less than this above the ground is part of the ground.
const FLAT := 0.3
# The first pixels of the texture are white: what has a colour of its own uses them.
const BLANK := 8
# Occluders are this far inside of the walls, and only of walls this tall.
const INSET := 0.6
const TALL := 6.0

class Heap:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var full := PackedInt32Array()
	var plain := PackedInt32Array()

	func add(p: Vector3,n: Vector3,c := Color.WHITE,uv := Vector2.ONE*BLANK*0.5/SIDE) -> int:
		points.append(p)
		normals.append(n)
		colors.append(c)
		uvs.append(uv)
		return points.size()-1

var picture: Image
# Mean colour of each texture of the streets, and the looks already worked out.
var means := {}
var looks := {}
var began := Time.get_ticks_msec()

func _initialize() -> void:
	quit(make())

func make() -> int:
	var net: Network = load(Network.HERE)
	if ResourceLoader.exists(Distance.HERE) and not "--force" in OS.get_cmdline_user_args():
		var old: Distance = load(Distance.HERE)
		if old.stamp==net.stamp and old.look==Distance.looks():
			print("distance.res is up to date")
			return OK
	Relief.open()
	picture = Image.create_empty(SIDE*FINE,SIDE*FINE,false,Image.FORMAT_RGB8)
	# Beyond the last houses, as the horizon.
	picture.fill(Color("586470"))
	# The floors of the open cuts first: where there is a street above, it covers them.
	for lower: bool in [true,false]:
		for x in Plan.COUNT:
			for z in Plan.COUNT:
				paint(load(Sector.file(Vector2i(x,z))).roads,lower)
	var out := Distance.new()
	out.stamp = net.stamp
	out.look = Distance.looks()
	var before := 0
	var after := [0,0]
	var solid := 0
	for x in Plan.COUNT:
		for z in Plan.COUNT:
			var cell := Vector2i(x,z)
			var sector: Sector = load(Sector.file(cell))
			var heap := Heap.new()
			var blocks := Heap.new()
			var screen := PackedVector3Array()
			var box := sector.roads.get_aabb()
			before += streets(sector.roads,heap,screen)
			if sector.volumes:
				box = box.merge(sector.volumes.get_aabb())
				before += masses(sector.volumes,blocks,screen)
			ground(cell,heap)
			var mesh := ArrayMesh.new()
			# The ground has its picture; the buildings, the same material as up close.
			commit(mesh,heap)
			if not blocks.full.is_empty():
				commit(mesh,blocks)
			out.meshes.append(mesh)
			out.boxes.append(box.merge(mesh.get_aabb()))
			var occluder := ArrayOccluder3D.new()
			var order := PackedInt32Array(range(screen.size()))
			occluder.set_arrays(screen,order)
			out.occluders.append(occluder)
			after[0] += (heap.full.size()+blocks.full.size())/3
			after[1] += (heap.plain.size()+blocks.plain.size())/3
			solid += screen.size()/3
	picture.resize(SIDE,SIDE,Image.INTERPOLATE_BILINEAR)
	picture.fill_rect(Rect2i(0,0,BLANK,BLANK),Color.WHITE)
	var error := picture.save_png(Distance.GROUND)
	error = maxi(error,ResourceSaver.save(out,Distance.HERE,ResourceSaver.FLAG_COMPRESS))
	print("distance.res: %d triangles up close, %d and %d from afar, %d in the occluders, %.1f s %s" % [before,after[0],after[1],solid,(Time.get_ticks_msec()-began)/1000.0,error_string(error)])
	return error

# From afar a texture is its mean colour.
func mean(title: String) -> Color:
	if not means.has(title):
		var tex: Texture2D = Materials.roads().get_shader_parameter(title)
		var image := tex.get_image() if tex else null
		if not image or image.is_empty():
			image = Image.load_from_file(ProjectSettings.globalize_path(tex.resource_path))
		if image.is_compressed():
			image.decompress()
		var sum := Color(0,0,0)
		var many := 0
		for x in range(0,image.get_width(),4):
			for y in range(0,image.get_height(),4):
				sum += image.get_pixel(x,y).srgb_to_linear()
				many += 1
		means[title] = Color(sum.r/many,sum.g/many,sum.b/many)
	return means[title]

# What city_roads.gdshader makes of a colour of the streets, seen from afar.
func worn(v: Color,z: float,down := false) -> Color:
	var south := z>=400 or z< -501
	var key := [v,south,down]
	if looks.has(key):
		return looks[key]
	# How much of it is one of these.
	var like := func(list: Array,radius: float) -> float:
		var most := 0.0
		for c: Color in list:
			var l := c.srgb_to_linear()
			most = maxf(most,1-smoothstep(radius*0.35,radius,Vector3(v.r-l.r,v.g-l.g,v.b-l.b).length()))
		return most
	var stone := mean("tex_concrete")
	var tar := mean("tex_asphalt")
	var slabs := mean("tex_walk")
	var out := v*Color.WHITE.lerp(stone*1.40,0.50)
	var road := (tar*Color(0.92,0.94,0.98)).clamp(Color(0.03,0.03,0.03),Color(0.55,0.55,0.55))
	out = out.lerp(road,like.call(ROADS,0.04))
	out = out.lerp(slabs*Color(0.96,0.95,0.92),like.call([Paving.WALK],0.09))
	out = out.lerp(stone*Color(1.18,1.15,1.08),like.call([Paving.KERBSTONE],0.10))
	out = out.lerp(mean("tex_grass")*Color(0.92,1.14,0.78),like.call([Paving.LAND],0.16))
	out = out.lerp((stone*1.02).lerp(slabs*0.92,0.45),like.call([Paving.YARD],0.08))
	# The underside of a viaduct has nearly the colour of the asphalt of the Paulista.
	var bare := maxf(like.call([Paving.CONCRETE],0.08),like.call([Paving.LINING],0.05))
	if down:
		bare = maxf(bare,like.call([Paving.SOFFIT],0.05))
	out = out.lerp(stone*(0.684 if v.g<0.12 else (0.935 if v.g<0.25 else 1.208)),bare*(1-like.call(ROADS,0.04)))
	out = out.lerp((v*(0.90+0.20*(tar.r+tar.g+tar.b)/3)*1.12).clamp(),like.call([Paving.MARK,Paving.BAND],0.17))
	out.a = 1
	looks[key] = out
	return out

# How far over the ground it is. What is inside a block is the ground, even where the
# hill bends more than its large triangles do.
static func above(p: Vector3,c: Color) -> float:
	for land: Color in [Paving.LAND,Paving.YARD]:
		var l := land.srgb_to_linear()
		if Vector3(c.r-l.r,c.g-l.g,c.b-l.b).length()<0.01:
			return 0
	return p.y-Relief.height(p.x,p.z)

# Every triangle of the ground, seen from above.
func paint(mesh: ArrayMesh,lower: bool) -> void:
	var a := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var order: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for i in range(0,order.size(),3):
		var p := points[order[i]]
		var q := points[order[i+1]]
		var r := points[order[i+2]]
		var middle := (p+q+r)/3
		var off := above(middle,colors[order[i]])
		if (r-p).cross(q-p).normalized().y>0.5 and off<FLAT and (off< -FLAT)==lower:
			fill(p,q,r,worn(colors[order[i]],middle.z))

# Keeps the shape of what stands over the ground.
func streets(mesh: ArrayMesh,heap: Heap,screen: PackedVector3Array) -> int:
	var a := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var order: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for i in range(0,order.size(),3):
		var p := points[order[i]]
		var q := points[order[i+1]]
		var r := points[order[i+2]]
		var normal := (r-p).cross(q-p).normalized()
		var middle := (p+q+r)/3
		var tint := worn(colors[order[i]],middle.z,normal.y< -0.35)
		var off := above(middle,colors[order[i]])
		if normal.y>0.5 and off<FLAT:
			continue
		# The linings of the tunnels are hidden from afar, and hide the city from inside.
		if normal.y<0.5:
			screen.append_array([p,q,r])
		if off>FLAT:
			for v: Vector3 in [p,q,r]:
				var k := heap.add(v,normal,tint)
				heap.full.append(k)
				heap.plain.append(k)
	return order.size()/3

# The buildings are already as simple as they can be up close. Farther still, the
# storeys of each wall become a single face.
func masses(mesh: ArrayMesh,heap: Heap,screen: PackedVector3Array) -> int:
	var a := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var order: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var shift := heap.points.size()
	for i in points.size():
		heap.add(points[i],normals[i],colors[i])
	# Ends of the wall, seen from above, to [normal, lowest, highest, area by colour].
	var walls := {}
	for i in range(0,order.size(),3):
		var corners: Array[Vector3] = []
		for k in 3:
			heap.full.append(shift+order[i+k])
			corners.append(points[order[i+k]])
		var normal := normals[order[i]]
		var ends := []
		for p in corners:
			var at := Vector2(p.x,p.z).snappedf(0.01)
			if not at in ends:
				ends.append(at)
		if absf(normal.y)>0.1 or ends.size()!=2:
			for k in 3:
				heap.plain.append(shift+order[i+k])
			continue
		ends.sort()
		var key := [ends[0],ends[1],normal.snappedf(0.1)]
		var wall: Array = walls.get_or_add(key,[normal,INF,-INF,{}])
		for p in corners:
			wall[1] = minf(wall[1],p.y)
			wall[2] = maxf(wall[2],p.y)
		var tint := colors[order[i]]
		wall[3][tint] = wall[3].get(tint,0.0)+(corners[1]-corners[0]).cross(corners[2]-corners[0]).length()
	for key: Array in walls:
		var wall: Array = walls[key]
		var tint := Color.WHITE
		var most := 0.0
		for c: Color in wall[3]:
			if wall[3][c]>most:
				most = wall[3][c]
				tint = c
		var normal: Vector3 = wall[0]
		var low := Vector3(key[0].x,wall[1],key[0].y)
		var far := Vector3(key[1].x,wall[1],key[1].y)
		var up: Vector3 = Vector3.UP*(wall[2]-wall[1])
		# Front faces go round clockwise.
		if (far+up-low).cross(far-low).dot(normal)<0:
			var swap := low
			low = far
			far = swap
		var first := heap.points.size()
		for p: Vector3 in [low,far,far+up,low+up]:
			heap.add(p,normal,tint)
		for k: int in [0,1,2,0,2,3]:
			heap.plain.append(first+k)
		if up.y>TALL:
			var into := -normal*INSET
			for p: Vector3 in [low,far,far+up,low,far+up,low+up]:
				screen.append(p+into-Vector3.UP*INSET*float(p.y>wall[1]+0.1))
	return order.size()/3

func ground(cell: Vector2i,heap: Heap) -> void:
	var from := Plan.bounds(cell).position
	var many := int(Plan.SECTOR/STEP)
	var first := heap.points.size()
	for j in many+1:
		for i in many+1:
			var p := from+Vector2(i,j)*STEP
			heap.add(Vector3(p.x,Relief.height(p.x,p.y),p.y),Relief.normal(p.x,p.y),Color.WHITE,(p+Vector2.ONE*Plan.GRID)/(Plan.GRID*2))
	for j in many:
		for i in many:
			var a := first+j*(many+1)+i
			for k: int in [a,a+1,a+many+2,a,a+many+2,a+many+1]:
				heap.full.append(k)
				heap.plain.append(k)

func commit(mesh: ArrayMesh,heap: Heap) -> void:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = heap.points
	a[Mesh.ARRAY_NORMAL] = heap.normals
	a[Mesh.ARRAY_COLOR] = heap.colors
	a[Mesh.ARRAY_TEX_UV] = heap.uvs
	a[Mesh.ARRAY_INDEX] = heap.full
	var lods := {}
	if heap.plain.size()<heap.full.size():
		lods[Ranges.edge(Ranges.open().building[0])] = heap.plain
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],lods)

# One triangle of the ground, row by row.
func fill(a: Vector3,b: Vector3,c: Vector3,tint: Color) -> void:
	var scale := SIDE*FINE/(Plan.GRID*2)
	var p: Array[Vector2] = []
	for v: Vector3 in [a,b,c]:
		p.append((Vector2(v.x,v.z)+Vector2.ONE*Plan.GRID)*scale)
	p.sort_custom(func(u,v): return u.y<v.y)
	var color := tint.linear_to_srgb()
	for y in range(maxi(0,ceili(p[0].y-0.5)),mini(SIDE*FINE-1,floori(p[2].y-0.5))+1):
		var at := y+0.5
		var u := lerpf(p[0].x,p[2].x,inverse_lerp(p[0].y,p[2].y,at)) if p[2].y>p[0].y else p[0].x
		var i := 0 if at<p[1].y else 1
		var v := lerpf(p[i].x,p[i+1].x,inverse_lerp(p[i].y,p[i+1].y,at)) if p[i+1].y>p[i].y else p[i].x
		var from := ceili(minf(u,v)-0.5)
		var to := floori(maxf(u,v)-0.5)
		if to>=from:
			picture.fill_rect(Rect2i(from,y,to-from+1,1),color)
