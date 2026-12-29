extends SceneTree
# Fit the eight planar modules to the existing street network offline. Each
# patch knows which points of the city correspond to which points of a tile.
# Adjacent patches can share a position but have different UVs at that seam.
const Paving = preload("../../world/roads/paving.gd")
const Network = preload("../../world/roads/network.gd")
const Sector = preload("../../world/roads/sector.gd")
const Plan = preload("../../world/city_plan.gd")
const Roads = preload("../../world/gataki/roads.gd")
const MODELS := ["R031","R032","R034","R035","R063","R080","R064","R065"]
enum Tile { STRAIGHT, BEND, T, CROSS, LONG, SHORT, INSIDE, OUTSIDE }
const PAD := 16.0/512
var by_point := {}
var arcs := {}
var net: Network
var paving: Paving
var counts := {}
var paint: Material

func _initialize() -> void:
	quit(0 if make() else 1)

func make() -> bool:
	net = load(Network.HERE)
	var folder := Roads.folder(net.stamp)
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		return false
	var bytes := FileAccess.get_file_as_bytes("res://build/gataki/paving.rgb")
	if bytes.size()!=2048*1024*3:
		push_error("Run paving.py on the free Blender gallery first.")
		return false
	var image := Image.create_from_data(2048,1024,false,Image.FORMAT_RGB8,bytes)
	image.generate_mipmaps()
	var material := ShaderMaterial.new()
	material.shader = preload("../../world/gataki/paving.gdshader")
	material.set_shader_parameter("tiles",ImageTexture.create_from_image(image))
	if ResourceSaver.save(material,folder+"tiles.res",ResourceSaver.FLAG_COMPRESS)!=OK:
		return false
	paint = load(folder+"tiles.res")

	# Reuse the same cross sections and curved kerbs as the road builder.
	# Nothing is written back to the network, collision or city sectors.
	paving = Paving.new(net)
	paving.chains()
	for n in net.nodes:
		if n.level==0:
			paving.junction(n)
			junction(n)
	for id: int in paving.tracks:
		if paving.tracks[id].solo:
			stretch(id)
	for block in net.blocks:
		sidewalk(block)
	for x in Plan.COUNT:
		for z in Plan.COUNT:
			var id := Vector2i(x,z)
			var sector: Sector = load(Sector.file(id))
			var visual := dress(sector.roads)
			if ResourceSaver.save(visual,Roads.file(net.stamp,id),ResourceSaver.FLAG_COMPRESS)!=OK:
				return false
	print("Gataki · faces ",counts)
	return counts.has_all(MODELS)

# Both sets of texture coordinates stay on the original vertices. The second
# records metres along and across a multi-lane road for its lane dividers.
func patch(tile: int,points: Dictionary,lanes := {}) -> void:
	var region := {tile=tile,points=points,lanes=lanes}
	for p: Vector2 in points:
		by_point.get_or_add(p,[]).append(region)

func stretch(id: int) -> void:
	var track: Dictionary = paving.tracks[id]
	# The centre double yellow would send the wrong signal on one-way roads.
	if track.edge.oneway:
		return
	var at := paving.stations(track,id)
	var prev := paving.section(track,id,at,0)
	var across := [-1.0,-Paving.LINE/track.half,Paving.LINE/track.half,1.0]
	for i in range(1,at.size()):
		var next := paving.section(track,id,at,i)
		var points := {}
		var lanes := {}
		# Repeat every two original sections, a total of about twelve metres.
		for k in 4:
			var v: float = (1.0+across[k])*0.5
			points[prev[k]] = Vector2((i-1)%2*0.5,v)
			points[next[k]] = Vector2(((i-1)%2+1)*0.5,v)
			if track.edge.lanes>=4:
				lanes[prev[k]] = Vector2(at[i-1],v*track.edge.lanes)
				lanes[next[k]] = Vector2(at[i],v*track.edge.lanes)
		patch(Tile.STRAIGHT,points,lanes)
		prev = next

# On the source mesh the bend joins north to east and the T opens north.
# Starting just after the widest gap puts the real approaches in that order.
func junction(n: Dictionary) -> void:
	var legs: Array = paving.legs[n.id]
	if legs.size() not in [2,3,4]:
		return
	var start := 0
	var gap := 0.0
	for i in legs.size():
		var angle := fposmod(legs[i-1].way.angle_to(legs[i].way),TAU)
		if angle>gap:
			gap = angle
			start = i
	var axes := [Vector2.UP,Vector2.RIGHT]
	if legs.size()>=3:
		axes.push_front(Vector2.LEFT)
	if legs.size()==4:
		axes.append(Vector2.DOWN)
	var tile := Tile.BEND+legs.size()-2
	var rim := {}
	for i in legs.size():
		var leg: Dictionary = legs[(start+i)%legs.size()]
		var key := "%d:%d:%d" % [n.id,leg.track,leg.end]
		var a: Vector2 = axes[i]
		var b: Vector2 = axes[(i+1)%axes.size()]
		var sill: PackedVector2Array = paving.sills[key]
		for k in 4:
			var offset: float = [-1.0,-Paving.LINE/leg.half,Paving.LINE/leg.half,1.0][k]
			rim[sill[k]] = a*6-a.orthogonal()*3*offset
		var line: PackedVector2Array = paving.corners[key]
		var length := PackedFloat32Array([0.0])
		for j in range(1,line.size()):
			length.append(length[-1]+line[j-1].distance_to(line[j]))
		var outside := tile==Tile.BEND and i==1
		for j in line.size():
			var t := length[j]/length[-1]
			if a==-b:
				rim[line[j]] = Vector2(6-12*t,3)
				continue
			var radial := Vector2.LEFT.rotated(-t*PI/2)
			if outside:
				radial = Vector2.DOWN.rotated(t*PI/2)
				rim[line[j]] = Vector2(6,-6)+radial*9
			else:
				rim[line[j]] = (a+b)*6-3*b.rotated(-t*PI/2)
			if j>0:
				arcs[[line[j-1],line[j]]] = [outside,length[j-1]/length[-1],t]
	var points := {}
	var center := Vector2(1,-1) if tile==Tile.BEND else Vector2.ZERO
	for p: Vector2 in rim:
		for f: float in [0.0,0.36,0.7,1.0]:
			var q: Vector2 = center.lerp(rim[p],f)
			var origin := Vector2(-3,-6) if tile==Tile.BEND else Vector2(-6,-6)
			var size: Vector2 = [Vector2(9,9),Vector2(12,9),Vector2(12,12)][tile-Tile.BEND]
			var vertex: Vector2 = n.at.lerp(p,f) if f<1.0 else p
			points[vertex] = (q-origin)/size
	patch(tile,points)

# R064 and R065 have a common centre at (6,-6). The bevel is kept climbable.
func sidewalk(block: Dictionary) -> void:
	var line: PackedVector2Array = block.kerb
	var width := PackedFloat32Array()
	width.resize(line.size())
	width.fill(Paving.BEVEL)
	var bevel := Paving.inset(line,width)
	var rows := [line,bevel,block.outline]
	for i in line.size():
		var arc: Array = arcs.get([line[i-1],line[i]],[])
		var tile := Tile.LONG if i%3!=0 else Tile.SHORT
		var points := {}
		for j in 2:
			var k := i-1+j
			for edge in 3:
				var depth: float = [0.0,0.08,1.0][edge]
				var uv: Vector2
				if arc.is_empty():
					uv = Vector2(j,1-depth) if tile==Tile.SHORT else Vector2(((i-1)%3+j)*0.5,depth)
				elif arc[0]:
					tile = Tile.OUTSIDE
					uv = Vector2(1,0)+Vector2.DOWN.rotated(arc[j+1]*PI/2)*(9+depth*2)/11
				else:
					tile = Tile.INSIDE
					uv = Vector2(1,0)+Vector2.LEFT.rotated(-arc[j+1]*PI/2)*(3-depth*2)/3
				points[rows[edge][k]] = uv
		patch(tile,points)

func region_for(a: Vector2,b: Vector2,c: Vector2) -> Dictionary:
	for region: Dictionary in by_point.get(a,[]):
		if region.points.has(b) and region.points.has(c):
			return region
	return {}

# Move each original triangle to exactly one of two surfaces, never laying
# a second skin above it. Keep existing bridges, tunnel walls, lots and parks.
func dress(source: ArrayMesh) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var usual := SurfaceTool.new()
	var sample := SurfaceTool.new()
	usual.begin(Mesh.PRIMITIVE_TRIANGLES)
	sample.begin(Mesh.PRIMITIVE_TRIANGLES)
	var flat := PackedVector2Array()
	for point in vertices:
		flat.append(Vector2(point.x,point.z))
	for i in range(0,order.size(),3):
		var region := region_for(flat[order[i]],flat[order[i+1]],flat[order[i+2]])
		var tool := usual if region.is_empty() else sample
		if tool==sample:
			var code: String = MODELS[region.tile]
			counts[code] = counts.get(code,0)+1
		for j in range(i,i+3):
			var k := order[j]
			tool.set_normal(arrays[Mesh.ARRAY_NORMAL][k])
			if tool==usual:
				tool.set_color(arrays[Mesh.ARRAY_COLOR][k])
				tool.set_uv(arrays[Mesh.ARRAY_TEX_UV][k])
			else:
				var offset := Vector2(region.tile%4,region.tile/4)
				var uv: Vector2 = region.points[flat[k]]
				tool.set_uv((offset+Vector2.ONE*PAD+uv*(1-2*PAD))/Vector2(4,2))
				tool.set_uv2(region.lanes.get(flat[k],Vector2.ZERO))
			tool.add_vertex(vertices[k])
	usual.index()
	sample.index()
	var mesh := usual.commit()
	sample.set_material(paint)
	return sample.commit(mesh)
